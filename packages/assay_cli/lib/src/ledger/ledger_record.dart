import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/changes/git_changed_files.dart';
import 'package:assay_cli/src/changes/placed_suppression.dart';
import 'package:assay_cli/src/ledger/configuration_mark.dart';
import 'package:assay_cli/src/ledger/file_touch.dart';
import 'package:assay_cli/src/ledger/session_ledger.dart';
import 'package:assay_cli/src/session/session_observation.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:path/path.dart' as p;

/// Records [touch], a touch of a file by an agent, in the session ledger
/// of the project at the directory [projectRoot]. It is what the hook after
/// an edit does, and it is called once the file holds the change.
///
/// The session is observed first, as by every command that sees a session:
/// the first call for a session takes its marks, and in a repository its
/// session base. Then the first touch of a file is recorded with its path,
/// the time, whether the file existed before, and the suppressions it held
/// before: those of the content before an edit, which is recovered from
/// the file and the two texts of the edit, and none for a new file. Where
/// the earlier content cannot be recovered, the record says before-state
/// unknown. A later touch of the same file writes nothing, and neither
/// does the touch of a file outside the project.
///
/// Nothing is analysed: a Dart file is read for its suppression comments
/// at most, and the options files are read for the configuration mark, by
/// [configurationMark], when this call is the one that first observes the
/// session. [now] gives the time, which is the clock's unless given, [git]
/// is how git is run, and [onUnreadableBaseline] is told why when this call
/// takes the baseline mark and the baseline file cannot be read.
///
/// Throws a [SessionStoreException] when the state of the session cannot
/// be read; it is then left as it is.
void recordFileTouch({
  required String projectRoot,
  required FileTouch touch,
  required ConfigurationMark Function() configurationMark,
  DateTime Function() now = DateTime.now,
  GitProgram git = const GitProgram(),
  void Function(BaselineException failure)? onUnreadableBaseline,
}) {
  observeSession(
    projectRoot: projectRoot,
    session: touch.session,
    by: SessionObserver.afterEdit,
    configurationMark: configurationMark,
    now: now,
    git: git,
    onUnreadableBaseline: onUnreadableBaseline,
  );
  final root = _behindLinks(projectRoot);
  final file = _behindLinksAbove(p.normalize(p.join(root, touch.file)));
  if (!p.isWithin(root, file)) return;
  final path = p.posix.joinAll(p.split(p.relative(file, from: root)));
  SessionStore(projectRoot).update(touch.session, (state) {
    final ledger = SessionLedger.of(state);
    // Only the first touch is recorded, and only it reads the file.
    if (ledger[path] != null) return state;
    final existedBefore = switch (touch.change) {
      FileWritten(:final existedBefore) => existedBefore,
      TextReplaced() => true,
    };
    return ledger
        .touching(
          TouchedFile(
            path: path,
            firstTouched: now(),
            existedBefore: existedBefore,
            suppressionsBefore: !existedBefore || p.extension(path) != '.dart'
                ? const []
                : _suppressionsBefore(touch.change, file),
          ),
        )
        .storedIn(state);
  });
}

/// The suppressions the Dart file at [file] held before [change] was done
/// to it, or `null` when what it held cannot be recovered.
List<PlacedSuppression>? _suppressionsBefore(FileChange change, String file) {
  switch (change) {
    case FileWritten():
      // A full overwrite does not carry what it wrote over.
      return null;
    case TextReplaced():
      final String now;
      try {
        now = utf8.decode(File(file).readAsBytesSync(), allowMalformed: true);
      } on FileSystemException {
        return null;
      }
      final before = _contentBefore(change, now);
      return before == null ? null : placedSuppressionsOf(before);
  }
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
    return p.normalize(p.absolute(directory));
  }
}

/// The file at the absolute path [file], named by the path behind every
/// link that leads to the directory it is in.
String _behindLinksAbove(String file) =>
    p.join(_behindLinks(p.dirname(file)), p.basename(file));
