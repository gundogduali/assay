/// The build of the plugin's program by the POSIX launcher: an executable
/// per state of the program's sources, built once, with the executables of
/// older builds removed from the data directory.
@Tags(['processes'])
@TestOn('!windows')
library;

import 'dart:io';

import 'package:test/test.dart';

import '../support/compiled_programs.dart';
import '../support/files.dart';

/// The plugin of this workspace, copied to a throwaway directory so that a
/// test can change its sources: its launchers and its program.
String _pluginCopy() {
  final plugin = pathIn(packageRoot(), '../../plugins/assay-agent');
  final copy = temporaryDirectory();
  for (final part in ['scripts', 'dart']) {
    final run = Process.runSync('cp', [
      '-R',
      pathIn(plugin, part),
      pathIn(copy, part),
    ]);
    expect(run.exitCode, 0, reason: '${run.stderr}');
  }
  return copy;
}

/// Runs the launcher of [plugin] with the data directory [data], asking
/// the program for its version, and gives what it printed.
String _launched(String plugin, String data) {
  final run = Process.runSync(
    'sh',
    [pathIn(plugin, 'scripts/run.sh'), '--version'],
    environment: {
      'CLAUDE_PLUGIN_ROOT': plugin,
      'CLAUDE_PLUGIN_DATA': data,
      'PATH':
          '${File(Platform.resolvedExecutable).parent.path}:'
          '${Platform.environment['PATH']}',
    },
  );
  expect(run.exitCode, 0, reason: '${run.stdout}${run.stderr}');
  return '${run.stdout}'.trim();
}

/// The executables in the data directory [data], by name, with the time
/// each was last modified.
Map<String, DateTime> _builds(String data) => {
  for (final entry in Directory(pathIn(data, 'bin')).listSync())
    nameOf(entry.path): entry.statSync().modified,
};

/// The version the program of [plugin] prints, as its entry point declares
/// it.
String _versionOf(String plugin) {
  final entry = File(
    pathIn(plugin, 'dart/bin/assay_agent.dart'),
  ).readAsStringSync();
  final declared = RegExp(
    r"^const String agentVersion = '([^']*)';$",
    multiLine: true,
  ).firstMatch(entry)?.group(1);
  expect(declared, isNotNull, reason: 'the entry point declares no version');
  return declared ?? '';
}

void main() {
  test('builds the program anew once its source changed, though the version '
      'stayed the same, and removes the older builds', () {
    final plugin = _pluginCopy();
    final version = _versionOf(plugin);
    final data = temporaryDirectory();
    final stale = pathIn(data, 'bin/assay-agent-$version');
    writeFile(data, 'bin/assay-agent-$version', '#!/bin/sh\necho stale\n');
    Process.runSync('chmod', ['+x', stale]);

    expect(_launched(plugin, data), version);
    final first = _builds(data);
    expect(first.keys, [
      matches('^assay-agent-${RegExp.escape(version)}-[0-9a-f]{16}\$'),
    ]);

    final entry = File(pathIn(plugin, 'dart/bin/assay_agent.dart'));
    entry.writeAsStringSync(
      entry.readAsStringSync().replaceFirst(
        "agentVersion = '$version'",
        "agentVersion = '$version changed'",
      ),
    );

    expect(_launched(plugin, data), '$version changed');
    final second = _builds(data);
    expect(second.keys, hasLength(1));
    expect(second.keys.single, isNot(first.keys.single));

    expect(_launched(plugin, data), '$version changed');
    expect(_builds(data), second);
  });
}
