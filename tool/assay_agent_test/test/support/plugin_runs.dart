/// The agent plugin and the program assay of the end-to-end tests of one
/// file: the plugin of this checkout with one data directory into which
/// its launcher builds the plugin's program once, the program assay
/// activated once into a throwaway pub cache, and one state directory for
/// every analysis server that a gate of those tests starts.
///
/// The hooks are the commands that the plugin's hooks file for the agent
/// of the file holds, run by `sh` as the agent runs them, with the
/// variables the agent gives a hook of a plugin, and the agent's setting
/// of the command of assay where a test sets it: Claude Code's unless the
/// file plays the sessions of another agent. `agent_dialect.dart` says how
/// each agent does it.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'activated_assay.dart';
import 'agent_dialect.dart';
import 'files.dart';
import 'played_session.dart';

/// The three hooks of the plugin for Claude Code, by the event Claude Code
/// runs each for and the event the launcher hands the plugin's program.
enum ClaudeCodeHook {
  /// The hook at session start.
  sessionStart('SessionStart', 'session-start'),

  /// The hook after the tools `Edit` and `Write`.
  afterEdit('PostToolUse', 'after-edit'),

  /// The hook at turn end.
  turnEnd('Stop', 'turn-end');

  const ClaudeCodeHook(this.event, this.launched);

  /// The event of Claude Code.
  final String event;

  /// The event as the launcher names it to the plugin's program.
  final String launched;
}

/// How the plugin finds the program assay in a session.
enum AssayRoute {
  /// As the command `assay` on PATH, where the directory of the programs
  /// of the pub cache is on PATH.
  onPath,

  /// In the directory of the programs of the pub cache that `PUB_CACHE`
  /// names, which is not on PATH.
  inThePubCache,

  /// By the agent's setting of the command of assay, as `dart pub global
  /// run assay_cli:assay`, with neither PATH nor the pub cache looked in:
  /// the setting `assay_command` of the plugin under Claude Code, the
  /// environment variable `ASSAY_COMMAND` under Codex.
  bySetting,
}

/// The command line that the agent's setting of the command of assay holds
/// in a session whose route is [AssayRoute.bySetting]: the activated
/// program, started through the Dart tool.
const assayCommandSetting = 'dart pub global run assay_cli:assay';

/// The root of the agent plugin of this checkout.
String pluginRoot() => pathIn(workspaceRoot(), 'plugins/assay-agent');

/// The command of each hook as the hooks file of the plugin for Claude
/// Code holds it, with the matcher of its tools where it has one.
Map<ClaudeCodeHook, ({String command, String? matcher})> wiredHooks() {
  final file = File(pathIn(pluginRoot(), 'hooks/claude-code.json'));
  final hooks = switch (jsonDecode(file.readAsStringSync())) {
    {'hooks': final Map<String, Object?> hooks} => hooks,
    final other => fail('The hooks file holds no hooks: $other'),
  };
  return {
    for (final hook in ClaudeCodeHook.values)
      hook: switch (hooks[hook.event]) {
        [
          {'hooks': [{'type': 'command', 'command': final String command}]} &&
              final Map<String, Object?> entry,
        ] =>
          (command: command, matcher: entry['matcher'] as String?),
        final other => fail('The hooks file wires ${hook.event} as $other.'),
      },
  };
}

/// The agent plugin, the program and the analysis servers of the tests of
/// one file.
final class PluginRuns {
  /// Creates the runs of the tests declared after it, which play sessions
  /// of the agent [dialect] tells of. It is created where the tests of a
  /// file are declared, in `main`: before the first of those tests it
  /// activates the program and has the launcher build the plugin's
  /// program, and it deletes what it made when they are over.
  PluginRuns({this.dialect = const ClaudeCodeDialect()}) {
    setUpAll(() async {
      _program = await activateAssay();
      _analyzerState = temporaryDirectoryOfTheFile('assay_agent_state_');
      _data = temporaryDirectoryOfTheFile('assay_agent_data_');
      await _build();
    });
    tearDownAll(_printTimes);
  }

  /// The agent whose sessions the tests play.
  final AgentDialect dialect;

  ActivatedAssay? _program;

  String? _analyzerState;

  String? _data;

  /// How long each turn-end hook of the tests took.
  final _times = <Duration>[];

  /// The program assay that the plugin finds.
  ActivatedAssay get program =>
      _program ?? fail('The program is activated before the first test.');

