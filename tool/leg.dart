/// One leg of the SDK matrix, run with the Dart SDK that runs this script:
///
///     dart tool/leg.dart
///
/// It resolves the dependencies of the workspace, checks the formatting,
/// runs the standard analysis command, judges assay's own source with
/// assay's own strict preset (`tool/judge_own_source.dart`), and runs the
/// tests of every package that has tests, the end-to-end tests, and the
/// validation of the corpus. It prints what each step took and exits with 0
/// only when every step passed.
///
/// The CI matrix in `.github/workflows/ci.yaml` runs this script once per
/// SDK. With `--skip-format` the formatting is left unchecked: the formatter
/// can differ from one SDK to the next, so only the leg of the oldest
/// supported SDK, which the source is formatted with, checks it.
library;

import 'dart:io';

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

/// The steps of a leg, in their order; the formatting is among them when
/// [checksFormat] says so.
List<_Step> _stepsOf({required bool checksFormat}) => [
  _Step('resolve the dependencies', ['pub', 'get']),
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
  _Step('run the end-to-end tests', [
    'test',
    '--tags',
    'end_to_end',
    '--reporter',
    'expanded',
  ], directory: 'packages/assay_cli'),
  _Step('validate the corpus', ['run', 'corpus_harness:corpus', 'validate']),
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
  final steps = _stepsOf(checksFormat: !arguments.contains(_skipFormat));

  stdout.writeln('A leg of the SDK matrix on Dart ${Platform.version}');
  final leg = Stopwatch()..start();
  for (final step in steps) {
    stdout.writeln('\n=== ${step.name}: ${step.command}');
    await step.run(root);
    stdout.writeln(step.outcome);
    // Without its packages no later step says anything about the source.
    if (step == steps.first && !step.passed) break;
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

/// One command of the leg, run with the `dart` that runs this script.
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
    final watch = Stopwatch()..start();
    final process = await Process.start(
      Platform.resolvedExecutable,
      arguments,
      workingDirectory: '$root${Platform.pathSeparator}$directory',
      mode: ProcessStartMode.inheritStdio,
    );
    _exitCode = await process.exitCode;
    _elapsed = watch.elapsed;
  }
}

String _seconds(Duration time) {
  final seconds = time.inMilliseconds / Duration.millisecondsPerSecond;
  return '${seconds.toStringAsFixed(1)} s';
}
