import 'package:meta/meta.dart';

/// The names of the files and directories the corpus is made of.
abstract final class CorpusLayout {
  /// The directory of the corpus tasks, one directory per task.
  static const tasks = 'tasks';

  /// The directory of the corpus samples: one directory per task, and in it
  /// one directory per sample.
  static const samples = 'samples';

  /// The directory of the measurement tables, one per measurement run.
  static const measurements = 'measurements';

  /// The file that lists the defect classes and the classes each rule and
  /// each blocking SDK lint is meant to catch.
  static const defectClasses = 'defect_classes.yaml';

  /// The description of a corpus task, in its directory.
  static const task = 'task.yaml';

  /// The assignment text of a corpus task, given to the agent unchanged.
  static const assignment = 'assignment.md';

  /// The starter project of a corpus task that has one.
  static const starter = 'starter';

  /// The provenance record of a corpus sample.
  static const provenance = 'provenance.yaml';

  /// The defect labels of a corpus sample.
  static const labels = 'labels.yaml';

  /// The adjudications of a corpus sample.
  static const adjudications = 'adjudications.yaml';

  /// The agent's output of a corpus sample, a complete package.
  static const package = 'package';

  /// The file every package has at its root.
  static const pubspec = 'pubspec.yaml';
}

/// What a corpus task is written in.
enum TaskKind {
  /// Plain Dart.
  dart,

  /// Flutter.
  flutter,
}

/// One fixed programming assignment given to coding agents to produce corpus
/// samples.
@immutable
final class CorpusTask {
  /// Creates a corpus task.
  const CorpusTask({
    required this.id,
    required this.number,
    required this.title,
    required this.kind,
    required this.hasStarter,
    required this.assignment,
  });

  /// The identifier of the task: the name of its directory.
  final String id;

  /// The number of the task in the corpus task list.
  final int number;

  /// One line that says what the task is.
  final String title;

  /// What the task is written in.
  final TaskKind kind;

  /// Whether the agent is given a starter project with the assignment.
  final bool hasStarter;

  /// The assignment text given to the agent.
  final String assignment;
}

/// The provenance record of a corpus sample: what produced it.
@immutable
final class Provenance {
  /// Creates a provenance record.
  const Provenance({
    required this.task,
    required this.agent,
    required this.agentVersion,
    required this.provider,
    required this.model,
    required this.date,
  });

  /// The identifier of the corpus task the agent was given.
  final String task;

  /// The coding agent, as the sample's directory names it.
  final String agent;

  /// The version of the coding agent.
  final String agentVersion;

  /// The provider of the agent's model.
  final String provider;

  /// The model, as the sample's directory names it.
  final String model;

  /// The day the sample was generated, as `yyyy-mm-dd`.
  final String date;
}

/// A hand-written label that marks one defect in a corpus sample.
@immutable
final class DefectLabel {
  /// Creates a label.
  const DefectLabel({
    required this.file,
    required this.startLine,
    required this.endLine,
    required this.defectClass,
    required this.note,
    required this.labelledBy,
    required this.labelledOn,
  });

  /// The file of the defect, relative to the root of the sample's package,
  /// with forward slashes.
  final String file;

  /// The first line of the defect, counted from one.
  final int startLine;

  /// The last line of the defect, counted from one.
  final int endLine;

  /// The defect class of the defect.
  final String defectClass;

  /// What the defect is.
  final String note;

  /// Who labelled it.
  final String labelledBy;

  /// The day it was labelled, as `yyyy-mm-dd`.
  final String labelledOn;
}

/// What an adjudication says a report is.
enum AdjudicationVerdict {
  /// The report is at a real defect.
  realDefect('real_defect'),

  /// The report is not at a real defect.
  falsePositive('false_positive');

  const AdjudicationVerdict(this.key);

  /// The verdict as an adjudication writes it.
  final String key;
}

/// The hand-made decision on one report that falls on no label: a real
/// defect or a false positive. It is stored by the fingerprint of the
/// report, so that it survives the next run.
@immutable
final class Adjudication {
  /// Creates an adjudication.
  const Adjudication({
    required this.fingerprint,
    required this.rule,
    required this.verdict,
    required this.note,
    required this.adjudicatedBy,
    required this.adjudicatedOn,
  });

  /// The published form of the fingerprint of the report.
  final String fingerprint;

  /// The name of the rule that reported, kept for the reader.
  final String rule;

  /// What the report is.
  final AdjudicationVerdict verdict;

  /// Why.
  final String note;

  /// Who decided.
  final String adjudicatedBy;

  /// The day it was decided, as `yyyy-mm-dd`.
  final String adjudicatedOn;
}

/// One agent's output for one corpus task, with its provenance record, its
/// labels and its adjudications.
@immutable
final class CorpusSample {
  /// Creates a corpus sample. Its lists are kept in the order given.
  CorpusSample({
    required this.task,
    required this.name,
    required this.provenance,
    required Iterable<DefectLabel> labels,
    required Iterable<Adjudication> adjudications,
  }) : labels = List.unmodifiable(labels),
       adjudications = List.unmodifiable(adjudications);

  /// The identifier of the corpus task: the name of the directory the
  /// sample's directory is in.
  final String task;

  /// The name of the sample's directory: `<agent>-<model>-<date>-<n>`.
  final String name;

  /// What produced the sample.
  final Provenance provenance;

  /// The defects of the sample.
  final List<DefectLabel> labels;

  /// The decisions on the reports that fall on no label.
  final List<Adjudication> adjudications;

  /// The directory of the sample relative to the corpus root, with forward
  /// slashes.
  String get directory => '${CorpusLayout.samples}/$task/$name';
}

/// The list of defect classes, and the classes each rule is meant to catch.
/// A blocking SDK lint that the measurement judges is a rule here.
@immutable
final class DefectClasses {
  /// Creates the list. [classes] holds each defect class with what it means;
  /// [ofRule] holds, by rule name or by the code of the SDK lint, the
  /// classes the rule is meant to catch.
  DefectClasses({
    required Map<String, String> classes,
    required Map<String, List<String>> ofRule,
  }) : classes = Map.unmodifiable(classes),
       ofRule = Map.unmodifiable({
         for (final MapEntry(:key, :value) in ofRule.entries)
           key: List<String>.unmodifiable(value),
       });

  /// Every defect class by its name, with what it means.
  final Map<String, String> classes;

  /// The classes each rule is meant to catch, by rule name.
  final Map<String, List<String>> ofRule;

  /// The classes the rule named [rule] is meant to catch.
  List<String> classesOf(String rule) => ofRule[rule] ?? const [];
}

/// The corpus as its files describe it.
@immutable
final class Corpus {
  /// Creates a corpus. Its lists are kept in the order given.
  Corpus({
    required this.defectClasses,
    required Iterable<CorpusTask> tasks,
    required Iterable<CorpusSample> samples,
  }) : tasks = List.unmodifiable(tasks),
       samples = List.unmodifiable(samples);

  /// The defect classes, and the classes each rule is meant to catch.
  final DefectClasses defectClasses;

  /// The corpus tasks, in the order of their identifiers.
  final List<CorpusTask> tasks;

  /// The corpus samples, in the order of their directories.
  final List<CorpusSample> samples;
}
