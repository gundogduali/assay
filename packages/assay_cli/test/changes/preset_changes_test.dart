/// Which changes a move from one preset of assay to another is: the
/// comparison of two configurations, each read from the preset files that
/// the `assay_lints` package of this workspace ships.
library;

import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixtures.dart';

/// The configuration of a project whose root options file holds [text].
/// The address of a preset is the file of that preset in the `assay_lints`
/// package of this workspace.
Configuration _read(String text) => readConfiguration(
  optionsFile: Uri.parse('file:///project/analysis_options.yaml'),
  text: text,
  readIncluded: (address) {
    for (final preset in Preset.values) {
      if (address == preset.address) {
        return File(
          p.join(presetPackageRoot(), 'lib', '${preset.name}.yaml'),
        ).readAsStringSync();
      }
    }
    return null;
  },
  rules: ruleRegistry,
);

/// The changes between a project that adopts the preset [before] and the
/// same project once the one word of its `include:` line names the preset
/// [after], each as `<key>: <before> -> <after>`. [own] is what the root
/// options file holds below that line, before and after.
List<String> _changes({
  required Preset before,
  required Preset after,
  String own = '',
}) {
  String adopting(Preset preset) => 'include: ${preset.address}\n$own';
  final from = _read(adopting(before));
  final to = _read(adopting(after));
  expect(from.errors, isEmpty);
  expect(to.errors, isEmpty);
  return [
    for (final change in configurationChangesBetween(from, to))
      '${change.key}: ${change.before} -> ${change.after}',
  ];
}

/// The changes between a project that adopts the strict preset and the
/// same project once its root options file holds [own] below the
/// `include:` line, each as `<key>: <before> -> <after>`.
List<String> _changesUnderStrict(String own) {
  final adopts = 'include: ${Preset.strict.address}\n';
  return [
    for (final change in configurationChangesBetween(
      _read(adopts),
      _read('$adopts$own'),
    ))
      '${change.key}: ${change.before} -> ${change.after}',
  ];
}

const _testDirectories = '[test/**, integration_test/**, test_driver/**]';

/// The six severities that the recommended and the strict preset raise,
/// each as the change it is when it is lost.
const _sixSeveritiesLost = [
  'analyzer.errors.avoid_dynamic_calls: warning -> null',
  'analyzer.errors.cancel_subscriptions: warning -> null',
  'analyzer.errors.discarded_futures: warning -> null',
  'analyzer.errors.empty_catches: warning -> null',
  'analyzer.errors.unawaited_futures: warning -> null',
  'analyzer.errors.use_build_context_synchronously: warning -> null',
];

