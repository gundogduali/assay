import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/conditions_around.dart';
import 'package:assay/src/rules/enum_keyed_maps.dart';
import 'package:assay/src/rules/same_code.dart';

/// Reports a lookup that asserts an entry is there in a map whose keys are
/// constants of one enum and that leaves some of them out:
/// `_labels[status]!`, where `_labels` has no entry for `Status.archived`.
/// For each left-out constant the `!` throws.
///
/// The map is a literal whose every key is a constant of one enum, held
/// by a variable that nothing changes: a `const` one, or a `final` local,
/// private field or private top-level variable of a library of one file
/// that is only read, through an index or a member that only reads, in
/// the file. A sparse map read with `?? fallback` or tested with
/// `containsKey` is a sound design and is not reported.
///
/// The lookup asserts the entry with a `!` after it, or a cast to a type
/// that is not nullable. Its key is reported where it can be any value of
/// the enum, or a missing one for certain:
///
/// - a constant of the enum that the map leaves out;
/// - a parameter of a function or a method, or a field or a getter, of
///   the enum type: its type allows every value;
/// - the variable of a `for` over the enum's `values`, or a parameter of a
///   function literal handed directly to a method of the enum's `values`.
///
/// Any other key, a local variable that holds what something gave, is not
/// judged. A lookup under a condition that names the key or the map, a
/// `case` of a switch on the key, or after an `if` of the same block that
/// names it, is not reported: the condition may leave out the missing
/// constants.
///
/// A violation covers the lookup and names the missing constants. Where
/// the lookup is asserted with a `!`, it takes over the violation of
/// `avoid_non_null_assertion` at that `!`, so that the place carries one
/// violation: this one, which says why the `!` throws.
final class IncompleteEnumMapLookup extends Rule {
  /// Creates the rule.
  const IncompleteEnumMapLookup();

  @override
  String get name => 'incomplete_enum_map_lookup';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This asserts an entry is there in a map keyed by an enum that leaves '
      'some of its constants out, so it throws for each of them.';

  @override
  String get howToFix =>
      'Give the map an entry for every constant, or use an exhaustive '
      'switch on the value instead of the map.';

  @override
  Set<String> get takesOver => const {'avoid_non_null_assertion'};

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final maps = incompleteEnumMapsOf(unit);
    if (maps.isEmpty) return const [];
    final lookups = <(IndexExpression, EnumKeyedMap)>[];
    unit.unit.accept(_AssertedLookups(maps, lookups));
    return [
      for (final (lookup, map) in lookups)
        _naming(
          violationAt(unit, lookup),
          map,
          takesOverAt: switch (_bangAfter(lookup)) {
            final bang? => violationAt(unit, bang).range,
            null => null,
          },
        ),
    ];
  }

  /// [general] with a message that names the map and its missing keys, and
  /// that takes over the violation at [takesOverAt].
  Violation _naming(
    Violation general,
    EnumKeyedMap map, {
    required ViolationRange? takesOverAt,
  }) {
    final enumName = map.enumeration.name ?? '';
    final names = [
      for (final constant in map.missing.take(_namedAtMost))
        "'$enumName.${constant.name ?? ''}'",
    ];
    final rest = map.missing.length - names.length;
    final more = rest > 0 ? ' and $rest more' : '';
    return Violation(
      rule: general.rule,
      file: general.file,
      range: general.range,
      message:
          "'${map.name}' has no entry for ${names.join(', ')}$more, so this "
          'lookup throws for them.',
      howToFix: howToFix,
      takesOverAt: takesOverAt,
    );
  }
}

/// How many missing constants a message names; it counts the others.
const _namedAtMost = 3;

/// Collects each lookup in one of the maps that asserts an entry is there
/// for a key that may be missing.
final class _AssertedLookups extends RecursiveAstVisitor<void> {
  _AssertedLookups(this._maps, this._found);

  final Map<Element, EnumKeyedMap> _maps;
  final List<(IndexExpression, EnumKeyedMap)> _found;

  @override
  void visitIndexExpression(IndexExpression node) {
    final target = node.target;
    final map = target == null ? null : _maps[variableNamedBy(target)];
    if (target != null &&
        map != null &&
        !node.inSetterContext() &&
        _isAsserted(node) &&
        _mayMiss(node.index, map) &&
        !_isGuarded(node, target)) {
      _found.add((node, map));
    }
    super.visitIndexExpression(node);
  }
}

/// Whether the value of [lookup] is asserted to be there: a `!` follows
/// it, or a cast to a type that is not nullable.
bool _isAsserted(IndexExpression lookup) =>
    switch (_outsideParentheses(lookup)) {
      PostfixExpression(:final operator) => operator.type == TokenType.BANG,
      AsExpression(:final type) =>
        type.type?.nullabilitySuffix == NullabilitySuffix.none &&
            type.type is! DynamicType,
      _ => false,
    };

/// The `!` that follows [lookup], or `null` where none does.
Token? _bangAfter(IndexExpression lookup) =>
    switch (_outsideParentheses(lookup)) {
      PostfixExpression(:final operator) when operator.type == TokenType.BANG =>
        operator,
      _ => null,
    };

