import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/agent_adapters/claude_code_adapter.dart';
import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/commands/init_report.dart';
import 'package:assay_cli/src/commands/path_notice.dart';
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
/// Where it wrote a file and standard output is closed, so that nobody was
/// told, it names the file on standard error and exits with the code of a
/// program that could not run.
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
    _print(files, withHooks: withHooks);
    return _exitCodeOf(files);
  }

  /// The exit code of a run that did with each file what [files] says and
  /// has printed it.
  ///
  /// A file that was written and could not be reported, because standard
  /// output is closed, is named on standard error, and the run ends as one
  /// that could not run: it never ends as if all were said. What reads the
  /// output of any other run may go without a word.
  Future<int> _exitCodeOf(List<InitFileReport> files) async {
    final written = [
      for (final file in files)
        if (file.outcome == InitOutcome.created ||
            file.outcome == InitOutcome.changed)
          '`${file.file}` was ${file.outcome.label}',
    ];
    if (written.isNotEmpty && !await environment.out.delivered()) {
      environment.err.writeln(
        'assay $name: ${written.join(' and ')}, and that could not be '
        'reported: standard output is closed.',
      );
      return ExitCodes.couldNotRun;
    }
    return files.any((file) => file.outcome == InitOutcome.refused)
        ? ExitCodes.configurationOrUsageError
        : ExitCodes.pass;
  }

  /// Prints what was done with each of [files], and a summary. A run that
  /// wires hooks says as well when a hook may not find the program.
  void _print(List<InitFileReport> files, {required bool withHooks}) =>
      environment.out.writeln(
        [
          style.bold('assay $name'),
          for (final file in files) file.printedIn(this),
          if (withHooks)
            ?pathNotice(environment.variables, style, command: name),
          _summaryOf(files),
        ].join('\n\n'),
      );

  /// Adopts [preset] in the root options file of the project.
  Future<InitFileReport> _adopt(Preset preset) async {
    const name = Project.optionsFileName;
    final file = _fileAt(name);
    final String? text;
    try {
      text = file.existsSync() ? file.readAsStringSync() : null;
    } on FileSystemException catch (exception) {
      return InitFileReport.refused(
        name,
        'it cannot be read: ${fileErrorText(exception)}',
      );
    }
    final report = switch (adoptPreset(text, preset)) {
      PresetAdoptionRefused(:final reason) => InitFileReport.refused(
        name,
        reason,
      ),
      PresetAlreadyAdopted() => InitFileReport(name, InitOutcome.unchanged, [
        InitLine.same('It includes `${preset.address}` already.'),
      ]),
      final PresetAdopted adopted =>
        _written(file, adopted.text, name) ??
            _adopted(adopted, preset, created: text == null),
    };
    if (report.outcome == InitOutcome.refused || await _resolvesPresets()) {
      return report;
    }
    return report.withLine(
      const InitLine.notice(
        'The preset cannot be read until the project has the package '
        '`${Preset.package}`. Add it as a development dependency: `dart pub '
        'add dev:${Preset.package}`, or `flutter pub add '
        'dev:${Preset.package}` in a project that uses Flutter.',
      ),
    );
  }

  /// The report of the root options file after [adopted] was written to
  /// it: the file was [created] with it or changed by it, and now includes
  /// [preset].
  static InitFileReport _adopted(
    PresetAdopted adopted,
    Preset preset, {
    required bool created,
  }) {
    final replaced = adopted.replaced;
    return InitFileReport(
      Project.optionsFileName,
      created ? InitOutcome.created : InitOutcome.changed,
      [
        if (replaced == null)
          InitLine.added(
            'Its `include:` names `${preset.address}`: the project adopts '
            'the preset ${preset.name}.',
          )
        else
          InitLine.added(
            'Its `include:` names `${preset.address}` in the place of '
            '`${replaced.address}`: the project adopts the preset '
            '${preset.name}, and no longer ${replaced.name}.',
          ),
      ],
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
  InitFileReport _wire({required bool local}) {
    final name = local ? ClaudeCodeSettings.local : ClaudeCodeSettings.shared;
    final other = local ? ClaudeCodeSettings.shared : ClaudeCodeSettings.local;
    final String? text;
    try {
      text = _settingsText(name);
    } on FileSystemException catch (exception) {
      return InitFileReport.refused(
        name,
        'it cannot be read: ${fileErrorText(exception)}',
      );
    }
    final HookWiring wiring;
    final Set<ClaudeCodeHook> wiredHere;
    try {
      final wiredInOther = _wiredIn(other);
      wiredHere = _hooksIn(text);
      wiring = wireHooks(text, wiredElsewhere: wiredInOther);
    } on UnreadableSettings catch (unreadable) {
      return InitFileReport.refused(name, unreadable.reason);
    }
    if (wiring case HookWiringRefused(:final reason)) {
      return InitFileReport.refused(name, reason);
    }
    if (wiring case HooksWired(text: final wired)) {
      final failure = _written(_fileAt(name), wired, name);
      if (failure != null) return failure;
    }
    return InitFileReport(
      name,
      _outcomeOf(wiring, created: text == null),
      _hookLines(
        added: wiring is HooksWired ? wiring.added : const [],
        wiredHere: wiredHere,
        other: other,
      ),
    );
  }

  /// What [wiring] did with a settings file, which it [created] when
  /// there was none.
  static InitOutcome _outcomeOf(HookWiring wiring, {required bool created}) {
    if (wiring is HooksAlreadyWired) return InitOutcome.unchanged;
    return created ? InitOutcome.created : InitOutcome.changed;
  }

  /// What is said of each hook in the report of a settings file: it was
  /// [added], it was among [wiredHere] already, or it is in the settings
  /// file [other] and was not added.
  static List<InitLine> _hookLines({
    required List<ClaudeCodeHook> added,
    required Set<ClaudeCodeHook> wiredHere,
    required String other,
  }) => [
    for (final hook in ClaudeCodeHook.values)
      if (added.contains(hook))
        InitLine.added('The hook ${hook.moment}:', code: hook.commandLine)
      else if (wiredHere.contains(hook))
        InitLine.same('The hook ${hook.moment} is there already.')
      else
        InitLine.same(
          'The hook ${hook.moment} is in `$other` already, and was not '
          'added here.',
        ),
  ];

  /// The hooks that the settings file at [other] wires already.
  ///
  /// Throws an [UnreadableSettings] that says why it cannot be told.
  Set<ClaudeCodeHook> _wiredIn(String other) {
    const cannotBeTold = 'wires the hooks already cannot be told';
    try {
      return _hooksIn(_settingsText(other));
    } on FileSystemException catch (exception) {
      throw UnreadableSettings(
        'whether `$other` $cannotBeTold: it cannot be read: '
        '${fileErrorText(exception)}',
      );
    } on UnreadableSettings catch (unreadable) {
      throw UnreadableSettings(
        'whether `$other` $cannotBeTold: ${unreadable.reason}',
      );
    }
  }

  /// The hooks that [text], the text of a settings file, wires: none when
  /// there is no file, and when it holds nothing.
  static Set<ClaudeCodeHook> _hooksIn(String? text) =>
      text == null || text.trim().isEmpty ? const {} : hooksWiredIn(text);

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
  InitFileReport? _written(File file, String text, String name) {
    try {
      file
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(text);
      return null;
    } on FileSystemException catch (exception) {
      return InitFileReport.refused(
        name,
        'it cannot be written: ${fileErrorText(exception)}',
      );
    }
  }

  /// The last line: how many files were changed and how many refused.
  String _summaryOf(List<InitFileReport> files) {
    int count(bool Function(InitOutcome outcome) test) =>
        files.where((file) => test(file.outcome)).length;
    final written = count(
      (outcome) =>
          outcome == InitOutcome.created || outcome == InitOutcome.changed,
    );
    final refused = count((outcome) => outcome == InitOutcome.refused);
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
