/// The charts of the trend page: a line chart of each series of a trend but
/// the gate's verdict, drawn as inline SVG, which names no outside address
/// and needs no script.
///
/// The points stand side by side in their order, not by their times, so
/// that a point stands at the same place in every chart of the page; the
/// days under a chart are those of the first point, the last and the
/// events, where there is room for them. A point that does not hold the
/// series leaves a gap in its line, a point between two gaps is a dot, and
/// a trend of few points has a dot at each, whose title gives its value.
/// The threshold of a gate condition the records hold on the series is a
/// dashed line, and an event about the series a mark at its point, whose
/// title says what changed.
library;

import 'package:assay_cli/src/gate/duplication_conditions.dart';
import 'package:assay_cli/src/gate/gate_conditions.dart';
import 'package:assay_cli/src/reporters/html_text.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_events.dart';
import 'package:assay_cli/src/trend/trend_scale.dart';
import 'package:assay_cli/src/trend/trend_series.dart';

/// The charts of [trend], each group under its heading, after the legend
/// of their marks.
String chartsSection(Trend trend) {
  final marks = _Marks(trend);
  return [
    '<section class="charts" aria-label="Charts">',
    _legend,
    for (final (:title, :series) in _groups) ...[
      '<h2>$title</h2>',
      '<div class="chart-grid">',
      for (final one in series) _figureOf(one, trend.points, marks),
      '</div>',
    ],
    '</section>',
  ].join('\n');
}

/// The groups of the charts, in their order: the series that are drawn,
/// each group under a heading.
final List<({String title, List<TrendSeries> series})>
_groups = List.unmodifiable([
  (
    title: 'Line coverage and duplicated code',
    series: [TrendSeries.coverage, TrendSeries.duplication],
  ),
  (title: 'Violations', series: [TrendSeries.blocking, TrendSeries.advisory]),
  (
    title: 'The baseline and the suppressions',
    series: [TrendSeries.baseline, TrendSeries.suppressions],
  ),
  (
    title: 'Values over each limit',
    series: [
      for (final series in TrendSeries.all)
        if (series.metric != null && series.form == SeriesForm.count) series,
    ],
  ),
  (
    title: 'Cognitive complexity',
    series: [TrendSeries.meanCognitiveComplexity],
  ),
]);

const _legend =
    '<p class="legend">'
    '<span><span class="key"></span> the series; a dot is a point between '
    'two gaps</span>'
    '<span><span class="key threshold"></span> the threshold of a gate '
    'condition</span>'
    '<span><span class="key event">&#9660;</span> an event about the series; '
    'its title says what changed</span>'
    '</p>';

/// The chart of [series] over [points], with the events of [marks] about
/// it; where no point holds the series, a figure that says so in its place.
String _figureOf(TrendSeries series, List<TrendPoint> points, _Marks marks) {
  final values = [for (final point in points) series.valueAt(point)];
  if (values.every((value) => value == null)) {
    return [
      '<figure class="chart">',
      '<figcaption>${series.label}</figcaption>',
      '<p class="empty">No point holds it: ${_heldWhere(series)}.</p>',
      '</figure>',
    ].join('\n');
  }
  final chart = _Chart(
    series,
    points,
    values,
    thresholds: _thresholdsOf(series, points),
  );
  final note = chart.thresholdNote;
  return [
    '<figure class="chart">',
    '<figcaption>${series.label}'
        '${note == null ? '' : '<small>$note</small>'}</figcaption>',
    chart.markup(marks.about(series)),
    '</figure>',
  ].join('\n');
}

/// Where a snapshot holds [series], for a chart that no point holds.
String _heldWhere(TrendSeries series) {
  if (series == TrendSeries.coverage) {
    return 'a snapshot holds it where its run was given a coverage report '
        'with <code>--coverage</code>';
  }
  if (series == TrendSeries.duplication) {
    return 'a snapshot of the gate holds it with <code>--duplication</code>, '
        'one of <code>metrics</code> where <code>duplicated_code</code> is on';
  }
  return series.metric == null
      ? 'a snapshot of the gate holds it where the gate judged the project'
      : 'a snapshot of <code>metrics</code> holds it where it measured the '
            'project';
}

/// The gate condition the records hold on [series], by the name of its
/// metric, or `null` for a series no condition is on.
String? _conditionMetricOf(TrendSeries series) {
  if (series == TrendSeries.coverage) return coverageMetric;
  if (series == TrendSeries.duplication) return duplicationMetric;
  return null;
}

