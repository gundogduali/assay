import 'package:analyzer/file_system/file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:corpus_harness/src/corpus.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// One thing that is wrong with the corpus.
@immutable
final class CorpusProblem {
  /// Creates a problem at [path].
  const CorpusProblem({required this.path, required this.message});

  /// The file or directory the problem is at, relative to the corpus root,
  /// with forward slashes.
  final String path;

  /// What is wrong and what is expected, in one line.
  final String message;

  @override
  String toString() => '$path: $message';
}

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
/// [ruleNames] are the names of assay's rules: each has to name the defect
/// classes it is meant to catch. [resourceProvider] is the file system the
/// corpus is read from; it is the one on disk unless given.
CorpusReading readCorpus(
  String root, {
  required Iterable<String> ruleNames,
  ResourceProvider? resourceProvider,
}) {
  final reader = _Reader(
    root,
    resourceProvider ?? PhysicalResourceProvider.INSTANCE,
  );
  final defectClasses = reader.readDefectClasses(ruleNames.toList());
  final tasks = reader.readTasks();
  final samples = reader.readSamples(defectClasses);
  return CorpusReading(
    corpus: Corpus(
      defectClasses:
          defectClasses ?? DefectClasses(classes: const {}, ofRule: const {}),
      tasks: tasks,
      samples: samples,
    ),
    problems: reader.problems,
  );
}

final _identifier = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');
final _nameInDirectory = RegExp(r'^[a-z0-9]+([._-][a-z0-9]+)*$');
final _className = RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*$');
final _publishedFingerprint = RegExp(r'^[0-9a-f]{64}$');
final _date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// The groups of [_date]: the year, the month and the day.
const _partsOfDate = [1, 2, 3];
final _running = RegExp(r'^[1-9][0-9]*$');

final class _Reader {
  _Reader(this._root, this._provider);

  final String _root;
  final ResourceProvider _provider;
  final List<CorpusProblem> problems = [];

  void _problem(String path, String message) =>
      problems.add(CorpusProblem(path: path, message: message));

  String _absolute(String path) =>
      _provider.pathContext.joinAll([_root, ...p.posix.split(path)]);

  File _file(String path) => _provider.getFile(_absolute(path));

  Folder _folder(String path) => _provider.getFolder(_absolute(path));

  /// The text of the file at [path], or `null` with a problem when there is
  /// no such file.
  String? _read(String path) {
    final file = _file(path);
    if (file.exists) return file.readAsStringSync();
    _problem(path, 'The file is missing.');
    return null;
  }

  /// The map the YAML file at [path] holds, or `null` with a problem.
  YamlMap? _readMap(String path) {
    final text = _read(path);
    if (text == null) return null;
    final YamlNode node;
    try {
      node = loadYamlNode(text);
    } on YamlException catch (exception) {
      _problem(path, 'The file is not YAML: ${exception.message}');
      return null;
    }
    if (node is YamlMap) return node;
    _problem(path, 'The file is not a map of fields.');
    return null;
  }

  /// The directories directly under [path], by name, in the order of their
  /// names. Whatever else is there, apart from a file whose name starts with
  /// a dot, is a problem.
  List<String> _directoriesOf(String path) {
    final folder = _folder(path);
    if (!folder.exists) return const [];
    final names = <String>[];
    for (final child in folder.getChildren()) {
      final name = child.shortName;
      if (child is Folder) {
        if (!name.startsWith('.')) names.add(name);
      } else if (!name.startsWith('.')) {
        _problem(
          '$path/$name',
          'This is not a directory: only directories '
              'are expected here.',
        );
      }
    }
    return names..sort();
  }

