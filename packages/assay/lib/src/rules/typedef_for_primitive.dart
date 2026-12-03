import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// The classes of `dart:core` whose values an alias gives a name but no
/// type of their own.
const _primitives = {'int', 'double', 'num', 'String', 'bool'};

/// Reports a type alias of an `int`, a `double`, a `num`, a `String` or a
/// `bool`, nullable or not: `typedef OrderId = int;`. An alias is no new
/// type: any `int` is taken where an `OrderId` is asked, and two such
/// aliases, `OrderId` and `CustomerId`, mix without a word from the
/// analyzer.
///
/// An alias of another alias of one of them is one as well. An alias of
/// any other type, of a function type or of a collection is left alone.
///
/// A violation covers the name of the alias, and its message names the
/// alias and the type.
final class TypedefForPrimitive extends Rule {
  /// Creates the rule.
  const TypedefForPrimitive();

  @override
  String get name => 'typedef_for_primitive';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This alias gives a number, a string or a bool another name but no '
      'type of its own, so any such value is taken where the alias is '
      'asked.';

  @override
  String get howToFix =>
      "Make it an extension type, such as 'extension type const "
      "OrderId(int value) {}'.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final aliases = <GenericTypeAlias>[];
    unit.unit.accept(_PrimitiveAliases(aliases));
    return [
      for (final alias in aliases)
        saying(
          violationAt(unit, alias.name),
          message: _messageFor(alias),
          howToFix: _howToFixFor(alias),
        ),
    ];
  }

  static String _messageFor(GenericTypeAlias alias) {
    final name = alias.name.lexeme;
    final type = alias.type.toSource();
    return "'$name' is another name for '$type' and no type of its own, so "
        "any '$type' is taken where '$name' is asked.";
  }

  static String _howToFixFor(GenericTypeAlias alias) {
    final name = alias.name.lexeme;
    final parameters = alias.typeParameters?.toSource() ?? '';
    final type = alias.type.toSource();
    return "Make '$name' an extension type, such as 'extension type const "
        "$name$parameters($type value) {}'.";
  }
}

/// Collects each type alias of a number, a string or a bool of `dart:core`.
final class _PrimitiveAliases extends RecursiveAstVisitor<void> {
  _PrimitiveAliases(this._aliases);

  final List<GenericTypeAlias> _aliases;

  @override
  void visitGenericTypeAlias(GenericTypeAlias node) {
    final aliased = node.type.type;
    if (aliased is InterfaceType &&
        aliased.element.library.isDartCore &&
        _primitives.contains(aliased.element.name)) {
      _aliases.add(node);
    }
    super.visitGenericTypeAlias(node);
  }
}
