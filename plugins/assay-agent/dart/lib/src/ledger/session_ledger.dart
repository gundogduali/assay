import 'package:assay_agent/src/session/session_observation.dart';
import 'package:assay_agent/src/session/session_store.dart';

/// The session ledger of one session: the record of which files the agent
/// touched, kept by the agent plugin itself for a project that has no
/// version control to ask.
///
/// It holds when the session was first observed and its mark; and for
/// each file the agent touched its path, when it was first touched, and
/// what it was before the first touch: that it did not exist, the text a
/// Dart file held, or that this is not known. It is written by the hook
/// after an edit, which analyses nothing.
///
/// It is a view of the per-session store: the files are one entry of the
/// state of the session, and the time and the mark are the entries the
/// first observation of the session wrote.
final class SessionLedger {
  SessionLedger._({
    required this.firstObserved,
    required this.mark,
    required Map<String, TouchedFile> files,
  }) : _files = Map.unmodifiable(files);

  /// The session ledger that the per-session store keeps in [state], the
  /// state of a session. It is empty for a session in which no file was
  /// touched, and has no time and no mark for a session that was never
  /// observed.
  ///
  /// Throws a [SessionStoreException] when the entries are no ledger.
  factory SessionLedger.of(SessionState state) {
    Never notALedger() => throw state.notA(entry, 'a session ledger');
    final files = switch (state[entry]) {
      null => const <String, Object?>{},
      {'files': final Map<String, Object?> files} => files,
      _ => notALedger(),
    };
    final observation = SessionObservation.of(state);
    return SessionLedger._(
      firstObserved: observation?.firstObserved,
      mark: observation?.mark,
      files: {
        for (final MapEntry(key: path, value: record) in files.entries)
          path: TouchedFile._of(path, record) ?? notALedger(),
      },
    );
  }

  /// The name of the entry of the per-session store that holds the touched
  /// files.
  static const entry = 'ledger';

  /// When the session was first observed, in universal time, or `null` for
  /// a session that was never observed.
  final DateTime? firstObserved;

  /// The mark of the session, which holds the baseline and the options
  /// files as they were, or `null` for a session that was never observed.
  final SessionMark? mark;

  final Map<String, TouchedFile> _files;

  /// The files the agent touched in the session, in the order of their
  /// paths.
  List<TouchedFile> get files =>
      _files.values.toList()..sort((a, b) => a.path.compareTo(b.path));

  /// What the ledger holds of the file at [path], a path relative to the
  /// project root with forward slashes, or `null` for a file the agent did
  /// not touch.
  TouchedFile? operator [](String path) => _files[path];

  /// This ledger with [file] added. A file the ledger holds already stays
  /// as it is: a later touch changes nothing in its record.
  SessionLedger touching(TouchedFile file) => _files.containsKey(file.path)
      ? this
      : SessionLedger._(
          firstObserved: firstObserved,
          mark: mark,
          files: {..._files, file.path: file},
        );

  /// [state], the state of a session in the per-session store, with the
  /// touched files of this ledger as those of the session. The time and
  /// the mark are not written: they are the first observation's.
  SessionState storedIn(SessionState state) => state.withEntry(entry, {
    'files': {for (final file in files) file.path: file._toJson()},
  });
}

/// What the session ledger holds of one file the agent touched.
final class TouchedFile {
  /// Creates the record of the file at [path] that was first touched at
  /// [firstTouched] and was [before] before that.
  TouchedFile({
    required this.path,
    required DateTime firstTouched,
    required this.before,
  }) : firstTouched = firstTouched.toUtc();

  /// The path of the file relative to the project root, with forward
  /// slashes.
  final String path;

  /// When the agent first touched the file in the session, in universal
  /// time.
  final DateTime firstTouched;

  /// What the file was before the first touch, as far as the ledger holds
  /// it.
  final LedgerBefore before;

  /// Whether the file existed before the first touch.
  bool get existedBefore => before is! NoBeforeState;

  static TouchedFile? _of(String path, Object? record) {
    if (record case {
      'firstTouched': final String firstTouched,
      'before': final Object? before,
    }) {
      final at = DateTime.tryParse(firstTouched);
      final kept = LedgerBefore._of(before);
      if (at == null || kept == null) return null;
      return TouchedFile(path: path, firstTouched: at, before: kept);
    }
    return null;
  }

  Map<String, Object?> _toJson() => {
    'firstTouched': firstTouched.toIso8601String(),
    'before': before._toJson(),
  };

  @override
  String toString() => 'TouchedFile($path, $firstTouched, $before)';
}

/// What a file the agent touched was before the first touch, as the
/// session ledger holds it. It does not change.
sealed class LedgerBefore {
  const LedgerBefore();

  static LedgerBefore? _of(Object? stored) => switch (stored) {
    {'kind': 'none'} => const NoBeforeState(),
    {'kind': 'unknown'} => const UnknownBeforeState(),
    {'kind': 'not-kept'} => const BeforeNotKept(),
    {'kind': 'text', 'text': final String text} => BeforeText(text),
    _ => null,
  };

  Map<String, Object?> _toJson();
}

/// The file did not exist before the first touch.
final class NoBeforeState extends LedgerBefore {
  /// Creates the before-state of a file that did not exist.
  const NoBeforeState();

  @override
  Map<String, Object?> _toJson() => const {'kind': 'none'};

  @override
  String toString() => 'NoBeforeState()';
}

/// The file existed, and what it held could not be recovered:
/// before-state unknown. A file that is judged against it is
/// over-reported and never under-reported: every suppression in it counts
/// as a new suppression.
final class UnknownBeforeState extends LedgerBefore {
  /// Creates the before-state that is not known.
  const UnknownBeforeState();

  @override
  Map<String, Object?> _toJson() => const {'kind': 'unknown'};

  @override
  String toString() => 'UnknownBeforeState()';
}

/// The Dart file existed and held [text] before the first touch. assay
/// reads the suppressions it held from it.
final class BeforeText extends LedgerBefore {
  /// Creates the before-state of a Dart file that held [text].
  const BeforeText(this.text);

  /// What the file held before the first touch.
  final String text;

  @override
  Map<String, Object?> _toJson() => {'kind': 'text', 'text': text};

  @override
  String toString() => 'BeforeText(${text.length} characters)';
}

/// The file existed and is no Dart source: what it held is not kept. A
/// suppression stands in Dart source only, and the options files and the
/// baseline as they were are in the mark of the session.
final class BeforeNotKept extends LedgerBefore {
  /// Creates the before-state of a file that is no Dart source.
  const BeforeNotKept();

  @override
  Map<String, Object?> _toJson() => const {'kind': 'not-kept'};

  @override
  String toString() => 'BeforeNotKept()';
}
