import 'package:analyzer/source/line_info.dart';
import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/corpus_files.dart';
import 'package:corpus_harness/src/record_fields.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// The defect labels of the sample in [directory] of the corpus in
/// [files], or `null` with a problem when its label file cannot be read or
/// lacks a field. A label with a problem is left out. [defectClasses] is
/// the list of defect classes a label names one of, or `null` when the
/// list could not be read.
List<DefectLabel>? readLabels(
  CorpusFiles files,
  String directory,
  DefectClasses? defectClasses,
) {
  final path = '$directory/${CorpusLayout.labels}';
  final map = files.readMap(path);
  if (map == null) return null;
  final fields = RecordFields(map, path, 'a label file', files.problem);
  final complete = fields.boolean('complete');
  final entries = fields.list('labels');
  fields.finish();
  if (complete == false) {
    files.problem(
      path,
      'The labelling of this sample is not finished: mark '
      'every defect, then set `complete: true`.',
    );
  }

  final reader = _LabelReader(files, directory, defectClasses);
  final labels = <DefectLabel>[];
  final seen = <(String, int, int, String)>{};
  for (final (index, node) in (entries ?? YamlList()).nodes.indexed) {
    final where = 'Label ${index + 1}';
    final label = reader.read(node, where);
    if (label == null) continue;
    final place = (
      label.file,
      label.startLine,
      label.endLine,
      label.defectClass,
    );
    if (!seen.add(place)) {
      files.problem(
        path,
        '$where is written twice: same file, lines and '
        'defect class as a label before it.',
      );
      continue;
    }
    labels.add(label);
  }
  return complete == null || entries == null ? null : labels;
}

/// The fields of a label as they are written, each `null` where it is
/// missing or wrong.
typedef _WrittenLabel = ({
  String? file,
  int? startLine,
  int? endLine,
  String? defectClass,
  String? note,
  String? labelledBy,
  String? labelledOn,
});

/// Reads the labels of one label file, each by itself.
final class _LabelReader {
  _LabelReader(this._files, String directory, this._defectClasses)
    : _path = '$directory/${CorpusLayout.labels}',
      _package = '$directory/${CorpusLayout.package}';

  final CorpusFiles _files;
  final DefectClasses? _defectClasses;

  /// The label file.
  final String _path;

  /// The sample package the labels name places in.
  final String _package;

  /// The label that [node] holds, or `null` with a problem when it is no
  /// label, lacks a field, names no defect class of the list, or names a
  /// place the sample package does not have. [where] says which label of
  /// the file it is.
  DefectLabel? read(YamlNode node, String where) {
    if (node is! YamlMap) {
      _files.problem(_path, '$where is not a map of fields.');
      return null;
    }
    final entry = RecordFields(
      node,
      _path,
      'a label',
      _files.problem,
      where: where,
    );
    final written = (
      file: entry.text('file'),
      startLine: entry.integer('start_line'),
      endLine: entry.integer('end_line'),
      defectClass: entry.text('class'),
      note: entry.text('note'),
      labelledBy: entry.text('labelled_by'),
      labelledOn: entry.date('labelled_on'),
    );
    entry.finish();

    final isOfTheList = _isOfTheList(written.defectClass, where);
    final isInThePackage = _isInThePackage(
      written.file,
      written.startLine,
      written.endLine,
      where,
    );
    return isOfTheList && isInThePackage ? _whole(written) : null;
  }

  /// The label that [written] is, the fields of a label as they are
  /// written, or `null` when one of them is missing or wrong.
  static DefectLabel? _whole(_WrittenLabel written) => switch (written) {
    (
      file: final file?,
      startLine: final startLine?,
      endLine: final endLine?,
      defectClass: final defectClass?,
      note: final note?,
      labelledBy: final labelledBy?,
      labelledOn: final labelledOn?,
    ) =>
      DefectLabel(
        file: file,
        startLine: startLine,
        endLine: endLine,
        defectClass: defectClass,
        note: note,
        labelledBy: labelledBy,
        labelledOn: labelledOn,
      ),
    _ => null,
  };

  /// Whether [defectClass], which the label at [where] names, is a defect
  /// class of the list, as far as that can be told; a problem when it is
  /// not.
  bool _isOfTheList(String? defectClass, String where) {
    final classes = _defectClasses?.classes;
    if (defectClass == null || classes == null) return true;
    if (classes.containsKey(defectClass)) return true;
    _files.problem(
      _path,
      '$where: `$defectClass` is not a defect class of '
      '${CorpusLayout.defectClasses}.',
    );
    return false;
  }

  /// Whether the lines from [startLine] to [endLine] of [file] are a place
  /// in the sample package, as far as that can be told; a problem when
  /// they are not. The label at [where] names them.
  bool _isInThePackage(
    String? file,
    int? startLine,
    int? endLine,
    String where,
  ) {
    final wrongPlace = file == null
        ? null
        : _wrongPlace(file, startLine, endLine);
    if (wrongPlace == null) return true;
    _files.problem(_path, '$where: $wrongPlace');
    return false;
  }

  /// What is wrong with the place a label names, in words: the lines from
  /// [startLine] to [endLine] of [file] in the sample package. `null` when
  /// nothing is, and when the file is there and a line is not given.
  String? _wrongPlace(String file, int? startLine, int? endLine) {
    final lines = _linesOf(file);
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
  static bool _isInside(String file) =>
      !file.contains(r'\') &&
      p.posix.isRelative(file) &&
      p.posix.normalize(file) == file &&
      !p.posix.split(file).contains('..');

  /// How many lines the file [file] of the sample package has, or `null`
  /// when the package has no such file.
  int? _linesOf(String file) {
    if (!_isInside(file)) return null;
    final resource = _files.file('$_package/$file');
    if (!resource.exists) return null;
    final content = resource.readAsStringSync();
    final lines = LineInfo.fromContent(content).lineCount;
    // The text after the last line terminator is no line when it is empty.
    return content.endsWith('\n') && lines > 1 ? lines - 1 : lines;
  }
}
