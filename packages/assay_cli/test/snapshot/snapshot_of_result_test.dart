/// The snapshot of a result of the gate on the whole project and of one of
/// `metrics`, built by hand, as the record writes it.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/snapshot/snapshot_json.dart';
import 'package:assay_cli/src/snapshot/snapshot_of_result.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/json_values.dart';
import '../support/metric_reports.dart';
import '../support/violations.dart';

/// A run on the day of the snapshot, at a commit of the branch `main`.
final _place = SnapshotPlace(
  at: DateTime.utc(2026, 11, 26, 10),
  commit: SnapshotCommit(
    id: '3f1c2ab4d5e6f708192a3b4c5d6e7f8091a2b3c4',
    committedAt: DateTime.utc(2026, 11, 26, 9, 58, 12),
    branch: 'main',
  ),
  versions: const SnapshotVersions(assay: '0.1.0', assayLints: '0.1.0'),
  package: 'gift_list',
);

/// The fields of [_place] as the record writes them.
const Map<String, Object?> _placeFields = {
  'schema': 'assay.snapshot/1',
  'at': '2026-11-26T10:00:00Z',
  'commit': {
    'id': '3f1c2ab4d5e6f708192a3b4c5d6e7f8091a2b3c4',
    'committedAt': '2026-11-26T09:58:12Z',
    'branch': 'main',
  },
  'versions': {'assay': '0.1.0', 'assayLints': '0.1.0'},
  'package': 'gift_list',
};

/// The record of [result] at [_place].
Map<String, Object?> _recordOf(AssayResult result) =>
    snapshotJson(snapshotOf(result, _place));

/// The project judgement of the gate with the two rules `max_parameters`
/// and `avoid_dynamic` on: in `lib/old.dart` a blocking and an advisory
/// violation of assay's rules and a result of `unused_code`, which the
/// baseline holds, and in `lib/new.dart` a blocking and an advisory
/// violation of the same rules and one of the SDK lint
/// `unawaited_futures`, which it does not; two suppressions; and
/// `lib/broken.dart`, which does not compile. The baseline holds 52
/// entries in three growth records, two of them added since the previous
/// commit.
AssayResult _projectJudgement() {
  final knownBlocking = violationIn('lib/old.dart', line: 3);
  final knownAdvisory = advisoryIn('lib/old.dart');
  final unused = crossFileIn('lib/old.dart');
  return decideGate(
    InputParts(
      scope: ResultScope.project,
      rulesOn: const ['max_parameters', 'avoid_dynamic'],
      files: [
        judged('lib/new.dart'),
        judged('lib/old.dart'),
        notJudged('lib/broken.dart'),
      ],
      compileErrors: [compileErrorIn('lib/broken.dart')],
      violations: [
        knownBlocking,
        violationIn('lib/new.dart', line: 4),
        knownAdvisory,
        advisoryIn('lib/new.dart'),
        violationIn(
          'lib/new.dart',
          line: 9,
          of: const Reported(
            rule: 'unawaited_futures',
            source: ViolationSource.sdk,
            message: 'Missing an await.',
            howToFix: 'Await the future.',
          ),
        ),
      ],
      suppressions: [
        recorded(newSuppressionIn('lib/old.dart')),
        recorded(newSuppressionIn('lib/new.dart', line: 30)),
      ],
      baseline: baselineWith(known: [knownBlocking, knownAdvisory, unused]),
      wholeProject: WholeProjectResults(violations: [unused]),
    ).input,
  ).result.withBaseline(
    ResultBaseline(
      file: 'assay_baseline.json',
      size: 52,
      removedNow: 1,
      growth: [
        for (var seq = 1; seq <= 3; seq++)
          BaselineGrowthRecord(
            seq: seq,
            at: DateTime.utc(2026, 11, 20 + seq),
            added: seq,
          ),
      ],
      known: [
        knownBlocking.fingerprint,
        knownAdvisory.fingerprint,
        unused.fingerprint,
      ],
      sincePreviousCommit: const BaselineGrowthSince(
        commit: '1a2b3c4',
        added: 2,
      ),
    ),
  );
}

/// The project judgement of the gate with a coverage report and the
/// duplicated code: 722 of the 999 coverable lines of `lib/a.dart` ran, a
/// condition of at least 70 % passes on them, and 21 of its 999 code lines
/// are duplicated, over a ceiling of 2 %.
AssayResult _judgedWithShares() => decideGate(
  InputParts(
    scope: ResultScope.project,
    files: [judged('lib/a.dart')],
    conditions: [
      conditionOn(
        ConditionTarget.overall,
        lines: (covered: 722, coverable: 999),
        least: 70,
      ),
      ceilingOn(
        ConditionTarget.overall,
        lines: (duplicated: 21, codeLines: 999),
        most: 2,
        status: ConditionStatus.failed,
      ),
    ],
    coverage: GateCoverage(
      ProjectCoverage(
        report: 'coverage/lcov.info',
        files: [fileCoverage('lib/a.dart', coverable: 999, covered: 722)],
        leftOut: 0,
        outsideProject: 0,
      ),
    ),
    duplication: GateDuplication(
      ReportedDuplication(
        settings: defaultCloneSettings,
        files: {'lib/a.dart': fileDuplication(codeLines: 999, duplicated: 21)},
        blocks: 1,
      ),
    ),
  ).input,
).result;

