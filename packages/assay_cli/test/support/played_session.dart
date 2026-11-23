/// Sessions of Claude Code played against a project, hook by hook, with the
/// real command-line program: a copy of a fixture project in a temporary
/// directory in which `assay init --agent claude-code` wired the three
/// hooks, and a session that runs them as the agent does, each with a
/// sample of its hook input on standard input.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'activated_program.dart';
import 'fixture_copy.dart';
import 'json_values.dart';
import 'throwaway_repository.dart';

/// The root options file of a project.
const String optionsFile = Project.optionsFileName;

/// A project in which the three hooks of Claude Code are wired, in a
/// temporary directory outside the project of assay.
final class HookedProject {
  HookedProject._({
    required this.program,
    required this.root,
    required this.repository,
    required this.initPrinted,
    required this.optionsOfInit,
    required String analyzerState,
  }) : _variables = {
         // Claude Code names the root of the project a session started in
         // to every hook.
         'CLAUDE_PROJECT_DIR': root,
         // The analysis server keeps what it compiled of a plugin in its
         // state directory. The program runs with a throwaway pub cache,
         // so the state is a throwaway one as well: nothing the server
         // keeps for this machine then names a package of a pub cache that
         // is gone when the tests are over.
         'ANALYZER_STATE_LOCATION_OVERRIDE': analyzerState,
         // Neither the configuration of git of the person who runs the
         // tests nor a repository above the temporary directories takes
         // part.
         for (final name in const [
           'GIT_CONFIG_GLOBAL',
           'GIT_CONFIG_NOSYSTEM',
           'GIT_CEILING_DIRECTORIES',
         ])
           name: ?hermeticEnvironment[name],
       };

  /// Copies the fixture project named [fixture] to a temporary directory
  /// and sets the copy up as a person sets a project up: with
  /// `assay init --agent claude-code`, run as the bare command of
  /// [program], which adopts the recommended preset in the options file
  /// and writes the three hooks into the shared settings of the project.
  /// With [inRepository] the directory is made a throwaway repository, and
  /// what it holds then is its first commit.
  ///
  /// `init` writes the address of the preset that the package
  /// `assay_lints` ships, which names the plugin by its version: the
  /// analysis server would fetch that version from the package repository.
  /// A project of these tests loads the plugin from the source of this
  /// checkout instead, so before anything is analysed the options file is
  /// given the include of the fixture again, which names the development
  /// variant of the same preset. What `init` wrote is kept in
  /// [optionsOfInit].
  ///
  /// The analysis server that the gate starts keeps its state in
  /// [analyzerState], a temporary directory.
  ///
  /// The directory is deleted when the test that asked for it is over.
  /// Every copy of one fixture for one [analyzerState] is at the same path,
  /// so that the analysis server compiles the plugin for it once; the
  /// tests of another state, which can run beside them, copy the fixture
  /// to a path of their own.
  static Future<HookedProject> setUp({
    required ActivatedProgram program,
    required String fixture,
    required String analyzerState,
    bool inRepository = false,
  }) async {
    final root = await copyOfFixture(
      fixture,
      name: '${fixture}_${p.basename(analyzerState)}',
    );
    final options = File(p.join(root, optionsFile));
    final ofTheFixture = options.readAsStringSync();
    options.deleteSync();
    final init = await program.run([
      'init',
      '--agent',
      ClaudeCodeAdapter.name,
    ], workingDirectory: root);
    if (init.exitCode != 0) {
      fail(
        '`assay init` did not set the project up (exit code '
        '${init.exitCode}):\n${init.out}\n${init.err}',
      );
    }
    final ofInit = options.readAsStringSync();
    options.writeAsStringSync(ofTheFixture);

    ThrowawayRepository? repository;
    if (inRepository) {
      writeFile(root, '.gitignore', '.dart_tool/\n');
      repository = ThrowawayRepository.at(root)..commit();
    }
    return HookedProject._(
      program: program,
      root: root,
      repository: repository,
      initPrinted: init.out,
      optionsOfInit: ofInit,
      analyzerState: analyzerState,
    );
  }

