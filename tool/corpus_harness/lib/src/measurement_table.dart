import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/measurement.dart';
import 'package:corpus_harness/src/ship_gate.dart';
import 'package:meta/meta.dart';

/// What a measurement table says of the run it is the table of, above its
/// rules.
@immutable
final class MeasurementRun {
  /// Creates the description of a measurement run.
  const MeasurementRun({
    required this.assayVersion,
    required this.dartVersion,
    required this.corpusState,
    required this.corpusName,
    required this.date,
    required this.corpusTasks,
  });

  /// The version of assay that judged the samples.
  final String assayVersion;

  /// The version of the Dart SDK whose standard analysis command judged the
  /// blocking SDK lints.
  final String dartVersion;

  /// The identifier of the state the corpus was in.
  final String corpusState;

  /// The corpus directory as the run was given it, with forward slashes.
  final String corpusName;

  /// The day of the run, as `yyyy-mm-dd`.
  final String date;

  /// How many corpus tasks the corpus has.
  final int corpusTasks;
}

/// The table of the measurement run [run], as Markdown: per rule, and per
/// blocking SDK lint, its reports, its false-positive rate, its catch rate
/// and whether it meets the ship gate, under the assay version, the version
/// of the Dart SDK and the identifier of the corpus state.
///
/// After the table come every report that still lacks an adjudication, in a
/// form to copy into the sample's adjudication file, the files that are not
/// judged, and the adjudications that decide nothing.
String renderMeasurementTable(
  CorpusMeasurement measurement,
  MeasurementRun run,
) {
  final corpusName = run.corpusName;
  final lines = <String>[
    '# Corpus measurement of ${run.date}',
    '',
    ..._head(measurement, run),
    '',
    ..._rules(measurement.rules),
    ..._sdkLints(measurement.rules),
    '## Reports that lack an adjudication',
    '',
    ..._pending(measurement.pending, corpusName),
    '',
    '## Files not judged',
    '',
    ..._notJudged(measurement.samples, corpusName),
    '',
    '## Adjudications that decide nothing',
    '',
    ..._unused(measurement.unused, corpusName),
    '',
  ];
  return lines.join('\n');
}

/// The table at the head of the table of [run], which measured
/// [measurement]: what was measured, on what, and by which ship gate.
List<String> _head(CorpusMeasurement measurement, MeasurementRun run) {
  final samples = [for (final judged in measurement.samples) judged.sample];
  final tasksWithSamples = {for (final sample in samples) sample.task};
  final providers = {
    for (final sample in samples) sample.provenance.provider,
  }.toList()..sort();
  final blocking = ShipGate.thresholdPercentOf(Tier.blocking);
  final advisory = ShipGate.thresholdPercentOf(Tier.advisory);
  return [
    '| | |',
    '|---|---|',
    '| assay version | ${run.assayVersion} |',
    '| Dart SDK of the standard analysis command | ${run.dartVersion} |',
    '| Corpus state | `${run.corpusState}` |',
    '| Corpus | `${run.corpusName}` |',
    '| Corpus samples | ${samples.length}, of ${tasksWithSamples.length} of '
        'the ${run.corpusTasks} corpus tasks |',
    '| Providers | ${providers.isEmpty ? 'none' : providers.join(', ')} |',
    '| Ship gate (provisional numbers) | every report adjudicated; at least '
        '${ShipGate.minimumReports} reports; false-positive rate at or below '
        '$blocking% for a blocking rule, $advisory% for an advisory rule; a '
        'blocking SDK lint is held to the threshold of a blocking rule |',
  ];
}

/// The section on the rules of assay among [rules]: one row for each, and
/// below the rows what the columns mean.
List<String> _rules(List<RuleMeasurement> rules) => [
  '## Rules',
  '',
  ..._rows('Rule', [
    for (final rule in rules)
      if (rule.rule.source == ViolationSource.assay) rule,
  ]),
  '',
  'A report on a labelled defect of a class its rule names is a true '
      'report. The false-positive rate is the reports adjudicated false '
      'over all reports of the rule. The catch rate is the labelled '
      'defects of the classes the rule names that the rule reports, over '
      'all such labelled defects; it is reported and is not a condition '
      'of the ship gate.',
  '',
];

/// The section on the blocking SDK lints among [rules], which the standard
/// analysis command judged: one row for each.
List<String> _sdkLints(List<RuleMeasurement> rules) => [
  '## Blocking SDK lints',
  '',
  ..._rows('SDK lint', [
    for (final rule in rules)
      if (rule.rule.source == ViolationSource.sdk) rule,
  ]),
  '',
  'The standard analysis command judged each corpus sample, in the files '
      "that assay's engine judged, under the SDK lints, severities and "
      'language modes of the strict preset, whatever the options files of '
      'the sample say. The columns mean what they mean for a rule.',
  '',
];

