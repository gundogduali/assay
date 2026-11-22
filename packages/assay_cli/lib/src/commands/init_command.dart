import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/agent_adapters/claude_code_adapter.dart';
import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/init/claude_code_hooks.dart';
import 'package:assay_cli/src/init/preset_adoption.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:path/path.dart' as p;

/// `init`: sets a project up for assay in one command.
///
/// It writes the `include:` that adopts a preset into the root options file
/// of the project, which it creates where there is none. With `--agent
/// claude-code` it also writes the three hooks that hold Claude Code to the
/// gate into the settings of the project: the settings that are shared with
/// everyone who works on it, or with `--local` the settings of one person.
///
/// It writes into a file only what it can merge into it safely, and leaves
/// a file it cannot merge exactly as it is. It never writes a
/// `plugins.assay` entry, never touches the pubspec, and installs nothing.
/// It prints, file by file, what it changed, what was there already and
/// what it refused, with the reason.
///
/// It exits with 0 when everything it was asked for was written or was
/// there already, and with the code of a configuration or usage error when
/// it refused something. A second run on the same project changes nothing.
final class InitCommand extends AssayCommand {
  /// Creates the command.
  InitCommand(super.environment) {
    argParser
      ..addOption(
        _presetOption,
        help: 'The preset the project adopts.',
        valueHelp: 'preset',
        allowed: [for (final preset in Preset.values) preset.name],
        allowedHelp: {
          Preset.core.name: 'The blocking rules only.',
          Preset.recommended.name: 'Every rule, with moderate limits.',
          Preset.strict.name: 'Every rule, with tight limits.',
        },
        defaultsTo: Preset.recommended.name,
      )
      ..addOption(
        agentOption,
        help:
            'The agent whose hooks are written into the settings of the '
            'project as well: at session start, after each edit, and at turn '
            'end, where the gate runs.',
        valueHelp: 'agent',
        allowed: const [ClaudeCodeAdapter.name],
      )
      ..addFlag(
        _localFlag,
        negatable: false,
        help:
            'With `--$agentOption`: write the hooks into '
            '`${ClaudeCodeSettings.local}`, the settings of one person, and '
            'not into `${ClaudeCodeSettings.shared}`, which is shared with '
            'everyone who works on the project.',
      );
  }

  /// The name of the command.
  static const commandName = 'init';

  static const _presetOption = 'preset';

  static const _localFlag = 'local';

  @override
  String get name => commandName;

  @override
  String get description =>
      'Sets the project up: adopts a preset in the options file, and with '
      '--agent wires the hooks of that agent.';

  @override
  Future<int> run() async {
    final arguments = argResults;
    if (arguments == null) throw StateError('The command has no arguments.');
    if (arguments.rest case [final first, ...]) {
      usageException('`$name` takes no argument, and was given `$first`.');
    }
    final withHooks = arguments.option(agentOption) != null;
    final local = arguments.flag(_localFlag);
    if (local && !withHooks) {
      usageException(
        '`--$_localFlag` says which settings the hooks of an agent are '
        'written into, and belongs to `--$agentOption`.',
      );
    }
    final root = environment.workingDirectory;
    if (!File(p.join(root, 'pubspec.yaml')).existsSync()) {
      usageException(
        'There is no `pubspec.yaml` in this directory. Run '
        '`${runner?.executableName} $name` from the root of the project.',
      );
    }

    final preset = Preset.values.byName(
      arguments.option(_presetOption) ?? Preset.recommended.name,
    );
    final files = [await _adopt(preset), if (withHooks) _wire(local: local)];
    environment.out.writeln(
      [
        style.bold('assay $name'),
        for (final file in files) file.printedIn(this),
        if (withHooks) ?_pathNotice(),
        _summaryOf(files),
      ].join('\n\n'),
    );
    return files.any((file) => file.outcome == _Outcome.refused)
        ? ExitCodes.configurationOrUsageError
        : ExitCodes.pass;
  }

  /// Adopts [preset] in the root options file of the project.
  Future<_FileReport> _adopt(Preset preset) async {
    const name = Project.optionsFileName;
    final address = '${preset.address}';
    final file = _fileAt(name);
    final String? text;
    try {
      text = file.existsSync() ? file.readAsStringSync() : null;
    } on FileSystemException catch (exception) {
      return _FileReport.refused(
        name,
        'it cannot be read: ${fileErrorText(exception)}',
      );
    }
    final adoption = adoptPreset(text, preset);
    final report = switch (adoption) {
      PresetAdoptionRefused(:final reason) => _FileReport.refused(name, reason),
      PresetAlreadyAdopted() => _FileReport(name, _Outcome.unchanged, [
        _Line.same('It includes `$address` already.'),
      ]),
      PresetAdopted(text: final adopted, :final replaced) =>
        _written(file, adopted, name) ??
            _FileReport(
              name,
              text == null ? _Outcome.created : _Outcome.changed,
              [
                if (replaced == null)
                  _Line.added(
                    'Its `include:` names `$address`: the project adopts '
                    'the preset ${preset.name}.',
                  )
                else
                  _Line.added(
                    'Its `include:` names `$address` in the place of '
                    '`${replaced.address}`: the project adopts the preset '
                    '${preset.name}, and no longer ${replaced.name}.',
                  ),
              ],
            ),
    };
    if (report.outcome == _Outcome.refused || await _resolvesPresets()) {
      return report;
    }
    return report.withLine(
      const _Line.notice(
        'The preset cannot be read until the project has the package '
        '`${Preset.package}`. Add it as a development dependency: `dart pub '
        'add dev:${Preset.package}`, or `flutter pub add '
        'dev:${Preset.package}` in a project that uses Flutter.',
      ),
    );
  }

