import 'package:assay/assay.dart';
import 'package:test/test.dart';

import 'support/rule_harness.dart';
import 'support/test_rules.dart';

void main() {
  group('the rule-test harness', () {
    test('runs a rule on source text and returns its violations', () async {
      final violations = await violationsOf(const ReportNamedFunctions(), '''
void target() {}
''');

      expect(violations, [
        isViolationOf(
          'report_named_functions',
          const ViolationRange(
            startLine: 1,
            startColumn: 1,
            endLine: 1,
            endColumn: 17,
          ),
        ),
      ]);
    });

    test('hands the rule its default rule parameters', () async {
      final violations = await violationsOf(const ReportNamedFunctions(), '''
void other() {}
''');

      expect(violations, isEmpty);
    });

    test('hands the rule the rule parameters of the test', () async {
      final violations = await violationsOf(
        const ReportNamedFunctions(),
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
          const ViolationRange(
            startLine: 3,
            startColumn: 1,
            endLine: 3,
            endColumn: 16,
          ),
        ),
      ]);
    });

    test('reports a range over several lines as written', () async {
      final violations = await violationsOf(const ReportNamedFunctions(), '''
int untouched() => 0;

  void target() {
    untouched();
  }
''');

      expect(violations, [
        isViolationOf(
          'report_named_functions',
          const ViolationRange(
            startLine: 3,
            startColumn: 3,
            endLine: 5,
            endColumn: 4,
          ),
        ),
      ]);
    });

    test('returns violations with the file, tier, message and how-to-fix '
        'text', () async {
      final violations = await violationsOf(
        const ReportNamedFunctions(),
        'void target() {}\n',
        placed: const Placed(path: 'lib/named.dart'),
      );

      expect(violations, hasLength(1));
      final violation = violations.single;
      expect(violation.rule, 'report_named_functions');
      expect(violation.file, 'lib/named.dart');
      expect(violation.tier, Tier.advisory);
      expect(violation.message, 'A function has a reported name.');
      expect(violation.howToFix, 'Rename the function.');
    });

    test('resolves the source: types are known to the rule', () async {
      final violations = await violationsOf(const ReportIntVariables(), '''
final typed = 1 + 2;
final text = 'one';
''');

      expect(violations, [
        isViolationOf(
          'report_int_variables',
          const ViolationRange(
            startLine: 1,
            startColumn: 7,
            endLine: 1,
            endColumn: 12,
          ),
        ),
      ]);
    });

    test('refuses source that does not compile', () async {
      await expectLater(
        violationsOf(
          const ReportNamedFunctions(),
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

    test('refuses a rule parameter value of the wrong type', () async {
      await expectLater(
        violationsOf(
          const ReportNamedFunctions(),
          'void target() {}\n',
          parameters: {'names': 'target'},
        ),
        throwsArgumentError,
      );
    });

    test("judges through assay's engine: a violation that a suppression "
        'hides is not returned', () async {
      final violations = await violationsOf(const ReportNamedFunctions(), '''
// This name is part of a published interface.
// ignore: assay/report_named_functions
void target() {}
''');

      expect(violations, isEmpty);
    });

    test('judges source at any path, a generated file included', () async {
      final violations = await violationsOf(
        const ReportNamedFunctions(),
        'void target() {}\n',
        placed: const Placed(path: 'lib/model.g.dart'),
      );

      expect(violations, hasLength(1));
    });

    test('refuses a rule parameter the rule does not have', () async {
      await expectLater(
        violationsOf(
          const ReportNamedFunctions(),
          'void target() {}\n',
          parameters: {'unknown': true},
        ),
        throwsArgumentError,
      );
    });
  });
}
