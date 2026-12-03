import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../support/workspace.dart';

/// The six SDK lints that a preset raises to a warning, which makes them
/// blocking.
const _blockingSdkLints = {
  'empty_catches',
  'unawaited_futures',
  'discarded_futures',
  'avoid_dynamic_calls',
  'use_build_context_synchronously',
  'cancel_subscriptions',
};

/// The six SDK lints that no preset switches on.
const _sdkLintsInNoPreset = {
  'document_ignores',
  'public_member_api_docs',
  'lines_longer_than_80_chars',
  'require_trailing_commas',
  'use_late_for_private_fields_and_variables',
  'avoid_unused_constructor_parameters',
};

/// The limits a preset gives the limit rules: six under recommended, and
/// under strict the seventh, max_cognitive_complexity, which waits there.
const Map<Preset, Map<String, int>> _limits = {
  Preset.recommended: {
    'max_function_length': 60,
    'max_cyclomatic_complexity': 15,
    'max_nesting_depth': 4,
    'max_parameters': 6,
    'max_file_length': 600,
    'max_widget_nesting': 10,
  },
  Preset.strict: {
    'max_function_length': 40,
    'max_cyclomatic_complexity': 10,
    'max_cognitive_complexity': 15,
    'max_nesting_depth': 3,
    'max_parameters': 4,
    'max_file_length': 400,
    'max_widget_nesting': 7,
  },
};

/// How many SDK lints a preset switches on.
const Map<Preset, int> _sdkLintCounts = {
  Preset.core: 0,
  Preset.recommended: 109,
  Preset.strict: 199,
};

/// The path globs of the test directories of a package, where a preset
/// leaves five rules silent.
const _testDirectories = ['test/**', 'integration_test/**', 'test_driver/**'];

/// The rules a preset leaves silent in the test directories: two of the
/// limit rules, and three rules that have no other rule parameter set, two
/// of which, no_magic_number and nullable_to_string, wait in strict and
/// have their test directories under recommended as well.
const _silentInTests = [
  'max_function_length',
  'max_file_length',
  'avoid_late',
  'no_magic_number',
  'nullable_to_string',
];

/// Whether the rule named [rule] is a limit rule: one with a rule
/// parameter that is a limit.
bool _isLimitRule(String rule) =>
    ruleRegistry
        .find(rule)
        ?.parameterSchema
        .own
        .any((parameter) => parameter is LimitRuleParameter) ??
    false;

