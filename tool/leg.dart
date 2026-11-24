/// One leg of the SDK matrix, run with the Dart SDK that runs this script:
///
///     dart tool/leg.dart
///
/// It resolves the dependencies of the workspace, checks the formatting,
/// runs the standard analysis command, judges assay's own source with
/// assay's own strict preset (`tool/judge_own_source.dart`), and runs the
/// tests of every package that has tests, the end-to-end tests, the
/// validation of the corpus, and the release checks
/// (`tool/release_checks.dart`) but for the provenance check. It prints
/// what each step took and exits with 0 only when every step passed.
///
/// Once the dependencies are resolved, the steps run in two lanes side by
/// side: the release checks and then the end-to-end tests in one, and
/// every other step in the other, one after the other. The end-to-end
/// tests spend most of their time waiting for the programs they start, the
/// release checks take seconds, the other steps keep the cores busy, and
/// more lanes than two keep so many analyzers in memory that a machine of
/// 16 gigabytes runs out of it and every step takes longer. The
/// standard analysis command at the root and the gates of the check of
/// assay's own source start analysis servers on the one workspace, which
/// keep the plugin they compile for it in one directory, so those steps
/// share their lane; the tests judge fixture projects of their own. What a
/// step writes is held, and printed once the step has ended.
///
/// The CI matrix in `.github/workflows/ci.yaml` runs this script once per
/// SDK. With `--skip-format` the formatting is left unchecked: the formatter
/// can differ from one SDK to the next, so only the leg of the oldest
/// supported SDK, which the source is formatted with, checks it.
library;

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'own_source.dart';

/// The paths whose formatting is checked. The corpus is not among them: a
/// corpus sample stays exactly as its agent wrote it, and a starter project
/// stays as its corpus task was given.
const _formatted = ['packages', 'tool'];

/// The packages whose tests the leg runs: those that hold Dart source.
/// `packages/assay_lints` is not among them, and is covered all the same:
/// it holds the preset files and no code, so it has no dependencies to run
/// a test with, and the tests of its presets, of its pubspec and of the
/// version it shares with the two others are among those of
/// `packages/assay`.
const List<String> _tested = packagesWithSource;

const _skipFormat = '--skip-format';

/// The exit code of a call with an argument the script does not know.
const _wrongUsage = 64;

/// The packages whose end-to-end tests the leg runs, one after the other:
/// the program's, and those of the agent plugin, which play sessions of
/// Claude Code through the plugin's hooks with the program activated.
const _endToEnd = ['packages/assay_cli', 'tool/assay_agent_test'];

/// The files of the end-to-end tests of the hooks in a package, the
/// longest of those tests, which can run side by side.
const _filesOfTheHooks = 3;

/// How many test files the end-to-end step runs at the same time: the
/// files of the tests of the hooks, which wait for the programs they start
/// far more than they compute, side by side where the machine has a core
/// for each, and else one for each core.
final int _endToEndConcurrency = min(
  _filesOfTheHooks,
  Platform.numberOfProcessors,
);

/// The step that every other step needs.
final _resolve = _Step('resolve the dependencies', ['pub', 'get']);

/// The lanes of a leg, which run side by side once the dependencies are
/// resolved, each its steps in their order; the formatting is among them
/// when [checksFormat] says so.
List<List<_Step>> _lanesOf({required bool checksFormat}) => [
  [
    if (checksFormat)
      _Step('check the formatting', [
        'format',
        '--output=none',
        '--set-exit-if-changed',
        ..._formatted,
      ]),
    _Step('run the standard analysis command', ['analyze', '--fatal-infos']),
    _Step("judge assay's own source", ['tool/judge_own_source.dart']),
    for (final package in _tested)
      _Step('run the tests of $package', [
        'test',
        '--exclude-tags',
        'end_to_end',
      ], directory: package),
    _Step('validate the corpus', ['run', 'corpus_harness:corpus', 'validate']),
  ],
  [
    // The release checks run in this lane, which waits for the programs of
    // the end-to-end tests more than it computes. They leave the
    // provenance check to a step of CI of its own, which has the names it
    // looks for, and the two checks that start an analysis server to the
    // steps of the other lane.
    _Step('run the release checks', [
      'tool/release_checks.dart',
      '--skip-provenance',
    ]),
    for (final package in _endToEnd)
      _Step('run the end-to-end tests of $package', [
        'test',
        '--tags',
        'end_to_end',
        '--reporter',
        'expanded',
        '--concurrency',
        '$_endToEndConcurrency',
      ], directory: package),
  ],
];

