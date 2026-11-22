import 'package:meta/meta.dart';

/// One touch of a file by an AI coding agent, as the hook after an edit
/// learns of it: in which session, which file, and what was done to it.
///
/// It is assay's own form, the same for every agent. An agent adapter makes
/// it of what its agent's hook hands over, and the session ledger records
/// it.
@immutable
final class FileTouch {
  /// Creates the touch of [file] in [session] that did [change].
  const FileTouch({
    required this.session,
    required this.file,
    required this.change,
  });

  /// The identifier the agent gives the session.
  final String session;

  /// The file, as the agent names it: by an absolute path, or by a path
  /// relative to the project root. It is not known yet to be in the project.
  final String file;

  /// What the agent did to the file.
  final FileChange change;

  @override
  bool operator ==(Object other) =>
      other is FileTouch &&
      other.session == session &&
      other.file == file &&
      other.change == change;

  @override
  int get hashCode => Object.hash(session, file, change);

  @override
  String toString() => 'FileTouch($session, $file, $change)';
}

/// What an agent did to a file in one touch.
@immutable
sealed class FileChange {
  const FileChange();
}

/// The agent replaced a text in a file that existed: an edit. With both
/// texts the content before the edit can be recovered from the file as it
/// is afterwards, where the text that was put in stands in one place.
final class TextReplaced extends FileChange {
  /// Creates the edit that put [after] where [before] stood.
  const TextReplaced({required this.before, required this.after});

  /// The text that stood in the file.
  final String before;

  /// The text that stands there now.
  final String after;

  @override
  bool operator ==(Object other) =>
      other is TextReplaced && other.before == before && other.after == after;

  @override
  int get hashCode => Object.hash(before, after);

  @override
  String toString() =>
      'TextReplaced(${before.length} characters with ${after.length})';
}

/// The agent wrote the whole content of a file: a new file, or a full
/// overwrite of one that existed. What the file holds now is in the file,
/// and what an overwritten file held before is not carried.
final class FileWritten extends FileChange {
  /// Creates the write to a file that existed before or did not, as
  /// [existedBefore] says.
  const FileWritten({required this.existedBefore});

  /// Whether there was such a file before the write. Where the agent does
  /// not say, it is `true`: that claims nothing of what the file held.
  final bool existedBefore;

  @override
  bool operator ==(Object other) =>
      other is FileWritten && other.existedBefore == existedBefore;

  @override
  int get hashCode => existedBefore.hashCode;

  @override
  String toString() =>
      'FileWritten(${existedBefore ? 'over a file' : 'a new file'})';
}