/// What [lookup] stands in, outside the parentheses around it.
AstNode? _outsideParentheses(IndexExpression lookup) {
  var parent = lookup.parent;
  while (parent is ParenthesizedExpression) {
    parent = parent.parent;
  }
  return parent;
}

/// Whether [key] may be a constant that [map] leaves out.
bool _mayMiss(Expression key, EnumKeyedMap map) {
  final constant = enumConstantNamedBy(key);
  if (constant != null) return map.missing.contains(constant);
  final type = key.staticType;
  if (type is! InterfaceType ||
      type.element != map.enumeration ||
      type.nullabilitySuffix != NullabilitySuffix.none) {
    return false;
  }
  return _rangesOverAll(key.unParenthesized, map.enumeration);
}

/// Whether [key] can hold any value of [enumeration].
bool _rangesOverAll(Expression key, EnumElement enumeration) => switch (key) {
  SimpleIdentifier(:final element) => switch (element) {
    FormalParameterElement() => _isParameterOverAll(key, enumeration),
    LocalVariableElement() => _isLoopOverValues(key, enumeration),
    PropertyAccessorElement() => true,
    _ => false,
  },
  PrefixedIdentifier(:final identifier) =>
    identifier.element is PropertyAccessorElement,
  PropertyAccess(:final propertyName) =>
    propertyName.element is PropertyAccessorElement,
  _ => false,
};

/// Whether the parameter [key] names can hold any value: it is one of a
/// declared function or method, or of a function literal handed directly
/// to a method of `values` of [enumeration].
bool _isParameterOverAll(SimpleIdentifier key, EnumElement enumeration) {
  final declaration = _declarationOf(key);
  final function = declaration?.thisOrAncestorOfType<FunctionExpression>();
  if (declaration == null || function == null) return true;
  if (function.parent is FunctionDeclaration) return true;
  final call = function.parent?.parent;
  return call is MethodInvocation && _isValuesOf(call.realTarget, enumeration);
}

/// Whether [key] names the variable of a `for` over `values` of
/// [enumeration].
bool _isLoopOverValues(SimpleIdentifier key, EnumElement enumeration) {
  final declaration = _declarationOf(key);
  final parts = declaration?.parent;
  return parts is ForEachPartsWithDeclaration &&
      _isValuesOf(parts.iterable, enumeration);
}

/// The declaration in the file of what [name] names, or `null`.
AstNode? _declarationOf(SimpleIdentifier name) {
  final fragment = name.element?.firstFragment;
  final offset = fragment?.nameOffset;
  if (offset == null) return null;
  final unit = name.thisOrAncestorOfType<CompilationUnit>();
  return unit
      ?.nodeCovering(offset: offset)
      ?.thisOrAncestorMatching(
        (node) => node is FormalParameter || node is DeclaredIdentifier,
      );
}

/// Whether [expression] is `values` of [enumeration].
bool _isValuesOf(Expression? expression, EnumElement enumeration) {
  final element = switch (expression?.unParenthesized) {
    PrefixedIdentifier(:final identifier) => identifier.element,
    PropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  return element is PropertyAccessorElement &&
      element.name == 'values' &&
      element.enclosingElement == enumeration;
}

/// Whether a condition around [lookup], or an `if` before it in a block
/// around it, names its key or [map]: it may leave the missing constants
/// out.
bool _isGuarded(IndexExpression lookup, Expression map) {
  final named = [lookup.index, map];
  AstNode child = lookup;
  for (
    var parent = child.parent;
    parent != null && parent is! CompilationUnit;
    child = parent, parent = parent.parent
  ) {
    final tests = _testsAround(parent, child);
    if (tests.any((test) => named.any((name) => _names(test, name)))) {
      return true;
    }
  }
  return false;
}

/// The conditions that [parent] tests before [child] runs: of an `if`, a
/// loop, a conditional, `&&` and `||`, the value of a switch, and each
/// `if` that stands before [child] in a block.
Iterable<AstNode> _testsAround(AstNode parent, AstNode child) =>
    switch (parent) {
      SwitchStatement(:final expression) => [expression],
      SwitchExpression(:final expression) => [expression],
      IfStatement(caseClause: _?, :final expression)
          when !identical(child, expression) =>
        [expression],
      Block(:final statements) => [
        for (final statement in statements.takeWhile(
          (statement) => !identical(statement, child),
        ))
          if (statement is IfStatement) statement.expression,
      ],
      _ => [?conditionOver(parent, child)],
    };

/// Whether [test] holds the code [name].
bool _names(AstNode test, Expression name) {
  final finder = _CodeFinder(name.unParenthesized);
  test.accept(finder);
  return finder.found;
}

/// Finds an expression that is the same code as one it is given.
final class _CodeFinder extends GeneralizingAstVisitor<void> {
  _CodeFinder(this._code);

  final Expression _code;

  bool found = false;

  @override
  void visitExpression(Expression node) {
    if (found) return;
    if (sameCode(node, _code)) {
      found = true;
      return;
    }
    super.visitExpression(node);
  }
}