  /// Whether the package that ships the presets is among the packages of
  /// the project.
  Future<bool> _resolvesPresets() async {
    final project = Project(environment.workingDirectory);
    try {
      return project.pathOf(Preset.core.address) != null;
    } finally {
      await project.dispose();
    }
  }

  /// Wires the hooks of Claude Code in the settings of the project: the
  /// settings of one person when [local], and else the shared ones.
  _FileReport _wire({required bool local}) {
    final name = local ? ClaudeCodeSettings.local : ClaudeCodeSettings.shared;
    final other = local ? ClaudeCodeSettings.shared : ClaudeCodeSettings.local;
    final String? text;
    final Set<ClaudeCodeHook> wiredInOther;
    try {
      text = _settingsText(name);
    } on FileSystemException catch (exception) {
      return _FileReport.refused(
        name,
        'it cannot be read: ${fileErrorText(exception)}',
      );
    }
    try {
      final otherText = _settingsText(other);
      wiredInOther = otherText == null || otherText.trim().isEmpty
          ? const {}
          : hooksWiredIn(otherText);
    } on FileSystemException catch (exception) {
      return _FileReport.refused(
        name,
        'whether `$other` wires the hooks already cannot be told: it cannot '
        'be read: ${fileErrorText(exception)}',
      );
    } on UnreadableSettings catch (unreadable) {
      return _FileReport.refused(
        name,
        'whether `$other` wires the hooks already cannot be told: '
        '${unreadable.reason}',
      );
    }

    final HookWiring wiring;
    final Set<ClaudeCodeHook> wiredHere;
    try {
      wiredHere = text == null || text.trim().isEmpty
          ? const {}
          : hooksWiredIn(text);
      wiring = wireHooks(text, wiredElsewhere: wiredInOther);
    } on UnreadableSettings catch (unreadable) {
      return _FileReport.refused(name, unreadable.reason);
    }
    if (wiring case HookWiringRefused(:final reason)) {
      return _FileReport.refused(name, reason);
    }
    final added = wiring is HooksWired
        ? wiring.added
        : const <ClaudeCodeHook>[];
    if (wiring case HooksWired(text: final wired)) {
      final failure = _written(_fileAt(name), wired, name);
      if (failure != null) return failure;
    }
    return _FileReport(
      name,
      wiring is HooksAlreadyWired
          ? _Outcome.unchanged
          : (text == null ? _Outcome.created : _Outcome.changed),
      [
        for (final hook in ClaudeCodeHook.values)
          if (added.contains(hook))
            _Line.added('The hook ${hook.moment}:', code: hook.commandLine)
          else if (wiredHere.contains(hook))
            _Line.same('The hook ${hook.moment} is there already.')
          else
            _Line.same(
              'The hook ${hook.moment} is in `$other` already, and was not '
              'added here.',
            ),
      ],
    );
  }

