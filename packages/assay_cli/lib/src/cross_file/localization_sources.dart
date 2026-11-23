import 'dart:convert';

import 'package:analyzer/file_system/file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:meta/meta.dart';
import 'package:yaml/yaml.dart';

/// One key of a translation file of easy_localization: a text, or a map of
/// the forms of one text by number or by gender, which easy_localization
/// looks up as one key with `plural()` or with a gender.
@immutable
final class TranslationKey {
  /// Creates the key [key], whose name stands at [range], with the names of
  /// its [forms] for a map of forms.
  const TranslationKey({
    required this.key,
    required this.range,
    this.forms = const [],
  });

  /// The key as code names it, the keys of the maps it is nested in joined
  /// with dots in front: `home.title`.
  final String key;

  /// Where the key's own name stands in its file.
  final ViolationRange range;

  /// The names of the forms of a map of forms, such as `one` and `other`;
  /// empty for a text.
  final List<String> forms;

  /// The keys by which code can name this one: the key, and the key of
  /// each of its forms.
  Iterable<String> get names => [key, for (final form in forms) '$key.$form'];
}

/// One translation file of easy_localization: a JSON object of the texts
/// of one language by their keys.
@immutable
final class TranslationFile {
  /// Creates the file at the absolute [path] with [keys], whose texts link
  /// to the keys [links].
  const TranslationFile({
    required this.path,
    required this.keys,
    required this.links,
  });

  /// The absolute path of the file.
  final String path;

  /// The keys of the file, in the order of the file.
  final List<TranslationKey> keys;

  /// The keys that the texts of the file link to, as `@:brand` in
  /// `"About @:brand"` links to `brand`.
  final Set<String> links;
}

/// The files of a project's localization that are not Dart files, as
/// `unused_l10n` reads them: the options of Flutter's localization
/// generator and the translation files of easy_localization.
final class LocalizationSources {
  /// Creates the sources of [_project], whose directories are listed
  /// through [provider], the file system on disk unless given.
  LocalizationSources(this._project, {ResourceProvider? provider})
    : _provider = provider ?? PhysicalResourceProvider.INSTANCE;

  /// The keys of the forms that easy_localization looks up below one key:
  /// by number with `plural()`, by gender with a gender.
  static const formNames = {
    'zero',
    'one',
    'two',
    'few',
    'many',
    'other',
    'male',
    'female',
  };

  /// What a text links to another key with: `@:key`, `@.upper:key`,
  /// `@:(key)`.
  static final _link = RegExp(r'@(?:\.[a-z]+)?:(?:[\w\-|.]+|\([\w\-|.]+\))');

  static const _start = ViolationRange(
    startLine: 1,
    startColumn: 1,
    endLine: 1,
    endColumn: 1,
  );

  /// How deep the objects and lists of a translation file may be nested:
  /// a file nested deeper cannot be read. No translation file nests its
  /// keys nearly so deep.
  static const _deepest = 100;

  final Project _project;
  final ResourceProvider _provider;
  final _byDirectory = <String, List<TranslationFile>>{};
  final _notChecked = <String>{};

  /// The template ARB file that Flutter's localization generator generates
  /// the classes of the package whose root is the absolute [packageRoot]
  /// from, as its `l10n.yaml` names it, or the generator's default
  /// `lib/l10n/app_en.arb`: by its path relative to the project root, with
  /// forward slashes. `null` where there is no such file.
  String? templateArbOf(String packageRoot) {
    final context = _project.pathContext;
    final options = _yamlAt(context.join(packageRoot, 'l10n.yaml'));
    final directory = options?['arb-dir'];
    final template = options?['template-arb-file'];
    final path = context.normalize(
      context.join(
        packageRoot,
        directory is String ? directory : 'lib/l10n',
        template is String ? template : 'app_en.arb',
      ),
    );
    return _project.exists(path) ? _project.relativePath(path) : null;
  }

  /// The directory at [path] relative to the absolute [packageRoot], as
  /// the `path` of a setup of easy_localization names it: by its absolute
  /// path, and by its path relative to the project root, with forward
  /// slashes.
  ({String path, String shown}) directoryOf(String packageRoot, String path) {
    final context = _project.pathContext;
    final absolute = context.normalize(
      context.join(packageRoot, context.joinAll(path.split('/'))),
    );
    return (path: absolute, shown: _project.relativePath(absolute));
  }

  /// The translation files directly in the directory at the absolute
  /// [directory], in the order of their paths: each file whose name ends
  /// with `.json` that holds a JSON object.
  ///
  /// None where one of those files cannot be read: it holds no JSON, as a
  /// file being edited may for a moment, or it is nested too deep. Which
  /// file holds a key decides where the key is reported, so no key of the
  /// directory is judged then, and each of its files is [notChecked].
  List<TranslationFile> translationFilesIn(String directory) =>
      _byDirectory[directory] ??= _readIn(directory);

  /// The files of the translations that were asked for in which no key was
  /// judged, each by its path relative to the project root, with forward
  /// slashes: every file whose name ends with `.json` in a directory that
  /// holds one that cannot be read.
  Set<String> get notChecked => {..._notChecked};

