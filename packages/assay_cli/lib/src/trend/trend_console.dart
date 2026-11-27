import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_fields.dart';
import 'package:assay_cli/src/reporters/console_page.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/trend/snapshots_passed_by.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_reporter.dart';
import 'package:assay_cli/src/trend/trend_series.dart';

/// A trend as the console form writes it, for a person to read, in titled
/// boxes of one width.
///
/// It draws, in this order:
///
/// - the head: the package, the branches, the number of points with the
///   days of the first and the last, the number of snapshots, of the
///   records passed by and of the files that hold none;
/// - where records were passed by, why: those of other packages and of a
///   newer version, counted, and each that this version does not read, by
///   its file and its line;
/// - a table of the last 20 points, each with its day, its commit, the
///   verdict of the gate, the blocking and the advisory violations, the
///   entries in the baseline, the line coverage and the duplicated code,
///   and a row that counts the earlier points;
/// - for each series that both the first and the last point hold, its
///   first and its last value and how it moved;
/// - every event, at the day and the commit of its point.
///
/// A point that does not hold a value shows a dash. With one point there is
/// nothing to compare, and a line below the table says so in place of the
/// last two boxes. What the records hold is shown as [ConsoleStyle.shown]
/// shows it, and no line is wider than the page.
final class TrendConsole implements TrendReporter {
  /// Creates the form drawn on [page].
  const TrendConsole(this.page);

  /// What the trend is drawn on: its style and its width.
  final ConsolePage page;

  /// The marks and the colour the text is drawn with.
  ConsoleStyle get style => page.style;

  /// How many points the table shows at most: the last ones.
  static const pointsShown = 20;

  @override
  String report(Trend trend) {
    final compared = trend.points.length >= 2;
    return page.drawn(
      [
        _head(trend),
        ?_passedBy(trend.passedBy),
        _points(trend.points),
        if (compared) ...[?_firstToLast(trend), _events(trend)],
      ],
      below: [
        if (!compared)
          ...page.lines([
            Span('One point: nothing to compare.', paint: style.dim),
          ]),
      ],
    );
  }

  /// The head of [trend]: the package and the branches, the points and
  /// their days, the snapshots, and the records and the files the reading
  /// passed by.
  ConsoleBox _head(Trend trend) {
    final points = trend.points;
    final branches = trend.branches;
    return ConsoleBox('assay trend', [
      fieldTable(style, [
        field('Package', trend.package ?? 'no package name'),
        if (branches.isNotEmpty)
          field(
            branches.length == 1 ? 'Branch' : 'Branches',
            branches.join(', '),
          ),
        field('Points', switch (points) {
          [final only] => '1 on ${only.day}',
          [final first, ..., final last] =>
            '${points.length} from ${first.day} to ${last.day}',
          [] => 'none',
        }),
        field('Snapshots', '${trend.snapshots}'),
        if (trend.passedBy.records > 0)
          field(
            'Passed by',
            ConsoleStyle.count(trend.passedBy.records, 'record'),
          ),
        if (trend.filesSkipped > 0)
          field('Skipped', ConsoleStyle.count(trend.filesSkipped, 'file')),
      ]),
    ]);
  }

  /// The box of the records that the reading passed by, [passedBy]: the
  /// records of each other package and those of a newer version, counted,
  /// and each record that this version does not read, by its place and
  /// why, the first [unreadShown] of them; `null` where it passed by no
  /// record. The files that hold no snapshot are counted in the head.
  ConsoleBox? _passedBy(SnapshotsPassedBy passedBy) {
    if (passedBy.records == 0) return null;
    final unread = passedBy.unread;
    final hidden = unread.length - unreadShown;
    return ConsoleBox('Passed by', [
      for (final phrase in passedBy.phrases(
        code: (text) => '`$text`',
        counted: false,
      ))
        BoxText.of(phrase, hanging: 2),
      for (final refusal in unread.take(unreadShown))
        BoxText.of(refusal.message, hanging: 2),
      if (hidden > 0)
        BoxText.of(
          '${ConsoleStyle.count(hidden, 'more record')} not shown',
          paint: style.dim,
        ),
    ], right: ConsoleStyle.count(passedBy.records, 'record'));
  }

  /// How many of the records that this version does not read the box of
  /// what was passed by names at most.
  static const unreadShown = 10;

