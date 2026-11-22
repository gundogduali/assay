/// The command `gate` run in a project, for the tests of the command: with a
/// standard analysis command that is recorded, so that no program is
/// started, or with the real one.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;

import 'configuration_marks.dart';
import 'standard_analysis.dart';
import 'throwaway_repository.dart';

/// What one run of `gate` gave: its exit code, what it wrote, and its
/// result as the JSON reporter writes it when standard output holds one.
typedef GateRunOutcome = ({
  int exitCode,
  String out,
  String err,
  Map<String, Object?>? result,
});

/// The moment a gate run takes for now, unless it is given another.
final theDayOfTheGate = DateTime.utc(2026, 11, 22, 10);

/// The line by which a project adopts the core preset of the `assay_lints`
/// package among its packages.
const adoptsCore = 'include: package:assay_lints/core.yaml\n';

/// A Dart file with one violation of the blocking rule
/// `avoid_non_null_assertion`, at 1:35.
const assertion = 'int lengthOf(String? text) => text!.length;\n';

/// The same function without the violation.
const assertionFixed = 'int lengthOf(String? text) => text?.length ?? 0;\n';

/// A Dart file that does not compile: a statement without its semicolon.
const doesNotCompile = 'int broken() {\n  return 1\n}\n';

/// The files that give a temporary project an `assay_lints` package of its
/// own, whose `core` preset switches on exactly [rules]: for a gate run
/// that judges with rules the real preset does not hold. They take the
/// place of the package configuration of the temporary project. The package
/// is of the program's own version unless it is given another [version].
Map<String, String> presetPackageWith(
  RuleRegistry rules, {
  String version = assayVersion,
}) => {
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
        'name': 'temporary_project',
        'rootUri': '../',
        'packageUri': 'lib/',
        'languageVersion': '3.11',
      },
    ],
  }),
  'assay_lints/pubspec.yaml': 'name: assay_lints\nversion: $version\n',
  'assay_lints/lib/core.yaml': [
    'plugins:',
    '  assay:',
    '    version: $version',
    '    diagnostics:',
    for (final rule in rules.rules) '      ${rule.name}: true',
    '',
  ].join('\n'),
};

/// What a test puts in place of the world around a run of the program:
/// the second engine, the clock, git and the rules.
///
/// The standard analysis command is not started: a command that judges
/// with both engines is answered with [analysis], which reports nothing
/// unless given. With [secondEngine] the second engine is the one that
/// function makes, for a test of the real command or of one that fails in
/// a way of its own. The moment of the run is [now], which is
/// [theDayOfTheGate] unless given; git is [hermeticGit] unless [git] is
/// given, and the rules are assay's rule registry unless [rules] are.
final class RunSetup {
  /// Creates the setup of a run.
  const RunSetup({
    this.analysis,
    this.secondEngine,
    this.now,
    this.git,
    this.rules,
  });

  /// What the standard analysis command answers.
  final RecordedRuns? analysis;

  /// Makes the second engine, in place of one that [analysis] answers.
  final SecondEngine Function(RuleRegistry rules)? secondEngine;

  /// The moment of the run.
  final DateTime? now;

  /// How git is run.
  final GitProgram? git;

  /// The rules the program judges with.
  final RuleRegistry? rules;

  /// The environment of a run of the program in the project at [root],
  /// which writes to [out] and [err] and reads [input] on standard input.
  CommandEnvironment environment(
    String root, {
    required StringSink out,
    required StringSink err,
    String input = '',
  }) {
    final answered = analysis ?? RecordedRuns(stdout: reportOf(const []));
    return CommandEnvironment(
      workingDirectory: root,
      out: out,
      err: err,
      rules: rules,
      now: () => now ?? theDayOfTheGate,
      git: git ?? hermeticGit,
      readInput: () async => input,
      secondEngine:
          secondEngine ??
          (rules) => SecondEngine(rules: rules, run: answered.run),
    );
  }
}

