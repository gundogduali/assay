import 'package:assay_cli/src/changes/git.dart';
import 'package:assay_cli/src/mark/ignored_files.dart';
import 'package:assay_cli/src/mark/ignored_shipped_files.dart';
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

/// The ignores of a project that stand since a mark was taken: what tells
/// a Dart file that was hidden from git during the change from one that
/// the project keeps out of git, such as build output and
/// generated code; and which shipped files that git ignores the change
/// wrote.
@immutable
final class StandingIgnores {
  /// Creates the standing ignores of a mark whose ignored files are
  /// [then], in a project of which [isSource] says which files are its
  /// source, and whose ignored shipped files are those of [shipped].
  const StandingIgnores(this.then, {required this.isSource, this.shipped});

  /// The Dart files git ignored when the mark was taken.
  final IgnoredFiles then;

  /// The shipped files git ignored when the mark was taken, with what
  /// gives the shipped files now; `null` where the mark holds none.
  final ShippedIgnores? shipped;

  /// Whether the file at a path relative to the project root, with forward
  /// slashes, is source of the project: one that assay's engine judges
  /// where it is a Dart file. A file that is none is no changed file the
  /// gate would judge, and is not looked for among the ignored files.
  final bool Function(String file) isSource;

  /// The Dart files that an ignore file hides from [git] now and that
  /// were not ignored when the mark was taken: changed files, although git
  /// does not name them.
  ///
  /// Throws a `GitFailure` when git does not say.
  List<String> hiddenNow(Git git) => [
    for (final file in ignoredDartFilesOf(git))
      // Most ignored files were ignored then, which is quick to see.
      if (!then.files.contains(file) && isSource(file)) file,
  ];

  /// The files that changed since the mark was taken although git does not
  /// name them: the [hiddenNow] Dart files, and the shipped files git
  /// ignores whose text differs from the mark's (see [ShippedIgnores]).
  ///
  /// Throws a `GitFailure` when git does not say.
  List<String> changedNow(Git git) => [
    ...hiddenNow(git),
    ...?shipped?.changedIn(git),
  ];
}

/// The shipped files that git ignored when a mark was taken, and what
/// gives the shipped files now: what tells a shipped file that the change
/// wrote, which git does not name, from one it left as it was.
@immutable
final class ShippedIgnores {
  /// Creates the shipped ignores of a mark whose ignored shipped files are
  /// [then], in a project whose shipped files [now] gives, each by its
  /// path relative to the project root with forward slashes.
  const ShippedIgnores(this.then, {required this.now});

  /// The ignored shipped files of the mark.
  final IgnoredShippedFiles then;

  /// Gives the shipped files whose text the check of the shipped files
  /// reads, as they are now.
  final List<String> Function() now;

  /// The shipped files that git ignores now, below the directory [git]
  /// runs in, and whose digest is not the one of the mark: those the
  /// change wrote or created.
  ///
  /// Throws a `GitFailure` when git does not say.
  List<String> changedIn(Git git) =>
      IgnoredShippedFiles.among(now(), git).changedSince(then);
}
