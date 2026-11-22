import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/measurement.dart';

/// Measures [rules] on [samples].
///
/// A report that falls on a labelled defect of a class its rule names in
/// [defectClasses] is a true report: the label is in the report's file and
/// shares at least one line with it. Every other report is what its
/// adjudication says, found by fingerprint, or still lacks one.
CorpusMeasurement measure({
  required List<MeasuredRule> rules,
  required DefectClasses defectClasses,
  required List<JudgedSample> samples,
}) {
  final measuring = _Measuring(rules, defectClasses);
  for (final JudgedSample(:sample, :reports) in samples) {
    final inSample = _SampleMeasuring(measuring, sample);
    reports.forEach(inSample.add);
    inSample.close();
  }
  return CorpusMeasurement(
    samples: samples,
    rules: measuring.ofRules,
    pending: measuring.pending,
    unused: measuring.unused,
  );
}

/// The measuring of rules on samples while it runs: what was counted for
/// each rule so far, and what the samples left open.
final class _Measuring {
  _Measuring(this.rules, this.defectClasses)
    : counts = {for (final rule in rules) rule.name: _Counts()};

  final List<MeasuredRule> rules;
  final DefectClasses defectClasses;

  /// What was counted for each rule, by its name.
  final Map<String, _Counts> counts;

  final pending = <PendingAdjudication>[];
  final unused = <UnusedAdjudication>[];

  /// The measurement of each rule, in the order the rules were given.
  List<RuleMeasurement> get ofRules => [
    for (final rule in rules)
      if (counts[rule.name] case final count?)
        RuleMeasurement(
          rule: rule,
          reports: count.reports,
          onLabel: count.onLabel,
          adjudicatedReal: count.adjudicatedReal,
          adjudicatedFalse: count.adjudicatedFalse,
          labelledDefects: count.labelledDefects,
          caughtDefects: count.caughtDefects,
        ),
  ];
}

/// The measuring of the reports of one sample.
final class _SampleMeasuring {
  _SampleMeasuring(this._all, this._sample)
    : _adjudications = {
        for (final adjudication in _sample.adjudications)
          adjudication.fingerprint: adjudication,
      };

  final _Measuring _all;
  final CorpusSample _sample;

  /// The adjudications of the sample, by fingerprint.
  final Map<String, Adjudication> _adjudications;

  /// The fingerprints of the reports an adjudication decided.
  final _used = <String>{};

  /// The fingerprints of the reports that fall on a label.
  final _onLabel = <String>{};

  /// The labelled defects each rule caught, by the name of the rule.
  final _caught = <String, Set<DefectLabel>>{};

  /// Counts [report]: on a label, adjudicated, or still lacking an
  /// adjudication. A report of a rule that is not measured is not counted.
  void add(Report report) {
    final count = _all.counts[report.rule];
    if (count == null) return;
    count.reports++;
    final classes = _all.defectClasses.classesOf(report.rule);
    final labels = [
      for (final label in _sample.labels)
        if (classes.contains(label.defectClass) && _isOn(report, label)) label,
    ];
    if (labels.isNotEmpty) {
      count.onLabel++;
      _onLabel.add(report.fingerprint);
      _caught.putIfAbsent(report.rule, () => {}).addAll(labels);
      return;
    }
    final adjudication = _adjudications[report.fingerprint];
    if (adjudication == null) {
      _all.pending.add(PendingAdjudication(sample: _sample, report: report));
      return;
    }
    _used.add(report.fingerprint);
    switch (adjudication.verdict) {
      case AdjudicationVerdict.realDefect:
        count.adjudicatedReal++;
      case AdjudicationVerdict.falsePositive:
        count.adjudicatedFalse++;
    }
  }

  /// Counts, once every report of the sample is counted, the labelled
  /// defects of each rule and those it caught, and notes each adjudication
  /// that decided nothing.
  void close() {
    for (final rule in _all.rules) {
      final classes = _all.defectClasses.classesOf(rule.name);
      final count = _all.counts[rule.name];
      if (count == null) continue;
      count
        ..labelledDefects += _sample.labels
            .where((label) => classes.contains(label.defectClass))
            .length
        ..caughtDefects += _caught[rule.name]?.length ?? 0;
    }
    for (final adjudication in _sample.adjudications) {
      if (_used.contains(adjudication.fingerprint)) continue;
      _all.unused.add(
        UnusedAdjudication(
          sample: _sample,
          adjudication: adjudication,
          reason: _onLabel.contains(adjudication.fingerprint)
              ? UnusedReason.reportIsOnLabel
              : UnusedReason.noSuchReport,
        ),
      );
    }
  }
}

/// Whether [report] falls on [label]: same file, and a line in common.
bool _isOn(Report report, DefectLabel label) =>
    report.file == label.file &&
    report.line <= label.endLine &&
    report.endLine >= label.startLine;

final class _Counts {
  int reports = 0;
  int onLabel = 0;
  int adjudicatedReal = 0;
  int adjudicatedFalse = 0;
  int labelledDefects = 0;
  int caughtDefects = 0;
}
