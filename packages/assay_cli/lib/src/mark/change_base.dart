import 'package:assay_cli/src/mark/mark_entries.dart';
import 'package:meta/meta.dart';

/// The change base: the commit that was checked out when a mark of the
/// project was taken, or the commit a change is judged since. The change
/// under judgement is what differs from it, so that what is committed
/// after the mark is still judged as part of the change.
///
/// It is one part of a mark of the project, kept as one entry of the
/// file of the mark. A mark has none when it was taken where git had
/// nothing to say about the project.
@immutable
final class ChangeBase {
  /// The change base that is [commit], a commit by its full name.
  const ChangeBase.commit(String this.commit);

  /// The change base of a mark that was taken in a repository with no
  /// commit yet: nothing of the project existed before.
  const ChangeBase.noCommit() : commit = null;

  /// The name of the entry of a mark that holds the change base.
  static const entry = 'base';

  /// The change base that [state], the entries of a mark, keep, or `null`
  /// when they keep none.
  ///
  /// Throws what [MarkEntries.notA] gives when the entry is no change base.
  static ChangeBase? of(MarkEntries<Object?> state) => switch (state[entry]) {
    null => null,
    {'commit': final String commit} => ChangeBase.commit(commit),
    {'commit': null} => const ChangeBase.noCommit(),
    _ => throw state.notA(entry, 'a change base'),
  };

  /// The commit, by its full name, or `null` where there was no commit.
  final String? commit;

  /// [state], the entries of a mark, with this change base in them.
  Holder storedIn<Holder>(MarkEntries<Holder> state) =>
      state.withEntry(entry, {'commit': commit});

  @override
  bool operator ==(Object other) =>
      other is ChangeBase && other.commit == commit;

  @override
  int get hashCode => commit.hashCode;

  @override
  String toString() => 'ChangeBase($commit)';
}
