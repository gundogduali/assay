import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/pragma_names.dart';

/// Reports a pragma whose name is no name a Dart tool knows but nearly one
/// that it does: `@pragma('vm:entry_point')` for `vm:entry-point`,
/// `@pragma('vm:prefer-inlne')` for `vm:prefer-inline`.
///
/// A compiler ignores a pragma it does not know, without a word. A
/// misspelled `vm:entry-point` lets the compiler of ahead-of-time code
/// drop what native code calls, which then fails at run time; a misspelled
/// inlining pragma asks for nothing.
///
/// A name is reported only when it is not one of the names the tools of
/// the SDK and Flutter know, and it is one of them but for the case of its
/// letters or a `_` for a `-`, or but for one letter (two in a name of
/// twelve characters or more) added, dropped or changed. A name of a pragma
/// that a later toolchain brings is therefore not reported, unless it is
/// that close to a name of today. A name given as anything but one string
/// literal is not judged.
///
/// A violation covers the name and says which name it is close to.
final class MisspelledPragma extends Rule {
  /// Creates the rule.
  const MisspelledPragma();

  @override
  String get name => 'misspelled_pragma';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'No Dart tool knows this pragma, which is nearly the name of one that '
      'they do: an unknown pragma is ignored without a word.';

  @override
  String get howToFix => 'Write the name of the pragma that was meant.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <SimpleStringLiteral>[];
    unit.unit.accept(_PragmaNames(names));
    return [
      for (final name in names)
        if (nearestPragmaName(name.value) case final meant?)
          _naming(violationAt(unit, name), name.value, meant),
    ];
  }

  /// [general] with a message that names [written] and the name [meant]
  /// it is close to.
  static Violation _naming(Violation general, String written, String meant) =>
      Violation(
        rule: general.rule,
        file: general.file,
        range: general.range,
        message:
            "No Dart tool knows the pragma '$written', which is nearly "
            "'$meant': an unknown pragma is ignored without a word.",
        howToFix: "Write '$meant', if that was meant.",
      );
}

/// Collects the name given to each `pragma` of `dart:core` as one string
/// literal, in an annotation or a constant creation.
final class _PragmaNames extends RecursiveAstVisitor<void> {
  _PragmaNames(this._names);

  final List<SimpleStringLiteral> _names;

  @override
  void visitAnnotation(Annotation node) {
    _addFirstOf(node.element, node.arguments);
    super.visitAnnotation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _addFirstOf(node.constructorName.element, node.argumentList);
    super.visitInstanceCreationExpression(node);
  }

  void _addFirstOf(Element? constructor, ArgumentList? arguments) {
    if (constructor is! ConstructorElement) return;
    final owner = constructor.enclosingElement;
    if (owner.name != 'pragma' || !owner.library.isDartCore) return;
    final first = arguments?.arguments.firstOrNull;
    if (first is SimpleStringLiteral) _names.add(first);
  }
}