/// Runs the command-line program with [arguments] in the project at
/// [root], under [setup]: for what a test needs of another command than
/// `gate`.
Future<({int exitCode, String out, String err})> runProgram(
  String root,
  List<String> arguments, {
  RunSetup setup = const RunSetup(),
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    setup.environment(root, out: out, err: err),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}

/// Runs `gate` with [arguments] in the project at [root], under [setup].
///
/// Standard input holds [input], which is nothing unless given: what the
/// hook of an agent hands over.
Future<GateRunOutcome> runGate(
  String root,
  List<String> arguments, {
  String input = '',
  RunSetup setup = const RunSetup(),
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay([
    'gate',
    ...arguments,
  ], setup.environment(root, out: out, err: err, input: input));
  final text = '$out';
  return (
    exitCode: exitCode,
    out: text,
    err: '$err',
    result: text.trimLeft().startsWith('{')
        ? jsonDecode(text) as Map<String, Object?>
        : null,
  );
}

/// Observes the session [session] in the project at [root] at the moment
/// [at], which is [theDayOfTheGate] unless given: as the hook of an agent
/// does that sees the session first. A run of `gate` by hand judges a
/// session that was observed, and starts none.
SessionObservation observe(
  String root, {
  String session = 'abc123',
  DateTime? at,
}) => observeSession(
  projectRoot: root,
  session: session,
  by: SessionObserver.sessionStart,
  means: ObservationMeans(
    configurationMark: markOf(root),
    now: () => at ?? theDayOfTheGate,
    git: hermeticGit,
  ),
);

/// The input Claude Code gives a hook of its event `Stop`, at turn end, in
/// the session [session], with [more] added or in place of its fields. The
/// fields are the ones its hook documentation names.
String claudeCodeTurnEndInput({
  String session = 'abc123',
  bool alreadyContinuing = false,
  Map<String, Object?> more = const {},
}) => jsonEncode({
  'session_id': session,
  'transcript_path': '/Users/someone/.claude/projects/p/$session.jsonl',
  'cwd': '/work/project',
  'permission_mode': 'default',
  'hook_event_name': 'Stop',
  'stop_hook_active': alreadyContinuing,
  'last_assistant_message': 'I have completed the refactoring.',
  'background_tasks': <Object?>[],
  'session_crons': <Object?>[],
  ...more,
});

/// The violations of [result], a result as the JSON reporter writes it,
/// each as `<tier> <source> <rule> <file>:<line>:<column>`.
List<String> violationsOf(Map<String, Object?>? result) => [
  for (final violation in result?['violations'] as List<Object?>? ?? const [])
    if (violation case {
      'rule': final String rule,
      'source': final String source,
      'tier': final String tier,
      'file': final String file,
      'range': {'startLine': final int line, 'startColumn': final int column},
    })
      '$tier $source $rule $file:$line:$column',
];

/// The files of [result], a result as the JSON reporter writes it, each as
/// `<path> <status>` and, for a changed file, ` changed`.
List<String> filesOf(Map<String, Object?>? result) => [
  for (final file in result?['files'] as List<Object?>? ?? const [])
    if (file case {
      'path': final String path,
      'status': final String status,
      'changed': final bool changed,
    })
      '$path $status${changed ? ' changed' : ''}',
];

/// The text of the message of [result], a result as the JSON reporter
/// writes it, and whether it is to be handed over.
({String text, bool deliver}) messageOf(Map<String, Object?>? result) =>
    switch (result?['message']) {
      {'text': final String text, 'deliver': final bool deliver} => (
        text: text,
        deliver: deliver,
      ),
      _ => throw StateError('The result has no message.'),
    };

/// The full report of the gate that the project at [root] holds at [path],
/// a path relative to the root with forward slashes.
String fullReportOf(String root, String path) =>
    File(p.joinAll([root, ...p.posix.split(path)])).readAsStringSync();

/// Every file below [root] with what it holds, by its path relative to
/// [root] with forward slashes, without the files in the directories that
/// [isLeftOut] names by such a path.
Map<String, String> filesBelow(
  String root, {
  bool Function(String path)? isLeftOut,
}) => {
  for (final entity in Directory(root).listSync(recursive: true))
    if (entity is File)
      if (p.posix.joinAll(p.split(p.relative(entity.path, from: root)))
          case final path when !(isLeftOut?.call(path) ?? false))
        path: base64Encode(entity.readAsBytesSync()),
};