void main() {
  final packages = workspacePackages();
  final assayRoot = packages['assay'] ?? '';
  final presetPackageRoot = packages[Preset.package] ?? '';
  final allRules = [for (final rule in ruleRegistry.rules) rule.name];
  List<String> rulesOf(Preset preset) => [
    for (final rule in ruleRegistry.rules)
      if (rule.lowestPreset.index <= preset.index) rule.name,
  ];

  File presetFileOf(Preset preset) =>
      File(p.join(presetPackageRoot, 'lib', '${preset.name}.yaml'));
  File variantFileOf(Preset preset) => File(
    p.join(workspaceRoot(), 'development_variants', '${preset.name}.yaml'),
  );
  String variantAddressOf(Preset preset) =>
      '../development_variants/${preset.name}.yaml';

  /// Every file an `include:` of a project of these tests can reach, by
  /// address: the three presets and their development variants.
  final files = {
    for (final preset in Preset.values) ...{
      '${preset.address}': presetFileOf(preset).readAsStringSync(),
      variantAddressOf(preset): variantFileOf(preset).readAsStringSync(),
    },
  };

  test('the presets are three, each containing the one before it: core, '
      'recommended and strict', () {
    expect(Preset.values.map((preset) => preset.name), [
      'core',
      'recommended',
      'strict',
    ]);
    expect(Preset.package, 'assay_lints');
    expect(readPubspec(presetPackageRoot)['name'], Preset.package);
  });

  for (final preset in Preset.values) {
    final name = preset.name;
    final presetFile = presetFileOf(preset);

    group('the $name preset', () {
      final content = _read(presetFile);

      test('is the file a project includes as '
          'package:assay_lints/$name.yaml', () {
        expect(preset.address, Uri.parse('package:assay_lints/$name.yaml'));
        expect(presetFile.existsSync(), isTrue);
      });

      test('is not in the assay package: a project does not depend on the '
          'package of the rules and the plugin', () {
        expect(
          File(p.join(assayRoot, 'lib', '$name.yaml')).existsSync(),
          isFalse,
        );
      });

      test('is complete in itself: it includes no other file, and carries '
          'its own plugins.assay entry with the plugin version and its rule '
          'map', () {
        expect(content, isNot(contains('include')));
        expect(_at(content, ['plugins']), hasLength(1));
        expect(
          _mapAt(content, ['plugins', 'assay']).keys,
          unorderedEquals(['version', 'diagnostics']),
        );
      });

      test('pins the plugin to exactly the version of the assay_lints '
          'package it ships in, which is the version of the assay package: '
          'the preset and the plugin it names cannot differ', () {
        final version = readPubspec(presetPackageRoot)['version'];

        expect(version, isA<String>());
        expect(_at(content, ['plugins', 'assay', 'version']), version);
        expect(readPubspec(assayRoot)['version'], version);
        expect(_at(content, ['plugins', 'assay']), isNot(contains('path')));
      });

      test('switches on exactly the rules of the rule registry whose lowest '
          'preset is $name or one before it, in the '
          'order of the registry', () {
        final ruleMap = _at(content, ['plugins', 'assay', 'diagnostics']);

        expect(rulesOf(preset), isNotEmpty);
        expect(ruleMap, {for (final rule in rulesOf(preset)) rule: true});
        expect(
          _mapAt(content, ['plugins', 'assay', 'diagnostics']).keys,
          rulesOf(preset),
        );
      });

      test('switches on ${_sdkLintCounts[preset]} SDK lints, each named one '
          'by one, and switches document_ignores off explicitly', () {
        final lints = _sdkLintsOf(content);

        expect(lints['document_ignores'], isFalse);
        expect(
          lints.entries.where((lint) => lint.value != true).map((l) => l.key),
          ['document_ignores'],
        );
        expect(_switchedOn(content), hasLength(_sdkLintCounts[preset] ?? -1));
      });

      test('names none of the six SDK lints that no preset switches on', () {
        expect(_switchedOn(content).intersection(_sdkLintsInNoPreset), isEmpty);
      });

      test('sets no formatter option and no excluded path, and holds no key '
          'beyond the plugin, the analyzer, the SDK lints and assay', () {
        expect(
          content.keys.toSet().difference({
            'plugins',
            'analyzer',
            'linter',
            'assay',
          }),
          isEmpty,
        );
        expect(_at(content, ['linter']), hasLength(1));
        expect(
          _at(content, ['analyzer']) ?? const {},
          isNot(contains('exclude')),
        );
        expect(_at(content, ['assay']) ?? const {}, isNot(contains('exclude')));
      });

      test('is read as the adopted preset $name, with its rules on and no '
          'configuration error', () {
        final configuration = _readProject(
          'include: ${preset.address}\n',
          files: files,
        );

        expect(configuration.errors, isEmpty);
        expect(configuration.preset?.preset, preset);
        expect(configuration.preset?.isDevelopmentVariant, isFalse);
        expect(configuration.ruleMapFile, preset.address);
        expect(configuration.presetFiles, {preset.address});
        expect(configuration.rulesOn.map((rule) => rule.name), rulesOf(preset));
        expect(configuration.rulesOff, isEmpty);
        // The configuration reader holds an SDK lint by its name in lower
        // case.
        expect(
          {
            for (final MapEntry(key: lint, value: isOn)
                in configuration.sdkLints.entries)
              if (isOn.value) lint,
          },
          {for (final lint in _switchedOn(content)) lint.toLowerCase()},
        );
      });
    });

    group('the development variant of the $name preset', () {
      final variantFile = variantFileOf(preset);
      final content = _read(presetFile);
      final variant = _read(variantFile);

      // The comparison is the configuration reader's own: it takes a file as
      // the development variant of a preset exactly when this holds.
      test('equals the preset apart from the source of the plugin', () {
        expect(withoutPluginSource(variant), withoutPluginSource(content));
        expect(
          sameContent(
            withoutPluginSource(variant),
            withoutPluginSource(content),
          ),
          isTrue,
        );
        expect(sameContent(variant, content), isFalse);
      });

      test('loads the plugin by path, from the assay package of this '
          'repository, and by nothing else', () {
        final path = _at(variant, ['plugins', 'assay', 'path']);

        expect(path, isA<String>());
        expect(
          p.normalize(
            p.join(variantFile.parent.path, path is String ? path : ''),
          ),
          p.normalize(assayRoot),
        );
        expect(
          _mapAt(variant, ['plugins', 'assay']).keys,
          unorderedEquals(['path', 'diagnostics']),
        );
      });

      test('keeps the file name of the preset, by which the configuration '
          'reader knows it', () {
        expect(p.basename(variantFile.path), p.basename(presetFile.path));
      });

      test('is in no package of the workspace, so no package publishes '
          'it', () {
        expect(
          packages.keys,
          containsAll(['assay', 'assay_cli', 'assay_lints']),
        );
        for (final root in packages.values) {
          expect(p.isWithin(root, variantFile.path), isFalse, reason: root);
        }
        // The workspace itself, which the variant is in, is published
        // nowhere.
        expect(readPubspec(workspaceRoot())['publish_to'], 'none');
      });

      test('is read as the adopted preset $name in its development variant, '
          'with the same rules on and no configuration error', () {
        final configuration = _readProject(
          'include: ${variantAddressOf(preset)}\n',
          files: files,
        );

        expect(configuration.errors, isEmpty);
        expect(configuration.preset?.preset, preset);
        expect(configuration.preset?.isDevelopmentVariant, isTrue);
        expect(configuration.ruleMapFile, Uri.parse(variantAddressOf(preset)));
        expect(configuration.rulesOn.map((rule) => rule.name), rulesOf(preset));
      });

      test("is not replaced by a plugins.assay entry in the project's own "
          'file: that entry stays a configuration error', () {
        for (final address in ['${preset.address}', variantAddressOf(preset)]) {
          final configuration = _readProject('''
include: $address
plugins:
  assay:
    path: ../packages/assay
    diagnostics:
      avoid_dynamic: true
''', files: files);

          expect(
            configuration.errors.map((error) => (error.kind, error.key)),
            [
              (
                ConfigurationErrorKind.pluginEntryOutsidePreset,
                'plugins.assay',
              ),
            ],
            reason: address,
          );
          expect(
            configuration.rulesOn.map((rule) => rule.name),
            rulesOf(preset),
            reason: address,
          );
        }
      });

      test('is no preset any more with one rule switched off in it, or with '
          'one SDK lint more: its entry is then a configuration error', () {
        final text = variantFile.readAsStringSync();
        const ruleOn = 'avoid_dynamic: true';
        const lintOff = 'document_ignores: false';
        expect(text, contains(ruleOn));
        expect(text, contains(lintOff));

        for (final changed in [
          text.replaceFirst(ruleOn, 'avoid_dynamic: false'),
          text.replaceFirst(
            lintOff,
            '$lintOff\n    always_specify_types: true',
          ),
        ]) {
          final configuration = _readProject(
            'include: ${variantAddressOf(preset)}\n',
            files: {...files, variantAddressOf(preset): changed},
          );

          expect(
            configuration.errors.map((error) => (error.kind, '${error.file}')),
            [
              (
                ConfigurationErrorKind.pluginEntryOutsidePreset,
                variantAddressOf(preset),
              ),
            ],
          );
          expect(configuration.preset, isNull);
          expect(configuration.rulesOn, isEmpty);
        }
      });
    });
  }

  group('the core preset', () {
    final content = _read(presetFileOf(Preset.core));

    test('holds the rule map and the switch of document_ignores and nothing '
        'else: no SDK lint, no severity, no language mode, no rule '
        'parameter', () {
      expect(content.keys, unorderedEquals(['plugins', 'linter']));
      expect(_at(content, ['linter', 'rules']), {'document_ignores': false});
    });
  });

  for (final preset in [Preset.recommended, Preset.strict]) {
    final name = preset.name;
    final limits = _limits[preset] ?? const {};

    group('the $name preset', () {
      final content = _read(presetFileOf(preset));

      test('raises six SDK lints to a warning, which makes them blocking, '
          'switches each of them on, and changes no other severity', () {
        expect(_at(content, ['analyzer', 'errors']), {
          for (final lint in _blockingSdkLints) lint: 'warning',
        });
        expect(_switchedOn(content), containsAll(_blockingSdkLints));
      });

      test('gives each limit rule it holds its limit', () {
        expect(limits.keys, [
          for (final rule in rulesOf(preset))
            if (_isLimitRule(rule)) rule,
        ]);
        for (final MapEntry(key: rule, value: max) in limits.entries) {
          expect(
            _mapAt(content, ['assay', 'rules', rule])['max'],
            max,
            reason: rule,
          );
        }
      });

      test('leaves the two length rules, of a function and of a file, and '
          'avoid_late, no_magic_number and nullable_to_string silent in the '
          'test directories of a package, by the same path globs', () {
        expect(_silentInTests, hasLength(5));
        for (final rule in _silentInTests) {
          expect(
            _mapAt(content, ['assay', 'rules', rule])['exclude'],
            _testDirectories,
            reason: rule,
          );
        }
      });

      test('sets no other rule parameter, so that every other one keeps the '
          "rule's default, and nothing else under the assay: key", () {
        expect(_at(content, ['assay']), hasLength(1));
        expect(
          _mapAt(content, ['assay', 'rules']).keys,
          unorderedEquals({...limits.keys, ..._silentInTests}),
        );
        for (final rule in {...limits.keys, ..._silentInTests}) {
          expect(
            _mapAt(content, ['assay', 'rules', rule]).keys,
            unorderedEquals([
              if (limits.containsKey(rule)) 'max',
              if (_silentInTests.contains(rule)) 'exclude',
            ]),
            reason: rule,
          );
        }
      });

      // What the configuration reader makes of the real preset file: the
      // values of the preset are rule parameters like a project's own.
      test('is read with the limits as rule parameters that the preset file '
          'sets, and with every other rule parameter at its default', () {
        final configuration = _readProject(
          'include: ${preset.address}\n',
          files: files,
        );
        final setByThePreset = {
          for (final rule in limits.keys) (rule, 'max'),
          for (final rule in _silentInTests) (rule, 'exclude'),
        };

        expect(configuration.errors, isEmpty);
        for (final MapEntry(key: rule, value: max) in limits.entries) {
          final limit = configuration.rule(rule)?.parameterValues['max'];

          expect(limit?.value, Limit(max), reason: rule);
          expect(limit?.file, preset.address, reason: rule);
          expect(
            configuration
                .rule(rule)
                ?.parameters
                .valueOf(
                  const LimitRuleParameter(name: 'max', description: ''),
                ),
            Limit(max),
            reason: rule,
          );
        }
        for (final rule in _silentInTests) {
          final exclude = configuration.rule(rule)?.parameterValues['exclude'];

          expect(exclude?.value, _testDirectories, reason: rule);
          expect(exclude?.file, preset.address, reason: rule);
        }
        for (final rule in configuration.rules) {
          for (final MapEntry(key: parameter, :value)
              in rule.parameterValues.entries) {
            if (setByThePreset.contains((rule.name, parameter))) continue;
            expect(value.isDefault, isTrue, reason: '${rule.name}.$parameter');
          }
        }
      });

      test('is read with the limit of the project where the project gives '
          'one of its own, which leaves the test directories of that rule '
          'in place, and with the exclude of the project in place of the '
          'test directories', () {
        final configuration = _readProject('''
include: ${preset.address}
assay:
  rules:
    max_parameters: {max: 9}
    max_function_length: {max: 25}
    avoid_late:
      exclude: [lib/models/**]
''', files: files);
        final length = configuration.rule('max_function_length');
        final fileLength = configuration.rule('max_file_length');
        final limit = configuration
            .rule('max_parameters')
            ?.parameterValues['max'];
        final exclude = configuration
            .rule('avoid_late')
            ?.parameterValues['exclude'];

        expect(configuration.errors, isEmpty);
        expect(limit?.value, const Limit(9));
        expect(limit?.file, Uri.parse('analysis_options.yaml'));
        expect(exclude?.value, ['lib/models/**']);
        expect(length?.parameterValues['max']?.value, const Limit(25));
        expect(length?.parameterValues['exclude']?.value, _testDirectories);
        expect(length?.parameterValues['exclude']?.file, preset.address);
        expect(fileLength?.parameterValues['exclude']?.value, _testDirectories);
        expect(
          fileLength?.parameterValues['max']?.value,
          Limit(limits['max_file_length'] ?? -1),
        );
      });

      test('is silent for those rules in a test directory at the project '
          'root, and nowhere else', () {
        final configuration = _readProject(
          'include: ${preset.address}\n',
          files: files,
        );
        final exclusions = Exclusions(
          configuration,
          pathOf: (address) => address == configuration.optionsFile
              ? p.posix.join('/project', 'analysis_options.yaml')
              : null,
          pathContext: p.posix,
        );

        for (final rule in _silentInTests) {
          for (final path in const [
            '/project/test/a_test.dart',
            '/project/test/unit/deep/b_test.dart',
            '/project/integration_test/app_test.dart',
            '/project/test_driver/app.dart',
          ]) {
            expect(
              exclusions.excludesFileFor(rule, path),
              isTrue,
              reason: path,
            );
          }
          for (final path in const [
            '/project/lib/a.dart',
            '/project/lib/test/a.dart',
            '/project/bin/test.dart',
            '/project/tool/test_data.dart',
          ]) {
            expect(
              exclusions.excludesFileFor(rule, path),
              isFalse,
              reason: path,
            );
          }
        }
        expect(
          exclusions.excludesFileFor(
            'avoid_dynamic',
            '/project/test/a_test.dart',
          ),
          isFalse,
        );
        expect(exclusions.excludesFile('/project/test/a_test.dart'), isFalse);
      });
    });
  }

  group('the strict preset', () {
    final strict = _read(presetFileOf(Preset.strict));
    final recommended = _read(presetFileOf(Preset.recommended));

    test('switches on the three strict language modes, and the recommended '
        'preset none', () {
      expect(_at(strict, ['analyzer', 'language']), {
        'strict-casts': true,
        'strict-inference': true,
        'strict-raw-types': true,
      });
      expect(_mapAt(strict, ['analyzer']), hasLength(2));
      expect(_mapAt(recommended, ['analyzer']).keys, ['errors']);
    });

    test('switches on every SDK lint the recommended preset switches on, '
        'and 90 more', () {
      expect(_switchedOn(strict), containsAll(_switchedOn(recommended)));
      expect(
        _switchedOn(strict).difference(_switchedOn(recommended)),
        hasLength(90),
      );
    });

    test('names neither of the two SDK lints about adjacent strings that, '
        'beside two lints it switches on, would leave no way to write a long '
        'text in a list: they are not switched on and not switched off', () {
      const closingTheOtherWays = {
        'prefer_adjacent_string_concatenation',
        'unnecessary_parenthesis',
      };

      expect(_switchedOn(strict), containsAll(closingTheOtherWays));
      for (final preset in Preset.values) {
        expect(
          _sdkLintsOf(_read(presetFileOf(preset))).keys,
          isNot(
            anyOf(
              contains('no_adjacent_strings_in_list'),
              contains('missing_whitespace_between_adjacent_strings'),
            ),
          ),
          reason: preset.name,
        );
      }
    });

    test('gives no limit rule a looser limit than the recommended preset, '
        'and a limit to max_cognitive_complexity, which waits in strict, '
        'there alone', () {
      final loose = _limits[Preset.recommended] ?? const {};
      final tight = _limits[Preset.strict] ?? const {};

      expect(tight.keys.toSet().difference(loose.keys.toSet()), {
        'max_cognitive_complexity',
      });
      expect(loose.keys.toSet().difference(tight.keys.toSet()), isEmpty);
      for (final rule in loose.keys) {
        expect(tight[rule], lessThan(loose[rule] ?? 0), reason: rule);
      }
    });
  });

  group('the names in the presets', () {
    final sdkLints = {
      for (final preset in Preset.values)
        ..._sdkLintsOf(_read(presetFileOf(preset))).keys,
    };

    test('never mean two things: no rule of assay has the name of an SDK '
        'lint that a preset names', () {
      expect(sdkLints, hasLength(200));
      expect(sdkLints.intersection(allRules.toSet()), isEmpty);
    });

    // A suppression names a rule of assay by its name alone as well, the way
    // it names an SDK lint, and both hosts take that name for the rule of
    // assay. So no such name may be one the SDK knows. The SDK that runs
    // the test answers: the standard analysis command, in a project that
    // loads no plugin, names each code under `analyzer.errors` that is
    // neither an SDK lint nor an analyzer diagnostic. It starts an analysis
    // server, which the release checks leave to the leg.
    test('never mean two things: no rule of assay has the name of an SDK '
        'lint or of an analyzer diagnostic that this SDK knows', () async {
      const known = ['avoid_print', 'unused_import'];
      final unknown = await _codesTheSdkDoesNotKnow([...known, ...allRules]);

      expect(unknown, allRules.toSet());
    }, tags: 'analysis_server');

    test('keep the spelling the Dart SDK gives them: three of them have a '
        'capital letter', () {
      expect(
        sdkLints.where((lint) => lint != lint.toLowerCase()),
        unorderedEquals([
          'prefer_for_elements_to_map_fromIterable',
          'prefer_iterable_whereType',
          'no_runtimeType_toString',
        ]),
      );
    });
  });

  group('the ladder of the presets, in a project that moves up by changing '
      'one word of its include: line,', () {
    Configuration adopting(Preset preset, [String own = '']) => _readProject(
      'include: package:assay_lints/core.yaml\n$own'.replaceFirst(
        'core',
        preset.name,
      ),
      files: files,
    );

    test('has the rules on whose lowest preset it is or comes after: 11 '
        'under core, 115 under recommended and all 155 under strict', () {
      expect(adopting(Preset.core).rulesOn, hasLength(11));
      expect(adopting(Preset.recommended).rulesOn, hasLength(115));
      expect(adopting(Preset.strict).rulesOn, hasLength(155));
      for (final preset in Preset.values) {
        expect(adopting(preset).errors, isEmpty, reason: preset.name);
      }
    });

    test('cannot switch an advisory rule on under core: `enabled: true` is '
        'a configuration error that names recommended, in the map form and '
        'in the short form, and one word later it is no error', () {
      for (final entry in const ['{enabled: true}', 'true']) {
        final own = 'assay:\n  rules:\n    avoid_late: $entry\n';
        final underCore = adopting(Preset.core, own);

        expect(underCore.errors.map((error) => (error.kind, error.key)), [
          (
            ConfigurationErrorKind.ruleNotInPreset,
            'assay.rules.avoid_late.enabled',
          ),
        ], reason: entry);
        expect(
          underCore.errors.single.message,
          'The adopted preset `core` does not contain the rule '
          '`avoid_late`, so `enabled: true` cannot switch it on. The '
          'preset `recommended` contains it.',
        );
        expect(underCore.rule('avoid_late')?.isOn, isFalse);
        expect(underCore.rulesOn, hasLength(11));

        final underRecommended = adopting(Preset.recommended, own);
        expect(underRecommended.errors, isEmpty, reason: entry);
        expect(underRecommended.rule('avoid_late')?.isOn, isTrue);
      }
    });

    test('cannot switch on under core a blocking rule whose lowest preset '
        'is recommended: `enabled: true` is a configuration error that names '
        'recommended', () {
      const own = 'assay:\n  rules:\n    identical_operands: true\n';
      final underCore = adopting(Preset.core, own);

      expect(underCore.errors.map((error) => error.kind), [
        ConfigurationErrorKind.ruleNotInPreset,
      ]);
      expect(
        underCore.errors.single.message,
        endsWith('The preset `recommended` contains it.'),
      );
      expect(underCore.rule('identical_operands')?.isOn, isFalse);
      expect(adopting(Preset.recommended, own).errors, isEmpty);
    });

    test('cannot switch on under recommended an advisory rule whose lowest '
        'preset is strict: `enabled: true` is a configuration error that '
        'names strict, and one word later it is no error', () {
      const own = 'assay:\n  rules:\n    no_magic_number: true\n';
      final underRecommended = adopting(Preset.recommended, own);

      expect(underRecommended.errors.map((error) => error.kind), [
        ConfigurationErrorKind.ruleNotInPreset,
      ]);
      expect(
        underRecommended.errors.single.message,
        endsWith('The preset `strict` contains it.'),
      );
      expect(underRecommended.rule('no_magic_number')?.isOn, isFalse);
      expect(underRecommended.rulesOn, hasLength(115));

      final underStrict = adopting(Preset.strict, own);
      expect(underStrict.errors, isEmpty);
      expect(underStrict.rule('no_magic_number')?.isOn, isTrue);
    });

    test('takes a limit under core as written and judges nothing with it: '
        'the rule is not in the rule map', () {
      final configuration = adopting(
        Preset.core,
        'assay:\n  rules:\n    max_parameters: {max: 3}\n',
      );

      expect(configuration.errors, isEmpty);
      expect(
        configuration.rule('max_parameters')?.state.value,
        RuleState.notSwitchedOn,
      );
    });
  });

  group('the versions of assay', () {
    // The three packages of assay that are published: the presets, the
    // rules with the plugin, and the command-line program.
    final versions = {
      for (final package in const ['assay_lints', 'assay', 'assay_cli'])
        package: readPubspec(packages[package] ?? '')['version'],
    };

    test('are one: the three packages have the same version number', () {
      expect(versions.values.first, isA<String>());
      expect(versions.values.toSet(), hasLength(1), reason: '$versions');
    });

    test('are the one every preset file pins the plugin to', () {
      final presets = Directory(p.join(presetPackageRoot, 'lib'))
          .listSync()
          .whereType<File>()
          .where((file) => p.extension(file.path) == '.yaml')
          .toList();
      expect(presets, hasLength(Preset.values.length));

      for (final preset in presets) {
        expect(
          _at(_read(preset), ['plugins', 'assay', 'version']),
          versions['assay'],
          reason: preset.path,
        );
      }
    });

    test('are the one the command-line program asks for the rules in, '
        'exactly', () {
      final dependencies = pubspecSection(
        readPubspec(packages['assay_cli'] ?? ''),
        'dependencies',
      );

      expect(dependencies['assay'], versions['assay']);
      expect(dependencies, isNot(contains('assay_lints')));
    });
  });
}

