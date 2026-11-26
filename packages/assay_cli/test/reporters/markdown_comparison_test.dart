/// The block of the Markdown summary that `gate --compare-with` adds: how
/// the project moved since the snapshots named, of results and records
/// built by hand; and that no other report shows it.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/snapshot/snapshot_comparison.dart';
import 'package:test/test.dart';

import '../support/comparisons.dart';
import '../support/markdown_tables.dart';
import '../support/snapshots.dart';

String _report(AssayResult result) => const MarkdownReporter().report(result);

/// The project judgement of [resultToCompare] compared with the record of
/// the gate at `3f1c2ab` on the 20th, with [changes] laid over it.
AssayResult _compared([Map<String, Object?> changes = const {}]) =>
    comparedWith(
      resultToCompare(ResultScope.project),
      latestPointOf([gateRecord('3f1c2ab', 20, changes)]),
    );

/// The heading of the block of the comparison in [document].
String _headingIn(String document) =>
    document.split('\n').firstWhere((line) => line.startsWith('### Since '));

void main() {
  group('The Markdown summary of a run compared with a snapshot', () {
    test('says how the project moved since the point compared with, named '
        'by its branch, its commit and its day: a row for each measure '
        'both hold, and each event', () {
      expect(
        _report(_compared()),
        contains('''
### Since main (3f1c2ab, 2026-11-20)

| Measure | Then | Now | Change |
|:--|--:|--:|--:|
| Blocking violations | 12 | 2 | -10 |
| Advisory violations | 43 | 1 | -42 |
| Entries in the baseline | 52 | 40 | -12 |
| Suppressions | 15 | 1 | -14 |
| Line coverage | 72.3% | 68.0% | -4.3 points |
| Duplicated code | 2.6% | 5.7% | +3.1 points |

- The preset changed: strict → core.
- The rules on changed: 147 → 1.
- The gate failed (blocking_violation, gate_condition); it passed at 3f1c2ab.
- The condition on coverage overall (at least 70%) failed; it passed at 3f1c2ab.

'''),
      );
    });

    test('on a change has no row of the violations or the suppressions, '
        'which are of the changed files', () {
      final text = _report(
        comparedWith(
          resultToCompare(ResultScope.changed),
          latestPointOf([gateRecord('3f1c2ab', 20)]),
        ),
      );

      expect(
        tablesOf(text).firstWhere((table) => table.first.first == 'Measure'),
        [
          ['Measure', 'Then', 'Now', 'Change'],
          ['Entries in the baseline', '52', '40', '-12'],
          ['Line coverage', '72.3%', '68.0%', '-4.3 points'],
          ['Duplicated code', '2.6%', '5.7%', '+3.1 points'],
        ],
      );
      expect(text, isNot(contains('The gate failed')));
    });

    test('stands after the gate conditions and before the violations', () {
      final text = _report(_compared());

      expect(
        text.indexOf('### Gate conditions'),
        lessThan(text.indexOf('### Since ')),
      );
      expect(
        text.indexOf('### Since '),
        lessThan(text.indexOf('### Violations')),
      );
    });

    test('names a point taken on no branch by its commit, and one taken at '
        'no commit by its day', () {
      expect(
        _headingIn(
          _report(
            _compared({
              'commit': {'branch': null},
            }),
          ),
        ),
        '### Since 3f1c2ab (2026-11-20)',
      );
      expect(
        _headingIn(_report(_compared({'commit': null}))),
        '### Since the snapshot of 2026-11-20',
      );
    });

    test('says so where the two hold no measure in common', () {
      final text = _report(
        comparedWith(
          resultToCompare(ResultScope.changed),
          latestPointOf([metricsRecord('3f1c2ab', 20)]),
        ),
      );

      expect(
        text,
        contains('''
### Since main (3f1c2ab, 2026-11-20)

The snapshot and this run hold no measure in common.

- The preset changed: strict → core.
'''),
      );
    });

    test('writes a branch name with markup and mentions as the text it is, '
        'so that it opens nothing and breaks no heading', () {
      const branch = 'fix|it *now* `@team` #12 <b>';
      final heading = _headingIn(
        _report(
          _compared({
            'commit': {'branch': branch},
          }),
        ),
      );

      expect(
        shownText(heading.substring('### Since '.length)),
        '$branch (3f1c2ab, 2026-11-20)',
      );
    });

    test('notes where no earlier snapshot was found, and has no block of '
        'the comparison', () {
      final text = _report(
        withComparison(
          resultToCompare(ResultScope.project),
          const NoEarlierSnapshot('snapshots/'),
        ),
      );

      expect(text, isNot(contains('### Since')));
      expect(
        text,
        contains('''
### Notes

- No earlier snapshot was found at `snapshots/`.
'''),
      );
    });
  });

  group('A result compared with a snapshot', () {
    final plain = resultToCompare(ResultScope.project);
    final compared = _compared();
    final reporters = <String, Reporter>{
      'the console reporter in the plain form': const ConsoleReporter(),
      'the console reporter in the form for a terminal': const ConsoleReporter(
        style: ConsoleStyle.terminal,
      ),
      'the full report of the gate': const ConsoleReporter.fullReport(),
      'the JSON reporter': const JsonReporter(),
      'the GitHub reporter': const GithubReporter(),
      'the SARIF reporter': const SarifReporter(),
      'the GitLab reporter': const GitlabReporter(),
    };

    for (final MapEntry(key: name, value: reporter) in reporters.entries) {
      test('is written by $name byte for byte as without the comparison', () {
        expect(reporter.report(compared), reporter.report(plain));
      });
    }
  });
}
