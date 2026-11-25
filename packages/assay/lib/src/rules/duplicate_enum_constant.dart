import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/same_code.dart';

/// Reports a constant of an enum that is made exactly as an earlier
/// constant of the same enum: `posts('/users')` after `users('/users')`.
/// The two differ in nothing but their name and their index, so every
/// field, getter and method gives the same for both, and a lookup by a
/// field, `values.firstWhere((e) => e.path == path)`, never finds the
/// later one.
///
/// Two constants are alike when they call the same constructor with the
/// same type arguments and the same arguments, written as the same code
/// with the same meaning: each positional argument at its place and each
/// named argument by its name, in any order. A constant with no arguments
/// is not compared: the values of a plain enum are alike by design. Values
/// that are equal but written differently, `8` and `4 + 4`, are not
/// reported.
///
/// Reported only where the arguments tell the constants apart otherwise:
/// the enum has three constants or more, and this is the one pair of them
/// made alike. Where arguments repeat more often, as in levels, sizes or
/// flags that constants share by design (`small(8)`, `gap(8)`, …), the
/// name and the index are what tell the constants apart, and nothing is
/// reported.
///
/// A violation covers the name of the later constant and names the
/// earlier one.
final class DuplicateEnumConstant extends Rule {
  /// Creates the rule.
  const DuplicateEnumConstant();

  @override
  String get name => 'duplicate_enum_constant';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This enum constant is made with the same arguments as an earlier '
      'one, so the two differ only in name and index.';

  @override
  String get howToFix =>
      'Give the constant the arguments it was meant to have, or drop it and '
      'use the earlier one.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final pairs = <(EnumConstantDeclaration, EnumConstantDeclaration)>[];
    unit.unit.accept(_AlikeConstants(pairs));
    return [
      for (final (earlier, later) in pairs)
        _naming(violationAt(unit, later.name), earlier.name.lexeme),
    ];
  }

  /// [general] with a message that names the constant [earlier].
  Violation _naming(Violation general, String earlier) => Violation(
    rule: general.rule,
    file: general.file,
    range: general.range,
    message:
        'This enum constant is made with the same arguments as '
        "'$earlier', so the two differ only in name and index.",
    howToFix:
        'Give the constant the arguments it was meant to have, or drop it '
        "and use '$earlier'.",
  );
}

/// How many constants an enum has at least for its arguments to tell them
/// apart.
const _fewestJudged = 3;

/// Collects each constant of an enum that is made as an earlier one, with
/// the first of the earlier ones.
final class _AlikeConstants extends RecursiveAstVisitor<void> {
  _AlikeConstants(this._pairs);

  final List<(EnumConstantDeclaration, EnumConstantDeclaration)> _pairs;

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    final constants = node.body.constants;
    final pairs = <(EnumConstantDeclaration, EnumConstantDeclaration)>[];
    for (var index = 1; index < constants.length; index++) {
      final later = constants[index];
      final earlier = constants
          .take(index)
          .where((constant) => _areAlike(constant, later))
          .firstOrNull;
      if (earlier != null) pairs.add((earlier, later));
    }
    // Arguments that repeat more than once in an enum are values that
    // constants share by design, not names that tell them apart.
    if (pairs.length == 1 && constants.length >= _fewestJudged) {
      _pairs.addAll(pairs);
    }
    super.visitEnumDeclaration(node);
  }
}

/// Whether the constants [a] and [b], each with arguments, are made alike.
bool _areAlike(EnumConstantDeclaration a, EnumConstantDeclaration b) {
  final first = a.arguments;
  final second = b.arguments;
  if (first == null || second == null || first.argumentList.arguments.isEmpty) {
    return false;
  }
  return first.constructorSelector?.name.name ==
          second.constructorSelector?.name.name &&
      _sameOrNone(first.typeArguments, second.typeArguments) &&
      _sameArguments(first.argumentList, second.argumentList);
}

bool _sameOrNone(AstNode? a, AstNode? b) =>
    a == null ? b == null : b != null && sameCode(a, b);

/// Whether [a] and [b] give the same code for each positional parameter
/// and for each named one.
bool _sameArguments(ArgumentList a, ArgumentList b) {
  final first = _byPlace(a);
  final second = _byPlace(b);
  if (first.length != second.length) return false;
  for (final MapEntry(:key, :value) in first.entries) {
    final other = second[key];
    if (other == null || !sameCode(value, other)) return false;
  }
  return true;
}

/// The arguments of [list], each by its name or by its place among the
/// positional ones.
Map<Object, Expression> _byPlace(ArgumentList list) {
  final byPlace = <Object, Expression>{};
  var place = 0;
  for (final argument in list.arguments) {
    final key = argument is NamedArgument ? argument.name.lexeme : place++;
    byPlace[key] = argument.argumentExpression;
  }
  return byPlace;
}
