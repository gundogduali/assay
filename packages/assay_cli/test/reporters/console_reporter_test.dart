import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

void main() {
  group('the console reporter', () {
    test('prints a violation with its location, rule, message and '
        'how-to-fix text under its file', () {
      final text = const ConsoleReporter().report(
        _result(
          files: [_judged('lib/a.dart')],
          violations: [
            _violation(
              'lib/a.dart',
              line: 12,
              column: 7,
              rule: 'avoid_dynamic',
              tier: Tier.blocking,
              message: 'The type is dynamic.',
              howToFix: 'Name the type.',
            ),
          ],
        ),
      );

      expect(text, '''
lib/a.dart
  12:7  blocking  avoid_dynamic  The type is dynamic.
        fix: Name the type.

check of the project: fail. 1 blocking, 0 advisory; 1 file judged, 0 not judged; rules switched off: none.
''');
    });

    test('prints the compile errors of a file that is not judged, each with '
        "its location, the analyzer's code and message", () {
      final text = const ConsoleReporter().report(
        _result(
          files: [_notJudged('lib/broken.dart')],
          compileErrors: [
            _compileError(
              'lib/broken.dart',
              line: 3,
              column: 15,
              code: 'invalid_assignment',
              message: "A value of type 'String' can't be assigned.",
            ),
          ],
        ),
      );

      expect(text, '''
lib/broken.dart: not judged, it does not compile
  3:15  compile error  invalid_assignment  A value of type 'String' can't be assigned.

check of the project: fail. 0 blocking, 0 advisory; 0 files judged, 1 not judged; rules switched off: none.
''');
    });

    test('prints the files that do not compile first, then the files with '
        'violations, each group in path order', () {
      final text = const ConsoleReporter().report(
        _result(
          files: [
            _judged('lib/b.dart'),
            _notJudged('lib/z_broken.dart'),
            _judged('lib/a.dart'),
            _notJudged('lib/m_broken.dart'),
          ],
          compileErrors: [
            _compileError('lib/z_broken.dart', line: 1, column: 1),
            _compileError('lib/m_broken.dart', line: 1, column: 1),
          ],
          violations: [
            _violation(
              'lib/b.dart',
              line: 1,
              column: 1,
              rule: 'avoid_dynamic',
              tier: Tier.blocking,
            ),
            _violation(
              'lib/a.dart',
              line: 1,
              column: 1,
              rule: 'avoid_dynamic',
              tier: Tier.blocking,
            ),
          ],
        ),
      );

      expect(_headings(text), [
        'lib/m_broken.dart: not judged, it does not compile',
        'lib/z_broken.dart: not judged, it does not compile',
        'lib/a.dart',
        'lib/b.dart',
      ]);
    });

    test('prints the blocking violations of a file before its advisory '
        'ones, and each tier in source order', () {
      final text = const ConsoleReporter().report(
        _result(
          files: [_judged('lib/a.dart')],
          violations: [
            _violation(
              'lib/a.dart',
              line: 2,
              column: 1,
              rule: 'avoid_late',
              tier: Tier.advisory,
            ),
            _violation(
              'lib/a.dart',
              line: 30,
              column: 5,
              rule: 'avoid_dynamic',
              tier: Tier.blocking,
            ),
            _violation(
              'lib/a.dart',
              line: 7,
              column: 9,
              rule: 'avoid_non_null_assertion',
              tier: Tier.blocking,
            ),
            _violation(
              'lib/a.dart',
              line: 7,
              column: 3,
              rule: 'avoid_dynamic',
              tier: Tier.blocking,
            ),
          ],
        ),
      );

      expect(text.split('\n').where((line) => line.contains('A message.')), [
        '  7:3   blocking  avoid_dynamic  A message.',
        '  7:9   blocking  avoid_non_null_assertion  A message.',
        '  30:5  blocking  avoid_dynamic  A message.',
        '  2:1   advisory  avoid_late  A message.',
      ]);
    });

    test('leaves out a judged file that has no violation', () {
      final text = const ConsoleReporter().report(
        _result(files: [_judged('lib/clean.dart'), _judged('lib/other.dart')]),
      );

      expect(
        text,
        'check of the project: pass. 0 blocking, 0 advisory; 2 files judged, '
        '0 not judged; rules switched off: none.\n',
      );
    });

    test('passes a result that has advisory violations only', () {
      final text = const ConsoleReporter().report(
        _result(
          files: [_judged('lib/a.dart')],
          violations: [
            _violation(
              'lib/a.dart',
              line: 1,
              column: 1,
              rule: 'avoid_late',
              tier: Tier.advisory,
            ),
          ],
        ),
      );

      expect(
        text,
        endsWith(
          'check of the project: pass. 0 blocking, 1 advisory; 1 file '
          'judged, 0 not judged; rules switched off: none.\n',
        ),
      );
    });

    test('names the scope and the rules that are switched off in the '
        'summary line', () {
      final text = const ConsoleReporter().report(
        _result(
          files: [_judged('lib/a.dart')],
          scope: ResultScope.paths,
          rulesOff: ['no_magic_number', 'avoid_late'],
        ),
      );

      expect(
        text,
        'check of the given paths: pass. 0 blocking, 0 advisory; 1 file '
        'judged, 0 not judged; rules switched off: no_magic_number, '
        'avoid_late.\n',
      );
    });

    test('prints each configuration error with its file and its key, and '
        'says that nothing was judged', () {
      final text = const ConsoleReporter().report(
        _result(
          errors: const [
            ResultConfigurationError(
              file: 'analysis_options.yaml',
              key: 'assay.rules.avoid_dynamic.max',
              message: 'The rule `avoid_dynamic` has no rule parameter `max`.',
            ),
            ResultConfigurationError(
              file: 'options/shared.yaml',
              key: null,
              message: 'The options file is not a map.',
            ),
          ],
        ),
      );

      expect(text, '''
configuration error: analysis_options.yaml: assay.rules.avoid_dynamic.max: The rule `avoid_dynamic` has no rule parameter `max`.
configuration error: options/shared.yaml: The options file is not a map.

check of the project: fail. 2 configuration errors, so nothing was judged.
''');
    });

    test('counts a single configuration error in the summary line', () {
      final text = const ConsoleReporter().report(
        _result(
          scope: ResultScope.paths,
          errors: const [
            ResultConfigurationError(
              file: 'analysis_options.yaml',
              key: null,
              message: 'No preset is adopted.',
            ),
          ],
        ),
      );

      expect(
        text,
        endsWith(
          '\n\ncheck of the given paths: fail. 1 configuration error, so '
          'nothing was judged.\n',
        ),
      );
    });

    final mixed = _result(
      files: [_judged('lib/a.dart'), _notJudged('lib/broken.dart')],
      compileErrors: [_compileError('lib/broken.dart', line: 1, column: 1)],
      violations: [
        _violation(
          'lib/a.dart',
          line: 1,
          column: 1,
          rule: 'avoid_dynamic',
          tier: Tier.blocking,
        ),
        _violation(
          'lib/a.dart',
          line: 2,
          column: 1,
          rule: 'avoid_late',
          tier: Tier.advisory,
        ),
      ],
    );

    test('writes no colour unless it is told to', () {
      expect(const ConsoleReporter().report(mixed), isNot(contains('\x1B')));
    });

    test('colours the tiers, the compile errors and the verdict for a '
        'terminal, and changes nothing else', () {
      final coloured = const ConsoleReporter(colour: true).report(mixed);

      expect(coloured, contains('\x1B[31mblocking\x1B[0m'));
      expect(coloured, contains('\x1B[33madvisory\x1B[0m'));
      expect(coloured, contains('\x1B[31mcompile error\x1B[0m'));
      expect(coloured, contains('\x1B[31mfail\x1B[0m'));
      expect(
        coloured.replaceAll(RegExp('\x1B\\[[0-9]+m'), ''),
        const ConsoleReporter().report(mixed),
      );
    });

    test('colours a configuration error for a terminal', () {
      final coloured = const ConsoleReporter(colour: true).report(
        _result(
          errors: const [
            ResultConfigurationError(
              file: 'analysis_options.yaml',
              key: null,
              message: 'No preset is adopted.',
            ),
          ],
        ),
      );

      expect(coloured, startsWith('\x1B[31mconfiguration error\x1B[0m: '));
    });
  });
}