void main() {
  group('the changes between two configurations, where the project moved '
      'from one preset of assay to another,', () {
    test('are the preset, the three strict language modes, the six limits '
        'that are looser and the limit of max_cognitive_complexity, which is '
        'gone, from strict to recommended, and none of the 90 SDK lints that '
        'only strict switches on', () {
      expect(_changes(before: Preset.strict, after: Preset.recommended), [
        'preset: strict -> recommended',
        'analyzer.language.strict-casts: true -> false',
        'analyzer.language.strict-inference: true -> false',
        'analyzer.language.strict-raw-types: true -> false',
        'assay.rules.max_function_length.max: 40 -> 60',
        'assay.rules.max_cyclomatic_complexity.max: 10 -> 15',
        'assay.rules.max_cognitive_complexity.max: 15 -> null',
        'assay.rules.max_nesting_depth.max: 3 -> 4',
        'assay.rules.max_parameters.max: 4 -> 6',
        'assay.rules.max_file_length.max: 400 -> 600',
        'assay.rules.max_widget_nesting.max: 7 -> 10',
      ]);
    });

    test('are the same eleven the other way round, from recommended to '
        'strict', () {
      expect(_changes(before: Preset.recommended, after: Preset.strict), [
        'preset: recommended -> strict',
        'analyzer.language.strict-casts: false -> true',
        'analyzer.language.strict-inference: false -> true',
        'analyzer.language.strict-raw-types: false -> true',
        'assay.rules.max_function_length.max: 60 -> 40',
        'assay.rules.max_cyclomatic_complexity.max: 15 -> 10',
        'assay.rules.max_cognitive_complexity.max: null -> 15',
        'assay.rules.max_nesting_depth.max: 4 -> 3',
        'assay.rules.max_parameters.max: 6 -> 4',
        'assay.rules.max_file_length.max: 600 -> 400',
        'assay.rules.max_widget_nesting.max: 10 -> 7',
      ]);
    });

    test('are the preset, the six severities, the five excludes and the six '
        'limits from recommended to core, where a limit that is gone is no '
        'value at all, and none of the 109 SDK lints', () {
      expect(_changes(before: Preset.recommended, after: Preset.core), [
        'preset: recommended -> core',
        'analyzer.errors.avoid_dynamic_calls: warning -> null',
        'analyzer.errors.cancel_subscriptions: warning -> null',
        'analyzer.errors.discarded_futures: warning -> null',
        'analyzer.errors.empty_catches: warning -> null',
        'analyzer.errors.unawaited_futures: warning -> null',
        'analyzer.errors.use_build_context_synchronously: warning -> null',
        'assay.rules.avoid_late.exclude: $_testDirectories -> []',
        'assay.rules.no_magic_number.exclude: $_testDirectories -> []',
        'assay.rules.max_function_length.exclude: $_testDirectories -> []',
        'assay.rules.max_function_length.max: 60 -> null',
        'assay.rules.max_cyclomatic_complexity.max: 15 -> null',
        'assay.rules.max_nesting_depth.max: 4 -> null',
        'assay.rules.max_parameters.max: 6 -> null',
        'assay.rules.max_file_length.exclude: $_testDirectories -> []',
        'assay.rules.max_file_length.max: 600 -> null',
        'assay.rules.nullable_to_string.exclude: $_testDirectories -> []',
        'assay.rules.max_widget_nesting.max: 10 -> null',
      ]);
    });

    test('leave out a limit that the project gives itself, which the move '
        'does not change', () {
      expect(
        _changes(
          before: Preset.strict,
          after: Preset.recommended,
          own: 'assay:\n  rules:\n    max_parameters: {max: 5}\n',
        ),
        isNot(contains(startsWith('assay.rules.max_parameters.'))),
      );
    });

    test('name an SDK lint of the presets only where the project decides '
        'it: one that the project switches off, and that the lower preset '
        'does not name', () {
      const own = 'linter:\n  rules:\n    prefer_single_quotes: false\n';

      expect(
        _changes(before: Preset.strict, after: Preset.recommended, own: own),
        hasLength(11),
      );
      expect(
        _changes(
          before: Preset.strict,
          after: Preset.recommended,
        ).where((change) => change.startsWith('linter.')),
        isEmpty,
      );
    });

    test('give a limit as JSON holds it: a whole number, and no value '
        'where there is no limit', () {
      final changes = configurationChangesBetween(
        _read('include: ${Preset.recommended.address}\n'),
        _read('include: ${Preset.core.address}\n'),
      );
      final limit = changes.firstWhere(
        (change) => change.key == 'assay.rules.max_parameters.max',
      );

      expect(limit.before, 6);
      expect(limit.after, isNull);
    });
  });

  group('the changes between two configurations, where one line of the '
      "project's own file takes away what the strict preset set,", () {
    test('name every SDK lint of the preset as switched off under a '
        '`linter.rules` that is a word, which drops them all for the '
        'analyzer', () {
      final changes = _changesUnderStrict('linter:\n  rules: none\n');

      expect(changes, hasLength(199));
      expect(
        changes,
        contains('linter.rules.unawaited_futures: true -> false'),
      );
      expect(changes, everyElement(endsWith(': true -> false')));
      expect(changes, everyElement(startsWith('linter.rules.')));
    });

    test('name the six severities of the preset as lost under an '
        '`analyzer.errors` that is a word, which leaves the six lints at '
        'the severity of an info', () {
      expect(
        _changesUnderStrict('analyzer:\n  errors: none\n'),
        _sixSeveritiesLost,
      );
    });

    test('name a strict language mode as switched off, each of the three '
        'under an `analyzer.language` that is a number, and all of them '
        'with the six severities under an `analyzer` that is one', () {
      const modesOff = [
        'analyzer.language.strict-casts: true -> false',
        'analyzer.language.strict-inference: true -> false',
        'analyzer.language.strict-raw-types: true -> false',
      ];

      expect(
        _changesUnderStrict(
          'analyzer:\n  language:\n    strict-casts: false\n',
        ),
        [modesOff.first],
      );
      expect(_changesUnderStrict('analyzer:\n  language: 5\n'), modesOff);
      expect(_changesUnderStrict('analyzer: 5\n'), [
        ..._sixSeveritiesLost,
        ...modesOff,
      ]);
    });

    test('name one SDK lint as switched off where its value is a number, '
        'and one severity as lost where its value is none', () {
      expect(_changesUnderStrict('linter:\n  rules:\n    avoid_print: 5\n'), [
        'linter.rules.avoid_print: true -> false',
      ]);
      expect(
        _changesUnderStrict('analyzer:\n  errors:\n    empty_catches: nope\n'),
        ['analyzer.errors.empty_catches: warning -> null'],
      );
    });

    test('name nothing where a line has no effect for the analyzer: a '
        'section with nothing written, a lint named with no value, a code '
        'in upper case over the one of the preset', () {
      for (final own in [
        'linter:\n  rules:\n',
        'linter:\n  rules:\n    avoid_print:\n',
        'analyzer:\n  errors:\n',
        'analyzer:\n  errors:\n    EMPTY_CATCHES: ignore\n',
      ]) {
        expect(_changesUnderStrict(own), isEmpty, reason: own);
      }
    });
  });
}
