import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_inputs.dart';

/// The console report of [input] as the gate decides it, in the plain form.
String _reportOf(GateInput input) =>
    const ConsoleReporter().report(decideGate(input).result);

void main() {
  group('the console report of the gate at turn end', () {
    final everything = gateInput(
      files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
      changedFiles: ['lib/a.dart', 'lib/broken.dart'],
      compileErrors: [compileErrorIn('lib/broken.dart')],
      violations: [violationIn('lib/a.dart'), advisoryIn('lib/a.dart')],
      baseline: baselineWith(added: 2),
      newSuppressions: [
        newSuppressionIn('lib/a.dart'),
        newSuppressionIn(
          'lib/a.dart',
          line: 2,
          code: 'unused_import',
          justified: false,
          scope: SuppressionScope.file,
        ),
        newSuppressionIn('lib/broken.dart', line: 7),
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
    );

    test('prints everything the gate judged and reports: the scope in '
        'the first line, the files that are not judged, the violations, '
        'the rules, baseline growth, the new suppressions, the '
        'configuration changes, the verdict and what to do next', () {
      expect(_reportOf(everything), '''
assay gate * core * 1 rule * 1 changed file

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
        gateInput(
          files: [judged('lib/a.dart'), judged('lib/b.dart')],
          changedFiles: ['lib/a.dart', 'lib/b.dart'],
        ),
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
        gateInput(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: [
            known,
            violationIn('lib/a.dart', line: 4, fixAvailable: true),
            violationIn('lib/a.dart', line: 5),
          ],
          baseline: baselineWith(known: [known]),
        ),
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

    test('tells to remove the entries when baseline growth alone fails '
        'the gate', () {
      final text = _reportOf(
        gateInput(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          baseline: baselineWith(added: 1),
        ),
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

    test('prints the marks and the chips of the gate in the form for a '
        'terminal too', () {
      final text = const ConsoleReporter(
        style: ConsoleStyle.terminalWithoutColour,
      ).report(decideGate(everything).result);

      expect(text, startsWith('assay gate · core · 1 rule · 1 changed file\n'));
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
    final project = gateInput(
      scope: ResultScope.project,
      files: [judged('lib/old.dart'), judged('lib/new.dart')],
      violations: [
        known,
        knownAdvisory,
        violationIn('lib/new.dart'),
        advisoryIn('lib/new.dart'),
      ],
      baseline: baselineWith(known: [known, knownAdvisory], added: 1),
    );

    test('names the scope in the first line, marks what the baseline '
        'knows, counts it apart, and closes with a line on the files no '
        'turn touched', () {
      expect(_reportOf(project), '''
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
  Files that no turn touched are judged only here, in the project judgement: the
  gate at turn end judges the changed files.
''');
    });

    test('closes with that line when it passes too', () {
      final text = _reportOf(
        gateInput(
          scope: ResultScope.project,
          files: [judged('lib/old.dart')],
          violations: [known],
          baseline: baselineWith(known: [known]),
        ),
      );

      expect(
        text,
        endsWith('''
ok PASS  0 blocking * 0 advisory * 1 of 1 file * 1 in the baseline
  Files that no turn touched are judged only here, in the project judgement: the
  gate at turn end judges the changed files.
'''),
      );
    });
  });
}
