import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay/src/plugin/configured_rule_parameters.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/workspace.dart';

/// The plugin adapter bound to the `assay:` key, in the analyzer host: the
/// rule under test is `avoid_dynamic`, and the project of each test has the
/// `assay_lints` package among its packages, whose `core` preset it adopts.
void main() {
  const dynamicVariable = 'dynamic value = 1;\n';
  const jsonMap = 'Map<String, dynamic> decoded = {};\n';

  /// Runs [body] in [project], once its files are written, with [rule] as
  /// the rule under test, in an analysis server that the SDK release [sdk]
  /// runs.
  Future<void> inProject(
    _Project project,
    Future<void> Function(AnalyzerHost host) body, {
    Rule rule = const AvoidDynamic(),
    SdkRelease? sdk = .running,
  }) => inAnalyzerHost(
    rule,
    parameters: ConfiguredRuleParameters(ruleRegistry, sdk: sdk),
    (host) async {
      if (project.withPresetPackage) {
        host.shipPreset('core', project.preset ?? _shippedCorePreset());
      }
      for (final MapEntry(key: path, value: text) in project.files.entries) {
        host.newFile(
          '${p.posix.dirname(host.testPackageRootPath)}/$path',
          text,
        );
      }
      host.writeOptions(project.options);
      await body(host);
    },
  );

  group('the plugin adapter, bound to the assay: key,', () {
    test('reports a rule that the adopted preset switches on, under the '
        "rule's default parameters", () async {
      await inProject(
        const _Project('include: package:assay_lints/core.yaml\n'),
        (host) async {
          expect(await host.violationsAt('lib/a.dart', dynamicVariable), [
            isNotNull,
          ]);
          expect(await host.violationsAt('lib/b.dart', jsonMap), isEmpty);
        },
      );
    });

    test('reports nothing for a rule the project switched off, in any '
        'file', () async {
      await inProject(
        const _Project('''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {enabled: false}
'''),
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
        const _Project('''
include: package:assay_lints/core.yaml
assay:
  exclude: ["lib/legacy/**"]
'''),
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
        const _Project('''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {exclude: ["lib/interop/**"]}
'''),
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

    test("reads a rule's exclude and assay.exclude from the root of a "
        'package below the project root as well: a directory that holds a '
        'pubspec', () async {
      await inProject(
        const _Project('''
include: package:assay_lints/core.yaml
assay:
  exclude: ["generated/**"]
  rules:
    avoid_dynamic: {exclude: ["test/**"]}
'''),
        (host) async {
          host.newFile(
            '${host.testPackageRootPath}/packages/member/pubspec.yaml',
            'name: member\n',
          );
          for (final path in [
            'test/a.dart',
            'packages/member/test/a.dart',
            'packages/member/generated/api.dart',
          ]) {
            expect(
              await host.violationsAt(path, dynamicVariable),
              isEmpty,
              reason: path,
            );
          }
          for (final path in [
            'packages/member/lib/a.dart',
            'packages/other/test/a.dart',
          ]) {
            expect(
              await host.violationsAt(path, dynamicVariable),
              hasLength(1),
              reason: path,
            );
          }
        },
      );
    });

    test('reports nothing in a generated file, which assay.exclude covers '
        'by default', () async {
      await inProject(
        const _Project('include: package:assay_lints/core.yaml\n'),
        (host) async {
          expect(
            await host.violationsAt('lib/model.g.dart', dynamicVariable),
            isEmpty,
          );
        },
      );
    });

    test('reports nothing in a file that declares itself generated code in '
        'its leading comment, whatever its name and whatever assay.exclude '
        'holds, and still reports in the same code without the '
        'header', () async {
      const suppressed = '\n// ignore_for_file: some_lint\n\n$dynamicVariable';
      const generated =
          '// GENERATED CODE - DO NOT MODIFY BY HAND\n$suppressed';
      const written = '// The model.\n$suppressed';
      for (final options in [
        'include: package:assay_lints/core.yaml\n',
        'include: package:assay_lints/core.yaml\nassay:\n  exclude: []\n',
      ]) {
        for (final rule in const <Rule>[
          AvoidDynamic(),
          SuppressionRequiresJustification(),
        ]) {
          await inProject(_Project(options), rule: rule, (host) async {
            expect(
              await host.violationsAt('lib/model.mapper.dart', generated),
              isEmpty,
              reason: '${rule.name}\n$options',
            );
            expect(
              await host.violationsAt('lib/model.dart', written),
              hasLength(1),
              reason: '${rule.name}\n$options',
            );
          });
        }
      }
    });

    test('hands the rule a rule parameter that the project sets', () async {
      await inProject(
        const _Project('''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {allow_json_maps: false}
'''),
        (host) async {
          expect(await host.violationsAt('lib/a.dart', jsonMap), hasLength(1));
        },
      );
    });

    test('hands the rule a rule parameter that the preset sets', () async {
      await inProject(
        const _Project(
          'include: package:assay_lints/core.yaml\n',
          preset: _presetThatForbidsJsonMaps,
        ),
        (host) async {
          expect(await host.violationsAt('lib/a.dart', jsonMap), hasLength(1));
        },
      );
    });
  });

  group('the configuration that the plugin adapter reads in the analyzer '
      'host', () {
    /// The configuration of the project of [host], read as the adapter
    /// reads it: through the session that analyzes a file of the project.
    Future<Configuration> configurationIn(AnalyzerHost host) async {
      final file = host.newFile(
        '${host.testPackageRootPath}/lib/a.dart',
        dynamicVariable,
      );
      final session = (await host.resolveFile(file.path)).session;
      return optionsFilesOf(session).readConfiguration(ruleRegistry);
    }

    test('takes the development variant of a preset as that preset: it '
        'compares it with the preset the assay_lints package of the project '
        'ships, which the analyzer resolves for it', () async {
      await inProject(
        _Project(
          'include: ../presets/core.yaml\n',
          files: {'presets/core.yaml': _developmentVariantOfCore()},
        ),
        (host) async {
          final configuration = await configurationIn(host);

          expect(configuration.errors, isEmpty);
          expect(configuration.preset?.preset, Preset.core);
          expect(configuration.preset?.isDevelopmentVariant, isTrue);
          expect(configuration.rule('avoid_dynamic')?.isOn, isTrue);
        },
      );
    });

    test('reads assay.project_files without an error, a check switched off '
        'there among them, and the rules judge as before', () async {
      await inProject(
        const _Project('''
include: package:assay_lints/core.yaml
assay:
  project_files:
    debuggable_app: false
    cleartext_traffic_allowed: {allowed_hosts: [printer.lan]}
'''),
        (host) async {
          final configuration = await configurationIn(host);

          expect(configuration.errors, isEmpty);
          expect(
            configuration
                .projectFileCheck(ProjectFileCheck.debuggableApp)
                .enabled
                .value,
            isFalse,
          );
          expect(await host.violationsAt('lib/b.dart', dynamicVariable), [
            isNotNull,
          ]);
        },
      );
    });

    test('is in error for a hand-written file named like the preset, and '
        'for a development variant in a project without the assay_lints '
        'package', () async {
      await inProject(
        _Project(
          'include: [package:assay_lints/core.yaml, ../config/core.yaml]\n',
          files: {
            'config/core.yaml': _developmentVariantOfCore().replaceFirst(
              'avoid_dynamic: true',
              'avoid_dynamic: false',
            ),
          },
        ),
        (host) async {
          final configuration = await configurationIn(host);

          expect(configuration.errors.map((error) => error.kind), [
            ConfigurationErrorKind.pluginEntryOutsidePreset,
          ]);
          expect(configuration.rule('avoid_dynamic')?.isOn, isTrue);
        },
      );
      await inProject(
        _Project(
          'include: ../presets/core.yaml\n',
          withPresetPackage: false,
          files: {'presets/core.yaml': _developmentVariantOfCore()},
        ),
        (host) async {
          final configuration = await configurationIn(host);

          expect(configuration.errors.map((error) => error.kind), [
            ConfigurationErrorKind.presetNotComparable,
          ]);
          expect(configuration.rulesOff, isEmpty);
        },
      );
    });
  });

  group('the plugin adapter, on a configuration error,', () {
    test("falls back to the preset's value for the entry in error", () async {
      await inProject(
        const _Project('''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {allow_json_maps: sometimes}
''', preset: _presetThatForbidsJsonMaps),
        (host) async {
          expect(await host.violationsAt('lib/a.dart', jsonMap), hasLength(1));
        },
      );
    });

    test("falls back to the rule's default where no preset sets the entry in "
        'error', () async {
      await inProject(
        const _Project('''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {allow_json_maps: sometimes}
'''),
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
        await inProject(
          _Project(
            'include: package:assay_lints/core.yaml\nassay:\n  $assay\n',
          ),
          (host) async {
            expect(
              await host.violationsAt('lib/a.dart', dynamicVariable),
              hasLength(1),
              reason: assay,
            );
          },
        );
      }
    });

    test('still applies the entries beside the one in error', () async {
      await inProject(
        const _Project('''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {enabled: false, max: 3}
'''),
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
      await inProject(const _Project('include: ../presets/missing.yaml\n'), (
        host,
      ) async {
        expect(
          await host.violationsAt('lib/a.dart', dynamicVariable),
          hasLength(1),
        );
      });
    });

    test('judges under the development variant of a preset, included by '
        'path, as under the preset', () async {
      await inProject(
        _Project(
          '''
include: ../presets/core.yaml
assay:
  rules:
    avoid_dynamic: {allow_json_maps: false, exclude: ["lib/interop/**"]}
''',
          files: {'presets/core.yaml': _developmentVariantOfCore()},
        ),
        (host) async {
          expect(await host.violationsAt('lib/a.dart', jsonMap), hasLength(1));
          expect(
            await host.violationsAt('lib/interop/ffi.dart', dynamicVariable),
            isEmpty,
          );
        },
      );
    });

    test('never switches a rule off because of a plugins.assay entry '
        'outside a preset: not for a hand-written file named like the '
        "preset, not for an entry in the project's own file, with a preset "
        'or with none', () async {
      const entry = '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
''';
      for (final options in [
        'include: [package:assay_lints/core.yaml, ../config/core.yaml]\n',
        'include: ../config/core.yaml\n',
        'include: package:assay_lints/core.yaml\n$entry',
        entry,
      ]) {
        await inProject(_Project(options, files: {'config/core.yaml': entry}), (
          host,
        ) async {
          expect(
            await host.violationsAt('lib/a.dart', dynamicVariable),
            hasLength(1),
            reason: options,
          );
        });
      }
    });

    test('still reports, and still applies the assay: key, where the '
        'preset that a development variant is compared with cannot be '
        'read: the project has no assay_lints package', () async {
      await inProject(
        _Project(
          '''
include: ../presets/core.yaml
assay:
  rules:
    avoid_dynamic: {exclude: ["lib/interop/**"]}
''',
          withPresetPackage: false,
          files: {'presets/core.yaml': _developmentVariantOfCore()},
        ),
        (host) async {
          expect(
            await host.violationsAt('lib/a.dart', dynamicVariable),
            hasLength(1),
          );
          expect(
            await host.violationsAt('lib/interop/ffi.dart', dynamicVariable),
            isEmpty,
          );
        },
      );
    });

    test('still reports in a project with no assay: key and no preset, '
        'where only the analyzer switched the rule on', () async {
      await inProject(const _Project(''), (host) async {
        expect(
          await host.violationsAt('lib/a.dart', dynamicVariable),
          hasLength(1),
        );
      });
    });
  });

  group('the plugin adapter, bound to the assay: key, for a rule that '
      'leaves its places to an SDK lint,', () {
    const rule = NullGuardedSpread();
    const spread =
        'List<int> all(List<int>? extra) => [\n'
        '  if (extra != null) ...extra,\n'
        '];\n';
    const adopting = 'include: package:assay_lints/core.yaml\n';
    const inError =
        '${adopting}assay:\n'
        '  rules:\n'
        '    no_such_rule: {}\n';

    test('reports nothing where the SDK that runs the analysis server '
        'reports the lint and the preset switches it on', () async {
      await inProject(
        const _Project(adopting, preset: _presetWithTheLint),
        rule: rule,
        sdk: const SdkRelease(3, 12),
        (host) async {
          expect(await host.violationsAt('lib/a.dart', spread), isEmpty);
        },
      );
    });

    test('reports where the SDK is a release before the lint reports the '
        'defect, where the options leave the lint off or ignore it, under a '
        'configuration in error, and where no SDK is said to run', () async {
      final where = <(String, String, SdkRelease?)>[
        (adopting, _presetWithTheLint, const SdkRelease(3, 11)),
        (adopting, _presetWithoutTheLint, const SdkRelease(3, 14)),
        (adopting, _presetIgnoringTheLint, const SdkRelease(3, 14)),
        (inError, _presetWithTheLint, const SdkRelease(3, 14)),
        (adopting, _presetWithTheLint, null),
      ];
      for (final (options, preset, sdk) in where) {
        await inProject(
          _Project(options, preset: preset),
          rule: rule,
          sdk: sdk,
          (host) async {
            expect(
              await host.violationsAt('lib/a.dart', spread),
              hasLength(1),
              reason: '$sdk\n$options$preset',
            );
          },
        );
      }
    });
  });
}

/// The `core` preset as the `assay_lints` package ships it.
/// The project of a test: its root options file is [options], and it has
/// the `assay_lints` package among its packages, so that it can include the
/// `core` preset as `package:assay_lints/core.yaml`.
final class _Project {
  const _Project(
    this.options, {
    this.preset,
    this.withPresetPackage = true,
    this.files = const {},
  });

  /// The text of the root options file.
  final String options;

  /// What the file of the `core` preset in the `assay_lints` package holds:
  /// the shipped preset when it is `null`.
  final String? preset;

  /// Whether the project has the `assay_lints` package among its packages.
  final bool withPresetPackage;

  /// The text of further options files, each by its path relative to the
  /// directory above the project root.
  final Map<String, String> files;
}

String _shippedCorePreset() => File(
  p.join(workspacePackages()[Preset.package] ?? '', 'lib', 'core.yaml'),
).readAsStringSync();

/// The development variant of the `core` preset, as this repository holds
/// it.
String _developmentVariantOfCore() => File(
  p.join(workspaceRoot(), 'development_variants', 'core.yaml'),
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

/// A preset file that switches on the one rule `null_guarded_spread`, and
/// the SDK lint `use_null_aware_elements` beside it.
const _presetWithTheLint = '''
plugins:
  assay:
    version: 0.1.0-dev
    diagnostics:
      null_guarded_spread: true

linter:
  rules:
    - use_null_aware_elements
''';

/// [_presetWithTheLint] with the lint given the severity `ignore`.
const _presetIgnoringTheLint =
    '''
$_presetWithTheLint
analyzer:
  errors:
    use_null_aware_elements: ignore
''';

/// A preset file that switches on the one rule `null_guarded_spread`, and
/// no SDK lint.
const _presetWithoutTheLint = '''
plugins:
  assay:
    version: 0.1.0-dev
    diagnostics:
      null_guarded_spread: true
''';
