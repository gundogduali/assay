import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// What is known about asynchronous gaps at one point of a function.
///
/// The values are in the order in which one takes over from another where
/// two paths meet: a point that one path does not reach is as the other path
/// left it, and a gap that is open on one path is open.
enum Gap {
  /// No path reaches the point.
  unreachable,

  /// On every path that reaches the point, no asynchronous gap lies behind,
  /// or a `mounted` check has been passed since the last one.
  closed,

  /// On some path that reaches the point, an asynchronous gap lies behind
  /// with no `mounted` check since.
  open;

  /// What is known where a path in this state meets one in the state
  /// [other].
  Gap meeting(Gap other) => index >= other.index ? this : other;

  /// This state after an asynchronous gap.
  Gap get suspended => this == unreachable ? unreachable : open;

  /// This state where a `mounted` check was true.
  Gap get checked => this == unreachable ? unreachable : closed;
}

/// The part of a walk of one function body that follows its conditions: an
/// `if` of any kind, `&&`, `||` and `??`, and a `mounted` check among them.
/// It keeps what is known about asynchronous gaps where the walk stands.
abstract base class ConditionWalk extends RecursiveAstVisitor<void> {
  /// What is known where the walk stands.
  Gap gap = Gap.closed;

  @override
  void visitIfStatement(IfStatement node) => _walkIf(
    node.expression,
    node.caseClause,
    node.thenStatement,
    node.elseStatement,
  );

  @override
  void visitIfElement(IfElement node) => _walkIf(
    node.expression,
    node.caseClause,
    node.thenElement,
    node.elseElement,
  );

  @override
  void visitConditionalExpression(ConditionalExpression node) =>
      _walkIf(node.condition, null, node.thenExpression, node.elseExpression);

  /// Walks an `if` with the given parts. A collection `if` and a conditional
  /// expression have the same parts.
  void _walkIf(
    Expression condition,
    CaseClause? caseClause,
    AstNode thenPart,
    AstNode? elsePart,
  ) {
    final Gap whenTrue;
    final Gap whenFalse;
    if (caseClause == null) {
      (:whenTrue, :whenFalse) = walkCondition(condition);
    } else {
      // With a case, the condition is the value that is matched, and only
      // the `when` clause is a condition.
      condition.accept(this);
      final unmatched = gap;
      final guard = caseClause.guardedPattern.whenClause?.expression;
      if (guard == null) {
        (whenTrue, whenFalse) = (unmatched, unmatched);
      } else {
        final (whenTrue: guardTrue, whenFalse: guardFalse) = walkCondition(
          guard,
        );
        (whenTrue, whenFalse) = (guardTrue, unmatched.meeting(guardFalse));
      }
    }
    gap = whenTrue;
    thenPart.accept(this);
    final afterThen = gap;
    gap = whenFalse;
    elsePart?.accept(this);
    gap = afterThen.meeting(gap);
  }

  /// Walks [condition] and gives what is known where it was true and where
  /// it was false.
  ({Gap whenTrue, Gap whenFalse}) walkCondition(Expression condition) {
    switch (condition) {
      case ParenthesizedExpression(:final expression):
        return walkCondition(expression);
      case PrefixExpression(:final operator, :final operand)
          when operator.type == TokenType.BANG:
        final (:whenTrue, :whenFalse) = walkCondition(operand);
        return (whenTrue: whenFalse, whenFalse: whenTrue);
      case BinaryExpression():
        final known = _walkJoined(condition);
        if (known != null) return known;
    }
    if (_isMounted(condition)) return (whenTrue: gap.checked, whenFalse: gap);
    condition.accept(this);
    return (whenTrue: gap, whenFalse: gap);
  }

  /// Walks [condition] when it is an `&&`, an `||` or a comparison of a
  /// condition with `true` or `false`, and gives what is known where it was
  /// true and where it was false. `null`, with nothing walked, when it is
  /// any other binary expression.
  ({Gap whenTrue, Gap whenFalse})? _walkJoined(BinaryExpression condition) {
    final BinaryExpression(:leftOperand, :operator, :rightOperand) = condition;
    switch (operator.type) {
      case TokenType.AMPERSAND_AMPERSAND:
        final (whenTrue: leftTrue, whenFalse: leftFalse) = walkCondition(
          leftOperand,
        );
        gap = leftTrue;
        final (whenTrue: rightTrue, whenFalse: rightFalse) = walkCondition(
          rightOperand,
        );
        return (whenTrue: rightTrue, whenFalse: leftFalse.meeting(rightFalse));
      case TokenType.BAR_BAR:
        final (whenTrue: leftTrue, whenFalse: leftFalse) = walkCondition(
          leftOperand,
        );
        gap = leftFalse;
        final (whenTrue: rightTrue, whenFalse: rightFalse) = walkCondition(
          rightOperand,
        );
        return (whenTrue: leftTrue.meeting(rightTrue), whenFalse: rightFalse);
      case TokenType.EQ_EQ || TokenType.BANG_EQ:
        // `mounted == false` and the like: a condition compared with
        // `true` or `false`.
        final (compared, literal) = switch ((
          leftOperand.unParenthesized,
          rightOperand.unParenthesized,
        )) {
          (final other, BooleanLiteral(:final value)) ||
          (BooleanLiteral(:final value), final other) => (other, value),
          _ => (null, null),
        };
        if (compared != null && literal != null) {
          final (:whenTrue, :whenFalse) = walkCondition(compared);
          return (operator.type == TokenType.EQ_EQ) == literal
              ? (whenTrue: whenTrue, whenFalse: whenFalse)
              : (whenTrue: whenFalse, whenFalse: whenTrue);
        }
    }
    return null;
  }

  /// Whether [expression] reads the `mounted` of Flutter's `State` or of
  /// its `BuildContext`: `mounted`, `this.mounted`, `context.mounted`.
  static bool _isMounted(Expression expression) {
    final element = switch (expression) {
      SimpleIdentifier(:final element) => element,
      PrefixedIdentifier(:final identifier) => identifier.element,
      PropertyAccess(:final propertyName) => propertyName.element,
      _ => null,
    };
    return element is GetterElement &&
        element.name == _mounted &&
        isDeclaredInFlutter(element);
  }

  static const _mounted = 'mounted';

  @override
  void visitBinaryExpression(BinaryExpression node) {
    switch (node.operator.type) {
      case TokenType.AMPERSAND_AMPERSAND || TokenType.BAR_BAR:
        final (:whenTrue, :whenFalse) = walkCondition(node);
        gap = whenTrue.meeting(whenFalse);
      case TokenType.QUESTION_QUESTION:
        // The right operand runs only when the left one is null.
        node.leftOperand.accept(this);
        final withoutRight = gap;
        node.rightOperand.accept(this);
        gap = withoutRight.meeting(gap);
      default:
        super.visitBinaryExpression(node);
    }
  }
}
