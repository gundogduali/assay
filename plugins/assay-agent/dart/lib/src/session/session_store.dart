import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/src/paths.dart';
import 'package:assay_agent/src/session/files_in_use.dart';
import 'package:assay_agent/src/sha256.dart';

/// The one store of what the agent plugin keeps for each session of an AI
/// coding agent, under `.dart_tool/assay_agent/` of the project.
///
/// A session is known by the identifier the agent gives it. What is kept
/// for it is a set of entries, each under a name and each a JSON value: the
/// record of what the gate delivered is one, and whatever else is kept per
/// session is another entry of the same store.
///
/// One file holds the state of one session. A write puts the whole state
/// into a new file and moves that over the old one, so a reader finds the
/// state before the write or the state after it and never a part of either.
/// Each write holds a lock of the operating system from reading the state to
/// replacing it, so of two commands that write at the same time the second
/// builds on what the first wrote, and no write is lost. The lock ends with
/// the process that holds it.
///
/// The lock is a file beside the state, and each write opens it anew, also
/// a write that has nothing to add. The time the lock was last modified at
/// is therefore the time a command last wrote for the session, which tells
/// a session that is worked in from one that is over.
///
/// The lock is taken on a part of the file far behind what the file ever
/// holds, so that the file can be read while the lock is held, also on
/// Windows, where a lock keeps other processes from reading what it
/// covers. Every lock of the file covers that part, so two of them keep
/// each other out as one of the whole file would.
///
/// A read, a write and the opening of a lock that Windows refuses for the
/// moment another process has the file open are tried again: see
/// [unlessInUse].
///
/// The lock keeps other processes out, not other isolates of the same
/// process. Every call is synchronous for that reason: within one isolate
/// nothing runs between the reading and the replacing.
final class SessionStore {
  /// Creates the store of the project at the directory [projectRoot].
  /// Nothing is written before the first [update].
  SessionStore(String projectRoot)
    : _directory = projectPath(projectRoot, directory);

  /// The directory of the store, relative to the project root, with
  /// forward slashes.
  static const directory = '$stateDirectory/sessions';

  /// The name and the version of the form a state is written in.
  static const schema = 'assay_agent.session/1';

  final String _directory;

  /// An identifier that is the name of its file as it is: nothing in it
  /// leads out of the directory, and no two of them differ only in what a
  /// file system may take for the same.
  static final _plainIdentifier = RegExp(r'^[a-z0-9_-]{1,64}$');

  /// A name that stands for a session in the name of a file, as
  /// [fileNameOf] gives it.
  static const fileNamePattern = '(?:s-[a-z0-9_-]{1,64}|h-[0-9a-f]{64})';

  static final _aFileName = RegExp('^$fileNamePattern\$');

  /// The name of a file the store writes: a state, the lock of a state, or
  /// a state that a write has not put in place yet, which is named after
  /// the process that writes it.
  static final _ownFile = RegExp(
    '^($fileNamePattern)\\.json(?:\\.lock|\\.[0-9]+\\.new)?\$',
  );

  static const _encoder = JsonEncoder.withIndent('  ');

  /// What the name of a file that holds a state ends with.
  static const _extension = '.json';

  /// What the name of the lock of a state ends with, after the name of the
  /// state.
  static const _lockExtension = '.lock';

  /// Where the part of a lock's file begins that the lock is taken on: far
  /// behind the one byte that the file holds at most.
  static const int _lockedFrom = 1 << 30;

  /// Where that part ends, the byte at it not included.
  static const int _lockedTo = _lockedFrom + 1;

  /// What is kept for [session]: nothing, for a session that nothing was
  /// written for.
  ///
  /// Throws a [SessionStoreException] when the state cannot be read. It is
  /// never taken for an empty one: that would drop what was kept.
  SessionState read(String session) => _read(session);

  /// Replaces what is kept for [session] with what [change] makes of it,
  /// and returns the new state.
  ///
  /// [change] is given the state as it is in the store at that moment, and
  /// no other command writes for the session before the new state is in
  /// place. When [change] throws, nothing is written; and nothing is
  /// written when it hands back the state it was given, which is how a
  /// command says, with the state before it, that it has nothing to add.
  ///
  /// Throws a [SessionStoreException] when the state cannot be read, and a
  /// [JsonUnsupportedObjectError] when [change] gives an entry that is no
  /// JSON value.
  SessionState update(
    String session,
    SessionState Function(SessionState state) change,
  ) {
    Directory(_directory).createSync(recursive: true);
    final state = _fileOf(session);
    final lock = _lockOf(state);
    try {
      final current = _read(session);
      final next = change(current);
      if (identical(next, current)) return current;
      writeWhole(state, '${_encoder.convert(next._toJson())}\n');
      return next;
    } finally {
      lock.closeSync();
    }
  }

