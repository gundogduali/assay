import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/baseline/baseline_file.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:meta/meta.dart';

/// The baseline mark of a session: what the baseline of the project was
/// when the session was first observed.
///
/// It is the before-state of the baseline for a project in no repository,
/// where there is no session base to read the baseline file at. The gate
/// compares the baseline now with it, so that growth is caught whichever
/// way it got into the file. The mark is taken once, in the write that
/// records the first observation, and never updated.
///
/// It is one entry of the per-session store, and it holds the text of the
/// baseline file, as the baseline reader read it and writes it again: with
/// every entry and every growth record, so that it is read like any other
/// baseline file.
@immutable
final class BaselineMark {
  /// Creates the mark of a baseline whose file held [text] when the session
  /// was first observed.
  BaselineMark.held(String text) : before = BeforeText(text);

  /// Creates the mark of a project that had no baseline file when the
  /// session was first observed.
  const BaselineMark.noBaseline() : before = const NoBeforeState();

  /// Creates the mark that says the baseline is not known: its file could
  /// not be read when the session was first observed.
  const BaselineMark.unknown() : before = const UnknownBeforeState();

  /// Takes the mark of the project at the directory [projectRoot] now, with
  /// the baseline reader.
  ///
  /// A baseline file that cannot be read fails nothing here: the mark then
  /// says that the baseline is not known, and [onUnreadable] is told why.
  factory BaselineMark.taken(
    String projectRoot, {
    void Function(BaselineException failure)? onUnreadable,
  }) {
    try {
      final baseline = BaselineFile(projectRoot).read();
      return baseline == null
          ? const BaselineMark.noBaseline()
          : BaselineMark.held(baseline.toText());
    } on BaselineException catch (failure) {
      onUnreadable?.call(failure);
      return const BaselineMark.unknown();
    }
  }

  /// The name of the entry of the per-session store that holds the
  /// baseline mark.
  static const entry = 'baselineMark';

  static const _none = 'none';
  static const _held = 'held';
  static const _unknown = 'unknown';

  /// The baseline mark that the per-session store keeps in [state], the
  /// state of a session, or `null` when it keeps none: the session was
  /// never observed.
  ///
  /// Throws a [SessionStoreException] when the entry is no baseline mark.
  static BaselineMark? of(SessionState state) => switch (state[entry]) {
    null => null,
    {'baseline': _none} => const BaselineMark.noBaseline(),
    {'baseline': _unknown} => const BaselineMark.unknown(),
    {'baseline': _held, 'text': final String text} => BaselineMark.held(text),
    _ => throw SessionStoreException(
      'The entry `$entry` of the session `${state.session}` in the '
      'per-session store is not a baseline mark.',
    ),
  };

  /// What the baseline was when the session was first observed: a
  /// [BeforeText] with the text of the baseline file, to be read with
  /// [Baseline.parse]; a [NoBeforeState] where there was no baseline file;
  /// an [UnknownBeforeState] where the file could not be read.
  final BeforeState before;

  /// [state], the state of a session in the per-session store, with this
  /// mark as the baseline mark of the session.
  SessionState storedIn(SessionState state) =>
      state.withEntry(entry, switch (before) {
        BeforeText(:final text) => {'baseline': _held, 'text': text},
        NoBeforeState() => {'baseline': _none},
        _ => {'baseline': _unknown},
      });

  @override
  bool operator ==(Object other) =>
      other is BaselineMark && other.before == before;

  @override
  int get hashCode => before.hashCode;

  @override
  String toString() => 'BaselineMark($before)';
}
