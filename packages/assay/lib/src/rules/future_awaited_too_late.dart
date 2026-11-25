import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/widget_arguments.dart';

/// Reports a future that is started into a local variable and awaited
/// only after the function has waited for something else:
///
/// ```dart
/// final profile = loadProfile();
/// final settings = await loadSettings();
/// show(await profile, settings);
/// ```
///
/// While the function waits for `loadSettings`, nothing listens to
/// `profile`. If it fails in that time, its error goes to the zone as an
/// uncaught error, which ends a program or reports a crash, and the later
/// `await` gets it once more: a `try` around that `await` does not catch
/// the first. (A probe on the VM showed both.)
///
/// The variable is a local of an `async` function, not `late`, and its
/// value is a call or a creation whose static type is a `Future` of
/// `dart:async`: a future already held elsewhere (`_loading`) may have its
/// listeners. `Future.value` and Flutter's `SynchronousFuture`, which
/// cannot fail, are not judged, and neither is a future whose error is
/// handed to a handler where it is made: by `catchError`, `onError`,
/// `ignore` or a `then` with an `onError`. The first place after the declaration
/// that names the variable must be the operand of an `await`, and an
/// `await` or an `await for` of the function, not of a closure in it,
/// must take effect before it. Any other first use, such as
/// `Future.wait([profile, …])`, `profile.ignore()`, `unawaited(profile)`
/// or a closure that names it, is a way to handle the error and leaves the
/// future alone.
///
/// Nothing on the test side of a project is judged: there an uncaught
/// error fails the test that started the future, as the later `await`
/// would, and tests start work on purpose before they wait for something
/// else (a process before its exit code, a request before its answer).
///
/// A violation covers the name of the variable.
final class FutureAwaitedTooLate extends Rule {
  /// Creates the rule.
  const FutureAwaitedTooLate();

  @override
  String get name => 'future_awaited_too_late';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This future is started here and awaited only after another await: '
      'if it fails while that one waits, its error goes uncaught.';

  @override
  String get howToFix =>
      "Await the futures together, with 'Future.wait' or '(a, b).wait', or "
      'await this one before waiting for anything else.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide(unit.unit.declaredFragment).holds(unit.libraryElement)) {
      return const [];
    }
    final names = <VariableDeclaration>[];
    unit.unit.accept(_LateAwaits(names));
    return [for (final variable in names) violationAt(unit, variable.name)];
  }
}

/// Collects each local future that is awaited only after another `await`.
final class _LateAwaits extends RecursiveAstVisitor<void> {
  _LateAwaits(this._found);

  final List<VariableDeclaration> _found;

  @override
  void visitVariableDeclarationStatement(VariableDeclarationStatement node) {
    final block = node.parent;
    final body = node.thisOrAncestorOfType<FunctionBody>();
    if (block is Block && body != null && body.isAsynchronous) {
      for (final variable in node.variables.variables) {
        if (!node.variables.isLate &&
            _startsFuture(variable.initializer) &&
            _isAwaitedTooLate(variable, block)) {
          _found.add(variable);
        }
      }
    }
    super.visitVariableDeclarationStatement(node);
  }
}

/// Whether [value] starts a future that may fail: a call or a creation of
/// a `Future` of `dart:async`, other than one that cannot fail.
bool _startsFuture(Expression? value) {
  final started = value?.unParenthesized;
  final type = started?.staticType;
  if (type == null || !type.isDartAsyncFuture) return false;
  return switch (started) {
    MethodInvocation(:final methodName, :final argumentList) =>
      methodName.name != 'value' &&
          !_handlesErrors(methodName.name, argumentList),
    FunctionExpressionInvocation() => true,
    InstanceCreationExpression(:final constructorName) =>
      constructorName.name?.name != 'value' &&
          constructorName.type.name.lexeme != 'SynchronousFuture',
    _ => false,
  };
}

/// Whether a call of the method [name] with [arguments] on a future hands
/// its error to a handler: `catchError`, `onError`, `ignore`, or `then`
/// with an `onError`.
bool _handlesErrors(String name, ArgumentList arguments) => switch (name) {
  'catchError' || 'onError' || 'ignore' => true,
  'then' => namedArgumentOf(arguments, 'onError') != null,
  _ => false,
};

/// Whether the first place of [block] after [variable] that names it
/// awaits it, after an `await` of the function, not of a closure in it,
/// took effect.
bool _isAwaitedTooLate(VariableDeclaration variable, Block block) {
  final element = variable.declaredFragment?.element;
  if (element == null) return false;
  final scan = _Scan(element, from: variable.end);
  block.accept(scan);
  final first = scan.firstMention;
  if (first == null || scan.mentionInClosure) return false;
  if (_outsideParentheses(first) is! AwaitExpression) return false;
  return scan.waits.any((effect) => effect <= first.offset);
}

/// The node that [node] stands in, past any parentheses around it.
AstNode? _outsideParentheses(AstNode node) {
  var parent = node.parent;
  while (parent is ParenthesizedExpression) {
    parent = parent.parent;
  }
  return parent;
}

/// Finds, after an offset, the first name of one variable and where the
/// function waits: the end of each `await` and the head of each
/// `await for` outside closures.
final class _Scan extends RecursiveAstVisitor<void> {
  _Scan(this._variable, {required this.from});

  final Element _variable;

  /// The end of the declaration; nothing before it counts.
  final int from;

  SimpleIdentifier? firstMention;

  /// Whether the first mention is inside a closure.
  bool mentionInClosure = false;

  final List<int> waits = [];

  int _closureDepth = 0;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.offset < from || node.element?.baseElement != _variable) return;
    final first = firstMention;
    if (first == null || node.offset < first.offset) {
      firstMention = node;
      mentionInClosure = _closureDepth > 0;
    }
  }

  @override
  void visitAwaitExpression(AwaitExpression node) {
    super.visitAwaitExpression(node);
    if (_closureDepth == 0 && node.offset >= from) waits.add(node.end);
  }

  @override
  void visitForStatement(ForStatement node) {
    if (node.awaitKeyword != null && _closureDepth == 0) {
      waits.add(node.forLoopParts.end);
    }
    super.visitForStatement(node);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    _closureDepth++;
    super.visitFunctionExpression(node);
    _closureDepth--;
  }
}
