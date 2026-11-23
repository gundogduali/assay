/// The real program, compiled from its source once for the tests of this
/// file, when the operating system asks
/// it to end before its command has: on an interrupt, which is what
/// Ctrl-C sends, and on the request to terminate.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/compiled_programs.dart';
import '../support/fixture_copy.dart';
import '../support/temporary_project.dart';

/// The two requests, each with the exit code of a program it ended: 128
/// and the number of the signal.
const List<(ProcessSignal, int)> _requests = [
  (ProcessSignal.sigint, 130),
  (ProcessSignal.sigterm, 143),
];

/// How many files the project has that takes long to judge, and how many
/// lines each of them has.
const _files = 60;
const _lines = 400;

/// A project whose judgement takes seconds, and whose `assay_lints`
/// package has another version than the program: `check` says so on
/// standard error before it judges, which is how a test knows that the
/// command runs.
Future<String> _projectThatTakesLong() => temporaryProject({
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
  'pubspec.yaml': 'name: temporary_project\nenvironment:\n  sdk: ^3.11.0\n',
  'assay_lints/pubspec.yaml': 'name: assay_lints\nversion: 0.0.1\n',
  'assay_lints/lib/core.yaml':
      'plugins:\n'
      '  assay:\n'
      '    version: 0.0.1\n'
      '    diagnostics:\n'
      '      avoid_dynamic: true\n',
  'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
  for (var file = 0; file < _files; file++)
    'lib/file_$file.dart': [
      for (var line = 0; line < _lines; line++) 'dynamic a$line = $line;',
      '',
    ].join('\n'),
});

/// The program, started from its kernel file, and what it writes.
final class _Started {
  _Started._(this._process) {
    _process.stdout.transform(utf8.decoder).listen(_out.write);
    _process.stderr.transform(utf8.decoder).listen((text) {
      _err.write(text);
      if (!_saidSomething.isCompleted) _saidSomething.complete();
    });
  }

  /// Starts the program, the kernel file [program], with [arguments] in
  /// [root].
  static Future<_Started> start(
    String program,
    String root,
    List<String> arguments,
  ) async => _Started._(
    await Process.start(Platform.resolvedExecutable, [
      program,
      ...arguments,
    ], workingDirectory: root),
  );

  final Process _process;
  final _out = StringBuffer();
  final _err = StringBuffer();
  final _saidSomething = Completer<void>();

  int get pid => _process.pid;

  String get out => '$_out';

  String get err => '$_err';

  /// Completes when the program has written to standard error.
  Future<void> get saidSomething => _saidSomething.future;

  /// Sends [signal] to the program and gives its exit code.
  Future<int> endWith(ProcessSignal signal) {
    _process.kill(signal);
    return _process.exitCode.timeout(const Duration(seconds: 30));
  }

  /// Ends the program for good, when a test failed before it ended.
  void endForGood() => endProcessTree(pid);
}

/// Every process the process [root] started, directly or through one of
/// them, each with its command line, as the process table has them now.
Map<int, String> _startedBy(int root) {
  final listed = Process.runSync('ps', ['-A', '-o', 'pid=,ppid=,command=']);
  final commands = <int, String>{};
  final children = <int, List<int>>{};
  for (final line in const LineSplitter().convert('${listed.stdout}')) {
    final fields = line.trim().split(RegExp(r'\s+'));
    final pid = int.tryParse(fields.first);
    final parent = int.tryParse(fields.elementAtOrNull(1) ?? '');
    if (pid == null || parent == null) continue;
    commands[pid] = fields.skip(2).join(' ');
    children.putIfAbsent(parent, () => []).add(pid);
  }
  final below = <int, String>{};
  final toVisit = [root];
  while (toVisit.isNotEmpty) {
    for (final child in children[toVisit.removeLast()] ?? const <int>[]) {
      below[child] = commands[child] ?? '';
      toVisit.add(child);
    }
  }
  return below;
}

/// Whether the process [pid] is gone within five seconds: no signal can
/// be sent to it any more.
Future<bool> _isGoneSoon(int pid) async {
  for (var tries = 0; tries < 100; tries++) {
    if (Process.runSync('kill', ['-0', '$pid']).exitCode != 0) return true;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  return false;
}

void main() {
  final programs = CompiledPrograms();
  Future<String> compiledProgram() => programs.kernelOf('bin/assay.dart');

  group('the program, asked to end while it judges with its own '
      'engine,', () {
    test(
      'ends with the exit code of a program that the request ended, with '
      'nothing on standard output and nothing more on standard error',
      () async {
        final root = await _projectThatTakesLong();

        for (final (signal, exitCode) in _requests) {
          final program = await _Started.start(await compiledProgram(), root, [
            'check',
            '--reporter',
            'json',
          ]);
          addTearDown(program.endForGood);
          await program.saidSomething.timeout(const Duration(minutes: 2));

          expect(await program.endWith(signal), exitCode, reason: '$signal');
          expect(program.out, isEmpty, reason: '$signal');
          expect(
            program.err,
            allOf(
              startsWith('warning: this program is assay_cli '),
              hasLength(lessThan(400)),
            ),
            reason: '$signal',
          );
        }
      },
      tags: ['processes'],
      testOn: '!windows',
    );
  });

  group('the program, asked to end while the second engine of the gate '
      'runs,', () {
    test(
      'ends the standard analysis command and the analysis server it '
      'started, leaves no process of the run behind, writes no answer, '
      'and ends with the exit code of a program that the request ended',
      () async {
        final root = await copyOfFixture('gate_project');

        for (final (signal, exitCode) in _requests) {
          final program = await _Started.start(await compiledProgram(), root, [
            'gate',
            '--reporter',
            'json',
          ]);
          addTearDown(program.endForGood);
          final started = await _onceTheAnalysisServerRuns(program);
          addTearDown(() {
            for (final pid in started.keys) {
              Process.killPid(pid, ProcessSignal.sigkill);
            }
          });

          expect(await program.endWith(signal), exitCode, reason: '$signal');
          expect(program.out, isEmpty, reason: '$signal');
          expect(program.err, isEmpty, reason: '$signal');
          expect(
            started.values.where((command) => command.contains('analyze')),
            isNotEmpty,
            reason: 'The standard analysis command ran: $started',
          );
          for (final MapEntry(key: pid, value: command) in started.entries) {
            expect(
              await _isGoneSoon(pid),
              isTrue,
              reason: 'Still runs: $pid $command',
            );
          }
        }
      },
      tags: ['slow'],
      testOn: '!windows',
    );
  });
}

/// Waits until the analysis server runs below [program], and gives every
/// process below the program at that moment: the standard analysis
/// command, the analysis server it started, and whatever else there is.
Future<Map<int, String>> _onceTheAnalysisServerRuns(_Started program) async {
  final waited = Stopwatch()..start();
  var below = <int, String>{};
  bool serverRuns() => below.values.any(
    (command) => RegExp('analysis.server|language.server').hasMatch(command),
  );
  while (!serverRuns()) {
    if (waited.elapsed > const Duration(minutes: 2)) {
      fail(
        'No analysis server ran below the program within two minutes. '
        'Below it: $below. It wrote: ${program.out}${program.err}',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    below = _startedBy(program.pid);
  }
  // The server has a moment to start what it starts.
  await Future<void>.delayed(const Duration(seconds: 1));
  return {...below, ..._startedBy(program.pid)};
}
