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

/// Reports an empty argument list of a value of an enum:
/// `enum Side { left(), right }`. A value without one calls the same
/// constructor with the same arguments, none.
///
/// A value that names a constructor, `left.named()`, is not reported: the
/// brackets belong to that name. Nor is one with type arguments,
/// `left<int>()`, nor one with any argument, whatever its value.
///
/// A violation covers the brackets. Its fix deletes them, where no comment
/// stands in them.
final class EmptyEnumConstantArguments extends Rule {
  /// Creates the rule.
  const EmptyEnumConstantArguments();

  @override
  String get name => 'empty_enum_constant_arguments';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This value of the enum passes no argument, so its brackets add '
      'nothing.';

  @override
  String get howToFix => 'Delete the empty brackets.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the empty brackets',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final lists = <ArgumentList>[];
    unit.unit.accept(_EmptyArgumentLists(lists));
    return [for (final list in lists) violationAt(unit, list)];
  }
}

/// Collects each empty argument list of a value of an enum.
final class _EmptyArgumentLists extends RecursiveAstVisitor<void> {
  _EmptyArgumentLists(this._lists);

  final List<ArgumentList> _lists;

  @override
  void visitEnumConstantDeclaration(EnumConstantDeclaration node) {
    if (_emptyArgumentsOf(node) case final list?) _lists.add(list);
    super.visitEnumConstantDeclaration(node);
  }
}

/// The argument list of [node] where it is empty and nothing else stands
/// with it.
ArgumentList? _emptyArgumentsOf(EnumConstantDeclaration node) {
  final arguments = node.arguments;
  if (arguments == null ||
      arguments.constructorSelector != null ||
      arguments.typeArguments != null ||
      arguments.argumentList.arguments.isNotEmpty) {
    return null;
  }
  return arguments.argumentList;
}

/// The argument list of the violation at [site], or `null` where there is
/// none to delete.
ArgumentList? _listAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final constant = node?.parent?.parent;
  return node is ArgumentList &&
          node.offset == site.offset &&
          constant is EnumConstantDeclaration &&
          _emptyArgumentsOf(constant) == node &&
          !hasCommentBetween(node.leftParenthesis, node.rightParenthesis)
      ? node
      : null;
}

bool _isDeletable(FixSite site) => _listAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_listAt(site) case final list?) {
    builder.addDeletion(SourceRange(list.offset, list.length));
  }
}
