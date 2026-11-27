/// A project on disk whose violations a baseline can record, and the
/// command-line program run in it, for the tests of the baseline commands
/// and of `check` against a baseline.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;

import 'standard_analysis.dart';
import 'temporary_project.dart';
import 'test_rules.dart';

/// What the command-line program gave when it ran.
typedef ProgramOutcome = ({int exitCode, String out, String err});

/// The rules the program judges a baseline project with: a blocking rule
/// of assay, and an advisory rule that exists for tests only.
final baselineRules = RuleRegistry(const [
  AvoidNonNullAssertion(),
  ReportNamedFunctions(),
]);

/// The moment the program takes for now, unless a run is given another.
final theFirstDay = DateTime.utc(2026, 11, 20, 12);

/// The three lines of `lib/old.dart` that violate a rule, each on its own.
const firstAssertion = 'int first(int? value) => value!;\n';

/// See [firstAssertion].
const secondAssertion = 'int second(int? value) => value!;\n';

/// See [firstAssertion]: the line the advisory rule reports.
const namedFunction = 'void target() {}\n';

/// Creates a project with two blocking violations and an advisory one in
/// `lib/old.dart` and none in `lib/clean.dart`, with [files] added or in
/// place of those, and returns its root directory. The directory is deleted
/// when the test is over.
///
/// The project adopts the `core` preset of an `assay_lints` package of its
/// own, which switches on the [baselineRules]. It is a package that can be
/// published, so that the cross-file checks find nothing in it: its files
/// in `lib/` are its API.
Future<String> baselineProject([Map<String, String> files = const {}]) =>
    temporaryProject({
      'pubspec.yaml': 'name: baseline_project\n',
      '.dart_tool/package_config.json': jsonEncode({
        'configVersion': 2,
        'packages': [
          {
            'name': 'assay_lints',
            'rootUri': '../assay_lints/',
            'packageUri': 'lib/',
            'languageVersion': '3.11',
          },
          {
            'name': 'baseline_project',
            'rootUri': '../',
            'packageUri': 'lib/',
            'languageVersion': '3.11',
          },
        ],
      }),
      'assay_lints/pubspec.yaml': 'name: assay_lints\nversion: $assayVersion\n',
      'assay_lints/lib/core.yaml': [
        'plugins:',
        '  assay:',
        '    version: $assayVersion',
        '    diagnostics:',
        for (final rule in baselineRules.rules) '      ${rule.name}: true',
        '',
      ].join('\n'),
      'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
      'lib/old.dart': '$firstAssertion$secondAssertion$namedFunction',
      'lib/clean.dart': 'int one() => 1;\n',
      ...files,
    });

/// Runs the command-line program with [arguments] in [project], with the
/// [baselineRules], at the moment [now].
///
/// The standard analysis command is not started: a command that judges
/// with both engines is answered with [analysis], which reports nothing
/// unless given.
Future<ProgramOutcome> runIn(
  String project,
  List<String> arguments, {
  DateTime? now,
  RecordedRuns? analysis,
}) => _run(
  arguments,
  (out, err) => CommandEnvironment(
    workingDirectory: project,
    out: out,
    err: err,
    rules: baselineRules,
    now: () => now ?? theFirstDay,
    secondEngine: (rules) => SecondEngine(
      rules: rules,
      run: (analysis ?? RecordedRuns(stdout: reportOf(const []))).run,
    ),
  ),
);

/// Runs the command-line program as [runIn] does, at the first day, with
/// standard output a terminal of [columns] columns whose person asked for
/// no colour where [noColour] says so.
Future<ProgramOutcome> runOnATerminal(
  String project,
  List<String> arguments, {
  required int columns,
  required bool noColour,
}) => _run(
  arguments,
  (out, err) => CommandEnvironment(
    workingDirectory: project,
    out: out,
    err: err,
    rules: baselineRules,
    now: () => theFirstDay,
    secondEngine: (rules) => SecondEngine(
      rules: rules,
      run: RecordedRuns(stdout: reportOf(const [])).run,
    ),
    outIsTerminal: true,
    noColour: noColour,
    terminalColumns: columns,
  ),
);

/// Runs the command-line program with [arguments] in the environment that
/// [environment] makes of what collects standard output and standard
/// error.
Future<ProgramOutcome> _run(
  List<String> arguments,
  CommandEnvironment Function(StringSink out, StringSink err) environment,
) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(arguments, environment(out, err));
  return (exitCode: exitCode, out: '$out', err: '$err');
}

/// The baseline file of [project].
File baselineFileOf(String project) => File(p.join(project, Baseline.fileName));

/// The baseline that the baseline file of [project] holds.
Baseline baselineOf(String project) =>
    Baseline.parse(baselineFileOf(project).readAsStringSync());

/// Writes [content] to the file of [project] at [path], a path relative to
/// the project root, with forward slashes.
void writeIn(String project, String path, String content) =>
    File(p.join(project, p.joinAll(p.posix.split(path))))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);

/// The entry a baseline holds for a violation of [rule] in `lib/old.dart`
/// on the line [line], stamped with the growth record [addedIn].
BaselineEntry entryFor(
  String rule,
  String line, {
  int addedIn = 1,
  String file = 'lib/old.dart',
}) => BaselineEntry(
  fingerprint: Fingerprint(
    rule: rule,
    file: file,
    lineDigest: lineDigestOf(line),
    ordinal: 0,
  ),
  addedIn: addedIn,
);

/// The three entries of a baseline that records the project as
/// [baselineProject] creates it.
List<BaselineEntry> entriesOfTheFirstDay() => [
  entryFor('avoid_non_null_assertion', firstAssertion),
  entryFor('avoid_non_null_assertion', secondAssertion),
  entryFor('report_named_functions', namedFunction),
];
