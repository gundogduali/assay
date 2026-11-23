/// Fixture projects judged by the real standard analysis command, with the
/// plugin loaded by the analysis server.
///
/// These tests are slow: the analysis server compiles each plugin on first
/// use, and again whenever the plugin changes.
@Tags(['slow'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/workspace.dart';

/// The fixture projects of the tests, each of which the standard analysis
/// command judges once.
const _fixtures = [
  'blocking_project',
  'advisory_project',
  'suppressed_project',
  'justification_project',
];

void main() {
  // The analysis server compiles the plugin anew for each project it sees
  // first, and again once the plugin changed, which takes ten seconds and
  // more. The fixtures are judged side by side once the tests of this file
  // begin, so that those compiles do not wait for one another, and each
  // test reads what the command gave in its fixture.
  final analyses = <String, Future<_Run>>{};
  setUpAll(() {
    for (final fixture in _fixtures) {
      // A run that fails fails the test that reads it, and only that one.
      analyses[fixture] = _analyze(fixture)..ignore();
    }
  });
  Future<_Run> analyzed(String fixture) =>
      analyses[fixture] ?? fail('$fixture is not among the fixtures.');

  group('the standard analysis command, on a fixture project that adopts the '
      'core preset through its development variant,', () {
    test('shows a violation of a blocking rule under the rule name at '
        'warning severity, and fails', () async {
      final run = await analyzed('blocking_project');

      expect(run.diagnostics, [
        const _Diagnostic(
          code: 'avoid_non_null_assertion',
          severity: 'WARNING',
          file: 'lib/blocking_project.dart',
          line: 1,
          column: 35,
          message:
              "The '!' operator throws at run time when the value is "
              'null.',
          correction:
              "Handle the null case: test for null, or use '??', '?.' or a "
              'null-check pattern.',
        ),
      ]);
      expect(run.exitCode, isNot(0));
    });
  });

  // The advisory tier is shown with a fixture plugin: assay's plugin with
  // one advisory test rule, which the fixture project enables in its own
  // options file. The advisory rules of the rule registry are shown with the
  // presets that hold them, among the tests of the `assay_cli` package.
  group('the standard analysis command, on a fixture project that enables a '
      'fixture plugin and its rule in its own options file,', () {
    test('shows a violation of an advisory rule at info severity, and '
        'passes', () async {
      final run = await analyzed('advisory_project');

      expect(run.diagnostics, [
        const _Diagnostic(
          code: 'report_target_functions',
          severity: 'INFO',
          file: 'lib/advisory_project.dart',
          line: 1,
          column: 5,
          message: 'The function is called target.',
          correction: 'Give the function another name.',
        ),
      ]);
      expect(run.exitCode, 0);
    });
  });

  // What a blanket form silences, as the analysis server answers it, and
  // what the name of a rule silences with the plugin's name and without it:
  // the analysis server applies only the prefixed form to a plugin's
  // diagnostic, and the plugin adapter applies the name alone itself.
  // assay's engine gives the same answer; `engine_blanket_form_test.dart`
  // and `engine_bare_name_test.dart` in the `assay_cli` package state its
  // half.
  group('the standard analysis command, on a fixture project that suppresses '
      'a rule of assay in every form,', () {
    test('is silenced by the prefixed form, by the name alone, for one '
        'location and for a file, in any case and among other codes, and by '
        'the blanket form `type=lint`; and by nothing else: not '
        '`type=warning`, not `type=hint`, not the name with the prefix of '
        'another plugin, not on a line the suppression does not apply '
        'to', () async {
      final run = await analyzed('suppressed_project');

      expect(run.diagnostics.map((diagnostic) => diagnostic.place), [
        'avoid_non_null_assertion lib/for_file_by_other_forms.dart:4:35',
        'avoid_non_null_assertion lib/for_one_location.dart:15:43',
        'avoid_non_null_assertion lib/for_one_location.dart:25:35',
      ]);
    });
  });

  // The one place where the two hosts differ on suppressions. Do
  // not "fix" this test: the analyzer applies suppressions itself, before
  // assay sees them, so a suppression that names
  // `suppression_requires_justification` silences the rule in the editor and
  // in the standard analysis command; the plugin adapter applies the name
  // alone as the analyzer applies the prefixed form. assay's engine ignores
  // such a suppression in either form and always judges the rule;
  // `check_unsuppressible_rule_test.dart` in the `assay_cli` package states
  // that half on the same three forms.
  group('the standard analysis command, on a fixture project that tries to '
      'silence suppression_requires_justification (the documented '
      "divergence from assay's engine),", () {
    test('honours a suppression of the rule for the whole file, one for one '
        'location with the prefix and one without it, and a blanket form, '
        'and reports only the file that has none', () async {
      final run = await analyzed('justification_project');

      expect(run.diagnostics, [
        const _Diagnostic(
          code: 'suppression_requires_justification',
          severity: 'WARNING',
          file: 'lib/reported.dart',
          line: 2,
          column: 22,
          message:
              'This suppression has no justification: the line directly '
              'above it is not a plain comment that says why it is needed.',
          correction:
              'Fix what the suppression hides and delete it, or write the '
              "reason in a '//' comment on the line directly above the "
              'suppression (above the code line, when the suppression ends '
              'one); each suppression needs its own.',
        ),
      ]);
      expect(run.exitCode, isNot(0));
    });
  });
}

/// Resolves the fixture project named [fixture] and runs the standard
/// analysis command in it.
Future<_Run> _analyze(String fixture) async {
  final root = p.join(workspacePackages()['assay'] ?? '', 'test', 'fixtures');
  final project = p.join(root, fixture);

  // Every package a fixture needs is one the workspace itself resolved.
  final resolution = await _dart(['pub', 'get', '--offline'], project);
  if (resolution.exitCode != 0) {
    fail('The fixture $fixture did not resolve:\n${resolution.stderr}');
  }

  final analysis = await _dart(['analyze', '--format=json'], project);
  final output = '${analysis.stdout}';
  final report = LineSplitter.split(
    output,
  ).firstWhere((line) => line.startsWith('{'), orElse: () => '');
  if (report.isEmpty) {
    fail(
      'The standard analysis command gave no report for $fixture:\n'
      '$output\n${analysis.stderr}',
    );
  }
  return _Run(analysis.exitCode, [
    if (jsonDecode(report) case {'diagnostics': final List<Object?> entries})
      for (final entry in entries) _Diagnostic.read(entry, project),
  ]);
}

Future<ProcessResult> _dart(List<String> arguments, String directory) =>
    Process.run(
      Platform.resolvedExecutable,
      arguments,
      workingDirectory: directory,
    );

/// What one run of the standard analysis command gave.
final class _Run {
  _Run(this.exitCode, this.diagnostics);

  final int exitCode;
  final List<_Diagnostic> diagnostics;
}

/// One diagnostic of the standard analysis command, as its JSON report
/// states it. The file is relative to the fixture project.
@immutable
final class _Diagnostic {
  const _Diagnostic({
    required this.code,
    required this.severity,
    required this.file,
    required this.line,
    required this.column,
    required this.message,
    required this.correction,
  });

  factory _Diagnostic.read(Object? entry, String project) {
    if (entry case {
      'code': final String code,
      'severity': final String severity,
      'location': {
        'file': final String file,
        'range': {
          'start': {'line': final int line, 'column': final int column},
        },
      },
      'problemMessage': final String message,
    }) {
      return _Diagnostic(
        code: code,
        severity: severity,
        file: p.posix.joinAll(p.split(p.relative(file, from: project))),
        line: line,
        column: column,
        message: message,
        correction: switch (entry['correctionMessage']) {
          final String correction => correction,
          _ => null,
        },
      );
    }
    throw FormatException('Not a diagnostic of the JSON report', entry);
  }

  final String code;
  final String severity;
  final String file;
  final int line;
  final int column;
  final String message;
  final String? correction;

  List<Object?> get _fields => [
    code,
    severity,
    file,
    line,
    column,
    message,
    correction,
  ];

  @override
  bool operator ==(Object other) =>
      other is _Diagnostic && '${other._fields}' == '$_fields';

  @override
  int get hashCode => Object.hashAll(_fields);

  /// The rule and the place of the diagnostic.
  String get place => '$code $file:$line:$column';

  @override
  String toString() =>
      '$severity $code at $file:$line:$column: $message / $correction';
}
