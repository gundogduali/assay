import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/element/element.dart';

/// An expression that is a chain of names: `a`, `a.b`, `this.a.b`.
///
/// Two chains are the same expression when they have the same names and
/// their first names are the same declaration. A leading `this.` and
/// parentheses make no difference.
///
/// A bare `this` is a chain only where it is asked for: a chain without
/// names, whose first is the declaration around it.
final class NameChain {
  const NameChain._(this.names, this._first);

  /// The names of the chain, without a leading `this`.
  final List<String> names;

  /// What the first name of the chain refers to. It tells a field from a
  /// local variable of the same name. For a bare `this`, the class, mixin,
  /// enum, extension or extension type that `this` is an instance of.
  final Element _first;

  /// The chain that [expression] is, or `null` when it is anything else: a
  /// call, a lookup, a null-aware access, an assertion.
  ///
  /// With [orThis], a bare `this` is a chain as well. It is the same chain
  /// as every other bare `this` in the same declaration, and as nothing
  /// else, and no assignment changes it.
  static NameChain? of(Expression expression, {bool orThis = false}) {
    if (orThis && expression.unParenthesized is ThisExpression) {
      final around = expression
          .thisOrAncestorOfType<CompilationUnitMember>()
          ?.declaredFragment
          ?.element;
      return around == null ? null : NameChain._(const [], around);
    }
    final identifiers = <SimpleIdentifier>[];
    if (!_addNames(expression, identifiers)) return null;
    final first = identifiers.first.element?.baseElement;
    if (first == null) return null;
    return NameChain._([
      for (final identifier in identifiers) identifier.name,
    ], first);
  }

  static bool _addNames(Expression expression, List<SimpleIdentifier> names) {
    switch (expression.unParenthesized) {
      case final SimpleIdentifier identifier:
        names.add(identifier);
      case PrefixedIdentifier(:final prefix, :final identifier):
        names
          ..add(prefix)
          ..add(identifier);
      case PropertyAccess(:final target?, :final operator, :final propertyName)
          when operator.type == TokenType.PERIOD:
        if (target.unParenthesized is! ThisExpression &&
            !_addNames(target, names)) {
          return false;
        }
        names.add(propertyName);
      default:
        return false;
    }
    return true;
  }

  /// What the first name of the chain refers to.
  Element get first => _first;

  /// Whether [other] is the same chain: the same names, of which the first
  /// refers to the same declaration.
  bool isSameAs(NameChain other) => _isSameAs(other);

  /// The names of the chain that the target [target] of an assignment is,
  /// or `null` when it is no chain of names.
  ///
  /// This reads more targets as a chain than [of] does, because an
  /// assignment that is taken for one breaks a guard: `a?.b`, `a!.b` and the
  /// `..b` of a cascade on `a` are all read as `a.b`.
  static List<String>? namesOfTarget(Expression target) {
    final names = <String>[];
    return _addTargetNames(target, names) ? names : null;
  }

  static bool _addTargetNames(Expression expression, List<String> names) {
    switch (expression.unParenthesized) {
      case SimpleIdentifier(:final name):
        names.add(name);
      case PrefixedIdentifier(:final prefix, :final identifier):
        names
          ..add(prefix.name)
          ..add(identifier.name);
      case PropertyAccess(:final realTarget, :final propertyName):
        if (realTarget.unParenthesized is! ThisExpression &&
            !_addTargetNames(realTarget, names)) {
          return false;
        }
        names.add(propertyName.name);
      case PostfixExpression(:final operand, :final operator)
          when operator.type == TokenType.BANG:
        return _addTargetNames(operand, names);
      default:
        return false;
    }
    return true;
  }

  /// The test `this != null` in [condition]: the condition itself, or one
  /// of the operands of a chain of `&&`. The last one, when there are
  /// several.
  BinaryExpression? notNullTestIn(Expression? condition) =>
      _testIn(condition, comparison: .BANG_EQ, joining: .AMPERSAND_AMPERSAND);

  /// The test `this == null` in [condition]: the condition itself, or one
  /// of the operands of a chain of `||`. The last one, when there are
  /// several.
  BinaryExpression? nullTestIn(Expression condition) =>
      _testIn(condition, comparison: .EQ_EQ, joining: .BAR_BAR);

  BinaryExpression? _testIn(
    Expression? condition, {
    required TokenType comparison,
    required TokenType joining,
  }) {
    final expression = condition?.unParenthesized;
    if (expression is! BinaryExpression) return null;
    final type = expression.operator.type;
    if (type == joining) {
      return _testIn(
            expression.rightOperand,
            comparison: comparison,
            joining: joining,
          ) ??
          _testIn(
            expression.leftOperand,
            comparison: comparison,
            joining: joining,
          );
    }
    if (type != comparison) return null;
    final compared = switch ((
      expression.leftOperand.unParenthesized,
      expression.rightOperand.unParenthesized,
    )) {
      (NullLiteral(), final other) || (final other, NullLiteral()) => other,
      _ => null,
    };
    if (compared == null) return null;
    return _isSameAs(NameChain.of(compared, orThis: names.isEmpty))
        ? expression
        : null;
  }

  bool _isSameAs(NameChain? other) =>
      other != null &&
      other._first == _first &&
      _startsWith(other.names) &&
      other.names.length == names.length;

  /// Whether the chain is [prefix] or goes on from it: `a.b.c` starts with
  /// `a`, with `a.b` and with `a.b.c`.
  bool _startsWith(List<String> prefix) {
    if (prefix.length > names.length) return false;
    for (var index = 0; index < prefix.length; index++) {
      if (prefix[index] != names[index]) return false;
    }
    return true;
  }

  /// Whether an assignment to the chain of the names [target] can change the
  /// value of this chain: the target is the chain itself or a part it starts
  /// with.
  bool isChangedByAssigning(List<String> target) => _startsWith(target);
}
