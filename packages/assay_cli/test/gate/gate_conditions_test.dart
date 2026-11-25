import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/gate/gate_conditions.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:test/test.dart';

import '../support/metric_reports.dart';

/// The gate conditions on coverage with [minOnNewLines], [minOverall] and
/// [smallChange] where given, each as an options file would write it.
GateConditionsConfiguration _conditions({
  num? minOnNewLines,
  num? minOverall,
  int? smallChange,
}) {
  final file = Uri.file('/project/analysis_options.yaml');
  return GateConditionsConfiguration(
    minOnNewLines: minOnNewLines == null
        ? const ConfiguredValue(Threshold.none(), null)
        : ConfiguredValue(Threshold(minOnNewLines), file),
    minOverall: minOverall == null
        ? const ConfiguredValue(Threshold.none(), null)
        : ConfiguredValue(Threshold(minOverall), file),
    smallChange: smallChange == null
        ? const ConfiguredValue(20, null)
        : ConfiguredValue(smallChange, file),
  );
}

/// The coverage of [files] by the report `coverage/lcov.info`, of a change
/// with [newLines] where given.
GateCoverage _coverage(
  List<FileCoverage> files, {
  Map<String, NewLines>? newLines,
}) => GateCoverage(
  ProjectCoverage(
    report: 'coverage/lcov.info',
    files: files,
    leftOut: 0,
    outsideProject: 0,
  ),
  newLines: newLines,
);

/// Each of [outcomes] in one line: what it counts, its bound and
/// threshold, its status, the share measured, how many lines would have to
/// change for it to pass, and why it was not judged.
List<String> _shown(List<ConditionOutcome> outcomes) => [
  for (final outcome in outcomes)
    [
      '${outcome.metric} ${outcome.on.key} ${outcome.bound.key} '
          '${outcome.threshold}',
      outcome.status.key,
      ?outcome.value?.toString(),
      if (outcome.linesToChange case final lines?) '$lines to change',
      ?outcome.why,
    ].join(' | '),
];

/// The new lines [first] to [last] of a file.
SomeLinesNew _linesNew(int first, int last) =>
    SomeLinesNew([for (var line = first; line <= last; line++) line]);