/// The thresholds of the conditions on [series] over the whole project, by
/// their bounds, at each of [points]: `null` where a point records none.
Map<ConditionBound, List<num?>> _thresholdsOf(
  TrendSeries series,
  List<TrendPoint> points,
) {
  final metric = _conditionMetricOf(series);
  if (metric == null) return const {};
  num? thresholdAt(TrendPoint point, ConditionBound bound) => point
      .decision
      ?.conditions
      .where(
        (condition) =>
            condition.metric == metric &&
            condition.on == ConditionTarget.overall &&
            condition.bound == bound,
      )
      .firstOrNull
      ?.threshold;
  return {
    for (final bound in ConditionBound.values)
      if ([for (final point in points) thresholdAt(point, bound)]
          case final thresholds when thresholds.nonNulls.isNotEmpty)
        bound: thresholds,
  };
}

/// Whether [event] is about [series], and is marked on its chart: a change
/// of the preset, the versions or the rules on is about every series, one
/// of a limit about the values over it, the baseline's about the baseline,
/// the gate's verdict about its violations, and a gate condition about the
/// share it is on.
bool _isAbout(TrendEvent event, TrendSeries series) => switch (event) {
  PresetChanged() || VersionChanged() || RulesChanged() => true,
  LimitChanged(:final metric) =>
    series.metric == metric && series.form == SeriesForm.count,
  BaselineGrew() => series == TrendSeries.baseline,
  GateChanged() =>
    series == TrendSeries.blocking || series == TrendSeries.advisory,
  ConditionChanged(:final condition) =>
    condition.metric == _conditionMetricOf(series),
};

/// The events of a trend by the indices of their points.
final class _Marks {
  _Marks(Trend trend)
    : _events = trend.events,
      _indexOf = {
        for (final (index, point) in trend.points.indexed) point: index,
      };

  final List<TrendEvent> _events;
  final Map<TrendPoint, int> _indexOf;

  /// The events about [series], in their order, by the indices of their
  /// points.
  Map<int, List<TrendEvent>> about(TrendSeries series) {
    final marks = <int, List<TrendEvent>>{};
    for (final event in _events) {
      final index = _indexOf[event.point];
      if (index == null || !_isAbout(event, series)) continue;
      (marks[index] ??= []).add(event);
    }
    return marks;
  }
}

/// One chart: the values of a series at the points of a trend, and the
/// thresholds of the conditions on it.
final class _Chart {
  _Chart(
    this._series,
    this._points,
    this._values, {
    required Map<ConditionBound, List<num?>> thresholds,
  }) : _thresholds = thresholds,
       _scale = TrendScale.of([
         for (final value in _values) ?value?.number,
         for (final numbers in thresholds.values) ...numbers.nonNulls,
       ], form: _series.form);

  final TrendSeries _series;
  final List<TrendPoint> _points;
  final List<TrendValue?> _values;
  final Map<ConditionBound, List<num?>> _thresholds;
  final TrendScale _scale;

  /// What the dashed lines are: the last threshold of each condition the
  /// records hold on the series; `null` where they hold none.
  String? get thresholdNote {
    final metric = _conditionMetricOf(_series);
    final bounds = [
      for (final MapEntry(key: bound, value: numbers) in _thresholds.entries)
        if (numbers.nonNulls.lastOrNull case final threshold?)
          '${bound == ConditionBound.least ? 'at least' : 'at most'} '
              '$threshold%',
    ];
    if (metric == null || bounds.isEmpty) return null;
    return 'Dashed: the gate condition on $metric overall, '
        '${bounds.join(' and ')} at the last point that records it.';
  }

  /// The chart as SVG, with a mark for each of [marks], the events about
  /// the series by the indices of their points.
  String markup(Map<int, List<TrendEvent>> marks) => [
    '<svg viewBox="0 0 ${TrendScale.width} ${TrendScale.height}" '
        'role="img" aria-label="${escaped(_summary)}">',
    for (final tick in _scale.ticks) _tick(tick),
    for (final thresholds in _thresholds.values) _thresholdPath(thresholds),
    for (final MapEntry(key: index, value: events) in marks.entries)
      _eventMark(index, events),
    ?_line(),
    ..._dots(),
    for (final index in _datedPoints(marks.keys)) _date(index),
    '</svg>',
  ].join('\n');

  /// What the chart shows, for a reader that does not see it.
  String get _summary {
    final held = [for (final value in _values) ?value];
    return '${_series.label}: ${held.first.text} to ${held.last.text}, at '
        '${held.length} of ${_points.length} points';
  }

  /// The line of [tick] across the box, with its value left of it.
  String _tick(double tick) {
    final y = _scale.yOf(tick);
    return '<line class="grid" x1="${TrendScale.left}" y1="${_number(y)}" '
        'x2="${TrendScale.right}" y2="${_number(y)}"></line>'
        '<text class="tick" x="${TrendScale.left - TrendScale.tickGap}" '
        'y="${_number(y + TrendScale.tickShift)}" text-anchor="end">'
        '${_scale.tickText(tick)}</text>';
  }

