import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/security_class.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/debug_only.dart';
import 'package:assay/src/rules/package_members.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/variable_values.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// Reports a JavaScript channel of a WebView of webview_flutter that any
/// page the WebView opens can call: the channel is the app's own code, and
/// a page of anyone's that the WebView is led to calls it as the app's own
/// pages do.
///
/// It is an `addJavaScriptChannel` of a `WebViewController` that the same
/// code also sets to `JavaScriptMode.unrestricted` and has load a page
/// from the network by `loadRequest`, with no `NavigationDelegate` that
/// decides which pages load (`onNavigationRequest`). The same code is one
/// cascade, the calls on one local variable, or the calls on one field
/// inside one function, a cascade that the field or the variable is given
/// among them.
///
/// Silent where the code sets a navigation delegate with
/// `onNavigationRequest`, or one it does not make itself, whose decision is
/// not seen; where the WebView loads only the app's own content
/// (`loadFlutterAsset`, `loadHtmlString`, `loadFile`) and no `loadRequest`;
/// where JavaScript is left as it starts, or set to `disabled`; in
/// debug-only code; and on the test side. A controller set up across the
/// methods of a class is not seen as one.
///
/// A violation covers the call of `addJavaScriptChannel`, from the name of
/// its method on.
final class JavascriptChannelOpenToAnyPage extends Rule {
  /// Creates the rule.
  const JavascriptChannelOpenToAnyPage();

  @override
  String get name => 'javascript_channel_open_to_any_page';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  SecurityClass get security => _security;

  /// The security class of the rule.
  static const _security = SecurityClass([749], MobileRisk.m8, 6.1);

  @override
  String get message =>
      'Any page this WebView opens can call this JavaScript channel.';

  @override
  String get howToFix =>
      'Let only your own pages load (onNavigationRequest), or check in the '
      'channel where a message comes from.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final found = <MethodInvocation>[];
    unit.unit.accept(_OpenChannels(found));
    return [
      for (final channel in found)
        saying(
          violationBetween(unit, channel.methodName, channel.argumentList),
          message: switch (positionalArgument(channel.argumentList, 0)) {
            SimpleStringLiteral(:final value) =>
              'Any page this WebView opens can call the JavaScript channel '
                  "'$value'.",
            _ => message,
          },
          howToFix: howToFix,
        ),
    ];
  }
}

const _controller = KnownClass('webview_flutter', 'WebViewController');
const _javaScriptMode = KnownClass('webview_flutter', 'JavaScriptMode');
const _navigationDelegate = KnownClass('webview_flutter', 'NavigationDelegate');

/// The methods of a controller that the rule reads.
const _read = {
  'addJavaScriptChannel',
  'setJavaScriptMode',
  'loadRequest',
  'setNavigationDelegate',
};

/// What a call on a controller is made on: the cascade it is a section
/// of, and the variable it is called on or that the cascade is given.
typedef _Subject = ({CascadeExpression? cascade, Element? variable});

/// What [call], a call of a method of a controller, is made on.
_Subject _subjectOf(MethodInvocation call) {
  final cascade = call.parent;
  if (cascade is CascadeExpression) {
    final variable = switch (cascade.parent) {
      VariableDeclaration(:final declaredFragment?) => declaredFragment.element,
      AssignmentExpression(:final writeElement) => writeElement,
      _ => variableReadBy(cascade.target),
    };
    return (cascade: cascade, variable: _variableOf(variable));
  }
  final target = call.target;
  return (
    cascade: null,
    variable: target == null ? null : _variableOf(variableReadBy(target)),
  );
}

/// [element] as the variable it stands for: a setter by its variable.
Element? _variableOf(Element? element) => switch (element?.baseElement) {
  SetterElement(:final variable) => variable.baseElement,
  final Element other => other,
  null => null,
};

/// Whether [one] and [other] are made on the same controller.
bool _isSameSubject(_Subject one, _Subject other) =>
    (one.cascade != null && one.cascade == other.cascade) ||
    (one.variable != null && one.variable == other.variable);

/// Whether the code around [channel], a call of `addJavaScriptChannel`,
/// sets its controller to run any JavaScript and to load a page from the
/// network, and sets no navigation delegate that decides which pages load.
bool _isOpenToAnyPage(MethodInvocation channel) {
  final subject = _subjectOf(channel);
  final scope =
      outermostBodyOf(channel) ??
      channel.thisOrAncestorOfType<VariableDeclaration>() ??
      channel.root;
  final calls = _ControllerCalls();
  scope.accept(calls);
  final same = [
    for (final call in calls.found)
      if (_isSameSubject(subject, _subjectOf(call))) call,
  ];
  bool named(MethodInvocation call, String name) =>
      call.methodName.name == name;
  return same.any(
        (call) =>
            named(call, 'setJavaScriptMode') &&
            _isUnrestricted(positionalArgument(call.argumentList, 0)),
      ) &&
      same.any((call) => named(call, 'loadRequest')) &&
      !same.any(
        (call) =>
            named(call, 'setNavigationDelegate') &&
            _mayDecide(positionalArgument(call.argumentList, 0)),
      );
}

/// Whether [mode] is `JavaScriptMode.unrestricted`.
bool _isUnrestricted(Expression? mode) {
  final element = switch (mode?.unParenthesized) {
    Identifier(:final element) => element,
    PropertyAccess(:final propertyName) => propertyName.element,
    DotShorthandPropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  return element is GetterElement &&
      element.name == 'unrestricted' &&
      _javaScriptMode.isIt(element.enclosingElement);
}

/// Whether [delegate], the navigation delegate a controller is given, may
/// decide which pages load: it is not made there, or it is made with
/// `onNavigationRequest`.
bool _mayDecide(Expression? delegate) => switch (delegate?.unParenthesized) {
  final InstanceCreationExpression creation
      when _navigationDelegate.isIt(
        creation.constructorName.element?.enclosingElement,
      ) =>
    namedArgument(creation.argumentList, 'onNavigationRequest') != null,
  _ => true,
};

/// Collects the calls of the methods of a controller that the rule reads.
final class _ControllerCalls extends RecursiveAstVisitor<void> {
  final List<MethodInvocation> found = [];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_controller.hasMember(node.methodName.element, _read)) found.add(node);
    super.visitMethodInvocation(node);
  }
}

/// Collects each JavaScript channel that any page can call.
final class _OpenChannels extends RecursiveAstVisitor<void> {
  _OpenChannels(this._found);

  final List<MethodInvocation> _found;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_controller.hasMember(node.methodName.element, const {
          'addJavaScriptChannel',
        }) &&
        !isInDebugOnlyCode(node) &&
        _isOpenToAnyPage(node)) {
      _found.add(node);
    }
    super.visitMethodInvocation(node);
  }
}
