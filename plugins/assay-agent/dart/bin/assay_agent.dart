import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';

/// The version of the agent plugin, the same as in its manifest and its
/// pubspec. The launchers build one executable per version.
const String agentVersion = '0.1.0-dev.17';

/// The program of the assay agent plugin, run by the plugin's launchers as
/// `assay-agent claude-code <event>` with the hook's input on standard
/// input, in the project that the agent adapter takes from the hook's
/// environment and the directory it is started in: for Claude Code the one
/// that `CLAUDE_PROJECT_DIR` names, or else that directory.
///
/// `--version` prints the version. `session-start` is the hook at session
/// start, `after-edit` the hook after an edit and `turn-end` the hook at
/// turn end, as [AgentHooks] says. Anything else is told on standard error
/// and ends with exit code 1, which no hook event takes as a block.
Future<void> main(List<String> arguments) async {
  if (arguments case ['--version']) {
    stdout.writeln(agentVersion);
    return;
  }
  if (arguments case [
    ClaudeCodeAdapter.name,
    final event,
  ] when _events.contains(event)) {
    exitCode = await _run(event);
    return;
  }
  stderr.writeln(
    'usage: assay-agent ${ClaudeCodeAdapter.name} '
    '<${_events.join('|')}> | --version',
  );
  exitCode = 1;
}

/// The events of Claude Code that the plugin's hooks hand over, as the
/// launchers name them after `claude-code`.
const _events = {'session-start', 'after-edit', 'turn-end'};

/// Runs the hook of [event] on the hook's input, writes its answer and
/// returns its exit code. What the session was answered is recorded only
/// once standard output has taken all of the answer.
Future<int> _run(String event) async {
  final input = await const Utf8Decoder(
    allowMalformed: true,
  ).bind(stdin).join();
  const adapter = ClaudeCodeAdapter();
  final hooks = AgentHooks(
    projectRoot: adapter.projectRootIn(
      Platform.environment,
      current: Directory.current.path,
    ),
    adapter: adapter,
  );
  final outcome = switch (event) {
    'session-start' => await hooks.sessionStart(input),
    'after-edit' => await hooks.afterEdit(input),
    _ => await hooks.turnEnd(input),
  };
  final HookOutcome(:answer) = outcome;
  stderr.write(answer.err);
  try {
    stdout.write(answer.out);
    await stdout.flush();
  } on Object catch (error) {
    // An answer that did not arrive was given to nobody, and is not
    // recorded: the next turn end answers the same again.
    stderr.writeln('assay-agent: the answer could not be written: $error');
    return answer.exitCode;
  }
  try {
    outcome.recordAnswered();
  } on Object catch (error) {
    stderr.writeln(
      'assay-agent: what the session was answered could not be recorded, '
      'so the next turn end answers the same again: $error',
    );
  }
  return answer.exitCode;
}
