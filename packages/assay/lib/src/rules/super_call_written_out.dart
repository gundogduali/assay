import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';

/// Reports `super()` in the initializer list of a constructor: the call
/// of the unnamed constructor of the superclass without arguments, which
/// a constructor that calls no other makes anyway.
///
/// A call with arguments, `super(key)`, and one of a named constructor,
/// `super.empty()`, are not reported: neither is made without being
/// written. A call of a member through `super`, `super.save()`, is not
/// judged at all: without `super.` it would call the member of the
/// object's own class, which a subclass may override.
///
/// A violation covers the call. Its fix deletes it, with the colon or the
/// comma before it, where no comment stands in what it deletes.
final class SuperCallWrittenOut extends Rule {
  /// Creates the rule.
  const SuperCallWrittenOut();

  @override
  String get name => 'super_call_written_out';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'A constructor calls the superclass constructor without arguments '
      'anyway, so writing super() adds nothing.';

  @override
  String get howToFix => 'Delete the `super()` call.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the super() call',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final calls = <SuperConstructorInvocation>[];
    unit.unit.accept(_ImplicitSuperCalls(calls));
    return [for (final call in calls) violationAt(unit, call)];
  }
}

/// Collects each `super()` that a constructor would make unwritten.
final class _ImplicitSuperCalls extends RecursiveAstVisitor<void> {
  _ImplicitSuperCalls(this._calls);

  final List<SuperConstructorInvocation> _calls;

  @override
  void visitSuperConstructorInvocation(SuperConstructorInvocation node) {
    if (_isImplicit(node)) _calls.add(node);
    super.visitSuperConstructorInvocation(node);
  }
}

/// Whether [node] calls the unnamed constructor of the superclass without
/// arguments.
bool _isImplicit(SuperConstructorInvocation node) =>
    node.constructorName == null && node.argumentList.arguments.isEmpty;

/// The range the fix of the violation at [site] deletes: the call with
/// the comma before it, or with the colon where it is the only
/// initializer; `null` where there is none to delete.
SourceRange? _deletionAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final constructor = node?.parent;
  if (node is! SuperConstructorInvocation ||
      node.offset != site.offset ||
      !_isImplicit(node) ||
      constructor is! ConstructorDeclaration ||
      constructor.initializers.last != node) {
    return null;
  }
  final initializers = constructor.initializers;
  final separator = node.beginToken.previous;
  if (separator == null || hasCommentBetween(separator, node.endToken)) {
    return null;
  }
  final start = initializers.length == 1
      ? constructor.parameters.end
      : initializers[initializers.length - 2].end;
  return SourceRange(start, node.end - start);
}

bool _isDeletable(FixSite site) => _deletionAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_deletionAt(site) case final range?) builder.addDeletion(range);
}
