import 'package:assay/assay.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:meta/meta.dart';

/// The fix of one violation as `assay fix` applies it: the violation, what
/// the fix does, and the edits it wrote for that violation.
@immutable
final class ProposedFix {
  /// Creates the fix of [violation], which [description] says and which
  /// writes [edits].
  const ProposedFix({
    required this.violation,
    required this.description,
    required this.edits,
  });

  /// The violation the fix removes.
  final ResultViolation violation;

  /// What the fix does, as its rule describes it.
  final String description;

  /// The edits of the fix, in the order of their places in the file, the
  /// last one first, as the analyzer's edit builder gives them.
  final List<FixEdit> edits;

  /// Whether an edit of this fix and one of [other] cannot both be applied.
  /// An edit that both fixes have is applied once, for both: it is no
  /// overlap.
  bool overlaps(ProposedFix other) => edits.any(
    (edit) =>
        other.edits.any((theirs) => theirs != edit && edit.overlaps(theirs)),
  );
}

/// A text with fixes applied to it, in one pass: the text, the fixes that
/// are applied in it, and the fixes that are left for a later run because
/// an edit of each overlaps an edit of a fix that is applied.
@immutable
final class FixedText {
  /// Creates the outcome of applying [applied] to a text, which gave
  /// [text], with [leftOver] left out.
  const FixedText({
    required this.text,
    required this.applied,
    required this.leftOver,
  });

  /// The text with the edits of [applied] in it.
  final String text;

  /// The fixes whose edits are in [text], in the order they were given.
  final List<ProposedFix> applied;

  /// The fixes that were not applied, in the order they were given: each
  /// has an edit that overlaps an edit of one of [applied].
  final List<ProposedFix> leftOver;
}

/// [text] with [fixes] applied to it in one pass.
///
/// The fixes are taken in the order given, which is the order of their
/// violations in the file. A fix is applied whole or not at all: a fix of
/// which an edit overlaps an edit of a fix taken before it is left over,
/// for the next run, which judges the text again. Two fixes that only touch
/// are applied both. An edit that two fixes share is applied once, and both
/// fixes are applied: the fixes of two violations that need the same
/// insertion at one place make it once. A fix with no edit changes nothing
/// and is not among the applied ones.
///
/// Every edit is placed by the text as it was given, so no edit moves
/// another one.
FixedText applyFixes(String text, List<ProposedFix> fixes) {
  final applied = <ProposedFix>[];
  final leftOver = <ProposedFix>[];
  for (final fix in fixes) {
    if (fix.edits.isEmpty) continue;
    (applied.any(fix.overlaps) ? leftOver : applied).add(fix);
  }
  return FixedText(
    text: _withEdits(text, [
      // The edits of one fix come with the last place first; reversed, an
      // insertion that the fix put before another at the same place stays
      // before it. An edit that fixes share is put in once.
      ...{for (final fix in applied) ...fix.edits.reversed},
    ]),
    applied: applied,
    leftOver: leftOver,
  );
}

/// [text] with [edits], none of which overlaps another, put in. Of two edits
/// at one place the insertion goes first; of two insertions there, the one
/// given first.
String _withEdits(String text, List<FixEdit> edits) {
  final ordered = [...edits.indexed]
    ..sort((a, b) {
      final byPlace = a.$2.offset.compareTo(b.$2.offset);
      if (byPlace != 0) return byPlace;
      final byLength = a.$2.length.compareTo(b.$2.length);
      return byLength != 0 ? byLength : a.$1.compareTo(b.$1);
    });
  final result = StringBuffer();
  var copied = 0;
  for (final (_, edit) in ordered) {
    result
      ..write(text.substring(copied, edit.offset))
      ..write(edit.replacement);
    copied = edit.end;
  }
  return '${result..write(text.substring(copied))}';
}
