import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/analysis/session.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:meta/meta.dart';

/// One source edit of a fix: [length] characters of a file from [offset]
/// on take the place of [replacement]. An edit with no length inserts, and
/// an edit with no replacement deletes.
@immutable
final class FixEdit {
  /// Creates the edit that puts [replacement] in the place of [length]
  /// characters from [offset] on.
  const FixEdit({
    required this.offset,
    required this.length,
    required this.replacement,
  });

  /// Where the edit starts in the text of the file.
  final int offset;

  /// How many characters the edit replaces.
  final int length;

  /// The text that takes their place.
  final String replacement;

  /// Where the edit ends: the offset directly after the last character it
  /// replaces.
  int get end => offset + length;

  /// Whether this edit and [other] cannot both be applied to one text:
  /// they replace a character in common, one inserts inside what the other
  /// replaces, or both insert at the same place, where their order would be
  /// a guess. Two edits that only touch are applied both.
  bool overlaps(FixEdit other) {
    if (length == 0 && other.length == 0) return offset == other.offset;
    return offset < other.end && other.offset < end;
  }

  @override
  bool operator ==(Object other) =>
      other is FixEdit &&
      other.offset == offset &&
      other.length == length &&
      other.replacement == replacement;

  @override
  int get hashCode => Object.hash(offset, length, replacement);

  @override
  String toString() => '$offset+$length: "$replacement"';
}

/// The edits that [fix] writes for the violation at [site], in the order
/// of their places in the file, the last one first.
///
/// They are written through the analyzer's own edit builder, in [session],
/// the analysis session in which the unit of [site] was resolved: the
/// builder of the analyzer host is the same one. A fix that writes an edit
/// into another file than that of [site] has none: a fix stays within one
/// file. A fix that is not available at [site] has none either, see
/// [RuleFix.isAvailableAt].
///
/// Whatever [fix] throws reaches the caller.
Future<List<FixEdit>> fixEditsAt(
  FixSite site,
  RuleFix fix,
  AnalysisSession session,
) async {
  if (!fix.isAvailableAt(site)) return const [];
  final builder = ChangeBuilder(session: session);
  final path = site.unit.path;
  await builder.addDartFileEdit(path, (file) => fix.write(site, file));
  final files = builder.sourceChange.edits;
  if (files.any((file) => file.file != path)) return const [];
  return [
    for (final file in files)
      for (final edit in file.edits)
        FixEdit(
          offset: edit.offset,
          length: edit.length,
          replacement: edit.replacement,
        ),
  ];
}