  /// The absolute paths of the files directly in [directory], in the order
  /// of their paths; none where there is no such directory or it cannot be
  /// read.
  List<String> _filesIn(String directory) {
    try {
      return [
        for (final child in _provider.getFolder(directory).getChildren())
          if (child is File) child.path,
      ]..sort();
    } on FileSystemException {
      // A directory that cannot be read holds no file to be found.
      return const [];
    }
  }

  /// The name of the file at the absolute [path] without its extension, as
  /// easy_localization names a translation file by its locale: `en-US`.
  String localeOf(String path) =>
      _project.pathContext.basenameWithoutExtension(path);

  YamlMap? _yamlAt(String path) {
    if (!_project.exists(path)) return null;
    try {
      return switch (loadYaml(_project.textOf(path))) {
        final YamlMap map => map,
        _ => null,
      };
    } on YamlException {
      // Options that are not YAML name nothing.
      return null;
    }
  }

  List<TranslationFile> _readIn(String directory) {
    final paths = [
      for (final path in _filesIn(directory))
        if (path.endsWith('.json')) path,
    ];
    final files = <TranslationFile>[];
    for (final path in paths) {
      final text = _project.textOf(path);
      final value = _decoded(text);
      if (value == _unreadable) {
        _notChecked.addAll(paths.map(_project.relativePath));
        return const [];
      }
      if (value is Map) files.add(_translationFile(path, text, value));
    }
    return files;
  }

  /// What stands for a file that cannot be read.
  static const _unreadable = #unreadable;

  /// What [text] holds as JSON, or [_unreadable] where it holds no JSON or
  /// is nested deeper than [_deepest].
  static Object? _decoded(String text) {
    final Object? value;
    try {
      value = jsonDecode(text);
    } on FormatException {
      return _unreadable;
    }
    return _isNestedDeeperThan(value, _deepest) ? _unreadable : value;
  }

  /// Whether [value], what a JSON text holds, nests its objects and lists
  /// deeper than [depth].
  static bool _isNestedDeeperThan(Object? value, int depth) {
    final open = [(value, 0)];
    while (open.isNotEmpty) {
      final (each, level) = open.removeLast();
      if (level > depth) return true;
      final members = switch (each) {
        final Map<Object?, Object?> map => map.values,
        final List<Object?> list => list,
        _ => const <Object?>[],
      };
      open.addAll([for (final member in members) (member, level + 1)]);
    }
    return false;
  }

  /// The translation file at [path], whose [text] holds the JSON object
  /// [value].
  static TranslationFile _translationFile(
    String path,
    String text,
    Map<Object?, Object?> value,
  ) {
    final keys = <TranslationKey>[];
    final links = <String>{};
    _collect(_withPlaces(text) ?? value, '', keys, links);
    return TranslationFile(path: path, keys: keys, links: links);
  }

  /// [text], a JSON object, read with the place of each of its keys, or
  /// `null` where the YAML reader, which keeps the places, does not read
  /// it.
  static YamlMap? _withPlaces(String text) {
    try {
      return switch (loadYamlNode(text)) {
        final YamlMap map => map,
        _ => null,
      };
    } on YamlException {
      // The keys are read without their places.
      return null;
    }
  }

  static void _collect(
    Object map,
    String prefix,
    List<TranslationKey> keys,
    Set<String> links,
  ) {
    for (final (:name, :value, :range) in _membersOf(map)) {
      final key = '$prefix$name';
      if (value is Map) {
        final forms = [
          for (final form in value.keys)
            if (formNames.contains(form)) '$form',
        ];
        if (forms.isEmpty) {
          _collect(value, '$key.', keys, links);
          continue;
        }
        keys.add(TranslationKey(key: key, range: range, forms: forms));
        links.addAll(_linksIn(value.values));
      } else {
        keys.add(TranslationKey(key: key, range: range));
        links.addAll(_linksIn([value]));
      }
    }
  }

  /// The members of [map], a JSON object, each with the place of its key
  /// where it is known.
  static Iterable<({String name, Object? value, ViolationRange range})>
  _membersOf(Object map) => switch (map) {
    YamlMap(:final nodes) => [
      for (final MapEntry(:key, :value) in nodes.entries)
        (
          name: '${key is YamlNode ? key.value : key}',
          value: value is YamlScalar ? value.value : value,
          range: key is YamlNode ? _rangeOf(key) : _start,
        ),
    ],
    Map() => [
      for (final MapEntry(:key, :value) in map.entries)
        (name: '$key', value: value, range: _start),
    ],
    _ => const [],
  };

  static ViolationRange _rangeOf(YamlNode node) => ViolationRange(
    startLine: node.span.start.line + 1,
    startColumn: node.span.start.column + 1,
    endLine: node.span.end.line + 1,
    endColumn: node.span.end.column + 1,
  );

  /// The keys that the texts among [values] link to.
  static Iterable<String> _linksIn(Iterable<Object?> values) => [
    for (final value in values)
      if (value is String)
        for (final match in _link.allMatches(value))
          (match[0] ?? '')
              .replaceFirst(RegExp(r'^@(?:\.[a-z]+)?:'), '')
              .replaceAll(RegExp('[()]'), ''),
  ];
}
