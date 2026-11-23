/// Where the fix of `setstate_after_await` adds its `mounted` check, and
/// where it adds none.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/setstate_calls.dart';

/// The statement before which the fix of `setstate_after_await` adds
/// `if (!mounted) return;` for the violation at [site], or `null` where it
/// adds none.
///
/// The check goes before the statement that holds a reported `setState`
/// call: the nearest statement around the call that stands in a block or in
/// a case of a `switch`. Of the reported calls of the function, the first
/// one in source order whose check alone removes the violation at [site]
/// gets it, so the violations after one gap share the check before the
/// first of them, and each gap gets a check of its own. Whether a check
/// removes the violation is asked of the rule itself, once for each
/// statement of a function body, whatever the number of violations in it.
///
/// There is no such statement, and no fix, where the `return` would be
/// wrong or would not compile, see [_mayReturnBefore], and where no single
/// check removes the violation, such as where the gap is in the statement
/// itself: `if (await ready()) setState(…);`.
Statement? checkedStatementFor(FixSite site) {
  final call = _callAt(site);
  final body = call == null ? null : _outermostBodyOf(call);
  if (call == null || body == null) return null;
  return (_checksOf[body] ??= _BodyChecks(body, site.unit)).checkedFor(call);
}

/// What the fix has worked out for each function body, kept with the body
/// so that it is worked out once for all the violations in it.
final _checksOf = Expando<_BodyChecks>();

/// The checks that the fix can add in one function body that stands in no
/// other one: what it works out is kept, so that each walk of the body is
/// made once, however many violations ask.
final class _BodyChecks {
  _BodyChecks(this._body, this._unit)
    : _reported = setStateCallsAfterGap(_body);

  final FunctionBody _body;
  final ResolvedUnit _unit;

  /// The calls that the rule reports in the body, in source order.
  final List<MethodInvocation> _reported;

  /// For each statement before which a check was tried, the calls that are
  /// still reported with it; `null` where no check may stand there.
  final Map<Statement, Set<MethodInvocation>?> _stillReported = {};

  /// The statement before which the check goes for the reported [call], or
  /// `null` where there is none, see [checkedStatementFor].
  Statement? checkedFor(MethodInvocation call) {
    if (!_reported.contains(call)) return null;
    for (final earlier in _reported) {
      if (earlier.offset > call.offset) break;
      final statement = _holdingStatement(earlier);
      if (statement == null) continue;
      final stillReported = _stillReported.putIfAbsent(
        statement,
        () => _mayReturnBefore(statement, _unit)
            ? setStateCallsAfterGap(_body, checkedBefore: {statement}).toSet()
            : null,
      );
      if (stillReported != null && !stillReported.contains(call)) {
        return statement;
      }
    }
    return null;
  }
}

/// The `setState` call whose name is the text at [site], or `null` where
/// the text there is no longer one.
MethodInvocation? _callAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final call = node?.parent;
  return node is SimpleIdentifier &&
          node.offset == site.offset &&
          node.length == site.length &&
          call is MethodInvocation &&
          call.methodName == node
      ? call
      : null;
}

/// The function body around [node] that stands in no other one.
FunctionBody? _outermostBodyOf(AstNode node) {
  FunctionBody? outermost;
  for (AstNode? around = node; around != null; around = around.parent) {
    if (around is FunctionBody) outermost = around;
  }
  return outermost;
}

/// The nearest statement around [call] that stands in a block or in a case
/// of a `switch`, where a statement can be put before it; `null` where the
/// call stands in no such statement of its class member.
Statement? _holdingStatement(MethodInvocation call) {
  for (AstNode? node = call; node != null; node = node.parent) {
    if (node is ClassMember || node is CompilationUnitMember) return null;
    final parent = node.parent;
    if (node is Statement && (parent is Block || parent is SwitchMember)) {
      return node;
    }
  }
  return null;
}

