import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:assay_cli/src/gate/duplication_conditions.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:test/test.dart';

import '../support/metric_reports.dart';

/// The gate conditions on duplication with [maxOnNewLines], [maxOverall]
/// and [smallChange] where given, each as an options file would write it.
GateConditionsConfiguration _conditions({
  num? maxOnNewLines,
  num? maxOverall,
  int? smallChange,
}) {
  final file = Uri.file('/project/analysis_options.yaml');
  return GateConditionsConfiguration(
    maxDuplicationOnNewLines: maxOnNewLines == null
        ? const ConfiguredValue(Ceiling.none(), null)
        : ConfiguredValue(Ceiling(maxOnNewLines), file),
    maxDuplicationOverall: maxOverall == null
        ? const ConfiguredValue(Ceiling.none(), null)
        : ConfiguredValue(Ceiling(maxOverall), file),
    duplicationSmallChange: smallChange == null
        ? const ConfiguredValue(20, null)
        : ConfiguredValue(smallChange, file),
  );
}

/// The duplication of [files], by their paths, of a change with [newLines]
/// where given.
GateDuplication _duplication(
  Map<String, FileDuplication> files, {
  Map<String, NewLines>? newLines,
}) => GateDuplication(
  ReportedDuplication(settings: defaultCloneSettings, files: files, blocks: 1),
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

/// Why a condition is not judged where the gate was not asked to judge
/// duplication.
const _notAsked =
    'the gate was not asked to judge duplication (`--duplication`)';

void main() {
  group('the gate conditions on duplication', () {
    test('are none where the configuration writes none, whatever the '
        'duplication', () {
      expect(
        judgeDuplicationConditions(
          _conditions(),
          scope: ResultScope.project,
          duplication: _duplication({
            'lib/a.dart': fileDuplication(codeLines: 10, duplicated: 10),
          }),
        ),
        isEmpty,
      );
    });

    test('are each not judged for the reason the gate gives, the condition '
        'on the new lines first, before the scope is asked', () {
      for (final scope in [ResultScope.changed, ResultScope.project]) {
        expect(
          _shown(
            judgeDuplicationConditions(
              _conditions(maxOnNewLines: 3, maxOverall: 5),
              scope: scope,
              whyNot: _notAsked,
            ),
          ),
          [
            'duplication new_lines most 3 | not_judged | $_notAsked',
            'duplication overall most 5 | not_judged | $_notAsked',
          ],
        );
      }
    });

    test('are ceilings: of the metric duplication, whose threshold is the '
        'most a share may reach', () {
      final outcome = judgeDuplicationConditions(
        _conditions(maxOverall: 5),
        scope: ResultScope.project,
        duplication: _duplication({
          'lib/a.dart': fileDuplication(codeLines: 100, duplicated: 1),
        }),
      ).single;

      expect(outcome.metric, 'duplication');
      expect(outcome.bound, ConditionBound.most);
      expect(outcome.threshold, 5);
    });
  });

  group('the condition on all code lines', () {
    // 1000 code lines in two files.
    ConditionOutcome overall(int duplicated, {num most = 5}) =>
        judgeDuplicationConditions(
          _conditions(maxOverall: most),
          scope: ResultScope.project,
          duplication: _duplication({
            'lib/a.dart': fileDuplication(
              codeLines: 900,
              duplicated: duplicated,
            ),
            'lib/b.dart': fileDuplication(codeLines: 100),
          }),
        ).single;

    test('fails at 5.1 % of a ceiling of 5 %, by the counts', () {
      expect(_shown([overall(51)]), [
        'duplication overall most 5 | failed | 5.1 | 1 to change',
      ]);
    });

    test('passes at 5 %, and below it', () {
      expect(_shown([overall(50), overall(0)]), [
        'duplication overall most 5 | passed | 5.0 | 0 to change',
        'duplication overall most 5 | passed | 0.0 | 0 to change',
      ]);
    });

    test('shows the share of one that failed above its ceiling, rounded up '
        'to tenths: never at the ceiling or below it', () {
      ConditionOutcome of(int duplicated, int codeLines, num most) =>
          judgeDuplicationConditions(
            _conditions(maxOverall: most),
            scope: ResultScope.project,
            duplication: _duplication({
              'lib/a.dart': fileDuplication(
                codeLines: codeLines,
                duplicated: duplicated,
              ),
            }),
          ).single;

      expect(_shown([of(101, 2000, 5), of(1, 2000, 0)]), [
        'duplication overall most 5 | failed | 5.1 | 1 to change',
        'duplication overall most 0 | failed | 0.1 | 1 to change',
      ]);
    });

    test('shows the share with as many decimals as its ceiling has, at '
        'least one, rounded up: never on the other side of it', () {
      ConditionOutcome ofTenThousand(int duplicated, num most) =>
          judgeDuplicationConditions(
            _conditions(maxOverall: most),
            scope: ResultScope.project,
            duplication: _duplication({
              'lib/a.dart': fileDuplication(
                codeLines: 10000,
                duplicated: duplicated,
              ),
            }),
          ).single;

      expect(
        _shown([
          ofTenThousand(501, 5.05),
          ofTenThousand(505, 5.05),
          ofTenThousand(506, 5.05),
          ofTenThousand(1, 0.125),
        ]),
        [
          'duplication overall most 5.05 | passed | 5.01 | 0 to change',
          'duplication overall most 5.05 | passed | 5.05 | 0 to change',
          'duplication overall most 5.05 | failed | 5.06 | 1 to change',
          'duplication overall most 0.125 | passed | 0.01 | 0 to change',
        ],
      );
      expect(
        [
          for (final most in [5, 5.05, 0.125]) ofTenThousand(1, most).decimals,
        ],
        [1, 2, 3],
      );
    });

    test('compares the counts with a ceiling that is no whole number '
        'exactly, where a product of doubles would not', () {
      ConditionOutcome ofFifteenHundred(int duplicated) =>
          judgeDuplicationConditions(
            _conditions(maxOverall: 4.6),
            scope: ResultScope.project,
            duplication: _duplication({
              'lib/a.dart': fileDuplication(
                codeLines: 1500,
                duplicated: duplicated,
              ),
            }),
          ).single;

      // 4.6 × 1500 is 6899.999999999999 in a double, below 69 × 100.
      expect(ofFifteenHundred(69).status, ConditionStatus.passed);
      expect(ofFifteenHundred(70).status, ConditionStatus.failed);
      expect(overall(49, most: 4.9).status, ConditionStatus.passed);
      expect(overall(50, most: 4.9).status, ConditionStatus.failed);
      expect(overall(1, most: 0.1).status, ConditionStatus.passed);
      expect(overall(0, most: 0).status, ConditionStatus.passed);
      expect(_shown([overall(60, most: 4.9)]), [
        'duplication overall most 4.9 | failed | 6.0 | 11 to change',
      ]);
    });

    test('is judged in the judgement of a change as well, over every file '
        'the check read', () {
      final outcome = judgeDuplicationConditions(
        _conditions(maxOverall: 5),
        scope: ResultScope.changed,
        duplication: _duplication(
          {
            'lib/a.dart': fileDuplication(codeLines: 100),
            'lib/b.dart': fileDuplication(codeLines: 100, duplicated: 30),
          },
          newLines: {'lib/a.dart': _linesNew(1, 100)},
        ),
      );

      expect(_shown(outcome), [
        'duplication overall most 5 | failed | 15.0 | 20 to change',
      ]);
    });

    test('is not judged where no file the check read has a code line', () {
      final outcome = judgeDuplicationConditions(
        _conditions(maxOverall: 5),
        scope: ResultScope.project,
        duplication: _duplication({
          'lib/a.dart': fileDuplication(codeLines: 0),
        }),
      );

      expect(_shown(outcome), [
        'duplication overall most 5 | not_judged | 0 to change | no file '
            'under lib/ has a code line',
      ]);
    });
  });

  group('the condition on the new lines', () {
    test('counts the new code lines of the changed files the check read '
        'alone', () {
      final outcome = judgeDuplicationConditions(
        _conditions(maxOnNewLines: 3, smallChange: 0),
        scope: ResultScope.changed,
        duplication: _duplication(
          {
            // Lines 5 to 30 are new, of which 5 to 10 are duplicated.
            'lib/a.dart': fileDuplication(codeLines: 40, duplicated: 10),
            'lib/untouched.dart': fileDuplication(
              codeLines: 100,
              duplicated: 100,
            ),
          },
          newLines: {
            'lib/a.dart': _linesNew(5, 30),
            'test/a_test.dart': const AllLinesNew(),
          },
        ),
      );

      expect(_shown(outcome), [
        'duplication new_lines most 3 | failed | 23.1 | 6 to change',
      ]);
    });

    test('counts every code line of a new file, and its duplicated ones', () {
      final outcome = judgeDuplicationConditions(
        _conditions(maxOnNewLines: 3),
        scope: ResultScope.changed,
        duplication: _duplication(
          {
            'lib/a.dart': fileDuplication(codeLines: 30),
            'lib/new.dart': fileDuplication(codeLines: 30, duplicated: 12),
          },
          newLines: {
            'lib/a.dart': _linesNew(1, 30),
            'lib/new.dart': const AllLinesNew(),
          },
        ),
      );

      expect(_shown(outcome), [
        'duplication new_lines most 3 | failed | 20.0 | 11 to change',
      ]);
    });

    test('passes where the share of the new lines stays within the '
        'ceiling', () {
      final outcome = judgeDuplicationConditions(
        _conditions(maxOnNewLines: 3),
        scope: ResultScope.changed,
        duplication: _duplication(
          {'lib/a.dart': fileDuplication(codeLines: 100, duplicated: 3)},
          newLines: {'lib/a.dart': const AllLinesNew()},
        ),
      );

      expect(_shown(outcome), [
        'duplication new_lines most 3 | passed | 3.0 | 0 to change',
      ]);
    });

    test('is not judged for a change of fewer new code lines than the small '
        'change, and says how many it has', () {
      ConditionOutcome withNew(int lines, {int? smallChange}) =>
          judgeDuplicationConditions(
            _conditions(maxOnNewLines: 3, smallChange: smallChange),
            scope: ResultScope.changed,
            duplication: _duplication(
              {'lib/a.dart': fileDuplication(codeLines: 40, duplicated: 40)},
              newLines: {'lib/a.dart': _linesNew(1, lines)},
            ),
          ).single;

      expect(_shown([withNew(19), withNew(1, smallChange: 2)]), [
        'duplication new_lines most 3 | not_judged | 100.0 | 19 to change | '
            'the change has 19 new code lines, fewer than the small change '
            'of 20',
        'duplication new_lines most 3 | not_judged | 100.0 | 1 to change | '
            'the change has 1 new code line, fewer than the small change of '
            '2',
      ]);
      expect(withNew(20).status, ConditionStatus.failed);
      expect(withNew(1, smallChange: 1).status, ConditionStatus.failed);
    });

    test('is not judged where the change has no new code line, whatever the '
        'small change', () {
      final outcome = judgeDuplicationConditions(
        _conditions(maxOnNewLines: 3, smallChange: 0),
        scope: ResultScope.changed,
        duplication: _duplication(
          {'lib/a.dart': fileDuplication(codeLines: 10, duplicated: 10)},
          newLines: {
            'lib/a.dart': SomeLinesNew(const [11, 12]),
          },
        ),
      );

      expect(_shown(outcome), [
        'duplication new_lines most 3 | not_judged | 0 to change | the change '
            'has no new code line',
      ]);
    });

    test('is not judged in the project judgement, which judges no '
        'change', () {
      expect(
        _shown(
          judgeDuplicationConditions(
            _conditions(maxOnNewLines: 3),
            scope: ResultScope.project,
            duplication: _duplication({
              'lib/a.dart': fileDuplication(codeLines: 10, duplicated: 10),
            }),
          ),
        ),
        [
          'duplication new_lines most 3 | not_judged | the project judgement '
              'judges no change; the gate on a change judges it',
        ],
      );
    });
  });
}
