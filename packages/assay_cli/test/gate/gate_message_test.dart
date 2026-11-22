import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/violations.dart';

void main() {
  group('the message of a failing gate at turn end', () {
    final failing = InputParts(
      files: [
        judged('lib/src/checkout.dart'),
        judged('lib/src/receipt.dart'),
        notJudged('lib/src/cart.dart'),
      ],
      changedFiles: [
        'lib/src/cart.dart',
        'lib/src/checkout.dart',
        'lib/src/receipt.dart',
      ],
      compileErrors: [
        CompileError(
          file: 'lib/src/cart.dart',
          range: rangeAt(31, 5, 9),
          code: 'invalid_assignment',
          message:
              "A value of type 'String' can't be assigned to a variable of "
              "type 'int'.",
        ),
        CompileError(
          file: 'lib/src/cart.dart',
          range: rangeAt(18, 12, 16),
          code: 'undefined_identifier',
          message: "Undefined name 'totl'.",
        ),
      ],
      violations: [
        violationIn(
          'lib/src/receipt.dart',
          line: 7,
          column: 5,
          of: const Reported(
            rule: 'avoid_swallowed_errors',
            message: 'This catch clause discards the error it caught.',
            howToFix: 'Rethrow, log, or carry it in the value you return.',
          ),
        ),
        violationIn('lib/src/checkout.dart', line: 30, column: 3),
        violationIn('lib/src/checkout.dart'),
        violationIn(
          'lib/src/checkout.dart',
          line: 44,
          column: 7,
          of: const Reported(
            rule: 'unused_local_variable',
            source: ViolationSource.sdk,
            message: "The value of the local variable 'total' isn't used.",
            howToFix: 'Try removing the variable or using it.',
          ),
        ),
        advisoryIn('lib/src/receipt.dart', line: 52),
        // The standard analysis command judges a file that does not
        // compile as well.
        violationIn(
          'lib/src/cart.dart',
          of: const Reported(
            rule: 'unused_import',
            source: ViolationSource.sdk,
          ),
        ),
      ],
    ).input;

    test('is the verdict with the scope and the counts, what to do next, '
        'what fails the gate clustered by file with each rule explained '
        'once, what is only reported, and the path of the full report', () {
      expect(decideGate(failing).message.text, '''
assay gate: FAIL - scope: changed files - 4 blocking, 1 advisory, 1 file not judged, 3 changed files
Next: fix the compile errors and the blocking violations. The gate judges again when the turn ends.

Compile errors (2) - 1 file not judged; rules are applied to a file once it compiles
lib/src/cart.dart
  18:12 undefined_identifier: Undefined name 'totl'.
  31:5 invalid_assignment: A value of type 'String' can't be assigned to a variable of type 'int'.

Blocking violations (4)
lib/src/checkout.dart
  12:9 avoid_dynamic: The type is dynamic.
    fix: Name the type.
  30:3 avoid_dynamic
  44:7 unused_local_variable [sdk]: The value of the local variable 'total' isn't used.
    fix: Try removing the variable or using it.
lib/src/receipt.dart
  7:5 avoid_swallowed_errors: This catch clause discards the error it caught.
    fix: Rethrow, log, or carry it in the value you return.

Advisory violations in changed files (1) - they do not fail the gate
lib/src/receipt.dart
  52:1 max_function_length: The function is 72 lines long; the limit is 60.
    fix: Split the function.

Full report: .dart_tool/assay/reports/gate-changed.txt''');
    });

    test('is to be handed over', () {
      expect(decideGate(failing).message.deliver, isTrue);
    });

    test('holds no escape code', () {
      expect(decideGate(failing).message.text, isNot(contains('\x1B')));
    });
  });

  group('the message of the gate', () {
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
    final text = decideGate(everything).message.text;

    test('has its eight parts in the fixed order', () {
      final parts = [
        'assay gate: FAIL',
        'Compile errors (1)',
        'Blocking violations (1)',
        'Baseline growth (2)',
        'New suppressions (2)',
        'Configuration changes (2)',
        'Advisory violations in changed files (1)',
        'Whole project (2)',
        'Full report: $reportPath',
      ];

      expect(text, startsWith(parts.first));
      expect(text, endsWith(parts.last));
      expect(
        [for (final part in parts) text.indexOf(part)],
        orderedEquals(
          [for (final part in parts) text.indexOf(part)].toList()..sort(),
        ),
      );
      for (final part in parts) {
        expect(text, contains(part));
        expect(part.allMatches(text), hasLength(1), reason: part);
      }
    });

    test('counts in its head line whatever there is', () {
      expect(
        text.split('\n').first,
        'assay gate: FAIL - scope: changed files - 1 blocking, 1 advisory, '
        '1 file not judged, 2 baseline entries added, 2 new suppressions, '
        '2 configuration changes, 2 whole-project results, 2 changed files',
      );
    });

    test('holds the counts of its head line by themselves, for a notice '
        'that names them without the verdict and the scope', () {
      expect(
        decideGate(everything).message.counts,
        '1 blocking, 1 advisory, 1 file not judged, 2 baseline entries '
        'added, 2 new suppressions, 2 configuration changes, 2 '
        'whole-project results, 2 changed files',
      );
      expect(
        decideGate(
          const InputParts(configurationErrors: [configurationError]).input,
        ).message.counts,
        '1 configuration error, nothing is judged reliably',
      );
    });

    test('says what to do about every way in which the gate fails', () {
      expect(
        text.split('\n')[1],
        'Next: fix the compile errors and the blocking violations, and '
        'remove the entries added to the baseline. The gate judges again '
        'when the turn ends.',
      );
    });

    test('lists baseline growth under its growth records, and says what '
        'to do about it', () {
      expect(
        text,
        contains('''
Baseline growth (2) - only a person adds entries to the baseline; remove them from the baseline file and fix the violations
growth record 2 of 2026-11-22T10:00:00.000Z, 2 entries added
  lib/grown_0.dart: avoid_dynamic
  lib/grown_1.dart: avoid_dynamic
'''),
      );
    });

    test('names the growth record of an entry that came without it, and '
        'says of an entry without a stamp that it has none', () {
      final grown = decideGate(
        InputParts(
          baseline: GateBaseline(
            growth: [
              BaselineGrowthEntry(
                fingerprint: Fingerprint(
                  rule: 'avoid_dynamic',
                  file: 'lib/a.dart',
                  lineDigest: 'd0',
                  ordinal: 0,
                ),
                addedIn: 7,
              ),
              BaselineGrowthEntry(
                fingerprint: Fingerprint(
                  rule: 'avoid_late',
                  file: 'lib/b.dart',
                  lineDigest: 'd0',
                  ordinal: 0,
                ),
                addedIn: null,
              ),
            ],
          ),
        ).input,
      ).message.text;

      expect(
        grown,
        contains('''
growth record 7
  lib/a.dart: avoid_dynamic
no growth record
  lib/b.dart: avoid_late
'''),
      );
    });

    test('lists the new suppressions by file, each with its line, its '
        'form, its codes and whether it is justified', () {
      expect(
        text,
        contains('''
New suppressions (2)
lib/a.dart
  2 ignore_for_file: unused_import - no justification
  20 ignore: assay/avoid_dynamic - justified
'''),
      );
    });

    test('lists the configuration changes, each with its key and its '
        'value before and after', () {
      expect(
        text,
        contains('''
Configuration changes (2)
  assay.rules.avoid_dynamic.enabled: true -> false
  assay.rules.max_function_length.max_lines: (not set) -> 200
'''),
      );
    });

    test('lists as whole-project results the results of the cross-file '
        'checks and the compile errors in files the change did not '
        'touch', () {
      expect(
        text,
        contains('''
Whole project (2) - also in files the change did not touch; they do not fail the gate
lib/untouched.dart
  5:1 unused_code: Nothing uses this function.
    fix: Remove it, or use it.
lib/elsewhere.dart (does not compile)
  3:15 invalid_assignment: A value of type 'String' can't be assigned to 'int'.
'''),
      );
    });

    test('lists under the compile errors only the changed files', () {
      expect(
        text,
        contains('''
Compile errors (1) - 1 file not judged; rules are applied to a file once it compiles
lib/broken.dart
  3:15 invalid_assignment: A value of type 'String' can't be assigned to 'int'.

Blocking'''),
      );
    });

    test('says the message and the how-to-fix text of a rule once, and '
        'with each violation where those of one rule differ', () {
      final said = decideGate(
        InputParts(
          files: [judged('lib/a.dart'), judged('lib/b.dart')],
          changedFiles: ['lib/a.dart', 'lib/b.dart'],
          violations: [
            violationIn('lib/a.dart', line: 3),
            violationIn('lib/a.dart', line: 4),
            violationIn('lib/b.dart', line: 5),
            violationIn(
              'lib/b.dart',
              line: 6,
              of: const Reported(
                rule: 'avoid_unused_parameters',
                message: 'The parameter `first` is not used.',
                howToFix: 'Remove the parameter.',
              ),
            ),
            violationIn(
              'lib/b.dart',
              line: 7,
              of: const Reported(
                rule: 'avoid_unused_parameters',
                message: 'The parameter `second` is not used.',
                howToFix: 'Remove the parameter.',
              ),
            ),
          ],
        ).input,
      ).message.text;

      expect(
        said,
        contains('''
Blocking violations (5)
lib/a.dart
  3:9 avoid_dynamic: The type is dynamic.
    fix: Name the type.
  4:9 avoid_dynamic
lib/b.dart
  5:9 avoid_dynamic
  6:9 avoid_unused_parameters: The parameter `first` is not used.
    fix: Remove the parameter.
  7:9 avoid_unused_parameters: The parameter `second` is not used.

Full report'''),
      );
    });

    test('has no fix line for a violation without how-to-fix text', () {
      final withoutFix = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: [
            violationIn(
              'lib/a.dart',
              of: const Reported(
                rule: 'unused_element',
                source: ViolationSource.sdk,
                message: "The declaration '_old' isn't referenced.",
                howToFix: '',
              ),
            ),
          ],
        ).input,
      ).message.text;

      expect(
        withoutFix,
        contains('''
lib/a.dart
  12:9 unused_element [sdk]: The declaration '_old' isn't referenced.

Full report'''),
      );
      expect(withoutFix, isNot(contains('fix:')));
    });

    test('says in the line of a violation that it has a fix', () {
      final fixable = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: [
            violationIn(
              'lib/a.dart',
              line: 3,
              of: const Reported(fixAvailable: true),
            ),
            violationIn('lib/a.dart', line: 4),
          ],
        ).input,
      ).message.text;

      expect(
        fixable,
        contains('''
  3:9 avoid_dynamic [fix available]: The type is dynamic.
    fix: Name the type.
  4:9 avoid_dynamic
'''),
      );
    });

    test('marks a blocking violation in a changed file that is in the '
        'baseline, and says why it blocks here', () {
      final known = violationIn('lib/a.dart', line: 3);
      final marked = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: [known, violationIn('lib/a.dart', line: 4)],
          baseline: baselineWith(known: [known]),
        ).input,
      ).message.text;

      expect(
        marked,
        contains('''
  3:9 avoid_dynamic [in the baseline; blocks because its file was changed]: The type is dynamic.
    fix: Name the type.
  4:9 avoid_dynamic
'''),
      );
    });

    test('is the configuration errors, each with its file and its key, '
        'when the configuration is in error', () {
      final inError = decideGate(
        const InputParts(
          analysisConfigurationErrors: [
            configurationError,
            ResultConfigurationError(
              file: 'options/shared.yaml',
              key: null,
              message: 'The options file is not a map.',
            ),
          ],
        ).input,
      ).message;

      expect(inError.deliver, isTrue);
      expect(inError.text, '''
assay gate: FAIL - scope: changed files - 2 configuration errors, nothing is judged reliably
Next: correct the configuration errors. The gate judges again when the turn ends.

Configuration errors (2)
analysis_options.yaml: assay.rules.avoid_dynamic.max
  The rule `avoid_dynamic` has no rule parameter named `max`.
options/shared.yaml
  The options file is not a map.

Full report: .dart_tool/assay/reports/gate-changed.txt''');
    });

    test('says to fetch the packages, and with which commands, where the '
        'configuration is in error because the package of the presets '
        'cannot be resolved: there is nothing to correct in a file', () {
      const presetNotRead = ResultConfigurationError(
        file: 'analysis_options.yaml',
        key: 'include',
        message: 'The file `package:assay_lints/core.yaml` cannot be read.',
      );
      GateMessage messageOf(ResultScope scope) => decideGate(
        InputParts(
          scope: scope,
          analysisConfigurationErrors: const [presetNotRead],
          packagesNotFetched: true,
        ).input,
      ).message;

      final atTurnEnd = messageOf(ResultScope.changed).text.split('\n');
      final ofProject = messageOf(ResultScope.project).text.split('\n');

      expect(
        atTurnEnd.first,
        'assay gate: FAIL - scope: changed files - 1 configuration error, '
        'nothing is judged reliably',
      );
      expect(
        atTurnEnd[1],
        'Next: fetch the packages of the project with `flutter pub get` or '
        '`dart pub get` (the package `assay_lints`, which holds the '
        'presets, cannot be resolved). The gate judges again when the turn '
        'ends.',
      );
      expect(
        ofProject[1],
        'Next: fetch the packages of the project with `flutter pub get` or '
        '`dart pub get` (the package `assay_lints`, which holds the '
        'presets, cannot be resolved), then run `assay gate` again.',
      );
      expect(
        atTurnEnd,
        containsAllInOrder([
          'Configuration errors (1)',
          'analysis_options.yaml: include',
          '  The file `package:assay_lints/core.yaml` cannot be read.',
        ]),
      );
    });
  });

  group('the message of the project judgement', () {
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
      baseline: baselineWith(known: [known, knownAdvisory]),
      wholeProject: WholeProjectResults(
        violations: [crossFileIn('lib/new.dart')],
      ),
    ).input;

    test('names its scope in the first line, lists what the baseline does '
        'not know, and closes with a line on the files no turn touched', () {
      expect(decideGate(project).message.text, '''
assay gate: FAIL - scope: project - 1 blocking, 1 advisory, 2 in the baseline, 1 whole-project result, 2 files
Next: fix the blocking violations, then run `assay gate` again.

Blocking violations (1)
lib/new.dart
  12:9 avoid_dynamic: The type is dynamic.
    fix: Name the type.

Advisory violations (1) - they do not fail the gate
lib/new.dart
  40:1 max_function_length: The function is 72 lines long; the limit is 60.
    fix: Split the function.

Whole project (1) - results of the cross-file checks; they do not fail the gate
lib/new.dart
  5:1 unused_code: Nothing uses this function.
    fix: Remove it, or use it.

Files that no turn touched are judged only here, in the project judgement: the gate at turn end judges the changed files.
Full report: .dart_tool/assay/reports/gate-changed.txt''');
    });

    test('names its scope and closes with that line when it passes '
        'too', () {
      final lines = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
        ).input,
      ).message.text.split('\n');

      expect(
        lines.first,
        'assay gate: PASS - scope: project - 0 blocking, 0 advisory, 1 file',
      );
      expect(
        lines[lines.length - 2],
        startsWith('Files that no turn touched are judged only here'),
      );
    });
  });

  group('the first line of the message at turn end', () {
    test('names the scope when the gate passes too', () {
      final text = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
        ).input,
      ).message.text;

      expect(
        text.split('\n').first,
        'assay gate: PASS - scope: changed files - 0 blocking, 0 advisory, '
        '1 changed file',
      );
      expect(text, isNot(contains('Files that no turn touched')));
    });
  });
}