/// Whether `if (!mounted) return;` may stand directly before [statement]
/// in [unit]: the function it is in returns no value, so that leaving it
/// needs none; the statement is in no `finally` block, where a `return`
/// would drop an error on its way; and `mounted` there is the `mounted` of
/// Flutter's `State` that the code stands in.
bool _mayReturnBefore(Statement statement, ResolvedUnit unit) {
  final body = statement.thisOrAncestorOfType<FunctionBody>();
  return body != null &&
      _returnsNothing(body, unit) &&
      !_isInFinallyBlock(statement, body) &&
      _readsOwnMounted(statement, unit);
}

/// Whether a `return;` leaves the function of [body] correctly: the function
/// is a generator, or returns `void` or `Null`, or, when it is asynchronous,
/// a future of one of them. A function that returns a value would need one.
bool _returnsNothing(FunctionBody body, ResolvedUnit unit) {
  if (body.isGenerator) return true;
  final declared = switch (body.parent) {
    FunctionExpression(:final declaredFragment) ||
    MethodDeclaration(:final declaredFragment) => declaredFragment?.element,
    _ => null,
  };
  final returned = declared?.returnType;
  if (returned == null) return false;
  final value = body.isAsynchronous
      ? unit.typeSystem.flatten(returned)
      : returned;
  return value is VoidType || value.isDartCoreNull;
}

/// Whether [statement] stands in a `finally` block of [body].
bool _isInFinallyBlock(Statement statement, FunctionBody body) {
  for (
    AstNode? node = statement;
    node != null && node != body;
    node = node.parent
  ) {
    final parent = node.parent;
    if (parent is TryStatement && parent.finallyBlock == node) return true;
  }
  return false;
}

/// Whether `mounted`, written at [statement] in [unit], reads the `mounted`
/// of Flutter's `State`: the class or mixin around the statement has it as
/// its own, and no declaration of the library, of its imports or of the
/// class member around the statement takes the name.
bool _readsOwnMounted(Statement statement, ResolvedUnit unit) {
  final type = switch (statement.thisOrAncestorMatching(
    (node) => node is ClassDeclaration || node is MixinDeclaration,
  )) {
    ClassDeclaration(:final declaredFragment) => declaredFragment?.element,
    MixinDeclaration(:final declaredFragment) => declaredFragment?.element,
    _ => null,
  };
  final getter = type?.thisType.lookUpGetter(_mounted, unit.libraryElement);
  if (!isFlutterMember(getter, of: _stateClass, named: _mounted)) {
    return false;
  }
  final inLibrary = unit.unit.declaredFragment?.scope.lookup(_mounted);
  if (inLibrary?.getter != null || inLibrary?.setter != null) return false;
  final finder = _MountedDeclarationFinder();
  statement.thisOrAncestorOfType<ClassMember>()?.accept(finder);
  return !finder.found;
}

const _mounted = 'mounted';
const _stateClass = 'State';

/// Finds out whether a part of the code declares something named
/// `mounted`: a local variable, a parameter, a local function, a variable of
/// a pattern, a loop or a catch clause, or a type parameter. In the class
/// member it is in, such a declaration can take the name from the
/// `mounted` of the `State`.
final class _MountedDeclarationFinder extends RecursiveAstVisitor<void> {
  /// Whether the part declares something named `mounted`.
  bool found = false;

  void _note(Token? name) {
    if (name?.lexeme == _mounted) found = true;
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    _note(node.name);
    super.visitVariableDeclaration(node);
  }

  @override
  void visitFormalParameterList(FormalParameterList node) {
    node.parameters.map((parameter) => parameter.name).forEach(_note);
    super.visitFormalParameterList(node);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    _note(node.name);
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitDeclaredIdentifier(DeclaredIdentifier node) {
    _note(node.name);
    super.visitDeclaredIdentifier(node);
  }

  @override
  void visitCatchClauseParameter(CatchClauseParameter node) {
    _note(node.name);
    super.visitCatchClauseParameter(node);
  }

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) {
    _note(node.name);
    super.visitDeclaredVariablePattern(node);
  }

  @override
  void visitTypeParameter(TypeParameter node) {
    _note(node.name);
    super.visitTypeParameter(node);
  }
}
