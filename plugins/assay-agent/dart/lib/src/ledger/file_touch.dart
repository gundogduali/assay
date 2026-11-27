/// One touch of a file by an AI coding agent, as the hook after an edit
/// learns of it: in which session, which file, and what was done to it.
///
/// It is the agent plugin's own form, the same for every agent. An agent
/// adapter makes it of what its agent's hook hands over, and the session
/// ledger records it. It does not change.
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
  String toString() => 'FileTouch($session, $file, $change)';
}

/// What an agent did to a file in one touch. It does not change.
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
  String toString() =>
      'FileWritten(${existedBefore ? 'over a file' : 'a new file'})';
}

/// The agent applied a patch to a file that existed: it replaced texts in
/// several places of it at once, and may have moved it to the path it is
/// touched at. With the texts the content before the patch, which a moved
/// file held at its old path, can be recovered from the file as it is
/// afterwards, by undoing the replacements from the last to the first,
/// where the text each put in stands in one place.
final class PatchApplied extends FileChange {
  /// Creates the patch that made [replacements], in the order in which
  /// they stand in the file.
  PatchApplied(List<TextReplaced> replacements)
    : replacements = List.unmodifiable(replacements);

  /// The replacements of the patch, each the text that stood in a place of
  /// the file and the text that stands there now, in the order of their
  /// places in the file.
  final List<TextReplaced> replacements;

  @override
  String toString() => 'PatchApplied(${replacements.length} replacements)';
}

/// The agent removed a file that existed. What it held is not carried: a
/// file that is removed holds nothing the gate judges, and assay finds it
/// removed.
final class FileRemoved extends FileChange {
  /// Creates the removal of a file.
  const FileRemoved();

  @override
  String toString() => 'FileRemoved()';
}