  /// Marks what is kept for [session] as written at [at], and changes
  /// nothing of it. It is how a session that goes on from earlier work
  /// says that it is worked in again, before it has anything to write.
  /// Nothing is marked where nothing is kept for the session.
  ///
  /// Throws a [FileSystemException] when the time cannot be set.
  void touch(String session, DateTime at) {
    final state = _fileOf(session);
    if (state.existsSync()) state.setLastModifiedSync(at);
  }

  /// Hands what is kept of the session that [name] stands for to [remove],
  /// to be removed, unless a command writes for the session at this
  /// moment. [name] is a name as [fileNameOf] gives it.
  ///
  /// [remove] runs while the lock of the session is held, so no command
  /// writes for the session meanwhile. It removes the files of the session
  /// and leaves the lock where it is, or finds that the session is to be
  /// kept after all, and says whether it removed them. The lock is removed
  /// here, after them, and a command that waited for it takes a new one.
  ///
  /// Returns whether the session was removed. It is not when another
  /// process holds its lock, which is not waited for: [remove] is then
  /// not called.
  ///
  /// Throws an [ArgumentError] when [name] is no name that stands for a
  /// session, and a [FileSystemException] when the lock cannot be opened.
  bool removeUnlessWritten(String name, bool Function() remove) {
    if (!isFileName(name)) {
      throw ArgumentError.value(
        name,
        'name',
        'Not a name that stands for a session in the name of a file',
      );
    }
    Directory(_directory).createSync(recursive: true);
    final file = File(
      '$_directory${Platform.pathSeparator}$name$_extension$_lockExtension',
    );
    // Opened as it is: emptying it would mark it as modified, as a write
    // for the session does, and would take from it what says that it was
    // removed.
    final lock = unlessInUse(() => file.openSync(mode: FileMode.append));
    final _Removal removal;
    try {
      removal = _removeUnder(lock, file, remove);
    } finally {
      lock.closeSync();
    }
    if (removal == _Removal.removedButTheLock && Platform.isWindows) {
      // Windows removes no file that is open, so the lock could not go
      // while it was held, and it removes this one now only where no
      // other process has it open. One that has takes it as the lock it
      // is, empty and still in the directory.
      try {
        file.deleteSync();
      } on FileSystemException {
        // The lock stays, as good as a new one.
        return true;
      }
    }
    return removal != _Removal.kept;
  }

  /// Removes the session whose lock [lock], opened from [file], is, with
  /// [remove], once the lock is held: see [removeUnlessWritten].
  static _Removal _removeUnder(
    RandomAccessFile lock,
    File file,
    bool Function() remove,
  ) {
    try {
      lock.lockSync(FileLock.exclusive, _lockedFrom, _lockedTo);
    } on FileSystemException {
      return _Removal.kept;
    }
    // One that holds something was removed with its session already.
    if (lock.lengthSync() != 0 || !remove()) return _Removal.kept;
    try {
      file.deleteSync();
    } on FileSystemException {
      // The lock stays, empty, and is as good as a new one.
      return _Removal.removedButTheLock;
    }
    // A command that opened the lock before it was removed, and waits for
    // it, finds by this that it is no longer the lock of the session.
    lock.writeByteSync(1);
    return _Removal.removed;
  }

  /// The state of every session something is kept for, in the order of
  /// the identifiers of the sessions. There is none in a project nothing
  /// was written in.
  ///
  /// Throws a [SessionStoreException] when one of the states cannot be
  /// read: a session is never left out in silence.
  List<SessionState> sessions() {
    final List<FileSystemEntity> entries;
    try {
      entries = Directory(_directory).listSync(followLinks: false);
    } on PathNotFoundException {
      return const [];
    }
    return [
      for (final file in entries.whereType<File>())
        if (extensionOf(file.path) == _extension) ?_stateIn(file),
    ]..sort((a, b) => a.session.compareTo(b.session));
  }

  SessionState _read(String session) =>
      _stateIn(_fileOf(session), session) ?? SessionState._(session, const {});

