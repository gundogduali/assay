import 'package:assay_cli/src/reporters/html_cells.dart';
import 'package:assay_cli/src/reporters/html_coverage.dart';
import 'package:assay_cli/src/reporters/html_duplication.dart';
import 'package:assay_cli/src/reporters/html_text.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/metric_values.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/version.dart';

/// The head of the HTML metric report of [result], which carries
/// [metrics], written at [writtenAt]: the title, the package, assay's
/// version, the time, the preset and the number of files.
String headSection(
  AssayResult result,
  MetricReport metrics,
  DateTime writtenAt,
) {
  final facts = [
    if (metrics.package case final package?)
      'package <b>${escaped(package)}</b>',
    'assay <b>${escaped(assayVersion)}</b>',
    'written <time datetime="${datetimeOf(writtenAt)}">'
        '<b>${writtenText(writtenAt)}</b></time>',
    'preset <b>${_presetText(result)}</b>',
    '<b>${grouped(result.filesJudged)}</b> '
        '${result.filesJudged == 1 ? 'file' : 'files'} measured'
        '${result.scope == ResultScope.paths ? ' in the given paths' : ''}',
    if (result.filesNotJudged > 0)
      '<b>${grouped(result.filesNotJudged)}</b> not measured',
  ];
  return [
    '<header>',
    '<h1>assay metric report</h1>',
    '<ul class="meta">${facts.map((fact) => '<li>$fact</li>').join()}</ul>',
    '</header>',
  ].join('\n');
}

String _presetText(AssayResult result) {
  final configuration = result.configuration;
  final preset = configuration.preset;
  if (preset == null) return 'none';
  return configuration.presetIsDevelopmentVariant
      ? '${escaped(preset)} (development variant)'
      : escaped(preset);
}

/// [at] as the head of the report writes it, to the minute with its offset
/// from UTC, as `2026-11-23 14:05 UTC+03:00`.
String writtenText(DateTime at) =>
    '${at.year}-${_two(at.month)}-${_two(at.day)} '
    '${_two(at.hour)}:${_two(at.minute)} UTC${_offsetOf(at)}';

/// [at] as the `datetime` of a `<time>` element holds it, a global date and
/// time: to the millisecond, with its offset from UTC, as
/// `2026-11-23T14:05:09.123+03:00`, and `Z` for no offset.
String datetimeOf(DateTime at) {
  final offset = _offsetOf(at);
  return '${at.year}-${_two(at.month)}-${_two(at.day)}'
      'T${_two(at.hour)}:${_two(at.minute)}:${_two(at.second)}'
      '.${'${at.millisecond}'.padLeft(_digitsOfMilliseconds, '0')}'
      '${offset.isEmpty ? 'Z' : offset}';
}

/// The offset of [at] from UTC, as `+03:00`; empty for none.
String _offsetOf(DateTime at) {
  final offset = at.timeZoneOffset;
  final minutes = offset.inMinutes.abs();
  if (minutes == 0) return '';
  return '${offset.isNegative ? '-' : '+'}'
      '${_two(minutes ~/ Duration.minutesPerHour)}:'
      '${_two(minutes % Duration.minutesPerHour)}';
}

String _two(int number) => '$number'.padLeft(2, '0');

const _digitsOfMilliseconds = 3;

/// The block of the configuration errors of [result], under which nothing
/// was measured.
String configurationErrorsSection(AssayResult result) => [
  '<section class="errors" role="alert">',
  '<h2>Nothing was measured: the configuration is in error</h2>',
  '<ul>',
  for (final error in result.configuration.errors)
    '<li><code>${escaped(error.file)}</code>'
        '${error.key == null ? '' : ' <code>${escaped(error.key ?? '')}</code>'}'
        ': ${escaped(error.message)}</li>',
  '</ul>',
  '</section>',
].join('\n');

/// The summary of [metrics]: a block for each metric with its limit, the
/// paths where the limit is not in effect, the highest value with its
/// place, how many were measured, and how many values are over the limit;
/// a block of the line coverage where a coverage report was given; and a
/// block of the duplicated code where `duplicated_code` is on.
String summarySection(MetricReport metrics) => [
  '<section class="cards" aria-label="Summary">',
  for (final summary in metrics.summaries)
    _card(summary, metrics.limitOf(summary.metric)),
  if (metrics.coverage case final coverage?) coverageCard(coverage),
  if (metrics.duplication case final duplication?) duplicationCard(duplication),
  '</section>',
].join('\n');

String _card(MetricSummary summary, MetricLimit limit) {
  final highest = summary.highest;
  final unit = summary.metric.unit;
  return [
    '<article class="card">',
    '<div class="title"><h3>${headingOf(summary.metric)}</h3>'
        '<span class="limit-of">${limitWords(limit)}</span></div>',
    '<div class="top"><span class="value">'
        '${highest == null ? '&#8211;' : grouped(highest.value.value)}</span>'
        '<span class="label">'
        '${highest == null ? 'nothing measured' : 'highest'}</span></div>',
    if (highest != null) '<p class="where">${_placeOf(highest)}</p>',
    '<dl>',
    '<div><dt>Measured</dt><dd>${grouped(summary.measured)} '
        '${summary.measured == 1 ? unit.noun : unit.plural}</dd></div>',
    '<div><dt>Over the limit</dt><dd>${_overText(summary, limit)}</dd></div>',
    '</dl>',
    ?_excluded(limit),
    '</article>',
  ].join('\n');
}