  /// The activated program whose bare command the hooks start.
  final ActivatedProgram program;

  /// The root directory of the project.
  final String root;

  /// The repository the project is in, or `null` for a project in none.
  final ThrowawayRepository? repository;

  /// What `assay init --agent claude-code` printed.
  final String initPrinted;

  /// The options file as `assay init` wrote it into a project that had
  /// none.
  final String optionsOfInit;

  final Map<String, String> _variables;

  /// How long each turn-end hook of every session of this project took, in
  /// the order of the calls.
  final List<Duration> turnEndTimes = [];

  /// The command lines of the three hooks, as the shared settings of the
  /// project hold them: what `assay init` wrote, read again from the file.
  Map<ClaudeCodeHook, String> get hookCommands {
    final settings = jsonDecode(read(ClaudeCodeSettings.shared));
    return {
      for (final hook in ClaudeCodeHook.values)
        hook: switch (settings) {
          {'hooks': final Map<String, Object?> events} => switch (events[hook
              .event]) {
            [
              {'hooks': [{'type': 'command', 'command': final String command}]},
            ] =>
              command,
            final other => fail(
              'The settings wire the hook ${hook.moment} as $other.',
            ),
          },
          _ => fail('The settings hold no hooks: $settings'),
        },
    };
  }

  /// The command line of [hook], as the shared settings of the project
  /// hold it.
  String hookCommandOf(ClaudeCodeHook hook) =>
      hookCommands[hook] ?? fail('The settings wire no hook ${hook.moment}.');

  /// What the file at [path] holds, a path relative to the project root
  /// with forward slashes.
  String read(String path) =>
      File(p.joinAll([root, ...p.posix.split(path)])).readAsStringSync();

  /// Writes [content] to the file at [path] as something else than a tool
  /// of the agent does: a person before the session, or a shell command of
  /// the agent, which no hook sees.
  void write(String path, String content) => writeFile(root, path, content);

  /// Commits what the project holds, where it is in a repository: what a
  /// person did before a session starts.
  void checkIn() => repository?.commit();

  /// Runs `assay` with [arguments] from the project root, as a person or a
  /// shell command of the agent does. A command that judges starts the
  /// real standard analysis command.
  Future<ActivatedRun> assay(List<String> arguments) {
    _refuseAShippedPreset();
    return program.run(
      arguments,
      workingDirectory: root,
      variables: _variables,
    );
  }

  /// A session of the agent in this project, known by the identifier
  /// [id]. No hook has run for it yet. The agent works in the directory
  /// [workingIn] of the project, a path relative to its root with forward
  /// slashes, which is the root unless given: Claude Code starts a hook in
  /// the directory the agent is working in.
  PlayedSession session(String id, {String workingIn = '.'}) => PlayedSession._(
    this,
    id,
    p.normalize(p.joinAll([root, ...p.posix.split(workingIn)])),
  );

  /// Fails the test where the options file adopts a preset that the
  /// package `assay_lints` ships. An analysis server that reads such a
  /// preset fetches the plugin from the package repository, which no test
  /// may make it do.
  void _refuseAShippedPreset() {
    if (read(optionsFile).contains('package:${Preset.package}/')) {
      fail(
        'The options file of the project adopts a shipped preset, and the '
        'test was about to start an analysis server on it:\n'
        '${read(optionsFile)}',
      );
    }
  }
}

/// What the agent does after the turn-end hook answered.
enum Agent {
  /// It is kept from stopping, and reads the message of the gate as the
  /// reason.
  blocked,

  /// It reads the message of the gate as additional context and goes on
  /// for one round.
  handedNews,

  /// It stops, and was handed nothing.
  stops,
}

