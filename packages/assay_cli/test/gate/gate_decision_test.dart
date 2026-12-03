import 'package:assay/assay.dart' show Tier;
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/metric_reports.dart';
import '../support/violations.dart';

/// The Android manifest of the main source set of an app.
const _manifest = 'android/app/src/main/AndroidManifest.xml';

/// The property list of the iOS app.
const _infoPlist = 'ios/Runner/Info.plist';

/// What a result of a project-file check would report if its check were
/// blocking, which none is.
const _blockingOfAProjectFile = Reported(
  rule: 'cleartext_traffic_allowed',
  source: ViolationSource.projectFile,
  message: 'The app may load any page over plain HTTP.',
);

void main() {
  group('on a change the gate', () {
    test('passes when the changed files hold nothing that fails it', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.result.failedBecause, isEmpty);
      expect(outcome.result.command, 'gate');
      expect(outcome.result.scope, ResultScope.changed);
    });

    test('fails on a blocking violation in a changed file', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          violations: [violationIn('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
        ).input,
      );

      expect(outcome.result.verdict, Verdict.fail);
      expect(outcome.result.failedBecause, [FailureReason.blockingViolation]);
    });

    test('fails on a blocking violation from the standard analysis '
        'command as on one of a rule of assay', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          violations: [
            violationIn(
              'lib/a.dart',
              of: const Reported(
                rule: 'unused_local_variable',
                source: ViolationSource.sdk,
                howToFix: '',
              ),
            ),
          ],
          changedFiles: ['lib/a.dart'],
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.blockingViolation]);
    });

    test('fails on a changed file that does not compile', () {
      final outcome = decideGate(
        InputParts(
          files: [notJudged('lib/broken.dart')],
          compileErrors: [compileErrorIn('lib/broken.dart')],
          changedFiles: ['lib/broken.dart'],
        ).input,
      );

      expect(outcome.result.verdict, Verdict.fail);
      expect(outcome.result.failedBecause, [FailureReason.compileError]);
    });

    test('fails on a changed file that the analysis result has as not '
        'judged, also when no compile error of it is given', () {
      final outcome = decideGate(
        InputParts(
          files: [notJudged('lib/broken.dart')],
          changedFiles: ['lib/broken.dart'],
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.compileError]);
    });

    test('fails on baseline growth', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          baseline: baselineWith(added: 1),
        ).input,
      );

      expect(outcome.result.verdict, Verdict.fail);
      expect(outcome.result.failedBecause, [FailureReason.baselineGrowth]);
    });

    test('fails on a configuration error of the analysis result', () {
      final outcome = decideGate(
        const InputParts(
          analysisConfigurationErrors: [configurationError],
        ).input,
      );

      expect(outcome.result.verdict, Verdict.fail);
      expect(outcome.result.failedBecause, [FailureReason.configurationError]);
    });

    test('fails on a configuration error that something else than the '
        'analysis found, and the result names it with the others', () {
      const unreadableBaseline = ResultConfigurationError(
        file: 'assay_baseline.json',
        key: null,
        message: 'The baseline file cannot be read.',
      );
      final outcome = decideGate(
        const InputParts(
          analysisConfigurationErrors: [configurationError],
          configurationErrors: [unreadableBaseline],
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.configurationError]);
      expect(outcome.result.configuration.errors, [
        configurationError,
        unreadableBaseline,
      ]);
    });

    test('names every reason that applies, in the order of the result '
        'schema', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
          compileErrors: [compileErrorIn('lib/broken.dart')],
          violations: [violationIn('lib/a.dart')],
          changedFiles: ['lib/a.dart', 'lib/broken.dart'],
          baseline: baselineWith(added: 2),
          configurationErrors: [configurationError],
        ).input,
      );

      expect(outcome.result.failedBecause, [
        FailureReason.blockingViolation,
        FailureReason.compileError,
        FailureReason.baselineGrowth,
        FailureReason.configurationError,
      ]);
      expect(
        [for (final reason in outcome.result.failedBecause) reason.key],
        [
          'blocking_violation',
          'compile_error',
          'baseline_growth',
          'configuration_error',
        ],
      );
    });

    test('does not fail on advisory violations, on new suppressions that '
        'are justified, on configuration changes or on whole-project '
        'results', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          violations: [advisoryIn('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          newSuppressions: [newSuppressionIn('lib/a.dart')],
          configurationChanges: [ruleSwitchedOff],
          wholeProject: WholeProjectResults(
            violations: [crossFileIn('lib/untouched.dart')],
            compileErrors: [compileErrorIn('lib/elsewhere.dart')],
          ),
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.result.failedBecause, isEmpty);
    });

    test('passes the coverage-ignore comments the change added through, '
        'and fails on none of them, whatever their kind', () {
      final added = [
        for (final kind in CoverageIgnoreKind.values)
          newCoverageIgnoreIn('lib/a.dart', kind: kind),
        newCoverageIgnoreIn('test/a_test.dart'),
      ];
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart'), judged('test/a_test.dart')],
          changedFiles: ['lib/a.dart', 'test/a_test.dart'],
          newCoverageIgnores: added,
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.result.gate?.newCoverageIgnores, added);
    });

    test('reports a result of a project-file check in a file that is no '
        'changed file, lists that file as judged and not changed, applies '
        'the baseline to it, and fails on none of them, whatever its '
        'tier', () {
      final known = violationIn(_manifest, of: const Reported.projectFile());
      final blocking = violationIn(_infoPlist, of: _blockingOfAProjectFile);
      final inTheChange = violationIn('lib/a.dart');
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          violations: [inTheChange],
          changedFiles: ['lib/a.dart'],
          baseline: baselineWith(known: [known, inTheChange]),
          wholeProject: WholeProjectResults(violations: [known, blocking]),
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.blockingViolation]);
      expect(outcome.result.violations, [inTheChange, known, blocking]);
      expect(outcome.result.gate?.inBaseline, {
        inTheChange.fingerprint,
        known.fingerprint,
      });
      expect(outcome.result.baselineAppliesTo(known), isTrue);
      expect(outcome.result.baselineAppliesTo(inTheChange), isFalse);
      expect(
        {
          for (final file in outcome.result.files)
            file.path: '${file.status.key} changed: ${file.changed}',
        },
        {
          'lib/a.dart': 'judged changed: true',
          _manifest: 'judged changed: false',
          _infoPlist: 'judged changed: false',
        },
      );
    });

    test('ignores the baseline for a changed file: a blocking violation '
        'that the baseline knows fails it', () {
      final known = violationIn('lib/a.dart');
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          violations: [known],
          changedFiles: ['lib/a.dart'],
          baseline: baselineWith(known: [known]),
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.blockingViolation]);
    });

    test('treats a file with a compile error as not judged, whatever the '
        'analysis result says of it, and drops the violations in it', () {
      final outcome = decideGate(
        InputParts(
          // The second engine reports violations in a file that does not
          // compile as well.
          files: [judged('lib/broken.dart')],
          compileErrors: [compileErrorIn('lib/broken.dart')],
          violations: [
            violationIn(
              'lib/broken.dart',
              of: const Reported(
                rule: 'unused_import',
                source: ViolationSource.sdk,
              ),
            ),
          ],
          changedFiles: ['lib/broken.dart'],
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.compileError]);
      expect(outcome.result.violations, isEmpty);
      expect(outcome.result.filesNotJudged, 1);
      expect(outcome.result.filesJudged, 0);
    });

    test('keeps a compile error once that both engines reported', () {
      final outcome = decideGate(
        InputParts(
          files: [notJudged('lib/broken.dart')],
          compileErrors: [
            compileErrorIn('lib/broken.dart'),
            compileErrorIn('lib/broken.dart', line: 9),
            compileErrorIn('lib/broken.dart'),
          ],
          changedFiles: ['lib/broken.dart'],
        ).input,
      );

      expect(outcome.result.compileErrors, [
        compileErrorIn('lib/broken.dart'),
        compileErrorIn('lib/broken.dart', line: 9),
      ]);
    });

    test('judges nothing in a file that is not a changed file', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart'), judged('lib/untouched.dart')],
          violations: [
            violationIn('lib/untouched.dart'),
            advisoryIn('lib/untouched.dart'),
          ],
          changedFiles: ['lib/a.dart'],
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.result.violations, isEmpty);
      expect(
        [for (final file in outcome.result.files) file.path],
        ['lib/a.dart'],
      );
    });

    test('passes with no changed file, also when the analysis result '
        'holds the whole project', () {
      // An engine that is given no path judges the whole project.
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart'), judged('lib/b.dart')],
          violations: [violationIn('lib/a.dart'), violationIn('lib/b.dart')],
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.result.files, isEmpty);
      expect(outcome.result.violations, isEmpty);
    });

    test('does not fail on a compile error in a file that is not a '
        'changed file, and lists that file as not judged and not '
        'changed', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          compileErrors: [compileErrorIn('lib/elsewhere.dart')],
          changedFiles: ['lib/a.dart'],
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      final elsewhere = outcome.result.files.singleWhere(
        (file) => file.path == 'lib/elsewhere.dart',
      );
      expect(elsewhere.status, FileStatus.notJudged);
      expect(elsewhere.changed, isFalse);
      expect(
        outcome.result.files.singleWhere((file) => file.path == 'lib/a.dart'),
        isA<ResultFile>().having((file) => file.changed, 'changed', isTrue),
      );
    });
  });

  group('in the project judgement the gate', () {
    test('does not fail on a blocking violation that the baseline knows', () {
      final known = violationIn('lib/old.dart');
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/old.dart')],
          violations: [known],
          baseline: baselineWith(known: [known]),
        ).input,
      );

      expect(outcome.result.scope, ResultScope.project);
      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.result.gate?.inBaseline, {known.fingerprint});
    });

    test('does not fail on a result of a project-file check that the '
        'baseline does not know, whatever its tier, and lists its file as '
        'judged', () {
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
          wholeProject: WholeProjectResults(
            violations: [violationIn(_infoPlist, of: _blockingOfAProjectFile)],
          ),
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.result.violations.single.file, _infoPlist);
      expect(
        outcome.result.files.map((file) => '${file.path} ${file.status.key}'),
        ['lib/a.dart judged', '$_infoPlist judged'],
      );
    });

    test('fails on a blocking violation that the baseline does not know, '
        'in whichever file it is', () {
      final known = violationIn('lib/old.dart');
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/old.dart'), judged('lib/new.dart')],
          violations: [known, violationIn('lib/new.dart')],
          baseline: baselineWith(known: [known]),
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.blockingViolation]);
    });

    test('fails on every blocking violation when there is no baseline', () {
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/old.dart')],
          violations: [violationIn('lib/old.dart')],
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.blockingViolation]);
    });

    test('fails on a compile error', () {
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [notJudged('lib/broken.dart')],
          compileErrors: [compileErrorIn('lib/broken.dart')],
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.compileError]);
    });

    test('fails on a configuration error', () {
      final outcome = decideGate(
        const InputParts(
          scope: ResultScope.project,
          configurationErrors: [configurationError],
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.configurationError]);
    });

    test('does not fail on baseline growth, which fails the gate on a '
        'change only', () {
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
          baseline: baselineWith(added: 3),
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
    });

    test('lists no coverage-ignore comment, as it judges no change', () {
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
          newCoverageIgnores: [newCoverageIgnoreIn('lib/a.dart')],
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.result.gate?.newCoverageIgnores, isEmpty);
    });

    test('is not a judgement of given paths', () {
      expect(
        () => const InputParts(scope: ResultScope.paths).input,
        throwsArgumentError,
      );
    });
  });

  group('where assay.gate.fail_on_advisory is true the gate', () {
    test('fails on a change on an advisory violation in a changed file, '
        'whether the baseline knows it or not, and says so in its details', () {
      final known = advisoryIn('lib/old.dart');
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart'), judged('lib/old.dart')],
          violations: [advisoryIn('lib/a.dart'), known],
          changedFiles: ['lib/a.dart', 'lib/old.dart'],
          baseline: baselineWith(known: [known]),
          failsOnAdvisory: true,
        ).input,
      );
      final onlyKnown = decideGate(
        InputParts(
          files: [judged('lib/old.dart')],
          violations: [known],
          changedFiles: ['lib/old.dart'],
          baseline: baselineWith(known: [known]),
          failsOnAdvisory: true,
        ).input,
      );

      expect(outcome.result.verdict, Verdict.fail);
      expect(outcome.result.failedBecause, [FailureReason.advisoryViolation]);
      expect(outcome.result.gate?.failsOnAdvisory, isTrue);
      expect(onlyKnown.result.failedBecause, [FailureReason.advisoryViolation]);
    });

    test('does not fail on a change on an advisory violation in a file '
        'that is not a changed file, nor on a whole-project result', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart'), judged('lib/untouched.dart')],
          violations: [advisoryIn('lib/untouched.dart')],
          changedFiles: ['lib/a.dart'],
          wholeProject: WholeProjectResults(
            violations: [crossFileIn('lib/a.dart')],
          ),
          failsOnAdvisory: true,
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.result.failedBecause, isEmpty);
    });

    test('fails the project judgement on an advisory violation that the '
        'baseline does not know, and not on one it knows', () {
      final known = advisoryIn('lib/old.dart');
      Verdict verdictWith(List<ResultViolation> violations) => decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/old.dart'), judged('lib/new.dart')],
          violations: violations,
          baseline: baselineWith(known: [known]),
          failsOnAdvisory: true,
        ).input,
      ).result.verdict;
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/old.dart'), judged('lib/new.dart')],
          violations: [known, advisoryIn('lib/new.dart')],
          baseline: baselineWith(known: [known]),
          failsOnAdvisory: true,
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.advisoryViolation]);
      expect(verdictWith([known]), Verdict.pass);
    });

    test('does not fail the project judgement on a whole-project result '
        'that the baseline does not know', () {
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
          wholeProject: WholeProjectResults(
            violations: [
              crossFileIn('lib/a.dart'),
              violationIn(
                _manifest,
                of: const Reported(
                  rule: 'debuggable_app',
                  source: ViolationSource.projectFile,
                  tier: Tier.advisory,
                  message: 'The app is debuggable.',
                ),
              ),
            ],
          ),
          failsOnAdvisory: true,
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
    });

    test('names the blocking and the advisory violations both, in the '
        'order of the result schema', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
          compileErrors: [compileErrorIn('lib/broken.dart')],
          violations: [violationIn('lib/a.dart'), advisoryIn('lib/a.dart')],
          changedFiles: ['lib/a.dart', 'lib/broken.dart'],
          failsOnAdvisory: true,
        ).input,
      );

      expect(
        [for (final reason in outcome.result.failedBecause) reason.key],
        ['blocking_violation', 'advisory_violation', 'compile_error'],
      );
    });

    test('and where it is false, does not fail on advisory violations, '
        'and says so in its details', () {
      for (final scope in const [ResultScope.changed, ResultScope.project]) {
        final outcome = decideGate(
          InputParts(
            scope: scope,
            files: [judged('lib/a.dart')],
            violations: [advisoryIn('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
          ).input,
        );

        expect(outcome.result.verdict, Verdict.pass, reason: scope.key);
        expect(outcome.result.gate?.failsOnAdvisory, isFalse);
      }
    });
  });

  group('the gate conditions', () {
    final failed = conditionOn(
      ConditionTarget.newLines,
      status: ConditionStatus.failed,
      lines: (covered: 10, coverable: 16),
    );
    final coverage = GateCoverage(cartCoverage());

    test('fail the gate on a change where one failed, whatever else '
        'passes', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          conditions: [
            failed,
            conditionOn(
              ConditionTarget.overall,
              lines: (covered: 9, coverable: 10),
            ),
          ],
          coverage: coverage,
        ).input,
      );

      expect(outcome.result.verdict, Verdict.fail);
      expect(outcome.result.failedBecause, [FailureReason.gateCondition]);
      expect(outcome.result.gate?.conditions, hasLength(2));
      expect(outcome.result.gate?.coverage, same(coverage));
    });

    test('fail the project judgement where one failed, after the other '
        'reasons', () {
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
          violations: [violationIn('lib/a.dart')],
          conditions: [
            conditionOn(
              ConditionTarget.overall,
              status: ConditionStatus.failed,
              lines: (covered: 1, coverable: 10),
            ),
          ],
        ).input,
      );

      expect(outcome.result.failedBecause, [
        FailureReason.blockingViolation,
        FailureReason.gateCondition,
      ]);
    });

    test('do not fail the gate where each passed or was not judged, and '
        'are listed all the same', () {
      final conditions = [
        notJudgedOn(
          ConditionTarget.newLines,
          'no coverage report was given (`--coverage`)',
        ),
        conditionOn(
          ConditionTarget.overall,
          lines: (covered: 8, coverable: 10),
        ),
      ];
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          conditions: conditions,
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.result.gate?.conditions, conditions);
      expect(outcome.result.gate?.coverage, isNull);
    });

    test('are not listed under a configuration in error, where nothing is '
        'judged, and neither is the coverage', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          configurationErrors: [configurationError],
          conditions: [failed],
          coverage: coverage,
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.configurationError]);
      expect(outcome.result.gate?.conditions, isEmpty);
      expect(outcome.result.gate?.coverage, isNull);
    });

    test('fail the gate where a ceiling on duplication failed, in either '
        'judgement, with the one reason of every condition, and pass the '
        'duplication through', () {
      final duplication = changedDuplication();
      for (final scope in [ResultScope.changed, ResultScope.project]) {
        final outcome = decideGate(
          InputParts(
            scope: scope,
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            conditions: [
              conditionOn(
                ConditionTarget.overall,
                lines: (covered: 9, coverable: 10),
              ),
              ...failedDuplicationConditions().skip(1),
            ],
            duplication: duplication,
          ).input,
        );

        expect(outcome.result.failedBecause, [FailureReason.gateCondition]);
        expect(outcome.result.gate?.conditions, hasLength(2));
        expect(outcome.result.gate?.duplication, same(duplication));
      }
    });

    test('drop the duplication under a configuration in error with the '
        'conditions', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          configurationErrors: [configurationError],
          conditions: failedDuplicationConditions(),
          duplication: changedDuplication(),
        ).input,
      );

      expect(outcome.result.failedBecause, [FailureReason.configurationError]);
      expect(outcome.result.gate?.conditions, isEmpty);
      expect(outcome.result.gate?.duplication, isNull);
    });
  });
}
