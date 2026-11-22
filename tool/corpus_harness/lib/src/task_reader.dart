import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/corpus_files.dart';
import 'package:corpus_harness/src/record_fields.dart';

final _identifier = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

/// The corpus tasks of the corpus in [files], in the order of their
/// identifiers. A task with a problem is left out.
List<CorpusTask> readTasks(CorpusFiles files) {
  if (!files.folder(CorpusLayout.tasks).exists) {
    files.problem(CorpusLayout.tasks, 'The directory is missing.');
    return const [];
  }
  final tasks = <CorpusTask>[];
  final numbers = <int>{};
  for (final id in files.directoriesOf(CorpusLayout.tasks)) {
    final task = _readTask(files, id, numbers);
    if (task != null) tasks.add(task);
  }
  return tasks;
}

/// The corpus task in the directory named [id], or `null` when something
/// it needs is missing or wrong. [numbers] holds the numbers of the tasks
/// read before it, and is given its own.
CorpusTask? _readTask(CorpusFiles files, String id, Set<int> numbers) {
  final directory = '${CorpusLayout.tasks}/$id';
  final record = _readRecord(files, id, numbers);

  final assignmentPath = '$directory/${CorpusLayout.assignment}';
  final assignment = files.read(assignmentPath);
  if (assignment != null && assignment.trim().isEmpty) {
    files.problem(assignmentPath, 'The assignment text is empty.');
  }

  final starter = '$directory/${CorpusLayout.starter}';
  final hasStarter = record?.hasStarter;
  if (hasStarter ?? false) {
    files.read('$starter/${CorpusLayout.pubspec}');
  } else if (hasStarter == false && files.folder(starter).exists) {
    files.problem(
      starter,
      'The task says `starter: false` and has a starter '
      'project.',
    );
  }

  return switch ((record, assignment)) {
    (
      (
        id: _?,
        number: final number?,
        title: final title?,
        kind: final kind?,
        hasStarter: final hasStarter?,
      ),
      final assignment?,
    ) =>
      CorpusTask(
        id: id,
        number: number,
        title: title,
        kind: kind,
        hasStarter: hasStarter,
        assignment: assignment,
      ),
    _ => null,
  };
}

/// The fields of the record of a corpus task, each `null` where it is
/// missing or wrong.
typedef _TaskRecord = ({
  String? id,
  int? number,
  String? title,
  TaskKind? kind,
  bool? hasStarter,
});

/// The record of the corpus task in the directory named [id], or `null`
/// with a problem when its file cannot be read. What is wrong with the
/// record is a problem: a field, the name of the directory, an `id` that
/// is not that name, and a `number` that is among [numbers] already.
_TaskRecord? _readRecord(CorpusFiles files, String id, Set<int> numbers) {
  final directory = '${CorpusLayout.tasks}/$id';
  final path = '$directory/${CorpusLayout.task}';
  final map = files.readMap(path);
  if (map == null) return null;
  final fields = RecordFields(map, path, 'a corpus task', files.problem);
  final writtenId = fields.text('id');
  final number = fields.integer('number');
  final title = fields.text('title');
  final kind = fields.oneOf('kind', TaskKind.values.asNameMap());
  final hasStarter = fields.boolean('starter');
  fields.finish();
  if (!_identifier.hasMatch(id)) {
    files.problem(
      directory,
      'The name of a task directory is in lower case, '
      'with digits and single hyphens.',
    );
  }
  if (writtenId != null && writtenId != id) {
    files.problem(
      path,
      '`id` is `$writtenId`, and the directory is named '
      '`$id`: they must be the same.',
    );
  }
  if (number != null && !numbers.add(number)) {
    files.problem(
      path,
      '`number` is $number, which another corpus task has '
      'already.',
    );
  }
  return (
    id: writtenId,
    number: number,
    title: title,
    kind: kind,
    hasStarter: hasStarter,
  );
}