/// The line on the paths where [limit] is not in effect, or none.
String? _excluded(MetricLimit limit) {
  if (limit.max.max == null || limit.exclude.isEmpty) return null;
  final paths = [
    for (final path in limit.exclude) '<code>${escaped(path)}</code>',
  ];
  return '<p class="excluded">No limit in ${paths.join(', ')}</p>';
}

String _placeOf(MeasuredItem item) => switch (item.name) {
  final name? =>
    '${escaped(name)}<span class="path">${breakable(item.file)}:'
        '${item.line}</span>',
  null => '<span class="path">${breakable(item.file)}</span>',
};

/// How many values of [summary] are over [limit], with how many of them a
/// suppression silences and how many the violation of another limit rule
/// takes over; a dash where the metric has no limit.
String _overText(MetricSummary summary, MetricLimit limit) {
  if (limit.max.max == null) return '&#8211;';
  if (summary.overLimit == 0) return '0';
  final unreported = [
    if (summary.suppressed > 0)
      '$quietMark${grouped(summary.suppressed)} suppressed',
    if (summary.takenOver > 0)
      '$quietMark${grouped(summary.takenOver)} taken over',
  ];
  final unreportedText = unreported.isEmpty
      ? ''
      : ' (${unreported.join(', ')})';
  return '$overMark${grouped(summary.overLimit)}$unreportedText';
}

/// The list of the files of [result] that were not measured, each with
/// its compile errors; `null` when every file was measured.
String? notMeasuredSection(AssayResult result) {
  final files = [
    for (final file in result.files)
      if (file.status == FileStatus.notJudged) file.path,
  ]..sort();
  if (files.isEmpty) return null;
  return [
    '<section class="table" id="not-measured">',
    '<h2>Not measured</h2>',
    '<ul class="unmeasured">',
    for (final file in files)
      '<li><code>${escaped(file)}</code>'
          '${_errorsOf(file, result.compileErrors)}</li>',
    '</ul>',
    '</section>',
  ].join('\n');
}

String _errorsOf(String file, List<CompileError> errors) {
  final own = [
    for (final error in errors)
      if (error.file == file)
        '<li>${error.range.startLine}:${error.range.startColumn} '
            '<code>${escaped(error.code)}</code> '
            '${escaped(error.message)}</li>',
  ];
  return own.isEmpty ? '' : '<ul>${own.join()}</ul>';
}

/// The foot of the report: how each metric is counted, with the rule that
/// limits it, and what a value over its limit is; how code lines are
/// counted; and how line coverage and duplicated code are counted, where
/// the report holds them, [withCoverage] and [withDuplication].
String footSection({
  bool withCoverage = false,
  bool withDuplication = false,
}) => [
  '<footer>',
  '<h2>How each metric is counted</h2>',
  '<dl>',
  for (final metric in Metric.values)
    '<div><dt>${headingOf(metric)}'
        '${switch (metric.limitRule) {
          final rule? => ' <code>$rule</code>',
          null => ' (no limit rule)',
        }}</dt><dd>${_counted[metric] ?? ''}</dd></div>',
  codeLinesCounted,
  if (withCoverage) coverageCounted,
  if (withDuplication) duplicationCounted,
  '</dl>',
  '<p>A value over its limit is a violation of the limit rule, which '
      '<code>assay check</code> and <code>assay gate</code> report, unless a '
      'suppression silences it or the violation of another limit rule at '
      'the same function takes it over. This report judges nothing.</p>',
  '</footer>',
].join('\n');

const Map<Metric, String> _counted = {
  Metric.cyclomaticComplexity:
      'Per function: 1, and one more for each branch point of its body: an '
      'if, a loop, a case, a catch clause, a conditional expression, and '
      'each <code>&amp;&amp;</code>, <code>||</code> and <code>??</code>. '
      'A function declared inside it counts its own.',
  Metric.cognitiveComplexity:
      'Per function: 0, and more for each break in its flow, the deeper it '
      'stands the more: an if, a conditional expression, a switch, a loop '
      'and a catch clause add 1 and the level they stand at; an else if, an '
      'else, a jump to a label and each run of <code>&amp;&amp;</code> or '
      'of <code>||</code> add 1. Shorthand such as <code>??</code> and '
      '<code>?.</code>, try, finally and assert add nothing. A function '
      'declared inside it counts its own.',
  Metric.functionLength:
      'Per function: the lines of its body that carry code. Blank lines and '
      'lines that hold only a comment are not counted.',
  Metric.nestingDepth:
      'Per function: the most control-flow statements of its body that '
      'stand one inside the other (if, for, while, do, switch, try).',
  Metric.parameterCount:
      'Per function: its parameters, positional and named, required and '
      'optional.',
  Metric.methodsPerClass:
      'Per class, mixin, extension, enum or extension type: the methods and '
      'operators it declares, instance and static. Constructors, getters, '
      'setters and fields are not counted.',
  Metric.fileLength:
      'Per file: its lines, blank lines and comments among them.',
};
