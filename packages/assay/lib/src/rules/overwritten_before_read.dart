import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/local_flow.dart';
import 'package:assay/src/rules/overwritten_before_read_fix.dart';

/// Reports a value given to a local variable that a later statement
/// replaces before anything reads it: `var label = ''; label = title;`.
/// The first value is lost, and the code that should have read it, or the
/// write that should have gone to another variable, is missing.
///
/// Both writes are statements of the same block or the same case of a
/// switch: the first is the declaration of the variable with a value or a
/// plain assignment to it, the second a plain assignment to it whose value
/// does not read it. A variable is judged only where nothing can read it
/// unseen between the two, and only where that is certain:
///
/// - it is a local variable, not `late`, and no function literal or local
///   function anywhere in the function that declares it mentions it, since
///   a call of one could read it. So a write inside a closure to a variable
///   it captures is not judged: other code that shares the variable can run
///   between the two writes;
/// - the statements between the two writes do not mention it and hold no
///   `break`, `continue`, `return`, `throw` or `rethrow`, which could carry
///   the first value to code that reads it;
/// - no catch clause and no finally block of a `try` the two writes are in
///   mentions it, since a failure between them would let that clause read
///   the first value.
///
/// A violation covers the first write. Its fix deletes it where its value
/// is repeatable, so that nothing is lost with it: the assignment, or the
/// value of the declaration, whose type is then written where it was
/// inferred.
final class OverwrittenBeforeRead extends Rule {
  /// Creates the rule.
  const OverwrittenBeforeRead();

  @override
  String get name => 'overwritten_before_read';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This value is replaced before anything reads it, so it is lost.';

  @override
  String get howToFix =>
      'Delete the write whose value is lost, or read the value where it was '
      'meant to be read.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the write whose value is lost',
    write: deleteLostWrite,
    isAvailableAt: isLostWriteDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final lost = <AstNode>[];
    unit.unit.accept(_LostWrites(lost));
    return [for (final write in lost) violationAt(unit, write)];
  }
}

/// A write of a local variable that a statement makes: the write, which is
/// a declaration with a value or an assignment, and the variable.
typedef _Write = ({AstNode write, Element variable});

/// Collects each write whose value a later statement replaces unread.
final class _LostWrites extends RecursiveAstVisitor<void> {
  _LostWrites(this._lost);

  final List<AstNode> _lost;

  @override
  void visitBlock(Block node) {
    _judge(node.statements);
    super.visitBlock(node);
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    for (final member in node.members) {
      _judge(member.statements);
    }
    super.visitSwitchStatement(node);
  }

  void _judge(List<Statement> statements) {
    for (var index = 0; index < statements.length; index++) {
      for (final write in _writesOf(statements[index])) {
        final rest = statements.skip(index + 1);
        if (_isReplacedUnread(write.variable, rest) &&
            !_mayBeReadUnseen(write)) {
          _lost.add(write.write);
        }
      }
    }
  }

  /// Whether a statement of [rest] assigns [variable] anew before any
  /// statement mentions it or can jump away.
  static bool _isReplacedUnread(Element variable, Iterable<Statement> rest) {
    for (final statement in rest) {
      if (_replaces(statement, variable)) return true;
      if (mentions(statement, variable) || holdsJump(statement)) {
        return false;
      }
    }
    return false;
  }

  /// Whether a closure or a clause of a `try` around [write] may read the
  /// variable it writes.
  ///
  /// The closures are looked for in the whole function that declares the
  /// variable. Where [write] stands in a closure of that function, that
  /// closure mentions the variable, so the write is never judged.
  static bool _mayBeReadUnseen(_Write write) {
    final function = declaringBodyOf(write.write, write.variable);
    if (function == null || isCapturedIn(function, write.variable)) {
      return true;
    }
    for (
      var node = write.write.parent;
      node != null && node != function;
      node = node.parent
    ) {
      if (node is TryStatement && _clausesMention(node, write.variable)) {
        return true;
      }
    }
    return false;
  }

  static bool _clausesMention(TryStatement statement, Element variable) => [
    ...statement.catchClauses,
    ?statement.finallyBlock,
  ].any((clause) => mentions(clause, variable));
}

/// The writes of local variables that [statement] makes and that the rule
/// judges.
List<_Write> _writesOf(Statement statement) => switch (statement) {
  VariableDeclarationStatement(:final variables) when !variables.isLate => [
    for (final declared in variables.variables)
      if (declared.initializer != null)
        if (declared.declaredFragment?.element
            case final LocalVariableElement variable)
          (write: declared, variable: variable.baseElement),
  ],
  ExpressionStatement(:final expression) => [
    if (_plainAssignmentOf(expression) case (final assignment, final variable))
      (write: assignment, variable: variable),
  ],
  _ => const [],
};

/// [expression] and the local variable it assigns, where it is a plain
/// assignment, `=`, of a local variable that is not `late`.
(AssignmentExpression, Element)? _plainAssignmentOf(Expression expression) {
  if (expression is! AssignmentExpression ||
      expression.operator.type != TokenType.EQ) {
    return null;
  }
  final variable = localNamedBy(expression.leftHandSide);
  return variable is LocalVariableElement && !variable.isLate
      ? (expression, variable)
      : null;
}

/// Whether [statement] is a plain assignment of [variable] whose value
/// does not read it.
bool _replaces(Statement statement, Element variable) {
  if (statement is! ExpressionStatement) return false;
  final (assignment, assigned) =
      _plainAssignmentOf(statement.expression) ?? (null, null);
  return assignment != null &&
      assigned == variable &&
      !mentions(assignment.rightHandSide, variable);
}
