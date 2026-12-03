import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/reporters/json_coverage.dart';
import 'package:assay_cli/src/reporters/json_duplication.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/json_values.dart';
import '../support/metric_reports.dart';
import '../support/violations.dart';

Map<String, Object?> _decoded(AssayResult result) =>
    jsonDecode(const JsonReporter().report(result)) as Map<String, Object?>;

void main() {
  group('the JSON reporter, for a result of the gate on a change,', () {
    final known = violationIn('lib/a.dart', line: 3);
    final outcome = decideGate(
      InputParts(
        files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
        changedFiles: ['lib/a.dart', 'lib/broken.dart'],
        compileErrors: [compileErrorIn('lib/broken.dart')],
        violations: [
          known,
          violationIn(
            'lib/a.dart',
            line: 4,
            of: const Reported(fixAvailable: true),
          ),
          advisoryIn('lib/a.dart'),
        ],
        baseline: baselineWith(known: [known], added: 2),
        newSuppressions: [newSuppressionIn('lib/a.dart')],
        newCoverageIgnores: [
          newCoverageIgnoreIn('lib/a.dart', line: 8),
          newCoverageIgnoreIn('lib/broken.dart', kind: CoverageIgnoreKind.file),
        ],
        wholeProject: WholeProjectResults(
          violations: [crossFileIn('lib/untouched.dart')],
          compileErrors: [compileErrorIn('lib/elsewhere.dart')],
        ),
      ).input,
    );
    final written = _decoded(outcome.result);

    test('names the command, the scope, the verdict and every way in '
        'which the gate fails', () {
      expect(written['command'], 'gate');
      expect(written['scope'], 'changed');
      expect(written['verdict'], 'fail');
      expect(written['failedBecause'], [
        'blocking_violation',
        'compile_error',
        'baseline_growth',
      ]);
    });

    test('names advisory_violation among the ways in which the gate fails '
        'where assay.gate.fail_on_advisory is true, and keeps the tier of '
        'the violation advisory', () {
      final failing = _decoded(
        decideGate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            violations: [advisoryIn('lib/a.dart')],
            failsOnAdvisory: true,
          ).input,
        ).result,
      );

      expect(failing['verdict'], 'fail');
      expect(failing['failedBecause'], ['advisory_violation']);
      expect(
        jsonObject(jsonList(failing['violations']).single)['tier'],
        'advisory',
      );
      expect(failing['conditions'], isEmpty);
    });

    test('counts what the gate found', () {
      expect(written['summary'], {
        'filesJudged': 2,
        'filesNotJudged': 2,
        'blocking': 2,
        'advisory': 2,
        'newSuppressions': 1,
        'newCoverageIgnores': 2,
        'inBaseline': 1,
        'crossFile': 1,
        'projectFile': 0,
      });
    });

    test('lists the coverage-ignore comments the change added, each with '
        'its place, its kind and its identity, also in a file that does '
        'not compile, and fails on none of them', () {
      expect(written['newCoverageIgnores'], [
        {
          'file': 'lib/a.dart',
          'line': 8,
          'column': 3,
          'kind': 'line',
          'identity': 'the coverage:ignore-line on line 8 of lib/a.dart',
        },
        {
          'file': 'lib/broken.dart',
          'line': 30,
          'column': 3,
          'kind': 'file',
          'identity': 'the coverage:ignore-file on line 30 of lib/broken.dart',
        },
      ]);
      final passing = _decoded(
        decideGate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            newCoverageIgnores: [
              for (final kind in CoverageIgnoreKind.values)
                newCoverageIgnoreIn('lib/a.dart', kind: kind),
            ],
          ).input,
        ).result,
      );
      expect(passing['verdict'], 'pass');
      expect(
        [
          for (final added in jsonList(passing['newCoverageIgnores']))
            jsonObject(added)['kind'],
        ],
        ['line', 'start', 'end', 'file'],
      );
      expect(passing['summary'], containsPair('newCoverageIgnores', 4));
    });

    test('says of each file whether it is a changed file', () {
      expect(written['files'], [
        {
          'path': 'lib/a.dart',
          'changed': true,
          'status': 'judged',
          'notJudgedBecause': <String>[],
        },
        {
          'path': 'lib/broken.dart',
          'changed': true,
          'status': 'not_judged',
          'notJudgedBecause': ['compile_error'],
        },
        {
          'path': 'lib/elsewhere.dart',
          'changed': false,
          'status': 'not_judged',
          'notJudgedBecause': ['compile_error'],
        },
        {
          'path': 'lib/untouched.dart',
          'changed': false,
          'status': 'judged',
          'notJudgedBecause': <String>[],
        },
      ]);
    });

    test('says of each violation whether it has a fix', () {
      expect(
        [
          for (final violation in jsonList(written['violations']))
            jsonObject(violation)['fixAvailable'],
        ],
        [false, true, false, false],
      );
    });

    test('says of each suppression whether it is a new suppression', () {
      final added = newSuppressionIn('lib/a.dart', justified: false);
      final written = _decoded(
        decideGate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            suppressions: [
              recorded(newSuppressionIn('lib/a.dart', line: 4)),
              recorded(added),
            ],
            newSuppressions: [added],
          ).input,
        ).result,
      );

      expect(written['suppressions'], [
        {
          'file': 'lib/a.dart',
          'line': 4,
          'scope': 'line',
          'codes': ['assay/avoid_dynamic'],
          'justified': true,
          'new': false,
        },
        {
          'file': 'lib/a.dart',
          'line': 20,
          'scope': 'line',
          'codes': ['assay/avoid_dynamic'],
          'justified': false,
          'new': true,
        },
      ]);
      expect(written['summary'], containsPair('newSuppressions', 1));
    });

    test('lists the configuration changes of the change, each with its key '
        'and its value before and after, and none where there is none', () {
      final changed = _decoded(
        decideGate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            configurationChanges: const [
              ruleSwitchedOff,
              ConfigurationChange(
                key: 'assay.exclude',
                before: ['**/*.g.dart'],
                after: ['**/*.g.dart', 'lib/legacy/**'],
              ),
              ConfigurationChange(key: 'preset', before: null, after: 'core'),
            ],
          ).input,
        ).result,
      );

      expect(changed['configurationChanges'], [
        {
          'key': 'assay.rules.avoid_dynamic.enabled',
          'before': true,
          'after': false,
        },
        {
          'key': 'assay.exclude',
          'before': ['**/*.g.dart'],
          'after': ['**/*.g.dart', 'lib/legacy/**'],
        },
        {'key': 'preset', 'before': null, 'after': 'core'},
      ]);
      expect(changed['verdict'], 'pass');
      expect(written['configurationChanges'], isEmpty);
    });

    test('carries the path of the full report after the other fields, and '
        'no message: a caller composes its own from them', () {
      expect(written.containsKey('message'), isFalse);
      expect(written['report'], {'path': reportPath});
      expect(written.keys.skipWhile((key) => key != 'configurationChanges'), [
        'configurationChanges',
        'report',
        'change',
        'newSuppressions',
        'newCoverageIgnores',
        'conditions',
        'baselineGrowth',
        'crossFilePass',
        'notes',
        'warnings',
      ]);
    });
  });

  test('the JSON reporter lists no coverage-ignore comment for the project '
      'judgement of the gate, and counts none for any other result', () {
    final project = _decoded(
      decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
        ).input,
      ).result,
    );
    final check = _decoded(
      AssayResult(
        command: 'check',
        scope: ResultScope.project,
        configuration: const InputParts().input.analysis.configuration,
        files: const [],
        compileErrors: const [],
        violations: const [],
        hiddenViolations: const [],
        suppressions: const [],
      ),
    );

    expect(project['newCoverageIgnores'], isEmpty);
    expect(project['summary'], containsPair('newCoverageIgnores', 0));
    expect(check.keys, isNot(contains('newCoverageIgnores')));
    expect(check['summary'], containsPair('newCoverageIgnores', 0));
  });

  group('the JSON reporter, for a result of the gate judged against a '
      'baseline,', () {
    final known = violationIn('lib/old.dart', line: 3);
    final crossFile = crossFileIn('lib/untouched.dart');
    Map<String, Object?> written(ResultScope scope) => _decoded(
      decideGate(
        InputParts(
          scope: scope,
          files: [judged('lib/old.dart')],
          changedFiles: ['lib/old.dart'],
          violations: [known, violationIn('lib/old.dart', line: 4)],
          baseline: baselineWith(known: [known, crossFile]),
          wholeProject: WholeProjectResults(violations: [crossFile]),
        ).input,
      ).result.withBaseline(
        ResultBaseline(
          file: 'assay_baseline.json',
          size: 2,
          removedNow: 1,
          growth: const [],
          known: [known.fingerprint, crossFile.fingerprint],
        ),
      ),
    );
    List<Object?> baselineOfEach(Map<String, Object?> result) => [
      for (final violation in jsonList(result['violations']))
        jsonObject(violation)['baseline'],
    ];

    test('says of each violation of the project judgement whether the '
        'baseline knows it, and writes the state of the baseline', () {
      final project = written(ResultScope.project);

      expect(baselineOfEach(project), ['known', 'new', 'known']);
      expect(project['baseline'], {
        'file': 'assay_baseline.json',
        'size': 2,
        'removedNow': 1,
        'growth': isEmpty,
      });
      expect(project['summary'], containsPair('inBaseline', 2));
    });

    test('writes null for a violation of a rule on a change, where the '
        'baseline does not apply to it, and says it of a result of a '
        'cross-file check, where it does', () {
      final changed = written(ResultScope.changed);

      expect(baselineOfEach(changed), [null, null, 'known']);
      expect(changed['baseline'], containsPair('removedNow', 1));
    });
  });

  test('the JSON reporter writes neither a message nor a report path for '
      'a result that is not one of the gate', () {
    final written = _decoded(
      AssayResult(
        command: 'check',
        scope: ResultScope.project,
        configuration: const InputParts().input.analysis.configuration,
        files: const [],
        compileErrors: const [],
        violations: const [],
        hiddenViolations: const [],
        suppressions: const [],
      ),
    );

    expect(written.keys, isNot(contains('message')));
    expect(written.keys, isNot(contains('report')));
  });

  group('the JSON reporter, for the gate conditions,', () {
    final coverage = ProjectCoverage(
      report: 'coverage/lcov.info',
      files: [
        fileCoverage('lib/a.dart', coverable: 10, covered: 4),
        unlistedFile('lib/new.dart', coverable: 6),
        fileCoverage('lib/old.dart', coverable: 20, covered: 20),
      ],
      leftOut: 1,
      outsideProject: 0,
    );
    final conditions = [
      conditionOn(
        ConditionTarget.newLines,
        status: ConditionStatus.failed,
        lines: (covered: 2, coverable: 10),
      ),
      notJudgedOn(
        ConditionTarget.overall,
        'the coverage report is older than lib/a.dart',
        least: 72.5,
      ),
    ];
    Map<String, Object?> written(
      ResultScope scope, {
      GateCoverage? coverage,
      GateDuplication? duplication,
      List<ConditionOutcome> conditions = const [],
    }) => _decoded(
      decideGate(
        InputParts(
          scope: scope,
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          conditions: conditions,
          coverage: coverage,
          duplication: duplication,
        ).input,
      ).result,
    );

    test('writes each condition with what it counts, its threshold, the '
        'share measured, its status and why it was not judged, and fails '
        'by a failed one', () {
      final changed = written(ResultScope.changed, conditions: conditions);

      expect(changed['conditions'], [
        {
          'metric': 'coverage',
          'on': 'new_lines',
          'least': 80,
          'most': null,
          'value': 20.0,
          'status': 'failed',
          'why': null,
        },
        {
          'metric': 'coverage',
          'on': 'overall',
          'least': 72.5,
          'most': null,
          'value': null,
          'status': 'not_judged',
          'why': 'the coverage report is older than lib/a.dart',
        },
      ]);
      expect(changed['failedBecause'], ['gate_condition']);
    });

    test('writes no condition where the configuration writes none, and no '
        'coverage where the gate was given no report', () {
      for (final scope in [ResultScope.changed, ResultScope.project]) {
        final result = written(scope);

        expect(result['conditions'], isEmpty);
        expect(result.keys, isNot(contains('coverage')));
      }
    });

    test('writes the coverage on a change with the new lines of each changed '
        'file measured, and their sum after the total', () {
      final changed = written(
        ResultScope.changed,
        coverage: GateCoverage(
          coverage,
          newLines: {
            'lib/a.dart': SomeLinesNew(const [1, 2, 3, 9, 10, 11]),
            'lib/new.dart': const AllLinesNew(),
            'test/a_test.dart': const AllLinesNew(),
          },
        ),
      );
      final coverageWritten = jsonObject(changed['coverage']);

      expect(coverageWritten.keys, [
        'report',
        'files',
        'total',
        'newLines',
        'notInReport',
        'leftOut',
        'outsideProject',
        'gone',
      ]);
      expect(coverageWritten['files'], [
        {
          'path': 'lib/a.dart',
          'coverableLines': 10,
          'coveredLines': 4,
          'ignoredLines': 0,
          'inReport': true,
          'stale': false,
          'newCoverableLines': 5,
          'newCoveredLines': 3,
        },
        {
          'path': 'lib/new.dart',
          'coverableLines': 6,
          'coveredLines': 0,
          'ignoredLines': 0,
          'inReport': false,
          'stale': false,
          'newCoverableLines': 6,
          'newCoveredLines': 0,
        },
        {
          'path': 'lib/old.dart',
          'coverableLines': 20,
          'coveredLines': 20,
          'ignoredLines': 0,
          'inReport': true,
          'stale': false,
        },
      ]);
      expect(coverageWritten['total'], {
        'coverableLines': 36,
        'coveredLines': 24,
        'percent': 66.6,
      });
      expect(coverageWritten['newLines'], {
        'coverableLines': 11,
        'coveredLines': 3,
        'percent': 27.2,
      });
    });

    test('writes the coverage of the project judgement as the metric report '
        'does, with no new lines', () {
      final project = written(
        ResultScope.project,
        coverage: GateCoverage(coverage),
      );

      expect(
        project['coverage'],
        jsonDecode(jsonEncode(coverageJson(coverage))),
      );
      expect(jsonObject(project['coverage']).keys, isNot(contains('newLines')));
    });

    test('writes a ceiling, a condition on duplication, with the most its '
        'share may reach and no least, after the conditions on coverage', () {
      final changed = written(
        ResultScope.changed,
        conditions: [...conditions, ...failedDuplicationConditions()],
      );

      expect(jsonList(changed['conditions']).skip(2), [
        {
          'metric': 'duplication',
          'on': 'new_lines',
          'least': null,
          'most': 2.5,
          'value': 3.0,
          'status': 'failed',
          'why': null,
        },
        {
          'metric': 'duplication',
          'on': 'overall',
          'least': null,
          'most': 5,
          'value': 5.7,
          'status': 'failed',
          'why': null,
        },
      ]);
    });

    test('writes the duplication on a change after the coverage, with the '
        'new lines of each changed file the check read, and their sum after '
        'the total', () {
      final changed = written(
        ResultScope.changed,
        coverage: GateCoverage(coverage),
        duplication: changedDuplication(),
      );
      final duplicationWritten = jsonObject(changed['duplication']);

      expect(changed.keys.skipWhile((key) => key != 'coverage').take(2), [
        'coverage',
        'duplication',
      ]);
      expect(duplicationWritten, {
        'minTokens': 100,
        'minLines': 10,
        'files': [
          {
            'path': 'lib/a.dart',
            'codeLines': 400,
            'duplicatedLines': 12,
            'regions': 1,
            'newCodeLines': 400,
            'newDuplicatedLines': 12,
          },
          {
            'path': 'lib/b.dart',
            'codeLines': 600,
            'duplicatedLines': 45,
            'regions': 2,
          },
        ],
        'total': {'codeLines': 1000, 'duplicatedLines': 57, 'percent': 5.7},
        'newLines': {'codeLines': 400, 'duplicatedLines': 12, 'percent': 3.0},
        'blocks': 2,
      });
    });

    test('writes the duplication of the project judgement as the metric '
        'report does, with no new lines, and none where the gate was not '
        'asked to judge it', () {
      final duplication = changedDuplication().project;
      final project = written(
        ResultScope.project,
        duplication: GateDuplication(duplication),
      );

      expect(
        project['duplication'],
        jsonDecode(jsonEncode(duplicationJson(duplication))),
      );
      expect(written(ResultScope.changed).keys, isNot(contains('duplication')));
    });
  });
}
