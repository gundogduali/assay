import 'package:analyzer/file_system/file_system.dart';
import 'package:corpus_harness/src/corpus_problem.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// The files of the corpus while it is read, each by its path relative to
/// the corpus root with forward slashes, and everything that was found
/// wrong with the corpus so far.
final class CorpusFiles {
  /// Creates the files of the corpus at the directory [_root], read from
  /// [_provider].
  CorpusFiles(this._root, this._provider);

  final String _root;
  final ResourceProvider _provider;

  /// Everything that is wrong, in the order it was found.
  final List<CorpusProblem> problems = [];

  /// Notes that [message] is wrong at [path], a path relative to the
  /// corpus root with forward slashes.
  void problem(String path, String message) =>
      problems.add(CorpusProblem(path: path, message: message));

  String _absolute(String path) =>
      _provider.pathContext.joinAll([_root, ...p.posix.split(path)]);

  /// The file at [path], whether or not there is one.
  File file(String path) => _provider.getFile(_absolute(path));

  /// The directory at [path], whether or not there is one.
  Folder folder(String path) => _provider.getFolder(_absolute(path));

  /// The text of the file at [path], or `null` with a problem when there is
  /// no such file.
  String? read(String path) {
    final onDisk = file(path);
    if (onDisk.exists) return onDisk.readAsStringSync();
    problem(path, 'The file is missing.');
    return null;
  }

  /// The map the YAML file at [path] holds, or `null` with a problem.
  YamlMap? readMap(String path) {
    final text = read(path);
    if (text == null) return null;
    final YamlNode node;
    try {
      node = loadYamlNode(text);
    } on YamlException catch (exception) {
      problem(path, 'The file is not YAML: ${exception.message}');
      return null;
    }
    if (node is YamlMap) return node;
    problem(path, 'The file is not a map of fields.');
    return null;
  }

  /// The directories directly under [path], by name, in the order of their
  /// names. Whatever else is there, apart from a file whose name starts with
  /// a dot, is a problem.
  List<String> directoriesOf(String path) {
    final onDisk = folder(path);
    if (!onDisk.exists) return const [];
    final names = <String>[];
    for (final child in onDisk.getChildren()) {
      final name = child.shortName;
      if (child is Folder) {
        if (!name.startsWith('.')) names.add(name);
      } else if (!name.startsWith('.')) {
        problem(
          '$path/$name',
          'This is not a directory: only directories '
              'are expected here.',
        );
      }
    }
    return names..sort();
  }
}