/// The options file [file] as plain maps, lists and scalars.
Map<String, Object?> _read(File file) =>
    jsonDecode(jsonEncode(loadYaml(file.readAsStringSync())))
        as Map<String, Object?>;

/// What [options] holds at [keys], one key below the other.
Object? _at(Map<String, Object?> options, List<String> keys) {
  Object? value = options;
  for (final key in keys) {
    value = value is Map<String, Object?> ? value[key] : null;
  }
  return value;
}

/// The map that [options] holds at [keys], one key below the other.
Map<String, Object?> _mapAt(Map<String, Object?> options, List<String> keys) =>
    switch (_at(options, keys)) {
      final Map<String, Object?> map => map,
      final other => fail('`${keys.join('.')}` holds no map: $other'),
    };

/// Every SDK lint that [options] names under `linter.rules`, with what is
/// written for it. A preset names its SDK lints in a map, one by one.
Map<String, Object?> _sdkLintsOf(Map<String, Object?> options) =>
    _mapAt(options, ['linter', 'rules']);

/// The SDK lints that [options] switches on.
Set<String> _switchedOn(Map<String, Object?> options) => {
  for (final MapEntry(key: lint, value: isOn) in _sdkLintsOf(options).entries)
    if (isOn == true) lint,
};

/// The members of [codes] that the standard analysis command of the SDK
/// that runs the test does not know as an SDK lint or an analyzer
/// diagnostic, asked in a project of its own in a temporary directory that
/// loads no plugin.
Future<Set<String>> _codesTheSdkDoesNotKnow(List<String> codes) async {
  final project = await Directory.systemTemp.createTemp('assay_names_');
  try {
    File(
      p.join(project.path, 'pubspec.yaml'),
    ).writeAsStringSync('name: names\nenvironment:\n  sdk: ^3.11.0\n');
    File(p.join(project.path, 'analysis_options.yaml')).writeAsStringSync(
      'analyzer:\n  errors:\n${[for (final code in codes) '    $code: ignore\n'].join()}',
    );
    final run = await Process.run(Platform.resolvedExecutable, [
      'analyze',
      '--format=json',
    ], workingDirectory: project.path);
    final report = LineSplitter.split(
      '${run.stdout}',
    ).firstWhere((line) => line.startsWith('{'), orElse: () => '');
    if (report.isEmpty) fail('No report:\n${run.stdout}\n${run.stderr}');
    final unknown = RegExp("^'(.*)' isn't a recognized diagnostic code");
    return {
      if (jsonDecode(report) case {'diagnostics': final List<Object?> found})
        for (final diagnostic in found)
          if (diagnostic case {
            'code': 'unrecognized_error_code',
            'problemMessage': final String message,
          })
            ?unknown.firstMatch(message)?.group(1),
    };
  } finally {
    await project.delete(recursive: true);
  }
}

/// Reads [text] as the root options file of a project, in memory. [files]
/// holds the text of every file an `include:` can reach, by address.
Configuration _readProject(String text, {required Map<String, String> files}) =>
    readConfiguration(
      optionsFile: Uri.parse('analysis_options.yaml'),
      text: text,
      readIncluded: (address) => files['$address'],
      rules: ruleRegistry,
    );