  /// The state that [file] holds, or `null` when there is no such file.
  /// [session] is the session the file is read for; without one the file
  /// says itself whose state it holds.
  ///
  /// Throws a [SessionStoreException] when the state cannot be read, and
  /// when it is the state of another session than the one the file is
  /// named after.
  SessionState? _stateIn(File file, [String? session]) {
    final String text;
    try {
      text = unlessInUse(file.readAsStringSync);
    } on PathNotFoundException {
      return null;
    }
    final whose = session == null ? 'a session' : 'the session `$session`';
    Never unreadable(String why) => throw SessionStoreException(
      'The state of $whose in `${file.path}` cannot be read: $why. Remove '
      'the file to start the session anew.',
    );
    final Object? content;
    try {
      content = jsonDecode(text);
    } on FormatException catch (exception) {
      unreadable('it is not JSON (${exception.message})');
    }
    bool isNamedAfter(String stored) =>
        baseName(file.path) == '${fileNameOf(stored)}$_extension';
    return switch (content) {
      {
        'schema': schema,
        'session': final String stored,
        'entries': final Map<String, Object?> entries,
      }
          when isNamedAfter(stored) =>
        SessionState._(stored, entries),
      {'schema': schema, 'session': final String stored}
          when !isNamedAfter(stored) =>
        unreadable('it holds the state of the session `$stored`'),
      {'schema': final Object other} when other != schema => unreadable(
        'it is written as `$other`, and this version of the agent plugin '
        'reads `$schema`',
      ),
      _ => unreadable('it does not have the parts of a state'),
    };
  }

  /// The name that stands for [session] in the name of a file: the
  /// identifier itself where it is plain, and else a digest of it. An
  /// identifier comes from outside and can hold anything; the name holds
  /// lower-case letters, digits, `_` and `-` only, and two sessions never
  /// have the same.
  static String fileNameOf(String session) => _plainIdentifier.hasMatch(session)
      ? 's-$session'
      : 'h-${sha256Hex(utf8.encode(session))}';

  /// Whether [name] is a name that stands for a session in the name of a
  /// file, as [fileNameOf] gives it.
  static bool isFileName(String name) => _aFileName.hasMatch(name);

  /// The name that stands for a session in [file], the name of a file in
  /// the directory of the store, or `null` where [file] is no name the
  /// store gives a file. It gives three: the name of a state, of the lock
  /// of a state, and of a state that a write has not put in place yet.
  static String? sessionNameIn(String file) =>
      _ownFile.firstMatch(file)?.group(1);

  /// Whether [file], the name of a file of the store, is the name of a
  /// lock.
  static bool isLock(String file) => file.endsWith(_lockExtension);

  /// The file that holds the state of [session].
  File _fileOf(String session) => File(
    '$_directory${Platform.pathSeparator}${fileNameOf(session)}$_extension',
  );

  /// Opens the lock of the state in the file [state] and holds it: no
  /// other process writes that state before the lock is closed.
  ///
  /// A lock that holds something is one that [removeUnlessWritten] removed
  /// while this call waited for it. Its file is in the directory no
  /// longer, and whoever comes next takes the lock in a new file, so this
  /// call does as well.
  static RandomAccessFile _lockOf(File state) {
    while (true) {
      final file = File('${state.path}$_lockExtension');
      final lock = unlessInUse(() => file.openSync(mode: FileMode.write));
      try {
        lock.lockSync(FileLock.blockingExclusive, _lockedFrom, _lockedTo);
        if (lock.lengthSync() == 0) return lock;
      } on Object {
        lock.closeSync();
        rethrow;
      }
      lock.closeSync();
    }
  }
}

/// What became of a session that [SessionStore.removeUnlessWritten] was
/// asked to remove.
enum _Removal {
  /// It is kept, or another process holds its lock, or it is gone.
  kept,

  /// It is removed, and so is its lock.
  removed,

  /// It is removed, and its lock could not be removed while it was held.
  removedButTheLock,
}

/// What the per-session store keeps for one session: entries, each a JSON
/// value under a name. It does not change.
final class SessionState {
  SessionState._(this.session, Map<String, Object?> entries)
    : _entries = Map.unmodifiable(entries);

  /// The identifier of the session.
  final String session;

  final Map<String, Object?> _entries;

  /// Whether nothing is kept for the session.
  bool get isEmpty => _entries.isEmpty;

  /// The value of the entry named [entry] as JSON holds it, or `null` when
  /// there is no such entry.
  Object? operator [](String entry) => _entries[entry];

  /// This state with [value] as the entry named [entry]. [value] is a JSON
  /// value: a text, a number, a truth value, `null`, or a list or a map of
  /// such.
  SessionState withEntry(String entry, Object? value) =>
      SessionState._(session, {..._entries, entry: value});

  /// The failure of an entry of the per-session store that holds no
  /// [part], such as `a session ledger`: it says where the entry is.
  SessionStoreException notA(String entry, String part) =>
      SessionStoreException(
        'The entry `$entry` of the session `$session` in the per-session '
        'store is not $part.',
      );

  Map<String, Object?> _toJson() => {
    'schema': SessionStore.schema,
    'session': session,
    'entries': _entries,
  };
}

/// The per-session store holds something it cannot read.
final class SessionStoreException implements Exception {
  /// Creates the exception that [message] describes.
  const SessionStoreException(this.message);

  /// What cannot be read, where it is and what to do about it.
  final String message;

  @override
  String toString() => message;
}
