/// The cross-file mark of a session: the gate at turn end hands over only
/// the results of the cross-file checks that did not stand when the
/// session was first observed. Each test plays the hooks of Claude Code
/// through the program, on a copy of the fixture project with both engines
/// for real.
///
/// The fixture is an application: `lib/main.dart` calls `greet` and
/// `farewell` of `lib/greetings.dart`, which declares `oldGreeting` as well,
/// which nothing calls. So `oldGreeting` stands as dead code before any
/// session.
///
/// These tests are slow: they start the standard analysis command, and the
/// analysis server compiles assay's plugin when it sees the copy first.
@Tags(['slow'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixture_copy.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/throwaway_repository.dart';

const _session = 'abc123';

/// `lib/main.dart` as the fixture holds it.
const _asItIs =
    "import 'greetings.dart';\n"
    '\n'
    'void main() {\n'
    "  greet('world');\n"
    "  farewell('world');\n"
    '}\n';

/// `lib/main.dart` once the change has removed the last call of
/// `farewell`.
const _withoutFarewell =
    "import 'greetings.dart';\n"
    '\n'
    'void main() {\n'
    "  greet('world');\n"
    '}\n';

/// `lib/main.dart` once the change calls `oldGreeting` as well.
const _withOldGreeting =
    "import 'greetings.dart';\n"
    '\n'
    'void main() {\n'
    "  greet('world');\n"
    "  farewell('world');\n"
    '  oldGreeting();\n'
    '}\n';

/// The setup of a run with the real standard analysis command.
final _real = RunSetup(secondEngine: (rules) => SecondEngine(rules: rules));

/// Runs the program with [arguments] in the project at [root] as a hook
/// does, with [input] on standard input, and expects it to end with 0.
Future<void> _hook(String root, List<String> arguments, String input) async {
  final exitCode = await runAssay(
    arguments,
    _real.environment(
      root,
      out: StringBuffer(),
      err: StringBuffer(),
      input: input,
    ),
  );
  expect(exitCode, 0);
}

/// Runs the hook at session start of a session that opens.
Future<void> _sessionStarts(String root) => _hook(
  root,
  ['session', 'start', '--agent', 'claude-code'],
  jsonEncode({
    'session_id': _session,
    'transcript_path': '/Users/someone/.claude/projects/p/$_session.jsonl',
    'cwd': root,
    'permission_mode': 'default',
    'hook_event_name': 'SessionStart',
    'source': 'startup',
    'model': 'a-model',
  }),
);

/// Writes [content] to `lib/main.dart` of the project at [root], and runs
/// the hook after an edit for it.
Future<void> _agentWrites(String root, String content) async {
  final file = p.join(root, 'lib', 'main.dart');
  writeFile(root, 'lib/main.dart', content);
  await _hook(
    root,
    ['ledger', 'record', '--agent', 'claude-code'],
    jsonEncode({
      'session_id': _session,
      'transcript_path': '/Users/someone/.claude/projects/p/s.jsonl',
      'cwd': root,
      'permission_mode': 'default',
      'hook_event_name': 'PostToolUse',
      'tool_name': 'Write',
      'tool_input': {'file_path': file, 'content': content},
      'tool_response': {'filePath': file, 'type': 'update'},
      'tool_use_id': 'toolu_01ABC123',
      'duration_ms': 12,
    }),
  );
}

/// Runs the hook at turn end.
Future<GateRunOutcome> _turnEnd(String root) => runGate(
  root,
  ['--agent', 'claude-code'],
  input: claudeCodeTurnEndInput(more: {'cwd': root}),
  setup: _real,
);

/// The text that [run], a run of the turn-end hook, hands to the agent
/// without blocking its stop.
String _handedOverBy(GateRunOutcome run) {
  expect(run.exitCode, 0);
  final decision = jsonDecode(run.out) as Map<String, Object?>;
  return jsonText(
    jsonObject(decision['hookSpecificOutput'])['additionalContext'],
  );
}

/// Expects that [run], a run of the turn-end hook, let the agent stop and
/// told it nothing.
void _expectSilent(GateRunOutcome run) {
  expect(run.exitCode, 0);
  expect(run.out, isEmpty);
  expect(run.err, isEmpty);
}

/// The full report of the last turn end in the project at [root].
String _fullReport(String root) =>
    fullReportOf(root, '.dart_tool/assay/reports/gate-changed-s-abc123.txt');

void main() {
  group('gate --agent claude-code, in a project without a baseline,', () {
    test('hands over only the dead code the change left behind, and none '
        'that stood when the hook at session start observed the session; '
        'the full report lists both', () async {
      final root = await copyOfFixture('cross_file_project');
      await _sessionStarts(root);
      await _agentWrites(root, _withoutFarewell);

      final first = await _turnEnd(root);
      final second = await _turnEnd(root);

      expect(
        _handedOverBy(first),
        allOf(
          contains('1 whole-project result'),
          contains('Whole project (1 new) - '),
          contains('the function `farewell`'),
          isNot(contains('oldGreeting')),
        ),
      );
      expect(
        _fullReport(root),
        allOf(contains('`farewell`'), contains('`oldGreeting`')),
      );
      _expectSilent(second);
    });

    test('hands over nothing that stood, also once the change has removed '
        'it and brought it back as it was, and a new result once', () async {
      final root = await copyOfFixture('cross_file_project');
      await _sessionStarts(root);

      await _agentWrites(root, _withOldGreeting);
      final removed = await _turnEnd(root);
      await _agentWrites(root, _asItIs);
      final back = await _turnEnd(root);
      await _agentWrites(root, _withoutFarewell);
      final added = await _turnEnd(root);

      _expectSilent(removed);
      _expectSilent(back);
      expect(
        _handedOverBy(added),
        allOf(
          contains('the function `farewell`'),
          isNot(contains('oldGreeting')),
        ),
      );
    });

    test('hands over nothing that stands when the hook after an edit is the '
        'first to see the session, which was first seen late', () async {
      final root = await copyOfFixture('cross_file_project');
      await _agentWrites(root, _withoutFarewell);

      final run = await _turnEnd(root);

      expect(run.exitCode, 0);
      expect(run.out, isNot(contains('Whole project')));
      expect(_fullReport(root), contains('`farewell`'));
    });

    test('hands over nothing that stands when the gate at turn end is the '
        'first to see the session, in a repository', () async {
      final root = await copyOfFixture('cross_file_project');
      writeFile(root, '.gitignore', '.dart_tool/\n');
      ThrowawayRepository.at(root)
        ..commit()
        ..write('lib/main.dart', _withoutFarewell);

      final run = await _turnEnd(root);

      expect(run.exitCode, 0);
      expect(run.out, isNot(contains('Whole project')));
      expect(
        _fullReport(root),
        allOf(contains('`farewell`'), contains('`oldGreeting`')),
      );
    });
  });

  group('gate --agent claude-code, in a project with a baseline,', () {
    test('hands over the dead code the change left behind as before: the '
        'baseline holds what stood, and the mark changes nothing', () async {
      final root = await copyOfFixture('cross_file_project');
      final added = await runProgram(root, [
        'baseline',
        'update',
        '--add',
      ], setup: _real);
      expect(added.exitCode, 0);
      await _sessionStarts(root);
      await _agentWrites(root, _withoutFarewell);

      final run = await _turnEnd(root);

      expect(
        _handedOverBy(run),
        allOf(
          contains('Whole project (1 new) - '),
          contains('the function `farewell`'),
          isNot(contains('oldGreeting')),
        ),
      );
      expect(File(p.join(root, Baseline.fileName)).existsSync(), isTrue);
    });
  });
}
