import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import 'support/rule_harness.dart';

void main() {
  group('the rule-test harness', () {
    test('runs a rule on source text and returns its violations', () async {
      final violations = await violationsOf(const _ReportNamedFunctions(), '''
void target() {}
''');

      expect(violations, [
        isViolationOf(
          'report_named_functions',
          startLine: 1,
          startColumn: 1,
          endLine: 1,
          endColumn: 17,
        ),
      ]);
    });

    test('hands the rule its default rule parameters', () async {
      final violations = await violationsOf(const _ReportNamedFunctions(), '''
void other() {}
''');

      expect(violations, isEmpty);
    });

    test('hands the rule the rule parameters of the test', () async {
      final violations = await violationsOf(
        const _ReportNamedFunctions(),
        '''
void target() {}

void other() {}
''',
        parameters: {
          'names': ['other'],
        },
      );

      expect(violations, [
        isViolationOf(
          'report_named_functions',
          startLine: 3,
          startColumn: 1,
          endLine: 3,
          endColumn: 16,
        ),
      ]);
    });

    test('reports a range over several lines as written', () async {
      final violations = await violationsOf(const _ReportNamedFunctions(), '''
int untouched() => 0;

  void target() {
    untouched();
  }
''');

      expect(violations, [
        isViolationOf(
          'report_named_functions',
          startLine: 3,
          startColumn: 3,
          endLine: 5,
          endColumn: 4,
        ),
      ]);
    });

    test('returns violations with the file, message and how-to-fix '
        'text', () async {
      final violations = await violationsOf(
        const _ReportNamedFunctions(),
        'void target() {}\n',
        path: 'lib/named.dart',
      );

      expect(violations, hasLength(1));
      final violation = violations.single;
      expect(violation.rule, 'report_named_functions');
      expect(violation.file, harnessPath('lib/named.dart'));
      expect(violation.message, 'A function has a reported name.');
      expect(violation.howToFix, 'Rename the function.');
    });

    test('resolves the source: types are known to the rule', () async {
      final violations = await violationsOf(const _ReportIntVariables(), '''
final typed = 1 + 2;
final text = 'one';
''');

      expect(violations, [
        isViolationOf(
          'report_int_variables',
          startLine: 1,
          startColumn: 7,
          endLine: 1,
          endColumn: 12,
        ),
      ]);
    });

    test('refuses source that does not compile', () async {
      await expectLater(
        violationsOf(
          const _ReportNamedFunctions(),
          'void target() { return 1 }',
        ),
        throwsA(
          isA<SourceDoesNotCompile>().having(
            (error) => error.toString(),
            'text',
            contains('lib/source.dart'),
          ),
        ),
      );
    });

    test('refuses a rule parameter the rule does not have', () async {
      await expectLater(
        violationsOf(
          const _ReportNamedFunctions(),
          'void target() {}\n',
          parameters: {'unknown': true},
        ),
        throwsArgumentError,
      );
    });
  });
}

/// A test rule that reports every top-level function whose name is listed in
/// its `names` rule parameter.
final class _ReportNamedFunctions extends Rule {
  const _ReportNamedFunctions();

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
  List<Violation> violationsIn(
    ResolvedUnitResult unit,
    RuleParameters parameters,
  ) {
    final names = parameters.valueOf(_names);
    return [
      for (final declaration
          in unit.unit.declarations.whereType<FunctionDeclaration>())
        if (names.contains(declaration.name.lexeme))
          violationAt(unit, declaration),
    ];
  }
}

/// A test rule that reports the name of every top-level variable whose
/// inferred type is `int`.
final class _ReportIntVariables extends Rule {
  const _ReportIntVariables();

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
  List<Violation> violationsIn(
    ResolvedUnitResult unit,
    RuleParameters parameters,
  ) {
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
