import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/src/ledger/file_touch.dart';
import 'package:assay_agent/src/ledger/session_ledger.dart';
import 'package:assay_agent/src/paths.dart';
import 'package:assay_agent/src/session/session_observation.dart';
import 'package:assay_agent/src/session/session_store.dart';

/// Records [touch], a touch of a file by an agent, in the session ledger
/// of the project at the directory [projectRoot]. It is what the hook after
/// an edit does, and it is called once the file holds the change.
///
/// The session is observed first, as by every command that sees a session:
/// the first call for a session takes its mark, with [means]. Then the
/// first touch of a file is recorded with its path, the time, and what it
/// was before: that it did not exist; for a Dart file that existed, the
/// text it held before an edit or a patch, which is recovered from the
/// file and the texts the edit or each part of the patch replaced, and
/// which a file the patch moved held at its old path; and for
/// a file that is no Dart source, that what it held is not kept. Where the
/// earlier text cannot be recovered, as of a file that was overwritten or
/// removed, the record says before-state unknown. A later touch of the
/// same file writes nothing, and neither does the touch of a file outside
/// the project.
///
/// Nothing is analysed: a Dart file is read for its earlier text at most.
/// The time of the touch is the one [means] gives.
///
/// Throws a [SessionStoreException] when the state of the session cannot
/// be read, and it is then left as it is; and what [observeSession] throws.
Future<void> recordFileTouch({
  required String projectRoot,
  required FileTouch touch,
  required ObservationMeans means,
}) async {
  await observeSession(
    projectRoot: projectRoot,
    session: touch.session,
    by: SessionObserver.afterEdit,
    means: means,
  );
  final root = _behindLinks(projectRoot);
  final file = _behindLinksAbove(
    absoluteNormal(
      isAbsolutePath(touch.file)
          ? touch.file
          : '$root${Platform.pathSeparator}${touch.file}',
    ),
  );
  final path = relativeWithin(root, file);
  if (path == null) return;
  SessionStore(projectRoot).update(touch.session, (state) {
    final ledger = SessionLedger.of(state);
    // Only the first touch is recorded, and only it reads the file.
    if (ledger[path] != null) return state;
    return ledger
        .touching(
          TouchedFile(
            path: path,
            firstTouched: means.now(),
            before: _before(
              touch.change,
              file,
              isDart: extensionOf(path) == '.dart',
            ),
          ),
        )
        .storedIn(state);
  });
}

/// What the file at [file] was before [change] was done to it: a Dart
/// file, where [isDart] says so, by its text where that can be recovered.
LedgerBefore _before(FileChange change, String file, {required bool isDart}) {
  switch (change) {
    case FileWritten(existedBefore: false):
      return const NoBeforeState();
    case _ when !isDart:
      return const BeforeNotKept();
    case FileWritten() || FileRemoved():
      // A full overwrite does not carry what it wrote over, and a removal
      // not what it removed.
      return const UnknownBeforeState();
    case TextReplaced():
      return _textBefore([change], file);
    case PatchApplied(:final replacements):
      return _textBefore(replacements, file);
  }
}

/// What the Dart file at [file] held before [replacements] were made in
/// it, in the order of their places in the file: its text, where it can
/// be recovered from what the file holds now, and else unknown.
LedgerBefore _textBefore(List<TextReplaced> replacements, String file) {
  final String now;
  try {
    now = utf8.decode(File(file).readAsBytesSync(), allowMalformed: true);
  } on FileSystemException {
    return const UnknownBeforeState();
  }
  var before = now;
  // The last is undone first: with the later ones undone, the text is the
  // one the file held right after a replacement was made.
  for (final replacement in replacements.reversed) {
    final undone = _contentBefore(replacement, before);
    if (undone == null) return const UnknownBeforeState();
    before = undone;
  }
  return BeforeText(before);
}

/// What a file held before [edit], recovered from [now], what it holds
/// after it; or `null` when that cannot be told.
///
/// It can be told when the text the edit put in stands in the file in
/// exactly one place: that is the place of the edit. An edit that put
/// nothing in leaves no trace of its place, and of several places that
/// hold the text any could have held it before.
String? _contentBefore(TextReplaced edit, String now) {
  if (edit.after.isEmpty) return null;
  final place = now.indexOf(edit.after);
  if (place < 0 || now.indexOf(edit.after, place + 1) >= 0) return null;
  return now.replaceRange(place, place + edit.after.length, edit.before);
}

/// The directory [directory] by the path behind every link that leads to
/// it, or as it is named where there is no such directory.
String _behindLinks(String directory) {
  try {
    return Directory(directory).resolveSymbolicLinksSync();
  } on FileSystemException {
    return absoluteNormal(directory);
  }
}

/// The file at the absolute path [file], named by the path behind every
/// link that leads to the directory it is in.
String _behindLinksAbove(String file) =>
    '${_behindLinks(parentOf(file))}${Platform.pathSeparator}'
    '${baseName(file)}';
