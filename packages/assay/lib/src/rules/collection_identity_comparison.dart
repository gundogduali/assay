import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each `==` and `!=` between two collections whose equality is the
/// one of the SDK, which compares whether they are the same object and not
/// what they hold: `selected == [1, 2]` is false, whatever `selected` holds.
///
/// A collection is a value of a type that is an `Iterable`, a list or a
/// set among them, or a `Map`. Both sides must be one. A type that declares
/// an `==` of its own outside the SDK, as an immutable list of a package
/// may, is left alone: its equality may well compare the contents.
///
/// An identity test is often meant, and the rule stays silent where it is:
///
/// - in a method or a function named in [identityMethods], by default
///   `operator ==` and the methods of Flutter and of common state packages
///   that compare the old and the new value of a widget or a state, such as
///   `didUpdateWidget`, `shouldRepaint` and `updateShouldNotify`, and in a
///   function passed as an argument of such a name, such as `buildWhen:`;
/// - in a comparison with a constant, `items == const []`, since constants
///   are one object each.
///
/// A violation covers the whole comparison.
final class CollectionIdentityComparison extends Rule {
  /// Creates the rule.
  const CollectionIdentityComparison();

  /// The rule parameter that names the methods and the arguments in which
  /// an identity test of two collections is meant.
  static const identityMethods = StringListRuleParameter(
    name: 'identity_methods',
    defaultValue: [
      '==',
      'didUpdateWidget',
      'shouldRepaint',
      'shouldRebuild',
      'shouldReclip',
      'shouldRelayout',
      'updateShouldNotify',
      'buildWhen',
      'listenWhen',
    ],
    description:
        'The names of the methods, functions and named arguments in which a '
        'comparison of two collections by identity is meant. `==` stands for '
        'an operator == of a class.',
  );

  @override
  String get name => 'collection_identity_comparison';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This compares two collections by identity, not by what they hold: '
      'two lists of the same elements are not equal.';

  @override
  String get howToFix =>
      "Compare the contents, for example with 'listEquals', 'setEquals' or "
      "'mapEquals' of Flutter or a DeepCollectionEquality, or test "
      "'identical' where the same object is meant.";

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([identityMethods]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final comparisons = <BinaryExpression>[];
    unit.unit.accept(
      _IdentityComparisonCollector(
        comparisons,
        unit,
        parameters.valueOf(identityMethods).toSet(),
      ),
    );
    return [
      for (final comparison in comparisons) violationAt(unit, comparison),
    ];
  }
}

/// Collects each comparison of two collections by the SDK's equality.
final class _IdentityComparisonCollector extends RecursiveAstVisitor<void> {
  _IdentityComparisonCollector(this._comparisons, this._unit, this._meant);

  final List<BinaryExpression> _comparisons;
  final ResolvedUnit _unit;

  /// The names of the methods and arguments where identity is meant.
  final Set<String> _meant;

  @override
  void visitBinaryExpression(BinaryExpression node) {
    final operator = node.operator.type;
    if ((operator == TokenType.EQ_EQ || operator == TokenType.BANG_EQ) &&
        (node.element?.library.isInSdk ?? false) &&
        _isCollectionValue(node.leftOperand) &&
        _isCollectionValue(node.rightOperand) &&
        !_standsWhereIdentityIsMeant(node)) {
      _comparisons.add(node);
    }
    super.visitBinaryExpression(node);
  }

  /// Whether [operand] is a collection that is not a constant.
  bool _isCollectionValue(Expression operand) {
    final type = operand.staticType;
    if (type is! InterfaceType || _isConstant(operand)) return false;
    final provider = _unit.typeProvider;
    return type.asInstanceOf(provider.iterableElement) != null ||
        type.asInstanceOf(provider.mapElement) != null;
  }

  /// Whether [operand] is a constant: a collection written as one, or a
  /// name of one. A collection literal that is not in a constant context is
  /// created anew, also when its elements are constants.
  static bool _isConstant(Expression operand) =>
      switch (operand.unParenthesized) {
        TypedLiteral(:final isConst) ||
        InstanceCreationExpression(:final isConst) => isConst,
        Identifier() ||
        PropertyAccess() => operand.computeConstantValue() != null,
        _ => false,
      };

  /// Whether [node] stands in a method, a function or an argument whose
  /// name says that identity is meant.
  bool _standsWhereIdentityIsMeant(AstNode node) {
    for (var place = node.parent; place != null; place = place.parent) {
      final name = switch (place) {
        MethodDeclaration(:final name) => name.lexeme,
        FunctionDeclaration(:final name) => name.lexeme,
        NamedArgument(:final name) => name.lexeme,
        _ => null,
      };
      if (name != null && _meant.contains(name)) return true;
    }
    return false;
  }
}
