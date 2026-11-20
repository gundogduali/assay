import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay/src/plugin/configured_rule_parameters.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/workspace.dart';

/// The plugin adapter bound to the `assay:` key, in the analyzer host: the
/// rule under test is `avoid_dynamic`, and the project of each test adopts a
/// preset through a file that lies beside it.
void main() {
  const dynamicVariable = 'dynamic value = 1;\n';
  const jsonMap = 'Map<String, dynamic> decoded = {};\n';

  /// Runs [body] in a project whose root options file is [options]. The
  /// project can include the `core` preset as `../presets/core.yaml`; the
  /// file there holds [preset], which is the preset assay ships unless given.
  Future<void> inProject(
    String options,
    Future<void> Function(AnalyzerHost host) body, {
    String? preset,
  }) => inAnalyzerHost(
    const AvoidDynamic(),
    parameters: ConfiguredRuleParameters(ruleRegistry),
    (host) async {
      host
        ..newFile(
          '${p.posix.dirname(host.testPackageRootPath)}/presets/core.yaml',
          preset ?? _shippedCorePreset(),
        )
        ..writeOptions(options);
      await body(host);
    },
  );

  group('the plugin adapter, bound to the assay: key,', () {
    test('reports a rule that the adopted preset switches on, under the '
        "rule's default parameters", () async {
      await inProject('include: ../presets/core.yaml\n', (host) async {
        expect(await host.violationsAt('lib/a.dart', dynamicVariable), [
          isNotNull,
        ]);
        expect(await host.violationsAt('lib/b.dart', jsonMap), isEmpty);
      });
    });

    test('reports nothing for a rule the project switched off, in any '
        'file', () async {
      await inProject(
        '''
include: ../presets/core.yaml
assay:
  rules:
    avoid_dynamic: {enabled: false}
''',
        (host) async {
          for (final path in ['lib/a.dart', 'lib/src/b.dart', 'test/c.dart']) {
            expect(await host.violationsAt(path, dynamicVariable), isEmpty);
          }
        },
      );
    });

    test('reports nothing in a file that assay.exclude covers, and still '
        'reports beside it', () async {
      await inProject(
        '''
include: ../presets/core.yaml
assay:
  exclude: ["lib/legacy/**"]
''',
        (host) async {
          expect(
            await host.violationsAt('lib/legacy/old.dart', dynamicVariable),
            isEmpty,
          );
          expect(
            await host.violationsAt('lib/current.dart', dynamicVariable),
            hasLength(1),
          );
        },
      );
    });

    test("reports nothing in a file that the rule's own exclude covers, and "
        'still reports beside it', () async {
      await inProject(
        '''
include: ../presets/core.yaml
assay:
  rules:
    avoid_dynamic: {exclude: ["lib/interop/**"]}
''',
        (host) async {
          expect(
            await host.violationsAt('lib/interop/ffi.dart', dynamicVariable),
            isEmpty,
          );
          expect(
            await host.violationsAt('lib/current.dart', dynamicVariable),
            hasLength(1),
          );
        },
      );
    });

    test('reports nothing in a generated file, which assay.exclude covers '
        'by default', () async {
      await inProject('include: ../presets/core.yaml\n', (host) async {
        expect(
          await host.violationsAt('lib/model.g.dart', dynamicVariable),
          isEmpty,
        );
      });
    });

    test('hands the rule a rule parameter that the project sets', () async {
      await inProject(
        '''
include: ../presets/core.yaml
assay:
  rules:
    avoid_dynamic: {allow_json_maps: false}
''',
        (host) async {
          expect(await host.violationsAt('lib/a.dart', jsonMap), hasLength(1));
        },
      );
    });

    test('hands the rule a rule parameter that the preset sets', () async {
      await inProject(
        'include: ../presets/core.yaml\n',
        preset: _presetThatForbidsJsonMaps,
        (host) async {
          expect(await host.violationsAt('lib/a.dart', jsonMap), hasLength(1));
        },
      );
    });
  });

  group('the plugin adapter, on a configuration error,', () {
    test("falls back to the preset's value for the entry in error", () async {
      await inProject(
        '''
include: ../presets/core.yaml
assay:
  rules:
    avoid_dynamic: {allow_json_maps: sometimes}
''',
        preset: _presetThatForbidsJsonMaps,
        (host) async {
          expect(await host.violationsAt('lib/a.dart', jsonMap), hasLength(1));
        },
      );
    });

    test("falls back to the rule's default where no preset sets the entry in "
        'error', () async {
      await inProject(
        '''
include: ../presets/core.yaml
assay:
  rules:
    avoid_dynamic: {allow_json_maps: sometimes}
''',
        (host) async {
          expect(await host.violationsAt('lib/a.dart', jsonMap), isEmpty);
          expect(
            await host.violationsAt('lib/b.dart', dynamicVariable),
            hasLength(1),
          );
        },
      );
    });

    test('never switches a rule off because of it: not for an `enabled` of '
        'the wrong type, not for an unknown rule parameter, not for an '
        'unknown key', () async {
      for (final assay in [
        'rules: {avoid_dynamic: {enabled: "false"}}',
        'rules: {avoid_dynamic: {max: 3}, no_such_rule: {}}',
        'excluded: ["lib/**"]',
        'exclude: lib',
      ]) {
        await inProject('include: ../presets/core.yaml\nassay:\n  $assay\n', (
          host,
        ) async {
          expect(
            await host.violationsAt('lib/a.dart', dynamicVariable),
            hasLength(1),
            reason: assay,
          );
        });
      }
    });

    test('still applies the entries beside the one in error', () async {
      await inProject(
        '''
include: ../presets/core.yaml
assay:
  rules:
    avoid_dynamic: {enabled: false, max: 3}
''',
        (host) async {
          expect(
            await host.violationsAt('lib/a.dart', dynamicVariable),
            isEmpty,
          );
        },
      );
    });

    test('still reports where the include: cannot be read, so that no rule '
        'map is known to assay', () async {
      await inProject('include: ../presets/missing.yaml\n', (host) async {
        expect(
          await host.violationsAt('lib/a.dart', dynamicVariable),
          hasLength(1),
        );
      });
    });

    test('still reports in a project with no assay: key and no preset, '
        'where only the analyzer switched the rule on', () async {
      await inProject('', (host) async {
        expect(
          await host.violationsAt('lib/a.dart', dynamicVariable),
          hasLength(1),
        );
      });
    });
  });
}

/// The `core` preset as the `assay` package ships it.
String _shippedCorePreset() => File(
  p.join(workspacePackages()['assay'] ?? '', 'lib', 'core.yaml'),
).readAsStringSync();

/// A preset file that sets a rule parameter, as `recommended` and `strict`
/// set the limits.
const _presetThatForbidsJsonMaps = '''
plugins:
  assay:
    version: 0.1.0-dev
    diagnostics:
      avoid_dynamic: true

assay:
  rules:
    avoid_dynamic: {allow_json_maps: false}
''';
