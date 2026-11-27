import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/trend/snapshots_passed_by.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_reporter.dart';
import 'package:assay_cli/src/trend/trend_series.dart';

/// A trend as the console form writes it, for a person to read.
///
/// It prints, in this order:
///
/// - one line with the package, the branches, the number of points with
///   the days of the first and the last, the number of snapshots, of the
///   records passed by and of the files that hold none;
/// - where records were passed by, why: those of other packages and of a
///   newer version, counted, and each that this version does not read, by
///   its file and its line;
/// - a table of the last 20 points, each with its day, its commit, the
///   verdict of the gate, the blocking and the advisory violations, the
///   entries in the baseline, the line coverage and the duplicated code,
///   and a line that counts the earlier points;
/// - for each series that both the first and the last point hold, its
///   first and its last value and how it moved;
/// - every event, at the day and the commit of its point.
///
/// A point that does not hold a value shows a dash. With one point there is
/// nothing to compare, and a line says so in place of the last two blocks.
/// What the records hold is shown as [ConsoleStyle.shown] shows it, and a
/// line is no wider than 80 columns but for the first, which names what it
/// is given whole.
final class TrendConsole implements TrendReporter {
  /// Creates the form in [style].
  const TrendConsole(this.style);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// How many points the table shows at most: the last ones.
  static const pointsShown = 20;

  @override
  String report(Trend trend) {
    final blocks = [
      _head(trend),
      ?_passedBy(trend.passedBy),
      _table(trend.points),
      if (trend.points.length < 2)
        style.dim('One point: nothing to compare.')
      else ...[
        ?_firstToLast(trend),
        _events(trend),
      ],
    ];
    return '${blocks.join('\n\n')}\n';
  }

  /// The head of [trend]: `assay trend` and its parts, with the separator
  /// between them, as many on a line as fit in 80 columns, and each later
  /// line indented; a part that is wider than a line takes one of its own.
  String _head(Trend trend) {
    const command = 'assay trend';
    final lines = <List<String>>[[]];
    for (final part in _headParts(trend)) {
      final line = lines.last;
      final width = ConsoleStyle.columnsOf(
        lines.length == 1
            ? style.joined([command, ...line, part])
            : '$_headIndent${style.joined([...line, part])}',
      );
      // The package stays on the first line, beside the command.
      if (width <= ConsoleStyle.lineWidth || line.isEmpty) {
        line.add(part);
      } else {
        lines.add([part]);
      }
    }
    return [
      '${style.bold(command)}'
          '${style.dim('${style.separator}${style.joined(lines.first)}')}',
      for (final line in lines.skip(1))
        style.dim('$_headIndent${style.joined(line)}'),
    ].join('\n');
  }

  /// What the head line of [trend] says, part by part: the package and the
  /// branches, the points and their days, the snapshots, and the files the
  /// reading passed by.
  List<String> _headParts(Trend trend) {
    final points = trend.points;
    final branches = trend.branches.map(ConsoleStyle.shown).join(', ');
    final package = switch (trend.package) {
      final package? => ConsoleStyle.shown(package),
      null => 'no package name',
    };
    return [
      if (branches.isEmpty) package else '$package on $branches',
      switch (points) {
        [final only] => '1 point on ${only.day}',
        [final first, ..., final last] =>
          '${points.length} points from ${first.day} to ${last.day}',
        [] => 'no point',
      },
      ConsoleStyle.count(trend.snapshots, 'snapshot'),
      if (trend.passedBy.records > 0) '${trend.passedBy.records} passed by',
      if (trend.filesSkipped > 0)
        '${ConsoleStyle.count(trend.filesSkipped, 'file')} skipped',
    ];
  }

  /// What a later line of the head starts with.
  static const _headIndent = '  ';

  /// The block of the records that the reading passed by, [passedBy]: the
  /// records of each other package and those of a newer version, counted,
  /// and each record that this version does not read, by its place and
  /// why, the first [unreadShown] of them; `null` where it passed by no
  /// record. The files that hold no snapshot are counted in the head.
  String? _passedBy(SnapshotsPassedBy passedBy) {
    if (passedBy.records == 0) return null;
    final unread = passedBy.unread;
    final hidden = unread.length - unreadShown;
    return [
      style.bold('Passed by'),
      for (final phrase in passedBy.phrases(
        code: (text) => '`$text`',
        counted: false,
      ))
        ...style.wrapped(phrase, first: '  ', rest: '    '),
      for (final refusal in unread.take(unreadShown))
        ...style.wrapped(refusal.message, first: '  ', rest: '    '),
      if (hidden > 0)
        style.dim('  ${ConsoleStyle.count(hidden, 'more record')} not shown'),
    ].join('\n');
  }

