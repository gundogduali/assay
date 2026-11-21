import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:meta/meta.dart';

/// A suppression together with the text of the line it applies to: what is
/// left to know a suppression by once the file it stood in is gone.
///
/// The session ledger keeps the suppressions a file held before the change
/// in this form, and not the content of the file. A suppression is
/// recognised again by the codes it names and the text of the line it
/// applies to, so the two are kept side by side.
@immutable
final class PlacedSuppression {
  /// Creates the suppression [suppression] that applies to a line with the
  /// text [appliesToText].
  const PlacedSuppression({
    required this.suppression,
    required this.appliesToText,
  });

  /// The suppression, as the suppression scan read it.
  final Suppression suppression;

  /// The text of the line a suppression for one location applies to, as it
  /// stood in the file, without its line break; the empty text where the
  /// file ended before that line. `null` for a suppression for the whole
  /// file.
  final String? appliesToText;

  @override
  bool operator ==(Object other) =>
      other is PlacedSuppression &&
      other.appliesToText == appliesToText &&
      other.suppression.line == suppression.line &&
      other.suppression.column == suppression.column &&
      other.suppression.scope == suppression.scope &&
      other.suppression.appliesToLine == suppression.appliesToLine &&
      other.suppression.isJustified == suppression.isJustified &&
      '${other.suppression.codes}' == '${suppression.codes}';

  @override
  int get hashCode => Object.hash(
    suppression.line,
    suppression.column,
    Object.hashAll(suppression.codes),
    appliesToText,
  );

  @override
  String toString() => '$suppression, applying to `$appliesToText`';
}

/// The suppressions in the Dart source text [source], in source order, each
/// with the text of the line it applies to.
///
/// It gives for a text what the session ledger gives for a file whose
/// content it did not keep, so that the suppressions of a file now and
/// those of its before-state are compared in one form.
List<PlacedSuppression> placedSuppressionsOf(String source) {
  // A text without the word has no suppression, and is not parsed for one.
  if (!source.contains('ignore')) return const [];
  final suppressions = scanSuppressions(source);
  if (suppressions.isEmpty) return const [];
  final lines = const LineSplitter().convert(source);
  return [
    for (final suppression in suppressions)
      PlacedSuppression(
        suppression: suppression,
        appliesToText: switch (suppression.appliesToLine) {
          null => null,
          final line => line <= lines.length ? lines[line - 1] : '',
        },
      ),
  ];
}
