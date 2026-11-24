import 'dart:io';

/// The version of the agent plugin, the same as in its manifest and its
/// pubspec. The launchers build one executable per version.
const String agentVersion = '0.1.0-dev';

/// The events of Claude Code that the plugin's hooks hand over, as the
/// launchers name them after `claude-code`.
const Set<String> claudeCodeEvents = {
  'session-start',
  'after-edit',
  'turn-end',
};

/// The program of the assay agent plugin, run by the plugin's launchers as
/// `assay-agent claude-code <event>` with the hook's input on standard input.
///
/// `--version` prints the version. For each of the three events it reads
/// the hook's input to its end and answers nothing, which lets the agent go
/// on. Anything else is told on standard error and ends with exit code 1,
/// which no hook event takes as a block.
Future<void> main(List<String> arguments) async {
  if (arguments case ['--version']) {
    stdout.writeln(agentVersion);
    return;
  }
  if (arguments case [
    'claude-code',
    final event,
  ] when claudeCodeEvents.contains(event)) {
    await stdin.drain<void>();
    return;
  }
  stderr.writeln(
    'usage: assay-agent claude-code '
    '<${claudeCodeEvents.join('|')}> | --version',
  );
  exitCode = 1;
}
