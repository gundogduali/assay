import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/commands/init_report.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/init/edited_file.dart';
import 'package:assay_cli/src/init/preset_adoption.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';
import 'package:path/path.dart' as p;

/// `init`: sets a project up for assay in one command.
///
/// It writes the `include:` that adopts a preset into the root options file
/// of the project, which it creates where there is none. It writes into the
/// file only what it can merge into it safely, and leaves a file it cannot
/// merge exactly as it is. It never writes a
/// `plugins.assay` entry, never touches the pubspec, and installs nothing.
/// It prints what it changed, what was there already or what it refused,
/// with the reason, and that the judgement of the changes of an AI agent
/// at the end of each of its turns is the agent plugin's, which is
/// installed apart.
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
    argParser.addOption(
      _presetOption,
      help:
          'The preset the project adopts; by default the preset of assay '
          'it includes already, and else recommended.',
      valueHelp: 'preset',
      allowed: [for (final preset in Preset.values) preset.name],
      allowedHelp: {
        Preset.core.name:
            'Blocking rules only: those that do not wait in a later preset.',
        Preset.recommended.name:
            'Every rule but those that wait in strict, with moderate limits.',
        Preset.strict.name: 'Every rule, with tight limits.',
      },
    );
  }

  /// The name of the command.
  static const commandName = 'init';

  static const _presetOption = 'preset';

  @override
  String get name => commandName;

  @override
  String get description =>
      'Sets the project up: adopts a preset in the options file.';

  @override
  Future<int> run() async {
    final arguments = argResults;
    if (arguments == null) throw StateError('The command has no arguments.');
    if (arguments.rest case [final first, ...]) {
      usageException('`$name` takes no argument, and was given `$first`.');
    }
    final root = environment.workingDirectory;
    if (!File(p.join(root, 'pubspec.yaml')).existsSync()) {
      usageException(
        'There is no `pubspec.yaml` in this directory. Run '
        '`$programName $name` from the root of the project.',
      );
    }

    final preset = switch (arguments.option(_presetOption)) {
      final name? => Preset.values.byName(name),
      null => null,
    };
    final files = [await _adopt(preset)];
    _print(files);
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

  /// Prints what was done with each of [files], in a box of the files
  /// below the head, a last box that sums it up, and below it where the
  /// judgement of the changes of an AI agent is found.
  void _print(List<InitFileReport> files) {
    final page = this.page;
    environment.out.write(
      page.drawn([
        ConsoleBox('assay $name', const []),
        ConsoleBox('Files', [
          ConsoleTable(
            const [TableColumn(''), TableColumn('', flexible: true)],
            [
              for (final (index, file) in files.indexed) ...[
                if (index > 0) const GapRow(),
                ...file.rowsIn(style),
              ],
            ],
          ),
        ], right: ConsoleStyle.count(files.length, 'file')),
        _summaryOf(files),
      ], below: page.lines([const Span(agentPluginLine)])),
    );
  }

  /// The line that says where the judgement of the changes of an AI agent
  /// at the end of each of its turns is found: in the agent plugin, which
  /// is installed apart from this program.
  static const agentPluginLine =
      "To judge an AI agent's changes at the end of each turn, install the "
      'agent plugin of assay: it is separate from this program.';

  /// Adopts [asked], the preset that the command was asked for, in the
  /// root options file of the project. Asked for none, it adopts the
  /// preset of assay the file includes already, and else `recommended`: a
  /// preset that a project adopted is not replaced unless asked.
  Future<InitFileReport> _adopt(Preset? asked) async {
    const name = Project.optionsFileName;
    final file = _fileAt(name);
    final String? text;
    try {
      text = file.read();
    } on FileSystemException catch (exception) {
      return InitFileReport.refused(
        name,
        'it cannot be read: ${fileErrorText(exception)}',
      );
    }
    final preset = asked ?? includedPreset(text) ?? Preset.recommended;
    final report = switch (adoptPreset(text, preset)) {
      PresetAdoptionRefused(:final reason) => InitFileReport.refused(
        name,
        reason,
      ),
      PresetAlreadyAdopted() => InitFileReport(name, InitOutcome.unchanged, [
        InitLine.same('It includes `${preset.address}` already.'),
      ]),
      final PresetAdopted adopted =>
        _written(file, adopted.text) ??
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

  /// The file at [name], a path relative to the project root with forward
  /// slashes.
  EditedFile _fileAt(String name) =>
      EditedFile(environment.workingDirectory, name);

  /// Writes [text] to [file], a file of the project. Returns `null`, or
  /// the report of a file that could not be written.
  static InitFileReport? _written(EditedFile file, String text) {
    try {
      file.write(text);
      return null;
    } on FileSystemException catch (exception) {
      return InitFileReport.refused(
        file.name,
        'it cannot be written: ${fileErrorText(exception)}',
      );
    }
  }

  /// The last box: how many files were changed and how many refused, in
  /// its title.
  ConsoleBox _summaryOf(List<InitFileReport> files) {
    int count(bool Function(InitOutcome outcome) test) =>
        files.where((file) => test(file.outcome)).length;
    final written = count(
      (outcome) =>
          outcome == InitOutcome.created || outcome == InitOutcome.changed,
    );
    final refused = count((outcome) => outcome == InitOutcome.refused);
    if (refused > 0) {
      return ConsoleBox(
        '${style.failMark} ${_files(refused)} not changed, see above'
        '${written == 0 ? '' : '; ${_files(written)} changed'}.',
        const [],
        tone: BoxTone.failing,
      );
    }
    return ConsoleBox(
      written == 0
          ? '${style.passMark} Nothing to change.'
          : '${style.passMark} ${_files(written)} changed.',
      const [],
      tone: BoxTone.inOrder,
    );
  }

  static String _files(int count) => count == 1 ? '1 file' : '$count files';
}
