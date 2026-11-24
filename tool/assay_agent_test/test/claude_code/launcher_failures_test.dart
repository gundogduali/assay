/// The POSIX launcher of the agent plugin where it cannot simply build and
/// start the plugin's program: a data directory it cannot write, a build
/// that fails, no data directory, a lock that another launcher holds or
/// left behind, and the builds of other versions beside its own. The
/// launcher never ends with exit code 2, which blocks the agent, under sh
/// nor under dash; it tells a failure once in a session and never after an
/// edit.
///
/// The program is built by a stand-in for `dart` on PATH, which writes a
/// small shell script where `dart compile exe` writes the executable, so
/// that no test waits for a real build.
@Tags(['processes'])
@TestOn('!windows')
library;

import 'dart:io';

import 'package:test/test.dart';

import '../support/compiled_programs.dart';
import '../support/files.dart';

/// The agent plugin of this checkout, which the launcher only reads.
final String _plugin = pathIn(packageRoot(), '../../plugins/assay-agent');

/// The shells the launcher is run with: sh, and dash where it is
/// installed, as `/bin/sh` is on Debian and Ubuntu.
final List<String> _shells = [
  'sh',
  if (Process.runSync('sh', ['-c', 'command -v dash']).exitCode == 0) 'dash',
];

/// A directory with a stand-in for `dart`, which writes to the path after
/// `-o` a program that prints `ran` and its arguments, and counts its calls
/// in the file `dart.calls` beside it; with [failing] it writes nothing and
/// fails.
String _fakeDart({bool failing = false}) {
  final directory = temporaryDirectory();
  final fails = failing ? 'echo "the build failed" >&2\nexit 1\n' : '';
  writeFile(
    directory,
    'dart',
    r"""
#!/bin/sh
echo call >>"$0.calls"
FAILS
out=
while [ $# -gt 0 ]; do
  if [ "$1" = -o ]; then out=$2; shift; fi
  shift
done
printf '#!/bin/sh\necho "ran $*"\ncat >/dev/null\n' >"$out"
chmod +x "$out"
"""
        .replaceFirst('FAILS\n', fails),
  );
  Process.runSync('chmod', ['+x', pathIn(directory, 'dart')]);
  return directory;
}

/// How many builds the stand-in for `dart` in [directory] was asked for.
int _buildsBy(String directory) {
  final calls = File(pathIn(directory, 'dart.calls'));
  return calls.existsSync() ? calls.readAsLinesSync().length : 0;
}

/// What a run of the launcher ended with.
typedef _Run = ({int exitCode, String out, String err, Duration took});

/// The launcher run with [shell], with [data] as the data directory, or
/// none, with [path] first on PATH where it is given, and with
/// [temporary] as the temporary directory where it is given.
final class _Launcher {
  _Launcher(this.shell, {required this.data, this.path, this.temporary});

  final String shell;

  final String? data;

  final String? path;

  final String? temporary;

  /// Runs the launcher for the hook [event] of the session [session].
  Future<_Run> run({
    String event = 'turn-end',
    String session = 'session-1',
  }) async {
    final watch = Stopwatch()..start();
    final input = File(pathIn(temporaryDirectory(), 'input.json'))
      ..writeAsStringSync('{"session_id":"$session"}');
    final run = await Process.run(
      'sh',
      [
        '-c',
        'exec "\$0" "\$@" <"${input.path}"',
        shell,
        pathIn(_plugin, 'scripts/run.sh'),
        'claude-code',
        event,
      ],
      environment: {
        'CLAUDE_PLUGIN_ROOT': _plugin,
        'CLAUDE_PLUGIN_DATA': ?data,
        'TMPDIR': ?temporary,
        'PATH': [?path, '/usr/bin', '/bin'].join(':'),
      },
      includeParentEnvironment: false,
    );
    return (
      exitCode: run.exitCode,
      out: '${run.stdout}',
      err: '${run.stderr}',
      took: watch.elapsed,
    );
  }
}