/// The rows of [rules] under a header whose first column names [what] a
/// row is.
List<String> _rows(String what, List<RuleMeasurement> rules) => [
  '| $what | Tier | Reports | On a label | Adjudicated real '
      '| Adjudicated false | Not adjudicated | False-positive rate '
      '| Catch rate | Ship gate |',
  '|---|---|---:|---:|---:|---:|---:|---:|---:|---|',
  for (final rule in rules)
    '| `${rule.rule.name}` | ${rule.rule.tier.name} | ${rule.reports} '
        '| ${rule.onLabel} | ${rule.adjudicatedReal} '
        '| ${rule.adjudicatedFalse} | ${rule.notAdjudicated} '
        '| ${_rate(rule.falsePositiveRate)} | ${_rate(rule.catchRate)} '
        '| ${_shipGate(rule)} |',
];

String _rate(Rate? rate) =>
    rate == null ? 'n/a' : '${rate.percent} (${rate.part} of ${rate.whole})';

String _shipGate(RuleMeasurement rule) {
  final verdict = rule.shipGate;
  if (verdict.isMet) return 'met';
  final threshold = ShipGate.thresholdPercentOf(rule.rule.tier);
  final reasons = [
    for (final condition in verdict.failed)
      switch (condition) {
        ShipGateCondition.everyReportAdjudicated =>
          '${rule.notAdjudicated} of its reports not adjudicated',
        ShipGateCondition.enoughReports =>
          'fewer than ${ShipGate.minimumReports} reports',
        ShipGateCondition.falsePositiveRateWithinThreshold =>
          'false-positive rate above $threshold%',
      },
  ];
  return 'not met: ${reasons.join('; ')}';
}

List<String> _pending(List<PendingAdjudication> pending, String corpusName) {
  if (pending.isEmpty) return const ['None.'];
  final bySample = <CorpusSample, List<Report>>{};
  for (final PendingAdjudication(:sample, :report) in pending) {
    (bySample[sample] ??= []).add(report);
  }
  return [
    '${pending.length}. Each is to be decided by hand. Copy an entry into '
        'the list of the file named above it, set `verdict` to '
        '`${AdjudicationVerdict.realDefect.key}` or '
        '`${AdjudicationVerdict.falsePositive.key}`, and fill in `note`, '
        '`adjudicated_by` and `adjudicated_on` (yyyy-mm-dd).',
    for (final MapEntry(key: sample, value: reports) in bySample.entries) ...[
      '',
      '`$corpusName/${sample.directory}/${CorpusLayout.adjudications}`',
      '',
      '```yaml',
      for (final report in reports) ...[
        '  - fingerprint: ${report.fingerprint}',
        '    rule: ${report.rule}',
        '    file: ${report.file}',
        '    line: ${report.line}',
        '    text: ${jsonEncode(report.text)}',
        '    verdict:',
        '    note:',
        '    adjudicated_by:',
        '    adjudicated_on:',
      ],
      '```',
    ],
  ];
}

List<String> _notJudged(List<JudgedSample> samples, String corpusName) {
  final lines = [
    for (final JudgedSample(:sample, :notJudged) in samples)
      for (final file in notJudged)
        '- `$corpusName/${sample.directory}/${CorpusLayout.package}/'
            '${file.file}`, ${file.firstError}',
  ];
  if (lines.isEmpty) return const ['None.'];
  return [
    'A file that does not compile is not judged: no rule and no SDK lint '
        'was applied to it, it has no report, and a labelled defect in it '
        'counts as not caught. A package whose dependencies were not fetched '
        'does not compile.',
    '',
    ...lines,
  ];
}

List<String> _unused(List<UnusedAdjudication> unused, String corpusName) {
  if (unused.isEmpty) return const ['None.'];
  return [
    for (final UnusedAdjudication(:sample, :adjudication, :reason) in unused)
      '- `$corpusName/${sample.directory}/${CorpusLayout.adjudications}`, '
          '`${adjudication.fingerprint}` (`${adjudication.rule}`): '
          '${switch (reason) {
            UnusedReason.noSuchReport => 'no report has this fingerprint',
            UnusedReason.reportIsOnLabel => 'the report is on a label, which makes it a true report already',
          }}.',
  ];
}
