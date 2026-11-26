/// Rules that exist for tests only.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/source/source_range.dart';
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

/// A blocking test rule of security that reports the name of every
/// top-level function named `trustEveryone`, with the security class of a
/// certificate check switched off: CWE-295, M5, 8.1.
final class ReportTrustingFunctions extends Rule {
  /// Creates the rule.
  const ReportTrustingFunctions();

  @override
  String get name => 'report_trusting_functions';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A function trusts every certificate.';

  @override
  String get howToFix => 'Check the certificate.';

  @override
  SecurityClass get security => const SecurityClass([295], MobileRisk.m5, 8.1);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      [
        for (final declaration
            in unit.unit.declarations.whereType<FunctionDeclaration>())
          if (declaration.name.lexeme == 'trustEveryone')
            violationAt(unit, declaration.name),
      ];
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

/// An advisory test rule with a fix: it reports the name of every top-level
/// variable declared with `var` whose inferred type is `int`, and its fix
/// declares the variable list with `num` in the place of `var`.
///
/// The fixes of two variables of one list write the same edit: they replace
/// the same keyword with the same type, which is applied once.
final class DeclareIntsAsNum extends Rule {
  /// Creates the rule, whose fix is the one [write] writes, or the one
  /// described above unless given, and is available where [isAvailableAt]
  /// says, or for every violation unless given.
  const DeclareIntsAsNum({
    FixWriter write = _declareAsNum,
    FixAvailability isAvailableAt = _everywhere,
  }) : _write = write,
       _isAvailableAt = isAvailableAt;

  final FixWriter _write;
  final FixAvailability _isAvailableAt;

  static bool _everywhere(FixSite _) => true;

  @override
  String get name => 'declare_ints_as_num';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A variable is an int.';

  @override
  String get howToFix => 'Declare it as a num.';

  @override
  RuleFix get fix => RuleFix(
    description: 'Declare the variables as num',
    write: _write,
    isAvailableAt: _isAvailableAt,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final typeProvider = unit.typeProvider;
    return [
      for (final declaration
          in unit.unit.declarations.whereType<TopLevelVariableDeclaration>())
        if (declaration.variables.keyword?.lexeme == 'var')
          for (final variable in declaration.variables.variables)
            if (variable.declaredFragment?.element.type == typeProvider.intType)
              violationAt(unit, variable.name),
    ];
  }

  static void _declareAsNum(FixSite site, DartFileEditBuilder builder) {
    if (keywordAt(site) case final keyword?) {
      builder.addSimpleReplacement(
        SourceRange(keyword.offset, keyword.length),
        'num',
      );
    }
  }

  /// The keyword `var` of the variable list that the violation at [site]
  /// is a name of, or `null` where there is none.
  static Token? keywordAt(FixSite site) {
    for (final declaration
        in site.unit.unit.declarations
            .whereType<TopLevelVariableDeclaration>()) {
      final variables = declaration.variables;
      if (variables.offset <= site.offset && site.end <= variables.end) {
        return variables.keyword;
      }
    }
    return null;
  }
}

/// A fix of [DeclareIntsAsNum] that breaks the file: it writes `nmu`, a
/// type that does not exist, in the place of `var`.
void declareAsMisspeltType(FixSite site, DartFileEditBuilder builder) {
  if (DeclareIntsAsNum.keywordAt(site) case final keyword?) {
    builder.addSimpleReplacement(
      SourceRange(keyword.offset, keyword.length),
      'nmu',
    );
  }
}

/// A fix of [DeclareIntsAsNum] that declares the list with `num` for its
/// first variable and with `Object` for any other, so that the fixes of two
/// variables of one list overlap: they replace the same keyword with
/// different types. Once one of them is applied, neither variable is an
/// `int` any more.
void declareAsNumOrObject(FixSite site, DartFileEditBuilder builder) {
  if (DeclareIntsAsNum.keywordAt(site) case final keyword?) {
    final isFirst = keyword.next?.offset == site.offset;
    builder.addSimpleReplacement(
      SourceRange(keyword.offset, keyword.length),
      isFirst ? 'num' : 'Object',
    );
  }
}

/// A fix of [DeclareIntsAsNum] that writes nothing.
void writeNothing(FixSite _, DartFileEditBuilder _) {}

/// A fix of [DeclareIntsAsNum] that throws.
void throwInstead(FixSite _, DartFileEditBuilder _) =>
    throw StateError('A defect of the fix.');

/// Where the fix of [DeclareIntsAsNum] is available: for a variable of a
/// list whose first variable is not named `kept`.
bool exceptForKept(FixSite site) =>
    DeclareIntsAsNum.keywordAt(site)?.next?.lexeme != 'kept';

/// Where the fix of [DeclareIntsAsNum] is available: it throws instead of
/// saying.
bool throwInsteadOfSaying(FixSite _) =>
    throw StateError('A defect of the fix.');