  /// The state directory of every analysis server that the tests start.
  String get analyzerState =>
      _analyzerState ??
      fail('The state directory is made before the first test.');

  /// The data directory of the plugin, which every session of the tests
  /// shares, as the sessions of one person do.
  String get pluginData =>
      _data ?? fail('The data directory is made before the first test.');

  /// Notes that a turn-end hook took [time].
  void addTurnEndTime(Duration time) => _times.add(time);

  /// A project for one test: what [fill] writes into a directory that is
  /// at the same path for every test of the file, with its packages
  /// resolved, in a throwaway repository when [inRepository].
  Future<HookedProject> setUpProject(
    String name,
    void Function(String root) fill, {
    bool inRepository = false,
  }) => HookedProject.setUp(
    this,
    root: _stablePath(name),
    fill: fill,
    inRepository: inRepository,
  );

  /// The variables of a hook, or of a run of assay, in the project at
  /// [root], with assay reached by [route]: those of the tests without any
  /// that names a repository or a configuration of git, or that a hook of
  /// the plugin reads under an agent, and with the variables that the
  /// agent gives a hook of a plugin.
  Map<String, String> variables(String root, {required AssayRoute route}) => {
    for (final MapEntry(:key, :value) in Platform.environment.entries)
      if (!key.toUpperCase().startsWith('GIT_') && !isAgentVariable(key))
        key: value,
    ...program.environment(onPath: route == AssayRoute.onPath),
    // Neither the configuration of git of the person who runs the tests
    // nor a repository above the temporary directories takes part.
    'GIT_CONFIG_GLOBAL': '/dev/null',
    'GIT_CONFIG_NOSYSTEM': '1',
    'GIT_CEILING_DIRECTORIES': Directory.systemTemp.resolveSymbolicLinksSync(),
    // The analysis server keeps what it compiled of a plugin in its state
    // directory. The program runs with a throwaway pub cache, so the state
    // is a throwaway one as well.
    'ANALYZER_STATE_LOCATION_OVERRIDE': analyzerState,
    ...dialect.variablesOf(root: root, pluginData: pluginData, route: route),
  };

  /// Has the launcher build the plugin's program into [pluginData], once
  /// for the file: `run.sh --version` builds it and prints its version. It
  /// takes the data directory by Claude Code's name, which Codex sets as
  /// well.
  Future<void> _build() async {
    final built = await program.start(
      ['sh', pathIn(pluginRoot(), 'scripts/run.sh'), '--version'],
      workingDirectory: pluginData,
      variables: variables(pluginData, route: AssayRoute.onPath),
    );
    if (built.exitCode != 0 || built.out.trim().isEmpty) {
      fail(
        'The launcher did not build the program of the plugin (exit code '
        '${built.exitCode}):\n${built.out}\n${built.err}',
      );
    }
  }

  /// A directory below the temporary directory whose path is the same for
  /// every test of the file, and another for each file: the analysis
  /// server compiles assay's plugin once for each project root it sees,
  /// which takes ten seconds and more.
  String _stablePath(String name) => pathIn(
    Directory.systemTemp.resolveSymbolicLinksSync(),
    'assay_agent_${name}_${nameOf(analyzerState)}',
  );

  void _printTimes() {
    if (_times.isEmpty) return;
    String seconds(Duration time) =>
        '${(time.inMilliseconds / 1000).toStringAsFixed(1)} s';
    final sorted = [..._times]..sort();
    // The test run shows this line: the times are what it is for.
    // ignore: avoid_print
    print(
      'turn-end hooks of the agent plugin under ${dialect.agent} on Dart '
      '${Platform.version.split(' ').first}: ${sorted.length} calls, from '
      '${seconds(sorted.first)} to ${seconds(sorted.last)}, half of them '
      'within ${seconds(sorted[sorted.length ~/ 2])}. The longest is the '
      'call in which the analysis server compiles the plugin.',
    );
  }
}

/// A new temporary directory, by the path behind every link that leads to
/// it, whose name starts with [prefix]. It is deleted when the tests of the
/// group that asked for it are over.
String temporaryDirectoryOfTheFile(String prefix) {
  final directory = Directory.systemTemp.createTempSync(prefix);
  addTearDown(() => directory.deleteSync(recursive: true));
  return directory.resolveSymbolicLinksSync();
}
