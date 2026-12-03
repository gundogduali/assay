import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/same_code.dart';

/// The methods of the lists, sets and maps of the SDK that change the
/// collection they are called on.
const _changing = {
  'sort',
  'shuffle',
  'add',
  'addAll',
  'insert',
  'insertAll',
  'remove',
  'removeAt',
  'removeLast',
  'removeWhere',
  'retainWhere',
  'removeRange',
  'removeAll',
  'retainAll',
  'clear',
  'fillRange',
  'setAll',
  'setRange',
  'replaceRange',
  'putIfAbsent',
  'update',
  'updateAll',
  'addEntries',
};

/// Reports a cascade that changes a collection the code already holds and
/// whose value is then used as if it were a new collection:
/// `final sorted = items..sort();`. The cascade gives the same collection,
/// so `sorted` and `items` are one list, and `items` is sorted as well.
///
/// The target of the cascade is a list, a set or a map read from a
/// variable, a field, a parameter or a property, also through a `!`; a
/// collection literal, a constructor call or a method call such as
/// `toList()`, which give a fresh collection, are left alone, and so is a
/// local variable that one of them initializes and nothing assigns again:
/// the function fills a collection of its own, and gives it away changed,
/// as `return names..sort();` does. A section changes it where it calls
/// on the target itself one of the methods of the SDK that change a
/// collection in place, such as `sort`, `add`, `remove`, `clear` or
/// `putIfAbsent`, or assigns to an index of it; `..[0].add(item)` changes
/// an element of the target, and not the target. The value is used as a new
/// one where it initializes a variable, is assigned to another variable,
/// is returned, also by the arrow body of a function that returns a value,
/// or is passed as an argument. A cascade that is a statement of its own is
/// left alone, and so is a cascade on a parameter of the function literal
/// whose result it is, the collection the caller gave it to fill and give
/// back: `(sum, item) => sum..add(item)` given to `fold`.
///
/// A violation covers the cascade. Its fix copies the target into a
/// literal of its kind and keeps the cascade, `[...items]..sort()`, where
/// the target is a `List`, a `Set` or a `Map` of `dart:core` and the cascade
/// is not null-aware.
final class MutatingCascadeAssigned extends Rule {
  /// Creates the rule.
  const MutatingCascadeAssigned();

  @override
  String get name => 'mutating_cascade_assigned';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This cascade changes the collection it is called on and gives that '
      'same collection, not a new one, so the source is changed as well.';

  @override
  String get howToFix =>
      "Copy the collection first, '[...items]..sort()', or change it in a "
      'statement of its own.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Copy the collection before changing it',
    write: _copy,
    isAvailableAt: _isCopyable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final fresh = _FreshLocals();
    unit.unit.accept(fresh);
    final cascades = <CascadeExpression>[];
    unit.unit.accept(_SharedCascades(cascades, fresh.locals));
    return [for (final cascade in cascades) violationAt(unit, cascade)];
  }
}

/// Collects each cascade that changes a collection the code already holds
/// and gives it where a new one is taken.
final class _SharedCascades extends RecursiveAstVisitor<void> {
  _SharedCascades(this._cascades, this._fresh);

  final List<CascadeExpression> _cascades;

  /// The local variables that hold a fresh collection.
  final Set<Element> _fresh;

  @override
  void visitCascadeExpression(CascadeExpression node) {
    final target = _heldCollection(node.target);
    if (target != null &&
        !(target is SimpleIdentifier && _fresh.contains(target.element)) &&
        node.cascadeSections.any(_changesTarget) &&
        _isTakenAsNew(node, target) &&
        !_isResultOfOwnParameter(node, target)) {
      _cascades.add(node);
    }
    super.visitCascadeExpression(node);
  }
}

/// [target] without its parentheses and its `!`, where it reads a list, a
/// set or a map the code already holds: a variable, a field, a parameter or
/// a property. `null` for any other target.
Expression? _heldCollection(Expression target) {
  var read = target.unParenthesized;
  while (read is PostfixExpression && read.operator.type == TokenType.BANG) {
    read = read.operand.unParenthesized;
  }
  final isRead = switch (read) {
    SimpleIdentifier() || PrefixedIdentifier() => true,
    PropertyAccess(:final target) => target != null,
    _ => false,
  };
  return isRead && _isChangeableCollection(read.staticType) ? read : null;
}

/// Collects the local variables of a unit that hold a fresh collection: a
/// literal, a constructor call or a call, also awaited or the target of a
/// cascade, initializes them, and nothing assigns them again.
final class _FreshLocals extends RecursiveAstVisitor<void> {
  final Set<Element> locals = {};
  final Set<Element> _assigned = {};

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element is LocalVariableElement &&
        !_assigned.contains(element) &&
        _isFresh(node.initializer)) {
      locals.add(element);
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final written = node.writeElement;
    if (written is LocalVariableElement) {
      _assigned.add(written);
      locals.remove(written);
    }
    super.visitAssignmentExpression(node);
  }

  /// Whether [value] gives a fresh collection.
  static bool _isFresh(Expression? value) => switch (value?.unParenthesized) {
    TypedLiteral() ||
    InstanceCreationExpression() ||
    MethodInvocation() ||
    FunctionExpressionInvocation() => true,
    AwaitExpression(:final expression) => _isFresh(expression),
    CascadeExpression(:final target) => _isFresh(target),
    _ => false,
  };
}

