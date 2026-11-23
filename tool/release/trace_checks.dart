/// The release checks for traces of what assay no longer is: the install
/// route by which a project ran the program from a dependency of its own,
/// and the layout in which the presets were in the package of the plugin
/// and a project depended on that package.
///
/// The patterns are written so that no line of this file matches them.
library;

import 'package:yaml/yaml.dart';

import 'package_checks.dart';

/// The old install route: the program run from a dependency of the
/// project, by `dart run`, `dart pub run` or `flutter pub run`.
final oldInstallRoutePattern = RegExp(
  r'\b(?:dart|flutter)(?: pub)? run assay_cli\b',
);

/// The old layout: a preset addressed in the package of the plugin.
final oldPresetAddressPattern = RegExp(
  r'package:assay/[^\s"'
  "'`]*"
  r'\.yaml',
);

/// One place in a file where a pattern matched: its path in the
/// repository, its line and its column, both from 1.
typedef Place = ({String file, int line, int column});

/// Every place in [text], the content of [file], where [pattern] matches.
List<Place> placesOf(RegExp pattern, String file, String text) {
  final lines = text.split('\n');
  return [
    for (final (index, line) in lines.indexed)
      for (final match in pattern.allMatches(line))
        (file: file, line: index + 1, column: match.start + 1),
  ];
}

/// What is wrong with the pubspec [pubspec] of a project or an example at
/// [file]: it lists [package] among its dependencies of any kind. A project
/// takes the presets from `assay_lints` and the program from a global
/// activation, and depends on neither the plugin nor the program.
List<String> projectDependencyProblems(
  String file,
  Object? pubspec,
  String package,
) => [
  if (pubspec is Map<Object?, Object?>)
    for (final section in dependencySections)
      if (pubspec[section] case final Map<Object?, Object?> dependencies
          when dependencies.containsKey(package))
        '$file lists $package under $section.',
];

/// The pubspecs written as examples in the Markdown text [markdown]: the
/// content of every fenced block marked `yaml` that is a map with a
/// section of dependencies.
List<Object?> examplePubspecsIn(String markdown) {
  final blocks = RegExp(
    r'^```ya?ml[^\n]*\n(.*?)^```',
    multiLine: true,
    dotAll: true,
  );
  return [
    for (final block in blocks.allMatches(markdown))
      if (_yamlOf(block.group(1) ?? '') case final Map<Object?, Object?> map
          when map.keys.any(dependencySections.contains))
        map,
  ];
}

Object? _yamlOf(String text) {
  try {
    return loadYaml(text);
  } on YamlException {
    return null;
  }
}
