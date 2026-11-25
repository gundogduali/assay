import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_inputs.dart';
import '../support/metric_reports.dart';
import '../support/violations.dart';

/// The console report of [input] as the gate decides it, in the plain form.
String _reportOf(GateInput input) =>
    const ConsoleReporter().report(decideGate(input).result);

void main() {
  group('the console report of the gate on a change', () {
    final everything = InputParts(
      files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
      changedFiles: ['lib/a.dart', 'lib/broken.dart'],
      compileErrors: [compileErrorIn('lib/broken.dart')],
      violations: [violationIn('lib/a.dart'), advisoryIn('lib/a.dart')],
      baseline: baselineWith(added: 2),
      newSuppressions: [
        newSuppressionIn('lib/a.dart'),
        newSuppression(
          'lib/a.dart',
          const Suppression(
            line: 2,
            column: 3,
            scope: SuppressionScope.file,
            appliesToLine: null,
            codes: ['unused_import'],
            isJustified: false,
          ),
        ),
        newSuppressionIn('lib/broken.dart', line: 7),
      ],
      newCoverageIgnores: [
        newCoverageIgnoreIn('lib/broken.dart', kind: CoverageIgnoreKind.file),
        newCoverageIgnoreIn('lib/a.dart'),
        newCoverageIgnoreIn(
          'lib/a.dart',
          line: 8,
          kind: CoverageIgnoreKind.start,
        ),
        newCoverageIgnoreIn(
          'lib/a.dart',
          line: 12,
          kind: CoverageIgnoreKind.end,
        ),
      ],
      configurationChanges: const [
        ruleSwitchedOff,
        ConfigurationChange(
          key: 'assay.rules.max_function_length.max_lines',
          before: null,
          after: 200,
        ),
      ],
      wholeProject: WholeProjectResults(
        violations: [crossFileIn('lib/untouched.dart')],
        compileErrors: [compileErrorIn('lib/elsewhere.dart')],
      ),
    ).input;

    test('prints everything the gate judged and reports: the scope in '
        'the first line, the files that are not judged, the violations, '
        'the rules, baseline growth, the new suppressions, the new '
        'coverage-ignore comments, the configuration changes, the verdict '
        'and what to do next', () {
      expect(_reportOf(everything), '''
assay gate * core * 1 rule * 2 changed files

lib/broken.dart                          [not judged * 1 compile error]
  x 3:15  invalid_assignment
          A value of type 'String' can't be assigned to 'int'.

lib/elsewhere.dart                       [not judged * 1 compile error * not a changed file]
  ! 3:15  invalid_assignment
          A value of type 'String' can't be assigned to 'int'.

lib/a.dart                               [2]
  x 12:9  avoid_dynamic
  ! 40:1  max_function_length

lib/untouched.dart                       [1]
  ! 5:1  unused_code

Rules
  avoid_dynamic        [x1 blocking]
    The type is dynamic.
    -> Name the type.
  max_function_length  [x1 advisory]
    The function is 72 lines long; the limit is 60.
    -> Split the function.
  unused_code          [x1 advisory]
    Nothing uses this function.
    -> Remove it, or use it.

Baseline growth  [2]
  growth record 2 of 2026-11-22T10:00:00.000Z, 2 entries added
    lib/grown_0.dart: avoid_dynamic
    lib/grown_1.dart: avoid_dynamic

New suppressions  [3]
  lib/a.dart
    2 ignore_for_file: unused_import - no justification
    20 ignore: assay/avoid_dynamic - justified
  lib/broken.dart
    7 ignore: assay/avoid_dynamic - justified

New coverage-ignore comments  [4]
  lib/a.dart
    8 coverage:ignore-start
    12 coverage:ignore-end
    30 coverage:ignore-line
  lib/broken.dart
    30 coverage:ignore-file

Configuration changes  [2]
  assay.rules.avoid_dynamic.enabled: true -> false
  assay.rules.max_function_length.max_lines: (not set) -> 200

x FAIL  1 blocking * 2 advisory * 2 of 2 files * 2 not judged
  Next: fix the compile errors and the blocking violations and remove the
        entries added to the baseline, then run `assay gate --scope changed`
        again.
''');
    });

    test('holds ASCII characters only and no escape code in the plain '
        'form', () {
      final text = _reportOf(everything);

      expect(nonAsciiIn(text), isEmpty);
      expect(text, withoutColour(text));
    });

    test('counts the changed files that are judged in the first line, and '
        'has no block that is empty', () {
      final text = _reportOf(
        InputParts(
          files: [judged('lib/a.dart'), judged('lib/b.dart')],
          changedFiles: ['lib/a.dart', 'lib/b.dart'],
        ).input,
      );

      expect(text, '''
assay gate * core * 1 rule * 2 changed files

ok PASS  0 blocking * 0 advisory * 0 of 2 files
''');
    });

    test('says of a blocking violation in a changed file that it is in '
        'the baseline and why it blocks, and of a violation that it has '
        'a fix', () {
      final known = violationIn('lib/a.dart', line: 3);
      final text = _reportOf(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: [
            known,
            violationIn(
              'lib/a.dart',
              line: 4,
              of: const Reported(fixAvailable: true),
            ),
            violationIn('lib/a.dart', line: 5),
          ],
          baseline: baselineWith(known: [known]),
        ).input,
      );

      expect(
        text,
        contains('''
lib/a.dart                               [3]
  x 3:9  avoid_dynamic  [in the baseline; blocks because its file was changed]
  x 4:9  avoid_dynamic  [fix available]
  x 5:9  avoid_dynamic
'''),
      );
    });

    test('lists a violation the baseline knows in a changed file all the '
        'same, with what it says of it, and counts none as not listed: the '
        'baseline does not apply to a changed file', () {
      final known = violationIn('lib/a.dart', line: 3);
      final knownAdvisory = advisoryIn('lib/a.dart');
      final input = InputParts(
        files: [judged('lib/a.dart')],
        changedFiles: ['lib/a.dart'],
        violations: [known, knownAdvisory],
        baseline: baselineWith(known: [known, knownAdvisory]),
      ).input;
      const listed = '''
assay gate * core * 1 rule * 1 changed file

lib/a.dart                               [2]
  x 3:9   avoid_dynamic  [in the baseline; blocks because its file was changed]
  ! 40:1  max_function_length  [in the baseline]

Rules
  avoid_dynamic        [x1 blocking]
    The type is dynamic.
    -> Name the type.
  max_function_length  [x1 advisory]
    The function is 72 lines long; the limit is 60.
    -> Split the function.

x FAIL  1 blocking * 1 advisory * 1 of 1 file
  Next: fix the blocking violations, then run `assay gate --scope changed`
        again.
''';

      expect(_reportOf(input), listed);
      expect(decideGate(input).fullReport, listed);
    });

    test('leaves out a result of a cross-file check that the baseline '
        'knows, to which the baseline applies on a change as well, and '
        'counts it apart, as the other reporters write it; the full report '
        'lists it, marked', () {
      final result = gateResultAgainstBaseline(ResultScope.changed);
      const head = '''
assay gate * core * 1 rule * 1 changed file

lib/old.dart                             [2]
  x 3:9  avoid_dynamic  [in the baseline; blocks because its file was changed]
  x 4:9  avoid_dynamic
''';
      const rules = '''
  avoid_dynamic  [x2 blocking]
    The type is dynamic.
    -> Name the type.
''';
      const verdict = '''
x FAIL  2 blocking * 0 advisory * 1 of 2 files * 1 in the baseline
  Next: fix the blocking violations, then run `assay gate --scope changed`
        again.
  Removed 1 entry that no longer matches from assay_baseline.json.
''';

      expect(const ConsoleReporter().report(result), '''
$head
! 1 known violation  in the baseline * listed in $reportPath

Rules
$rules
$verdict''');
      expect(const ConsoleReporter.fullReport().report(result), '''
$head
lib/untouched.dart                       [1]
  ! 5:1  unused_code  [in the baseline]

Rules
$rules  unused_code    [x1 advisory]
    Nothing uses this function.
    -> Remove it, or use it.

x FAIL  2 blocking * 0 advisory * 2 of 2 files * 1 in the baseline
  Next: fix the blocking violations, then run `assay gate --scope changed`
        again.
  Removed 1 entry that no longer matches from assay_baseline.json.
''');
      expect(
        const LineSplitter()
            .convert(const GithubReporter().report(result))
            .last,
        'x FAIL  2 blocking * 0 advisory * 1 of 2 files * 1 in the baseline',
      );
    });

    test('tells to remove the entries when baseline growth alone fails '
        'the gate', () {
      final text = _reportOf(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          baseline: baselineWith(added: 1),
        ).input,
      );

      expect(
        text,
        endsWith('''
x FAIL  0 blocking * 0 advisory * 0 of 1 file
  Next: remove the entries added to the baseline, then run
        `assay gate --scope changed` again.
'''),
      );
    });

    test('tells to meet the gate conditions when a condition alone fails '
        'the gate', () {
      final decided = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
        ).input,
      ).result;
      final gate = decided.gate ?? fail('No result of the gate.');
      final text = const ConsoleReporter().report(
        decided.withGate(
          GateDetails(
            failedBecause: const [FailureReason.gateCondition],
            inBaseline: const [],
            baselineGrowth: const [],
            growthRecords: const [],
            newSuppressions: const [],
            newCoverageIgnores: const [],
            configurationChanges: const [],
            reportPath: gate.reportPath,
          ),
        ),
      );

      expect(
        text,
        endsWith('''
x FAIL  0 blocking * 0 advisory * 0 of 1 file
  Next: meet the gate conditions, then run `assay gate --scope changed` again.
'''),
      );
    });

    test('says what the run removed from the baseline, in a line below '
        'the verdict, and prints no block on the baseline', () {
      final known = violationIn('lib/a.dart', line: 3);
      final text = const ConsoleReporter().report(
        decideGate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            violations: [known],
            baseline: baselineWith(known: [known]),
          ).input,
        ).result.withBaseline(
          ResultBaseline(
            file: 'assay_baseline.json',
            size: 3,
            removedNow: 1,
            growth: const [],
            known: [known.fingerprint],
          ),
        ),
      );

      expect(
        text,
        endsWith('''
x FAIL  1 blocking * 0 advisory * 1 of 1 file
  Next: fix the blocking violations, then run `assay gate --scope changed`
        again.
  Removed 1 entry that no longer matches from assay_baseline.json.
'''),
      );
      expect(text, isNot(contains('Baseline  [')));
    });

    test('prints the marks and the chips of the gate in the form for a '
        'terminal too', () {
      final text = const ConsoleReporter(
        style: ConsoleStyle.terminalWithoutColour,
      ).report(decideGate(everything).result);

      expect(
        text,
        startsWith('assay gate · core · 1 rule · 2 changed files\n'),
      );
      expect(
        text,
        contains('[not judged · 1 compile error · not a changed file]'),
      );
      expect(text, contains('true → false'));
    });
  });

  group('the console report of the project judgement of the gate', () {
    final known = violationIn('lib/old.dart');
    final knownAdvisory = advisoryIn('lib/old.dart');
    final project = InputParts(
      scope: ResultScope.project,
      files: [judged('lib/old.dart'), judged('lib/new.dart')],
      violations: [
        known,
        knownAdvisory,
        violationIn('lib/new.dart'),
        advisoryIn('lib/new.dart'),
      ],
      baseline: baselineWith(known: [known, knownAdvisory], added: 1),
    ).input;

    test('names the scope in the first line, lists what the baseline does '
        'not know, counts what it knows in one line below the list, which '
        'names the full report, and closes with a line on the files no '
        'change touched', () {
      expect(_reportOf(project), '''
assay gate * core * 1 rule * 2 files in the whole project

lib/new.dart                             [2]
  x 12:9  avoid_dynamic
  ! 40:1  max_function_length

! 2 known violations  in the baseline * listed in .dart_tool/assay/reports/gate-changed.txt

Rules
  avoid_dynamic        [x1 blocking]
    The type is dynamic.
    -> Name the type.
  max_function_length  [x1 advisory]
    The function is 72 lines long; the limit is 60.
    -> Split the function.

Baseline growth  [1]
  growth record 2 of 2026-11-22T10:00:00.000Z, 1 entry added
    lib/grown_0.dart: avoid_dynamic

x FAIL  1 blocking * 1 advisory * 1 of 2 files * 2 in the baseline
  Next: fix the blocking violations, then run `assay gate` again.
  Files that no change touched are judged only here, in the project judgement:
  the gate on a change judges the changed files.
''');
    });

    test('lists every violation in the full report, each one the baseline '
        'knows with its mark, and has no line that counts them there', () {
      expect(decideGate(project).fullReport, '''
assay gate * core * 1 rule * 2 files in the whole project

lib/new.dart                             [2]
  x 12:9  avoid_dynamic
  ! 40:1  max_function_length

lib/old.dart                             [2]
  x 12:9  avoid_dynamic  [in the baseline]
  ! 40:1  max_function_length  [in the baseline]

Rules
  avoid_dynamic        [x2 blocking]
    The type is dynamic.
    -> Name the type.
  max_function_length  [x2 advisory]
    The function is 72 lines long; the limit is 60.
    -> Split the function.

Baseline growth  [1]
  growth record 2 of 2026-11-22T10:00:00.000Z, 1 entry added
    lib/grown_0.dart: avoid_dynamic

x FAIL  1 blocking * 1 advisory * 2 of 2 files * 2 in the baseline
  Next: fix the blocking violations, then run `assay gate` again.
  Files that no change touched are judged only here, in the project judgement:
  the gate on a change judges the changed files.
''');
    });

    test('counts one violation the baseline knows in the singular, and '
        'lists no file when the baseline knows every violation', () {
      final text = _reportOf(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/old.dart')],
          violations: [known],
          baseline: baselineWith(known: [known]),
        ).input,
      );

      expect(
        text,
        startsWith('''
assay gate * core * 1 rule * 1 file in the whole project

! 1 known violation  in the baseline * listed in .dart_tool/assay/reports/gate-changed.txt

ok PASS  0 blocking * 0 advisory * 0 of 1 file * 1 in the baseline
'''),
      );
    });

    test('has no such line when the baseline knows none of the '
        'violations', () {
      final text = _reportOf(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/new.dart')],
          violations: [violationIn('lib/new.dart')],
          baseline: baselineWith(),
        ).input,
      );

      expect(text, isNot(contains('known violation')));
      expect(text, contains('x FAIL  1 blocking * 0 advisory * 1 of 1 file\n'));
    });

    test('draws that line as a warning on a terminal: the mark and the '
        'count in the colour of what makes nothing fail', () {
      final text = const ConsoleReporter(
        style: ConsoleStyle.terminal,
      ).report(decideGate(project).result);

      expect(
        text,
        contains(
          '\n\n\x1B[33m! 2 known violations\x1B[0m  in the baseline · listed '
          'in .dart_tool/assay/reports/gate-changed.txt\n\n',
        ),
      );
      expect(withoutColour(text), isNot(contains('lib/old.dart')));
    });

    /// The report of the project judgement in which the baseline knows
    /// the one violation, and holds [size] entries after a run that removed
    /// [removedNow] of them. The entries it gained since the previous
    /// commit, as [sincePreviousCommit] counts them, are its growth.
    String againstBaseline({
      int size = 4,
      int removedNow = 0,
      List<BaselineGrowthRecord> growth = const [],
      BaselineGrowthSince? sincePreviousCommit,
    }) => const ConsoleReporter().report(
      decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/old.dart')],
          violations: [known],
          baseline: baselineWith(
            known: [known],
            added: sincePreviousCommit?.added ?? 0,
          ),
        ).input,
      ).result.withBaseline(
        ResultBaseline(
          file: 'assay_baseline.json',
          size: size,
          removedNow: removedNow,
          growth: growth,
          known: [known.fingerprint],
          sincePreviousCommit: sincePreviousCommit,
        ),
      ),
    );

    test('prints the size of the baseline, what the run removed from it '
        'and its growth records, where there is no previous commit to '
        'compare the baseline with', () {
      final text = againstBaseline(
        removedNow: 1,
        growth: [
          BaselineGrowthRecord(
            seq: 1,
            at: DateTime.utc(2026, 11, 20, 12),
            added: 132,
          ),
          BaselineGrowthRecord(
            seq: 2,
            at: DateTime.utc(2026, 11, 22, 9, 30),
            added: 1,
          ),
        ],
      );

      expect(
        text,
        endsWith('''
Baseline  [4 entries]
  removed in this run: 1 entry that no longer matches
  growth records:
    1  2026-11-20T12:00:00Z  132 added
    2  2026-11-22T09:30:00Z  1 added

ok PASS  0 blocking * 0 advisory * 0 of 1 file * 1 in the baseline
  Files that no change touched are judged only here, in the project judgement:
  the gate on a change judges the changed files.
'''),
      );
    });

    test('says so when the run removed nothing and the baseline file has '
        'no growth record, and counts one entry in the singular', () {
      expect(
        againstBaseline(size: 1),
        contains('''
Baseline  [1 entry]
  removed in this run: none
  growth records: none

'''),
      );
    });

    test('says how many entries were added since the previous commit, '
        'where there is one, above the entries themselves', () {
      final text = againstBaseline(
        removedNow: 2,
        sincePreviousCommit: const BaselineGrowthSince(
          commit: '0123456789abcdef0123456789abcdef01234567',
          added: 1,
        ),
      );

      expect(
        text,
        contains('''
Baseline  [4 entries]
  removed in this run: 2 entries that no longer match
  added since the previous commit 0123456789ab: 1 entry

Baseline growth  [1]
  growth record 2 of 2026-11-22T10:00:00.000Z, 1 entry added
    lib/grown_0.dart: avoid_dynamic

'''),
      );
    });

    test('says that nothing was added since the previous commit', () {
      expect(
        againstBaseline(
          sincePreviousCommit: const BaselineGrowthSince(
            commit: '0123456789abcdef0123456789abcdef01234567',
            added: 0,
          ),
        ),
        contains('''
Baseline  [4 entries]
  removed in this run: none
  added since the previous commit 0123456789ab: none

'''),
      );
    });

    test('closes with that line when it passes too', () {
      final text = _reportOf(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/old.dart')],
          violations: [known],
          baseline: baselineWith(known: [known]),
        ).input,
      );

      expect(
        text,
        endsWith('''
ok PASS  0 blocking * 0 advisory * 0 of 1 file * 1 in the baseline
  Files that no change touched are judged only here, in the project judgement:
  the gate on a change judges the changed files.
'''),
      );
    });
  });

  group('the console report of the gate conditions', () {
    // 72 of 100 lines ran, 10 of the 16 of lib/a.dart, all new.
    final coverage = GateCoverage(
      ProjectCoverage(
        report: 'coverage/lcov.info',
        files: [
          fileCoverage('lib/a.dart', coverable: 16, covered: 10),
          fileCoverage('lib/b.dart', coverable: 84, covered: 62),
        ],
        leftOut: 0,
        outsideProject: 0,
      ),
      newLines: const {'lib/a.dart': AllLinesNew()},
    );
    final failedOnNewLines = conditionOn(
      ConditionTarget.newLines,
      status: ConditionStatus.failed,
      lines: (10, 16),
    );
    final passedOverall = conditionOn(
      ConditionTarget.overall,
      least: 70,
      lines: (72, 100),
    );

    test('lists each condition with the share, the threshold and the '
        'status, then the line coverage, and says how far to raise the '
        'coverage of the new lines', () {
      final text = _reportOf(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          conditions: [failedOnNewLines, passedOverall],
          coverage: coverage,
        ).input,
      );

      expect(text, '''
assay gate * core * 1 rule * 1 changed file

Gate conditions  [1 failed * 1 passed]
  coverage on the new lines  62.5%  least 80%  failed
  coverage overall           72.0%  least 70%  passed
  Line coverage: 72 of 100 coverable lines ran (72.0%), 10 of 16 new ones
    (62.5%), by the report coverage/lcov.info

x FAIL  0 blocking * 0 advisory * 0 of 1 file
  Next: raise the coverage of the new lines to 80% (3 more lines covered), then
        run `assay gate --scope changed --coverage coverage/lcov.info` again.
''');
    });

    test('says why a condition was not judged below it, and has no line of '
        'coverage without a report', () {
      final text = _reportOf(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          conditions: [
            notJudgedOn(
              ConditionTarget.newLines,
              'no coverage report was given (`--coverage`)',
            ),
          ],
        ).input,
      );

      expect(
        text,
        contains('''
Gate conditions  [1 not judged]
  coverage on the new lines  -  least 80%  not judged
    no coverage report was given (`--coverage`)

ok PASS  0 blocking * 0 advisory * 0 of 1 file
'''),
      );
    });

    test('says that no condition is written where the gate was given a '
        'report and the configuration writes none', () {
      final text = _reportOf(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
          coverage: GateCoverage(coverage.project),
        ).input,
      );

      expect(
        text,
        contains('''
Gate conditions  [none]
  No condition is written under `assay.gate`.
  Line coverage: 72 of 100 coverable lines ran (72.0%), by the report
    coverage/lcov.info
'''),
      );
    });

    test('says how far to raise the coverage of the project, and by one '
        'line, after the other steps', () {
      final text = _reportOf(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
          violations: [violationIn('lib/a.dart')],
          conditions: [
            conditionOn(
              ConditionTarget.overall,
              least: 72.5,
              status: ConditionStatus.failed,
              lines: (72, 100),
            ),
          ],
          coverage: GateCoverage(coverage.project),
        ).input,
      );

      expect(
        text,
        contains(
          '  Next: fix the blocking violations and raise the coverage of the '
          'project to\n'
          '        72.5% (1 more line covered), then run\n'
          '        `assay gate --coverage coverage/lcov.info` again.\n',
        ),
      );
    });

    test('lists a ceiling with the most its share may reach, then the '
        'duplicated code, and says how far to lower the duplication, by how '
        'many fewer duplicated lines, repeating `--duplication`', () {
      final decided = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          conditions: failedDuplicationConditions(),
          duplication: changedDuplication(),
        ).input,
      ).result;
      final gate = decided.gate ?? (throw StateError('No result of the gate.'));
      final asked = decided.withGate(
        gate.withRun(GateRunFacts(askedForDuplication: true)),
      );

      expect(const ConsoleReporter().report(asked), '''
assay gate * core * 1 rule * 1 changed file

Gate conditions  [2 failed]
  duplication on the new lines  3.0%  most 2.5%  failed
  duplication overall           5.7%  most 5%    failed
  Duplication: 57 of 1000 code lines duplicated (5.7%), 12 of 400 new ones
    (3.0%), in blocks of at least 100 tokens and 10 lines

x FAIL  0 blocking * 0 advisory * 0 of 1 file
  Next: lower the duplication of the new lines to 2.5% (2 fewer duplicated
        lines) and lower the duplication of the project to 5% (7 fewer
        duplicated lines), then run `assay gate --scope changed --duplication`
        again.
''');
    });

    test('shows the share of a condition with as many decimals as its '
        'threshold has, on the side of it the condition is on', () {
      final text = const ConsoleReporter().report(
        decideGate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            conditions: [
              ceilingOn(
                ConditionTarget.overall,
                most: 5.05,
                lines: (501, 10000),
              ),
              conditionOn(
                ConditionTarget.overall,
                least: 80.25,
                status: ConditionStatus.failed,
                lines: (8024, 10000),
              ),
            ],
          ).input,
        ).result,
      );

      expect(
        text,
        allOf(
          contains('duplication overall  5.01%   most 5.05%    passed'),
          contains('coverage overall     80.24%  least 80.25%  failed'),
        ),
      );
    });

    test('says one fewer duplicated line, and lists the duplicated code of '
        'the project judgement without new lines, where no condition is '
        'written', () {
      final project = changedDuplication().project;
      final failed = _reportOf(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
          conditions: [
            ceilingOn(
              ConditionTarget.overall,
              most: 5.6,
              status: ConditionStatus.failed,
              lines: (57, 1000),
            ),
          ],
          duplication: GateDuplication(project),
        ).input,
      );
      final none = _reportOf(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
          duplication: GateDuplication(project),
        ).input,
      );

      expect(failed, contains('(1 fewer duplicated line)'));
      expect(
        none,
        contains('''
Gate conditions  [none]
  No condition is written under `assay.gate`.
  Duplication: 57 of 1000 code lines duplicated (5.7%), in blocks of at least
    100 tokens and 10 lines
'''),
      );
    });

    test('has no block where there is no condition and no report', () {
      expect(
        _reportOf(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
          ).input,
        ),
        isNot(contains('Gate conditions')),
      );
    });
  });
}
