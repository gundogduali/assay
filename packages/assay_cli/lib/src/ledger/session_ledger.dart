import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/placed_suppression.dart';
import 'package:assay_cli/src/ledger/baseline_mark.dart';
import 'package:assay_cli/src/ledger/configuration_mark.dart';
import 'package:assay_cli/src/session/session_observation.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:meta/meta.dart';

/// The session ledger of one session: the record of which files the agent
/// touched, kept by assay itself for a project that has no version control
/// to ask.
///
/// It holds when the session was first observed; for each file the agent
/// touched its path, when it was first touched, whether it existed before,
/// and the suppressions it held before the first touch; the baseline
/// mark; and the configuration mark. It is written by the hook after an
/// edit, which analyses nothing.
///
/// It is a view of the per-session store: the files are one entry of the
/// state of the session, and the time and the two marks are the entries
/// the first observation of the session wrote.
@immutable
final class SessionLedger {
  SessionLedger._({
    required this.firstObserved,
    required this.baselineMark,
    required this.configurationMark,
    required Map<String, TouchedFile> files,
  }) : _files = Map.unmodifiable(files);

  /// The session ledger that the per-session store keeps in [state], the
  /// state of a session. It is empty for a session in which no file was
  /// touched, and has no time and neither mark for a session that was
  /// never observed.
  ///
  /// Throws a [SessionStoreException] when the entries are no ledger.
  factory SessionLedger.of(SessionState state) {
    Never notALedger() => throw SessionStoreException(
      'The entry `$entry` of the session `${state.session}` in the '
      'per-session store is not a session ledger.',
    );
    final files = switch (state[entry]) {
      null => const <String, Object?>{},
      {'files': final Map<String, Object?> files} => files,
      _ => notALedger(),
    };
    return SessionLedger._(
      firstObserved: SessionObservation.of(state)?.firstObserved,
      baselineMark: BaselineMark.of(state),
      configurationMark: ConfigurationMark.of(state),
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

  /// The baseline mark, or `null` for a session that was never observed.
  final BaselineMark? baselineMark;

  /// The configuration mark, or `null` for a session that was never
  /// observed.
  final ConfigurationMark? configurationMark;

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
          baselineMark: baselineMark,
          configurationMark: configurationMark,
          files: {..._files, file.path: file},
        );

  /// [state], the state of a session in the per-session store, with the
  /// touched files of this ledger as those of the session. The time and
  /// the two marks are not written: they are the first observation's.
  SessionState storedIn(SessionState state) => state.withEntry(entry, {
    'files': {for (final file in files) file.path: file._toJson()},
  });
}

/// What the session ledger holds of one file the agent touched.
@immutable
final class TouchedFile {
  /// Creates the record of the file at [path] that was first touched at
  /// [firstTouched].
  TouchedFile({
    required this.path,
    required DateTime firstTouched,
    required this.existedBefore,
    required Iterable<PlacedSuppression>? suppressionsBefore,
  }) : firstTouched = firstTouched.toUtc(),
       suppressionsBefore = suppressionsBefore == null
           ? null
           : List.unmodifiable(suppressionsBefore);

  /// The path of the file relative to the project root, with forward
  /// slashes.
  final String path;

  /// When the agent first touched the file in the session, in universal
  /// time.
  final DateTime firstTouched;

  /// Whether the file existed before the first touch.
  final bool existedBefore;

  /// The suppressions the file held before the first touch, in source
  /// order; empty for a file that did not exist and for one that is not
  /// Dart source. `null` says before-state unknown: the file existed, and
  /// what it held could not be recovered.
  final List<PlacedSuppression>? suppressionsBefore;

  /// The before-state of the file, as far as the ledger holds it: none for
  /// a file that did not exist, its suppressions where they are known, and
  /// else that it is not known.
  BeforeState get before => switch (suppressionsBefore) {
    _ when !existedBefore => const NoBeforeState(),
    null => const UnknownBeforeState(),
    final suppressions => BeforeSuppressions(suppressions),
  };

  static TouchedFile? _of(String path, Object? record) {
    if (record case {
      'firstTouched': final String firstTouched,
      'existedBefore': final bool existedBefore,
      'suppressionsBefore': final List<Object?>? stored,
    }) {
      final at = DateTime.tryParse(firstTouched);
      final suppressions = stored?.map(_suppressionOf).toList();
      if (at == null || (suppressions?.contains(null) ?? false)) return null;
      return TouchedFile(
        path: path,
        firstTouched: at,
        existedBefore: existedBefore,
        suppressionsBefore: suppressions?.nonNulls,
      );
    }
    return null;
  }

  Map<String, Object?> _toJson() => {
    'firstTouched': firstTouched.toIso8601String(),
    'existedBefore': existedBefore,
    'suppressionsBefore': suppressionsBefore?.map(_suppressionJson).toList(),
  };

  static Map<String, Object?> _suppressionJson(PlacedSuppression placed) => {
    'line': placed.suppression.line,
    'column': placed.suppression.column,
    'scope': placed.suppression.scope.name,
    'appliesToLine': placed.suppression.appliesToLine,
    'appliesToText': placed.appliesToText,
    'codes': placed.suppression.codes,
    'justified': placed.suppression.isJustified,
  };

  static PlacedSuppression? _suppressionOf(Object? stored) {
    if (stored case {
      'line': final int line,
      'column': final int column,
      'scope': final String scope,
      'appliesToLine': final int? appliesToLine,
      'appliesToText': final String? appliesToText,
      'codes': final List<Object?> codes,
      'justified': final bool isJustified,
    } when codes.every((code) => code is String)) {
      final named = SuppressionScope.values.asNameMap()[scope];
      if (named == null) return null;
      return PlacedSuppression(
        suppression: Suppression(
          line: line,
          column: column,
          scope: named,
          appliesToLine: appliesToLine,
          codes: List.unmodifiable(codes.cast<String>()),
          isJustified: isJustified,
        ),
        appliesToText: appliesToText,
      );
    }
    return null;
  }
}
