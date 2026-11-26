/// The tables of the trend page: every event, and every point with the
/// value of each series, so that nothing the page shows rests on its charts
/// or on colour alone.
library;

import 'package:assay_cli/src/reporters/html_text.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_events.dart';
import 'package:assay_cli/src/trend/trend_series.dart';

/// The events of [trend], each with the day and the commit of its point and
/// what changed; a line that says there is none, or with one point that
/// there is nothing to compare.
String eventsSection(Trend trend) {
  final events = trend.events;
  final body = switch ((trend.points.length, events.length)) {
    (< 2, _) => '<p class="empty">One point: nothing to compare.</p>',
    (_, 0) => '<p class="empty">No events</p>',
    _ => _eventsTable(events),
  };
  return [
    '<section class="table" id="events">',
    if (events.isEmpty)
      '<h2>Events</h2>'
    else
      '<h2>Events (${events.length})</h2>',
    body,
    '</section>',
  ].join('\n');
}

String _eventsTable(List<TrendEvent> events) => [
  '<div class="box">',
  '<table data-table="events">',
  '<thead><tr><th>When</th><th>Commit</th><th>What changed</th></tr></thead>',
  '<tbody>',
  for (final (index, event) in events.indexed)
    '<tr data-i="$index"><td>${event.point.day}</td>'
        '${_commitCell(event.point)}'
        '<td class="sentence">${escaped(event.sentence(arrow: '→'))}</td></tr>',
  '</tbody>',
  '</table>',
  '</div>',
].join('\n');

/// Every point of [trend] in time order, with the value of each series and
/// a dash where it holds none; with the branch of each where the points
/// were taken on more than one.
String pointsSection(Trend trend) {
  final withBranch = trend.branches.length > 1;
  final headings = [
    'When',
    'Commit',
    if (withBranch) 'Branch',
    for (final series in trend.series) series.label,
  ];
  return [
    '<section class="table" id="points">',
    '<h2>Every point (${grouped(trend.points.length)})</h2>',
    '<div class="box">',
    '<table data-table="points">',
    '<thead><tr>'
        '${[for (final heading in headings) '<th>$heading</th>'].join()}'
        '</tr></thead>',
    '<tbody>',
    for (final (index, point) in trend.points.indexed)
      '<tr data-i="$index"><td>${point.day}</td>${_commitCell(point)}'
          '${withBranch ? '<td>${escaped(point.commit?.branch ?? '')}</td>' : ''}'
          '${[for (final series in trend.series) _valueCell(series, point)].join()}'
          '</tr>',
    '</tbody>',
    '</table>',
    '</div>',
    '</section>',
  ].join('\n');
}

/// The cell of the commit of [point], by its first seven characters, or a
/// dash at no commit.
String _commitCell(TrendPoint point) => switch (point.shortCommit) {
  final commit? => '<td><code>${escaped(commit)}</code></td>',
  null => '<td class="gap">&#8211;</td>',
};

/// The cell of the value of [series] at [point], as the console form
/// writes it, a failed gate marked by its text and its colour, and a dash
/// where the point holds none.
String _valueCell(TrendSeries series, TrendPoint point) {
  final value = series.valueAt(point);
  if (value == null) return '<td class="n gap">&#8211;</td>';
  if (series.form != SeriesForm.verdict) {
    return '<td class="n">${escaped(value.text)}</td>';
  }
  return point.verdict == Verdict.fail
      ? '<td class="fail">${escaped(value.text)}</td>'
      : '<td>${escaped(value.text)}</td>';
}
