import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/json_values.dart';
import '../support/results.dart';
import '../support/violations.dart';

/// The entries that the GitLab reporter writes for [result], decoded.
List<Map<String, Object?>> _entries(AssayResult result) =>
    (jsonDecode(const GitlabReporter().report(result)) as List<Object?>).cast();

/// The fields GitLab reads of an entry of a code quality report: a
/// description, the name of the check, a fingerprint, a severity, and a
/// location that is a path and the line the violation begins on.
void _expectTheFieldsGitlabReads(Map<String, Object?> entry) {
  expect(entry.keys, [
    'description',
    'check_name',
    'fingerprint',
    'severity',
    'location',
  ]);
  expect(entry['description'], isA<String>());
  expect(entry['check_name'], isA<String>());
  expect(entry['fingerprint'], matches(RegExp(r'^[0-9a-f]{64}$')));
  expect(
    entry['severity'],
    isIn(['info', 'minor', 'major', 'critical', 'blocker']),
  );
  expect(entry['location'], {
    'path': isA<String>(),
    'lines': {'begin': isA<int>()},
  });
}

/// The line that [entry] says its violation begins on.
Object? _beginLineOf(Map<String, Object?> entry) =>
    jsonObject(jsonObject(entry['location'])['lines'])['begin'];

void main() {
  group('the GitLab reporter', () {
    test('writes a violation as one entry of a JSON array: the message as '
        'the description, the rule as the name of the check, the '
        'fingerprint, the severity, the path and the line it begins on', () {
      final text = const GitlabReporter().report(
        ResultParts(
          files: [judged('lib/a.dart')],
          violations: [violationIn('lib/a.dart')],
        ).result,
      );

      expect(text, '''
[
  {
    "description": "The type is dynamic.",
    "check_name": "avoid_dynamic",
    "fingerprint": "${violationIn('lib/a.dart').fingerprint.published}",
    "severity": "major",
    "location": {
      "path": "lib/a.dart",
      "lines": {
        "begin": 12
      }
    }
  }
]
''');
    });

    test('gives a compile error the severity blocker, a blocking violation '
        'major and an advisory one minor', () {
      final entries = _entries(
        ResultParts(
          files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
          compileErrors: [compileErrorIn('lib/broken.dart')],
          violations: [violationIn('lib/a.dart'), advisoryIn('lib/a.dart')],
        ).result,
      );

      expect(
        [for (final entry in entries) (entry['check_name'], entry['severity'])],
        [
          ('invalid_assignment', 'blocker'),
          ('avoid_dynamic', 'major'),
          ('max_function_length', 'minor'),
        ],
      );
    });

    test('writes every entry with the fields GitLab reads, and no two with '
        'one fingerprint', () {
      final entries = _entries(resultWithEverything());

      expect(entries, hasLength(5));
      entries.forEach(_expectTheFieldsGitlabReads);
      expect({for (final entry in entries) entry['fingerprint']}, hasLength(5));
    });

    test('writes a compile error with its code as the name of the check, '
        'its message, its file and its line, and with a fingerprint made '
        'of them', () {
      final entries = _entries(
        ResultParts(
          files: [notJudged('lib/broken.dart')],
          compileErrors: [
            CompileError(
              file: 'lib/broken.dart',
              range: rangeAt(3, 15, 22),
              code: 'invalid_assignment',
              message: "A value of type 'String' can't be assigned.",
            ),
          ],
        ).result,
      );

      expect(entries, [
        {
          'description': "A value of type 'String' can't be assigned.",
          'check_name': 'invalid_assignment',
          // The SHA-256 digest of `compile_error`, the code, the file, the
          // message and `0`, with one NUL character between each two.
          'fingerprint':
              '8ba4a1c8e8107269e1ec0a390b5922d02ee56618f14f50c937e3db36b630be37',
          'severity': 'blocker',
          'location': {
            'path': 'lib/broken.dart',
            'lines': {'begin': 3},
          },
        },
      ]);
    });

    test('tells two compile errors of one file that are alike in code and '
        'message apart, by their order', () {
      CompileError errorOn(int line) => CompileError(
        file: 'lib/broken.dart',
        range: rangeAt(line, 15, 22),
        code: 'invalid_assignment',
        message: "A value of type 'String' can't be assigned.",
      );
      final entries = _entries(
        ResultParts(
          files: [notJudged('lib/broken.dart')],
          compileErrors: [errorOn(3), errorOn(9)],
        ).result,
      );

      expect(
        [for (final entry in entries) entry['fingerprint']],
        [
          '8ba4a1c8e8107269e1ec0a390b5922d02ee56618f14f50c937e3db36b630be37',
          '616b91a753409358530d71a1f006f6e5983de36e17ab9544233e3f5f2aca11e9',
        ],
      );
    });

    test('writes a configuration error as an entry of the severity blocker '
        'in its options file, so that a report of a project on which '
        'nothing was judged is not an empty one', () {
      final entries = _entries(
        const ResultParts(
          configurationErrors: [
            ResultConfigurationError(
              file: 'analysis_options.yaml',
              key: 'assay.rules.avoid_dynamic.max',
              message:
                  'The rule `avoid_dynamic` has no rule parameter named '
                  '`max`.',
            ),
            ResultConfigurationError(
              file: 'options/shared.yaml',
              key: null,
              message: 'The options file is not a map.',
            ),
          ],
        ).result,
      );

      expect(entries, [
        {
          'description':
              'assay.rules.avoid_dynamic.max: The rule `avoid_dynamic` has '
              'no rule parameter named `max`.',
          'check_name': 'configuration_error',
          // The SHA-256 digest of `configuration_error`, the file, the key,
          // the message and `0`, with one NUL character between each two.
          'fingerprint':
              '18299257a5cc78050ae59450fa58801bba3d306081f7adba8a7ba360db2d2734',
          'severity': 'blocker',
          'location': {
            'path': 'analysis_options.yaml',
            'lines': {'begin': 1},
          },
        },
        {
          'description': 'The options file is not a map.',
          'check_name': 'configuration_error',
          'fingerprint':
              'a711cb426c6c35cc17b4f6bfecc463e22660b63289d8a64c6e0cfa60e62df550',
          'severity': 'blocker',
          'location': {
            'path': 'options/shared.yaml',
            'lines': {'begin': 1},
          },
        },
      ]);
    });

    test('writes the violations the baseline knows with the others: the '
        'format has no place for what the baseline says, and GitLab '
        'compares the reports of two branches by the fingerprints', () {
      final result = resultAgainstBaseline();

      expect(
        [
          for (final entry in _entries(result))
            (
              jsonObject(entry['location'])['path'],
              entry['check_name'],
              entry['severity'],
              entry['fingerprint'],
            ),
        ],
        [
          for (final (file, rule, severity) in [
            ('lib/new.dart', 'avoid_dynamic', 'major'),
            ('lib/old.dart', 'avoid_dynamic', 'major'),
            ('lib/old.dart', 'max_function_length', 'minor'),
          ])
            (
              file,
              rule,
              severity,
              result.violations
                  .singleWhere(
                    (violation) =>
                        violation.file == file && violation.rule == rule,
                  )
                  .fingerprint
                  .published,
            ),
        ],
      );
    });

    test('writes every violation of a result of the gate, also one the '
        'baseline knows and one of a cross-file check', () {
      final entries = _entries(gateResultAgainstBaseline(ResultScope.project));

      expect(
        [
          for (final entry in entries)
            (entry['check_name'], entry['severity'], _beginLineOf(entry)),
        ],
        [
          ('avoid_dynamic', 'major', 3),
          ('avoid_dynamic', 'major', 4),
          ('unused_code', 'minor', 5),
        ],
      );
    });

    test('leaves out a violation that a suppression hides, as the result '
        'counts it nowhere', () {
      final result = resultWithEverything();

      expect(result.hiddenViolations.single.range.startLine, 30);
      expect(
        [for (final entry in _entries(result)) _beginLineOf(entry)],
        [1, 1, 3, 12, 1],
      );
    });

    test('gives a path as the result has it: relative to the project root, '
        'with forward slashes', () {
      final entries = _entries(
        ResultParts(
          files: [judged('lib/src/deep/a.dart')],
          violations: [violationIn('lib/src/deep/a.dart')],
        ).result,
      );

      expect(
        entries.single['location'],
        containsPair('path', 'lib/src/deep/a.dart'),
      );
    });

    test('escapes a message, a rule and a path as JSON requires, so that '
        'quotes, a backslash, line breaks and a control character break '
        'nothing', () {
      const message =
          'The text "a\\b" spans\ntwo lines,\r\nhas a tab\tand a bell\x07.';
      const file = 'lib/a "quoted" file.dart';
      const rule = 'a "rule"\nof another tool';
      final text = const GitlabReporter().report(
        ResultParts(
          files: [judged(file)],
          violations: [
            violationIn(
              file,
              of: const Reported(rule: rule, message: message),
            ),
          ],
        ).result,
      );

      expect(
        text,
        contains(
          r'"description": "The text \"a\\b\" spans\ntwo lines,\r\nhas a '
          r'tab\tand a bell\u0007."',
        ),
      );
      // One line for each field and each bracket: no text broke a line.
      expect(const LineSplitter().convert(text), hasLength(14));
      final entry = (jsonDecode(text) as List<Object?>).single;
      expect(entry, containsPair('description', message));
      expect(entry, containsPair('check_name', rule));
      expect(entry, containsPair('location', containsPair('path', file)));
    });

    test('writes an empty array for a result with nothing to report', () {
      expect(
        const GitlabReporter().report(
          ResultParts(files: [judged('lib/a.dart')]).result,
        ),
        '[]\n',
      );
    });

    test('writes no byte order mark, which GitLab does not read past', () {
      final text = const GitlabReporter().report(resultWithEverything());

      expect(text.codeUnitAt(0), '['.codeUnitAt(0));
    });
  });
}
