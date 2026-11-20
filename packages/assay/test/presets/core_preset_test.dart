import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../support/workspace.dart';

void main() {
  final assayRoot = workspacePackages()['assay'] ?? '';
  final presetFile = File(p.join(assayRoot, 'lib', 'core.yaml'));
  final variantFile = File(
    p.join(workspaceRoot(), 'development_variants', 'core.yaml'),
  );
  final blockingRules = [
    for (final rule in ruleRegistry.rules)
      if (rule.tier == Tier.blocking) rule.name,
  ];

  group('the core preset', () {
    final preset = _read(presetFile);

    test('is the file a project includes as package:assay/core.yaml', () {
      expect(presetFile.existsSync(), isTrue);
    });

    test('switches on exactly the blocking rules of the rule registry', () {
      expect(blockingRules, isNotEmpty);
      expect(_at(preset, ['plugins', 'assay', 'diagnostics']), {
        for (final rule in blockingRules) rule: true,
      });
    });

    test('pins the plugin to the version of the assay package it ships '
        'in', () {
      expect(
        _at(preset, ['plugins', 'assay', 'version']),
        readPubspec(assayRoot)['version'],
      );
      expect(_at(preset, ['plugins', 'assay']), isNot(contains('path')));
    });

    test('switches on no SDK lint, and switches document_ignores off '
        'explicitly', () {
      expect(_at(preset, ['linter', 'rules']), {'document_ignores': false});
    });

    test('holds nothing else: no other plugin, no analyzer setting, no '
        'include, no rule parameter', () {
      expect(preset.keys, unorderedEquals(['plugins', 'linter']));
      expect(_at(preset, ['plugins']), hasLength(1));
      expect(
        (_at(preset, ['plugins', 'assay'])! as Map).keys,
        unorderedEquals(['version', 'diagnostics']),
      );
      expect(_at(preset, ['linter']), hasLength(1));
    });

    test('is read as the adopted preset core, with every blocking rule on '
        'and no configuration error', () {
      final configuration = _readProject(
        'include: package:assay/core.yaml\n',
        files: {'package:assay/core.yaml': presetFile.readAsStringSync()},
      );

      expect(configuration.errors, isEmpty);
      expect(configuration.preset?.preset, Preset.core);
      expect(configuration.preset?.isDevelopmentVariant, isFalse);
      expect(configuration.rulesOn.map((rule) => rule.name), blockingRules);
      expect(configuration.rulesOff, isEmpty);
    });
  });

  group('the development variant of the core preset', () {
    final preset = _read(presetFile);
    final variant = _read(variantFile);

    // The comparison is the configuration reader's own: it takes a file as
    // the development variant of a preset exactly when this holds.
    test('equals the preset apart from the source of the plugin', () {
      expect(withoutPluginSource(variant), withoutPluginSource(preset));
      expect(
        sameContent(withoutPluginSource(variant), withoutPluginSource(preset)),
        isTrue,
      );
      expect(sameContent(variant, preset), isFalse);
    });

    test('loads the plugin by path, from the assay package of this '
        'repository, and by nothing else', () {
      final path = _at(variant, ['plugins', 'assay', 'path']);

      expect(path, isA<String>());
      expect(
        p.normalize(p.join(variantFile.parent.path, path! as String)),
        p.normalize(assayRoot),
      );
      expect(
        (_at(variant, ['plugins', 'assay'])! as Map).keys,
        unorderedEquals(['path', 'diagnostics']),
      );
    });

    test('keeps the file name of the preset, by which the configuration '
        'reader knows it', () {
      expect(p.basename(variantFile.path), p.basename(presetFile.path));
    });

    test('is in no package of the workspace, so no package publishes it', () {
      final packages = workspacePackages();

      expect(packages.keys, containsAll(['assay', 'assay_cli']));
      for (final root in packages.values) {
        expect(p.isWithin(root, variantFile.path), isFalse, reason: root);
      }
      // The workspace itself, which the variant is in, is published nowhere.
      expect(readPubspec(workspaceRoot())['publish_to'], 'none');
    });

    test('is read as the adopted preset core in its development variant, '
        'with the same rules on and no configuration error', () {
      final configuration = _readProject(
        'include: ../development_variants/core.yaml\n',
        files: {
          'package:assay/core.yaml': presetFile.readAsStringSync(),
          '../development_variants/core.yaml': variantFile.readAsStringSync(),
        },
      );

      expect(configuration.errors, isEmpty);
      expect(configuration.preset?.preset, Preset.core);
      expect(configuration.preset?.isDevelopmentVariant, isTrue);
      expect(
        configuration.ruleMapFile,
        Uri.parse('../development_variants/core.yaml'),
      );
      expect(configuration.rulesOn.map((rule) => rule.name), blockingRules);
    });

    test("is not replaced by a plugins.assay entry in the project's own "
        'file: that entry stays a configuration error', () {
      for (final address in [
        'package:assay/core.yaml',
        '../development_variants/core.yaml',
      ]) {
        final configuration = _readProject(
          '''
include: $address
plugins:
  assay:
    path: ../packages/assay
    diagnostics:
      avoid_dynamic: true
''',
          files: {
            'package:assay/core.yaml': presetFile.readAsStringSync(),
            '../development_variants/core.yaml': variantFile.readAsStringSync(),
          },
        );

        expect(
          configuration.errors.map((error) => (error.kind, error.key)),
          [(ConfigurationErrorKind.pluginEntryOutsidePreset, 'plugins.assay')],
          reason: address,
        );
        expect(
          configuration.rulesOn.map((rule) => rule.name),
          blockingRules,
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
        text.replaceFirst(lintOff, '$lintOff\n    avoid_print: true'),
      ]) {
        final configuration = _readProject(
          'include: ../development_variants/core.yaml\n',
          files: {
            'package:assay/core.yaml': presetFile.readAsStringSync(),
            '../development_variants/core.yaml': changed,
          },
        );

        expect(
          configuration.errors.map((error) => (error.kind, '${error.file}')),
          [
            (
              ConfigurationErrorKind.pluginEntryOutsidePreset,
              '../development_variants/core.yaml',
            ),
          ],
        );
        expect(configuration.preset, isNull);
        expect(configuration.rulesOn, isEmpty);
      }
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

/// Reads [text] as the root options file of a project, in memory. [files]
/// holds the text of every file an `include:` can reach, by address.
Configuration _readProject(String text, {required Map<String, String> files}) =>
    readConfiguration(
      optionsFile: Uri.parse('analysis_options.yaml'),
      text: text,
      readIncluded: (address) => files['$address'],
      rules: ruleRegistry,
    );
