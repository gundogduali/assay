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
/// The lanes that run side by side share the cores: a step of tests runs
/// as many test files at a time as its lane has cores, the cores divided
/// by the lanes that have a step to run, and never more than half of the
/// machine's cores, which is what the test runner takes by default, as
/// each test file starts programs and analysis servers of its own.
///
/// With `--only <groups>`, a comma-separated list of the groups of
/// [_groups], the leg runs those steps alone, after resolving the
/// dependencies, in the same lanes. The CI matrix in
/// `.github/workflows/ci.yaml` runs one job per SDK and group, so that the
/// groups of a leg run on runners of their own side by side. With
/// `--skip-format` the formatting is left unchecked: the formatter can
/// differ from one SDK to the next, so only the oldest supported SDK, which
/// the source is formatted with, checks it.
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

const _only = '--only';

/// The groups of steps that `--only` can name, each with what it holds.
/// Every step of the leg is in one of them.
const Map<String, String> _groups = {
  _static:
      'the formatting, the standard analysis command, the release checks, '
      "the judging of assay's own source and the validation of the corpus",
  'tests-assay': 'the tests of packages/assay',
  'tests-cli': 'the tests of packages/assay_cli',
  _otherTests: 'the tests of every other package',
  'e2e-cli': 'the end-to-end tests of packages/assay_cli',
  'e2e-plugin': 'the end-to-end tests of tool/assay_agent_test',
};

const _static = 'static';

const _otherTests = 'tests-plugin-and-harness';

/// The group of the tests, but for the end-to-end ones, of [package].
String _testsGroupOf(String package) => switch (package) {
  'packages/assay' => 'tests-assay',
  'packages/assay_cli' => 'tests-cli',
  _ => _otherTests,
};

/// The group of the end-to-end tests of [package].
String _endToEndGroupOf(String package) =>
    package == 'packages/assay_cli' ? 'e2e-cli' : 'e2e-plugin';

/// The exit code of a call with an argument the script does not know.
const _wrongUsage = 64;

/// The packages whose end-to-end tests the leg runs, one after the other:
/// the program's, and those of the agent plugin, which play sessions of
/// Claude Code and of Codex through the plugin's hooks with the program
/// activated.
const _endToEnd = ['packages/assay_cli', 'tool/assay_agent_test'];

/// The files of the end-to-end tests of the hooks of Claude Code in a
/// package, the longest of those tests, which can run side by side: the
/// most end-to-end test files run at once, so that the others, as the one
/// of the sessions of Codex, wait for one of them.
const _filesOfTheHooks = 3;

/// How many test files a step of tests runs at the same time in a lane
/// that runs beside `lanes - 1` others: the cores of the lane, and never
/// more than half of the machine's cores, nor, for the end-to-end tests,
/// more than the files of the tests of the hooks, which wait for the
/// programs they start far more than they compute.
int _concurrency({required int lanes, required bool endToEnd}) {
  final cores = Platform.numberOfProcessors;
  final ofTheLane = max(1, cores ~/ lanes);
  return endToEnd
      ? min(_filesOfTheHooks, ofTheLane)
      : min(ofTheLane, max(1, cores ~/ 2));
}

/// The step that every other step needs.
final _resolve = _Step('resolve the dependencies', ['pub', 'get']);

/// The lanes of a leg, which run side by side once the dependencies are
/// resolved, each its steps in their order; only the steps of [groups] are
/// among them, and the formatting only when [checksFormat] says so. A lane
/// that is left with no step is not among them.
List<List<_Step>> _lanesOf({
  required bool checksFormat,
  required Set<String> groups,
}) {
  bool inGroups(_Step step) => groups.contains(step.group);
  List<List<_Step>> lanes(int sideBySide) => [
    for (final lane in _allLanes(checksFormat: checksFormat, lanes: sideBySide))
      if (lane.where(inGroups).toList() case final kept when kept.isNotEmpty)
        kept,
  ];
  return lanes(lanes(2).length);
}

/// Every lane of a leg, with the tests run at the concurrency of a lane
/// beside `lanes - 1` others.
List<List<_Step>> _allLanes({required bool checksFormat, required int lanes}) =>
    [
      _mainLane(checksFormat: checksFormat, lanes: lanes),
      _endToEndLane(lanes: lanes),
    ];

/// The lane of the steps that keep the cores busy.
List<_Step> _mainLane({required bool checksFormat, required int lanes}) => [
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
    _Step(
      'run the tests of $package',
      [
        'test',
        '--exclude-tags',
        'end_to_end',
        '--concurrency',
        '${_concurrency(lanes: lanes, endToEnd: false)}',
      ],
      directory: package,
      group: _testsGroupOf(package),
    ),
  _Step('validate the corpus', ['run', 'corpus_harness:corpus', 'validate']),
];

/// The lane of the steps that wait for the programs they start.
List<_Step> _endToEndLane({required int lanes}) => [
  // The release checks run in this lane, which waits for the programs of
  // the end-to-end tests more than it computes. They leave the provenance
  // check to a step of CI of its own, which has the names it looks for,
  // and the two checks that start an analysis server to the steps of the
  // other lane.
  _Step('run the release checks', [
    'tool/release_checks.dart',
    '--skip-provenance',
  ]),
  for (final package in _endToEnd)
    _Step(
      'run the end-to-end tests of $package',
      [
        'test',
        '--tags',
        'end_to_end',
        '--reporter',
        'expanded',
        '--concurrency',
        '${_concurrency(lanes: lanes, endToEnd: true)}',
      ],
      directory: package,
      group: _endToEndGroupOf(package),
    ),
];

/// What a call of the script asks for: whether it checks the formatting
/// and which groups of steps it runs, or `null` where an argument is not
/// one the script knows, which is then told on standard error.
({bool checksFormat, Set<String> groups})? _parse(List<String> arguments) {
  var checksFormat = true;
  Set<String>? groups;
  String? wrong;
  for (var i = 0; i < arguments.length && wrong == null; i++) {
    final argument = arguments[i];
    if (argument == _skipFormat) {
      checksFormat = false;
    } else if (argument == _only && i + 1 < arguments.length) {
      groups = {...?groups, ...arguments[++i].split(',')};
    } else if (argument.startsWith('$_only=')) {
      groups = {...?groups, ...argument.substring(_only.length + 1).split(',')};
    } else {
      wrong = argument;
    }
  }
  wrong ??= groups?.where((group) => !_groups.containsKey(group)).firstOrNull;
  if (wrong != null) {
    stderr.writeln(_usage(wrong));
    return null;
  }
  return (checksFormat: checksFormat, groups: groups ?? _groups.keys.toSet());
}

String _usage(String wrong) => [
  'Unknown argument: $wrong',
  'Usage: dart tool/leg.dart [$_skipFormat] [$_only <group>[,<group>...]]',
  'The groups:',
  for (final MapEntry(:key, :value) in _groups.entries) '  $key: $value',
].join('\n');

Future<void> main(List<String> arguments) async {
  final call = _parse(arguments);
  if (call == null) {
    exitCode = _wrongUsage;
    return;
  }

  final root = File.fromUri(Platform.script).parent.parent.path;
  final lanes = _lanesOf(checksFormat: call.checksFormat, groups: call.groups);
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
  _Step(
    this.name,
    this.arguments, {
    this.directory = '.',
    this.group = _static,
  });

  final String name;
  final List<String> arguments;

  /// The group of [_groups] the step is in.
  final String group;

  /// Where the command runs, relative to the repository root.
  final String directory;

  int? _exitCode;
  Duration _elapsed = .zero;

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
