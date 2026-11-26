import 'dart:convert';

import 'package:assay_cli/src/reporters/html_text.dart';
import 'package:assay_cli/src/trend/snapshots_passed_by.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_charts.dart';
import 'package:assay_cli/src/trend/trend_html_tables.dart';
import 'package:assay_cli/src/trend/trend_reporter.dart';
import 'package:assay_cli/src/trend/trend_series.dart';
import 'package:assay_cli/src/trend/trend_style.dart';
import 'package:crypto/crypto.dart';

/// A trend as one page of HTML, for a person to open from the file system
/// and to pass on.
///
/// The page needs nothing beside itself: its style is in it, its charts are
/// SVG drawn in it, it runs no script and names no outside address. A
/// policy in the page itself lets the browser apply only that one style
/// sheet, by its hash, and load nothing.
///
/// It holds, in this order: the head, with the package, the branches, the
/// points with the days of the first and the last, the snapshots, the
/// records and the files the reading passed by, the versions and the
/// configuration of the last point, and why records were passed by; the latest value of each series, with how it moved since the
/// first point that holds it; a chart of each series but the gate's
/// verdict, with the thresholds of the gate conditions and the events
/// marked; every event; every point, with the value of each series; and
/// how the points are made and how each series is counted. Every value is
/// written as the console form writes it, and every text a record holds is
/// written so that it can open no markup.
final class TrendHtml implements TrendReporter {
  /// Creates the reporter.
  const TrendHtml();

  @override
  String report(Trend trend) => [
    '<!DOCTYPE html>',
    '<html lang="en">',
    _documentHead(trend),
    '<body>',
    '<main>',
    _head(trend),
    _latest(trend),
    chartsSection(trend),
    eventsSection(trend),
    pointsSection(trend),
    _foot,
    '</main>',
    '</body>',
    '</html>',
    '',
  ].join('\n');

  /// The policy of the page: nothing may be loaded, no script may run, and
  /// only the page's own style sheet may apply, named by its hash.
  static final String contentPolicy = [
    "default-src 'none'",
    "style-src 'sha256-"
        "${base64.encode(sha256.convert(utf8.encode(trendStyle)).bytes)}'",
    "base-uri 'none'",
    "form-action 'none'",
  ].join('; ');

  static String _documentHead(Trend trend) => [
    '<head>',
    '<meta charset="utf-8">',
    '<meta name="viewport" content="width=device-width, initial-scale=1">',
    '<meta http-equiv="Content-Security-Policy" content="$contentPolicy">',
    '<meta name="color-scheme" content="light dark">',
    '<title>assay trend'
        '${trend.package == null ? '' : ': ${escaped(trend.package ?? '')}'}'
        '</title>',
    '<style>$trendStyle</style>',
    '</head>',
  ].join('\n');

  /// The head of [trend]: what the snapshots are of and how many there are,
  /// and the versions and the configuration of the last point.
  static String _head(Trend trend) {
    String counted(int count, String noun) =>
        '<b>${grouped(count)}</b> ${count == 1 ? noun : '${noun}s'}';
    final points = trend.points;
    final facts = [
      switch (trend.package) {
        final package? => 'package <b>${escaped(package)}</b>',
        null => 'no package name',
      },
      if (trend.branches.isNotEmpty)
        'on ${trend.branches.map((branch) => '<b>${escaped(branch)}</b>').join(', ')}',
      switch (points) {
        [final only] => '<b>1</b> point on <b>${only.day}</b>',
        [final first, ..., final last] =>
          '${counted(points.length, 'point')} from <b>${first.day}</b> to '
              '<b>${last.day}</b>',
        [] => 'no point',
      },
      counted(trend.snapshots, 'snapshot'),
      if (trend.passedBy.records > 0)
        '<b>${grouped(trend.passedBy.records)}</b> passed by',
      if (trend.filesSkipped > 0)
        '${counted(trend.filesSkipped, 'file')} skipped',
    ];
    return [
      '<header>',
      '<h1>assay trend</h1>',
      '<ul class="meta">${facts.map((fact) => '<li>$fact</li>').join()}</ul>',
      ?_lastPoint(points.lastOrNull),
      ..._passedBy(trend.passedBy),
      '</header>',
    ].join('\n');
  }

  /// What the reading passed by, [passedBy], as the console form says it:
  /// the records of other packages and of a newer version, counted, and
  /// each record that this version does not read, by its place and why.
  static List<String> _passedBy(SnapshotsPassedBy passedBy) => [
    if (passedBy.phrases(code: _named, counted: false) case final phrases
        when phrases.isNotEmpty)
      '<p class="last">Passed by: ${SnapshotsPassedBy.joined(phrases)}.</p>',
    for (final refusal in passedBy.unread)
      '<p class="last">Passed by: ${escaped(refusal.message)}</p>',
  ];