  /// The box of the last [pointsShown] of [points], with a row that counts
  /// the earlier ones. Where the table is wider than the page, it is two
  /// tables, each with the day and the commit: the gate and the violations,
  /// then the baseline, the coverage and the duplicated code.
  ConsoleBox _points(List<TrendPoint> points) {
    final earlier = points.length - pointsShown;
    final shown = points.skip(earlier < 0 ? 0 : earlier).toList();
    final whole = _pointsTable(shown, [
      for (var index = 0; index < _columns.length; index++) index,
    ]);
    return ConsoleBox('Points', [
      if (whole.naturalWidth <= page.innerWidth)
        whole
      else ...[
        _pointsTable(shown, _gateAndViolations),
        const BoxGap(),
        _pointsTable(shown, _baselineAndMeasures),
      ],
      if (earlier > 0)
        BoxText.of(
          '${ConsoleStyle.count(earlier, 'earlier point')} not shown',
          paint: style.dim,
        ),
    ]);
  }

  /// The columns of the table of the points.
  static const _columns = [
    TableColumn('When'),
    TableColumn('Commit'),
    TableColumn('Gate'),
    TableColumn.right('Blocking'),
    TableColumn.right('Advisory'),
    TableColumn.right('Baseline'),
    TableColumn.right('Coverage'),
    TableColumn.right('Duplicated'),
  ];

  /// The columns of the first of the two tables of the points: the day,
  /// the commit, the gate and the violations.
  static const _gateAndViolations = [0, 1, 2, 3, 4];

  /// The columns of the second of the two tables of the points: the day,
  /// the commit, the baseline, the coverage and the duplicated code.
  static const _baselineAndMeasures = [0, 1, 5, 6, 7];

  /// The table of [points] in the columns at [picked].
  ConsoleTable _pointsTable(List<TrendPoint> points, List<int> picked) =>
      ConsoleTable(
        [for (final index in picked) _columns[index]],
        [
          for (final point in points)
            if (_rowOf(point) case CellRow(:final cells))
              CellRow([for (final index in picked) cells[index]]),
        ],
      );

  CellRow _rowOf(TrendPoint point) {
    String valueOf(TrendSeries series) => series.valueAt(point)?.text ?? '-';
    return CellRow([
      Span(point.day),
      Span(point.shortCommit ?? '-'),
      Span(
        valueOf(.gateStatus),
        paint: switch (point.verdict) {
          Verdict.pass => style.green,
          Verdict.fail => style.red,
          null => null,
        },
      ),
      Span(valueOf(.blocking)),
      Span(valueOf(.advisory)),
      Span(valueOf(.baseline)),
      Span(valueOf(.coverage)),
      Span(valueOf(.duplication)),
    ]);
  }

  /// The box of each series that the first and the last point of [trend]
  /// both hold, with how it moved; `null` where they hold none in common.
  ConsoleBox? _firstToLast(Trend trend) {
    final first = trend.points.first;
    final last = trend.points.last;
    final rows = [
      for (final series in trend.series)
        if ((series.valueAt(first), series.valueAt(last)) case (
          final before?,
          final after?,
        ))
          CellRow([
            Span(series.label),
            Span(before.text),
            Span(after.text),
            Span(series.change(before, after) ?? ''),
          ]),
    ];
    if (rows.isEmpty) return null;
    return ConsoleBox('From the first point to the last', [
      ConsoleTable(const [
        TableColumn('Measure'),
        TableColumn.right('First'),
        TableColumn.right('Last'),
        TableColumn('Change'),
      ], rows),
    ]);
  }

  /// The box of the events of [trend], each at the day and the commit of
  /// its point, or one that says there is none.
  ConsoleBox _events(Trend trend) {
    final events = trend.events;
    if (events.isEmpty) {
      return ConsoleBox('Events', [BoxText.of('No events', paint: style.dim)]);
    }
    return ConsoleBox('Events', [
      ConsoleTable(
        const [
          TableColumn('When'),
          TableColumn('Commit'),
          TableColumn('Event', flexible: true),
        ],
        [
          for (final event in events)
            CellRow([
              Span(event.point.day),
              Span(event.point.shortCommit ?? '-'),
              Span(event.sentence(arrow: style.arrow)),
            ]),
        ],
      ),
    ], right: '${events.length}');
  }
}
