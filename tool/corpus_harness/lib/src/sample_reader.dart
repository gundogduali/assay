import 'package:corpus_harness/src/adjudication_reader.dart';
import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/corpus_files.dart';
import 'package:corpus_harness/src/label_reader.dart';
import 'package:corpus_harness/src/record_fields.dart';

final _nameInDirectory = RegExp(r'^[a-z0-9]+([._-][a-z0-9]+)*$');
final _running = RegExp(r'^[1-9][0-9]*$');

/// The samples of the corpus in [files], in the order of their tasks and
/// of their names under each. A sample with a problem is left out.
/// [defectClasses] is the list of defect classes a label names one of, or
/// `null` when the list could not be read.
List<CorpusSample> readSamples(
  CorpusFiles files,
  DefectClasses? defectClasses,
) {
  final samples = <CorpusSample>[];
  for (final task in files.directoriesOf(CorpusLayout.samples)) {
    final directory = '${CorpusLayout.samples}/$task';
    if (!files.folder('${CorpusLayout.tasks}/$task').exists) {
      files.problem(directory, 'There is no corpus task `$task`.');
      continue;
    }
    for (final name in files.directoriesOf(directory)) {
      final sample = _readSample(files, task, name, defectClasses);
      if (sample != null) samples.add(sample);
    }
  }
  return samples;
}

/// The sample named [name] of the corpus task [task], or `null` when a
/// record of it is missing or wrong.
CorpusSample? _readSample(
  CorpusFiles files,
  String task,
  String name,
  DefectClasses? defectClasses,
) {
  final directory = '${CorpusLayout.samples}/$task/$name';
  final package = '$directory/${CorpusLayout.package}';
  final provenance = _readProvenance(files, directory, task, name);
  files.read('$package/${CorpusLayout.pubspec}');
  final labels = readLabels(files, directory, defectClasses);
  final adjudications = readAdjudications(files, directory);
  if (provenance == null || labels == null || adjudications == null) {
    return null;
  }
  return CorpusSample(
    task: task,
    name: name,
    provenance: provenance,
    labels: labels,
    adjudications: adjudications,
  );
}

/// The provenance record of the sample named [name] in [directory], a
/// sample of the corpus task [task], or `null` when a field of it is
/// missing or wrong.
Provenance? _readProvenance(
  CorpusFiles files,
  String directory,
  String task,
  String name,
) {
  final path = '$directory/${CorpusLayout.provenance}';
  final map = files.readMap(path);
  if (map == null) return null;
  final fields = RecordFields(map, path, 'a provenance record', files.problem);
  final written = (
    task: fields.text('task'),
    agent: fields.text('agent', form: _nameInDirectory),
    agentVersion: fields.text('agent_version'),
    provider: fields.text('provider', form: _nameInDirectory),
    model: fields.text('model', form: _nameInDirectory),
    date: fields.date('date'),
  );
  fields.finish();

  final writtenTask = written.task;
  if (writtenTask != null && writtenTask != task) {
    files.problem(
      path,
      '`task` is `$writtenTask`, and the sample is under the '
      'corpus task `$task`.',
    );
  }
  final (agent, model, date) = (written.agent, written.model, written.date);
  if (agent != null && model != null && date != null) {
    final start = '$agent-$model-$date-';
    if (!_isNamed(name, start)) {
      files.problem(
        directory,
        'The provenance record makes the name of this '
        'directory `$start<n>`, with a running number from 1 for <n>.',
      );
    }
  }
  return _whole(written);
}

/// The fields of a provenance record as they are written, each `null`
/// where it is missing or wrong.
typedef _WrittenProvenance = ({
  String? task,
  String? agent,
  String? agentVersion,
  String? provider,
  String? model,
  String? date,
});

/// The provenance record that [written] is, or `null` when one of its
/// fields is missing or wrong.
Provenance? _whole(_WrittenProvenance written) => switch (written) {
  (
    task: final task?,
    agent: final agent?,
    agentVersion: final agentVersion?,
    provider: final provider?,
    model: final model?,
    date: final date?,
  ) =>
    Provenance(
      task: task,
      agent: agent,
      agentVersion: agentVersion,
      provider: provider,
      model: model,
      date: date,
    ),
  _ => null,
};

/// Whether [name], the name of the directory of a sample, is [start] with
/// a running number from 1 after it.
bool _isNamed(String name, String start) =>
    name.startsWith(start) && _running.hasMatch(name.substring(start.length));
