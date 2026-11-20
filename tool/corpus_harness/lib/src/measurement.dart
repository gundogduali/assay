import 'package:assay/assay.dart';
import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/ship_gate.dart';
import 'package:meta/meta.dart';

/// A rule as the measurement needs it: its name and its tier.
@immutable
final class MeasuredRule {
  /// Creates the record of the rule named [name].
  const MeasuredRule({required this.name, required this.tier});

  /// The name of the rule.
  final String name;

  /// The tier of the rule, which decides its ship threshold.
  final Tier tier;
}

/// One report of a rule on a corpus sample: a violation that assay's engine
/// found in the sample's package.
@immutable
final class Report {
  /// Creates a report.
  const Report({
    required this.rule,
    required this.file,
    required this.line,
    required this.column,
    required this.endLine,
    required this.text,
    required this.fingerprint,
  });

  /// The name of the rule that reported.
  final String rule;

  /// The file of the report, relative to the root of the sample's package,
  /// with forward slashes.
  final String file;

  /// The line the report starts on, counted from one.
  final int line;

  /// The column the report starts at, counted from one.
  final int column;

  /// The line the report ends on, counted from one.
  final int endLine;

  /// The text of the line the report starts on, trimmed.
  final String text;

  /// The published form of the fingerprint of the violation.
  final String fingerprint;
}

/// A file of a corpus sample that does not compile, so that no rule was
/// applied to it.
@immutable
final class NotJudgedFile {
  /// Creates the record of [file].
  const NotJudgedFile({required this.file, required this.firstError});

  /// The file, relative to the root of the sample's package.
  final String file;

  /// The first compile error of the file, with its line.
  final String firstError;
}

/// A corpus sample with what assay's engine found in it.
@immutable
final class JudgedSample {
  /// Creates the record of [sample]. Its lists are kept in the order given.
  JudgedSample({
    required this.sample,
    required Iterable<Report> reports,
    required Iterable<NotJudgedFile> notJudged,
  }) : reports = List.unmodifiable(reports),
       notJudged = List.unmodifiable(notJudged);

  /// The sample.
  final CorpusSample sample;

  /// Every report of every rule on the sample.
  final List<Report> reports;

  /// The files of the sample that do not compile.
  final List<NotJudgedFile> notJudged;
}

/// A share: [part] out of [whole].
@immutable
final class Rate {
  /// Creates the share of [part] in [whole], which is above zero.
  const Rate(this.part, this.whole) : assert(whole > 0, 'A share of nothing.');

  /// How many of the [whole] count.
  final int part;

  /// How many there are.
  final int whole;

  /// The share in percent, with one decimal.
  String get percent => '${(part * 100 / whole).toStringAsFixed(1)}%';
}

/// What the corpus says about one rule.
@immutable
final class RuleMeasurement {
  /// Creates the measurement of [rule].
  const RuleMeasurement({
    required this.rule,
    required this.reports,
    required this.onLabel,
    required this.adjudicatedReal,
    required this.adjudicatedFalse,
    required this.labelledDefects,
    required this.caughtDefects,
  });

  /// The rule.
  final MeasuredRule rule;

  /// How many reports the rule has on the corpus.
  final int reports;

  /// How many of them fall on a labelled defect of a class the rule names.
  /// They are true reports.
  final int onLabel;

  /// How many of the others are adjudicated as real defects.
  final int adjudicatedReal;

  /// How many of the others are adjudicated as false positives.
  final int adjudicatedFalse;

  /// How many labelled defects of the classes the rule names the corpus has.
  final int labelledDefects;

  /// How many of them the rule reports.
  final int caughtDefects;

  /// How many reports still lack an adjudication.
  int get notAdjudicated =>
      reports - onLabel - adjudicatedReal - adjudicatedFalse;

  /// The false-positive rate: the reports adjudicated false over all reports
  /// of the rule. `null` for a rule with no report.
  Rate? get falsePositiveRate =>
      reports == 0 ? null : Rate(adjudicatedFalse, reports);

  /// The catch rate: the labelled defects of the rule's classes that the
  /// rule reports, over all such labelled defects. `null` when the corpus
  /// has no such labelled defect.
  Rate? get catchRate =>
      labelledDefects == 0 ? null : Rate(caughtDefects, labelledDefects);

  /// Whether the rule meets the ship gate.
  ShipGateVerdict get shipGate => ShipGate.judge(
    tier: rule.tier,
    reports: reports,
    notAdjudicated: notAdjudicated,
    adjudicatedFalse: adjudicatedFalse,
  );
}

