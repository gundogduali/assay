import 'dart:io';

import 'package:assay_agent/src/assay_program/command_line.dart';

/// The environment variable in which Claude Code hands the plugin's
/// setting `assay_command` to its hooks: the whole command line that runs
/// assay, such as `dart /path/to/assay.dill`.
const assayCommandVariable = 'CLAUDE_PLUGIN_OPTION_ASSAY_COMMAND';

/// Where the program assay was looked for, and what was found.
sealed class AssayLocation {
  const AssayLocation();
}

/// The program assay was found.
final class FoundAssay extends AssayLocation {
  /// Creates the location of the program that [command] runs, found as
  /// [foundBy] says.
  FoundAssay(List<String> command, {required this.foundBy})
    : command = List.unmodifiable(command);

  /// The program and the arguments that come before assay's own, such as
  /// `['/home/someone/.pub-cache/bin/assay']`.
  final List<String> command;

  /// How it was found, in words: the end of a sentence.
  final String foundBy;
}

/// The program assay was not found, or the setting that names it cannot
/// be read.
final class AssayNotFound extends AssayLocation {
  /// Creates the location of a program that was not found, for [reason].
  const AssayNotFound(this.reason);

  /// Why, in a sentence.
  final String reason;
}

/// Finds the program assay, in this order: the command line in the
/// setting `assay_command`, [assayCommandVariable], split into words
/// without a shell; then `assay` on `PATH`; then `assay` in the directory
/// of the programs of the pub cache, `$PUB_CACHE/bin` where `PUB_CACHE` is
/// set and else `~/.pub-cache/bin`, or on Windows
/// `%LOCALAPPDATA%\Pub\Cache\bin`, where `dart pub global activate` puts
/// it. On Windows the program is `assay.exe`, `assay.bat` or `assay.cmd`,
/// as pub writes `assay.bat`.
///
/// [environment] are the environment variables of the plugin, [windows]
/// whether it runs on Windows, and [isProgram] says whether there is a
/// program at a path; all three are the machine's unless given. The
/// command of the setting is taken as it is: whether its program can be
/// started is found when it is started.
AssayLocation findAssay({
  Map<String, String>? environment,
  bool? windows,
  bool Function(String path)? isProgram,
}) {
  final variables = environment ?? Platform.environment;
  final onWindows = windows ?? Platform.isWindows;
  final setting = variables[assayCommandVariable]?.trim() ?? '';
  if (setting.isNotEmpty) return _fromSetting(setting, windows: onWindows);
  return _inPlaces(
    _places(variables, windows: onWindows),
    windows: onWindows,
    isProgram: isProgram ?? _isProgram,
  );
}

/// The program assay in the first of [places] that holds it.
AssayLocation _inPlaces(
  List<({String directory, String by})> places, {
  required bool windows,
  required bool Function(String path) isProgram,
}) {
  final names = windows ? _windowsNames : const ['assay'];
  final separator = windows ? r'\' : '/';
  for (final (:directory, :by) in places) {
    for (final name in names) {
      final path = '$directory$separator$name';
      if (isProgram(path)) return FoundAssay([path], foundBy: by);
    }
  }
  return const AssayNotFound(
    'The program assay is not on PATH and not in the directory of the '
    'programs of the pub cache, and the setting `assay_command` of the '
    'agent plugin is not set.',
  );
}

/// The program that [setting], the setting `assay_command`, names.
AssayLocation _fromSetting(String setting, {required bool windows}) {
  try {
    return FoundAssay(
      commandLineWords(setting, windows: windows),
      foundBy: 'the setting `assay_command`',
    );
  } on FormatException catch (exception) {
    return AssayNotFound(
      'The setting `assay_command` of the agent plugin, `$setting`, cannot '
      'be read as a command line: ${exception.message}.',
    );
  }
}

const _windowsNames = ['assay.exe', 'assay.bat', 'assay.cmd'];

/// The directories that are looked in, in their order, each with how a
/// program found there is found.
List<({String directory, String by})> _places(
  Map<String, String> variables, {
  required bool windows,
}) {
  final path = variables['PATH'] ?? (windows ? variables['Path'] : null);
  final pubCache = _pubCache(variables, windows: windows);
  return [
    for (final directory in (path ?? '').split(windows ? ';' : ':'))
      if (directory.isNotEmpty) (directory: _trimmed(directory), by: 'PATH'),
    if (pubCache != null)
      (
        directory: '${_trimmed(pubCache)}${windows ? r'\bin' : '/bin'}',
        by: 'the pub cache',
      ),
  ];
}

/// The directory of the pub cache: the one `PUB_CACHE` names, and else
/// the one pub uses by default; `null` where nothing says where that is.
String? _pubCache(Map<String, String> variables, {required bool windows}) {
  if (variables['PUB_CACHE'] case final cache? when cache.isNotEmpty) {
    return cache;
  }
  return switch (variables[windows ? 'LOCALAPPDATA' : 'HOME']) {
    final home? when home.isNotEmpty =>
      windows ? '$home\\Pub\\Cache' : '$home/.pub-cache',
    _ => null,
  };
}

/// [directory] without a separator at its end.
String _trimmed(String directory) =>
    directory.length > 1 &&
        (directory.endsWith('/') || directory.endsWith(r'\'))
    ? directory.substring(0, directory.length - 1)
    : directory;

/// Whether there is a file at [path] that can be run: on Windows any file,
/// as its name says that it runs, and elsewhere one that someone may run.
bool _isProgram(String path) {
  final stat = FileStat.statSync(path);
  if (stat.type != FileSystemEntityType.file) return false;
  return Platform.isWindows || stat.mode & _anyoneMayRun != 0;
}

/// The bits of the mode of a file that let its owner, its group or anyone
/// run it.
const _anyoneMayRun = 0x49;
