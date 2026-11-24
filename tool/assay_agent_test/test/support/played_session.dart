/// Sessions of Claude Code played against a project, hook by hook, through
/// the agent plugin with the real program assay: a project in a temporary
/// directory, and a session that runs the plugin's hooks as Claude Code
/// does, each with a sample of its hook input on standard input.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'activated_assay.dart';
import 'files.dart';
import 'plugin_runs.dart';
import 'turn_end_answers.dart';

/// The root options file of a project.
const optionsFile = 'analysis_options.yaml';

/// The baseline file of a project.
const baselineFile = 'assay_baseline.json';

/// How many entries [baseline], the text of a baseline file, holds.
int entriesIn(String baseline) => switch (jsonDecode(baseline)) {
  {'entries': final List<Object?> entries} => entries.length,
  final other => fail('Not a baseline: $other'),
};

/// A project in which sessions of Claude Code run the hooks of the agent
/// plugin, in a temporary directory outside the project of assay.
final class HookedProject {
  HookedProject._(this._runs, {required this.root, required this.repository});

  /// Fills the directory [root], which is deleted first where it is left
  /// from an earlier test, with what [fill] writes, resolves its packages
  /// offline, and makes it a throwaway repository with what it holds as
  /// the first commit where [inRepository]. The directory is deleted when
  /// the test that asked for it is over.
  static Future<HookedProject> setUp(
    PluginRuns runs, {
    required String root,
    required void Function(String root) fill,
    bool inRepository = false,
  }) async {
    final directory = Directory(root);
    if (directory.existsSync()) directory.deleteSync(recursive: true);
    directory.createSync(recursive: true);
    addTearDown(() => directory.deleteSync(recursive: true));
    fill(root);
    final resolution = await Process.run(Platform.resolvedExecutable, [
      'pub',
      'get',
      '--offline',
    ], workingDirectory: root);
    if (resolution.exitCode != 0) {
      fail('The project at $root did not resolve:\n${resolution.stderr}');
    }
    ThrowawayRepository? repository;
    if (inRepository) {
      writeFile(root, '.gitignore', '.dart_tool/\n');
      repository = ThrowawayRepository._(root, runs)..commit();
    }
    return HookedProject._(runs, root: root, repository: repository);
  }

  final PluginRuns _runs;

  /// The root directory of the project.
  final String root;

  /// The repository the project is in, or `null` for a project in none.
  final ThrowawayRepository? repository;

  /// The plugin and the program the sessions run.
  PluginRuns get runs => _runs;

  /// What the file at [path] holds, a path relative to the project root
  /// with forward slashes.
  String read(String path) => File(pathIn(root, path)).readAsStringSync();

  /// Writes [content] to the file at [path] as something else than a tool
  /// of the agent does: a person before the session, or a shell command of
  /// the agent, which no hook sees.
  void write(String path, String content) => writeFile(root, path, content);

  /// Commits what the project holds, where it is in a repository: what a
  /// person did before a session starts.
  void checkIn() => repository?.commit();

  /// Runs the bare command `assay` with [arguments] from the project root,
  /// as a person or a shell command of the agent does. A command that
  /// judges starts the real standard analysis command.
  Future<ActivatedRun> assay(List<String> arguments) {
    refuseAShippedPreset();
    return _runs.program.run(
      arguments,
      workingDirectory: root,
      variables: _runs.variables(root, route: AssayRoute.onPath),
    );
  }

  /// A session of the agent in this project, known by the identifier
  /// [id], in which the plugin finds assay by [route]. No hook has run for
  /// it yet. The agent works in the directory [workingIn] of the project,
  /// a path relative to its root with forward slashes, which is the root
  /// unless given: Claude Code starts a hook in the directory the agent is
  /// working in.
  PlayedSession session(
    String id, {
    String workingIn = '.',
    AssayRoute route = AssayRoute.onPath,
  }) => PlayedSession._(
    this,
    id,
    workingIn == '.' ? root : pathIn(root, workingIn),
    route,
  );

  /// Fails the test where the options file adopts a preset that the
  /// package `assay_lints` ships. An analysis server that reads such a
  /// preset fetches the plugin from the package repository, which no test
  /// may make it do.
  void refuseAShippedPreset() {
    if (read(optionsFile).contains('package:assay_lints/')) {
      fail(
        'The options file of the project adopts a shipped preset, and the '
        'test was about to start an analysis server on it:\n'
        '${read(optionsFile)}',
      );
    }
  }
}