/// Whether [type] is a list, a set or a map of `dart:core`, or a type that
/// implements one.
bool _isChangeableCollection(DartType? type) {
  if (type is! InterfaceType) return false;
  bool isOne(InterfaceType type) =>
      type.isDartCoreList || type.isDartCoreSet || type.isDartCoreMap;
  return isOne(type) || type.allSupertypes.any(isOne);
}

/// Whether [section], a section of a cascade, changes its target in place:
/// it calls a method of the SDK that does on the target itself, or assigns
/// to an index of the target. A section that changes something it reads
/// from the target, `..[0].add(item)` or `..first.sort()`, leaves the
/// target as it was.
bool _changesTarget(Expression section) => switch (section) {
  MethodInvocation(:final methodName, isCascaded: true) =>
    _changing.contains(methodName.name) &&
        (methodName.element?.library?.isInSdk ?? false),
  AssignmentExpression(:final leftHandSide) =>
    leftHandSide is IndexExpression && leftHandSide.isCascaded,
  _ => false,
};

/// Whether [cascade] is the result of a function literal and [target], what
/// it changes, a parameter of that literal: the collection the caller gave
/// it to fill and give back, as the callbacks of `fold` and of `update` of
/// a map do.
bool _isResultOfOwnParameter(CascadeExpression cascade, Expression target) {
  final parameter = target is SimpleIdentifier ? target.element : null;
  if (parameter is! FormalParameterElement) return false;
  AstNode outer = cascade;
  while (outer.parent is ParenthesizedExpression) {
    outer = outer.parent ?? outer;
  }
  final body = switch (outer.parent) {
    final ExpressionFunctionBody body => body,
    final ReturnStatement statement =>
      statement.thisOrAncestorOfType<FunctionBody>(),
    _ => null,
  };
  final function = body?.parent;
  return function is FunctionExpression &&
      function.parent is! FunctionDeclaration &&
      (function.parameters?.parameters.any(
            (declared) => declared.declaredFragment?.element == parameter,
          ) ??
          false);
}

/// Whether the value of [cascade], whose target reads [held], is taken
/// where a new collection is: a variable it initializes, another variable
/// it is assigned to, a return of a value, or an argument.
bool _isTakenAsNew(CascadeExpression cascade, Expression held) {
  AstNode child = cascade;
  var parent = cascade.parent;
  while (parent is ParenthesizedExpression) {
    child = parent;
    parent = parent.parent;
  }
  return switch (parent) {
    VariableDeclaration() || ReturnStatement() || ArgumentList() => true,
    NamedArgument(parent: ArgumentList()) => true,
    AssignmentExpression(:final leftHandSide, :final rightHandSide) =>
      rightHandSide == child && !sameCode(leftHandSide, held),
    ExpressionFunctionBody() => _returnsValue(parent),
    _ => false,
  };
}

/// Whether the function of [body] returns a value: its return type is not
/// `void`, and where it is a function literal passed as an argument, the
/// parameter does not take a function that returns `void` either.
bool _returnsValue(ExpressionFunctionBody body) {
  final returned = switch (body.parent) {
    final FunctionExpression literal when !_isVoidCallback(literal) =>
      literal.staticType,
    MethodDeclaration(:final declaredFragment?) =>
      declaredFragment.element.type,
    _ => null,
  };
  return returned is FunctionType && returned.returnType is! VoidType;
}

/// Whether [literal] is passed as an argument to a parameter that takes a
/// function that returns `void`.
bool _isVoidCallback(FunctionExpression literal) {
  final parameter = switch (literal.parent) {
    final NamedArgument named => named.correspondingParameter,
    ArgumentList() => literal.correspondingParameter,
    _ => null,
  };
  final type = parameter?.type;
  return type is FunctionType && type.returnType is VoidType;
}

/// The cascade of the violation at [site] with the collection literal its
/// target is copied into, or `null` where the fix does not apply: the
/// target is not a `List`, a `Set` or a `Map` of `dart:core`, or the
/// cascade is null-aware.
(Expression, String)? _copyAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! CascadeExpression || node.isNullAware) return null;
  final target = node.target;
  final type = target.staticType;
  if (type is! InterfaceType) return null;
  final text = site.unit.content.substring(target.offset, target.end);
  if (type.isDartCoreList) return (target, '[...$text]');
  if (type.isDartCoreSet || type.isDartCoreMap) return (target, '{...$text}');
  return null;
}

bool _isCopyable(FixSite site) => _copyAt(site) != null;

void _copy(FixSite site, DartFileEditBuilder builder) {
  if (_copyAt(site) case (final target, final copy)) {
    builder.addSimpleReplacement(
      SourceRange(target.offset, target.length),
      copy,
    );
  }
}
