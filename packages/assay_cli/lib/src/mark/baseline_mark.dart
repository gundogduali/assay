import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/baseline/baseline_file.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/mark/mark_entries.dart';
import 'package:meta/meta.dart';

/// The baseline mark: what the baseline of the project was
/// when the mark was taken.
///
/// It is the before-state of the baseline for a project in no repository,
/// where there is no change base to read the baseline file at. The gate
/// compares the baseline now with it, so that growth is caught whichever
/// way it got into the file. The mark is taken once, with the other parts
/// of the mark of the project, and never updated.
///
/// It is one part of a mark of the project, kept as one entry of the file
/// of the mark, and it holds the text of the
/// baseline file, as the baseline reader read it and writes it again: with
/// every entry and every growth record, so that it is read like any other
/// baseline file.
@immutable
final class BaselineMark {
  /// Creates the mark of a baseline whose file held [text] when the mark
  /// was taken.
  BaselineMark.held(String text) : before = BeforeText(text);

  /// Creates the mark of a project that had no baseline file when the mark
  /// was taken.
  const BaselineMark.noBaseline() : before = const NoBeforeState();

  /// Creates the mark that says the baseline is not known: its file could
  /// not be read when the mark was taken.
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

  /// The name of the entry of a mark that holds the
  /// baseline mark.
  static const entry = 'baselineMark';

  static const _none = 'none';
  static const _held = 'held';
  static const _unknown = 'unknown';

  /// The baseline mark that [state], the entries of a mark, keep, or
  /// `null` when they keep none.
  ///
  /// Throws what [MarkEntries.notA] gives when the entry is no baseline mark.
  static BaselineMark? of(MarkEntries<Object?> state) => switch (state[entry]) {
    null => null,
    {'baseline': _none} => const BaselineMark.noBaseline(),
    {'baseline': _unknown} => const BaselineMark.unknown(),
    {'baseline': _held, 'text': final String text} => BaselineMark.held(text),
    _ => throw state.notA(entry, 'a baseline mark'),
  };

  /// What the baseline was when the mark was taken: a
  /// [BeforeText] with the text of the baseline file, to be read with
  /// [Baseline.parse]; a [NoBeforeState] where there was no baseline file;
  /// an [UnknownBeforeState] where the file could not be read.
  final BeforeState before;

  /// [state], the entries of a mark, with this mark as their baseline mark.
  Holder storedIn<Holder>(MarkEntries<Holder> state) => state.withEntry(
    entry,
    switch (before) {
      BeforeText(:final text) => {'baseline': _held, 'text': text},
      NoBeforeState() => {'baseline': _none},
      UnknownBeforeState() || UnreadableBeforeState() => {'baseline': _unknown},
    },
  );

  @override
  bool operator ==(Object other) =>
      other is BaselineMark && other.before == before;

  @override
  int get hashCode => before.hashCode;

  @override
  String toString() => 'BaselineMark($before)';
}