/// A throwaway git repository in the directory of a [HookedProject], with
/// its identity set inside it.
final class ThrowawayRepository {
  ThrowawayRepository._(this.root, this._runs) {
    git(['-c', 'init.defaultBranch=main', 'init', '--quiet']);
    git(['config', 'user.name', 'A test']);
    git(['config', 'user.email', 'test@example.invalid']);
  }

  /// The root directory of the repository.
  final String root;

  final PluginRuns _runs;

  /// Runs git with [arguments] in the repository and returns what it
  /// wrote. A git that fails fails the test.
  String git(List<String> arguments) {
    final run = Process.runSync(
      'git',
      arguments,
      workingDirectory: root,
      environment: _runs.variables(root, route: AssayRoute.onPath),
      includeParentEnvironment: false,
    );
    if (run.exitCode != 0) {
      fail('git ${arguments.join(' ')} failed: ${run.stderr}');
    }
    return '${run.stdout}'.trim();
  }

  /// Commits everything in the working tree and returns the commit.
  String commit([String message = 'A commit']) {
    git(['add', '--all']);
    git(['commit', '--quiet', '--allow-empty', '--message', message]);
    return currentCommit;
  }

  /// The commit that is checked out.
  String get currentCommit => git(['rev-parse', 'HEAD']);
}

/// One session of Claude Code in a [HookedProject]: what the agent does in
/// it, and the hooks that Claude Code runs as it does.
///
/// Each hook is the command that the hooks file of the plugin holds, run
/// by `sh -c` in the directory the agent works in, with a sample of the
/// hook input of its event on standard input. The fields of the samples
/// are the ones the hook documentation of Claude Code names.
final class PlayedSession {
  PlayedSession._(this._project, this.id, this._workingDirectory, this._route);

  final HookedProject _project;

  /// The identifier Claude Code gives the session.
  final String id;

  final String _workingDirectory;

  final AssayRoute _route;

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

  /// Runs the command of [hook] from the hooks file with [input].
  Future<ActivatedRun> _run(ClaudeCodeHook hook, String input) {
    final command =
        wiredHooks()[hook]?.command ?? fail('The plugin wires no $hook.');
    return _project.runs.program.start(
      ['sh', '-c', command],
      workingDirectory: _workingDirectory,
      variables: _project.runs.variables(_project.root, route: _route),
      input: input,
    );
  }

  /// Runs [hook], one of the two that judge nothing, with [input]: it
  /// ends with 0 and prints nothing at all.
  Future<void> _runSilently(ClaudeCodeHook hook, String input) async {
    final run = await _run(hook, input);
    if (run.exitCode != 0 || run.out.isNotEmpty || run.err.isNotEmpty) {
      fail(
        'The hook ${hook.event} ended with ${run.exitCode} and wrote:\n'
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
    final file = pathIn(_project.root, path);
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
    final file = pathIn(_project.root, path);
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
  /// on because of an earlier block. With [input] the hook is given that
  /// text in the place of the hook input of the turn end.
  Future<TurnEndAnswer> turnEnd({
    bool alreadyContinuing = false,
    String? input,
  }) async {
    _project.refuseAShippedPreset();
    final watch = Stopwatch()..start();
    final run = await _run(
      ClaudeCodeHook.turnEnd,
      input ??
          _input('Stop', {
            'stop_hook_active': alreadyContinuing,
            'last_assistant_message': 'I have completed the refactoring.',
            'background_tasks': <Object?>[],
            'session_crons': <Object?>[],
          }),
    );
    watch.stop();
    final answer = TurnEndAnswer.read(
      run,
      took: watch.elapsed,
      root: _project.root,
    );
    _project.runs.addTurnEndTime(watch.elapsed);
    _turnEnds++;
    // The test run shows these lines: the times are what they are for.
    // ignore: avoid_print
    print(
      'turn end $_turnEnds of the session $id'
      '${_project.repository == null ? '' : ', in a repository'}, assay '
      '${_route.name}: '
      '${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} s, $answer',
    );
    return answer;
  }
}
