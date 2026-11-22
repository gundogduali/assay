/// Which changes a change made to the configuration: the comparison of two
/// configurations as the configuration reader gives them, in memory.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

/// The preset files of the project of these tests, by their addresses: a
/// core preset with the blocking rules, and a recommended preset that
/// holds one rule more and gives a rule parameter another value.
const _presets = {
  'package:assay_lints/core.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: true
      avoid_non_null_assertion: true
''',
  'package:assay_lints/recommended.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: true
      avoid_non_null_assertion: true
      no_placeholder_implementation: true
assay:
  rules:
    avoid_dynamic: {allow_json_maps: false}
''',
};

const _adoptsCore = 'include: package:assay_lints/core.yaml\n';

/// The configuration of a project whose root options file holds [text].
Configuration _read(String text) => readConfiguration(
  optionsFile: Uri.parse('file:///project/analysis_options.yaml'),
  text: text,
  readIncluded: (address) => _presets['$address'],
  rules: ruleRegistry,
);

/// The changes between the configuration of [before] and the one of
/// [after], two texts of the root options file, each as
/// `<key>: <before> -> <after>`.
List<String> _changes({required String before, required String after}) => [
  for (final change in configurationChangesBetween(_read(before), _read(after)))
    '${change.key}: ${change.before} -> ${change.after}',
];

void main() {
  group('the changes between two configurations', () {
    test('name a rule that was switched off, and one that was switched on '
        'again, by the key of its switch', () {
      const off =
          '''
$_adoptsCore
assay:
  rules:
    avoid_dynamic: {enabled: false}
''';

      expect(_changes(before: _adoptsCore, after: off), [
        'assay.rules.avoid_dynamic.enabled: true -> false',
      ]);
      expect(_changes(before: off, after: _adoptsCore), [
        'assay.rules.avoid_dynamic.enabled: false -> true',
      ]);
    });

    test('are the same for the short form of a switch as for the map', () {
      const short =
          '''
$_adoptsCore
assay:
  rules:
    avoid_dynamic: false
  cross_file:
    unused_code: false
''';
      const map =
          '''
$_adoptsCore
assay:
  rules:
    avoid_dynamic: {enabled: false}
  cross_file:
    unused_code: {enabled: false}
''';

      expect(_changes(before: _adoptsCore, after: short), [
        'assay.rules.avoid_dynamic.enabled: true -> false',
        'assay.cross_file.unused_code.enabled: true -> false',
      ]);
      expect(
        _changes(before: _adoptsCore, after: short),
        _changes(before: _adoptsCore, after: map),
      );
      expect(_changes(before: short, after: map), isEmpty);
    });

    test('name a rule parameter that was given another value, with the '
        'value before and the value after', () {
      const tuned =
          '''
$_adoptsCore
assay:
  rules:
    avoid_dynamic: {allow_json_maps: false}
    no_placeholder_implementation: {markers: [LATER]}
''';

      final changes = configurationChangesBetween(
        _read(_adoptsCore),
        _read(tuned),
      );

      expect(
        [for (final change in changes) change.key],
        [
          'assay.rules.avoid_dynamic.allow_json_maps',
          'assay.rules.no_placeholder_implementation.markers',
        ],
      );
      expect(changes.first.before, isTrue);
      expect(changes.first.after, isFalse);
      expect(changes.last.before, isA<List<Object?>>());
      expect(changes.last.after, ['LATER']);
    });

    test('name an entry added to and removed from `assay.exclude` and the '
        '`exclude` of a rule, each list whole before and after', () {
      const excluding =
          '''
$_adoptsCore
assay:
  exclude: ["**/*.g.dart", "lib/legacy/**"]
  rules:
    avoid_dynamic: {exclude: ["lib/interop/**"]}
''';
      const excludingLess =
          '''
$_adoptsCore
assay:
  exclude: ["**/*.g.dart"]
  rules:
    avoid_dynamic: {exclude: ["lib/interop/**", "lib/channel/**"]}
''';

      expect(_changes(before: _adoptsCore, after: excluding), [
        'assay.exclude: $defaultExcludePatterns -> '
            '[**/*.g.dart, lib/legacy/**]',
        'assay.rules.avoid_dynamic.exclude: [] -> [lib/interop/**]',
      ]);
      expect(_changes(before: excluding, after: excludingLess), [
        'assay.exclude: [**/*.g.dart, lib/legacy/**] -> [**/*.g.dart]',
        'assay.rules.avoid_dynamic.exclude: [lib/interop/**] -> '
            '[lib/interop/**, lib/channel/**]',
      ]);
    });

    test('name an entry added to `analyzer.exclude`, which keeps a file '
        'from being judged as well', () {
      const excluding =
          '''
$_adoptsCore
analyzer:
  exclude: ["lib/generated/**"]
''';

      expect(_changes(before: _adoptsCore, after: excluding), [
        'analyzer.exclude: [] -> [lib/generated/**]',
      ]);
    });

    test('name a cross-file check that was switched off or on, and a '
        'change of its `exclude`', () {
      const off =
          '''
$_adoptsCore
assay:
  cross_file:
    unused_files: {enabled: false}
    unused_code: {exclude: ["lib/api/**"]}
''';

      expect(_changes(before: _adoptsCore, after: off), [
        'assay.cross_file.unused_code.exclude: [] -> [lib/api/**]',
        'assay.cross_file.unused_files.enabled: true -> false',
      ]);
      expect(_changes(before: off, after: _adoptsCore), [
        'assay.cross_file.unused_code.exclude: [lib/api/**] -> []',
        'assay.cross_file.unused_files.enabled: false -> true',
      ]);
    });

    test('name another preset that was adopted, first, and with it the '
        'values it gives the rule parameters; not the rules it holds', () {
      const recommended = 'include: package:assay_lints/recommended.yaml\n';

      expect(_changes(before: recommended, after: _adoptsCore), [
        'preset: recommended -> core',
        'assay.rules.avoid_dynamic.allow_json_maps: false -> true',
      ]);
      expect(_changes(before: '', after: _adoptsCore), [
        'preset: null -> core',
      ]);
    });

    test('are none between a configuration and itself, and none when a '
        'change was made and then undone', () {
      const off =
          '''
$_adoptsCore
assay:
  exclude: ["lib/legacy/**"]
  rules:
    avoid_dynamic: false
''';
      const offAnotherWay = '''
# The same, written in another order.
assay:
  rules:
    avoid_dynamic: {enabled: false}
  exclude: ["lib/legacy/**"]
include: package:assay_lints/core.yaml
''';

      expect(_changes(before: off, after: off), isEmpty);
      expect(_changes(before: off, after: offAnotherWay), isEmpty);
      // The agent switches the rule off and on again: what is compared is
      // the configuration before the change and the one now.
      expect(_changes(before: _adoptsCore, after: _adoptsCore), isEmpty);
    });

    test('are none for a list whose entries only stand in another order', () {
      const one =
          '''
$_adoptsCore
assay:
  exclude: ["lib/a/**", "lib/b/**"]
''';
      const other =
          '''
$_adoptsCore
assay:
  exclude: ["lib/b/**", "lib/a/**"]
''';

      expect(_changes(before: one, after: other), isEmpty);
    });
  });
}
