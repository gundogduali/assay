import 'dart:io';

import 'package:assay_agent/src/paths.dart';
import 'package:assay_agent/src/session/files_in_use.dart';
import 'package:assay_agent/src/session/hook_log.dart';
import 'package:assay_agent/src/session/project_marker.dart';
import 'package:assay_agent/src/session/session_reports.dart';
import 'package:assay_agent/src/session/session_store.dart';

/// How long what the agent plugin keeps of a session stays after something
/// of it was last written: its state in the per-session store, the lock of
/// that state, its mark and its full reports. A session that nothing was
/// written for in that time is taken to be over.
const sessionRetention = Duration(days: 14);

/// A file as the listing of a directory gives it: its name, and the time
/// it was last modified at.
typedef ListedFile = ({String name, DateTime modified});

/// A directory in which the agent plugin keeps files of sessions, each
/// named with the name that stands for its session.
enum SessionDirectory {
  /// The directory of the per-session store: the state of each session,
  /// its lock, and a state that a write never put in place.
  store(SessionStore.directory, SessionStore.sessionNameIn),

  /// The directory of the mark files: the mark of each session.
  marks(MarkFiles.directory, MarkFiles.sessionNameIn),

  /// The directory of the full reports: one for each scope the gate judged
  /// in a session.
  reports(SessionReports.directory, SessionReports.sessionNameIn);

  const SessionDirectory(this.path, this.sessionNameIn);

  /// The directory, relative to the project root, with forward slashes.
  final String path;

  /// The name that stands for a session in the name of a file in the
  /// directory, or `null` for a file that is no file of a session there.
  final String? Function(String file) sessionNameIn;
}

/// What the agent plugin keeps of one session, by the names of the files.
final class SessionFiles {
  /// Creates the files of the session that [name] stands for: [files] by
  /// the directory they are in.
  SessionFiles({
    required this.name,
    required Map<SessionDirectory, List<String>> files,
  }) : _files = Map.unmodifiable(files);

  /// The name that stands for the session in the name of each of its
  /// files, as [SessionStore.fileNameOf] gives it.
  final String name;

  final Map<SessionDirectory, List<String>> _files;

  /// The names of its files in [directory], in their order. In the
  /// directory of the per-session store they are its state, the lock of
  /// the state, and a state that a write never put in place.
  List<String> inDirectory(SessionDirectory directory) =>
      _files[directory] ?? const [];

  @override
  String toString() => 'SessionFiles($name, $_files)';
}

/// The sessions whose files housekeeping removes, in the order of their
/// names: those that were last written before the moment [overSince],
/// which is the retention before now.
///
/// [listings] holds the listing of each directory the agent plugin keeps
/// files of sessions in; one that is not given holds nothing. A session is
/// as young as the youngest of its files in them all: one whose state is
/// old and whose report is young is kept whole, and so is one of which
/// only the lock was modified, which is what a write with nothing to add
/// leaves. A file of a session without the others, such as a report whose
/// state is gone, is a session of its own here and goes when it is old.
///
/// A file of which the file system does not say when it was last modified
/// has no age, see [saysWhenModified], and its session is not among them:
/// where no time is kept, no session is known to be over.
///
/// The session whose identifier is [current] is never among them, however
/// old its files are. Neither is any file that is none of the plugin's own
/// by its name: it is not removed, and it keeps no session.
List<SessionFiles> sessionsToRemove(
  Map<SessionDirectory, Iterable<ListedFile>> listings, {
  required String current,
  required DateTime overSince,
}) {
  final sessions = <String, _Kept>{};
  for (final MapEntry(key: directory, value: listing) in listings.entries) {
    for (final file in listing) {
      final name = directory.sessionNameIn(file.name);
      if (name == null) continue;
      (sessions[name] ??= _Kept()).add(file, directory);
    }
  }
  sessions.remove(SessionStore.fileNameOf(current));
  final old = [
    for (final session in sessions.entries)
      if (session.value.lastWritten case final last?
          when last.isBefore(overSince) && !session.value.ageIsUnknown)
        session,
  ]..sort((a, b) => a.key.compareTo(b.key));
  return [
    for (final MapEntry(key: name, value: kept) in old)
      SessionFiles(
        name: name,
        files: {
          for (final MapEntry(key: directory, value: files)
              in kept.files.entries)
            directory: files..sort(),
        },
      ),
  ];
}

/// Whether [modified], the time a file system gives for a file, is one: a
/// file system that keeps no such time gives the start of the epoch, which
/// would make every file older than any retention.
bool saysWhenModified(DateTime modified) => modified.millisecondsSinceEpoch > 0;

