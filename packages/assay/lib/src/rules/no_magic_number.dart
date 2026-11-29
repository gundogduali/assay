import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each number that is written into the code without a name.
///
/// A number is an integer or a double literal, in any notation. A minus
/// sign directly before the literal belongs to the number: `-5` is the
/// number minus five, and it is one violation.
///
/// A number is not reported in the four places where it has a name or is
/// part of a declaration that gives it one: in the initializer of a `const`
/// variable, in the default value of a parameter, in an annotation, and in
/// the declaration of an enum value.
///
/// The numbers of the rule parameter [allowed] are never reported. A number
/// is compared by its value, not by how it is written: with `1` allowed,
/// `1.0` and `0x1` are allowed too.
///
/// Each violation covers the literal, with its minus sign.
final class NoMagicNumber extends Rule {
  /// Creates the rule.
  const NoMagicNumber();

  /// The rule parameter that lists the numbers which are never reported.
  static const allowed = NumberListRuleParameter(
    name: 'allowed',
    defaultValue: [-1, 0, 1, 2],
    description:
        'The numbers that need no name and are never reported. A number is '
        'compared by its value, however it is written.',
  );

  @override
  String get name => 'no_magic_number';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This number has no name: the code does not say what the value '
      'stands for.';

  @override
  String get howToFix =>
      'Declare a constant whose name says what the number is and use the '
      'constant here.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([allowed]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final numbers = <Expression>[];
    unit.unit.accept(_NumberCollector(numbers, parameters.valueOf(allowed)));
    return [for (final number in numbers) violationAt(unit, number)];
  }
}

/// Collects every number that has no name and is not allowed, in source
/// order: the literal, or the negation that holds it.
final class _NumberCollector extends RecursiveAstVisitor<void> {
  _NumberCollector(this._numbers, this._allowed);

  final List<Expression> _numbers;

  /// The numbers that are never collected.
  final List<num> _allowed;

  @override
  void visitAnnotation(Annotation node) {
    // The numbers of an annotation are left out.
  }

  @override
  void visitEnumConstantDeclaration(EnumConstantDeclaration node) {
    // The numbers an enum value is declared with are left out.
  }

  @override
  void visitFormalParameterDefaultClause(FormalParameterDefaultClause node) {
    // The numbers of a default value are left out.
  }

  @override
  void visitVariableDeclarationList(VariableDeclarationList node) {
    if (!node.isConst) super.visitVariableDeclarationList(node);
  }

  @override
  void visitPrefixExpression(PrefixExpression node) {
    final operand = node.operand;
    if (node.operator.type == TokenType.MINUS &&
        (operand is IntegerLiteral || operand is DoubleLiteral)) {
      _judge(node, _valueOf(operand), negated: true);
    } else {
      super.visitPrefixExpression(node);
    }
  }

  @override
  void visitIntegerLiteral(IntegerLiteral node) =>
      _judge(node, _valueOf(node), negated: false);

  @override
  void visitDoubleLiteral(DoubleLiteral node) =>
      _judge(node, _valueOf(node), negated: false);

  /// Collects [written], a literal or its negation, unless the number it
  /// stands for is allowed. [value] is the value of the literal, and `null`
  /// for an integer too large to have one here; such a number equals no
  /// allowed number.
  void _judge(Expression written, num? value, {required bool negated}) {
    final number = value != null && negated ? -value : value;
    if (!_allowed.any((allowed) => allowed == number)) _numbers.add(written);
  }

  static num? _valueOf(Expression literal) => switch (literal) {
    IntegerLiteral(:final value) => value,
    DoubleLiteral(:final value) => value,
    _ => null,
  };
}
