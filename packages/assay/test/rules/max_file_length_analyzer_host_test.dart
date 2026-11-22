import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `max_file_length`. They state the same places
/// as the own-harness tests in `max_file_length_test.dart`; the two files are
/// kept in step.
void main() {
  const rule = MaxFileLength();

  /// Where the violation of a file is shown: the start of the file.
  const startOfFile = ViolationRange(
    startLine: 1,
    startColumn: 1,
    endLine: 1,
    endColumn: 1,
  );

  /// A file of [count] lines, each a declaration.
  String fileOf(int count) => [
    for (var line = 1; line <= count; line++) 'const value$line = $line;\n',
  ].join();

  /// Asserts that the rule reports [source] at exactly [places] when its
  /// limit is [max], and when it has none if [max] is `null`.
  Future<void> expectViolations(
    String source,
    List<ViolationRange> places, {
    required int? max,
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations(source, places),
    parameters: SetRuleParameters(values: {'max': ?max}),
  );

  group('max_file_length reports in the analyzer host', () {
    test('a file with more lines than the limit, once, at the start of the '
        'file, at info severity, with a message that names its length and '
        'the limit, and with the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(fileOf(12), [startOfFile]);

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(
          diagnostic.message,
          'This file has 12 lines, which is over the limit of 10.',
        );
        expect(diagnostic.correctionMessage, rule.howToFix);
      }, parameters: const SetRuleParameters(values: {'max': 10}));
    });

    test('a file that is one line over the limit', () async {
      await expectViolations(fileOf(11), [startOfFile], max: 10);
    });

    test('a file for its blank lines and its comment lines', () async {
      await expectViolations(
        '''
// The sizes of the grid.

/// The width.
const width = 4;

/// The height.
const height = 3;
''',
        [startOfFile],
        max: 6,
      );
    });

    test('a file of one line when the limit is 0, with a message that says '
        'one line', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(fileOf(1), [startOfFile]);

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(
          diagnostic.message,
          'This file has 1 line, which is over the limit of 0.',
        );
      }, parameters: const SetRuleParameters(values: {'max': 0}));
    });
  });

  group('max_file_length does not report in the analyzer host', () {
    test('a file whose length equals the limit', () async {
      await expectViolations(fileOf(10), const [], max: 10);
    });

    test('a file with fewer lines than the limit', () async {
      await expectViolations(fileOf(9), const [], max: 10);
    });

    test('a file for a line terminator at its end, which starts no further '
        'line', () async {
      await expectViolations(
        'const width = 4;\nconst height = 3;\n',
        const [],
        max: 2,
      );
    });

    test('an empty file when the limit is 0', () async {
      await expectViolations('', const [], max: 0);
    });

    test('any file when no limit is given', () async {
      await expectViolations(fileOf(12), const [], max: null);
    });
  });
}
