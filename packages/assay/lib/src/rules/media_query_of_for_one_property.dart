import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports each `MediaQuery.of(context)` of Flutter that is read for one
/// property where `MediaQuery` has a method of its own for it, such as
/// `MediaQuery.of(context).size` for `MediaQuery.sizeOf(context)`, and the
/// same of `MediaQuery.maybeOf(context)?.size` for `maybeSizeOf`.
///
/// `of` makes the widget depend on the whole media query, so it is built
/// again whenever any part of it changes, as on each frame the keyboard
/// slides in. The method of the property makes it depend on that property
/// alone. The method is looked up on `MediaQuery` itself, as the version of
/// Flutter in use declares it: a property without a method of its own is
/// not reported.
///
/// Each violation covers the read of the property, from `MediaQuery` on.
/// Its fix calls the method of the property in its place.
final class MediaQueryOfForOneProperty extends Rule {
  /// Creates the rule.
  const MediaQueryOfForOneProperty();

  @override
  String get name => 'media_query_of_for_one_property';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      "This reads one property of the whole 'MediaQuery', so the widget is "
      'built again whenever any part of the media query changes.';

  @override
  String get howToFix =>
      "Call the method of 'MediaQuery' for the property, such as "
      "'MediaQuery.sizeOf(context)'.";

  @override
  RuleFix get fix => const RuleFix(
    description: 'Call the method of the property',
    write: _callDedicated,
    isAvailableAt: _isRead,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final reads = <PropertyAccess>[];
    unit.unit.accept(_ReadVisitor(reads));
    return [for (final read in reads) violationAt(unit, read)];
  }
}

/// The two methods of `MediaQuery` that give the whole media query, each
/// with the null-aware access that reads a property of what it gives.
const Map<String, TokenType> _wholeQuery = {
  'of': TokenType.PERIOD,
  'maybeOf': TokenType.QUESTION_PERIOD,
};

/// The name of the method of `MediaQuery` that [read] can call instead,
/// with the call it reads: `null` where there is none.
({String method, MethodInvocation call})? _dedicatedFor(PropertyAccess read) {
  final call = read.target;
  if (call is! MethodInvocation) return null;
  final whole = call.methodName.name;
  if (_wholeQuery[whole] != read.operator.type) return null;
  final element = call.methodName.element;
  if (!isFlutterMember(element, of: 'MediaQuery', named: whole)) return null;
  final property = read.propertyName.name;
  final method = whole == 'of'
      ? '${property}Of'
      : 'maybe${property[0].toUpperCase()}${property.substring(1)}Of';
  final mediaQuery = element?.enclosingElement;
  final dedicated = mediaQuery is InterfaceElement
      ? mediaQuery.getMethod(method)
      : null;
  return dedicated != null && dedicated.isStatic
      ? (method: method, call: call)
      : null;
}

/// Collects, in source order, each read of one property of the whole media
/// query that has a method of its own.
final class _ReadVisitor extends RecursiveAstVisitor<void> {
  _ReadVisitor(this._reads);

  final List<PropertyAccess> _reads;

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (_dedicatedFor(node) != null) _reads.add(node);
    super.visitPropertyAccess(node);
  }
}

/// The read that the violation at [site] covers, or `null`.
PropertyAccess? _readAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  for (var at = node; at != null; at = at.parent) {
    if (at is PropertyAccess &&
        at.offset == site.offset &&
        at.length == site.length) {
      return _dedicatedFor(at) != null ? at : null;
    }
  }
  return null;
}

bool _isRead(FixSite site) => _readAt(site) != null;

void _callDedicated(FixSite site, DartFileEditBuilder builder) {
  final read = _readAt(site);
  final dedicated = read == null ? null : _dedicatedFor(read);
  if (read == null || dedicated == null) return;
  final call = dedicated.call;
  final text = site.unit.content;
  final owner = call.target;
  final arguments = call.argumentList;
  final ownerText = owner == null
      ? ''
      : '${text.substring(owner.offset, owner.end)}.';
  builder.addSimpleReplacement(
    SourceRange(read.offset, read.length),
    '$ownerText${dedicated.method}'
    '${text.substring(arguments.offset, arguments.end)}',
  );
}
