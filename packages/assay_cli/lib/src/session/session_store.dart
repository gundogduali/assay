import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// The one store of what assay keeps for each session of an AI coding
/// agent, under `.dart_tool/assay/` of the project.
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
/// The lock keeps other processes out, not other isolates of the same
/// process. Every call is synchronous for that reason: within one isolate
/// nothing runs between the reading and the replacing.
final class SessionStore {
  /// Creates the store of the project at the directory [projectRoot].
  /// Nothing is written before the first [update].
  SessionStore(String projectRoot)
    : _directory = p.joinAll([projectRoot, ...p.posix.split(directory)]);

  /// The directory of the store, relative to the project root, with
  /// forward slashes.
  static const directory = '.dart_tool/assay/sessions';

  /// The name and the version of the form a state is written in.
  static const schema = 'assay.session/1';

  final String _directory;

  /// An identifier that is the name of its file as it is: nothing in it
  /// leads out of the directory, and no two of them differ only in what a
  /// file system may take for the same.
  static final _plainIdentifier = RegExp(r'^[a-z0-9_-]{1,64}$');

  static const _encoder = JsonEncoder.withIndent('  ');

  /// What the name of a file that holds a state ends with.
  static const _extension = '.json';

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
    final lock = File('${state.path}.lock').openSync(mode: FileMode.write);
    try {
      lock.lockSync(FileLock.blockingExclusive);
      final current = _read(session);
      final next = change(current);
      if (identical(next, current)) return current;
      final text = '${_encoder.convert(next._toJson())}\n';
      // The text is whole before it takes the place of the old one.
      final written = File('${state.path}.$pid.new')
        ..writeAsStringSync(text, flush: true);
      try {
        written.renameSync(state.path);
      } on FileSystemException {
        written.deleteSync();
        rethrow;
      }
      return next;
    } finally {
      lock.closeSync();
    }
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
        if (p.extension(file.path) == _extension) ?_stateIn(file),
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
      text = file.readAsStringSync();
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
        p.basename(file.path) == '${fileNameOf(stored)}$_extension';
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
        'it is written as `$other`, and this version of assay reads `$schema`',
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
      : 'h-${sha256.convert(utf8.encode(session))}';

  /// The file that holds the state of [session].
  File _fileOf(String session) =>
      File(p.join(_directory, '${fileNameOf(session)}$_extension'));
}

/// What the per-session store keeps for one session: entries, each a JSON
/// value under a name.
@immutable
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

  Map<String, Object?> _toJson() => {
    'schema': SessionStore.schema,
    'session': session,
    'entries': _entries,
  };
}

/// The per-session store holds something it cannot read.
@immutable
final class SessionStoreException implements Exception {
  /// Creates the exception that [message] describes.
  const SessionStoreException(this.message);

  /// What cannot be read, where it is and what to do about it.
  final String message;

  @override
  String toString() => message;
}
