import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';

/// Reports a local variable whose one use is to be the whole initializer
/// of the local variable declared right after it:
/// `final response = fetch(); final result = response;`. The second can
/// take the value itself; the first only adds a name.
///
/// The second declaration must be the very next statement: with any
/// statement between, the first holds the value as it was before that
/// statement ran, which may be the point of it. A variable that is read
/// anywhere else, or written, is not reported, nor one that is read as
/// part of a larger value, `final total = count + 1`. Neither is a
/// variable that is returned, passed on or tested, as one kept to look at
/// in a debugger is, nor one of several declared together, nor a `late`
/// one on either side, whose value is computed only when it is first
/// read.
///
/// A violation covers the first variable. Its fix gives the value to the
/// second and deletes the first, where neither declaration writes a type
/// or both write the same, so that the value is inferred as it was, and
/// where no comment stands before the first.
final class LocalVariableOnlyCopied extends Rule {
  /// Creates the rule.
  const LocalVariableOnlyCopied();

  @override
  String get name => 'local_variable_only_copied';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This variable only hands its value to the next one, so it adds a '
      'name and nothing else.';

  @override
  String get howToFix =>
      'Give the value to the next variable directly and delete this one.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Give the value to the next variable',
    write: _fold,
    isAvailableAt: _isFoldable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final variables = <VariableDeclaration>[];
    unit.unit.accept(_CopiedVariables(variables));
    return [for (final variable in variables) violationAt(unit, variable)];
  }
}

/// A local variable that only hands its value on, with the declaration
/// that takes it.
typedef _Copy = ({
  VariableDeclarationStatement first,
  VariableDeclarationStatement second,
});

/// Collects each local variable that only hands its value to the next.
final class _CopiedVariables extends RecursiveAstVisitor<void> {
  _CopiedVariables(this._variables);

  final List<VariableDeclaration> _variables;

  @override
  void visitBlock(Block node) {
    final statements = node.statements;
    for (var index = 0; index + 1 < statements.length; index++) {
      if (_copyOf(statements[index], statements[index + 1], node)
          case final copy?) {
        _variables.add(copy.first.variables.variables.single);
      }
    }
    super.visitBlock(node);
  }
}

/// [first] and [second], two statements beside each other in [block],
/// where [second] declares the one variable whose initializer is the one
/// variable [first] declares, and nothing else in [block] mentions it.
_Copy? _copyOf(Statement first, Statement second, Block block) {
  final held = _singleVariableOf(first);
  final taking = _singleVariableOf(second);
  final element = held?.declaredFragment?.element;
  final value = taking?.initializer?.unParenthesized;
  if (held == null ||
      taking == null ||
      element == null ||
      held.initializer == null ||
      value is! SimpleIdentifier ||
      value.element != element ||
      _mentionsIn(block, element) != 1) {
    return null;
  }
  return (
    first: first as VariableDeclarationStatement,
    second: second as VariableDeclarationStatement,
  );
}

/// The one variable that [statement] declares, where it declares one
/// variable that is not `late`.
VariableDeclaration? _singleVariableOf(Statement statement) {
  if (statement is! VariableDeclarationStatement) return null;
  final list = statement.variables;
  if (list.lateKeyword != null || list.variables.length != 1) return null;
  return list.variables.single;
}

/// How many times [block] names [element] other than where it declares it.
int _mentionsIn(Block block, Element element) {
  final counter = _MentionCounter(element);
  block.accept(counter);
  return counter.count;
}

/// Counts the names of one element.
final class _MentionCounter extends RecursiveAstVisitor<void> {
  _MentionCounter(this._element);

  final Element _element;

  /// How many names of the element were visited.
  int count = 0;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.element == _element) count++;
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    if (node.writeElement == _element) count++;
    super.visitAssignmentExpression(node);
  }

  @override
  void visitPostfixExpression(PostfixExpression node) {
    if (node.writeElement == _element) count++;
    super.visitPostfixExpression(node);
  }

  @override
  void visitPrefixExpression(PrefixExpression node) {
    if (node.writeElement == _element) count++;
    super.visitPrefixExpression(node);
  }
}

/// The copy of the violation at [site], where its fix keeps the value and
/// its type as they are; otherwise `null`.
_Copy? _foldableAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final first = node?.parent?.parent;
  final block = first?.parent;
  if (node is! VariableDeclaration ||
      node.offset != site.offset ||
      first is! VariableDeclarationStatement ||
      block is! Block) {
    return null;
  }
  final index = block.statements.indexOf(first);
  if (index + 1 >= block.statements.length) return null;
  final copy = _copyOf(first, block.statements[index + 1], block);
  return copy != null &&
          _keepsType(copy) &&
          isDeletableAlone(first, site.unit.content)
      ? copy
      : null;
}

/// Whether the value of the first variable of [copy] keeps its type when
/// the second takes it: neither declaration writes a type, or both write
/// the same.
bool _keepsType(_Copy copy) {
  final firstType = copy.first.variables.type;
  final secondType = copy.second.variables.type;
  if (firstType == null || secondType == null) {
    return firstType == null && secondType == null;
  }
  return firstType.type != null && firstType.type == secondType.type;
}

bool _isFoldable(FixSite site) => _foldableAt(site) != null;

void _fold(FixSite site, DartFileEditBuilder builder) {
  final copy = _foldableAt(site);
  final value = copy?.first.variables.variables.single.initializer;
  final taken = copy?.second.variables.variables.single.initializer;
  if (copy == null || value == null || taken == null) return;
  builder
    ..addDeletion(rangeTakingOut(copy.first))
    ..addSimpleReplacement(
      SourceRange(taken.offset, taken.length),
      site.unit.content.substring(value.offset, value.end),
    );
}
