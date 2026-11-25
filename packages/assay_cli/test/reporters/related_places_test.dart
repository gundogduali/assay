/// What the reporters whose format has no place for the related places of
/// a violation make of them: they write its message, which names them.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/results.dart';

/// [result] with every violation as it is but for its related places, of
/// which it has none.
AssayResult _withoutRelatedPlaces(AssayResult result) => ResultParts(
  files: result.files,
  violations: [
    for (final violation in result.violations)
      ResultViolation(
        rule: violation.rule,
        source: violation.source,
        tier: violation.tier,
        file: violation.file,
        range: violation.range,
        message: violation.message,
        howToFix: violation.howToFix,
        fingerprint: violation.fingerprint,
        fixAvailable: violation.fixAvailable,
      ),
  ],
).result;

void main() {
  final related = resultWithRelatedPlaces();
  final without = _withoutRelatedPlaces(related);

  test('the result built by hand has violations with related places, and '
      'its copy has none', () {
    expect(related.violations.first.relatedPlaces, hasLength(2));
    expect([
      for (final violation in without.violations) ...violation.relatedPlaces,
    ], isEmpty);
  });

  final reporters = <String, Reporter>{
    'the console reporter': const ConsoleReporter(),
    'the full report of the gate': const ConsoleReporter.fullReport(),
    'the GitHub reporter': const GithubReporter(),
    'the GitLab reporter': const GitlabReporter(),
    'the Markdown reporter': const MarkdownReporter(),
  };
  for (final MapEntry(key: name, value: reporter) in reporters.entries) {
    test('$name writes a violation with related places as the same '
        'violation without them, with its message', () {
      final written = reporter.report(related);

      expect(written, reporter.report(without));
      expect(written, contains(related.violations.first.message));
    });
  }
}
