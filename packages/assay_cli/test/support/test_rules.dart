/// Rules that exist for tests only.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay/assay.dart';

/// An advisory test rule that reports every top-level function whose name is
/// listed in its `names` rule parameter.
final class ReportNamedFunctions extends Rule {
  /// Creates the rule.
  const ReportNamedFunctions();

  static const _names = StringListRuleParameter(
    name: 'names',
    defaultValue: ['target'],
    description: 'The function names to report.',
  );

  @override
  String get name => 'report_named_functions';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A function has a reported name.';

  @override
  String get howToFix => 'Rename the function.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([_names]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = parameters.valueOf(_names);
    return [
      for (final declaration
          in unit.unit.declarations.whereType<FunctionDeclaration>())
        if (names.contains(declaration.name.lexeme))
          violationAt(unit, declaration),
    ];
  }
}

/// An advisory test rule that reports the name of every top-level variable
/// whose inferred type is `int`.
final class ReportIntVariables extends Rule {
  /// Creates the rule.
  const ReportIntVariables();

  @override
  String get name => 'report_int_variables';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A variable is an int.';

  @override
  String get howToFix => 'Give the variable another type.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final typeProvider = unit.typeProvider;
    return [
      for (final declaration
          in unit.unit.declarations.whereType<TopLevelVariableDeclaration>())
        for (final variable in declaration.variables.variables)
          if (variable.declaredFragment?.element.type == typeProvider.intType)
            violationAt(unit, variable.name),
    ];
  }
}

/// An advisory test rule that reports every file as a whole: a violation
/// with no meaningful line.
final class ReportEveryFile extends Rule {
  /// Creates the rule.
  const ReportEveryFile();

  @override
  String get name => 'report_every_file';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'The file is reported.';

  @override
  String get howToFix => 'Delete the file.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      [
        Violation(
          rule: name,
          file: unit.path,
          range: const ViolationRange(
            startLine: 1,
            startColumn: 1,
            endLine: 1,
            endColumn: 1,
          ),
          message: message,
          howToFix: howToFix,
          isOfWholeFile: true,
        ),
      ];
}