void main() {
  group('The snapshot of the project judgement of the gate', () {
    test('holds when and where the run was, the configuration with the '
        'number and the digest of the rules on, the files, the verdict, '
        'the violations by tier and by rule, new and known, the '
        'suppressions and the baseline', () {
      expect(_recordOf(_projectJudgement()), {
        ..._placeFields,
        'command': 'gate',
        'configuration': {
          'preset': 'core',
          'rulesOn': 2,
          'rules': '8e0e4e53b9e7c19e',
          'errors': 0,
        },
        'files': {'judged': 2, 'notJudged': 1},
        'gate': {
          'verdict': 'fail',
          'failedBecause': ['blocking_violation', 'compile_error'],
          'conditions': <Object?>[],
        },
        'violations': {
          'blocking': {'new': 2, 'known': 1},
          'advisory': {'new': 1, 'known': 2},
          'byRule': [
            _rule('avoid_dynamic', 'assay', 'blocking', (1, 1)),
            _rule('max_function_length', 'assay', 'advisory', (1, 1)),
            _rule('unawaited_futures', 'sdk', 'blocking', (1, 0)),
            _rule('unused_code', 'cross_file', 'advisory', (0, 1)),
          ],
          'suppressions': 2,
        },
        'baseline': {
          'size': 52,
          'growthRecords': 3,
          'addedSincePreviousCommit': 2,
        },
      });
    });

    test('holds the conditions of the gate, the line coverage rounded down '
        'and the duplicated code rounded up, by their counts; every '
        'violation is new without a baseline file, which leaves the '
        'baseline out', () {
      final record = _recordOf(_judgedWithShares());

      expect(record['gate'], {
        'verdict': 'fail',
        'failedBecause': ['gate_condition'],
        'conditions': [
          {
            'metric': 'coverage',
            'on': 'overall',
            'bound': 'least',
            'threshold': 70,
            'value': 72.2,
            'status': 'passed',
          },
          {
            'metric': 'duplication',
            'on': 'overall',
            'bound': 'most',
            'threshold': 2,
            'value': 2.2,
            'status': 'failed',
          },
        ],
      });
      expect(record['coverage'], {
        'coverableLines': 999,
        'coveredLines': 722,
        'percent': 72.2,
      });
      expect(record['duplication'], {
        'codeLines': 999,
        'duplicatedLines': 21,
        'percent': 2.2,
      });
      expect(record['violations'], {
        'blocking': {'new': 0, 'known': 0},
        'advisory': {'new': 0, 'known': 0},
        'byRule': <Object?>[],
        'suppressions': 0,
      });
      expect(record, isNot(contains('baseline')));
      expect(record, isNot(contains('metrics')));
    });

    test('under a configuration error holds the errors, the verdict and '
        'why it fails, and none of the parts that are counted', () {
      final result = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
          configurationErrors: const [configurationError],
          conditions: [
            conditionOn(
              ConditionTarget.overall,
              lines: (covered: 1, coverable: 2),
              least: 70,
            ),
          ],
        ).input,
      ).result;

      expect(_recordOf(result), {
        ..._placeFields,
        'command': 'gate',
        'configuration': {
          'preset': 'core',
          'rulesOn': 1,
          'rules': 'a5e92b8142e271a1',
          'errors': 1,
        },
        'gate': {
          'verdict': 'fail',
          'failedBecause': ['configuration_error'],
          'conditions': <Object?>[],
        },
      });
    });
  });

  group('The snapshot of the gate where assay.gate.fail_on_advisory is '
      'true', () {
    test('records that the gate failed on an advisory violation that the '
        'baseline does not know', () {
      final known = advisoryIn('lib/old.dart');
      final record = _recordOf(
        decideGate(
          InputParts(
            scope: ResultScope.project,
            files: [judged('lib/old.dart'), judged('lib/new.dart')],
            violations: [known, advisoryIn('lib/new.dart')],
            baseline: baselineWith(known: [known]),
            failsOnAdvisory: true,
          ).input,
        ).result,
      );

      expect(record['gate'], {
        'verdict': 'fail',
        'failedBecause': ['advisory_violation'],
        'conditions': <Object?>[],
      });
      expect(jsonObject(record['violations'])['advisory'], {
        'new': 1,
        'known': 1,
      });
    });
  });

  group('The snapshot of the metric report', () {
    test('holds the code lines and the limit, the number measured, the sum, '
        'the highest, over limit, suppressed and taken over of each of the '
        'seven metrics, with the line coverage and the duplicated code', () {
      final record = _recordOf(
        metricReportResult(
          coverage: cartCoverage(),
          duplication: cartDuplication(),
        ),
      );

      expect(record, {
        ..._placeFields,
        'command': 'metrics',
        'configuration': {
          'preset': 'strict',
          'rulesOn': 0,
          'rules': 'e3b0c44298fc1c14',
          'errors': 0,
        },
        'files': {'judged': 2, 'notJudged': 1},
        'metrics': {
          'codeLines': 480,
          'byMetric': {
            'cyclomaticComplexity': _aggregate(10, [3, 15, 12, 1, 0, 0]),
            'cognitiveComplexity': _aggregate(15, [3, 15, 14, 0, 0, 0]),
            'functionLength': _aggregate(40, [3, 113, 80, 0, 0, 0]),
            'nestingDepth': _aggregate(3, [3, 2, 2, 0, 0, 0]),
            'parameterCount': _aggregate(4, [3, 6, 5, 1, 1, 0]),
            'methodsPerClass': _aggregate(null, [1, 2, 2, 0, 0, 0]),
            'fileLength': _aggregate(400, [2, 540, 420, 0, 0, 0]),
          },
        },
        'coverage': {'coverableLines': 44, 'coveredLines': 30, 'percent': 68.1},
        'duplication': {
          'codeLines': 100,
          'duplicatedLines': 32,
          'percent': 32.0,
        },
      });
    });

    test('counts the values taken over apart from the suppressed ones', () {
      final byMetric = _byMetricOf(_recordOf(takenOverReportResult()));

      expect(
        byMetric['cyclomaticComplexity'],
        _aggregate(10, [3, 29, 12, 2, 0, 1]),
      );
      expect(
        byMetric['cognitiveComplexity'],
        _aggregate(15, [3, 39, 22, 2, 1, 0]),
      );
      expect(byMetric['nestingDepth'], _aggregate(3, [3, 9, 4, 2, 0, 2]));
    });

    test('under a configuration error holds the errors and no metric', () {
      final record = _recordOf(
        metricResultOf(
          MetricReport(limits: strictLimits, files: const []),
          configurationErrors: const [configurationError],
        ),
      );

      expect(record.keys, [
        'schema',
        'command',
        'at',
        'commit',
        'versions',
        'package',
        'configuration',
      ]);
      expect(record['configuration'], containsPair('errors', 1));
    });
  });

  test('The digest of the rules is of their names in sorted order, each on '
      'a line of its own', () {
    expect(
      rulesDigestOf(['max_parameters', 'avoid_dynamic']),
      '8e0e4e53b9e7c19e',
    );
    expect(rulesDigestOf(const []), 'e3b0c44298fc1c14');
  });

  test('A run at no commit, of a project that resolves no assay_lints and '
      'states no package name, records each as null', () {
    final record = snapshotJson(
      snapshotOf(
        takenOverReportResult(),
        SnapshotPlace(
          at: DateTime.utc(2026, 11, 26, 10, 0, 7),
          versions: const SnapshotVersions(assay: '0.1.0'),
        ),
      ),
    );

    expect(record, containsPair('at', '2026-11-26T10:00:07Z'));
    expect(record, containsPair('commit', null));
    expect(
      record,
      containsPair('versions', {'assay': '0.1.0', 'assayLints': null}),
    );
    expect(record, containsPair('package', null));
  });
}

/// The violations of [rule] from [source], of [tier], as the record counts
/// them: [counts] holds how many are new and how many known.
Map<String, Object?> _rule(
  String rule,
  String source,
  String tier,
  (int, int) counts,
) => {
  'rule': rule,
  'source': source,
  'tier': tier,
  'new': counts.$1,
  'known': counts.$2,
};

/// The aggregate of a metric under [limit], as the record writes it:
/// [counts] holds how many values were measured, their sum, the highest,
/// how many are over their limit, and of those how many are suppressed and
/// how many taken over.
Map<String, Object?> _aggregate(int? limit, List<int> counts) => {
  'limit': limit,
  'measured': counts[0],
  'sum': counts[1],
  'highest': counts[2],
  'overLimit': counts[3],
  'suppressed': counts[4],
  'takenOver': counts[5],
};

/// The aggregates of the metrics of [record].
Map<String, Object?> _byMetricOf(Map<String, Object?> record) =>
    jsonObject(jsonObject(record['metrics'])['byMetric']);
