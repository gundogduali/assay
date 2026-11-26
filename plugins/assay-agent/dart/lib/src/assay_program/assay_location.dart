import 'dart:io';

import 'package:assay_agent/src/assay_program/command_line.dart';

/// The setting in which a person names the command that runs the program
/// assay, as an agent hands it to the plugin's hooks: the environment
/// variable that holds the whole command line, such as
/// `dart /path/to/assay.dill`, and how the notices to the person name it.
/// The agent adapter of each agent says which it is.
final class AssaySetting {
  /// Creates the setting that the environment variable [variable] holds,
  /// which a notice names as [named] and where the person sets it as
  /// [place].
  const AssaySetting({
    required this.variable,
    required this.named,
    required this.place,
  });

  /// The environment variable in which the agent hands the setting to the
  /// hooks.
  final String variable;

  /// How a notice names the setting, in the middle of a sentence, as "the
  /// setting `assay_command` of the agent plugin".
  final String named;

  /// Where the person sets the command, in the middle of a sentence after
  /// "set the command that runs it in", as "the settings of the agent
  /// plugin".
  final String place;
}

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

/// Finds the program assay, in this order: the command line in [setting],
/// split into words without a shell; then `assay` on `PATH`; then `assay`
/// in the directory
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
AssayLocation findAssay(
  AssaySetting setting, {
  Map<String, String>? environment,
  bool? windows,
  bool Function(String path)? isProgram,
}) {
  final variables = environment ?? Platform.environment;
  final onWindows = windows ?? Platform.isWindows;
  final command = variables[setting.variable]?.trim() ?? '';
  if (command.isNotEmpty) {
    return _fromSetting(command, setting, windows: onWindows);
  }
  return _inPlaces(
    _places(variables, windows: onWindows),
    setting,
    windows: onWindows,
    isProgram: isProgram ?? _isProgram,
  );
}

/// The program assay in the first of [places] that holds it; where none
/// does, the reason names [setting], which is not set.
AssayLocation _inPlaces(
  List<({String directory, String by})> places,
  AssaySetting setting, {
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
  return AssayNotFound(
    'The program assay is not on PATH and not in the directory of the '
    'programs of the pub cache, and ${setting.named} is not set.',
  );
}

/// The program that [command], the command line that [setting] holds,
/// names.
AssayLocation _fromSetting(
  String command,
  AssaySetting setting, {
  required bool windows,
}) {
  try {
    return FoundAssay(
      commandLineWords(command, windows: windows),
      foundBy: setting.named,
    );
  } on FormatException catch (exception) {
    final named = setting.named;
    return AssayNotFound(
      '${named.substring(0, 1).toUpperCase()}${named.substring(1)}, '
      '`$command`, cannot be read as a command line: ${exception.message}.',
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
