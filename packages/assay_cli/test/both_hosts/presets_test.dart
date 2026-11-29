/// The three presets as a project meets them: both hosts on a fixture
/// project that moves from one preset to the next, the standard analysis
/// command on a fixture project that does not use Flutter, and the SDK
/// lints of each preset as the standard analysis command takes them.
///
/// These tests are slow: they start the standard analysis command, and the
/// analysis server compiles assay's plugin on first use.
@Tags(['slow'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../support/fixture_copy.dart';
import '../support/fixtures.dart';
import '../support/hosts.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

const _options = 'analysis_options.yaml';

/// What the standard analysis command reports in the fixture project
/// `ladder_project` under the core preset: the violations of two blocking
/// rules, one of them a rule for code that uses Flutter.
const _underCore = {
  'WARNING setstate_after_await lib/counter.dart:15:5',
  'WARNING avoid_non_null_assertion lib/parser.dart:1:35',
};

/// What the recommended preset adds to [_underCore]: the violations of
/// two advisory rules, an SDK lint that the preset raises to a warning
/// and an SDK lint at info.
const _addedByRecommended = {
  'INFO avoid_late lib/sample.dart:2:18',
  'INFO avoid_global_mutable_state lib/settings.dart:1:5',
  'WARNING unawaited_futures lib/storage.dart:4:3',
  'INFO avoid_print lib/storage.dart:8:3',
};

/// What the strict preset adds to the two above: the numbers without a
/// name of an advisory rule that waits in strict, a function over the
/// tighter limit, and two SDK lints that only this preset switches on.
const _addedByStrict = {
  'INFO no_magic_number lib/sample.dart:4:19',
  'INFO no_magic_number lib/settings.dart:1:15',
  'INFO no_magic_number lib/settings.dart:3:65',
  'INFO max_parameters lib/labels.dart:1:8',
  'INFO type_annotate_public_apis lib/settings.dart:1:5',
  'INFO prefer_single_quotes lib/storage.dart:11:18',
};

/// The members of [diagnostics] that are violations of a rule of assay,
/// each without its severity. The report of the standard analysis command
/// does not say which plugin a diagnostic came from, so the rule names
/// decide.
Set<String> _ofAssay(Iterable<String> diagnostics) => {
  for (final diagnostic in diagnostics)
    if (ruleRegistry.find(diagnostic.split(' ')[1]) != null)
      diagnostic.substring(diagnostic.indexOf(' ') + 1),
};

/// How many of [diagnostics] have the severity [severity].
int _count(Iterable<String> diagnostics, String severity) =>
    diagnostics.where((one) => one.startsWith('$severity ')).length;

void main() {
  group('both hosts, on a fixture project that moves from one preset to '
      'the next by changing the one word of its include: line,', () {
    final checked = <Preset, CheckRun>{};
    // The standard analysis command writes an SDK lint twice; a set holds
    // it once.
    final analyzed = <Preset, Set<String>>{};
    final optionsOf = <Preset, String>{};

    setUpAll(() async {
      final copy = await copyOfFixture('ladder_project');
      final options = File(p.join(copy, _options));
      final adoptsCore = options.readAsStringSync();
      for (final preset in Preset.values) {
        optionsOf[preset] = adoptsCore.replaceFirst(
          '/core.yaml',
          '/${preset.name}.yaml',
        );
        options.writeAsStringSync(optionsOf[preset] ?? '');
        checked[preset] = await checkProjectAt(copy);
        analyzed[preset] = (await runAnalysisCommandAt(
          copy,
        )).diagnostics.toSet();
      }
    });

    test('adopt each preset through a root options file that differs from '
        'the one of the fixture in one word', () {
      final words = [
        for (final preset in Preset.values)
          (optionsOf[preset] ?? '').split(RegExp(r'[\s/.]+')),
      ];

      expect(words[0], contains('core'));
      for (final (index, preset) in Preset.values.indexed) {
        expect([
          for (final (place, word) in words[index].indexed)
            if (word != words[0][place]) word,
        ], preset == Preset.core ? isEmpty : [preset.name]);
        expect(
          checked[preset]?.result['config'],
          containsPair('preset', preset.name),
        );
      }
    });

    test('report under core the violations of the blocking rules and '
        'nothing else: 2 blocking, 0 advisory', () {
      expect(analyzed[Preset.core], _underCore);
      expect(_count(_underCore, 'WARNING'), 2);
      expect(_count(_underCore, 'INFO'), 0);
    });

    test('report under recommended the advisory rules and the SDK lints of '
        'the preset as well, one of them blocking: 3 blocking, 3 '
        'advisory', () {
      final expected = {..._underCore, ..._addedByRecommended};

      expect(analyzed[Preset.recommended], expected);
      expect(_count(expected, 'WARNING'), 3);
      expect(_count(expected, 'INFO'), 3);
    });

    test('report under strict the numbers without a name, a function over '
        'the tighter limit and the SDK lints that only strict switches on as '
        'well: 3 blocking, 9 advisory', () {
      final expected = {
        ..._underCore,
        ..._addedByRecommended,
        ..._addedByStrict,
      };

      expect(analyzed[Preset.strict], expected);
      expect(_count(expected, 'WARNING'), 3);
      expect(_count(expected, 'INFO'), 9);
    });

    test('agree on the violations of the rules of assay under each preset, '
        "and assay's own engine counts them by their tier", () {
      for (final (preset, blocking, advisory) in const [
        (Preset.core, 2, 0),
        (Preset.recommended, 2, 2),
        (Preset.strict, 2, 6),
      ]) {
        final run = checked[preset];

        expect(
          run?.violations.toSet(),
          _ofAssay(analyzed[preset] ?? const {}),
          reason: preset.name,
        );
        expect(
          run?.result['summary'],
          allOf(
            containsPair('blocking', blocking),
            containsPair('advisory', advisory),
          ),
          reason: preset.name,
        );
        expect(
          run?.result['config'],
          containsPair('errors', isEmpty),
          reason: preset.name,
        );
      }
    });

    test('are silent for avoid_late, and under strict for no_magic_number '
        'as well, in the test directory, where the file `test/sample.dart` '
        'holds what `lib/sample.dart` is reported for', () {
      final fixture = fixtureProject('ladder_project');
      expect(
        File(p.join(fixture, 'test', 'sample.dart')).readAsStringSync(),
        File(p.join(fixture, 'lib', 'sample.dart')).readAsStringSync(),
      );

      for (final (preset, underLib) in const [
        (Preset.recommended, ['INFO avoid_late lib/sample.dart:2:18']),
        (
          Preset.strict,
          [
            'INFO avoid_late lib/sample.dart:2:18',
            'INFO no_magic_number lib/sample.dart:4:19',
          ],
        ),
      ]) {
        expect(analyzed[preset], containsAll(underLib), reason: preset.name);
        expect(
          [
            ...?analyzed[preset],
            ...?checked[preset]?.violations,
          ].where((reported) => reported.contains(' test/')),
          isEmpty,
          reason: preset.name,
        );
      }
    });

    test('draw no warning in the options file or the pubspec of the '
        'project under any preset', () {
      for (final preset in Preset.values) {
        expect(
          analyzed[preset]?.where((reported) => reported.contains('.yaml:')),
          isEmpty,
          reason: preset.name,
        );
      }
    });
  });

  group('both hosts, on a fixture project that does not use Flutter and '
      'adopts the strict preset,', () {
    late CheckRun checked;
    late AnalysisRun analyzed;

    setUpAll(() async {
      checked = await checkFixture('pure_dart_project');
      analyzed = await analyzeFixture('pure_dart_project');
    });

    test('report the one violation of a rule for any Dart code, so the '
        'rules judged the project, and nothing else: no rule and no SDK '
        'lint for Flutter code reports classes that are only named like '
        "Flutter's, and nothing draws a warning in the options file", () {
      const violation = 'avoid_non_null_assertion lib/parser.dart:3:35';

      expect(checked.violations, [violation]);
      expect(checked.result['config'], containsPair('errors', isEmpty));
      expect(checked.result['config'], containsPair('preset', 'strict'));
      expect(analyzed.diagnostics, ['WARNING $violation']);
    });
  });

  group('the standard analysis command, on a project whose own options '
      'file holds what a preset holds for the analyzer and the SDK '
      'lints,', () {
    /// What the standard analysis command reports in the root options file
    /// of a project whose file is the `analyzer` and the `linter` section
    /// of the preset [preset], with the SDK lints [more] switched on
    /// besides. JSON is YAML, so the sections are written as JSON.
    ///
    /// The command reports less of an options file that is included: a
    /// lint it does not know draws a warning there, a deprecated one and
    /// two that contradict each other do not.
    Future<List<String>> inOptionsFile(
      Preset preset, {
      List<String> more = const [],
    }) async {
      final content = loadYaml(
        File(
          p.join(presetPackageRoot(), 'lib', '${preset.name}.yaml'),
        ).readAsStringSync(),
      );
      final sections =
          jsonDecode(
                jsonEncode({
                  'analyzer':
                      (content as YamlMap)['analyzer'] ??
                      const <String, Object?>{},
                  'linter': content['linter'],
                }),
              )
              as Map<String, Object?>;
      final lints = jsonObject(sections['linter'])['rules'];
      for (final lint in more) {
        jsonObject(lints)[lint] = true;
      }
      final project = await temporaryProject({
        _options: jsonEncode(sections),
        'pubspec.yaml':
            'name: temporary_project\n'
            'publish_to: none\n'
            'environment:\n'
            '  sdk: ^3.11.0\n',
        'lib/one.dart': 'int one() => 1;\n',
      });
      return [
        for (final diagnostic in (await runAnalysisCommandAt(
          project,
        )).diagnostics.toSet())
          if (diagnostic.contains(' $_options:')) diagnostic.split(' ')[1],
      ];
    }

    for (final preset in Preset.values) {
      test('takes every SDK lint, every severity and every language mode '
          'of ${preset.name} without a warning: none is unknown to the '
          'SDK that runs the test, none is deprecated or removed, and no '
          'two contradict each other', () async {
        expect(await inOptionsFile(preset), isEmpty);
      });
    }

    test('does warn of a lint it does not know and of two that contradict '
        'each other: the check above can fail', () async {
      expect(await inOptionsFile(Preset.strict, more: ['not_an_sdk_lint']), [
        'undefined_lint',
      ]);
      expect(
        await inOptionsFile(Preset.strict, more: ['prefer_relative_imports']),
        ['incompatible_lint'],
      );
    });
  });
}