/// The answer of the turn-end hook, read as Claude Code reads it.
final class TurnEndAnswer {
  /// Reads [run], a run of the turn-end hook that took [took].
  ///
  /// It holds the hook to the protocol on the way. The hook ends with 0.
  /// Standard output holds nothing, or one JSON object on one line: the
  /// decision that blocks with its reason, the additional context of the
  /// event, a message for the person, or one of the first two with such a
  /// message. A message for the agent is within the budget of the gate
  /// and ends with the path of a full report that exists. A message for
  /// the person is within its own budget. Standard error holds nothing,
  /// or the notice of a gate that could not run.
  factory TurnEndAnswer._read(
    ActivatedRun run, {
    required Duration took,
    required HookedProject project,
  }) {
    if (run.exitCode != 0) {
      fail(
        'The turn-end hook ended with ${run.exitCode}:\n${run.out}\n'
        '${run.err}',
      );
    }
    final (:agent, :message, :toPerson) = _saidIn(run.out);
    final fullReport = message == null ? null : _fullReportOf(message, project);
    if (toPerson != null && toPerson.length > personNoticeBudget) {
      fail(
        'The message for the person has ${toPerson.length} characters, and '
        'its budget is $personNoticeBudget:\n$toPerson',
      );
    }
    final couldNotRun =
        agent == Agent.stops &&
        (toPerson?.startsWith('assay gate: COULD NOT RUN') ?? false);
    if (run.err != (couldNotRun ? '$toPerson\n' : '')) {
      fail('The turn-end hook wrote on standard error:\n${run.err}');
    }
    return TurnEndAnswer._(
      agent: agent,
      message: message,
      toPerson: toPerson,
      err: run.err,
      took: took,
      fullReport: fullReport,
    );
  }

  TurnEndAnswer._({
    required this.agent,
    required this.message,
    required this.toPerson,
    required this.err,
    required this.took,
    required String? fullReport,
  }) : _fullReport = fullReport;

  /// What follows for the agent.
  final Agent agent;

  /// The message of the gate that the agent is given: the reason of a
  /// block or the additional context. `null` where the agent stops.
  final String? message;

  /// What the person is shown as a warning, or `null`.
  final String? toPerson;

  /// What the hook wrote on standard error.
  final String err;

  /// How long the hook took.
  final Duration took;

  final String? _fullReport;

  /// The full report that the last line of [message] names, as the file
  /// held it when the hook had answered: the next turn end writes it anew.
  String get fullReport =>
      _fullReport ?? fail('The agent was given no message: $this.');

  /// What [out], the standard output of the turn-end hook, says: what the
  /// agent does, the message of the gate it is given, and what the person
  /// is shown. Nothing on standard output lets the agent stop.
  static ({Agent agent, String? message, String? toPerson}) _saidIn(
    String out,
  ) {
    if (out.isEmpty) return (agent: Agent.stops, message: null, toPerson: null);
    final decision = {..._objectIn(out)};
    final toPerson = switch (decision.remove('systemMessage')) {
      final String text => text,
      null => null,
      _ => _unknown(out),
    };
    return switch (decision) {
      {'decision': 'block', 'reason': final String reason}
          when decision.length == 2 =>
        (agent: Agent.blocked, message: reason, toPerson: toPerson),
      {
        'hookSpecificOutput': {
          'hookEventName': 'Stop',
          'additionalContext': final String context,
        },
      }
          when decision.length == 1 &&
              jsonObject(decision['hookSpecificOutput']).length == 2 =>
        (agent: Agent.handedNews, message: context, toPerson: toPerson),
      final rest when rest.isEmpty && toPerson != null => (
        agent: Agent.stops,
        message: null,
        toPerson: toPerson,
      ),
      _ => _unknown(out),
    };
  }

  /// The one JSON object that [out] holds on one line, the standard output
  /// of the turn-end hook where it is not empty.
  static Map<String, Object?> _objectIn(String out) {
    if (!out.endsWith('\n') || LineSplitter.split(out).length != 1) {
      _unknown(out);
    }
    final Object? answer;
    try {
      answer = jsonDecode(out);
    } on FormatException {
      _unknown(out);
    }
    if (answer is! Map<String, Object?> || answer.isEmpty) _unknown(out);
    return answer;
  }

  /// Fails the test, because [out] is not what the turn-end hook may print.
  static Never _unknown(String out) => fail('The turn-end hook printed:\n$out');