Future<void> main(List<String> arguments) async {
  final unknown = arguments.where((argument) => argument != _skipFormat);
  if (unknown.isNotEmpty) {
    stderr.writeln(
      'Unknown argument: ${unknown.join(' ')}\n'
      'Usage: dart tool/leg.dart [$_skipFormat]',
    );
    exitCode = _wrongUsage;
    return;
  }

  final root = File.fromUri(Platform.script).parent.parent.path;
  final lanes = _lanesOf(checksFormat: !arguments.contains(_skipFormat));
  final steps = [_resolve, for (final lane in lanes) ...lane];

  stdout.writeln('A leg of the SDK matrix on Dart ${Platform.version}');
  final leg = Stopwatch()..start();
  await _resolve.run(root);
  // Without its packages no later step says anything about the source.
  if (_resolve.passed) {
    await Future.wait([for (final lane in lanes) _run(lane, root)]);
  }

  stdout.writeln('\n=== The leg on Dart ${Platform.version.split(' ').first}');
  for (final step in steps) {
    stdout.writeln(step.outcome);
  }
  final passed = steps.every((step) => step.passed);
  stdout.writeln(
    '${passed ? 'The leg passed' : 'The leg FAILED'} '
    'in ${_seconds(leg.elapsed)}.',
  );
  exitCode = passed ? 0 : 1;
}

/// Runs the steps of [lane] one after the other.
Future<void> _run(List<_Step> lane, String root) async {
  for (final step in lane) {
    await step.run(root);
  }
}

/// One command of the leg, run with the `dart` that runs this script. What
/// it writes on standard output and on standard error is held, and printed
/// as a whole once it has ended, with its name before it and its outcome
/// after it.
final class _Step {
  _Step(this.name, this.arguments, {this.directory = '.'});

  final String name;
  final List<String> arguments;

  /// Where the command runs, relative to the repository root.
  final String directory;

  int? _exitCode;
  Duration _elapsed = Duration.zero;

  String get command =>
      '${directory == '.' ? '' : '(in $directory) '}'
      'dart ${arguments.join(' ')}';

  bool get passed => _exitCode == 0;

  String get outcome => switch (_exitCode) {
    null => 'not run  $name',
    0 => 'passed   $name, ${_seconds(_elapsed)}',
    final code => 'FAILED   $name, exit code $code, ${_seconds(_elapsed)}',
  };

  Future<void> run(String root) async {
    stdout.writeln('started  $name');
    final watch = Stopwatch()..start();
    final process = await Process.start(
      Platform.resolvedExecutable,
      arguments,
      workingDirectory: '$root${Platform.pathSeparator}$directory',
    );
    final written = BytesBuilder(copy: false);
    await Future.wait([
      for (final stream in [process.stdout, process.stderr])
        stream.forEach(written.add),
    ]);
    _exitCode = await process.exitCode;
    _elapsed = watch.elapsed;
    stdout
      ..writeln('\n=== $name: $command')
      ..add(written.takeBytes())
      ..writeln(outcome);
  }
}

String _seconds(Duration time) {
  final seconds = time.inMilliseconds / Duration.millisecondsPerSecond;
  return '${seconds.toStringAsFixed(1)} s';
}
