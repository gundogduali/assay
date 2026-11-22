import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = MaxFileLength();

  /// The violation of a file, which is shown at the start of the file.
  final reportedAtStartOfFile = isViolationOf(
    'max_file_length',
    const ViolationRange(
      startLine: 1,
      startColumn: 1,
      endLine: 1,
      endColumn: 1,
    ),
  );

  /// A file of [count] lines, each a declaration.
  String fileOf(int count) => [
    for (var line = 1; line <= count; line++) 'const value$line = $line;\n',
  ].join();

  /// The violations of the rule in [source] when its limit is [max], and
  /// when it has none if [max] is `null`.
  Future<List<ResultViolation>> violationsUnder(int? max, String source) =>
      violationsOf(rule, source, parameters: {'max': ?max});

  group('max_file_length declares', () {
    test('that it is an advisory Dart rule', () {
      expect(rule.name, 'max_file_length');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
    });

    test('the rule parameter max, a limit that the rule gives no number', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude', 'max'],
      );

      final max = rule.parameterSchema.find('max');
      expect(max, isA<LimitRuleParameter>());
      expect(max?.defaultValue, const Limit.none());
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(rule.documentationAddress.pathSegments.last, 'max_file_length');
    });
  });

  group('max_file_length reports', () {
    test('a file with more lines than the limit, once, at the start of the '
        'file, with a message that names its length and the limit, and with '
        'the how-to-fix text of the rule', () async {
      final violations = await violationsUnder(10, fileOf(12));

      expect(violations, [reportedAtStartOfFile]);
      expect(
        violations.single.message,
        'This file has 12 lines, which is over the limit of 10.',
      );
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a file that is one line over the limit', () async {
      final violations = await violationsUnder(10, fileOf(11));

      expect(violations, [reportedAtStartOfFile]);
    });

    test('a file for its blank lines and its comment lines', () async {
      final violations = await violationsUnder(6, '''
// The sizes of the grid.

/// The width.
const width = 4;

/// The height.
const height = 3;
''');

      expect(violations, [reportedAtStartOfFile]);
    });

    test('a file of one line when the limit is 0, with a message that says '
        'one line', () async {
      final violations = await violationsUnder(0, fileOf(1));

      expect(violations, [reportedAtStartOfFile]);
      expect(
        violations.single.message,
        'This file has 1 line, which is over the limit of 0.',
      );
    });

    test('a file as a whole: the violation is recognised again by the same '
        'fingerprint when the first line of the file has changed', () async {
      final before = await violationsUnder(10, fileOf(12));
      final after = await violationsUnder(
        10,
        '// A comment that was not there before.\n${fileOf(12)}',
      );

      expect(after, [reportedAtStartOfFile]);
      expect(after.single.fingerprint, before.single.fingerprint);
    });
  });

  group('max_file_length does not report', () {
    test('a file whose length equals the limit', () async {
      final violations = await violationsUnder(10, fileOf(10));

      expect(violations, isEmpty);
    });

    test('a file with fewer lines than the limit', () async {
      final violations = await violationsUnder(10, fileOf(9));

      expect(violations, isEmpty);
    });

    test('a file for a line terminator at its end, which starts no further '
        'line', () async {
      final violations = await violationsUnder(
        2,
        'const width = 4;\nconst height = 3;\n',
      );

      expect(violations, isEmpty);
    });

    test('an empty file when the limit is 0', () async {
      final violations = await violationsUnder(0, '');

      expect(violations, isEmpty);
    });

    test('any file when no limit is given', () async {
      final violations = await violationsUnder(null, fileOf(12));

      expect(violations, isEmpty);
    });
  });
}