  /// The list of defect classes, or `null` with a problem when its file
  /// cannot be read.
  DefectClasses? readDefectClasses(List<String> ruleNames) {
    const path = CorpusLayout.defectClasses;
    final classes = <String, String>{};
    final ofRule = <String, List<String>>{};
    final map = _readMap(path);
    if (map == null) return null;

    final fields = _Fields(map, path, 'the list of defect classes', _problem);
    final written = fields.map('classes');
    final rules = fields.map('rules');
    fields.finish();

    for (final MapEntry(:key, :value) in (written ?? YamlMap()).nodes.entries) {
      final name = key is YamlScalar ? key.value : null;
      final meaning = value.value;
      if (name is! String || !_className.hasMatch(name)) {
        _problem(
          path,
          'The defect class `$key` is not a name in lower case '
          'with underscores.',
        );
      } else if (meaning is! String || meaning.trim().isEmpty) {
        _problem(
          path,
          'The defect class `$name` does not say what it '
          'means.',
        );
      } else {
        classes[name] = meaning.trim();
      }
    }

    for (final MapEntry(:key, :value) in (rules ?? YamlMap()).nodes.entries) {
      final rule = '${key is YamlScalar ? key.value : key}';
      if (!ruleNames.contains(rule)) {
        _problem(path, '`$rule` is not a rule of assay.');
        continue;
      }
      ofRule[rule] = _classesNamedFor(rule, value, classes);
    }
    if (rules != null) {
      for (final rule in ruleNames) {
        if (ofRule[rule]?.isEmpty ?? true) {
          _problem(
            path,
            'The rule `$rule` names no defect class it is '
            'meant to catch.',
          );
        }
      }
    }
    return DefectClasses(classes: classes, ofRule: ofRule);
  }

  /// The defect classes that [written] names for [rule] in the list of
  /// defect classes: those of [classes]. A name that is none of them is a
  /// problem.
  List<String> _classesNamedFor(
    String rule,
    YamlNode written,
    Map<String, String> classes,
  ) {
    final named = <String>[];
    if (written is! YamlList) return named;
    for (final node in written.nodes) {
      final name = node.value;
      if (name is String && classes.containsKey(name)) {
        named.add(name);
      } else {
        _problem(
          CorpusLayout.defectClasses,
          'The rule `$rule` names `$name`, which is not a '
          'defect class of the list.',
        );
      }
    }
    return named;
  }

  List<CorpusTask> readTasks() {
    if (!_folder(CorpusLayout.tasks).exists) {
      _problem(CorpusLayout.tasks, 'The directory is missing.');
      return const [];
    }
    final tasks = <CorpusTask>[];
    final numbers = <int>{};
    for (final id in _directoriesOf(CorpusLayout.tasks)) {
      final task = _readTask(id, numbers);
      if (task != null) tasks.add(task);
    }
    return tasks;
  }

  CorpusTask? _readTask(String id, Set<int> numbers) {
    final directory = '${CorpusLayout.tasks}/$id';
    final path = '$directory/${CorpusLayout.task}';
    final map = _readMap(path);
    _Fields? fields;
    String? writtenId;
    String? title;
    int? number;
    TaskKind? kind;
    bool? hasStarter;
    if (map != null) {
      fields = _Fields(map, path, 'a corpus task', _problem);
      writtenId = fields.text('id');
      number = fields.integer('number');
      title = fields.text('title');
      kind = fields.oneOf('kind', TaskKind.values.asNameMap());
      hasStarter = fields.boolean('starter');
      fields.finish();
      if (!_identifier.hasMatch(id)) {
        _problem(
          directory,
          'The name of a task directory is in lower case, '
          'with digits and single hyphens.',
        );
      }
      if (writtenId != null && writtenId != id) {
        _problem(
          path,
          '`id` is `$writtenId`, and the directory is named '
          '`$id`: they must be the same.',
        );
      }
      if (number != null && !numbers.add(number)) {
        _problem(
          path,
          '`number` is $number, which another corpus task has '
          'already.',
        );
      }
    }

    final assignmentPath = '$directory/${CorpusLayout.assignment}';
    final assignment = _read(assignmentPath);
    if (assignment != null && assignment.trim().isEmpty) {
      _problem(assignmentPath, 'The assignment text is empty.');
    }

    final starter = '$directory/${CorpusLayout.starter}';
    if (hasStarter ?? false) {
      _read('$starter/${CorpusLayout.pubspec}');
    } else if (hasStarter == false && _folder(starter).exists) {
      _problem(
        starter,
        'The task says `starter: false` and has a starter '
        'project.',
      );
    }

    if (writtenId == null ||
        number == null ||
        title == null ||
        kind == null ||
        hasStarter == null ||
        assignment == null) {
      return null;
    }
    return CorpusTask(
      id: id,
      number: number,
      title: title,
      kind: kind,
      hasStarter: hasStarter,
      assignment: assignment,
    );
  }

