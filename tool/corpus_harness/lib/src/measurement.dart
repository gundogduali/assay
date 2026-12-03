import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/ship_gate.dart';
import 'package:meta/meta.dart';

/// A rule as the measurement needs it: its name, its tier and what judges
/// it. A blocking SDK lint is measured as a rule of the blocking tier.
@immutable
final class MeasuredRule {
  /// Creates the record of the rule named [name], a rule of assay unless
  /// [source] says otherwise.
  const MeasuredRule({
    required this.name,
    required this.tier,
    this.source = ViolationSource.assay,
  });

  /// The name of the rule, or the code of the SDK lint.
  final String name;

  /// The tier of the rule, which decides its ship threshold.
  final Tier tier;

  /// What judges it: [ViolationSource.assay] for a rule of assay, judged by
  /// assay's engine, and [ViolationSource.sdk] for an SDK lint, judged by
  /// the standard analysis command.
  final ViolationSource source;
}

/// One report of a rule on a corpus sample: a violation that assay's engine,
/// or for an SDK lint the standard analysis command, found in the sample's
/// package.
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

  /// The report of [violation], whose first line has the text [text].
  Report.of(ResultViolation violation, {required String text})
    : this(
        rule: violation.rule,
        file: violation.file,
        line: violation.range.startLine,
        column: violation.range.startColumn,
        endLine: violation.range.endLine,
        text: text,
        fingerprint: violation.fingerprint.published,
      );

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

/// A corpus sample with what assay's engine, and the standard analysis
/// command, found in it.
@immutable
final class JudgedSample {
  /// Creates the record of [sample]. Its lists are kept in the order given.
  JudgedSample({
    required this.sample,
    required Iterable<Report> reports,
    required Iterable<NotJudgedFile> notJudged,
    Iterable<String> judgedFiles = const [],
  }) : reports = List.unmodifiable(reports),
       notJudged = List.unmodifiable(notJudged),
       judgedFiles = List.unmodifiable(judgedFiles);

  /// The sample.
  final CorpusSample sample;

  /// Every report of every rule on the sample.
  final List<Report> reports;

  /// The files of the sample that do not compile.
  final List<NotJudgedFile> notJudged;

  /// The files of the sample that assay's engine judged, each relative to
  /// the root of the sample's package, with forward slashes.
  final List<String> judgedFiles;
}

/// The text of the one-based [line] of [content] as a report holds it, with
/// each run of whitespace collapsed to one space: empty for a line that
/// [content] does not have.
String reportedLine(String content, int line) {
  final lines = content.split('\n');
  return line < 1 || line > lines.length ? '' : normalisedLine(lines[line - 1]);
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
  String get percent =>
      '${(part * _wholeInPercent / whole).toStringAsFixed(1)}%';

  /// A whole, in percent.
  static const _wholeInPercent = 100;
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

  /// The measurement of the rule named [name]. Throws a [StateError] for a
  /// rule that was not measured.
  RuleMeasurement rule(String name) => rules.firstWhere(
    (measured) => measured.rule.name == name,
    orElse: () => throw StateError('The rule $name was not measured.'),
  );
}
