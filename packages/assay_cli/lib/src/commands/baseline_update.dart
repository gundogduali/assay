import 'package:assay_cli/src/baseline/baseline.dart';

/// [count] entries, as `1 entry` or `3 entries`.
String entriesText(int count) => count == 1 ? '1 entry' : '$count entries';

/// What `baseline update` made of a baseline.
final class BaselineUpdate {
  /// Creates the record of what the command made of a baseline.
  BaselineUpdate({
    required this.after,
    required this.removed,
    required this.added,
    required this.created,
  });

  /// What the command made of a baseline that is there no longer and that
  /// it does not create: nothing.
  static final none = BaselineUpdate(
    after: Baseline.empty,
    removed: 0,
    added: 0,
    created: false,
  );

  /// The baseline as the command leaves it.
  final Baseline after;

  /// How many entries were removed because they no longer match.
  final int removed;

  /// How many entries were added.
  final int added;

  /// Whether the project had no baseline before.
  final bool created;

  /// Whether the baseline file is to be written.
  bool get changed => created || removed > 0 || added > 0;

  /// What happened to the baseline, in a word.
  String get outcome {
    if (created) return 'created';
    return changed ? 'updated' : 'unchanged';
  }

  /// The size of the baseline and how it changed, each in a few words.
  List<String> get parts => [
    entriesText(after.size),
    if (removed > 0) '$removed removed',
    if (added > 0) ...[
      if (!created) '$added added',
      if (after.lastGrowthRecord case final record?)
        'growth record ${record.seq}',
    ],
  ];
}