/// A data directory whose `bin/` and `told/` exist and that nothing can
/// be written in.
String _unwritableData() {
  final data = temporaryDirectory();
  for (final part in ['bin', 'told']) {
    Directory(pathIn(data, part)).createSync();
  }
  Process.runSync('chmod', ['555', pathIn(data, 'bin'), pathIn(data, 'told')]);
  Process.runSync('chmod', ['555', data]);
  addTearDown(
    () => Process.runSync('chmod', [
      '755',
      data,
      pathIn(data, 'bin'),
      pathIn(data, 'told'),
    ]),
  );
  return data;
}

/// The name of the executable the launcher built into [data], or `null`.
String? _builtIn(String data) {
  final built = RegExp(
    '^assay-agent-${RegExp.escape(agentVersionOf(_plugin))}-[0-9a-f]{16}\$',
  );
  return [
    for (final entry in Directory(pathIn(data, 'bin')).listSync())
      if (built.hasMatch(nameOf(entry.path))) nameOf(entry.path),
  ].singleOrNull;
}

void main() {
  group('the launcher under', () {
    for (final shell in _shells) {
      test('$shell never ends with exit code 2 where the data directory '
          'cannot be written, with dart on PATH and without', () async {
        final data = _unwritableData();
        final dart = _fakeDart();
        for (final event in ['session-start', 'after-edit', 'turn-end']) {
          for (final path in [null, dart]) {
            final run = await _Launcher(
              shell,
              data: data,
              path: path,
            ).run(event: event);

            expect(run.exitCode, 0, reason: '$event, dart: $path');
            if (event == 'after-edit') {
              expect(run.out, isEmpty, reason: 'dart: $path');
            } else {
              expect(run.out, startsWith('{"systemMessage": "assay-agent: '));
            }
          }
        }
      });
    }
  });

  group('the launcher whose build fails', () {
    test('tells it once in a session, never after an edit, and does not '
        'build again at every hook', () async {
      final data = temporaryDirectory();
      final dart = _fakeDart(failing: true);

      final first = await _Launcher('sh', data: data, path: dart).run();
      final afterEdit = await _Launcher(
        'sh',
        data: data,
        path: dart,
      ).run(event: 'after-edit');
      final second = await _Launcher('sh', data: data, path: dart).run();
      final otherSession = await _Launcher(
        'sh',
        data: data,
        path: dart,
      ).run(session: 'session-2');

      expect(first.exitCode, 0);
      expect(
        first.out,
        contains('could not build its program with dart compile exe'),
      );
      expect(afterEdit.out, isEmpty);
      expect(second.out, isEmpty);
      expect(otherSession.out, contains('could not build its program'));
      expect(_buildsBy(dart), 1);
    });

    test(
      'removes the markers of what a session was told after 14 days',
      () async {
        final data = temporaryDirectory();
        writeFile(data, 'told/no-dart-old-session', '');
        Process.runSync('touch', [
          '-t',
          '202001010000',
          pathIn(data, 'told/no-dart-old-session'),
        ]);

        await _Launcher('sh', data: data, path: _fakeDart(failing: true)).run();

        expect(filesBelow(pathIn(data, 'told')), ['build-failed-session-1']);
      },
    );
  });

  test('the launcher without a data directory tells it once in a session, '
      'and never after an edit', () async {
    final temporary = temporaryDirectory();

    final first = await _Launcher('sh', data: null, temporary: temporary).run();
    final second = await _Launcher(
      'sh',
      data: null,
      temporary: temporary,
    ).run();
    final afterEdit = await _Launcher(
      'sh',
      data: null,
      temporary: temporary,
    ).run(event: 'after-edit', session: 'session-2');

    expect(first.out, contains('CLAUDE_PLUGIN_DATA is not set'));
    expect([first.exitCode, second.exitCode, afterEdit.exitCode], [0, 0, 0]);
    expect(second.out, isEmpty);
    expect(afterEdit.out, isEmpty);
  });

  group('the lock of the build', () {
    /// Runs the launcher with a build lock in place that [place] puts
    /// there, and expects the lock to be taken over and gone after.
    Future<void> expectTakenOver(void Function(String lock) place) async {
      final data = temporaryDirectory();
      Directory(pathIn(data, 'bin')).createSync();
      place(pathIn(data, 'build.lock'));

      final run = await _Launcher('sh', data: data, path: _fakeDart()).run();

      expect(run.exitCode, 0, reason: run.err);
      expect(run.out, startsWith('ran claude-code turn-end'));
      expect(run.took, lessThan(const Duration(seconds: 10)));
      expect(
        FileSystemEntity.typeSync(pathIn(data, 'build.lock')),
        FileSystemEntityType.notFound,
      );
    }

    test('is taken over where its owner has ended', () async {
      final ended = Process.runSync('sh', ['-c', r'echo $$']);
      await expectTakenOver(
        (lock) =>
            File(lock).writeAsStringSync('sh ${'${ended.stdout}'.trim()}\n'),
      );
    });

    test('is taken over where it is a directory, as an earlier launcher '
        'left it', () async {
      await expectTakenOver((lock) => Directory(lock).createSync());
    });

    test('is taken over where it is older than any build takes, as one the '
        'PowerShell launcher left', () async {
      await expectTakenOver((lock) {
        File(lock).writeAsStringSync('ps 4242\n');
        Process.runSync('touch', ['-t', '202001010000', lock]);
      });
    });

    test('is waited for while a live launcher holds it, and taken once it '
        'is let go', () async {
      final data = temporaryDirectory();
      Directory(pathIn(data, 'bin')).createSync();
      final lock = File(pathIn(data, 'build.lock'))
        ..writeAsStringSync('sh $pid\n');
      final release = Future<void>.delayed(
        const Duration(seconds: 2),
        lock.deleteSync,
      );

      final run = await _Launcher('sh', data: data, path: _fakeDart()).run();
      await release;

      expect(run.out, startsWith('ran claude-code turn-end'));
      expect(run.took, greaterThan(const Duration(seconds: 1)));
    });

    test('is given up quietly, with exit code 0, before a hook times out, '
        'where a live launcher holds it all along', () async {
      final data = temporaryDirectory();
      Directory(pathIn(data, 'bin')).createSync();
      File(pathIn(data, 'build.lock')).writeAsStringSync('sh $pid\n');
      final dart = _fakeDart();

      final run = await _Launcher('sh', data: data, path: dart).run();

      expect(run.exitCode, 0);
      expect(run.out, isEmpty);
      expect(run.took, lessThan(const Duration(seconds: 45)));
      expect(_buildsBy(dart), 0);
      expect(File(pathIn(data, 'build.lock')).readAsStringSync(), 'sh $pid\n');
    });
  });

  test('the builds of other versions: the newest is kept for a session '
      'that goes on with it, older ones and builds of this version from '
      'other sources are removed, and a partial build is left', () async {
    final data = temporaryDirectory();
    final version = agentVersionOf(_plugin);
    final names = {
      'assay-agent-0.0.1-1111111111111111': '202001010000',
      'assay-agent-0.0.2-2222222222222222': '202101010000',
      'assay-agent-$version-3333333333333333': '202201010000',
      'assay-agent-$version': '202201010000',
      'assay-agent-0.0.3-4444444444444444.partial.1': '202001010000',
    };
    for (final MapEntry(key: name, value: time) in names.entries) {
      writeFile(data, 'bin/$name', '#!/bin/sh\n');
      Process.runSync('touch', ['-t', time, pathIn(data, 'bin/$name')]);
    }

    final run = await _Launcher('sh', data: data, path: _fakeDart()).run();

    expect(run.out, startsWith('ran claude-code turn-end'));
    expect(
      filesBelow(pathIn(data, 'bin')),
      [
        'assay-agent-0.0.2-2222222222222222',
        'assay-agent-0.0.3-4444444444444444.partial.1',
        ?_builtIn(data),
      ]..sort(),
    );
  });
}