  /// [text], a name a record holds, as the page writes it in a sentence.
  static String _named(String text) => '<b>${escaped(text)}</b>';

  /// The versions and the configuration of [point], the last; `null` where
  /// there is no point.
  static String? _lastPoint(TrendPoint? point) {
    if (point == null) return null;
    final versions = point.versions;
    final configuration = point.configuration;
    final parts = [
      'assay <b>${escaped(versions.assay)}</b>',
      'assay_lints <b>${escaped(versions.assayLints ?? 'unknown')}</b>',
      if (configuration == null)
        'the configuration in error'
      else ...[
        'preset <b>${escaped(configuration.preset ?? 'none')}</b>',
        '<b>${grouped(configuration.rulesOn)}</b> rules on',
      ],
    ];
    return '<p class="last">At the last point: ${parts.join(', ')}</p>';
  }

  /// The latest value of each series of [trend], with how it moved since
  /// the first point that holds it.
  static String _latest(Trend trend) => [
    '<section class="cards" aria-label="Latest values">',
    for (final series in trend.series) _card(series, trend.points),
    '</section>',
  ].join('\n');

  /// The card of [series] over [points]: its value at the last point that
  /// holds it, how it moved since the first that does, and where both are.
  static String _card(TrendSeries series, List<TrendPoint> points) {
    final held = [
      for (final point in points)
        if (series.valueAt(point) case final value?)
          (point: point, value: value),
    ];
    final where = switch (held) {
      [] => 'no point holds it',
      [final only] => 'at ${_nameOf(only.point)}, the only point that holds it',
      [final first, ..., final last] =>
        'at ${_nameOf(last.point)}, from ${escaped(first.value.text)} at '
            '${_nameOf(first.point)}',
    };
    final change = switch (held) {
      [final first, _, ...] => series.change(first.value, held.last.value),
      _ => null,
    };
    return [
      '<article class="card">',
      '<h3>${series.label}</h3>',
      '<div class="top"><span class="value">'
          '${escaped(held.lastOrNull?.value.text ?? '–')}</span>'
          '${change == null ? '' : '<span class="change">$change</span>'}'
          '</div>',
      '<p class="where">$where</p>',
      '</article>',
    ].join('\n');
  }

  /// How the page names [point]: by its day and its commit.
  static String _nameOf(TrendPoint point) => switch (point.shortCommit) {
    final commit? => '${point.day} <code>${escaped(commit)}</code>',
    null => point.day,
  };

  static final String _foot = [
    '<footer>',
    '<h2>How the points are made</h2>',
    '<p>A point is a commit: the latest snapshot of the gate and the latest '
        'snapshot of <code>metrics</code> taken at it, merged. A snapshot '
        'taken at no commit is a point alone. The time of a point is that of '
        'its commit, else the moment of its snapshot, and the points stand in '
        'the order of their times. A part a point does not hold is a gap in '
        'its series, never a zero.</p>',
    '<p>The charts set the points side by side in that order, not by their '
        'times: the days under a chart are those of the first point, the '
        'last and the events about the series, where there is room.</p>',
    '<p>An event is between a point and the last earlier point that holds '
        'what it is about: the preset, the versions of assay and of '
        'assay_lints, the rules on or the limit of a metric changed, the '
        'baseline grew, the gate failed or passed again, or a gate condition '
        'went from passed to failed or back.</p>',
    '<h2>How each series is counted</h2>',
    '<dl>',
    for (final (term, counted) in _counted)
      '<div><dt>$term</dt><dd>$counted</dd></div>',
    '</dl>',
    '<p>This page judges nothing: it shows what the snapshots hold.</p>',
    '</footer>',
  ].join('\n');

  static const _counted = [
    ('Gate status', 'Whether the gate passed, from its snapshot.'),
    (
      'Blocking violations, Advisory violations',
      'The violations the gate found in each tier, new and known together.',
    ),
    (
      'Entries in the baseline',
      'Its size where the gate judged; 0 where it judged a project without '
          'a baseline file.',
    ),
    ('Suppressions', 'The suppressions of the files the gate judged.'),
    (
      'Line coverage',
      'The share of the coverable lines a test run covered, rounded down to '
          'a tenth: the gate&#39;s where its snapshot holds it, else that of '
          '<code>metrics</code>.',
    ),
    (
      'Duplicated code',
      'The share of the code lines in duplicated regions, rounded up to a '
          'tenth: the gate&#39;s where its snapshot holds it, else that of '
          '<code>metrics</code>.',
    ),
    (
      'Over limit, of each metric a rule limits',
      'How many values <code>metrics</code> measured over the limit, at a '
          'point that gives the metric a limit.',
    ),
    (
      'Mean cognitive complexity',
      'The sum of the cognitive complexity of the functions '
          '<code>metrics</code> measured, over their number, to a tenth, a '
          'half rounded up.',
    ),
  ];
}
