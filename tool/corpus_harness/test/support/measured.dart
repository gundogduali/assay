/// Made-up samples, labels, reports and adjudications for the tests of the
/// measurement arithmetic.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:corpus_harness/corpus_harness.dart';

/// Two rules the arithmetic is tested with.
const testRules = [
  MeasuredRule(name: 'avoid_dynamic', tier: Tier.blocking),
  MeasuredRule(name: 'avoid_swallowed_errors', tier: Tier.blocking),
];

/// The defect classes those rules name.
final testDefectClasses = DefectClasses(
  classes: const {
    'untyped_value': 'A value is handled without a type.',
    'swallowed_error': 'An error is caught and dropped.',
  },
  ofRule: const {
    'avoid_dynamic': ['untyped_value'],
    'avoid_swallowed_errors': ['swallowed_error'],
  },
);

/// The measurement of one sample with [labels], [reports] and
/// [adjudications].
CorpusMeasurement measureOne({
  List<DefectLabel> labels = const [],
  List<Report> reports = const [],
  List<Adjudication> adjudications = const [],
}) => measure(
  rules: testRules,
  defectClasses: testDefectClasses,
  samples: [
    judged(
      'only',
      labels: labels,
      reports: reports,
      adjudications: adjudications,
    ),
  ],
);

/// A judged sample named [name].
JudgedSample judged(
  String name, {
  List<DefectLabel> labels = const [],
  List<Report> reports = const [],
  List<Adjudication> adjudications = const [],
}) => JudgedSample(
  sample: CorpusSample(
    task: 'a-task',
    name: name,
    provenance: const Provenance(
      task: 'a-task',
      agent: 'an-agent',
      agentVersion: '1.0',
      provider: 'a-provider',
      model: 'a-model',
      date: '2026-01-05',
    ),
    labels: labels,
    adjudications: adjudications,
  ),
  reports: reports,
  notJudged: const [],
);

/// A label on the lines [startLine] to [endLine] of [file].
DefectLabel label(
  String file,
  int startLine,
  int endLine,
  String defectClass,
) => DefectLabel(
  file: file,
  startLine: startLine,
  endLine: endLine,
  defectClass: defectClass,
  note: 'A note.',
  labelledBy: 'someone',
  labelledOn: '2026-01-06',
);

/// A report of [rule] that starts on [line] of [file], at its first column,
/// and ends on [endLine], which is [line] unless given.
Report report(String rule, String file, int line, {int? endLine}) => Report(
  rule: rule,
  file: file,
  line: line,
  column: 1,
  endLine: endLine ?? line,
  text: 'the text of line $line',
  fingerprint: _fingerprintAt(rule, file, line, 1),
);

/// What a test changes of a made-up report.
extension MadeUpReport on Report {
  /// Another report of the same rule on the same line, which starts at
  /// [column] and has a fingerprint of its own.
  Report atColumn(int column) => Report(
    rule: rule,
    file: file,
    line: line,
    column: column,
    endLine: endLine,
    text: text,
    fingerprint: _fingerprintAt(rule, file, line, column),
  );
}

/// The published fingerprint of a made-up report of [rule] that starts at
/// [line]:[column] of [file].
String _fingerprintAt(String rule, String file, int line, int column) =>
    Fingerprint(
      rule: rule,
      file: file,
      lineDigest: lineDigestOf('line $line column $column'),
      ordinal: 0,
    ).published;

/// The adjudication of [report] as [verdict].
Adjudication adjudication(Report report, AdjudicationVerdict verdict) =>
    Adjudication(
      fingerprint: report.fingerprint,
      rule: report.rule,
      verdict: verdict,
      note: 'A note.',
      adjudicatedBy: 'someone',
      adjudicatedOn: '2026-01-07',
    );
