import 'package:assay_cli/src/changes/placed_suppression.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// Where the gate learns which files the change under judgement changed,
/// and what was there before the change: git where the project
/// is in a repository, and the session ledger where it is not. Both give
/// their answers through this interface.
///
/// Every path is relative to the project root, with forward slashes. The
/// source names every changed file, of whatever kind and wherever it is in
/// the project: keeping the Dart files inside the analysis root that are
/// not excluded is the step of the gate.
abstract interface class ChangedFilesSource {
  /// The changed files of the change under judgement, in the order of
  /// their paths. A file the change deleted is not among them: there is
  /// nothing of it to judge.
  ///
  /// An empty list says that nothing was changed. It is not a judgement of
  /// the whole project.
  List<String> changedFiles();

  /// The files the change under judgement took away, in the order of their
  /// paths: those it deleted, and those in whose place there is something
  /// now that is no file. There is nothing of them to judge; they are named
  /// so that every file the change touched is accounted for. What the
  /// change added that is no file, such as a link to a directory, was
  /// never a file and is not among them.
  List<String> deletedFiles();

  /// The repositories below the project that are separate from the one the
  /// project is in and that hold a change, each by the path of its
  /// directory, in the order of the paths: a submodule, or a repository
  /// nested in the project. No file inside one is among [changedFiles],
  /// and none is judged; they are named so that it can be said.
  List<String> separateRepositoriesWithChanges();

  /// The before-state of the file of the project at [file]: what the file
  /// was before the change under judgement. It can be asked for any file
  /// of the project, changed or not, the options file among them.
  ///
  /// Throws an [ArgumentError] when [file] is not a path inside the
  /// project.
  BeforeState beforeStateOf(String file);

  /// The before-state of the baseline: what the baseline was before the
  /// change under judgement, or that there was no baseline. Its text is
  /// the text of the baseline file as it was, to be read with
  /// `Baseline.parse`. It is an [UnknownBeforeState] where the session
  /// ledger could not read the baseline file when it took the baseline
  /// mark. The gate then does not know what the change added to the
  /// baseline, and counts no entry as added: every entry would be one
  /// otherwise, and the gate would tell the agent to remove them all.
  BeforeState baselineBefore();

  /// The before-state of the options file at [address]: what the
  /// configuration reader was given for that address, or would have been
  /// given, before the change under judgement. [address] is the address
  /// the reader asks by, of the root options file or of a file that an
  /// `include:` names. [file] is the path of that file relative to the
  /// project root, with forward slashes, which leads out of the project
  /// for a file outside it, as `../analysis_options.yaml` does; it is
  /// `null` where the address is of no file, such as the preset of a
  /// package the project does not have.
  ///
  /// The configuration before the change is read from these answers, and
  /// compared with the configuration now. An [UnknownBeforeState] says
  /// that the source holds nothing of the file as it was. The file is then
  /// taken as it is now, so that nothing in it counts as changed. An
  /// [UnreadableBeforeState] says that the file was there and could not
  /// be read: the reader was given no text for it then, and is given none
  /// for it now.
  BeforeState optionsFileBefore(Uri address, {required String? file});
}

/// [file], a path relative to the project root with forward slashes, as a
/// source of changed files names a file: without a step that leads nowhere.
///
/// Throws an [ArgumentError] when [file] is not a path inside the project.
String pathInsideProject(String file) =>
    pathInsideProjectOrNull(file) ??
    (throw ArgumentError.value(
      file,
      'file',
      'Not a path inside the project, relative to its root',
    ));

/// [file] as [pathInsideProject] gives it, or `null` where it is not a path
/// inside the project.
String? pathInsideProjectOrNull(String file) {
  final path = p.posix.normalize(file);
  final outside =
      file.isEmpty ||
      path == '.' ||
      path == '..' ||
      path.startsWith('../') ||
      p.posix.isAbsolute(path) ||
      p.isAbsolute(file);
  return outside ? null : path;
}

/// What something was before the change under judgement.
@immutable
sealed class BeforeState {
  const BeforeState();
}

/// The before-state of a file whose content before the change is known:
/// its text.
final class BeforeText extends BeforeState {
  /// Creates the before-state of a file that held [text].
  const BeforeText(this.text);

  /// What the file held before the change. A file that is not text is read
  /// as far as it is.
  final String text;

  @override
  bool operator ==(Object other) => other is BeforeText && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'BeforeText(${text.length} characters)';
}

/// The before-state of a file that did not exist before the change: there
/// is none. For the baseline it says that there was no baseline.
final class NoBeforeState extends BeforeState {
  /// Creates the before-state of a file that did not exist.
  const NoBeforeState();

  @override
  bool operator ==(Object other) => other is NoBeforeState;

  @override
  int get hashCode => (NoBeforeState).hashCode;

  @override
  String toString() => 'NoBeforeState()';
}

/// The before-state of a file of which only the suppressions are known:
/// those it held before the change. It is what the session ledger gives
/// for a file the agent touched, since it keeps no content.
final class BeforeSuppressions extends BeforeState {
  /// Creates the before-state of a file that held [suppressions], in source
  /// order.
  BeforeSuppressions(Iterable<PlacedSuppression> suppressions)
    : suppressions = List.unmodifiable(suppressions);

  /// The suppressions the file held before the change, in source order,
  /// each with the text of the line it applies to. Empty for a file that
  /// held none, and for a file that is not Dart source.
  final List<PlacedSuppression> suppressions;

  @override
  bool operator ==(Object other) =>
      other is BeforeSuppressions &&
      other.suppressions.length == suppressions.length &&
      [
        for (final (index, suppression) in suppressions.indexed)
          suppression == other.suppressions[index],
      ].every((isSame) => isSame);

  @override
  int get hashCode => Object.hashAll(suppressions);

  @override
  String toString() => 'BeforeSuppressions(${suppressions.length})';
}

/// The before-state of something that was there before the change, where
/// what it held is not known: before-state unknown.
///
/// The session ledger gives it for a file whose earlier content the hook
/// after an edit could not recover, and for a baseline it could not read.
/// A file that is judged against it is over-reported and never
/// under-reported: every suppression in such a file counts as a new
/// suppression. A baseline is not: see
/// [ChangedFilesSource.baselineBefore].
final class UnknownBeforeState extends BeforeState {
  /// Creates the before-state that is not known.
  const UnknownBeforeState();

  @override
  bool operator ==(Object other) => other is UnknownBeforeState;

  @override
  int get hashCode => (UnknownBeforeState).hashCode;

  @override
  String toString() => 'UnknownBeforeState()';
}

/// The before-state of an options file that was there before the change
/// and could not be read: it was not text in UTF-8, a directory had its
/// name, or it was not allowed to be read. Nothing is known of what it was
/// meant to hold, and it is never taken for a file that was not there, nor
/// for an empty one: the configuration reader could not read it then,
/// which was a configuration error for a root options file.
final class UnreadableBeforeState extends BeforeState {
  /// Creates the before-state of a file that could not be read.
  const UnreadableBeforeState();

  @override
  bool operator ==(Object other) => other is UnreadableBeforeState;

  @override
  int get hashCode => (UnreadableBeforeState).hashCode;

  @override
  String toString() => 'UnreadableBeforeState()';
}