/// The files of one session as the listings give them, and the time the
/// youngest of them was last modified at.
final class _Kept {
  final files = <SessionDirectory, List<String>>{};

  DateTime? lastWritten;

  /// Whether one of the files has no time it was last modified at.
  bool ageIsUnknown = false;

  void add(ListedFile file, SessionDirectory directory) {
    if (!saysWhenModified(file.modified)) ageIsUnknown = true;
    final last = lastWritten;
    if (last == null || file.modified.isAfter(last)) {
      lastWritten = file.modified;
    }
    (files[directory] ??= []).add(file.name);
  }
}

/// Removes from the project at the directory [projectRoot] what the agent
/// plugin keeps of sessions that are over, and keeps the log of the hooks
/// within its bound. It is what the hook at session start does once it has
/// observed its session, [current].
///
/// A session is over when nothing of it was written for longer than
/// [retention] before [now]: see [sessionsToRemove]. [current] is first
/// marked as written at [now], so that a session which goes on after a
/// long time is not over to the next session that starts beside it.
///
/// Nothing is removed of a session a command writes for at this moment:
/// each is removed while its lock in the per-session store is held, and
/// one whose lock another process holds is passed over. Nothing but the
/// files of those sessions is removed, in the directories the plugin keeps
/// them in, and the names say which they are: no file is read for it. Each
/// directory is listed once and each file asked once for the time it was
/// last modified at, and a second time before it is removed.
///
/// It fails for nothing the file system does: a file that is gone when it
/// is looked at, or that cannot be removed, is passed over, and where a
/// directory cannot be listed nothing is removed. It prints nothing.
void keepHouse({
  required String projectRoot,
  required String current,
  required DateTime now,
  Duration retention = sessionRetention,
}) {
  final sessions = SessionStore(projectRoot);
  final overSince = now.subtract(retention);
  _unlessItFails(() => sessions.touch(current, now));
  final listings = <SessionDirectory, List<ListedFile>>{};
  for (final directory in SessionDirectory.values) {
    final listing = _listing(projectPath(projectRoot, directory.path));
    if (listing != null) listings[directory] = listing;
  }
  if (listings.length == SessionDirectory.values.length) {
    final over = sessionsToRemove(
      listings,
      current: current,
      overSince: overSince,
    );
    for (final session in over) {
      _remove(sessions, session, projectRoot, overSince);
    }
  }
  HookLog(projectRoot).trim();
}

/// Removes the files of [session] in the project at [projectRoot] from
/// [sessions], unless one of them was written since [overSince] or a
/// command writes for it at this moment.
void _remove(
  SessionStore sessions,
  SessionFiles session,
  String projectRoot,
  DateTime overSince,
) {
  // The reports and the mark first, and the state last: what is left of a
  // session that was cut short still names it.
  final files = [
    for (final directory in SessionDirectory.values.reversed)
      for (final file in session.inDirectory(directory))
        projectPath(projectRoot, '${directory.path}/$file'),
  ];
  _unlessItFails(
    () => sessions.removeUnlessWritten(session.name, () {
      // Written since the directories were listed: it is not over.
      if (!files.every((file) => _isStillOld(file, overSince))) {
        return false;
      }
      for (final file in files) {
        if (SessionStore.isLock(baseName(file))) continue;
        _unlessItFails(() => unlessInUse(File(file).deleteSync));
      }
      return true;
    }),
  );
}

/// The files in [directory], each with the time it was last modified at.
/// None where there is no such directory, and `null` where it cannot be
/// listed. What is no file is left out, and so is a file that is gone
/// when it is asked for its time.
List<ListedFile>? _listing(String directory) {
  final List<FileSystemEntity> entries;
  try {
    entries = Directory(directory).listSync(followLinks: false);
  } on PathNotFoundException {
    return const [];
  } on FileSystemException {
    return null;
  }
  return [
    for (final entry in entries.whereType<File>())
      if (FileStat.statSync(entry.path) case FileStat(
        type: FileSystemEntityType.file,
        :final modified,
      ))
        (name: baseName(entry.path), modified: modified),
  ];
}

/// Whether the file at [path] is gone, or was last modified before
/// [overSince].
bool _isStillOld(String path, DateTime overSince) {
  final stat = FileStat.statSync(path);
  return stat.type == FileSystemEntityType.notFound ||
      (saysWhenModified(stat.modified) && stat.modified.isBefore(overSince));
}

/// Does [action], and passes over what the file system refuses of it.
void _unlessItFails(void Function() action) {
  try {
    action();
  } on FileSystemException {
    return;
  }
}
