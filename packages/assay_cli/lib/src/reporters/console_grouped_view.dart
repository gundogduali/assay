import 'package:assay/assay.dart';
import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_place_groups.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// The grouped view of a rule whose results name related places, as
/// `duplicated_code` does: one box for the rule, in which each group of
/// places that its violations connect is numbered, with one row for each
/// place, its file, its lines and its size.
///
/// A place that is a listed violation carries what the gate says of it;
/// one that is only a related place of one is drawn as secondary text. The
/// how-to-fix text stands once, at the bottom. The message of a violation
/// is not printed, as it names the other places, which the rows show;
/// where a violation holds as many related places as a result keeps, so
/// that its message may count more, the message stands below its row.
final class GroupedView {
  /// Creates the view of the violations of [result], drawn in [style].
  const GroupedView(this.style, this.result);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The result the violations are of.
  final AssayResult result;

  /// Whether the violations [ofRule], those of one rule, are shown in a
  /// grouped view: where any of them names a related place.
  static bool groups(Iterable<ResultViolation> ofRule) =>
      ofRule.any((violation) => violation.relatedPlaces.isNotEmpty);

  /// The box of [violations], the listed violations of one rule.
  ConsoleBox box(List<ResultViolation> violations) {
    final first = violations.first;
    final groups = placeGroupsOf(violations);
    final places = groups.fold(0, (sum, group) => sum + group.places.length);
    final mark = first.tier == Tier.blocking
        ? style.failMark
        : style.noticeMark;
    return ConsoleBox(
      style.joined(['$mark ${first.rule}', first.tier.name]),
      [
        _table(groups),
        for (final howToFix in {
          for (final violation in violations)
            if (violation.howToFix.isNotEmpty) violation.howToFix,
        }) ...[const BoxGap(), _fix(howToFix)],
      ],
      right: style.joined([
        ConsoleStyle.count(groups.length, 'group'),
        ConsoleStyle.count(places, 'place'),
      ]),
    );
  }

  /// The table of [groups]: each numbered, with a row for each place.
  ConsoleTable _table(List<PlaceGroup> groups) => ConsoleTable(
    const [
      TableColumn.right(''),
      TableColumn('File', flexible: true),
      TableColumn.right('Lines'),
      TableColumn.right('Size'),
      TableColumn(''),
    ],
    [
      for (final (index, group) in groups.indexed) ...[
        if (index > 0) const GapRow(),
        CellRow([Span('${index + 1}'), Span(_countOf(group))]),
        ..._rowsOf(group),
      ],
    ],
    indent: 1,
  );

  /// What the first row of [group] says: how many places it has, and that
  /// they are in one file where they are.
  static String _countOf(PlaceGroup group) {
    final places = ConsoleStyle.count(group.places.length, 'place');
    return group.inOneFile && group.places.length > 1
        ? '$places in one file'
        : places;
  }

  /// The row of each place of [group], and below a row the message of a
  /// violation that may name more places than it holds.
  List<TableRow> _rowsOf(PlaceGroup group) => [
    for (final (index, place) in group.places.indexed) ...[
      _rowOf(
        place,
        sameFile: index > 0 && group.places[index - 1].file == place.file,
      ),
      for (final violation in place.violations)
        if (violation.relatedPlaces.length >= ResultViolation.mostRelatedPlaces)
          TextRow([Span(violation.message, paint: style.dim)], under: 1),
    ],
  ];

  /// The row of [place], whose path is left out where the row above has
  /// the same file, [sameFile].
  CellRow _rowOf(GroupedPlace place, {required bool sameFile}) {
    final paint = place.violations.isEmpty ? style.dim : null;
    final lines = place.firstLine == place.lastLine
        ? '${place.firstLine}'
        : '${place.firstLine}${style.through}${place.lastLine}';
    return CellRow([
      const Span(''),
      Span(sameFile ? '' : place.file, paint: paint),
      Span(lines, paint: paint),
      Span(ConsoleStyle.count(place.size, 'line'), paint: paint),
      Span(
        style.joined({
          for (final violation in place.violations)
            ...marksOf(violation, result),
        }),
        paint: style.dim,
      ),
    ]);
  }

  BoxText _fix(String howToFix) => BoxText([
    Span(style.arrow, paint: style.dim),
    Span(howToFix, paint: style.dim),
  ], hanging: style.arrow.length + 1);
}
