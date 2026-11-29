import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  group('the rule map', () {
    test('says which rules are on, from the plugins.assay entry of the '
        'adopted preset', () {
      final configuration = _read(
        'include: package:assay_lints/recommended.yaml',
        files: {
          'package:assay_lints/recommended.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: true
      avoid_late: true
''',
        },
      );

      expect(configuration.errors, isEmpty);
      expect(configuration.preset?.preset, Preset.recommended);
      expect(
        configuration.ruleMapFile,
        Uri.parse('package:assay_lints/recommended.yaml'),
      );
      expect(_namesOf(configuration.rulesOn), ['avoid_dynamic', 'avoid_late']);
      expect(
        configuration.rule('avoid_non_null_assertion')?.state.value,
        RuleState.notSwitchedOn,
      );
    });

    test('is read as the analyzer reads it: a list switches every name on, '
        'a severity switches a rule on, false and disable do not', () {
      final asList = _read(
        'include: package:assay_lints/recommended.yaml',
        files: {
          'package:assay_lints/recommended.yaml': '''
plugins:
  assay:
    path: ../assay
    diagnostics:
      - avoid_dynamic
      - avoid_late
''',
        },
      );
      final asMap = _read(
        'include: package:assay_lints/recommended.yaml',
        files: {
          'package:assay_lints/recommended.yaml': '''
plugins:
  assay:
    version: ^1.0.0
    diagnostics:
      avoid_dynamic: warning
      avoid_non_null_assertion: false
      no_placeholder_implementation: disable
      avoid_late: true
''',
        },
      );

      expect(_namesOf(asList.rulesOn), ['avoid_dynamic', 'avoid_late']);
      expect(_namesOf(asMap.rulesOn), ['avoid_dynamic', 'avoid_late']);
      expect(asMap.rulesOff, isEmpty);
    });

    test('is the entry of the preset nearest the project, which replaces '
        'the one of a preset included before it whole', () {
      final configuration = _read(
        'include: [package:assay_lints/core.yaml, '
        'package:assay_lints/recommended.yaml]',
        files: {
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
      avoid_late: true
''',
        },
      );

      expect(configuration.errors, isEmpty);
      expect(configuration.preset?.preset, Preset.recommended);
      expect(
        configuration.ruleMapFile,
        Uri.parse('package:assay_lints/recommended.yaml'),
      );
      expect(_namesOf(configuration.rulesOn), ['avoid_late']);
      expect(
        configuration.rule('avoid_dynamic')?.state.value,
        RuleState.notSwitchedOn,
      );
    });

    test('is not replaced by an entry that names no plugin source, which '
        'the analyzer does not take as an entry', () {
      final configuration = _read(
        'include: [package:assay_lints/core.yaml, '
        'package:assay_lints/recommended.yaml]',
        files: {
          'package:assay_lints/core.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: true
''',
          'package:assay_lints/recommended.yaml': '''
plugins:
  assay:
    diagnostics:
      avoid_late: true
''',
        },
      );

      expect(
        configuration.ruleMapFile,
        Uri.parse('package:assay_lints/core.yaml'),
      );
      expect(_namesOf(configuration.rulesOn), ['avoid_dynamic']);
    });
  });

  group('an include: chain', () {
    test('is followed to a package: address', () {
      final asked = <String>[];
      final configuration = _read(
        'include: package:assay_lints/core.yaml',
        files: {'package:assay_lints/core.yaml': _core},
        asked: asked,
      );

      expect(configuration.errors, isEmpty);
      expect(asked, ['package:assay_lints/core.yaml']);
      expect(
        configuration.ruleMapFile,
        Uri.parse('package:assay_lints/core.yaml'),
      );
      expect(_namesOf(configuration.rulesOn), [
        'avoid_dynamic',
        'avoid_non_null_assertion',
        'no_placeholder_implementation',
      ]);
    });

    test('is followed three files deep, each address relative to the file '
        'that includes it', () {
      final asked = <String>[];
      final configuration = _read(
        'include: config/team.yaml',
        files: {
          'config/team.yaml': 'include: shared/base.yaml',
          'config/shared/base.yaml': 'include: package:assay_lints/core.yaml',
          'package:assay_lints/core.yaml': _core,
        },
        asked: asked,
      );

      expect(configuration.errors, isEmpty);
      expect(asked, [
        'config/team.yaml',
        'config/shared/base.yaml',
        'package:assay_lints/core.yaml',
      ]);
      expect(configuration.preset?.preset, Preset.core);
      expect(configuration.rulesOn, hasLength(3));
    });

    test('resolves a relative address inside a package against the '
        'package: address that includes it', () {
      final asked = <String>[];
      _read(
        'include: package:team_options/all.yaml',
        files: {
          'package:team_options/all.yaml': 'include: parts/rules.yaml',
          'package:team_options/parts/rules.yaml': _core,
        },
        asked: asked,
      );

      expect(asked, [
        'package:team_options/all.yaml',
        'package:team_options/parts/rules.yaml',
      ]);
    });

    test('that reaches one file by two ways reports what that file has '
        'once', () {
      final configuration = _read(
        'include: [first.yaml, second.yaml]',
        files: {
          'first.yaml': 'include: package:assay_lints/core.yaml',
          'second.yaml': 'include: package:assay_lints/core.yaml',
          'package:assay_lints/core.yaml':
              '''
$_core
analyzer:
  exclude: ["build/**"]
assay:
  rules:
    avoid_dynamic: {allow_maps: true}
''',
        },
      );

      expect(configuration.errors.map((error) => error.key), [
        'assay.rules.avoid_dynamic.allow_maps',
      ]);
      expect(configuration.analyzerExclude, hasLength(1));
    });

    test('that reaches one file by two ways applies it once, where it is '
        'reached first, as the analyzer does: what a file after it sets '
        'over it stays, also where a later file includes it again', () {
      const base = '''
include: package:assay_lints/core.yaml
linter:
  rules:
    avoid_print: true
assay:
  rules:
    avoid_dynamic: {allow_json_maps: true}
''';
      const over = '''
include: base.yaml
linter:
  rules:
    avoid_print: false
assay:
  rules:
    avoid_dynamic: {allow_json_maps: false}
''';
      final asked = <String>[];
      final configuration = _read(
        'include: [over.yaml, beside.yaml, base.yaml]',
        files: {
          'base.yaml': base,
          'over.yaml': over,
          'beside.yaml': 'include: base.yaml',
          'package:assay_lints/core.yaml': _core,
        },
        asked: asked,
      );

      expect(configuration.errors, isEmpty);
      expect(configuration.sdkLints['avoid_print']?.value, isFalse);
      expect(
        configuration
            .rule('avoid_dynamic')
            ?.parameterValues['allow_json_maps']
            ?.value,
        isFalse,
      );
      expect(asked, [
        'over.yaml',
        'base.yaml',
        'package:assay_lints/core.yaml',
        'beside.yaml',
      ]);
    });

    test('whose files each include the next one twice is read in a time '
        'that grows with the number of files, each asked for once', () {
      const depth = 40;
      final asked = <String>[];
      final configuration = _read(
        'include: [f0.yaml, f0.yaml]',
        files: {
          for (var i = 0; i < depth; i++)
            'f$i.yaml': 'include: [f${i + 1}.yaml, f${i + 1}.yaml]',
          'f$depth.yaml': 'include: package:assay_lints/core.yaml',
          'package:assay_lints/core.yaml': _core,
        },
        asked: asked,
      );

      expect(configuration.errors, isEmpty);
      expect(configuration.preset?.preset, Preset.core);
      expect(asked, hasLength(depth + 2));
    });

    test('names a file that cannot be read as an error in every file that '
        'includes it', () {
      final configuration = _read(
        'include: [package:assay_lints/core.yaml, first.yaml, second.yaml]',
        files: {
          'first.yaml': 'include: missing.yaml',
          'second.yaml': 'include: missing.yaml',
          'package:assay_lints/core.yaml': _core,
        },
      );

      expect(configuration.errors.map((error) => '${error.file}'), [
        'first.yaml',
        'second.yaml',
      ]);
    });

    test('with an address that is no address is a configuration error and '
        'does not stop the read', () {
      final configuration = _read(
        'include: ["::", package:assay_lints/core.yaml]',
        files: {'package:assay_lints/core.yaml': _core},
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.invalidInclude);
      expect(error.file, _root);
      expect(error.key, 'include');
      expect(configuration.rulesOn, hasLength(3));
    });

    test('asks for no file that no include: names, so a nested options '
        'file is not read', () {
      final asked = <String>[];
      final configuration = _read(
        'include: package:assay_lints/core.yaml',
        files: {
          'package:assay_lints/core.yaml': _core,
          'lib/analysis_options.yaml': '''
assay:
  rules:
    avoid_dynamic: {enabled: false}
''',
        },
        asked: asked,
      );

      expect(asked, ['package:assay_lints/core.yaml']);
      expect(configuration.rule('avoid_dynamic')?.state.value, RuleState.on);
    });
  });

  group('the adopted preset', () {
    test('is named for each of the three presets the assay_lints package '
        'ships', () {
      for (final preset in Preset.values) {
        final address = 'package:assay_lints/${preset.name}.yaml';
        final configuration = _read(
          'include: $address',
          files: {address: _core},
        );

        expect(configuration.errors, isEmpty);
        expect(configuration.preset?.preset, preset);
        expect(configuration.preset?.name, preset.name);
        expect(configuration.preset?.file, Uri.parse(address));
        expect(configuration.preset?.isDevelopmentVariant, isFalse);
      }
    });

    test('is named and marked as the development variant when a file of '
        "the preset's name, identical to the preset apart from the source "
        'of the plugin, is included by path', () {
      final asked = <String>[];
      final configuration = _read(
        'include: ../../presets/strict.yaml',
        files: {
          'package:assay_lints/strict.yaml': _core,
          '../../presets/strict.yaml': _coreByPath,
        },
        asked: asked,
      );

      // The reader asks for the preset the package ships, to compare.
      expect(asked, [
        '../../presets/strict.yaml',
        'package:assay_lints/strict.yaml',
      ]);

      expect(configuration.errors, isEmpty);
      expect(configuration.preset?.preset, Preset.strict);
      expect(
        configuration.preset?.file,
        Uri.parse('../../presets/strict.yaml'),
      );
      expect(configuration.preset?.isDevelopmentVariant, isTrue);
    });

    test('is none for a file of another name with the content of a '
        'preset: its entry is a configuration error', () {
      final configuration = _read(
        'include: team.yaml',
        files: {'package:assay_lints/core.yaml': _core, 'team.yaml': _core},
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.pluginEntryOutsidePreset);
      expect(error.file, Uri.parse('team.yaml'));
      expect(configuration.preset, isNull);
      expect(configuration.ruleMapFile, isNull);
      expect(configuration.rulesOn, isEmpty);
    });
  });

  group("a file of a preset's name that is included by path", () {
    test('is the development variant whatever its plugin source is: a '
        'path, a version, or none at all beside the rule map', () {
      for (final variant in [
        _coreByPath,
        _core,
        _core.replaceFirst('version: 0.1.0', 'path: /somewhere/else'),
      ]) {
        final configuration = _read(
          'include: config/core.yaml',
          files: {
            'package:assay_lints/core.yaml': _core,
            'config/core.yaml': variant,
          },
        );

        expect(configuration.errors, isEmpty, reason: variant);
        expect(configuration.preset?.isDevelopmentVariant, isTrue);
        expect(configuration.rulesOn, hasLength(3));
      }
    });

    test('is no preset when its content differs from the preset in more '
        'than the source of the plugin: a rule switched off, a rule '
        'missing, a key more, a rule parameter set', () {
      for (final handWritten in [
        _coreByPath.replaceFirst('avoid_dynamic: true', 'avoid_dynamic: false'),
        _coreByPath.replaceFirst('      avoid_dynamic: true\n', ''),
        '${_coreByPath}analyzer:\n  exclude: ["lib/**"]\n',
        '${_coreByPath}assay:\n  rules:\n    avoid_dynamic: {exclude: ["**"]}\n',
        'plugins:\n  assay:\n    path: ../assay\n',
      ]) {
        final alone = _read(
          'include: config/core.yaml',
          files: {
            'package:assay_lints/core.yaml': _core,
            'config/core.yaml': handWritten,
          },
        );
        final overThePreset = _read(
          'include: [package:assay_lints/core.yaml, config/core.yaml]',
          files: {
            'package:assay_lints/core.yaml': _core,
            'config/core.yaml': handWritten,
          },
        );

        for (final configuration in [alone, overThePreset]) {
          final error = configuration.errors.single;
          expect(
            error.kind,
            ConfigurationErrorKind.pluginEntryOutsidePreset,
            reason: handWritten,
          );
          expect(error.file, Uri.parse('config/core.yaml'));
          expect(error.key, 'plugins.assay');
          expect(
            error.message,
            startsWith(
              'This file is named like the preset `core` but differs from '
              '`package:assay_lints/core.yaml` in more than the source of the '
              'plugin, so it is not a preset',
            ),
          );
          expect(configuration.rulesOff, isEmpty);
        }
        expect(alone.preset, isNull);
        expect(alone.rulesOn, isEmpty);
        expect(overThePreset.preset?.preset, Preset.core);
        expect(overThePreset.preset?.isDevelopmentVariant, isFalse);
        expect(overThePreset.rulesOn, hasLength(3));
      }
    });

    test('is a configuration error when the preset the package ships '
        'cannot be read to compare it with, and never a preset', () {
      for (final shipped in [
        const <String, String>{},
        {'package:assay_lints/core.yaml': 'plugins: [unclosed'},
        {'package:assay_lints/core.yaml': '- a list\n'},
      ]) {
        final configuration = _read(
          'include: config/core.yaml',
          files: {...shipped, 'config/core.yaml': _coreByPath},
        );

        final error = configuration.errors.single;
        expect(error.kind, ConfigurationErrorKind.presetNotComparable);
        expect(error.file, Uri.parse('config/core.yaml'));
        expect(error.key, 'plugins.assay');
        expect(error.message, contains('`package:assay_lints/core.yaml`'));
        expect(
          error.message,
          endsWith(
            'Add `assay_lints` to the `dev_dependencies` of the project and '
            'fetch its packages.',
          ),
        );
        expect(configuration.preset, isNull);
        expect(configuration.rulesOn, isEmpty);
        expect(configuration.rulesOff, isEmpty);
      }
    });

    test('is compared with nothing, and is an included file like any '
        'other, when it has no plugins.assay entry', () {
      final asked = <String>[];
      final configuration = _read(
        'include: [package:assay_lints/core.yaml, config/core.yaml]',
        files: {
          'package:assay_lints/core.yaml': _core,
          'config/core.yaml': 'linter:\n  rules: [avoid_print]\n',
        },
        asked: asked,
      );

      expect(configuration.errors, isEmpty);
      expect(asked, ['package:assay_lints/core.yaml', 'config/core.yaml']);
      expect(configuration.preset?.isDevelopmentVariant, isFalse);
    });
  });

  group('the assay: key', () {
    test('leaves every rule parameter at its default, which comes from no '
        'file', () {
      final configuration = _read(
        'include: package:assay_lints/core.yaml',
        files: {'package:assay_lints/core.yaml': _core},
      );

      final values =
          configuration
              .rule('no_placeholder_implementation')
              ?.parameterValues ??
          const <String, ConfiguredValue<Object>>{};
      expect(values.keys, ['enabled', 'exclude', 'markers']);
      expect(values['enabled']?.value, isTrue);
      expect(values['exclude']?.value, isEmpty);
      expect(values['markers']?.value, ['TODO', 'FIXME']);
      for (final value in values.values) {
        expect(value.file, isNull);
        expect(value.isDefault, isTrue);
      }
    });

    test("takes a rule parameter from the project's file and names that "
        'file as its origin', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {allow_json_maps: false, exclude: ["lib/interop/**"]}
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      expect(configuration.errors, isEmpty);
      final values = configuration.rule('avoid_dynamic')?.parameterValues;
      expect(values?['allow_json_maps']?.value, isFalse);
      expect(values?['allow_json_maps']?.file, _root);
      expect(values?['exclude']?.value, ['lib/interop/**']);
      expect(values?['exclude']?.file, _root);
      expect(values?['enabled']?.file, isNull);
    });

    test("is merged key by key along the chain, the project's values over "
        "the preset's", () {
      const preset =
          '''
$_core
assay:
  rules:
    avoid_dynamic: {allow_json_maps: false}
    no_placeholder_implementation:
      markers: [HACK]
      exclude: ["test/**"]
''';
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  rules:
    no_placeholder_implementation: {markers: [XXX]}
''',
        files: {'package:assay_lints/core.yaml': preset},
      );
      final presetFile = Uri.parse('package:assay_lints/core.yaml');

      expect(configuration.errors, isEmpty);
      final placeholder = configuration
          .rule('no_placeholder_implementation')
          ?.parameterValues;
      expect(placeholder?['markers']?.value, ['XXX']);
      expect(placeholder?['markers']?.file, _root);
      expect(placeholder?['exclude']?.value, ['test/**']);
      expect(placeholder?['exclude']?.file, presetFile);
      final dynamic = configuration.rule('avoid_dynamic')?.parameterValues;
      expect(dynamic?['allow_json_maps']?.value, isFalse);
      expect(dynamic?['allow_json_maps']?.file, presetFile);
    });

    test('gives each rule its parameters in effect as the rule takes '
        'them', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  rules:
    no_placeholder_implementation: {markers: [XXX], exclude: ["tool/**"]}
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      final parameters = configuration
          .rule('no_placeholder_implementation')
          ?.parameters;
      expect(parameters?.valueOf(_markers), ['XXX']);
      expect(parameters?.exclude, ['tool/**']);
      expect(parameters?.enabled, isTrue);
      expect(
        configuration.rule('avoid_dynamic')?.parameters.valueOf(_allowJsonMaps),
        isTrue,
      );
    });
  });

  group('enabled', () {
    test('set to false switches off a rule the adopted preset switches '
        'on', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {enabled: false}
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      expect(configuration.errors, isEmpty);
      final rule = configuration.rule('avoid_dynamic');
      expect(rule?.isOn, isFalse);
      expect(rule?.state.value, RuleState.switchedOff);
      expect(rule?.state.file, _root);
      expect(rule?.parameters.enabled, isFalse);
      expect(_namesOf(configuration.rulesOff), ['avoid_dynamic']);
      expect(_namesOf(configuration.rulesOn), [
        'avoid_non_null_assertion',
        'no_placeholder_implementation',
      ]);
    });

    test('set to true for a rule the preset does not contain is a '
        'configuration error that names the preset which does', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_late: {enabled: true}
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.ruleNotInPreset);
      expect(error.file, _root);
      expect(error.key, 'assay.rules.avoid_late.enabled');
      expect(error.message, contains('`core`'));
      expect(error.message, contains('`recommended`'));
      expect(
        configuration.rule('avoid_late')?.state.value,
        RuleState.notSwitchedOn,
      );
    });

    test('set to true for a rule the preset contains changes nothing', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {enabled: true}
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      expect(configuration.errors, isEmpty);
      expect(configuration.rule('avoid_dynamic')?.state.value, RuleState.on);
    });

    test('set to false for a rule the preset does not contain changes '
        'nothing', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_late: {enabled: false}
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      expect(configuration.errors, isEmpty);
      expect(
        configuration.rule('avoid_late')?.state.value,
        RuleState.notSwitchedOn,
      );
      expect(configuration.rulesOff, isEmpty);
    });
  });

  group('the short form of a rule entry', () {
    Configuration readWithRules(String rules) => _read(
      '''
include: package:assay_lints/core.yaml
assay:
  rules:
$rules
''',
      files: {'package:assay_lints/core.yaml': _core},
    );

    test('`false` switches the rule off, as `{enabled: false}` does', () {
      final configuration = readWithRules('    avoid_dynamic: false');

      expect(configuration.errors, isEmpty);
      final rule = configuration.rule('avoid_dynamic');
      expect(rule?.state.value, RuleState.switchedOff);
      expect(rule?.state.file, _root);
      expect(rule?.parameters.enabled, isFalse);
      expect(_namesOf(configuration.rulesOff), ['avoid_dynamic']);
    });

    test('`true` leaves a rule of the preset on', () {
      final configuration = readWithRules('    avoid_dynamic: true');

      expect(configuration.errors, isEmpty);
      expect(configuration.rule('avoid_dynamic')?.state.value, RuleState.on);
    });

    test('`true` over an earlier `false` switches the rule on again', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: true
''',
        files: {
          'package:assay_lints/core.yaml':
              '''
$_core
assay:
  rules:
    avoid_dynamic: false
''',
        },
      );

      expect(configuration.errors, isEmpty);
      expect(configuration.rule('avoid_dynamic')?.state.value, RuleState.on);
    });

    test('a value that is neither a map nor true or false is of the wrong '
        'type', () {
      final error = readWithRules('    avoid_dynamic: 3').errors.single;

      expect(error.kind, ConfigurationErrorKind.wrongType);
      expect(error.key, 'assay.rules.avoid_dynamic');
      expect(
        error.message,
        'The value has the wrong type: expected a map, `true` or `false`.',
      );
      expect(
        readWithRules('    avoid_dynamic: 3').rule('avoid_dynamic')?.isOn,
        isTrue,
      );
    });

    test('`false` switches a cross-file check off', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    unused_code: false
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      expect(configuration.errors, isEmpty);
      final unusedCode = configuration.crossFileCheck(
        CrossFileCheck.unusedCode,
      );
      expect(unusedCode.enabled.value, isFalse);
      expect(unusedCode.enabled.file, _root);
    });
  });

  group('a configuration error, with its file and its key, is', () {
    Configuration readWithRules(String rules) => _read(
      '''
include: package:assay_lints/core.yaml
assay:
  rules:
$rules
''',
      files: {'package:assay_lints/core.yaml': _core},
    );

    test('a rule name that no known rule has', () {
      final error = readWithRules(
        '    avoid_dynamik: {enabled: false}',
      ).errors.single;

      expect(error.kind, ConfigurationErrorKind.unknownRule);
      expect(error.file, _root);
      expect(error.key, 'assay.rules.avoid_dynamik');
      expect(error.message, contains('avoid_dynamik'));
    });

    test('a misspelt rule name, with the rule it is closest to', () {
      final error = readWithRules(
        '    no_placeholder_implementaton: {enabled: false}',
      ).errors.single;

      expect(error.kind, ConfigurationErrorKind.unknownRule);
      expect(
        error.message,
        'assay has no rule named `no_placeholder_implementaton`. '
        'Did you mean `no_placeholder_implementation`?',
      );
    });

    test('a rule name close to no rule, without a suggestion', () {
      final error = readWithRules(
        '    prefer_tabs: {enabled: false}',
      ).errors.single;

      expect(error.message, 'assay has no rule named `prefer_tabs`.');
    });

    test('a rule parameter the rule does not have', () {
      final error = readWithRules(
        '    avoid_dynamic: {allow_maps: false}',
      ).errors.single;

      expect(error.kind, ConfigurationErrorKind.unknownRuleParameter);
      expect(error.file, _root);
      expect(error.key, 'assay.rules.avoid_dynamic.allow_maps');
    });

    test('a rule parameter value of the wrong type', () {
      final error = readWithRules(
        '    no_placeholder_implementation: {markers: TODO}',
      ).errors.single;

      expect(error.kind, ConfigurationErrorKind.wrongType);
      expect(error.file, _root);
      expect(error.key, 'assay.rules.no_placeholder_implementation.markers');
      expect(error.message, contains('a list of strings'));
    });

    test('a rule whose entry is neither a map of rule parameters nor true '
        'or false', () {
      // YAML reads `off` as a string, not as `false`.
      final error = readWithRules('    avoid_dynamic: off').errors.single;

      expect(error.kind, ConfigurationErrorKind.wrongType);
      expect(error.file, _root);
      expect(error.key, 'assay.rules.avoid_dynamic');
    });

    test('a section of the wrong type', () {
      const preset = {'package:assay_lints/core.yaml': _core};
      final noMap = _read('''
include: package:assay_lints/core.yaml
assay: 3
''', files: preset).errors.single;
      final noRuleMap = _read('''
include: package:assay_lints/core.yaml
assay:
  rules: [avoid_dynamic]
''', files: preset).errors.single;

      expect(noMap.kind, ConfigurationErrorKind.wrongType);
      expect(noMap.key, 'assay');
      expect(noRuleMap.kind, ConfigurationErrorKind.wrongType);
      expect(noRuleMap.key, 'assay.rules');
    });

    test('a key the assay: key does not have', () {
      final error = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  exlude: ["lib/legacy/**"]
''',
        files: {'package:assay_lints/core.yaml': _core},
      ).errors.single;

      expect(error.kind, ConfigurationErrorKind.unknownKey);
      expect(error.file, _root);
      expect(error.key, 'assay.exlude');
    });

    test('reported for the included file it is written in', () {
      final error = _read(
        'include: [package:assay_lints/core.yaml, config/team.yaml]',
        files: {
          'package:assay_lints/core.yaml': _core,
          'config/team.yaml': '''
assay:
  rules:
    avoid_dynamic: {allow_json_maps: 1}
''',
        },
      ).errors.single;

      expect(error.kind, ConfigurationErrorKind.wrongType);
      expect(error.file, Uri.parse('config/team.yaml'));
      expect(error.key, 'assay.rules.avoid_dynamic.allow_json_maps');
      expect(
        error.toString(),
        startsWith(
          'config/team.yaml: assay.rules.avoid_dynamic.allow_json_maps: ',
        ),
      );
    });

    test('every one of several, in the order written', () {
      final errors = readWithRules('''
    avoid_dynamik: {enabled: false}
    avoid_dynamic: {allow_maps: false, allow_json_maps: 1}
''').errors;

      expect(errors.map((error) => error.key), [
        'assay.rules.avoid_dynamik',
        'assay.rules.avoid_dynamic.allow_maps',
        'assay.rules.avoid_dynamic.allow_json_maps',
      ]);
    });
  });

  group('on a configuration error the configuration', () {
    test("gives the preset's value for the entry in error", () {
      const preset =
          '''
$_core
assay:
  rules:
    no_placeholder_implementation: {markers: [HACK]}
''';
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  rules:
    no_placeholder_implementation: {markers: 3, exclude: ["tool/**"]}
''',
        files: {'package:assay_lints/core.yaml': preset},
      );

      expect(configuration.errors, hasLength(1));
      final values = configuration
          .rule('no_placeholder_implementation')
          ?.parameterValues;
      expect(values?['markers']?.value, ['HACK']);
      expect(
        values?['markers']?.file,
        Uri.parse('package:assay_lints/core.yaml'),
      );
      expect(values?['exclude']?.value, ['tool/**']);
    });

    test('gives the default for an entry in error that no preset sets', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {allow_json_maps: sometimes}
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      expect(configuration.errors, hasLength(1));
      final value = configuration
          .rule('avoid_dynamic')
          ?.parameterValues['allow_json_maps'];
      expect(value?.value, isTrue);
      expect(value?.file, isNull);
    });

    test('never has a rule switched off because of the error', () {
      // YAML reads `no` as a string, not as `false`.
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {enabled: no}
    avoid_non_null_assertion: no
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      expect(configuration.errors.map((error) => error.key), [
        'assay.rules.avoid_dynamic.enabled',
        'assay.rules.avoid_non_null_assertion',
      ]);
      expect(configuration.rulesOff, isEmpty);
      expect(configuration.rulesOn, hasLength(3));
    });
  });

  group("a plugins.assay entry in the project's own file", () {
    test("that replaces a preset's entry is a configuration error, and the "
        "preset's rule map stays in effect", () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
plugins:
  assay:
    path: ../assay
    diagnostics:
      avoid_late: true
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.pluginEntryOutsidePreset);
      expect(error.file, _root);
      expect(error.key, 'plugins.assay');
      expect(error.message, contains('`core`'));
      expect(configuration.preset?.preset, Preset.core);
      expect(
        configuration.ruleMapFile,
        Uri.parse('package:assay_lints/core.yaml'),
      );
      expect(_namesOf(configuration.rulesOn), [
        'avoid_dynamic',
        'avoid_non_null_assertion',
        'no_placeholder_implementation',
      ]);
    });

    test('that names no plugin source and only lists rules is an error '
        'that says it has no effect on the analyzer, and does not say that '
        "it replaces the preset's entry", () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
plugins:
  assay:
    diagnostics:
      avoid_dynamic: false
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.pluginEntryOutsidePreset);
      expect(error.file, _root);
      expect(error.key, 'plugins.assay');
      expect(
        error.message,
        'This `plugins.assay` entry names no plugin source, so the analyzer '
        'ignores it: it has no effect, and the rule map of the adopted '
        'preset `core` stays as it is. It is not allowed all the same: only '
        'a preset carries a `plugins.assay` entry. Remove it, and switch a '
        'rule off or tune it under the top-level `assay:` key.',
      );
      expect(error.message, isNot(contains('replaces')));
      expect(configuration.preset?.preset, Preset.core);
      expect(configuration.rule('avoid_dynamic')?.state.value, RuleState.on);
      expect(configuration.rulesOff, isEmpty);
    });

    test('that stands with no preset is a configuration error that says '
        'what to do instead, and no rule map is in effect', () {
      final configuration = _read('''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
      avoid_non_null_assertion: true
''');

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.pluginEntryOutsidePreset);
      expect(error.file, _root);
      expect(error.key, 'plugins.assay');
      expect(
        error.message,
        "The project's own file is not a preset, and only a preset carries "
        'a `plugins.assay` entry. Remove it, adopt a preset with `include: '
        'package:assay_lints/core.yaml`, and switch a rule off or tune it '
        'under the top-level `assay:` key.',
      );
      expect(configuration.preset, isNull);
      expect(configuration.ruleMapFile, isNull);
      expect(configuration.rulesOn, isEmpty);
      expect(configuration.rulesOff, isEmpty);
    });

    test('that stands with no preset and names no plugin source is the one '
        'error, and says that it has no effect', () {
      final configuration = _read('''
plugins:
  assay:
    diagnostics:
      avoid_dynamic: false
''');

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.pluginEntryOutsidePreset);
      expect(error.message, contains('names no plugin source'));
      expect(error.message, contains('it has no effect'));
      expect(
        error.message,
        contains('`include: package:assay_lints/core.yaml`'),
      );
      expect(error.message, isNot(contains('replaces')));
      expect(configuration.rulesOn, isEmpty);
    });

    test('is the same error when an empty plugins section clears the '
        "preset's entry", () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
plugins:
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.pluginEntryOutsidePreset);
      expect(error.file, _root);
      expect(error.key, 'plugins');
      expect(configuration.rulesOn, hasLength(3));
    });

    test("is no error beside another plugin's entry", () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
plugins:
  another_plugin: ^1.0.0
''',
        files: {'package:assay_lints/core.yaml': _core},
      );

      expect(configuration.errors, isEmpty);
      expect(configuration.preset?.preset, Preset.core);
    });
  });

  group('a plugins.assay entry in an included file that is not a preset', () {
    const local = '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
''';

    test("that replaces a preset's entry is a configuration error in that "
        "file, and the preset's rule map stays in effect", () {
      final configuration = _read(
        'include: [package:assay_lints/core.yaml, local.yaml]',
        files: {'package:assay_lints/core.yaml': _core, 'local.yaml': local},
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.pluginEntryOutsidePreset);
      expect(error.file, Uri.parse('local.yaml'));
      expect(error.key, 'plugins.assay');
      expect(error.message, contains('`core`'));
      expect(error.toString(), startsWith('local.yaml: plugins.assay: '));
      expect(configuration.preset?.preset, Preset.core);
      expect(
        configuration.ruleMapFile,
        Uri.parse('package:assay_lints/core.yaml'),
      );
      expect(_namesOf(configuration.rulesOn), [
        'avoid_dynamic',
        'avoid_non_null_assertion',
        'no_placeholder_implementation',
      ]);
      expect(configuration.rulesOff, isEmpty);
    });

    test('is the same error over the development variant of a preset', () {
      final configuration = _read(
        'include: [../../presets/core.yaml, local.yaml]',
        files: {
          'package:assay_lints/core.yaml': _core,
          '../../presets/core.yaml': _coreByPath,
          'local.yaml': local,
        },
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.pluginEntryOutsidePreset);
      expect(error.file, Uri.parse('local.yaml'));
      expect(configuration.preset?.isDevelopmentVariant, isTrue);
      expect(configuration.rulesOn, hasLength(3));
    });

    test('is the same error when the file includes the preset itself', () {
      final configuration = _read(
        'include: config/team.yaml',
        files: {
          'package:assay_lints/core.yaml': _core,
          'config/team.yaml': 'include: package:assay_lints/core.yaml\n$local',
        },
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.pluginEntryOutsidePreset);
      expect(error.file, Uri.parse('config/team.yaml'));
      expect(configuration.preset?.preset, Preset.core);
      expect(configuration.rulesOn, hasLength(3));
    });

    test('is the same error when it names no plugin source and only lists '
        "rules, and when an empty plugins section clears the preset's "
        'entry', () {
      final listsRules = _read(
        'include: [package:assay_lints/core.yaml, local.yaml]',
        files: {
          'package:assay_lints/core.yaml': _core,
          'local.yaml': '''
plugins:
  assay:
    diagnostics:
      avoid_dynamic: false
''',
        },
      );
      final clears = _read(
        'include: [package:assay_lints/core.yaml, local.yaml]',
        files: {
          'package:assay_lints/core.yaml': _core,
          'local.yaml': 'plugins:\n',
        },
      );

      expect(listsRules.errors.single.key, 'plugins.assay');
      expect(listsRules.errors.single.file, Uri.parse('local.yaml'));
      expect(
        listsRules.errors.single.message,
        allOf(
          contains('names no plugin source'),
          contains('it has no effect'),
          isNot(contains('replaces')),
        ),
      );
      expect(listsRules.rule('avoid_dynamic')?.state.value, RuleState.on);
      expect(
        clears.errors.single.kind,
        ConfigurationErrorKind.pluginEntryOutsidePreset,
      );
      expect(clears.errors.single.file, Uri.parse('local.yaml'));
      expect(clears.errors.single.key, 'plugins');
      expect(clears.rulesOn, hasLength(3));
    });

    test('is reported once for a file that the chain reaches by two '
        'ways', () {
      final configuration = _read(
        'include: '
        '[package:assay_lints/core.yaml, local.yaml, config/team.yaml]',
        files: {
          'package:assay_lints/core.yaml': _core,
          'local.yaml': local,
          'config/team.yaml': 'include: ../local.yaml\n',
        },
      );

      expect(configuration.errors, hasLength(1));
    });

    test("is no error when a preset's entry replaces it: the preset is "
        'included after it', () {
      final configuration = _read(
        'include: [local.yaml, package:assay_lints/core.yaml]',
        files: {'package:assay_lints/core.yaml': _core, 'local.yaml': local},
      );

      expect(configuration.errors, isEmpty);
      expect(configuration.preset?.preset, Preset.core);
      expect(configuration.rulesOn, hasLength(3));
    });

    test("is no error beside another plugin's entry", () {
      final besideAnother = _read(
        'include: [package:assay_lints/core.yaml, local.yaml]',
        files: {
          'package:assay_lints/core.yaml': _core,
          'local.yaml': 'plugins:\n  another_plugin: ^1.0.0\n',
        },
      );

      expect(besideAnother.errors, isEmpty);
      expect(besideAnother.preset?.preset, Preset.core);
    });

    test('that stands with no preset is a configuration error in that '
        'file, and no rule map is in effect', () {
      final configuration = _read(
        'include: local.yaml',
        files: {'local.yaml': local},
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.pluginEntryOutsidePreset);
      expect(error.file, Uri.parse('local.yaml'));
      expect(error.key, 'plugins.assay');
      expect(
        error.message,
        'This file is not a preset, and only a preset carries a '
        '`plugins.assay` entry. Remove it, adopt a preset with `include: '
        'package:assay_lints/core.yaml`, and switch a rule off or tune it '
        'under the top-level `assay:` key.',
      );
      expect(configuration.preset, isNull);
      expect(configuration.ruleMapFile, isNull);
      expect(configuration.rulesOn, isEmpty);
      expect(configuration.rulesOff, isEmpty);
    });

    test('is reported for each file that carries one, where no preset is '
        'adopted', () {
      final configuration = _read(
        'include: [local.yaml, config/team.yaml]\n$local',
        files: {'local.yaml': local, 'config/team.yaml': local},
      );

      expect(
        configuration.errors.map((error) => (error.kind, '${error.file}')),
        [
          for (final file in [
            'local.yaml',
            'config/team.yaml',
            'analysis_options.yaml',
          ])
            (ConfigurationErrorKind.pluginEntryOutsidePreset, file),
        ],
      );
    });
  });

  group('no rule map', () {
    test('no adopted preset is a configuration error that points to the '
        'init command', () {
      for (final text in ['', 'linter:\n  rules: [avoid_print]\n']) {
        final configuration = _read(text);

        final error = configuration.errors.single;
        expect(error.kind, ConfigurationErrorKind.noPreset);
        expect(error.file, _root);
        expect(error.key, 'include');
        expect(error.message, contains('Run `assay init` to adopt a preset.'));
        expect(configuration.preset, isNull);
        expect(configuration.ruleMapFile, isNull);
        expect(configuration.rulesOn, isEmpty);
        expect(configuration.rulesOff, isEmpty);
      }
    });

    test('is the one error, whatever the assay: key asks to switch on', () {
      final configuration = _read('''
assay:
  rules:
    avoid_late: {enabled: true}
''');

      expect(configuration.errors.map((error) => error.kind), [
        ConfigurationErrorKind.noPreset,
      ]);
    });
  });

  test('a rule map that names a rule assay does not have is a configuration '
      'error with the file of the rule map', () {
    final configuration = _read(
      'include: package:assay_lints/core.yaml',
      files: {
        'package:assay_lints/core.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: true
      avoid_everything: true
''',
      },
    );

    final error = configuration.errors.single;
    expect(error.kind, ConfigurationErrorKind.unknownRule);
    expect(error.file, Uri.parse('package:assay_lints/core.yaml'));
    expect(error.key, 'plugins.assay.diagnostics.avoid_everything');
    expect(_namesOf(configuration.rulesOn), ['avoid_dynamic']);
  });

  group('an options file that cannot be read', () {
    test('as an include: is a configuration error in the file that '
        'includes it, and the other files are still read', () {
      final configuration = _read(
        'include: [package:assay_lints/core.yaml, config/missing.yaml]',
        files: {'package:assay_lints/core.yaml': _core},
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.invalidInclude);
      expect(error.file, _root);
      expect(error.key, 'include');
      expect(error.message, contains('config/missing.yaml'));
      expect(configuration.preset?.preset, Preset.core);
      expect(configuration.rulesOn, hasLength(3));
    });

    test('because it includes itself is a configuration error, and reading '
        'ends', () {
      final configuration = _read(
        'include: first.yaml',
        files: {
          'first.yaml': 'include: [second.yaml, package:assay_lints/core.yaml]',
          'second.yaml': 'include: first.yaml',
          'package:assay_lints/core.yaml': _core,
        },
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.invalidInclude);
      expect(error.file, Uri.parse('second.yaml'));
      expect(error.key, 'include');
      expect(configuration.rulesOn, hasLength(3));
    });

    test('as the root options file, where something is at its place that '
        'is no text, is the one configuration error, and not a project '
        'that adopts no preset', () {
      final configuration = readConfiguration(
        optionsFile: _root,
        text: null,
        readIncluded: (_) => null,
        rules: _rules,
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.invalidOptionsFile);
      expect(error.file, _root);
      expect(error.key, isNull);
      expect(error.message, contains('cannot be read'));
      expect(configuration.preset, isNull);
      expect(configuration.rulesOn, isEmpty);
    });

    test('because it is not YAML is a configuration error with no key', () {
      final configuration = _read('assay: [unclosed');

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.invalidOptionsFile);
      expect(error.file, _root);
      expect(error.key, isNull);
      expect(error.toString(), startsWith('analysis_options.yaml: '));
      expect(configuration.rulesOn, isEmpty);
    });

    test('because it is not a map is a configuration error in that file, '
        'and the files after it are still read', () {
      final configuration = _read(
        'include: [config/list.yaml, package:assay_lints/core.yaml]',
        files: {
          'config/list.yaml': '- avoid_dynamic',
          'package:assay_lints/core.yaml': _core,
        },
      );

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.invalidOptionsFile);
      expect(error.file, Uri.parse('config/list.yaml'));
      expect(error.key, isNull);
      expect(configuration.rulesOn, hasLength(3));
    });

    test('is the one error when it leaves no rule map: nothing can say '
        'whether a preset is adopted', () {
      final configuration = _read('include: package:assay_lints/core.yaml');

      expect(configuration.errors.map((error) => error.kind), [
        ConfigurationErrorKind.invalidInclude,
      ]);
    });
  });

  group('assay.exclude', () {
    const preset = {'package:assay_lints/core.yaml': _core};

    test('defaults to the common generated-file patterns, which come from '
        'no file', () {
      final configuration = _read(
        'include: package:assay_lints/core.yaml',
        files: preset,
      );

      expect(configuration.exclude.value, [
        '**/*.g.dart',
        '**/*.freezed.dart',
        '**/*.gen.dart',
        '**/*.mocks.dart',
        '**/app_localizations.dart',
        '**/app_localizations_*.dart',
      ]);
      expect(configuration.exclude.file, isNull);
    });

    test('covers generated localization output by default with exactly '
        'these patterns', () {
      const generatedFiles = [
        '**/*.g.dart',
        '**/*.freezed.dart',
        '**/*.gen.dart',
        '**/*.mocks.dart',
      ];

      expect(
        defaultExcludePatterns.where(
          (pattern) => !generatedFiles.contains(pattern),
        ),
        ['**/app_localizations.dart', '**/app_localizations_*.dart'],
      );
    });

    test("is replaced, not extended, by a project's own list", () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  exclude: ["lib/legacy/**"]
''', files: preset);

      expect(configuration.errors, isEmpty);
      expect(configuration.exclude.value, ['lib/legacy/**']);
      expect(configuration.exclude.file, _root);
    });

    test("is the project's list over a preset's list", () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  exclude: []
''',
        files: {
          'package:assay_lints/core.yaml':
              '''
$_core
assay:
  exclude: ["lib/generated/**"]
''',
        },
      );

      expect(configuration.exclude.value, isEmpty);
      expect(configuration.exclude.file, _root);
    });

    test('that is not a list of strings is a configuration error, and the '
        'default stays in effect', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  exclude: lib/legacy/**
''', files: preset);

      final error = configuration.errors.single;
      expect(error.kind, ConfigurationErrorKind.wrongType);
      expect(error.file, _root);
      expect(error.key, 'assay.exclude');
      expect(configuration.exclude.value, defaultExcludePatterns);
      expect(configuration.exclude.file, isNull);
    });
  });

  group('analyzer.exclude', () {
    test('is honoured as well: every pattern of the chain, each with the '
        'file that declares it', () {
      final configuration = _read(
        '''
include: config/team.yaml
analyzer:
  exclude:
    - lib/generated/**
''',
        files: {
          'package:assay_lints/core.yaml': _core,
          'config/team.yaml': '''
include: package:assay_lints/core.yaml
analyzer:
  exclude: ["build/**", "**/*.pb.dart"]
''',
        },
      );

      expect(configuration.errors, isEmpty);
      expect(
        [
          for (final excluded in configuration.analyzerExclude)
            '${excluded.file} ${excluded.pattern}',
        ],
        [
          'config/team.yaml build/**',
          'config/team.yaml **/*.pb.dart',
          'analysis_options.yaml lib/generated/**',
        ],
      );
      expect(configuration.exclude.value, defaultExcludePatterns);
    });

    test('is empty when no file has one, and what the analyzer cannot read '
        'is left to the analyzer to report', () {
      const preset = {'package:assay_lints/core.yaml': _core};
      final none = _read(
        'include: package:assay_lints/core.yaml',
        files: preset,
      );
      final malformed = _read('''
include: package:assay_lints/core.yaml
analyzer:
  exclude: lib/generated/**
''', files: preset);

      expect(none.analyzerExclude, isEmpty);
      expect(malformed.analyzerExclude, isEmpty);
      expect(malformed.errors, isEmpty);
    });
  });

  group('assay.cross_file', () {
    const preset = {'package:assay_lints/core.yaml': _core};

    test('has the five cross-file checks, each on and excluding nothing '
        'unless a file says otherwise', () {
      final configuration = _read(
        'include: package:assay_lints/core.yaml',
        files: preset,
      );

      expect(
        configuration.crossFileChecks.map((configured) => configured.check.key),
        [
          'unused_code',
          'unused_files',
          'unused_l10n',
          'unnecessary_nullable',
          'duplicated_code',
        ],
      );
      for (final configured in configuration.crossFileChecks) {
        expect(configured.enabled.value, isTrue);
        expect(configured.enabled.file, isNull);
        expect(configured.exclude.value, isEmpty);
        expect(configured.exclude.file, isNull);
      }
    });

    test('has the keys enabled and exclude for each check, and for '
        'duplicated_code min_tokens 100 and min_lines 10 besides, each from '
        'no file', () {
      final configuration = _read(
        'include: package:assay_lints/core.yaml',
        files: preset,
      );

      for (final configured in configuration.crossFileChecks) {
        expect(configured.parameterValues.keys, [
          'enabled',
          'exclude',
          if (configured.check == CrossFileCheck.duplicatedCode) ...[
            'min_tokens',
            'min_lines',
          ],
        ], reason: configured.check.key);
        for (final value in configured.parameterValues.values) {
          expect(value.isDefault, isTrue, reason: configured.check.key);
        }
      }
      final duplicatedCode = configuration.crossFileCheck(
        CrossFileCheck.duplicatedCode,
      );
      expect(duplicatedCode.parameters.valueOf(CrossFileCheck.minTokens), 100);
      expect(duplicatedCode.parameters.valueOf(CrossFileCheck.minLines), 10);
      expect(duplicatedCode.parameterValues['min_tokens']?.value, 100);
      expect(duplicatedCode.parameterValues['min_lines']?.value, 10);
    });

    test('takes min_tokens and min_lines for duplicated_code at their least '
        'and over it, each with the file it came from, merged key by key '
        'along the chain', () {
      final configuration = _read(
        '''
include: [package:assay_lints/core.yaml, config/team.yaml]
assay:
  cross_file:
    duplicated_code:
      min_tokens: 150
''',
        files: {
          ...preset,
          'config/team.yaml': '''
assay:
  cross_file:
    duplicated_code: {min_tokens: 20, min_lines: 1, exclude: ["lib/legacy/**"]}
''',
        },
      );
      final team = Uri.parse('config/team.yaml');

      expect(configuration.errors, isEmpty);
      final duplicatedCode = configuration.crossFileCheck(
        CrossFileCheck.duplicatedCode,
      );
      expect(duplicatedCode.parameters.valueOf(CrossFileCheck.minTokens), 150);
      expect(duplicatedCode.parameterValues['min_tokens']?.file, _root);
      expect(duplicatedCode.parameters.valueOf(CrossFileCheck.minLines), 1);
      expect(duplicatedCode.parameterValues['min_lines']?.file, team);
      expect(duplicatedCode.exclude.value, ['lib/legacy/**']);
      expect(duplicatedCode.exclude.file, team);
      expect(duplicatedCode.enabled.value, isTrue);
      expect(duplicatedCode.enabled.isDefault, isTrue);
    });

    test('reports min_tokens under 20, min_lines under 1, a text and a '
        'number that is not whole, each at its key as a value of the wrong '
        'type, and keeps the value in effect before it', () {
      final configuration = _read(
        '''
include: [package:assay_lints/core.yaml, config/team.yaml]
assay:
  cross_file:
    duplicated_code:
      min_tokens: 10
      min_lines: 0
''',
        files: {
          ...preset,
          'config/team.yaml': '''
assay:
  cross_file:
    duplicated_code: {min_tokens: 120}
''',
        },
      );
      List<String> errorsOf(String entries) => [
        for (final error in _read('''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    duplicated_code: $entries
''', files: preset).errors)
          '${error.key} ${error.kind.name}',
      ];

      expect(
        [
          for (final error in configuration.errors)
            '${error.file} ${error.key} ${error.kind.name}',
        ],
        [
          'analysis_options.yaml assay.cross_file.duplicated_code.min_tokens '
              'wrongType',
          'analysis_options.yaml assay.cross_file.duplicated_code.min_lines '
              'wrongType',
        ],
      );
      expect(
        [for (final error in configuration.errors) error.message],
        [
          'The value has the wrong type: expected a whole number, 20 or '
              'more.',
          'The value has the wrong type: expected a whole number, 1 or more.',
        ],
      );
      final duplicatedCode = configuration.crossFileCheck(
        CrossFileCheck.duplicatedCode,
      );
      expect(duplicatedCode.parameters.valueOf(CrossFileCheck.minTokens), 120);
      expect(
        duplicatedCode.parameterValues['min_tokens']?.file,
        Uri.parse('config/team.yaml'),
      );
      expect(duplicatedCode.parameters.valueOf(CrossFileCheck.minLines), 10);
      expect(duplicatedCode.parameterValues['min_lines']?.isDefault, isTrue);
      expect(errorsOf('{min_tokens: "100"}'), [
        'assay.cross_file.duplicated_code.min_tokens wrongType',
      ]);
      expect(errorsOf('{min_lines: 2.5}'), [
        'assay.cross_file.duplicated_code.min_lines wrongType',
      ]);
      expect(errorsOf('{min_tokens: 100.0}'), [
        'assay.cross_file.duplicated_code.min_tokens wrongType',
      ]);
      expect(errorsOf('{min_tokens: }'), [
        'assay.cross_file.duplicated_code.min_tokens wrongType',
      ]);
      expect(errorsOf('{min_tokens: 20, min_lines: 1}'), isEmpty);
    });

    test('reports a key that duplicated_code does not have with the four '
        'keys it has, and a key of another check with the two every check '
        'has', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    duplicated_code: {max_tokens: 50}
    unused_code: {min_tokens: 50}
''', files: preset);

      expect(
        [
          for (final error in configuration.errors)
            '${error.key} ${error.kind.name}',
        ],
        [
          'assay.cross_file.duplicated_code.max_tokens unknownKey',
          'assay.cross_file.unused_code.min_tokens unknownKey',
        ],
      );
      expect(
        [for (final error in configuration.errors) error.message],
        [
          'The cross-file check `duplicated_code` has no key `max_tokens`. '
              'Its keys are `enabled`, `exclude`, `min_tokens` and '
              '`min_lines`.',
          'A cross-file check has no key `min_tokens`. Its keys are '
              '`enabled` and `exclude`.',
        ],
      );
      expect(
        configuration
            .crossFileCheck(CrossFileCheck.duplicatedCode)
            .parameters
            .valueOf(CrossFileCheck.minTokens),
        100,
      );
    });

    test('switches duplicated_code off in either form, like the other '
        'checks', () {
      for (final entry in ['false', '{enabled: false}']) {
        final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    duplicated_code: $entry
''', files: preset);

        expect(configuration.errors, isEmpty, reason: entry);
        final duplicatedCode = configuration.crossFileCheck(
          CrossFileCheck.duplicatedCode,
        );
        expect(duplicatedCode.enabled.value, isFalse, reason: entry);
        expect(duplicatedCode.enabled.file, _root, reason: entry);
        expect(duplicatedCode.parameters.enabled, isFalse, reason: entry);
      }
    });

    test('gives a check that no options file sets its defaults', () {
      for (final check in CrossFileCheck.values) {
        final configured = CrossFileCheckConfiguration.byDefault(check);

        expect(configured.check, check);
        expect(configured.enabled.value, isTrue);
        expect(configured.exclude.value, isEmpty);
        expect(configured.parameterValues.keys, [
          for (final parameter in check.parameterSchema.parameters)
            parameter.name,
        ]);
        expect(
          configured.parameterValues.values.every((value) => value.isDefault),
          isTrue,
        );
      }
    });

    test('takes enabled and exclude for a check, merged key by key along '
        'the chain', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    unused_code: {enabled: false}
    unused_l10n: {exclude: ["lib/l10n/legacy/**"]}
''',
        files: {
          'package:assay_lints/core.yaml':
              '''
$_core
assay:
  cross_file:
    unused_code: {exclude: ["tool/**"]}
''',
        },
      );

      expect(configuration.errors, isEmpty);
      final unusedCode = configuration.crossFileCheck(
        CrossFileCheck.unusedCode,
      );
      expect(unusedCode.enabled.value, isFalse);
      expect(unusedCode.enabled.file, _root);
      expect(unusedCode.exclude.value, ['tool/**']);
      expect(
        unusedCode.exclude.file,
        Uri.parse('package:assay_lints/core.yaml'),
      );
      final unusedL10n = configuration.crossFileCheck(
        CrossFileCheck.unusedL10n,
      );
      expect(unusedL10n.enabled.value, isTrue);
      expect(unusedL10n.exclude.value, ['lib/l10n/legacy/**']);
      expect(
        configuration.crossFileCheck(CrossFileCheck.unusedFiles).enabled.value,
        isTrue,
      );
    });

    test('reports an unknown check, an unknown key and a value of the '
        'wrong type, each with its key, and switches no check off for '
        'it', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    unused_cod: {enabled: false}
    unused_code: {max: 3, enabled: off}
    unused_files: 3
''', files: preset);

      expect(
        [
          for (final error in configuration.errors)
            '${error.file} ${error.key} ${error.kind.name}',
        ],
        [
          'analysis_options.yaml assay.cross_file.unused_cod '
              'unknownCrossFileCheck',
          'analysis_options.yaml assay.cross_file.unused_code.max unknownKey',
          'analysis_options.yaml assay.cross_file.unused_code.enabled '
              'wrongType',
          'analysis_options.yaml assay.cross_file.unused_files wrongType',
        ],
      );
      for (final configured in configuration.crossFileChecks) {
        expect(configured.enabled.value, isTrue);
      }
    });

    test('names the check that a misspelt name of a check is closest to, '
        'and none for a name close to no check', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    unused_filez: false
    dead_code: false
''', files: preset);

      expect(
        [for (final error in configuration.errors) error.message],
        [
          'assay has no cross-file check named `unused_filez`. Did you mean '
              '`unused_files`?',
          'assay has no cross-file check named `dead_code`. Its checks are '
              'unused_code, unused_files, unused_l10n, unnecessary_nullable '
              'and duplicated_code.',
        ],
      );
    });
  });

  group('assay.assets', () {
    const preset = {'package:assay_lints/core.yaml': _core};

    test('has the three asset checks, each on and excluding nothing unless '
        'a file says otherwise', () {
      final configuration = _read(
        'include: package:assay_lints/core.yaml',
        files: preset,
      );

      expect(
        configuration.assetChecks.map((configured) => configured.check.key),
        ['unused_assets', 'oversized_assets', 'missing_asset_variants'],
      );
      for (final configured in configuration.assetChecks) {
        expect(configured.enabled.value, isTrue);
        expect(configured.enabled.file, isNull);
        expect(configured.exclude.value, isEmpty);
        expect(configured.exclude.file, isNull);
      }
    });

    test('takes enabled, exclude and the short form false for a check, '
        'merged key by key along the chain', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  assets:
    unused_assets: {enabled: false}
    missing_asset_variants: false
''',
        files: {
          'package:assay_lints/core.yaml':
              '''
$_core
assay:
  assets:
    unused_assets: {exclude: ["assets/flags/**"]}
''',
        },
      );

      expect(configuration.errors, isEmpty);
      final unusedAssets = configuration.assetCheck(AssetCheck.unusedAssets);
      expect(unusedAssets.enabled.value, isFalse);
      expect(unusedAssets.enabled.file, _root);
      expect(unusedAssets.exclude.value, ['assets/flags/**']);
      expect(
        unusedAssets.exclude.file,
        Uri.parse('package:assay_lints/core.yaml'),
      );
      expect(
        configuration.assetCheck(AssetCheck.missingAssetVariants).enabled.value,
        isFalse,
      );
      expect(
        configuration.assetCheck(AssetCheck.oversizedAssets).enabled.value,
        isTrue,
      );
    });

    test('is apart from assay.cross_file: an asset check named there is an '
        'unknown cross-file check, and switches nothing', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    unused_assets: false
''', files: preset);

      expect(
        [for (final error in configuration.errors) error.kind],
        [ConfigurationErrorKind.unknownCrossFileCheck],
      );
      expect(
        configuration.assetCheck(AssetCheck.unusedAssets).enabled.value,
        isTrue,
      );
    });

    test('reports an unknown check, an unknown key and a value of the '
        'wrong type, each with its key, and switches no check off for '
        'it', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  assets:
    unused_asset: {enabled: false}
    unused_assets: {max_kb: 3, enabled: off}
    oversized_assets: 3
''', files: preset);

      expect(
        [
          for (final error in configuration.errors)
            '${error.file} ${error.key} ${error.kind.name}',
        ],
        [
          'analysis_options.yaml assay.assets.unused_asset unknownAssetCheck',
          'analysis_options.yaml assay.assets.unused_assets.max_kb '
              'unknownKey',
          'analysis_options.yaml assay.assets.unused_assets.enabled '
              'wrongType',
          'analysis_options.yaml assay.assets.oversized_assets wrongType',
        ],
      );
      expect(
        configuration.errors[1].message,
        'The asset check `unused_assets` has no key `max_kb`. Its keys are '
        '`enabled` and `exclude`.',
      );
      for (final configured in configuration.assetChecks) {
        expect(configured.enabled.value, isTrue);
      }
    });

    test('takes the limits and the image extensions of oversized_assets, '
        'each with the file it came from, and their defaults where no file '
        'sets them; the limits of the resolutions a file names in place of '
        'those of the default, and the others at their default', () {
      final byDefault = _read(
        'include: package:assay_lints/core.yaml',
        files: preset,
      ).assetCheck(AssetCheck.oversizedAssets);
      final chosen = _read('''
include: package:assay_lints/core.yaml
assay:
  assets:
    oversized_assets:
      max_kb: {1x: 300, 2.0x: 600}
      image_extensions: [png, svg]
''', files: preset);

      expect(byDefault.parameters.valueOf(AssetCheck.maxKb).toJson(), {
        '1.0x': 500,
        '2.0x': 1000,
        '3.0x': 1500,
      });
      expect(byDefault.parameters.valueOf(AssetCheck.imageExtensions), [
        'png',
        'jpg',
        'jpeg',
        'gif',
        'webp',
        'bmp',
        'wbmp',
      ]);
      expect(chosen.errors, isEmpty);
      final configured = chosen.assetCheck(AssetCheck.oversizedAssets);
      expect(configured.parameters.valueOf(AssetCheck.maxKb).toJson(), {
        '1.0x': 300,
        '2.0x': 600,
        '3.0x': 1500,
      });
      expect(configured.parameterValues['max_kb']?.file, _root);
      expect(configured.parameters.valueOf(AssetCheck.imageExtensions), [
        'png',
        'svg',
      ]);
      expect(configured.parameterValues['image_extensions']?.file, _root);
    });

    test('lays the limits of oversized_assets that each file writes over '
        'those before it, resolution by resolution, with the file each '
        'resolution came from, and replaces the image extensions as a '
        'whole', () {
      final configured = _read(
        '''
include: base.yaml
assay:
  assets:
    oversized_assets:
      max_kb: {3x: 2000}
      image_extensions: [png]
''',
        files: {
          ...preset,
          'base.yaml': '''
include: package:assay_lints/core.yaml
assay:
  assets:
    oversized_assets:
      max_kb: {2.0x: 800, 4x: 2500, 3.0x: 1800}
      image_extensions: [jpg, gif]
''',
        },
      ).assetCheck(AssetCheck.oversizedAssets);

      expect(configured.parameters.valueOf(AssetCheck.maxKb).toJson(), {
        '1.0x': 500,
        '2.0x': 800,
        '3.0x': 2000,
        '4.0x': 2500,
      });
      final maxKb = configured.parameterValues['max_kb'];
      expect(maxKb?.file, _root);
      expect(maxKb?.fileOfPart, {
        '2.0x': Uri.parse('base.yaml'),
        '3.0x': _root,
        '4.0x': Uri.parse('base.yaml'),
      });
      expect(configured.parameters.valueOf(AssetCheck.imageExtensions), [
        'png',
      ]);
      expect(
        configured.parameterValues['image_extensions']?.fileOfPart,
        isEmpty,
      );
    });

    test('reports a limit that is not a whole number above zero for each '
        'resolution, and image extensions that are not a list of names, '
        'each with its file and its key, and keeps the default for '
        'them', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  assets:
    oversized_assets:
      max_kb: 500
      image_extensions: png
    unused_assets: {image_extensions: [png]}
''', files: preset);
      final inMap = _read('''
include: package:assay_lints/core.yaml
assay:
  assets:
    oversized_assets:
      max_kb: {1.0x: 0, 2.0: 1000}
      image_extensions: [".png"]
''', files: preset);

      expect(
        [
          for (final error in [...configuration.errors, ...inMap.errors])
            '${error.file} ${error.key} ${error.kind.name}',
        ],
        [
          'analysis_options.yaml assay.assets.oversized_assets.max_kb '
              'wrongType',
          'analysis_options.yaml '
              'assay.assets.oversized_assets.image_extensions wrongType',
          'analysis_options.yaml assay.assets.unused_assets.image_extensions '
              'unknownKey',
          'analysis_options.yaml assay.assets.oversized_assets.max_kb '
              'wrongType',
          'analysis_options.yaml '
              'assay.assets.oversized_assets.image_extensions wrongType',
        ],
      );
      expect(
        [for (final error in configuration.errors) error.message],
        [
          'The value has the wrong type: expected a map from a resolution, '
              'such as 2.0x, to a whole number above zero.',
          'The value has the wrong type: expected a list of file extensions '
              'without the dot, such as png.',
          'The asset check `unused_assets` has no key `image_extensions`. '
              'Its keys are `enabled` and `exclude`.',
        ],
      );
      final configured = inMap.assetCheck(AssetCheck.oversizedAssets);
      expect(
        configured.parameters.valueOf(AssetCheck.maxKb),
        AssetCheck.maxKb.defaultValue,
      );
      expect(configured.parameterValues['max_kb']?.file, isNull);
    });

    test('takes the variants and the image extensions of '
        'missing_asset_variants, each resolution as 2.0x, apart from the '
        'image extensions of oversized_assets', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  assets:
    missing_asset_variants:
      variants: [4x, 1.5x]
      image_extensions: [png]
''', files: preset);

      expect(configuration.errors, isEmpty);
      final configured = configuration.assetCheck(
        AssetCheck.missingAssetVariants,
      );
      expect(configured.parameters.valueOf(AssetCheck.variants), [
        '1.5x',
        '4.0x',
      ]);
      expect(configured.parameterValues['variants']?.file, _root);
      expect(configured.parameters.valueOf(AssetCheck.imageExtensions), [
        'png',
      ]);
      expect(
        configuration
            .assetCheck(AssetCheck.oversizedAssets)
            .parameters
            .valueOf(AssetCheck.imageExtensions),
        AssetCheck.imageExtensions.defaultValue,
      );
      expect(
        _read('include: package:assay_lints/core.yaml', files: preset)
            .assetCheck(AssetCheck.missingAssetVariants)
            .parameters
            .valueOf(AssetCheck.variants),
        ['2.0x', '3.0x'],
      );
    });

    test('reports variants that are not a list of resolutions, each with '
        'its file and its key, and keeps the default for them', () {
      final errors = [
        for (final written in ['2x', '[2.0, 3x]', '[2x, 2.0x]', '[x2]'])
          ..._read('''
include: package:assay_lints/core.yaml
assay:
  assets:
    missing_asset_variants:
      variants: $written
''', files: preset).errors,
      ];

      expect(
        [
          for (final error in errors)
            '${error.file} ${error.key} ${error.kind.name}',
        ],
        List.filled(
          4,
          'analysis_options.yaml assay.assets.missing_asset_variants.variants '
          'wrongType',
        ),
      );
      expect(
        errors.first.message,
        'The value has the wrong type: expected a list of resolutions, such '
        'as [2.0x, 3.0x].',
      );
    });

    test('names the check that a misspelt name of a check is closest to, '
        'and none for a name close to no check', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  assets:
    unused_asset: false
    big_images: false
''', files: preset);

      expect(
        [for (final error in configuration.errors) error.message],
        [
          'assay has no asset check named `unused_asset`. Did you mean '
              '`unused_assets`?',
          'assay has no asset check named `big_images`. Its checks are '
              'unused_assets, oversized_assets and missing_asset_variants.',
        ],
      );
    });
  });

  group('assay.project_files', () {
    const preset = {'package:assay_lints/core.yaml': _core};

    test('has the five project-file checks, each on and excluding nothing '
        'unless a file says otherwise, and cleartext_traffic_allowed allowing '
        'no host beside the local ones', () {
      final configuration = _read(
        'include: package:assay_lints/core.yaml',
        files: preset,
      );

      expect(configuration.errors, isEmpty);
      expect(
        configuration.projectFileChecks.map(
          (configured) => configured.check.key,
        ),
        [
          'secret_in_shipped_file',
          'cleartext_traffic_allowed',
          'debuggable_app',
          'app_backup_allowed',
          'exported_component_without_permission',
        ],
      );
      for (final configured in configuration.projectFileChecks) {
        expect(configured.enabled.value, isTrue);
        expect(configured.enabled.file, isNull);
        expect(configured.exclude.value, isEmpty);
        expect(configured.exclude.file, isNull);
        expect(configured.parameterValues.keys, [
          'enabled',
          'exclude',
          if (configured.check == ProjectFileCheck.cleartextTrafficAllowed)
            'allowed_hosts',
        ]);
      }
      final cleartext = configuration.projectFileCheck(
        ProjectFileCheck.cleartextTrafficAllowed,
      );
      expect(
        cleartext.parameters.valueOf(ProjectFileCheck.allowedHosts),
        isEmpty,
      );
    });

    test('gives a check that no options file sets its defaults', () {
      for (final check in ProjectFileCheck.values) {
        final configured = ProjectFileCheckConfiguration.byDefault(check);

        expect(configured.check, check);
        expect(configured.enabled.value, isTrue);
        expect(configured.exclude.value, isEmpty);
        expect(configured.parameterValues.keys, [
          for (final parameter in check.parameterSchema.parameters)
            parameter.name,
        ]);
        expect(
          configured.parameterValues.values.every((value) => value.isDefault),
          isTrue,
        );
      }
    });

    test('takes enabled, exclude, allowed_hosts and the short form false for '
        'a check, merged key by key along the chain', () {
      final configuration = _read(
        '''
include: package:assay_lints/core.yaml
assay:
  project_files:
    secret_in_shipped_file: {exclude: ["assets/fixtures/**"]}
    cleartext_traffic_allowed: {allowed_hosts: [printer.lan]}
    debuggable_app: false
''',
        files: {
          'package:assay_lints/core.yaml':
              '''
$_core
assay:
  project_files:
    secret_in_shipped_file: {enabled: false}
    app_backup_allowed: {enabled: false}
''',
        },
      );

      expect(configuration.errors, isEmpty);
      final secrets = configuration.projectFileCheck(
        ProjectFileCheck.secretInShippedFile,
      );
      expect(secrets.enabled.value, isFalse);
      expect(secrets.enabled.file, Uri.parse('package:assay_lints/core.yaml'));
      expect(secrets.exclude.value, ['assets/fixtures/**']);
      expect(secrets.exclude.file, _root);
      final cleartext = configuration.projectFileCheck(
        ProjectFileCheck.cleartextTrafficAllowed,
      );
      expect(cleartext.enabled.value, isTrue);
      expect(cleartext.parameters.valueOf(ProjectFileCheck.allowedHosts), [
        'printer.lan',
      ]);
      expect(cleartext.parameterValues['allowed_hosts']?.file, _root);
      expect(
        [
          for (final configured in configuration.projectFileChecks)
            if (!configured.enabled.value) configured.check.key,
        ],
        ['secret_in_shipped_file', 'debuggable_app', 'app_backup_allowed'],
      );
      expect(
        configuration
            .projectFileCheck(ProjectFileCheck.debuggableApp)
            .enabled
            .file,
        _root,
      );
    });

    test('reports an unknown check, an unknown key and a value of the wrong '
        'type, each with its key, and switches no check off for it', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  project_files:
    debuggable: {enabled: false}
    debuggable_app: {allowed_hosts: [printer.lan], enabled: off}
    cleartext_traffic_allowed: {allowed_host: [printer.lan]}
    app_backup_allowed: 3
''', files: preset);

      expect(
        [
          for (final error in configuration.errors)
            '${error.file} ${error.key} ${error.kind.name}',
        ],
        [
          'analysis_options.yaml assay.project_files.debuggable '
              'unknownProjectFileCheck',
          'analysis_options.yaml assay.project_files.debuggable_app.'
              'allowed_hosts unknownKey',
          'analysis_options.yaml assay.project_files.debuggable_app.enabled '
              'wrongType',
          'analysis_options.yaml assay.project_files.'
              'cleartext_traffic_allowed.allowed_host unknownKey',
          'analysis_options.yaml assay.project_files.app_backup_allowed '
              'wrongType',
        ],
      );
      expect(
        configuration.errors[1].message,
        'A project-file check has no key `allowed_hosts`. Its keys are '
        '`enabled` and `exclude`.',
      );
      expect(
        configuration.errors[3].message,
        'The project-file check `cleartext_traffic_allowed` has no key '
        '`allowed_host`. Its keys are `enabled`, `exclude` and '
        '`allowed_hosts`.',
      );
      for (final configured in configuration.projectFileChecks) {
        expect(configured.enabled.value, isTrue);
      }
    });

    test('names the check that a misspelt name of a check is closest to, '
        'and none for a name close to no check', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  project_files:
    debugable_app: false
    android_manifest: false
''', files: preset);

      expect(
        [for (final error in configuration.errors) error.message],
        [
          'assay has no project-file check named `debugable_app`. Did you '
              'mean `debuggable_app`?',
          'assay has no project-file check named `android_manifest`. Its '
              'checks are secret_in_shipped_file, cleartext_traffic_allowed, '
              'debuggable_app, app_backup_allowed and '
              'exported_component_without_permission.',
        ],
      );
    });

    test('is apart from assay.cross_file and assay.assets: a project-file '
        'check named there is unknown, and switches nothing', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    debuggable_app: false
  assets:
    secret_in_shipped_file: false
''', files: preset);

      expect(
        [for (final error in configuration.errors) error.kind],
        [
          ConfigurationErrorKind.unknownCrossFileCheck,
          ConfigurationErrorKind.unknownAssetCheck,
        ],
      );
      for (final configured in configuration.projectFileChecks) {
        expect(configured.enabled.value, isTrue);
      }
    });

    test('gives each check the security class of what it reports: its '
        'weaknesses, its mobile risk and its severity', () {
      expect(
        {
          for (final check in ProjectFileCheck.values)
            check.key:
                '${check.security.weaknesses} ${check.security.risk.name} '
                '${check.security.severity}',
        },
        {
          'secret_in_shipped_file': '[798, 540] m1 7.8',
          'cleartext_traffic_allowed': '[319] m5 5.9',
          'debuggable_app': '[489] m8 6.5',
          'app_backup_allowed': '[530] m9 3.9',
          'exported_component_without_permission': '[926] m8 5.3',
        },
      );
    });
  });

  group('assay.gate', () {
    const preset = {'package:assay_lints/core.yaml': _core};

    /// The errors of reading [coverage] under `assay.gate.coverage`, each
    /// as `<key> <kind>`.
    List<String> errorsUnderCoverage(String coverage) => [
      for (final error in _read('''
include: package:assay_lints/core.yaml
assay:
  gate:
    coverage:
$coverage
''', files: preset).errors)
        '${error.key} ${error.kind.name}',
    ];

    test('has no gate condition and a small change of fewer than 20 new '
        'coverable lines unless a file says otherwise, each from no '
        'file', () {
      final conditions = _read(
        'include: package:assay_lints/core.yaml',
        files: preset,
      ).gateConditions;

      expect(conditions.minOnNewLines.value, const Threshold.none());
      expect(conditions.minOverall.value, const Threshold.none());
      expect(conditions.smallChange.value, 20);
      expect(conditions.coverageValues.keys, [
        'min_on_new_lines',
        'min_overall',
        'small_change',
      ]);
      for (final value in conditions.coverageValues.values) {
        expect(value.isDefault, isTrue);
      }
    });

    test('has no condition on duplication and a small change of fewer than '
        '20 new code lines unless a file says otherwise, each from no '
        'file', () {
      final conditions = _read(
        'include: package:assay_lints/core.yaml',
        files: preset,
      ).gateConditions;

      expect(conditions.maxDuplicationOnNewLines.value, const Ceiling.none());
      expect(conditions.maxDuplicationOverall.value, const Ceiling.none());
      expect(conditions.duplicationSmallChange.value, 20);
      expect(conditions.duplicationValues.keys, [
        'max_on_new_lines',
        'max_overall',
        'small_change',
      ]);
      for (final value in conditions.duplicationValues.values) {
        expect(value.isDefault, isTrue);
      }
    });

    test('takes the three keys of the conditions on duplication, each with '
        'the file it came from, merged key by key along the chain, a '
        'percent whole or not, apart from those on coverage', () {
      final configuration = _read(
        '''
include: [package:assay_lints/core.yaml, config/team.yaml]
assay:
  gate:
    duplication:
      max_on_new_lines: 3
      small_change: 50
''',
        files: {
          ...preset,
          'config/team.yaml': '''
assay:
  gate:
    duplication: {max_overall: 4.5, small_change: 10, max_on_new_lines: 5}
    coverage: {small_change: 30}
''',
        },
      );
      final team = Uri.parse('config/team.yaml');

      expect(configuration.errors, isEmpty);
      final conditions = configuration.gateConditions;
      expect(conditions.maxDuplicationOnNewLines.value, const Ceiling(3));
      expect(conditions.maxDuplicationOnNewLines.file, _root);
      expect(conditions.maxDuplicationOverall.value, const Ceiling(4.5));
      expect(conditions.maxDuplicationOverall.file, team);
      expect(conditions.duplicationSmallChange.value, 50);
      expect(conditions.duplicationSmallChange.file, _root);
      expect(conditions.duplicationValues['max_overall']?.file, team);
      expect(conditions.smallChange.value, 30);
      expect(conditions.smallChange.file, team);
      expect(conditions.minOnNewLines.value, const Threshold.none());
      expect(conditions.minOverall.value, const Threshold.none());
    });

    test('takes 0 and 100 as ceilings, and 0 as a small change of '
        'duplication', () {
      expect(
        _read('''
include: package:assay_lints/core.yaml
assay:
  gate:
    duplication: {max_on_new_lines: 0, max_overall: 100, small_change: 0}
''', files: preset).errors,
        isEmpty,
      );
    });

    test('reports a ceiling over 100, a negative one, one written with no '
        'number and a text, and a small change of duplication that is not '
        'whole, each at its key as a value of the wrong type, and keeps the '
        'value in effect before it', () {
      final configuration = _read(
        '''
include: [package:assay_lints/core.yaml, config/team.yaml]
assay:
  gate:
    duplication:
      max_on_new_lines: 101
      max_overall: "5%"
      small_change: 20.0
''',
        files: {
          ...preset,
          'config/team.yaml': '''
assay:
  gate:
    duplication: {max_on_new_lines: 3}
''',
        },
      );
      List<String> errorsOf(String entries) => [
        for (final error in _read('''
include: package:assay_lints/core.yaml
assay:
  gate:
    duplication: $entries
''', files: preset).errors)
          '${error.key} ${error.kind.name}',
      ];

      expect(
        [
          for (final error in configuration.errors)
            '${error.file} ${error.key} ${error.kind.name}',
        ],
        [
          'analysis_options.yaml assay.gate.duplication.max_on_new_lines '
              'wrongType',
          'analysis_options.yaml assay.gate.duplication.max_overall '
              'wrongType',
          'analysis_options.yaml assay.gate.duplication.small_change '
              'wrongType',
        ],
      );
      expect(
        [for (final error in configuration.errors) error.message],
        [
          'The value has the wrong type: expected a number from 0 to 100.',
          'The value has the wrong type: expected a number from 0 to 100.',
          'The value has the wrong type: expected a whole number, zero or '
              'more.',
        ],
      );
      final conditions = configuration.gateConditions;
      expect(conditions.maxDuplicationOnNewLines.value, const Ceiling(3));
      expect(
        conditions.maxDuplicationOnNewLines.file,
        Uri.parse('config/team.yaml'),
      );
      expect(conditions.maxDuplicationOverall.value, const Ceiling.none());
      expect(conditions.duplicationSmallChange.value, 20);
      expect(conditions.duplicationSmallChange.isDefault, isTrue);
      expect(errorsOf('{max_overall: -1}'), [
        'assay.gate.duplication.max_overall wrongType',
      ]);
      expect(errorsOf('{max_overall: ~}'), [
        'assay.gate.duplication.max_overall wrongType',
      ]);
      expect(errorsOf('{max_on_new_lines: }'), [
        'assay.gate.duplication.max_on_new_lines wrongType',
      ]);
      expect(errorsOf('{small_change: -1}'), [
        'assay.gate.duplication.small_change wrongType',
      ]);
    });

    test('takes the three keys of the conditions on coverage, each with the '
        'file it came from, merged key by key along the chain, a percent '
        'whole or not', () {
      final configuration = _read(
        '''
include: [package:assay_lints/core.yaml, config/team.yaml]
assay:
  gate:
    coverage:
      min_on_new_lines: 80
      small_change: 5
''',
        files: {
          ...preset,
          'config/team.yaml': '''
assay:
  gate:
    coverage: {min_overall: 72.5, small_change: 10, min_on_new_lines: 90}
''',
        },
      );
      final team = Uri.parse('config/team.yaml');

      expect(configuration.errors, isEmpty);
      final conditions = configuration.gateConditions;
      expect(conditions.minOnNewLines.value, const Threshold(80));
      expect(conditions.minOnNewLines.file, _root);
      expect(conditions.minOverall.value, const Threshold(72.5));
      expect(conditions.minOverall.file, team);
      expect(conditions.smallChange.value, 5);
      expect(conditions.smallChange.file, _root);
      expect(conditions.coverageValues['min_overall']?.file, team);
    });

    test('takes 0 and 100 as percents, and 0 as a small change', () {
      expect(
        errorsUnderCoverage(
          '      {min_on_new_lines: 0, min_overall: 100, small_change: 0}',
        ),
        isEmpty,
      );
    });

    test('reports a percent over 100, a negative one and a text, and a '
        'small change that is negative or not whole, each at its key as a '
        'value of the wrong type, and keeps the value in effect before '
        'it', () {
      final configuration = _read(
        '''
include: [package:assay_lints/core.yaml, config/team.yaml]
assay:
  gate:
    coverage:
      min_on_new_lines: 101
      min_overall: "80%"
      small_change: 2.5
''',
        files: {
          ...preset,
          'config/team.yaml': '''
assay:
  gate:
    coverage: {min_on_new_lines: 75}
''',
        },
      );

      expect(
        [
          for (final error in configuration.errors)
            '${error.file} ${error.key} ${error.kind.name}',
        ],
        [
          'analysis_options.yaml assay.gate.coverage.min_on_new_lines '
              'wrongType',
          'analysis_options.yaml assay.gate.coverage.min_overall wrongType',
          'analysis_options.yaml assay.gate.coverage.small_change wrongType',
        ],
      );
      expect(
        [for (final error in configuration.errors) error.message],
        [
          'The value has the wrong type: expected a number from 0 to 100.',
          'The value has the wrong type: expected a number from 0 to 100.',
          'The value has the wrong type: expected a whole number, zero or '
              'more.',
        ],
      );
      final conditions = configuration.gateConditions;
      expect(conditions.minOnNewLines.value, const Threshold(75));
      expect(conditions.minOnNewLines.file, Uri.parse('config/team.yaml'));
      expect(conditions.minOverall.value, const Threshold.none());
      expect(conditions.smallChange.value, 20);
      expect(errorsUnderCoverage('      min_overall: -1'), [
        'assay.gate.coverage.min_overall wrongType',
      ]);
      expect(errorsUnderCoverage('      small_change: -1'), [
        'assay.gate.coverage.small_change wrongType',
      ]);
      expect(errorsUnderCoverage('      min_overall:'), [
        'assay.gate.coverage.min_overall wrongType',
      ]);
    });

    test('reports a key it does not have under assay.gate and under '
        'assay.gate.coverage, with the key a misspelt one is closest to, '
        'and else with the keys there are', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  gate:
    coverge: {min_overall: 70}
    complexity: {max_overall: 3}
    coverage:
      min_overal: 70
      enabled: false
    duplication:
      min_overall: 3
      threshold: 3
''', files: preset);

      expect(
        [
          for (final error in configuration.errors)
            '${error.key} ${error.kind.name}',
        ],
        [
          'assay.gate.coverge unknownKey',
          'assay.gate.complexity unknownKey',
          'assay.gate.coverage.min_overal unknownKey',
          'assay.gate.coverage.enabled unknownKey',
          'assay.gate.duplication.min_overall unknownKey',
          'assay.gate.duplication.threshold unknownKey',
        ],
      );
      expect(
        [for (final error in configuration.errors) error.message],
        [
          'The `assay.gate` key has no key `coverge`. Did you mean '
              '`coverage`?',
          'The `assay.gate` key has no key `complexity`. Its keys are '
              '`fail_on_advisory`, `coverage` and `duplication`.',
          'The `assay.gate.coverage` key has no key `min_overal`. Did you mean '
              '`min_overall`?',
          'The `assay.gate.coverage` key has no key `enabled`. Its keys are '
              '`min_on_new_lines`, `min_overall` and `small_change`.',
          'The `assay.gate.duplication` key has no key `min_overall`. Did you '
              'mean `max_overall`?',
          'The `assay.gate.duplication` key has no key `threshold`. Its keys '
              'are `max_on_new_lines`, `max_overall` and `small_change`.',
        ],
      );
      expect(
        configuration.gateConditions.minOverall.value,
        const Threshold.none(),
      );
      expect(
        configuration.gateConditions.maxDuplicationOverall.value,
        const Ceiling.none(),
      );
    });

    test('reports an assay.gate, an assay.gate.coverage and an '
        'assay.gate.duplication that is no map, '
        'and reads one that holds nothing as nothing written', () {
      List<String> errorsOf(String gate) => [
        for (final error in _read('''
include: package:assay_lints/core.yaml
assay:
  gate: $gate
''', files: preset).errors)
          '${error.key} ${error.kind.name}',
      ];

      expect(errorsOf('80'), ['assay.gate wrongType']);
      expect(errorsOf('{coverage: 80}'), ['assay.gate.coverage wrongType']);
      expect(errorsOf('{coverage: [80]}'), ['assay.gate.coverage wrongType']);
      expect(errorsOf('{duplication: 3}'), [
        'assay.gate.duplication wrongType',
      ]);
      expect(errorsOf('{duplication: }'), isEmpty);
      expect(errorsOf(''), isEmpty);
      expect(errorsOf('{coverage: }'), isEmpty);
      expect(errorsOf('{}'), isEmpty);
    });

    test('does not fail on advisory violations unless a file says so, from '
        'no file', () {
      final conditions = _read(
        'include: package:assay_lints/core.yaml',
        files: preset,
      ).gateConditions;

      expect(conditions.failOnAdvisory.value, isFalse);
      expect(conditions.failOnAdvisory.isDefault, isTrue);
    });

    test('takes fail_on_advisory as true or false, with the file it came '
        'from, the last file along the chain deciding, apart from the '
        'conditions on coverage and on duplication', () {
      Configuration read(String root, String team) => _read(
        '''
include: [package:assay_lints/core.yaml, config/team.yaml]
$root''',
        files: {...preset, 'config/team.yaml': team},
      );
      final team = Uri.parse('config/team.yaml');

      final fromTeam = read('', '''
assay:
  gate: {fail_on_advisory: true, coverage: {min_overall: 70}}
''');
      final overridden = read(
        '''
assay:
  gate:
    fail_on_advisory: false
''',
        '''
assay:
  gate: {fail_on_advisory: true}
''',
      );

      expect(fromTeam.errors, isEmpty);
      expect(fromTeam.gateConditions.failOnAdvisory.value, isTrue);
      expect(fromTeam.gateConditions.failOnAdvisory.file, team);
      expect(fromTeam.gateConditions.minOverall.value, const Threshold(70));
      expect(overridden.errors, isEmpty);
      expect(overridden.gateConditions.failOnAdvisory.value, isFalse);
      expect(overridden.gateConditions.failOnAdvisory.file, _root);
    });

    test('reports a fail_on_advisory that is not true or false as a value '
        'of the wrong type, and keeps the value in effect before it', () {
      final configuration = _read(
        '''
include: [package:assay_lints/core.yaml, config/team.yaml]
assay:
  gate:
    fail_on_advisory: "yes"
''',
        files: {
          ...preset,
          'config/team.yaml': '''
assay:
  gate: {fail_on_advisory: true}
''',
        },
      );
      List<String> errorsOf(String value) => [
        for (final error in _read('''
include: package:assay_lints/core.yaml
assay:
  gate:
    fail_on_advisory: $value
''', files: preset).errors)
          '${error.key} ${error.kind.name}',
      ];

      expect(
        [
          for (final error in configuration.errors)
            '${error.file} ${error.key} ${error.kind.name}',
        ],
        ['analysis_options.yaml assay.gate.fail_on_advisory wrongType'],
      );
      expect(
        configuration.errors.single.message,
        'The value has the wrong type: expected true or false.',
      );
      expect(configuration.gateConditions.failOnAdvisory.value, isTrue);
      expect(
        configuration.gateConditions.failOnAdvisory.file,
        Uri.parse('config/team.yaml'),
      );
      for (final value in ['1', '0', '~', '', '[true]', '{on: true}']) {
        expect(errorsOf(value), [
          'assay.gate.fail_on_advisory wrongType',
        ], reason: value);
      }
    });

    test('reports a misspelt fail_on_advisory with the key it is closest '
        'to, and does not take it', () {
      final configuration = _read('''
include: package:assay_lints/core.yaml
assay:
  gate:
    fail_on_advisories: true
''', files: preset);

      expect(
        [
          for (final error in configuration.errors)
            '${error.key} ${error.kind.name}',
        ],
        ['assay.gate.fail_on_advisories unknownKey'],
      );
      expect(
        configuration.errors.single.message,
        'The `assay.gate` key has no key `fail_on_advisories`. Did you mean '
        '`fail_on_advisory`?',
      );
      expect(configuration.gateConditions.failOnAdvisory.value, isFalse);
    });

    test('is a key the assay: key names among its keys', () {
      final error = _read('''
include: package:assay_lints/core.yaml
assay:
  gates: {coverage: {min_overall: 70}}
''', files: preset).errors.single;

      expect(error.key, 'assay.gates');
      expect(
        error.message,
        'The `assay:` key has no key `gates`. Its keys are `exclude`, '
        '`rules`, `cross_file`, `assets`, `project_files` and `gate`.',
      );
    });
  });
}

/// The text of a preset file that switches the three blocking rules on.
const _core = '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: true
      avoid_non_null_assertion: true
      no_placeholder_implementation: true
''';

/// The same file with the plugin loaded by path, as a development variant
/// of the preset loads it.
const _coreByPath = '''
plugins:
  assay:
    path: ../packages/assay
    diagnostics:
      avoid_dynamic: true
      avoid_non_null_assertion: true
      no_placeholder_implementation: true
''';

/// The address of the project's root options file in these tests.
final Uri _root = Uri.parse('analysis_options.yaml');

const _allowJsonMaps = BoolRuleParameter(
  name: 'allow_json_maps',
  defaultValue: true,
  description: 'Whether a map from strings to dynamic values is allowed.',
);

const _markers = StringListRuleParameter(
  name: 'markers',
  defaultValue: ['TODO', 'FIXME'],
  description: 'The marker words.',
);

const _allowFinal = BoolRuleParameter(
  name: 'allow_final',
  defaultValue: false,
  description: 'Whether a final variable is allowed.',
);

/// The known rules of these tests: three blocking rules and two advisory
/// ones, some with rule parameters of their own.
final RuleRegistry _rules = RuleRegistry(const [
  _KnownRule('avoid_dynamic', Tier.blocking, [_allowJsonMaps]),
  _KnownRule('avoid_non_null_assertion', Tier.blocking),
  _KnownRule('no_placeholder_implementation', Tier.blocking, [_markers]),
  _KnownRule('avoid_late', Tier.advisory, [_allowFinal]),
  _KnownRule('no_magic_number', Tier.advisory),
]);

/// Reads [text] as the project's root options file. [files] holds the text
/// of every file an `include:` can reach, by address; [asked] collects the
/// addresses the reader asks for.
Configuration _read(
  String text, {
  Map<String, String> files = const {},
  List<String>? asked,
}) => readConfiguration(
  optionsFile: _root,
  text: text,
  readIncluded: (address) {
    asked?.add(address.toString());
    return files[address.toString()];
  },
  rules: _rules,
);

List<String> _namesOf(Iterable<RuleConfiguration> rules) => [
  for (final rule in rules) rule.name,
];

final class _KnownRule extends Rule {
  const _KnownRule(this.name, this.tier, [this._own = const []]);

  @override
  final String name;

  @override
  final Tier tier;

  final List<RuleParameter<Object>> _own;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A test message.';

  @override
  String get howToFix => 'A test how-to-fix text.';

  @override
  RuleParameterSchema get parameterSchema => RuleParameterSchema(_own);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      const [];
}
