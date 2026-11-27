import 'package:analyzer/file_system/file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/corpus_files.dart';
import 'package:corpus_harness/src/corpus_problem.dart';
import 'package:corpus_harness/src/defect_classes_reader.dart';
import 'package:corpus_harness/src/sample_reader.dart';
import 'package:corpus_harness/src/task_reader.dart';
import 'package:meta/meta.dart';

/// What reading the corpus gave: the corpus as far as it could be read, and
/// everything that is wrong with it.
@immutable
final class CorpusReading {
  /// Creates a reading.
  CorpusReading({
    required this.corpus,
    required Iterable<CorpusProblem> problems,
  }) : problems = List.unmodifiable(problems);

  /// The corpus. Where [problems] names a task or a sample, it is left out
  /// or incomplete.
  final Corpus corpus;

  /// Everything that is wrong, in the order the corpus was read: the defect
  /// classes, the tasks, the samples.
  final List<CorpusProblem> problems;

  /// Whether nothing is wrong.
  bool get isValid => problems.isEmpty;
}

/// Reads the corpus at the directory [root] and validates it: its layout,
/// the required fields of every record, and that every reference is to a
/// task, a file, a line or a defect class that exists.
///
/// [ruleNames] are the names of assay's rules and [sdkLintNames] those of
/// the blocking SDK lints that the measurement judges beside them: each has
/// to name the defect classes it is meant to catch. [resourceProvider] is
/// the file system the corpus is read from; it is the one on disk unless
/// given.
CorpusReading readCorpus(
  String root, {
  required Iterable<String> ruleNames,
  required Iterable<String> sdkLintNames,
  ResourceProvider? resourceProvider,
}) {
  final files = CorpusFiles(
    root,
    resourceProvider ?? PhysicalResourceProvider.INSTANCE,
  );
  final defectClasses = readDefectClasses(
    files,
    ruleNames: ruleNames.toList(),
    sdkLintNames: sdkLintNames.toList(),
  );
  final tasks = readTasks(files);
  final samples = readSamples(files, defectClasses);
  return CorpusReading(
    corpus: Corpus(
      defectClasses:
          defectClasses ?? DefectClasses(classes: const {}, ofRule: const {}),
      tasks: tasks,
      samples: samples,
    ),
    problems: files.problems,
  );
}
