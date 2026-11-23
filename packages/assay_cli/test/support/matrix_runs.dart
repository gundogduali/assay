/// The end-to-end matrix of the program: every command run on a fixture
/// project as a person runs it, with nothing faked. The program is the real
/// one, activated from its path into a throwaway pub cache and called as the
/// bare command `assay`; the standard analysis command is the real one, with
/// assay's plugin loaded by the analysis server; the gate at turn end is
/// played through the hooks that `assay init --agent claude-code` wires.
///
/// The matrix is in two files, one for each kind of project, which run side
/// by side: `matrix_application_test.dart`, an application that uses Flutter
/// and is not published, and `matrix_package_test.dart`, a package that does
/// not use Flutter and can be published. Each file activates the program
/// once and keeps the state of its analysis servers apart, as the files of
/// the tests of the hooks do (`gate_hook_sessions.dart`), and every test of
/// a file judges a copy of its fixture at one path, so that the analysis
/// server compiles the plugin once for the file.
///
/// Each step, a call of the program or of the standard analysis command,
/// prints the time it took, and each file prints at the end how many steps
/// it ran and how long they took together: the waiting times that the
/// documentation of the program gives rest on these lines.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:test/test.dart';

import 'activated_program.dart';
import 'gate_hook_sessions.dart';
import 'hosts.dart';
import 'played_session.dart';

/// The program, the analysis servers and the steps of the tests of one file
/// of the matrix.
final class MatrixRuns {
  /// Creates the runs of the tests declared after it, in copies of the
  /// fixture project named [fixture]. It is created where the tests of a
  /// file are declared, in `main`.
  MatrixRuns(String fixture) : hooks = GateHookRuns(fixture: fixture) {
    tearDownAll(_printSteps);
  }

  /// The program and the analysis servers, which the sessions played in
  /// the copies share with every other step.
  final GateHookRuns hooks;

  final _steps = <Duration>[];

  /// The fixture project the tests set up copies of.
  String get fixture => hooks.fixture;

  /// A copy of the fixture, set up by `assay init --agent claude-code` as
  /// [HookedProject.setUp] says, in a throwaway repository when
  /// [inRepository].
  Future<HookedProject> setUpProject({bool inRepository = false}) => timed(
    'copy the fixture${inRepository ? ' into a throwaway repository' : ''}, '
    'resolve it and run assay init --agent claude-code',
    () => hooks.setUpProject(inRepository: inRepository),
  );

  /// Runs the bare command `assay` with [arguments] from the root of
  /// [project], whose options file adopts a development variant.
  Future<ActivatedRun> assay(HookedProject project, List<String> arguments) =>
      timed('assay ${arguments.join(' ')}', () => project.assay(arguments));

  /// Runs the real standard analysis command in [project], which adopts
  /// the preset named [preset], in the state of the analysis servers of the
  /// file and with the pub cache of the program: the analysis server
  /// resolves the plugin in the pub cache it is given, and compiles it anew
  /// for another one, so the gates of the program and this command share
  /// what it compiled only in the same pub cache.
  Future<AnalysisRun> analyze(HookedProject project, String preset) => timed(
    'dart analyze, under $preset',
    () => runAnalysisCommandAt(
      project.root,
      environment: {
        ...hooks.program.environment,
        'ANALYZER_STATE_LOCATION_OVERRIDE': hooks.analyzerState,
      },
    ),
  );

  /// Runs [step], one step of the matrix named [name], and prints how long
  /// it took.
  Future<T> timed<T>(String name, Future<T> Function() step) async {
    final watch = Stopwatch()..start();
    final value = await step();
    watch.stop();
    _steps.add(watch.elapsed);
    // The test run shows these lines: the times are what they are for.
    // ignore: avoid_print
    print('$fixture, step ${_steps.length}: $name: ${_seconds(watch.elapsed)}');
    return value;
  }

  void _printSteps() {
    if (_steps.isEmpty) return;
    final total = _steps.reduce((sum, step) => sum + step);
    // The test run shows this line: the times are what it is for.
    // ignore: avoid_print
    print(
      'the matrix on $fixture, Dart ${Platform.version.split(' ').first}: '
      '${_steps.length} steps, ${_seconds(total)} together.',
    );
  }
}

/// [options], the text of an options file that includes a development
/// variant, with the include of the development variant of [preset].
String adopting(String options, String preset) {
  // A copy of a fixture names the development variant by its path on the
  // machine, whose separator is a backslash on Windows.
  final include = RegExp(r'(development_variants[/\\])\w+\.yaml');
  if (!options.contains(include)) {
    fail('The options file includes no development variant:\n$options');
  }
  return options.replaceFirstMapped(
    include,
    (match) => '${match[1]}$preset.yaml',
  );
}

/// What [run], a run with the JSON reporter on standard output, says of
/// each violation, as `<rule> <file>:<line>:<column>`, in its order.
List<String> violationsOf(ActivatedRun run) => [
  for (final violation in _violationsIn(run))
    if (violation case {
      'rule': final String rule,
      'file': final String file,
      'range': {'startLine': final int line, 'startColumn': final int column},
    })
      '$rule $file:$line:$column',
];

/// What [run], a run with the JSON reporter on standard output, says of
/// each violation, as `<rule> <file>`, in its order: for the results of
/// files that have no lines.
List<String> rulesAndFilesOf(ActivatedRun run) => [
  for (final violation in _violationsIn(run))
    if (violation case {'rule': final String rule, 'file': final String file})
      '$rule $file',
];

List<Object?> _violationsIn(ActivatedRun run) =>
    switch (resultOf(run)['violations']) {
      final List<Object?> violations => violations,
      final other => fail('The result holds no violations: $other'),
    };

/// The result that [run] wrote with the JSON reporter on standard output.
Map<String, Object?> resultOf(ActivatedRun run) {
  try {
    return switch (jsonDecode(run.out)) {
      final Map<String, Object?> result => result,
      final other => fail('The program wrote no result: $other'),
    };
  } on FormatException {
    fail(
      'The program wrote no result (exit code ${run.exitCode}):\n'
      '${run.out}\n${run.err}',
    );
  }
}

/// The diagnostics of [analyzed] that are violations of a rule of assay,
/// each as `<rule> <file>:<line>:<column>`. The report of the standard
/// analysis command does not say which plugin a diagnostic came from, so
/// the rule names decide.
Set<String> ofAssay(AnalysisRun analyzed) {
  final names = {for (final rule in ruleRegistry.rules) rule.name};
  return {
    for (final diagnostic in analyzed.diagnostics)
      if (diagnostic.split(' ') case [
        _,
        final code,
        final place,
      ] when names.contains(code))
        '$code $place',
  };
}

String _seconds(Duration time) =>
    '${(time.inMilliseconds / Duration.millisecondsPerSecond).toStringAsFixed(1)} s';
