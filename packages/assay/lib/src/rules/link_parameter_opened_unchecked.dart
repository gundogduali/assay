import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/security_class.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/conditions_around.dart';
import 'package:assay/src/rules/debug_only.dart';
import 'package:assay/src/rules/in_function_flow.dart';
import 'package:assay/src/rules/link_sources.dart';
import 'package:assay/src/rules/local_flow.dart';
import 'package:assay/src/rules/package_members.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/url_values.dart';

/// Reports a link from outside the app that the app opens without a check
/// of where it leads: whoever sends the link chooses the page, in a WebView
/// of the app or in the browser, for a page that looks like the app's own.
///
/// It is the argument of `loadRequest` of a `WebViewController` of
/// webview_flutter, or of `launchUrl`, `launchUrlString` or `launch` of
/// url_launcher, that is made, by the in-function flow of
/// [InFunctionFlow], from a link from outside the app
/// ([isLinkFromOutside]: what a `GoRouterState` of go_router holds of the
/// link of its route, and the links that app_links hands the app), the
/// values its query and its parameters hold among them ([linkParts]).
///
/// Silent where the call is under a condition that names the link or a
/// local made from it: of an `if`, its `when`, a conditional, a `switch`,
/// `&&` or `||`, or of an `if` before it that can leave
/// (`if (!isAllowed(uri)) return;`); a test of `null` or of a type, and
/// `canLaunchUrl`, which tells only whether an app can open the link, are
/// no check of where it leads. Silent as well where the argument writes
/// its scheme and its host itself and the link only adds to its path or
/// its query; where the link only picks among fixed addresses; where the
/// link is handed to project code first, where the flow ends; in
/// debug-only code; and on the test side. A parameter of a route handed to
/// a widget whose state opens it is not seen.
///
/// A violation covers the argument.
final class LinkParameterOpenedUnchecked extends Rule {
  /// Creates the rule.
  const LinkParameterOpenedUnchecked();

  @override
  String get name => 'link_parameter_opened_unchecked';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  SecurityClass get security => _security;

  /// The security class of the rule.
  static const _security = SecurityClass([601, 939], MobileRisk.m4, 6.1);

  @override
  String get message =>
      'This link comes from outside the app and is opened without a check '
      'of where it leads.';

  @override
  String get howToFix =>
      'Open it only after checking its scheme and host against the hosts '
      'you expect.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final found = <Expression>[];
    unit.unit.accept(_UncheckedLinks(unit.unit, found));
    return [for (final link in found) violationAt(unit, link)];
  }
}

/// The flow from a link from outside the app.
const _fromLink = InFunctionFlow(isLinkFromOutside, alsoThrough: linkParts);

const _controller = KnownClass('webview_flutter', 'WebViewController');
const _launchers = {'launchUrl', 'launchUrlString', 'launch'};
const _launchChecks = {'canLaunchUrl', 'canLaunchUrlString', 'canLaunch'};

/// The address that [call] opens, where it is a call that opens one: the
/// first argument of `loadRequest` of a web view or of a launcher of
/// url_launcher; `null` for any other call.
Expression? _openedBy(MethodInvocation call) {
  final element = call.methodName.element;
  return _controller.hasMember(element, const {'loadRequest'}) ||
          isTopLevelFunctionOf(element, 'url_launcher', _launchers)
      ? positionalArgument(call.argumentList, 0)
      : null;
}

/// Whether [opened], the address a call opens, is a link from outside the
/// app whose scheme and host the code does not write itself.
bool _isLinkOpened(Expression opened, CompilationUnit unit) =>
    _fromLink.reaches(opened) && UrlValue.of(opened, unit) == null;

/// Whether [call] stands where a check of the link it opens holds: under a
/// condition that names the link, or after an `if` that names it and can
/// leave.
bool _isChecked(AstNode call) {
  var inner = call;
  for (var outer = call.parent; outer != null; outer = outer.parent) {
    if (outer is ClassMember || outer is CompilationUnitMember) break;
    final tested = switch (outer) {
      SwitchStatement(:final expression) when inner is SwitchMember =>
        expression,
      SwitchExpression(:final expression) when inner is SwitchExpressionCase =>
        expression,
      _ => conditionOver(outer, inner),
    };
    if (tested != null && _namesLink(tested)) return true;
    if (outer is Block && _followsCheckThatLeaves(outer, inner)) return true;
    inner = outer;
  }
  return false;
}

/// Whether [inner], a statement of [block], follows an `if` statement of
/// the block that names the link and can leave.
bool _followsCheckThatLeaves(Block block, AstNode inner) => block.statements
    .takeWhile((statement) => statement != inner)
    .any(
      (statement) =>
          statement is IfStatement &&
          _namesLink(statement.expression) &&
          holdsJump(statement),
    );

/// Whether [condition] names a link from outside the app, or a value made
/// from one, other than in a test of `null`, of a type or of whether an app
/// can open it.
bool _namesLink(Expression condition) {
  final finder = _LinkNamed();
  condition.accept(finder);
  return finder.found;
}

/// Finds a link from outside the app named in a condition.
final class _LinkNamed extends GeneralizingAstVisitor<void> {
  bool found = false;

  @override
  void visitExpression(Expression node) {
    if (found) return;
    if (_isNoCheck(node)) return;
    if (_fromLink.reaches(node)) {
      found = true;
      return;
    }
    super.visitExpression(node);
  }

  /// Whether [node] tests nothing of where a link leads: a test of `null`
  /// or of a type, or whether an app can open it.
  static bool _isNoCheck(Expression node) => switch (node) {
    BinaryExpression(:final operator, :final leftOperand, :final rightOperand)
        when operator.type == TokenType.EQ_EQ ||
            operator.type == TokenType.BANG_EQ =>
      leftOperand is NullLiteral || rightOperand is NullLiteral,
    IsExpression() => true,
    MethodInvocation(:final methodName) => isTopLevelFunctionOf(
      methodName.element,
      'url_launcher',
      _launchChecks,
    ),
    _ => false,
  };
}

/// Collects each address a call opens that is a link from outside the app
/// that nothing checks.
final class _UncheckedLinks extends RecursiveAstVisitor<void> {
  _UncheckedLinks(this._unit, this._found);

  final CompilationUnit _unit;
  final List<Expression> _found;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final opened = _openedBy(node);
    if (opened != null &&
        _isLinkOpened(opened, _unit) &&
        !_isChecked(node) &&
        !isInDebugOnlyCode(node)) {
      _found.add(opened);
    }
    super.visitMethodInvocation(node);
  }
}
