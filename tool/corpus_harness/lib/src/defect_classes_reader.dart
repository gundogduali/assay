import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/corpus_files.dart';
import 'package:corpus_harness/src/record_fields.dart';
import 'package:yaml/yaml.dart';

final _className = RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*$');

/// The list of defect classes of the corpus in [files], or `null` with a
/// problem when its file cannot be read.
///
/// [ruleNames] are the names of assay's rules, and [sdkLintNames] those of
/// the blocking SDK lints that the measurement judges beside them: each
/// has to name the defect classes it is meant to catch, the rules under
/// `rules` and the SDK lints under `sdk_lints`.
DefectClasses? readDefectClasses(
  CorpusFiles files, {
  required List<String> ruleNames,
  required List<String> sdkLintNames,
}) {
  final map = files.readMap(CorpusLayout.defectClasses);
  if (map == null) return null;

  final fields = RecordFields(
    map,
    CorpusLayout.defectClasses,
    'the list of defect classes',
    files.problem,
  );
  final written = fields.map('classes');
  final rules = fields.map('rules');
  final sdkLints = fields.map('sdk_lints');
  fields.finish();

  final sections = _Sections(files, _classesIn(written ?? YamlMap(), files));
  return DefectClasses(
    classes: sections.classes,
    ofRule: {
      if (rules != null) ...sections.ofEach(rules, ruleNames, _rulesOfAssay),
      if (sdkLints != null)
        ...sections.ofEach(sdkLints, sdkLintNames, _sdkLints),
    },
  );
}

/// What a section of the list of defect classes names the classes of: what
/// one of them is, and how a sentence names one.
typedef _Kind = ({String what, String one});

const _Kind _rulesOfAssay = (what: 'a rule of assay', one: 'The rule');

const _Kind _sdkLints = (
  what: 'a blocking SDK lint that the measurement judges',
  one: 'The SDK lint',
);

/// The reading of the sections of the list of defect classes in [files]
/// that name, for each rule or SDK lint, the classes of [classes] it is
/// meant to catch.
final class _Sections {
  _Sections(this.files, this.classes);

  final CorpusFiles files;

  /// Every defect class of the list by its name, with what it means.
  final Map<String, String> classes;

  /// The defect classes that [section] names for each of [names], the
  /// rules or SDK lints of [kind], by name. A name that is none of [names]
  /// is a problem, and so is each of [names] that names no class.
  Map<String, List<String>> ofEach(
    YamlMap section,
    List<String> names,
    _Kind kind,
  ) {
    final ofEach = <String, List<String>>{};
    for (final MapEntry(:key, :value) in section.nodes.entries) {
      final name = '${key is YamlScalar ? key.value : key}';
      if (names.contains(name)) {
        ofEach[name] = _namedFor(name, value, kind);
      } else {
        _problem('`$name` is not ${kind.what}.');
      }
    }
    for (final name in names) {
      if (ofEach[name]?.isEmpty ?? true) {
        _problem(
          '${kind.one} `$name` names no defect class it is meant to catch.',
        );
      }
    }
    return ofEach;
  }

  /// The defect classes that [written] names for [name], a rule or an SDK
  /// lint of [kind]: those of [classes]. A name that is none of them is a
  /// problem.
  List<String> _namedFor(String name, YamlNode written, _Kind kind) {
    final named = <String>[];
    if (written is! YamlList) return named;
    for (final node in written.nodes) {
      final value = node.value;
      if (value is String && classes.containsKey(value)) {
        named.add(value);
      } else {
        _problem(
          '${kind.one} `$name` names `$value`, which is not a defect class '
          'of the list.',
        );
      }
    }
    return named;
  }

  void _problem(String message) =>
      files.problem(CorpusLayout.defectClasses, message);
}

/// The defect classes that [written] holds, the `classes` of the list of
/// defect classes: each name with what it means. A name that is not in
/// lower case with underscores is a problem, and so is one with no meaning.
Map<String, String> _classesIn(YamlMap written, CorpusFiles files) {
  const path = CorpusLayout.defectClasses;
  final classes = <String, String>{};
  for (final MapEntry(:key, :value) in written.nodes.entries) {
    final name = key is YamlScalar ? key.value : null;
    final meaning = value.value;
    if (name is! String || !_className.hasMatch(name)) {
      files.problem(
        path,
        'The defect class `$key` is not a name in lower case '
        'with underscores.',
      );
    } else if (meaning is! String || meaning.trim().isEmpty) {
      files.problem(
        path,
        'The defect class `$name` does not say what it '
        'means.',
      );
    } else {
      classes[name] = meaning.trim();
    }
  }
  return classes;
}