  /// The line through each stretch of two points or more that hold the
  /// series; `null` where there is none.
  String? _line() {
    final runs = [
      for (final run in _runsOf(_values))
        if (run.length > 1)
          _through([for (final (index, value) in run) (index, value.number)]),
    ];
    if (runs.isEmpty) return null;
    return '<path class="line" d="${runs.join()}"></path>';
  }

  /// A dot at each point that holds the series where there are few points,
  /// else at each point between two gaps alone, its value in its title.
  List<String> _dots() => [
    for (final run in _runsOf(_values))
      if (_points.length <= TrendScale.dotsUpTo || run.length == 1)
        for (final (index, value) in run) _dot(index, value),
  ];

  /// The dot of [value], the value at the point [index].
  String _dot(int index, TrendValue value) {
    final title = '${_nameOf(_points[index])}: ${value.text}';
    return '<circle class="dot" cx="${_number(_x(index))}" '
        'cy="${_number(_scale.yOf(value.number))}" '
        'r="${TrendScale.dotRadius}"><title>${escaped(title)}</title></circle>';
  }

  /// The dashed line of [thresholds], with a short dash at a point that
  /// records one between two that do not.
  String _thresholdPath(List<num?> thresholds) {
    final parts = [
      for (final run in _runsOf(thresholds))
        if (run case [(final index, final threshold)])
          'M${_number(_x(index) - TrendScale.dash)} '
              '${_number(_scale.yOf(threshold))}h${TrendScale.dash * 2}'
        else
          _through(run),
    ];
    return '<path class="threshold" d="${parts.join()}"></path>';
  }

  /// The mark of [events] at the point [index]: a line across the box and
  /// a triangle above it, whose title says what changed.
  String _eventMark(int index, List<TrendEvent> events) {
    final x = _number(_x(index));
    // Each sentence is escaped alone: the line feed between two of them is
    // the page's own, and a title shows it as the end of a line.
    final sentences = [
      for (final event in events)
        escaped('${_nameOf(event.point)}: ${event.sentence(arrow: '→')}'),
    ];
    return '<g class="event"><title>${sentences.join('\n')}</title>'
        '<line x1="$x" y1="${TrendScale.top}" x2="$x" '
        'y2="${TrendScale.bottom}"></line>'
        '<path d="M${_number(_x(index) - TrendScale.markHalf)} '
        '${TrendScale.markTop}h${TrendScale.markHalf * 2}'
        'l-${TrendScale.markHalf} ${TrendScale.top - TrendScale.markTop}z">'
        '</path></g>';
  }

  /// The points whose days the chart writes under it: the first, the last
  /// and each of [events], the indices of the points of the events about
  /// it, where it leaves room for the days beside it.
  List<int> _datedPoints(Iterable<int> events) {
    final last = _points.length - 1;
    final dated = [0];
    for (final index in events.toList()..sort()) {
      if (_x(index) - _x(dated.last) >= TrendScale.dateGap &&
          _x(last) - _x(index) >= TrendScale.dateGap) {
        dated.add(index);
      }
    }
    return [...dated, if (last > 0) last];
  }

  /// The day of the point [index] under the box: the first's from its
  /// place to the right, the last's to the left, any other's around it.
  String _date(int index) {
    final last = _points.length - 1;
    final anchor = switch (index) {
      0 when last > 0 => 'start',
      _ when index == last && last > 0 => 'end',
      _ => 'middle',
    };
    return '<text class="date" x="${_number(_x(index))}" '
        'y="${TrendScale.dateLine}" text-anchor="$anchor">'
        '${_points[index].day}</text>';
  }

  /// Where the point [index] stands across the box.
  double _x(int index) => TrendScale.xOf(index, _points.length);

  /// The path through [run], points that follow each other.
  String _through(List<(int, num)> run) {
    final places = [
      for (final (index, number) in run)
        '${_number(_x(index))} ${_number(_scale.yOf(number))}',
    ];
    return 'M${places.join('L')}';
  }
}

/// The stretches of [values] of points that follow each other and each
/// hold one, each point by its index with its value.
List<List<(int, T)>> _runsOf<T extends Object>(List<T?> values) {
  final runs = <List<(int, T)>>[];
  for (final (index, value) in values.indexed) {
    if (value == null) continue;
    final run = runs.lastOrNull;
    if (run != null && run.last.$1 == index - 1) {
      run.add((index, value));
    } else {
      runs.add([(index, value)]);
    }
  }
  return runs;
}

/// How a title names [point]: by its day and its commit.
String _nameOf(TrendPoint point) => switch (point.shortCommit) {
  final commit? => '${point.day} $commit',
  null => point.day,
};

/// [coordinate] as the chart writes it, to a tenth.
String _number(double coordinate) => coordinate.toStringAsFixed(1);
