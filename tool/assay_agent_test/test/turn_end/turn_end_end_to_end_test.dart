/// The turn end with the real program assay of this workspace, in
/// throwaway projects that adopt the development variant of the `core`
/// preset, in a git repository and in none.
@Tags(['end_to_end'])
library;

import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/compiled_programs.dart';
import '../support/files.dart';

const _session = 'session-1';

/// A function with a violation of a blocking rule of the `core` preset.
const _assertion = 'int lengthOf(String? text) => text!.length;\n';

/// The same function without it.
const _fixed = 'int lengthOf(String? text) => text?.length ?? 0;\n';

/// The root of the workspace, two levels above this package.
String _workspace() =>
    Directory(pathIn(packageRoot(), '../..')).resolveSymbolicLinksSync();

/// A new project that adopts the development variant of the `core` preset,
/// with its packages fetched.
String _project() {
  final root = temporaryDirectory();
  final workspace = _workspace();
  writeFile(
    root,
    'pubspec.yaml',
    'name: turn_end_project\n'
        'publish_to: none\n'
        'environment:\n'
        '  sdk: ^3.11.0\n'
        'dev_dependencies:\n'
        '  assay_lints:\n'
        '    path: ${pathIn(workspace, 'packages/assay_lints')}\n',
  );
  writeFile(
    root,
    'analysis_options.yaml',
    'include: ${pathIn(workspace, 'development_variants/core.yaml')}\n',
  );
  writeFile(root, 'lib/kept.dart', 'int one() => 1;\n');
  writeFile(root, '.gitignore', '.dart_tool/\n');
  _run(root, Platform.resolvedExecutable, ['pub', 'get', '--offline']);
  return root;
}

void _run(String root, String program, List<String> arguments) {
  final run = Process.runSync(program, arguments, workingDirectory: root);
  if (run.exitCode != 0) {
    fail('`$program ${arguments.join(' ')}` failed: ${run.stderr}');
  }
}

void _commitAll(String root) {
  _run(root, 'git', ['init', '-q', '.']);
  _run(root, 'git', ['add', '-A']);
  _run(root, 'git', [
    '-c',
    'user.email=test@example.com',
    '-c',
    'user.name=test',
    'commit',
    '-qm',
    'start',
  ]);
}

void main() {
  final programs = CompiledPrograms();

  Future<List<String>> assay() async => [
    Platform.resolvedExecutable,
    await programs.kernelOf('../../packages/assay_cli/bin/assay.dart'),
  ];

  /// The turn end of [root] with the real program, and the session
  /// observed from its start.
  Future<TurnEnd> turnEndOf(String root) async {
    final command = await assay();
    await observeSession(
      projectRoot: root,
      session: _session,
      by: SessionObserver.sessionStart,
      means: ObservationMeans(marker: AssayMarker(command), crossFile: true),
    );
    return TurnEnd(
      projectRoot: root,
      marker: AssayMarker(command),
      gate: AssayGate(command),
      setting: const ClaudeCodeAdapter().assaySetting,
      capabilities: const ClaudeCodeAdapter().capabilities,
    );
  }

  Future<TurnEndAnswer> answered(TurnEnd turnEnd) async {
    final answer = await turnEnd.answer(_session);
    answer.recordAnswered();
    return answer;
  }

  test('in a repository: blocks, releases in the same state, and passes '
      'once the violation is fixed', () async {
    final root = _project();
    _commitAll(root);
    final turnEnd = await turnEndOf(root);
    writeFile(root, 'lib/kept.dart', _assertion);

    final blocked = await answered(turnEnd);
    final again = await answered(turnEnd);
    writeFile(root, 'lib/kept.dart', _fixed);
    final fixed = await answered(turnEnd);

    expect(blocked.kind, TurnEndKind.block, reason: '${blocked.toPerson}');
    expect(blocked.toAgent, contains('lib/kept.dart'));
    expect(blocked.toAgent, contains('avoid_non_null_assertion'));
    expect(again.kind, TurnEndKind.stillFailing);
    expect(again.toPerson.first, startsWith('assay gate: STILL FAILING'));
    expect(fixed.kind, isNot(TurnEndKind.block), reason: '${fixed.toPerson}');
    expect(fixed.kind, isNot(TurnEndKind.couldNotRun));
    final report = SessionReports.pathOf(scope: 'changed', session: _session);
    expect(File(pathIn(root, report)).existsSync(), isTrue);
  });

  test('in no repository: judges the files the session ledger names, with '
      'the list of changes', () async {
    final root = _project();
    final turnEnd = await turnEndOf(root);
    writeFile(root, 'lib/added.dart', _assertion);
    await recordFileTouch(
      projectRoot: root,
      touch: const FileTouch(
        session: _session,
        file: 'lib/added.dart',
        change: FileWritten(existedBefore: false),
      ),
      means: ObservationMeans(marker: AssayMarker(await assay())),
    );
    // A file that a shell command wrote is not in the ledger.
    writeFile(root, 'lib/shell.dart', _assertion);

    final blocked = await answered(turnEnd);

    expect(blocked.kind, TurnEndKind.block, reason: '${blocked.toPerson}');
    expect(blocked.toAgent, contains('lib/added.dart'));
    expect(
      blocked.toAgent,
      contains('Blocking violations (1)\nlib/added.dart'),
    );
    expect(blocked.toAgent, isNot(contains('lib/shell.dart\n  1:35')));
  });

  test('first observed in no repository, and in one once git init ran: '
      'judges the files the session ledger names still, and warns', () async {
    final root = _project();
    final turnEnd = await turnEndOf(root);
    _commitAll(root);
    writeFile(root, 'lib/added.dart', _assertion);
    await recordFileTouch(
      projectRoot: root,
      touch: const FileTouch(
        session: _session,
        file: 'lib/added.dart',
        change: FileWritten(existedBefore: false),
      ),
      means: ObservationMeans(marker: AssayMarker(await assay())),
    );

    final blocked = await answered(turnEnd);

    expect(blocked.kind, TurnEndKind.block, reason: '${blocked.toPerson}');
    expect(
      blocked.toAgent,
      contains('Blocking violations (1)\nlib/added.dart'),
    );
    expect(blocked.warnings, [
      contains('was taken when the project was in no git repository'),
    ]);
  });
}