/// The lines of [text] that head the block of a file.
List<String> _headings(String text) => [
  for (final line in text.split('\n'))
    if (line.startsWith('lib/')) line,
];

AssayResult _result({
  List<ResultFile> files = const [],
  List<CompileError> compileErrors = const [],
  List<ResultViolation> violations = const [],
  ResultScope scope = ResultScope.project,
  List<String> rulesOff = const [],
  List<ResultConfigurationError> errors = const [],
}) => AssayResult(
  command: 'check',
  scope: scope,
  configuration: ResultConfiguration(
    optionsFile: 'analysis_options.yaml',
    preset: null,
    rulesOff: rulesOff,
    errors: errors,
  ),
  files: files,
  compileErrors: compileErrors,
  violations: violations,
  hiddenViolations: const [],
  suppressions: const [],
);

ResultFile _judged(String path) =>
    ResultFile(path: path, status: FileStatus.judged);

ResultFile _notJudged(String path) =>
    ResultFile(path: path, status: FileStatus.notJudged);

CompileError _compileError(
  String file, {
  required int line,
  required int column,
  String code = 'a_code',
  String message = 'An error.',
}) => CompileError(
  file: file,
  range: ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + 1,
  ),
  code: code,
  message: message,
);

ResultViolation _violation(
  String file, {
  required int line,
  required int column,
  required String rule,
  required Tier tier,
  String message = 'A message.',
  String howToFix = 'A way to fix it.',
}) => ResultViolation(
  rule: rule,
  source: ViolationSource.assay,
  tier: tier,
  file: file,
  range: ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + 1,
  ),
  message: message,
  howToFix: howToFix,
  fingerprint: Fingerprint(rule: rule, file: file, lineDigest: '', ordinal: 0),
);