  /// The text of the settings file at [name], a path relative to the
  /// project root with forward slashes, or `null` when there is none.
  String? _settingsText(String name) {
    final file = _fileAt(name);
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  /// The file at [name], a path relative to the project root with forward
  /// slashes.
  File _fileAt(String name) =>
      File(p.joinAll([environment.workingDirectory, ...p.posix.split(name)]));

  /// Writes [text] to [file], the file of the project named [name], whose
  /// directory is created where there is none. Returns `null`, or the
  /// report of a file that could not be written.
  _FileReport? _written(File file, String text, String name) {
    try {
      file
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(text);
      return null;
    } on FileSystemException catch (exception) {
      return _FileReport.refused(
        name,
        'it cannot be written: ${fileErrorText(exception)}',
      );
    }
  }

  /// What to tell the person when the directory of activated programs is
  /// not on the PATH the command runs with, or `null` when it is, and when
  /// the directory is not known.
  ///
  /// The hooks name the bare command `assay`, which a hook finds through
  /// the PATH. The other form of the commands is printed and never
  /// written: the settings can be shared by everyone who works on the
  /// project, and the PATH is one machine's.
  String? _pathNotice() {
    final variables = environment.variables;
    final cache =
        variables['PUB_CACHE'] ??
        (Platform.isWindows
            ? _below(variables['LOCALAPPDATA'], ['Pub', 'Cache'])
            : _below(variables['HOME'], ['.pub-cache']));
    if (cache == null) return null;
    final bin = p.normalize(p.join(cache, 'bin'));
    final path = variables['PATH'] ?? variables['Path'] ?? '';
    final onPath = path
        .split(Platform.isWindows ? ';' : ':')
        .where((entry) => entry.isNotEmpty)
        .any((entry) => p.equals(p.normalize(entry), bin));
    if (onPath) return null;
    return [
      ...style.wrapped(
        'The directory of activated programs, `$bin`, is not on the PATH '
        'this command runs with, so a hook may not find `assay`. Put the '
        'directory on the PATH that Claude Code is started with, in the '
        'profile of your shell:',
        first: '${style.yellow(style.noticeMark)} ',
        rest: '  ',
      ),
      '    export PATH="\$PATH:$bin"',
      ...style.wrapped(
        'Or write the commands of the hooks on this machine with `dart pub '
        'global run assay_cli:assay` in the place of `assay`, which makes '
        'them:',
        first: '  ',
      ),
      for (final hook in ClaudeCodeHook.values) '    ${hook.fallbackCommand}',
      ...style.wrapped(
        '`$name` writes the bare command only: the shared settings are '
        'those of everyone who works on the project, and the PATH is that '
        'of one machine.',
        first: '  ',
      ),
    ].join('\n');
  }

  static String? _below(String? directory, List<String> parts) =>
      directory == null || directory.isEmpty
      ? null
      : p.joinAll([directory, ...parts]);

  /// The last line: how many files were changed and how many refused.
  String _summaryOf(List<_FileReport> files) {
    int count(bool Function(_Outcome outcome) test) =>
        files.where((file) => test(file.outcome)).length;
    final written = count(
      (outcome) => outcome == _Outcome.created || outcome == _Outcome.changed,
    );
    final refused = count((outcome) => outcome == _Outcome.refused);
    if (refused > 0) {
      return '${style.red(style.failMark)} '
          '${_files(refused)} not changed, see above'
          '${written == 0 ? '' : '; ${_files(written)} changed'}.';
    }
    return written == 0
        ? '${style.green(style.passMark)} Nothing to change.'
        : '${style.green(style.passMark)} ${_files(written)} changed.';
  }

  static String _files(int count) => count == 1 ? '1 file' : '$count files';
}

/// What `init` did with one file.
enum _Outcome {
  created('created'),
  changed('changed'),
  unchanged('no change'),
  refused('not changed');

  const _Outcome(this.label);

  /// The outcome in a word or two, beside the name of the file.
  final String label;
}

/// One thing `init` says of a file.
final class _Line {
  const _Line.added(this.text, {this.code}) : kind = _LineKind.added;

  const _Line.same(this.text) : kind = _LineKind.same, code = null;

  const _Line.notice(this.text) : kind = _LineKind.notice, code = null;

  const _Line.refused(this.text) : kind = _LineKind.refused, code = null;

  final _LineKind kind;

  /// What is said, as a sentence.
  final String text;

  /// A command line that belongs to the sentence, printed below it on a
  /// line of its own, or `null`.
  final String? code;
}

enum _LineKind { added, same, notice, refused }

/// What `init` did with one file, as it prints it: the file, the outcome
/// in a word, and below them every change, everything that was there
/// already, and the reason of a refusal.
final class _FileReport {
  const _FileReport(this.file, this.outcome, this.lines);

  /// The report of a file that was left as it is because [reason] holds.
  /// [reason] is a clause that goes on "it was not changed:".
  _FileReport.refused(String file, String reason)
    : this(file, _Outcome.refused, [
        _Line.refused(
          'Left as it is: ${reason.endsWith('.') ? reason : '$reason.'}',
        ),
      ]);

  /// The file, by its path relative to the project root.
  final String file;

  final _Outcome outcome;

  final List<_Line> lines;

  /// The same report with [line] below its lines.
  _FileReport withLine(_Line line) =>
      _FileReport(file, outcome, [...lines, line]);

  /// The block of the file, in the style of [command].
  String printedIn(AssayCommand command) {
    final style = command.style;
    // Each mark is one character wide, so that the lines below a mark
    // start where its sentence starts, whatever colours the mark.
    String markOf(_LineKind kind) => switch (kind) {
      _LineKind.added => style.green('+'),
      _LineKind.same => style.dim('='),
      _LineKind.notice => style.yellow(style.noticeMark),
      _LineKind.refused => style.red('x'),
    };
    return [
      '${style.bold(file)}  ${style.chip(outcome.label)}',
      for (final line in lines) ...[
        ...style.wrapped(
          line.text,
          first: '  ${markOf(line.kind)} ',
          rest: '    ',
        ),
        if (line.code case final code?) '      $code',
      ],
    ].join('\n');
  }
}
