import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/failure_text.dart';

/// Git, run in one directory, whatever repository the environment names
/// and however it says that paths are to be read.
final class Git {
  /// Creates the git that [program] runs, in the directory [_directory].
  Git(GitProgram program, this._directory)
    : _executable = program.executable,
      _environment = {
        for (final MapEntry(:key, :value)
            in (program.environment ?? Platform.environment).entries)
          if (!_namesTheRepository.contains(key.toUpperCase()) &&
              !_changesHowPathsAreRead.contains(key.toUpperCase()))
            key: value,
      };

  Git._(this._executable, this._directory, this._environment);

  /// The same git, run in [directory].
  Git inDirectory(String directory) =>
      Git._(_executable, directory, _environment);

  /// The variables of the environment that tell git which repository it
  /// works on, and where in it. Git sets them for a program that it starts
  /// itself, such as a git hook.
  static const _namesTheRepository = {
    'GIT_DIR',
    'GIT_WORK_TREE',
    'GIT_IMPLICIT_WORK_TREE',
    'GIT_INDEX_FILE',
    'GIT_OBJECT_DIRECTORY',
    'GIT_ALTERNATE_OBJECT_DIRECTORIES',
    'GIT_COMMON_DIR',
    'GIT_PREFIX',
  };

  /// The variables of the environment that change how git reads a path it
  /// is given: as it is, or as a pattern. Each call says itself how its
  /// paths are meant.
  static const _changesHowPathsAreRead = {
    'GIT_LITERAL_PATHSPECS',
    'GIT_GLOB_PATHSPECS',
    'GIT_NOGLOB_PATHSPECS',
    'GIT_ICASE_PATHSPECS',
  };

  final String _executable;
  final String _directory;
  final Map<String, String> _environment;

  /// The directory git runs in.
  String get directory => _directory;

  /// What git wrote when run with [arguments]: the texts that each end
  /// with a zero byte.
  ///
  /// Throws a [GitFailure] when git does not do it.
  List<String> records(List<String> arguments) =>
      text(arguments).split('\x00')..removeLast();

  /// What git wrote when run with [arguments], line by line.
  ///
  /// Throws a [GitFailure] when git does not do it.
  List<String> lines(List<String> arguments) =>
      const LineSplitter().convert(text(arguments));

  /// What git wrote when run with [arguments], line by line, or `null`
  /// when git cannot be run or does not do it.
  List<String>? linesIfDone(List<String> arguments) {
    final run = _run(arguments);
    return run == null || run.exitCode != 0
        ? null
        : const LineSplitter().convert(_decoded(run.stdout));
  }

  /// What git wrote when run with [arguments].
  ///
  /// Throws a [GitFailure] when git does not do it.
  String text(List<String> arguments) => _decoded(_written(arguments));

  /// The bytes git wrote when run with [arguments], as they are: what
  /// several files hold one after another, to be split by their sizes.
  ///
  /// Throws a [GitFailure] when git does not do it.
  List<int> bytes(List<String> arguments) => _written(arguments);

  /// What git wrote when run with [arguments], or `null` when that is not
  /// text in UTF-8: what a file holds that is read as text or not at all.
  ///
  /// Throws a [GitFailure] when git does not do it.
  String? textInUtf8(List<String> arguments) {
    try {
      return utf8.decode(_written(arguments));
    } on FormatException {
      return null;
    }
  }

  /// The bytes git wrote when run with [arguments].
  ///
  /// Throws a [GitFailure] when git does not do it.
  List<int> _written(List<String> arguments) {
    final run = _run(arguments);
    if (run != null && run.exitCode == 0) {
      return switch (run.stdout) {
        final List<int> bytes => bytes,
        _ => const [],
      };
    }
    final why = run == null
        ? 'it could not be started'
        : 'it ended with the exit code ${run.exitCode}'
              '${_said(_decoded(run.stderr))}';
    throw GitFailure(
      'The changed files cannot be read from git: '
      '`$_executable ${arguments.join(' ')}` in `$_directory` did not run '
      'as expected, $why.',
    );
  }

  /// Runs git with [arguments], or returns `null` when it cannot be
  /// started.
  ProcessResult? _run(List<String> arguments) {
    try {
      return Process.runSync(
        _executable,
        arguments,
        workingDirectory: _directory,
        environment: _environment,
        includeParentEnvironment: false,
        stdoutEncoding: null,
        stderrEncoding: null,
      );
    } on ProcessException {
      return null;
    }
  }

  /// The text of [bytes], which a program wrote. A file name or a file
  /// that is not text is read as far as it is.
  static String _decoded(Object? bytes) => switch (bytes) {
    final List<int> bytes => utf8.decode(bytes, allowMalformed: true),
    _ => '',
  };

  /// What git said when it failed, as the end of a sentence: the first
  /// line of [text], or nothing where it said nothing.
  static String _said(String text) {
    final line = firstLineOf(text);
    return line.isEmpty ? '' : ' and said: $line';
  }
}