void main() {
  group('the gate conditions', () {
    test('are none where the configuration writes none, whatever the '
        'coverage', () {
      expect(
        judgeConditions(
          _conditions(),
          scope: ResultScope.project,
          coverage: _coverage([
            fileCoverage('lib/a.dart', coverable: 10, covered: 0),
          ]),
        ),
        isEmpty,
      );
    });

    test('are each not judged without a coverage report, the condition on '
        'the new lines first', () {
      expect(
        _shown(
          judgeConditions(
            _conditions(minOnNewLines: 80, minOverall: 70),
            scope: ResultScope.changed,
          ),
        ),
        [
          'coverage new_lines least 80 | not_judged | no coverage report was '
              'given (`--coverage`)',
          'coverage overall least 70 | not_judged | no coverage report was '
              'given (`--coverage`)',
        ],
      );
    });
  });

  group('the condition on all coverable lines', () {
    // 1000 coverable lines, of which a file no test loaded holds 100.
    ConditionOutcome overall(int covered, {num least = 70}) => judgeConditions(
      _conditions(minOverall: least),
      scope: ResultScope.project,
      coverage: _coverage([
        fileCoverage('lib/a.dart', coverable: 900, covered: covered),
        unlistedFile('lib/b.dart', coverable: 100),
      ]),
    ).single;

    test('fails at 69.9 % of a threshold of 70 %', () {
      expect(_shown([overall(699)]), [
        'coverage overall least 70 | failed | 69.9 | 1 to change',
      ]);
    });

    test('passes at 70 %, and above it', () {
      expect(_shown([overall(700), overall(701)]), [
        'coverage overall least 70 | passed | 70.0 | 0 to change',
        'coverage overall least 70 | passed | 70.1 | 0 to change',
      ]);
    });

    test('shows the share of one that failed below its threshold, rounded '
        'down to tenths: never at the threshold or above it', () {
      final failed = judgeConditions(
        _conditions(minOverall: 80),
        scope: ResultScope.project,
        coverage: _coverage([
          fileCoverage('lib/a.dart', coverable: 2000, covered: 1599),
        ]),
      ).single;
      final nearlyAll = judgeConditions(
        _conditions(minOverall: 100),
        scope: ResultScope.project,
        coverage: _coverage([
          fileCoverage('lib/a.dart', coverable: 2000, covered: 1999),
        ]),
      ).single;

      expect(_shown([failed, nearlyAll]), [
        'coverage overall least 80 | failed | 79.9 | 1 to change',
        'coverage overall least 100 | failed | 99.9 | 1 to change',
      ]);
    });

    test('shows the share with as many decimals as its threshold has, at '
        'least one, rounded down: never on the other side of it', () {
      ConditionOutcome ofTenThousand(int covered, num least) => judgeConditions(
        _conditions(minOverall: least),
        scope: ResultScope.project,
        coverage: _coverage([
          fileCoverage('lib/a.dart', coverable: 10000, covered: covered),
        ]),
      ).single;

      expect(
        _shown([
          ofTenThousand(8026, 80.25),
          ofTenThousand(8025, 80.25),
          ofTenThousand(8024, 80.25),
        ]),
        [
          'coverage overall least 80.25 | passed | 80.26 | 0 to change',
          'coverage overall least 80.25 | passed | 80.25 | 0 to change',
          'coverage overall least 80.25 | failed | 80.24 | 1 to change',
        ],
      );
      expect(ofTenThousand(8024, 80.25).decimals, 2);
      expect(ofTenThousand(8024, 80).decimals, 1);
    });

    test('compares the counts with a threshold that is no whole number '
        'exactly, where a product of doubles would not', () {
      // 64.9 × 1000 is 64900.00000000001 in a double.
      expect(overall(649, least: 64.9).status, ConditionStatus.passed);
      expect(overall(648, least: 64.9).status, ConditionStatus.failed);
      expect(overall(1, least: 0.1).status, ConditionStatus.passed);
      expect(overall(0, least: 0).status, ConditionStatus.passed);
    });

    test('is judged in the judgement of a change as well, over the whole '
        'project', () {
      final outcome = judgeConditions(
        _conditions(minOverall: 50),
        scope: ResultScope.changed,
        coverage: _coverage(
          [
            fileCoverage('lib/a.dart', coverable: 10, covered: 4),
            fileCoverage('lib/b.dart', coverable: 10, covered: 2),
          ],
          newLines: {'lib/a.dart': _linesNew(1, 10)},
        ),
      );

      expect(_shown(outcome), [
        'coverage overall least 50 | failed | 30.0 | 4 to change',
      ]);
    });

    test('is not judged where the report is older than a file it counts, '
        'and names the files', () {
      final outcome = judgeConditions(
        _conditions(minOverall: 70),
        scope: ResultScope.project,
        coverage: _coverage([
          staleFile(fileCoverage('lib/a.dart', coverable: 10, covered: 10)),
          fileCoverage('lib/b.dart', coverable: 10, covered: 10),
          staleFile(unlistedFile('lib/c.dart', coverable: 4)),
        ]),
      );

      expect(_shown(outcome), [
        'coverage overall least 70 | not_judged | the coverage report is older '
            'than 2 files: lib/a.dart and lib/c.dart',
      ]);
    });

    test('is not judged where the report lists a file under lib/ that is '
        'no longer there, as after a rename, and names it', () {
      final outcome = judgeConditions(
        _conditions(minOverall: 70),
        scope: ResultScope.project,
        coverage: GateCoverage(
          ProjectCoverage(
            report: 'coverage/lcov.info',
            files: [unlistedFile('lib/renamed.dart', coverable: 5)],
            leftOut: 0,
            outsideProject: 0,
            gone: const ['lib/old.dart', 'test/old_test.dart'],
            goneMeasured: const ['lib/old.dart'],
          ),
        ),
      ).single;

      expect(_shown([outcome]), [
        'coverage overall least 70 | not_judged | the coverage report lists '
            'lib/old.dart, which is no longer there',
      ]);
    });

    test('names three stale files at most', () {
      final outcome = judgeConditions(
        _conditions(minOverall: 70),
        scope: ResultScope.project,
        coverage: _coverage([
          for (final name in ['a', 'b', 'c', 'd', 'e'])
            staleFile(fileCoverage('lib/$name.dart', coverable: 1, covered: 1)),
        ]),
      ).single;

      expect(
        outcome.why,
        'the coverage report is older than 5 files: lib/a.dart, lib/b.dart, '
        'lib/c.dart and 2 more',
      );
    });

    test('is not judged where no file has a coverable line', () {
      final outcome = judgeConditions(
        _conditions(minOverall: 70),
        scope: ResultScope.project,
        coverage: _coverage([unlistedFile('lib/a.dart', coverable: 0)]),
      );

      expect(_shown(outcome), [
        'coverage overall least 70 | not_judged | 0 to change | no file under '
            'lib/ has a coverable line',
      ]);
    });
  });

  group('the condition on the new lines', () {
    test('counts the new coverable lines of the changed files alone', () {
      final outcome = judgeConditions(
        _conditions(minOnNewLines: 80, smallChange: 0),
        scope: ResultScope.changed,
        coverage: _coverage(
          [
            // Lines 4 to 8 and 20 are new; 20 is not coverable.
            fileCoverage('lib/a.dart', coverable: 10, covered: 5),
            fileCoverage('lib/untouched.dart', coverable: 100, covered: 0),
          ],
          newLines: {
            'lib/a.dart': SomeLinesNew(const [4, 5, 6, 7, 8, 20]),
          },
        ),
      );

      expect(_shown(outcome), [
        'coverage new_lines least 80 | failed | 40.0 | 2 to change',
      ]);
    });

    test('counts every coverable line of a new file the report does not '
        'list as not run', () {
      final outcome = judgeConditions(
        _conditions(minOnNewLines: 80),
        scope: ResultScope.changed,
        coverage: _coverage(
          [
            fileCoverage('lib/a.dart', coverable: 30, covered: 30),
            unlistedFile('lib/new.dart', coverable: 30),
          ],
          newLines: {
            'lib/a.dart': _linesNew(1, 30),
            'lib/new.dart': const AllLinesNew(),
          },
        ),
      );

      expect(_shown(outcome), [
        'coverage new_lines least 80 | failed | 50.0 | 18 to change',
      ]);
    });

    test('passes where the share of the new lines reaches the '
        'threshold', () {
      final outcome = judgeConditions(
        _conditions(minOnNewLines: 80),
        scope: ResultScope.changed,
        coverage: _coverage(
          [fileCoverage('lib/a.dart', coverable: 25, covered: 20)],
          newLines: {'lib/a.dart': const AllLinesNew()},
        ),
      );

      expect(_shown(outcome), [
        'coverage new_lines least 80 | passed | 80.0 | 0 to change',
      ]);
    });

    test('is not judged for a change of fewer new coverable lines than the '
        'small change, and says how many it has', () {
      ConditionOutcome withNew(int lines, {int? smallChange}) =>
          judgeConditions(
            _conditions(minOnNewLines: 80, smallChange: smallChange),
            scope: ResultScope.changed,
            coverage: _coverage(
              [fileCoverage('lib/a.dart', coverable: 40, covered: 0)],
              newLines: {'lib/a.dart': _linesNew(1, lines)},
            ),
          ).single;

      expect(_shown([withNew(19), withNew(1, smallChange: 2)]), [
        'coverage new_lines least 80 | not_judged | 0.0 | 16 to change | the '
            'change has 19 new coverable lines, fewer than the small change of '
            '20',
        'coverage new_lines least 80 | not_judged | 0.0 | 1 to change | the '
            'change has 1 new coverable line, fewer than the small change of '
            '2',
      ]);
      expect(withNew(20).status, ConditionStatus.failed);
      expect(withNew(1, smallChange: 1).status, ConditionStatus.failed);
    });

    test('is not judged where the change has no new coverable line, '
        'whatever the small change', () {
      final outcome = judgeConditions(
        _conditions(minOnNewLines: 80, smallChange: 0),
        scope: ResultScope.changed,
        coverage: _coverage(
          [fileCoverage('lib/a.dart', coverable: 10, covered: 0)],
          newLines: {
            'lib/a.dart': SomeLinesNew(const [11, 12]),
          },
        ),
      );

      expect(_shown(outcome), [
        'coverage new_lines least 80 | not_judged | 0 to change | the change '
            'has no new coverable line',
      ]);
    });

    test('is not judged where the report is older than a changed file with '
        'a new line, and names it, whatever the stale files the change did '
        'not touch', () {
      final outcome = judgeConditions(
        _conditions(minOnNewLines: 80, smallChange: 0),
        scope: ResultScope.changed,
        coverage: _coverage(
          [
            staleFile(fileCoverage('lib/a.dart', coverable: 10, covered: 0)),
            fileCoverage('lib/b.dart', coverable: 10, covered: 10),
            staleFile(fileCoverage('lib/old.dart', coverable: 5, covered: 0)),
          ],
          newLines: {
            'lib/a.dart': SomeLinesNew(const [3]),
            'lib/b.dart': const AllLinesNew(),
          },
        ),
      );

      expect(_shown(outcome), [
        'coverage new_lines least 80 | not_judged | the coverage report is '
            'older than lib/a.dart',
      ]);
    });

    test('is judged where a stale changed file holds no new line: the '
        'change only took lines out of it', () {
      final outcome = judgeConditions(
        _conditions(minOnNewLines: 80, smallChange: 0),
        scope: ResultScope.changed,
        coverage: _coverage(
          [
            staleFile(fileCoverage('lib/a.dart', coverable: 10, covered: 0)),
            fileCoverage('lib/b.dart', coverable: 10, covered: 10),
          ],
          newLines: {
            'lib/a.dart': SomeLinesNew(const []),
            'lib/b.dart': const AllLinesNew(),
          },
        ),
      );

      expect(_shown(outcome), [
        'coverage new_lines least 80 | passed | 100.0 | 0 to change',
      ]);
    });

    test('is not judged in the project judgement, which judges no change, '
        'with or without a report', () {
      for (final coverage in [
        null,
        _coverage([fileCoverage('lib/a.dart', coverable: 10, covered: 0)]),
      ]) {
        expect(
          _shown(
            judgeConditions(
              _conditions(minOnNewLines: 80),
              scope: ResultScope.project,
              coverage: coverage,
            ),
          ),
          [
            'coverage new_lines least 80 | not_judged | the project judgement '
                'judges no change; the gate on a change judges it',
          ],
        );
      }
    });
  });

  group('the lines a failed condition is short of', () {
    test('are the fewest more covered lines that reach the threshold', () {
      expect(
        linesShortOf(const CoverageCount(coverable: 16, covered: 10), 80),
        3,
      );
      expect(
        linesShortOf(const CoverageCount(coverable: 1000, covered: 699), 70),
        1,
      );
      expect(
        linesShortOf(const CoverageCount(coverable: 1000, covered: 648), 64.9),
        1,
      );
      expect(
        linesShortOf(const CoverageCount(coverable: 3, covered: 0), 100),
        3,
      );
      expect(
        linesShortOf(const CoverageCount(coverable: 3, covered: 3), 80),
        0,
      );
    });
  });
}