  /// How many of the records that this version does not read the block of
  /// what was passed by names at most.
  static const unreadShown = 10;

  /// The table of the last [pointsShown] of [points], with a line that
  /// counts the earlier ones.
  String _table(List<TrendPoint> points) {
    final earlier = points.length - pointsShown;
    return [
      style.dim(_row(_headings)),
      for (final point in points.skip(earlier < 0 ? 0 : earlier))
        _row(_cellsOf(point)),
      if (earlier > 0)
        style.dim('${ConsoleStyle.count(earlier, 'earlier point')} not shown'),
    ].join('\n');
  }

  static const _headings = [
    'When',
    'Commit',
    'Gate',
    'Blocking',
    'Advisory',
    'Baseline',
    'Coverage',
    'Duplicated',
  ];

  /// The widths of the columns of the table: those of the day and of the
  /// commit, then each as wide as its heading.
  static const List<int> _widths = [10, _commitWidth, 4, 8, 8, 8, 8, 10];

  /// How wide the column of the commit is: a point is shown by the first
  /// seven characters of the name of its commit.
  static const _commitWidth = 7;

  /// The columns of the table whose text stands to the left: the day, the
  /// commit and the verdict. The counts stand to the right.
  static const _textColumns = 3;

  /// [cells] as one row of the table, each set in its column.
  String _row(List<String> cells) => [
    for (final (index, cell) in cells.indexed)
      _setIn(cell, _widths[index], left: index < _textColumns),
  ].join('  ').trimRight();

  /// [cell] in a column [width] wide, to the left or to the right, counted
  /// as [ConsoleStyle.columnsOf] counts.
  static String _setIn(String cell, int width, {required bool left}) {
    final gap = ' ' * (width - ConsoleStyle.columnsOf(cell)).clamp(0, width);
    return left ? '$cell$gap' : '$gap$cell';
  }

  List<String> _cellsOf(TrendPoint point) {
    String valueOf(TrendSeries series) => series.valueAt(point)?.text ?? '-';
    final verdict = valueOf(.gateStatus);
    return [
      point.day,
      ConsoleStyle.shown(point.shortCommit ?? '-'),
      switch (point.verdict) {
        Verdict.pass => style.green(verdict),
        Verdict.fail => style.red(verdict),
        null => verdict,
      },
      valueOf(.blocking),
      valueOf(.advisory),
      valueOf(.baseline),
      valueOf(.coverage),
      valueOf(.duplication),
    ];
  }

  /// The block of each series that the first and the last point of [trend]
  /// both hold, with how it moved; `null` where they hold none in common.
  String? _firstToLast(Trend trend) {
    final first = trend.points.first;
    final last = trend.points.last;
    final rows = [
      for (final series in trend.series)
        if ((series.valueAt(first), series.valueAt(last)) case (
          final before?,
          final after?,
        ))
          (series: series, before: before, after: after),
    ];
    if (rows.isEmpty) return null;
    int widest(Iterable<String> texts) =>
        texts.fold(0, (wide, text) => text.length > wide ? text.length : wide);
    final labels = widest(rows.map((row) => row.series.label));
    final befores = widest(rows.map((row) => row.before.text));
    final afters = widest(rows.map((row) => row.after.text));
    return [
      style.bold('From the first point to the last'),
      for (final (:series, :before, :after) in rows)
        [
          '  ${series.label.padRight(labels)}  ',
          '${before.text.padLeft(befores)} ${style.arrow} ',
          after.text.padLeft(afters),
          if (series.change(before, after) case final change?) '  ($change)',
        ].join().trimRight(),
    ].join('\n');
  }

  String _events(Trend trend) {
    final events = trend.events;
    if (events.isEmpty) return style.dim('No events');
    return [
      style.bold('Events (${events.length})'),
      for (final event in events)
        ...style.wrapped(
          event.sentence(arrow: style.arrow),
          first:
              '  ${event.point.day}  '
              '${_setIn(ConsoleStyle.shown(event.point.shortCommit ?? '-'), _commitWidth, left: true)}  ',
        ),
    ].join('\n');
  }
}