  List<CorpusSample> readSamples(DefectClasses? defectClasses) {
    final samples = <CorpusSample>[];
    for (final task in _directoriesOf(CorpusLayout.samples)) {
      final directory = '${CorpusLayout.samples}/$task';
      if (!_folder('${CorpusLayout.tasks}/$task').exists) {
        _problem(directory, 'There is no corpus task `$task`.');
        continue;
      }
      for (final name in _directoriesOf(directory)) {
        final sample = _readSample(task, name, defectClasses);
        if (sample != null) samples.add(sample);
      }
    }
    return samples;
  }

  CorpusSample? _readSample(
    String task,
    String name,
    DefectClasses? defectClasses,
  ) {
    final directory = '${CorpusLayout.samples}/$task/$name';
    final package = '$directory/${CorpusLayout.package}';
    final provenance = _readProvenance(directory, task, name);
    _read('$package/${CorpusLayout.pubspec}');
    final labels = _readLabels(directory, package, defectClasses);
    final adjudications = _readAdjudications(directory);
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

  Provenance? _readProvenance(String directory, String task, String name) {
    final path = '$directory/${CorpusLayout.provenance}';
    final map = _readMap(path);
    if (map == null) return null;
    final fields = _Fields(map, path, 'a provenance record', _problem);
    final writtenTask = fields.text('task');
    final agent = fields.text('agent', form: _nameInDirectory);
    final agentVersion = fields.text('agent_version');
    final provider = fields.text('provider', form: _nameInDirectory);
    final model = fields.text('model', form: _nameInDirectory);
    final date = fields.date('date');
    fields.finish();

    if (writtenTask != null && writtenTask != task) {
      _problem(
        path,
        '`task` is `$writtenTask`, and the sample is under the '
        'corpus task `$task`.',
      );
    }
    if (agent != null && model != null && date != null) {
      final start = '$agent-$model-$date-';
      final isNamedSo =
          name.startsWith(start) &&
          _running.hasMatch(name.substring(start.length));
      if (!isNamedSo) {
        _problem(
          directory,
          'The provenance record makes the name of this '
          'directory `$start<n>`, with a running number from 1 for <n>.',
        );
      }
    }
    if (writtenTask == null ||
        agent == null ||
        agentVersion == null ||
        provider == null ||
        model == null ||
        date == null) {
      return null;
    }
    return Provenance(
      task: writtenTask,
      agent: agent,
      agentVersion: agentVersion,
      provider: provider,
      model: model,
      date: date,
    );
  }

  List<DefectLabel>? _readLabels(
    String directory,
    String package,
    DefectClasses? defectClasses,
  ) {
    final path = '$directory/${CorpusLayout.labels}';
    final map = _readMap(path);
    if (map == null) return null;
    final fields = _Fields(map, path, 'a label file', _problem);
    final complete = fields.boolean('complete');
    final entries = fields.list('labels');
    fields.finish();
    if (complete == false) {
      _problem(
        path,
        'The labelling of this sample is not finished: mark '
        'every defect, then set `complete: true`.',
      );
    }

    final labels = <DefectLabel>[];
    final seen = <(String, int, int, String)>{};
    for (final (index, node) in (entries ?? YamlList()).nodes.indexed) {
      final where = 'Label ${index + 1}';
      if (node is! YamlMap) {
        _problem(path, '$where is not a map of fields.');
        continue;
      }
      final entry = _Fields(node, path, 'a label', _problem, where: where);
      final file = entry.text('file');
      final startLine = entry.integer('start_line');
      final endLine = entry.integer('end_line');
      final defectClass = entry.text('class');
      final note = entry.text('note');
      final labelledBy = entry.text('labelled_by');
      final labelledOn = entry.date('labelled_on');
      entry.finish();

      var isSound = true;
      if (defectClass != null &&
          defectClasses != null &&
          !defectClasses.classes.containsKey(defectClass)) {
        _problem(
          path,
          '$where: `$defectClass` is not a defect class of '
          '${CorpusLayout.defectClasses}.',
        );
        isSound = false;
      }
      final wrongPlace = file == null
          ? null
          : _wrongPlace(package, file, startLine, endLine);
      if (wrongPlace != null) {
        isSound = false;
        _problem(path, '$where: $wrongPlace');
      }
      if (!isSound ||
          file == null ||
          startLine == null ||
          endLine == null ||
          defectClass == null ||
          note == null ||
          labelledBy == null ||
          labelledOn == null) {
        continue;
      }
      if (!seen.add((file, startLine, endLine, defectClass))) {
        _problem(
          path,
          '$where is written twice: same file, lines and '
          'defect class as a label before it.',
        );
        continue;
      }
      labels.add(
        DefectLabel(
          file: file,
          startLine: startLine,
          endLine: endLine,
          defectClass: defectClass,
          note: note,
          labelledBy: labelledBy,
          labelledOn: labelledOn,
        ),
      );
    }
    return complete == null || entries == null ? null : labels;
  }

  /// What is wrong with the place a label names, in words: the lines from
  /// [startLine] to [endLine] of [file] in the sample package [package].
  /// `null` when nothing is, and when the file is there and a line is not
  /// given.
  String? _wrongPlace(
    String package,
    String file,
    int? startLine,
    int? endLine,
  ) {
    final lines = _linesOf(package, file);
    if (lines == null) {
      return _isInside(file)
          ? 'the sample package has no file `$file`.'
          : '`file` is `$file`, which is not a path inside the '
                'sample package, relative to its root, with forward '
                'slashes.';
    }
    if (startLine == null || endLine == null) return null;
    if (startLine > lines) {
      return '`start_line` is $startLine, and `$file` has $lines lines.';
    }
    if (endLine < startLine || endLine > lines) {
      return '`end_line` is $endLine; it is to be '
          'from `start_line` ($startLine) to the last line of `$file` '
          '($lines).';
    }
    return null;
  }

  /// Whether [file] is written as a path inside a package: relative, with
  /// forward slashes, and never leaving the package.
  bool _isInside(String file) =>
      !file.contains(r'\') &&
      p.posix.isRelative(file) &&
      p.posix.normalize(file) == file &&
      !p.posix.split(file).contains('..');

  /// How many lines the file [file] of [package] has, or `null` when the
  /// package has no such file.
  int? _linesOf(String package, String file) {
    if (!_isInside(file)) return null;
    final resource = _file('$package/$file');
    if (!resource.exists) return null;
    final content = resource.readAsStringSync();
    final lines = LineInfo.fromContent(content).lineCount;
    // The text after the last line terminator is no line when it is empty.
    return content.endsWith('\n') && lines > 1 ? lines - 1 : lines;
  }

  List<Adjudication>? _readAdjudications(String directory) {
    final path = '$directory/${CorpusLayout.adjudications}';
    final map = _readMap(path);
    if (map == null) return null;
    final fields = _Fields(map, path, 'an adjudication file', _problem);
    final entries = fields.list('adjudications');
    fields.finish();
    if (entries == null) return null;

    final adjudications = <Adjudication>[];
    final seen = <String>{};
    for (final (index, node) in entries.nodes.indexed) {
      final where = 'Adjudication ${index + 1}';
      if (node is! YamlMap) {
        _problem(path, '$where is not a map of fields.');
        continue;
      }
      final entry =
          _Fields(node, path, 'an adjudication', _problem, where: where)
            // Kept for the reader; the fingerprint is what finds the report.
            ..allow('file')
            ..allow('line')
            ..allow('text');
      final fingerprint = entry.text(
        'fingerprint',
        form: _publishedFingerprint,
      );
      final rule = entry.text('rule');
      final verdict = entry.oneOf('verdict', {
        for (final verdict in AdjudicationVerdict.values) verdict.key: verdict,
      });
      final note = entry.text('note');
      final adjudicatedBy = entry.text('adjudicated_by');
      final adjudicatedOn = entry.date('adjudicated_on');
      entry.finish();
      if (fingerprint == null ||
          rule == null ||
          verdict == null ||
          note == null ||
          adjudicatedBy == null ||
          adjudicatedOn == null) {
        continue;
      }
      if (!seen.add(fingerprint)) {
        _problem(
          path,
          '$where is written twice: an adjudication before it '
          'has the same fingerprint.',
        );
        continue;
      }
      adjudications.add(
        Adjudication(
          fingerprint: fingerprint,
          rule: rule,
          verdict: verdict,
          note: note,
          adjudicatedBy: adjudicatedBy,
          adjudicatedOn: adjudicatedOn,
        ),
      );
    }
    return adjudications;
  }
}

/// The fields of one record of a YAML file: each is read once, a field that
/// is missing or of the wrong kind is a problem, and so is a field the
/// record does not have.
final class _Fields {
  _Fields(this._map, this._path, this._record, this._problem, {String? where})
    : _where = where == null ? '' : '$where: ';

  final YamlMap _map;
  final String _path;

  /// What the record is, for the message about a field it does not have.
  final String _record;
  final void Function(String path, String message) _problem;

  /// Which entry of a list the record is, before each message.
  final String _where;
  final Set<String> _known = {};

  void _report(String message) => _problem(_path, '$_where$message');

  /// Marks [key] as a field the record may have and nothing reads.
  void allow(String key) => _known.add(key);

  /// The value of the required field [key], or `null` with a problem when
  /// the field is missing.
  Object? _value(String key) {
    _known.add(key);
    final value = _map[key];
    if (value == null) _report('`$key` is missing.');
    return value;
  }

  /// A required field of text that is not empty and, when [form] is given,
  /// has that form.
  String? text(String key, {RegExp? form}) {
    final value = _value(key);
    if (value == null) return null;
    if (value is! String) {
      _report('`$key` is to be text; put a number in quotes.');
      return null;
    }
    final text = value.trim();
    if (text.isEmpty) {
      _report('`$key` is empty.');
      return null;
    }
    if (form != null && !form.hasMatch(text)) {
      _report(
        '`$key` is `$text`, which does not have the form '
        '${form.pattern}.',
      );
      return null;
    }
    return text;
  }

  /// A required whole number from one up.
  int? integer(String key) {
    final value = _value(key);
    if (value == null) return null;
    if (value is int && value >= 1) return value;
    _report('`$key` is `$value`; it is to be a whole number from 1 up.');
    return null;
  }

  /// A required `true` or `false`.
  bool? boolean(String key) {
    final value = _value(key);
    if (value == null) return null;
    if (value is bool) return value;
    _report('`$key` is `$value`; it is to be `true` or `false`.');
    return null;
  }

  /// A required day, written as `yyyy-mm-dd`.
  String? date(String key) {
    final value = _value(key);
    if (value == null) return null;
    final match = value is String ? _date.firstMatch(value) : null;
    if (match != null) {
      final [year, month, day] = [
        for (final part in match.groups(_partsOfDate)) int.parse(part ?? ''),
      ];
      final date = DateTime.utc(year, month, day);
      if (date.year == year && date.month == month && date.day == day) {
        return match[0];
      }
    }
    _report('`$key` is `$value`; it is to be a day written as yyyy-mm-dd.');
    return null;
  }

  /// A required field that is one of the names of [values].
  T? oneOf<T extends Object>(String key, Map<String, T> values) {
    final value = _value(key);
    if (value == null) return null;
    final found = values[value];
    if (found == null) {
      _report(
        '`$key` is `$value`; it is to be one of '
        '${values.keys.join(', ')}.',
      );
    }
    return found;
  }

  /// A required list.
  YamlList? list(String key) {
    _known.add(key);
    final node = _map.nodes[key];
    if (node is YamlList) return node;
    _report(
      node == null
          ? '`$key` is missing; an empty list is written `$key: []`.'
          : '`$key` is to be a list.',
    );
    return null;
  }

  /// A required map.
  YamlMap? map(String key) {
    _known.add(key);
    final node = _map.nodes[key];
    if (node is YamlMap) return node;
    _report(node == null ? '`$key` is missing.' : '`$key` is to be a map.');
    return null;
  }

  /// Reports every field of the record that nothing read or allowed.
  void finish() {
    for (final key in _map.keys) {
      if (!_known.contains(key)) {
        _report('`$key` is not a field of $_record.');
      }
    }
  }
}
