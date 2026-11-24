/// The release checks for traces of what assay no longer is: the install
/// route by which a project ran the program from a dependency of its own,
/// and the layout in which the presets were in the package of the plugin
/// and a project depended on that package.
///
/// The patterns are written so that no line of this file matches them, nor
/// its string literals joined.
library;

import 'package:yaml/yaml.dart';

import 'package_checks.dart';

/// The groups of a fenced YAML block in Markdown: the indent of its opening
/// fence and the text between the fences.
const _indent = 1;
const _body = 3;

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
/// In a Dart file, string literals that stand next to each other are read
/// as the one string they make, so that a text split over them is found,
/// at the place where it starts.
List<Place> placesOf(RegExp pattern, String file, String text) {
  final (joined, origins) = file.endsWith('.dart')
      ? _withAdjacentLiteralsJoined(text)
      : (text, null);
  return [
    for (final match in pattern.allMatches(joined))
      _placeAt(file, text, origins?[match.start] ?? match.start),
  ];
}

/// The place of [offset] in [text], the content of [file].
Place _placeAt(String file, String text, int offset) {
  final before = text.substring(0, offset);
  return (
    file: file,
    line: '\n'.allMatches(before).length + 1,
    column: offset - before.lastIndexOf('\n'),
  );
}

/// Where a string literal ends and the next begins with the same quote,
/// with only white space between them.
final _joint = RegExp(r'''(['"])\s+r?\1''');

/// [text] with each joint of adjacent string literals taken out, and for
/// each of its characters the offset in [text] it comes from.
(String, List<int>) _withAdjacentLiteralsJoined(String text) {
  final joined = StringBuffer();
  final origins = <int>[];
  var from = 0;
  for (final joint in _joint.allMatches(text)) {
    joined.write(text.substring(from, joint.start));
    origins.addAll([for (var i = from; i < joint.start; i++) i]);
    from = joint.end;
  }
  joined.write(text.substring(from));
  origins.addAll([for (var i = from; i < text.length; i++) i]);
  return ('$joined', origins);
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
/// content of every fenced block marked `yaml` or `yml` that is a map with
/// a section of dependencies. A fence is three backticks or three tildes
/// and may be indented, as in a list; the content is read without the
/// indentation of its fence.
List<Object?> examplePubspecsIn(String markdown) {
  final blocks = RegExp(
    r'^([ \t]*)(```|~~~)[ \t]*ya?ml\b[^\n]*\n(.*?)^[ \t]*\2[ \t]*$',
    multiLine: true,
    dotAll: true,
  );
  return [
    for (final block in blocks.allMatches(markdown))
      if (_yamlOf(
            _dedented(block.group(_body) ?? '', block.group(_indent) ?? ''),
          )
          case final Map<Object?, Object?> map
          when map.keys.any(dependencySections.contains))
        map,
  ];
}

/// [text] with [indent] taken from the start of each line that has it.
String _dedented(String text, String indent) => [
  for (final line in text.split('\n'))
    if (line.startsWith(indent)) line.substring(indent.length) else line,
].join('\n');

Object? _yamlOf(String text) {
  try {
    return loadYaml(text);
  } on YamlException {
    return null;
  }
}