/// A report that still lacks an adjudication.
@immutable
final class PendingAdjudication {
  /// Creates the record of [report], a report on [sample].
  const PendingAdjudication({required this.sample, required this.report});

  /// The sample the report is on.
  final CorpusSample sample;

  /// The report.
  final Report report;
}

/// Why an adjudication decides nothing.
enum UnusedReason {
  /// No report of the sample has its fingerprint: the line was edited, the
  /// rule changed, or the fingerprint is mistyped.
  noSuchReport,

  /// The report falls on a label, which makes it a true report already.
  reportIsOnLabel,
}

/// An adjudication that decides nothing.
@immutable
final class UnusedAdjudication {
  /// Creates the record of [adjudication], an adjudication of [sample].
  const UnusedAdjudication({
    required this.sample,
    required this.adjudication,
    required this.reason,
  });

  /// The sample the adjudication belongs to.
  final CorpusSample sample;

  /// The adjudication.
  final Adjudication adjudication;

  /// Why it decides nothing.
  final UnusedReason reason;
}

/// What one measurement run found.
@immutable
final class CorpusMeasurement {
  /// Creates a measurement. Its lists are kept in the order given.
  CorpusMeasurement({
    required Iterable<JudgedSample> samples,
    required Iterable<RuleMeasurement> rules,
    required Iterable<PendingAdjudication> pending,
    required Iterable<UnusedAdjudication> unused,
  }) : samples = List.unmodifiable(samples),
       rules = List.unmodifiable(rules),
       pending = List.unmodifiable(pending),
       unused = List.unmodifiable(unused);

  /// The samples that were measured.
  final List<JudgedSample> samples;

  /// The measurement of every rule, in the order the rules were given.
  final List<RuleMeasurement> rules;

  /// Every report that still lacks an adjudication, sample by sample.
  final List<PendingAdjudication> pending;

  /// Every adjudication that decides nothing.
  final List<UnusedAdjudication> unused;

  /// The measurement of the rule named [name].
  RuleMeasurement rule(String name) =>
      rules.firstWhere((measured) => measured.rule.name == name);
}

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
  final counts = {for (final rule in rules) rule.name: _Counts()};
  final pending = <PendingAdjudication>[];
  final unused = <UnusedAdjudication>[];

  for (final JudgedSample(:sample, :reports) in samples) {
    final adjudications = {
      for (final adjudication in sample.adjudications)
        adjudication.fingerprint: adjudication,
    };
    final used = <String>{};
    final onLabel = <String>{};
    final caught = <String, Set<DefectLabel>>{};

    for (final report in reports) {
      final count = counts[report.rule];
      if (count == null) continue;
      count.reports++;
      final classes = defectClasses.classesOf(report.rule);
      final labels = [
        for (final label in sample.labels)
          if (classes.contains(label.defectClass) && _isOn(report, label))
            label,
      ];
      if (labels.isNotEmpty) {
        count.onLabel++;
        onLabel.add(report.fingerprint);
        caught.putIfAbsent(report.rule, () => {}).addAll(labels);
        continue;
      }
      final adjudication = adjudications[report.fingerprint];
      if (adjudication == null) {
        pending.add(PendingAdjudication(sample: sample, report: report));
        continue;
      }
      used.add(report.fingerprint);
      switch (adjudication.verdict) {
        case AdjudicationVerdict.realDefect:
          count.adjudicatedReal++;
        case AdjudicationVerdict.falsePositive:
          count.adjudicatedFalse++;
      }
    }

    for (final rule in rules) {
      final classes = defectClasses.classesOf(rule.name);
      final count = counts[rule.name];
      if (count == null) continue;
      count
        ..labelledDefects += sample.labels
            .where((label) => classes.contains(label.defectClass))
            .length
        ..caughtDefects += caught[rule.name]?.length ?? 0;
    }
    for (final adjudication in sample.adjudications) {
      if (used.contains(adjudication.fingerprint)) continue;
      unused.add(
        UnusedAdjudication(
          sample: sample,
          adjudication: adjudication,
          reason: onLabel.contains(adjudication.fingerprint)
              ? UnusedReason.reportIsOnLabel
              : UnusedReason.noSuchReport,
        ),
      );
    }
  }

  return CorpusMeasurement(
    samples: samples,
    rules: [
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
    ],
    pending: pending,
    unused: unused,
  );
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
