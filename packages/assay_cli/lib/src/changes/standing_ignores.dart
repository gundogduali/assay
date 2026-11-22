import 'package:assay_cli/src/changes/git.dart';
import 'package:assay_cli/src/session/ignored_files.dart';
import 'package:meta/meta.dart';

/// The Dart files that git ignores now below the directory [git] runs in,
/// the root of a project: the untracked files that an ignore file of the
/// repository, of a directory or of the person hides. Each is named by its
/// path relative to that directory, with forward slashes.
///
/// [isSource] says of such a path whether the file is source of the
/// project; a file that is none is left out. Without it every ignored Dart
/// file is among them.
///
/// Throws a `GitFailure` when git does not say.
List<String> ignoredDartFilesOf(
  Git git, {
  bool Function(String file)? isSource,
}) => [
  for (final file in git.records([
    'ls-files',
    '-z',
    '--others',
    '--ignored',
    '--exclude-standard',
    '--',
    ':(glob)**/*.dart',
  ]))
    if (isSource?.call(file) ?? true) file,
];

/// The ignores of a project that stand since a session was first observed:
/// what tells a Dart file that was hidden from git during the session from
/// one that the project keeps out of git, such as build output and
/// generated code.
@immutable
final class StandingIgnores {
  /// Creates the standing ignores of a session whose ignored files are
  /// [then], in a project of which [isSource] says which files are its
  /// source.
  const StandingIgnores(this.then, {required this.isSource});

  /// The Dart files git ignored when the session was first observed.
  final IgnoredFiles then;

  /// Whether the file at a path relative to the project root, with forward
  /// slashes, is source of the project: one that assay's engine judges
  /// where it is a Dart file. A file that is none is no changed file the
  /// gate would judge, and is not looked for among the ignored files.
  final bool Function(String file) isSource;

  /// The Dart files that an ignore file hides from [git] now and that
  /// were not ignored when the session was first observed: changed files,
  /// although git does not name them.
  ///
  /// Throws a `GitFailure` when git does not say.
  List<String> hiddenNow(Git git) => [
    for (final file in ignoredDartFilesOf(git))
      // Most ignored files were ignored then, which is quick to see.
      if (!then.files.contains(file) && isSource(file)) file,
  ];
}
