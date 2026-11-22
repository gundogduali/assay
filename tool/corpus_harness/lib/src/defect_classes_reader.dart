import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/corpus_files.dart';
import 'package:corpus_harness/src/record_fields.dart';
import 'package:yaml/yaml.dart';

final _className = RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*$');

/// The list of defect classes of the corpus in [files], or `null` with a
/// problem when its file cannot be read. [ruleNames] are the names of
/// assay's rules: each has to name the defect classes it is meant to catch.
DefectClasses? readDefectClasses(CorpusFiles files, List<String> ruleNames) {
  const path = CorpusLayout.defectClasses;
  final map = files.readMap(path);
  if (map == null) return null;

  final fields = RecordFields(
    map,
    path,
    'the list of defect classes',
    files.problem,
  );
  final written = fields.map('classes');
  final rules = fields.map('rules');
  fields.finish();

  final classes = _classesIn(written ?? YamlMap(), files);
  final ofRule = <String, List<String>>{};
  for (final MapEntry(:key, :value) in (rules ?? YamlMap()).nodes.entries) {
    final rule = '${key is YamlScalar ? key.value : key}';
    if (!ruleNames.contains(rule)) {
      files.problem(path, '`$rule` is not a rule of assay.');
      continue;
    }
    ofRule[rule] = _classesNamedFor(rule, value, classes, files);
  }
  if (rules != null) _checkEveryRuleNamesOne(files, ruleNames, ofRule);
  return DefectClasses(classes: classes, ofRule: ofRule);
}

/// Notes as a problem each of [ruleNames] for which [ofRule] holds no
/// defect class.
void _checkEveryRuleNamesOne(
  CorpusFiles files,
  List<String> ruleNames,
  Map<String, List<String>> ofRule,
) {
  for (final rule in ruleNames) {
    if (ofRule[rule]?.isEmpty ?? true) {
      files.problem(
        CorpusLayout.defectClasses,
        'The rule `$rule` names no defect class it is '
        'meant to catch.',
      );
    }
  }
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

/// The defect classes that [written] names for [rule] in the list of
/// defect classes: those of [classes]. A name that is none of them is a
/// problem.
List<String> _classesNamedFor(
  String rule,
  YamlNode written,
  Map<String, String> classes,
  CorpusFiles files,
) {
  final named = <String>[];
  if (written is! YamlList) return named;
  for (final node in written.nodes) {
    final name = node.value;
    if (name is String && classes.containsKey(name)) {
      named.add(name);
    } else {
      files.problem(
        CorpusLayout.defectClasses,
        'The rule `$rule` names `$name`, which is not a '
        'defect class of the list.',
      );
    }
  }
  return named;
}