  /// The full report that [message], a message of the gate for the agent,
  /// names in its last line, as the file in [project] holds it. The
  /// message is within the budget of the gate.
  static String _fullReportOf(String message, HookedProject project) {
    if (message.length > GateMessage.budget) {
      fail(
        'The message has ${message.length} characters, and the budget is '
        '${GateMessage.budget}:\n$message',
      );
    }
    final path = _reportPathIn(message);
    final report = File(p.joinAll([project.root, ...p.posix.split(path)]));
    if (!report.existsSync()) {
      fail('The message names the full report $path, which is not there.');
    }
    return report.readAsStringSync();
  }

  /// The path that the last line of [message], a message of the gate,
  /// gives for the full report, relative to the project root.
  static String _reportPathIn(String message) {
    final foot = LineSplitter.split(message).lastOrNull ?? '';
    const head = 'Full report: ';
    if (!foot.startsWith(head)) {
      fail('The message does not end with the path of the full report: $foot');
    }
    return foot.substring(head.length);
  }

  @override
  String toString() => switch (agent) {
    Agent.blocked => 'the agent is blocked',
    Agent.handedNews => 'the agent is handed news',
    Agent.stops when toPerson == null => 'the agent stops, nothing is said',
    Agent.stops => 'the agent stops, the person is shown a notice',
  };
}

Matcher _answers(Agent agent, Object? message, Object? toPerson) =>
    isA<TurnEndAnswer>()
        .having((answer) => answer.agent, 'what the agent does', agent)
        .having((answer) => answer.message, 'the message of the gate', message)
        .having(
          (answer) => answer.toPerson,
          'what the person is shown',
          toPerson,
        );

/// Matches the answer that keeps the agent from stopping, with a message
/// of the gate that matches [message] as the reason. The person is shown
/// what matches [toPerson], which is nothing unless given.
Matcher blocksWith(Object message, {Object? toPerson}) =>
    _answers(Agent.blocked, message, toPerson);

/// Matches the answer of a gate that passes with something new: the agent
/// is handed a message of the gate that matches [message], and goes on
/// for one round. The person is shown what matches [toPerson], which is
/// nothing unless given.
Matcher handsOver(Object message, {Object? toPerson}) =>
    _answers(Agent.handedNews, message, toPerson);

/// Matches the answer that is no output at all: the agent stops, and
/// neither the agent nor the person is told anything.
final Matcher letsTheAgentStopWithoutAWord = _answers(Agent.stops, null, null);

/// Matches the answer that lets the agent stop, hands it nothing, and
/// shows the person what matches [toPerson].
Matcher letsTheAgentStopAndShowsThePerson(Object toPerson) =>
    _answers(Agent.stops, null, toPerson);

/// One session of Claude Code in a [HookedProject]: what the agent does in
/// it, and the hooks that Claude Code runs as it does.
///
/// Each hook is the command line that the settings of the project hold,
/// run through a shell in the directory the agent works in, with a sample
/// of the hook input of its event on standard input. The fields of the
/// samples are the ones the hook documentation of Claude Code names.
final class PlayedSession {
  PlayedSession._(this._project, this.id, this._workingDirectory);

  final HookedProject _project;

  /// The identifier Claude Code gives the session.
  final String id;

  final String _workingDirectory;

  var _turnEnds = 0;

  /// What every hook input holds, for the event [event], and [more].
  String _input(String event, Map<String, Object?> more) => jsonEncode({
    'session_id': id,
    'transcript_path': '/Users/someone/.claude/projects/p/$id.jsonl',
    'cwd': _workingDirectory,
    'permission_mode': 'default',
    'hook_event_name': event,
    ...more,
  });

  Future<ActivatedRun> _run(String command, String input) =>
      _project.program.runHook(
        command,
        workingDirectory: _workingDirectory,
        variables: _project._variables,
        input: input,
      );

  /// Runs [hook], one of the two that judge nothing, with [input]: it
  /// ends with 0 and prints nothing at all.
  Future<void> _runSilently(ClaudeCodeHook hook, String input) async {
    final run = await _run(_project.hookCommandOf(hook), input);
    if (run.exitCode != 0 || run.out.isNotEmpty || run.err.isNotEmpty) {
      fail(
        'The hook ${hook.moment} ended with ${run.exitCode} and wrote:\n'
        '${run.out}\n${run.err}',
      );
    }
  }

  /// The session starts: the hook at session start runs. [source] is how
  /// it started, as Claude Code names it: `startup` for a new session.
  Future<void> start({String source = 'startup'}) => _runSilently(
    ClaudeCodeHook.sessionStart,
    _input('SessionStart', {'source': source, 'model': 'a-model'}),
  );

  /// The agent writes [content] to the file at [path] with its tool
  /// `Write`, and the hook after an edit runs. [path] is relative to the
  /// project root, with forward slashes.
  Future<void> write(String path, String content) async {
    final file = p.joinAll([_project.root, ...p.posix.split(path)]);
    final existedBefore = File(file).existsSync();
    writeFile(_project.root, path, content);
    await _afterTool(
      'Write',
      {'file_path': file, 'content': content},
      {'filePath': file, 'type': existedBefore ? 'update' : 'create'},
    );
  }

  /// The agent replaces [replace], which the file at [path] holds once,
  /// with [by], with its tool `Edit`, and the hook after an edit runs.
  Future<void> edit(
    String path, {
    required String replace,
    required String by,
  }) async {
    final file = p.joinAll([_project.root, ...p.posix.split(path)]);
    final before = File(file).readAsStringSync();
    if (replace.allMatches(before).length != 1) {
      fail('$path does not hold `$replace` once:\n$before');
    }
    File(file).writeAsStringSync(before.replaceFirst(replace, by));
    await _afterTool(
      'Edit',
      {
        'file_path': file,
        'old_string': replace,
        'new_string': by,
        'replace_all': false,
      },
      {
        'filePath': file,
        'oldString': replace,
        'newString': by,
        'replaceAll': false,
      },
    );
  }

  Future<void> _afterTool(
    String tool,
    Map<String, Object?> toolInput,
    Map<String, Object?> toolResponse,
  ) => _runSilently(
    ClaudeCodeHook.afterEdit,
    _input('PostToolUse', {
      'tool_name': tool,
      'tool_input': toolInput,
      'tool_response': toolResponse,
      'tool_use_id': 'toolu_01ABC123',
      'duration_ms': 12,
    }),
  );

  /// The turn ends: the turn-end hook runs, and its answer is read. The
  /// time it took is printed.
  ///
  /// With [alreadyContinuing] the hook input says that the agent is going
  /// on because of an earlier block. With [throughTheDartTool] the hook is
  /// started in the form for a machine whose PATH lacks the directory of
  /// activated programs: `dart pub global run assay_cli:assay` in the
  /// place of `assay`. With [input] the hook is given that text in the
  /// place of the hook input of the turn end.
  Future<TurnEndAnswer> turnEnd({
    bool alreadyContinuing = false,
    bool throughTheDartTool = false,
    String? input,
  }) async {
    _project._refuseAShippedPreset();
    const hook = ClaudeCodeHook.turnEnd;
    final wired = _project.hookCommandOf(hook);
    final command = throughTheDartTool
        ? wired.replaceFirst('assay ${hook.arguments}', hook.fallbackCommand)
        : wired;
    if (throughTheDartTool && !command.endsWith(' ${hook.fallbackCommand}')) {
      fail('The turn-end hook is wired as `$wired`.');
    }
    final watch = Stopwatch()..start();
    final run = await _run(
      command,
      input ??
          _input('Stop', {
            'stop_hook_active': alreadyContinuing,
            'last_assistant_message': 'I have completed the refactoring.',
            'background_tasks': <Object?>[],
            'session_crons': <Object?>[],
          }),
    );
    watch.stop();
    final answer = TurnEndAnswer._read(
      run,
      took: watch.elapsed,
      project: _project,
    );
    _project.turnEndTimes.add(watch.elapsed);
    _turnEnds++;
    // The test run shows these lines: the times are what they are for.
    // ignore: avoid_print
    print(
      'turn end $_turnEnds of the session $id'
      '${_project.repository == null ? '' : ', in a repository'}'
      '${throughTheDartTool ? ', through dart pub global run' : ''}: '
      '${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} s, $answer',
    );
    return answer;
  }
}
