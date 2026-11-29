/// Which changes a change made to the configuration: the comparison of two
/// configurations as the configuration reader gives them, in memory.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

/// The preset files of the project of these tests, by their addresses: a
/// core preset with the blocking rules, a recommended preset that holds
/// one rule more and gives a rule parameter another value, and a strict
/// preset that names SDK lints besides, one of them through a file it
/// includes, and gives a diagnostic a severity.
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
  'package:assay_lints/strict.yaml': '''
include: sdk_lints.yaml
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: true
      avoid_non_null_assertion: true
analyzer:
  errors:
    unused_import: error
linter:
  rules:
    - avoid_print
    - unawaited_futures
''',
  'package:assay_lints/sdk_lints.yaml': '''
linter:
  rules:
    prefer_final_locals: true
''',
};

const _adoptsCore = 'include: package:assay_lints/core.yaml\n';

const _adoptsStrict = 'include: package:assay_lints/strict.yaml\n';

/// The address of the options file of the project named [name].
String _inProject(String name) => 'file:///project/$name';

/// The configuration of a project whose root options file holds [text],
/// and that has the options files [files] besides, each by its address. A
/// file among them at the address of a preset is in place of that preset.
Configuration _read(String text, [Map<String, String> files = const {}]) =>
    readConfiguration(
      optionsFile: Uri.parse(_inProject('analysis_options.yaml')),
      text: text,
      readIncluded: (address) => files['$address'] ?? _presets['$address'],
      rules: ruleRegistry,
    );

/// The changes between the configuration of [before] and the one of
/// [after], two texts of the root options file, each as
/// `<key>: <before> -> <after>`. The project has the options files
/// [filesBefore] besides before the change, and [filesAfter] after it,
/// which are the same ones where only [filesBefore] is given.
List<String> _changes({
  required String before,
  required String after,
  Map<String, String> filesBefore = const {},
  Map<String, String>? filesAfter,
}) => [
  for (final change in configurationChangesBetween(
    _read(before, filesBefore),
    _read(after, filesAfter ?? filesBefore),
  ))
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

    test('name no switch of a rule that the adopted preset does not hold, '
        'which switches nothing, and name it where the preset that is '
        'adopted with it holds the rule', () {
      const offOutsideThePreset =
          'assay:\n  rules:\n    no_placeholder_implementation: false\n';
      const recommended = 'include: package:assay_lints/recommended.yaml\n';

      expect(
        _changes(
          before: _adoptsCore,
          after: '$_adoptsCore$offOutsideThePreset',
        ),
        isEmpty,
      );
      expect(
        _changes(
          before: '$_adoptsCore$offOutsideThePreset',
          after: _adoptsCore,
        ),
        isEmpty,
      );
      expect(
        _changes(
          before: _adoptsCore,
          after: '$recommended$offOutsideThePreset',
        ),
        contains(
          'assay.rules.no_placeholder_implementation.enabled: true -> false',
        ),
      );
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

    test('name a rule parameter that is a map where an entry of it was '
        'added, changed or taken away, and not where the map holds the same '
        'entries as before, in whatever order', () {
      String disposing(String entries) =>
          '''
$_adoptsCore
assay:
  rules:
    dispose_owned_resources: {extra_disposables: {$entries}}
''';
      const key = 'assay.rules.dispose_owned_resources.extra_disposables';
      final written = disposing('Cache: close, Pool: shutDown');

      expect(_changes(before: written, after: written), isEmpty);
      expect(
        _changes(
          before: written,
          after: disposing('Pool: shutDown, Cache: close'),
        ),
        isEmpty,
      );
      expect(_changes(before: _adoptsCore, after: disposing('Cache: close')), [
        '$key: {} -> {Cache: close}',
      ]);
      expect(_changes(before: written, after: disposing('Cache: close')), [
        '$key: {Cache: close, Pool: shutDown} -> {Cache: close}',
      ]);
      expect(
        _changes(
          before: written,
          after: disposing('Cache: close, Pool: release'),
        ),
        [
          '$key: {Cache: close, Pool: shutDown} -> '
              '{Cache: close, Pool: release}',
        ],
      );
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

    test('name a path glob of `analyzer.exclude` that moved to a file in '
        'another directory, from where it is read now: behind the way '
        'from the project root to that directory', () {
      const pattern = 'analyzer:\n  exclude: ["gen/**"]\n';

      expect(
        _changes(
          before: '$_adoptsCore$pattern',
          after:
              'include:\n  - package:assay_lints/core.yaml\n'
              '  - ../wide.yaml\n',
          filesBefore: {'file:///wide.yaml': pattern},
        ),
        ['analyzer.exclude: [gen/**] -> [../gen/**]'],
      );
      expect(
        _changes(
          before: '$_adoptsCore$pattern',
          after:
              'include:\n  - package:assay_lints/core.yaml\n'
              '  - tool/options.yaml\n  - package:shared/all.yaml\n',
          filesBefore: {
            _inProject('tool/options.yaml'): pattern,
            'package:shared/all.yaml': pattern,
          },
        ),
        ['analyzer.exclude: [gen/**] -> [tool/gen/**, package:shared/gen/**]'],
      );
    });

    test('and none for one that moved to a file in the same directory', () {
      const pattern = 'analyzer:\n  exclude: ["gen/**"]\n';

      expect(
        _changes(
          before: '$_adoptsCore$pattern',
          after:
              'include:\n  - package:assay_lints/core.yaml\n'
              '  - shared.yaml\n',
          filesBefore: {_inProject('shared.yaml'): pattern},
        ),
        isEmpty,
      );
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

    test('name a change of min_tokens and min_lines of duplicated_code, '
        'each as its number, after the keys of the four other checks, and '
        'none for a key written at its default', () {
      const tuned =
          '''
$_adoptsCore
assay:
  cross_file:
    duplicated_code:
      min_tokens: 150
      min_lines: 10
      exclude: ["lib/legacy/**"]
    unused_code: false
''';

      expect(_changes(before: _adoptsCore, after: tuned), [
        'assay.cross_file.unused_code.enabled: true -> false',
        'assay.cross_file.duplicated_code.exclude: [] -> [lib/legacy/**]',
        'assay.cross_file.duplicated_code.min_tokens: 100 -> 150',
      ]);
      expect(_changes(before: tuned, after: tuned.replaceFirst('150', '120')), [
        'assay.cross_file.duplicated_code.min_tokens: 150 -> 120',
      ]);
      expect(
        _changes(
          before: _adoptsCore,
          after:
              '''
$_adoptsCore
assay:
  cross_file:
    duplicated_code: {min_tokens: 100, min_lines: 10}
''',
        ),
        isEmpty,
      );
    });

    test('name duplicated_code switched off, in either form, as the switch '
        'of the check alone', () {
      for (final entry in ['false', '{enabled: false}']) {
        expect(
          _changes(
            before: _adoptsCore,
            after:
                '''
$_adoptsCore
assay:
  cross_file:
    duplicated_code: $entry
''',
          ),
          ['assay.cross_file.duplicated_code.enabled: true -> false'],
          reason: entry,
        );
      }
    });

    test('name an asset check that was switched off or on, in either '
        'form, and a change of its `exclude`', () {
      const off =
          '''
$_adoptsCore
assay:
  assets:
    unused_assets: {exclude: ["assets/flags/**"]}
    missing_asset_variants: false
''';

      expect(_changes(before: _adoptsCore, after: off), [
        'assay.assets.unused_assets.exclude: [] -> [assets/flags/**]',
        'assay.assets.missing_asset_variants.enabled: true -> false',
      ]);
      expect(_changes(before: off, after: _adoptsCore), [
        'assay.assets.unused_assets.exclude: [assets/flags/**] -> []',
        'assay.assets.missing_asset_variants.enabled: false -> true',
      ]);
    });

    test('name a project-file check that was switched off, in either form, '
        'each as one change, and a change of its `exclude` and of its own '
        'keys, after the asset checks', () {
      for (final entry in ['false', '{enabled: false}']) {
        expect(
          _changes(
            before: _adoptsCore,
            after:
                '''
$_adoptsCore
assay:
  project_files:
    secret_in_shipped_file: $entry
''',
          ),
          ['assay.project_files.secret_in_shipped_file.enabled: true -> false'],
          reason: entry,
        );
      }
      const tuned =
          '''
$_adoptsCore
assay:
  assets:
    unused_assets: false
  project_files:
    debuggable_app: {exclude: ["android/app/src/release/**"]}
    cleartext_traffic_allowed: {allowed_hosts: [printer.lan]}
''';

      expect(_changes(before: _adoptsCore, after: tuned), [
        'assay.assets.unused_assets.enabled: true -> false',
        'assay.project_files.cleartext_traffic_allowed.allowed_hosts: '
            '[] -> [printer.lan]',
        'assay.project_files.debuggable_app.exclude: [] -> '
            '[android/app/src/release/**]',
      ]);
    });

    test('name a change of the limits and the image extensions of '
        'oversized_assets, each as an options file writes it', () {
      const tuned =
          '''
$_adoptsCore
assay:
  assets:
    oversized_assets:
      max_kb: {1x: 500, 2x: 1200, 3x: 1500}
      image_extensions: [png, svg]
''';
      const same =
          '''
$_adoptsCore
assay:
  assets:
    oversized_assets:
      max_kb: {1.0x: 500, 2.0x: 1000, 3.0x: 1500}
''';

      expect(_changes(before: _adoptsCore, after: tuned), [
        'assay.assets.oversized_assets.max_kb: '
            '{1.0x: 500, 2.0x: 1000, 3.0x: 1500} -> '
            '{1.0x: 500, 2.0x: 1200, 3.0x: 1500}',
        'assay.assets.oversized_assets.image_extensions: '
            '[png, jpg, jpeg, gif, webp, bmp, wbmp] -> [png, svg]',
      ]);
      expect(_changes(before: _adoptsCore, after: same), isEmpty);
      expect(
        _changes(before: tuned, after: tuned.replaceAll('1x: 500, ', '')),
        isEmpty,
        reason:
            'the limits are laid over the default resolution by '
            'resolution, so naming a default one changes nothing',
      );
    });

    test('name a change of the variants of missing_asset_variants, each '
        'resolution as 2.0x, and none for the same variants written '
        'otherwise', () {
      const tuned =
          '''
$_adoptsCore
assay:
  assets:
    missing_asset_variants:
      variants: [3x]
''';
      const same =
          '''
$_adoptsCore
assay:
  assets:
    missing_asset_variants:
      variants: [3.0x, 2x]
''';

      expect(_changes(before: _adoptsCore, after: tuned), [
        'assay.assets.missing_asset_variants.variants: [2.0x, 3.0x] -> [3.0x]',
      ]);
      expect(_changes(before: _adoptsCore, after: same), isEmpty);
    });

    test('name a gate condition on coverage that was written, changed or '
        'taken away, and a change of the small change, each percent as its '
        'number and no condition as no value, after the asset checks', () {
      const written =
          '''
$_adoptsCore
assay:
  gate:
    coverage: {min_on_new_lines: 80, min_overall: 70}
''';
      const changed =
          '''
$_adoptsCore
assay:
  gate:
    coverage: {min_on_new_lines: 72.5, min_overall: 70.0, small_change: 50}
  assets:
    unused_assets: false
''';

      expect(_changes(before: _adoptsCore, after: written), [
        'assay.gate.coverage.min_on_new_lines: null -> 80',
        'assay.gate.coverage.min_overall: null -> 70',
      ]);
      expect(_changes(before: written, after: changed), [
        'assay.assets.unused_assets.enabled: true -> false',
        'assay.gate.coverage.min_on_new_lines: 80 -> 72.5',
        'assay.gate.coverage.small_change: 20 -> 50',
      ]);
      expect(_changes(before: written, after: _adoptsCore), [
        'assay.gate.coverage.min_on_new_lines: 80 -> null',
        'assay.gate.coverage.min_overall: 70 -> null',
      ]);
    });

    test('name fail_on_advisory that was switched on or off, before the '
        'gate conditions on coverage', () {
      const on =
          '''
$_adoptsCore
assay:
  gate:
    fail_on_advisory: true
''';
      const onWithCoverage =
          '''
$_adoptsCore
assay:
  gate:
    fail_on_advisory: true
    coverage: {min_overall: 70}
''';
      const offAsWritten =
          '''
$_adoptsCore
assay:
  gate:
    fail_on_advisory: false
''';

      expect(_changes(before: _adoptsCore, after: on), [
        'assay.gate.fail_on_advisory: false -> true',
      ]);
      expect(_changes(before: offAsWritten, after: onWithCoverage), [
        'assay.gate.fail_on_advisory: false -> true',
        'assay.gate.coverage.min_overall: null -> 70',
      ]);
      expect(_changes(before: on, after: _adoptsCore), [
        'assay.gate.fail_on_advisory: true -> false',
      ]);
      expect(_changes(before: _adoptsCore, after: offAsWritten), isEmpty);
    });

    test('name a gate condition on duplication that was written, changed or '
        'taken away, and a change of its small change, each ceiling as its '
        'number and no condition as no value, after those on coverage', () {
      const written =
          '''
$_adoptsCore
assay:
  gate:
    duplication: {max_on_new_lines: 3, max_overall: 5}
''';
      const changed =
          '''
$_adoptsCore
assay:
  gate:
    duplication: {max_on_new_lines: 4.5, max_overall: 5.0, small_change: 50}
    coverage: {min_overall: 70}
''';

      expect(_changes(before: _adoptsCore, after: written), [
        'assay.gate.duplication.max_on_new_lines: null -> 3',
        'assay.gate.duplication.max_overall: null -> 5',
      ]);
      expect(_changes(before: written, after: changed), [
        'assay.gate.coverage.min_overall: null -> 70',
        'assay.gate.duplication.max_on_new_lines: 3 -> 4.5',
        'assay.gate.duplication.small_change: 20 -> 50',
      ]);
      expect(_changes(before: written, after: _adoptsCore), [
        'assay.gate.duplication.max_on_new_lines: 3 -> null',
        'assay.gate.duplication.max_overall: 5 -> null',
      ]);
    });

    test('name a raised and a lowered ceiling of the overall duplication '
        'each as one change, with the number before and the number '
        'after', () {
      const three =
          '''
$_adoptsCore
assay:
  gate:
    duplication:
      max_overall: 3
''';
      final eight = three.replaceFirst('3', '8');

      for (final (before, after, was, now) in [
        (three, eight, 3, 8),
        (eight, three, 8, 3),
      ]) {
        final changes = configurationChangesBetween(
          _read(before),
          _read(after),
        );

        expect(changes, hasLength(1));
        expect(changes.single.key, 'assay.gate.duplication.max_overall');
        expect(changes.single.before, was);
        expect(changes.single.after, now);
      }
    });

    test('name a lowered threshold of the new lines as one change, with '
        'the number before and the number after', () {
      const before =
          '''
$_adoptsCore
assay:
  gate:
    coverage:
      min_on_new_lines: 80
''';

      final changes = configurationChangesBetween(
        _read(before),
        _read(before.replaceFirst('80', '40')),
      );

      expect(changes, hasLength(1));
      expect(changes.single.key, 'assay.gate.coverage.min_on_new_lines');
      expect(changes.single.before, 80);
      expect(changes.single.after, 40);
    });

    test('name no gate condition that a file outside the project writes '
        'the same way as the project wrote it before', () {
      final team = {
        _inProject('team.yaml'): '''
assay:
  gate:
    coverage: {min_overall: 70}
''',
      };

      expect(
        _changes(
          before:
              '''
$_adoptsCore
assay:
  gate:
    coverage: {min_overall: 70}
''',
          after: 'include: [package:assay_lints/core.yaml, team.yaml]\n',
          filesBefore: team,
        ),
        isEmpty,
      );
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
      // The change switches the rule off and on again: what is compared is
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

  group('the changes between two configurations name an SDK lint', () {
    const printOn =
        '''
$_adoptsCore
linter:
  rules:
    - avoid_print
    - unawaited_futures
''';

    test('that was switched off, and one that was switched on again, by '
        'its name under `linter.rules`', () {
      const printOff =
          '''
$_adoptsCore
linter:
  rules:
    - unawaited_futures
''';

      expect(_changes(before: printOn, after: printOff), [
        'linter.rules.avoid_print: true -> false',
      ]);
      expect(_changes(before: printOff, after: printOn), [
        'linter.rules.avoid_print: false -> true',
      ]);
      final change = configurationChangesBetween(
        _read(printOn),
        _read(printOff),
      ).single;
      expect(change.before, isTrue);
      expect(change.after, isFalse);
    });

    test('alike in the two forms of `linter.rules`: a name in a list is '
        'one a map switches on, and a name a map switches off is one no '
        'list holds', () {
      const asMap =
          '''
$_adoptsCore
linter:
  rules:
    avoid_print: true
    unawaited_futures: true
''';
      const offInMap =
          '''
$_adoptsCore
linter:
  rules:
    avoid_print: false
    unawaited_futures: true
''';
      const notInList =
          '''
$_adoptsCore
linter:
  rules:
    - unawaited_futures
''';

      expect(_changes(before: printOn, after: asMap), isEmpty);
      expect(_changes(before: offInMap, after: notInList), isEmpty);
      expect(_changes(before: printOn, after: offInMap), [
        'linter.rules.avoid_print: true -> false',
      ]);
      expect(_changes(before: asMap, after: notInList), [
        'linter.rules.avoid_print: true -> false',
      ]);
      expect(_changes(before: notInList, after: asMap), [
        'linter.rules.avoid_print: false -> true',
      ]);
    });

    test('that no file named before and one switches on now, and none '
        'that is only named now and is off', () {
      const more =
          '''
$_adoptsCore
linter:
  rules:
    prefer_final_locals: true
    avoid_print: false
''';

      expect(_changes(before: _adoptsCore, after: more), [
        'linter.rules.prefer_final_locals: false -> true',
      ]);
    });

    test('that the whole `linter` section was removed with, each in the '
        'order of the names', () {
      expect(_changes(before: printOn, after: _adoptsCore), [
        'linter.rules.avoid_print: true -> false',
        'linter.rules.unawaited_futures: true -> false',
      ]);
    });

    test('that a file the project includes names, like one its own file '
        'names: one the project switches off over that file, one the file '
        'no longer names, and every one of a file that is no longer '
        'included', () {
      const including = 'include:\n  - package:assay_lints/core.yaml\n  - ';
      const shared = {
        'file:///project/shared.yaml':
            'linter:\n  rules:\n    - avoid_print\n    - unawaited_futures\n',
      };
      const sharedOptions = '${including}shared.yaml\n';

      expect(
        _changes(
          before: sharedOptions,
          after: '${sharedOptions}linter:\n  rules:\n    avoid_print: false\n',
          filesBefore: shared,
        ),
        ['linter.rules.avoid_print: true -> false'],
      );
      expect(
        _changes(
          before: sharedOptions,
          after: sharedOptions,
          filesBefore: shared,
          filesAfter: {
            _inProject('shared.yaml'):
                'linter:\n  rules:\n    - unawaited_futures\n',
          },
        ),
        ['linter.rules.avoid_print: true -> false'],
      );
      expect(
        _changes(
          before: sharedOptions,
          after: _adoptsCore,
          filesBefore: shared,
        ),
        [
          'linter.rules.avoid_print: true -> false',
          'linter.rules.unawaited_futures: true -> false',
        ],
      );
    });

    test('that the adopted preset names and the project switches off, and '
        'one that the preset itself no longer names', () {
      expect(
        _changes(
          before: _adoptsStrict,
          after: '${_adoptsStrict}linter:\n  rules:\n    avoid_print: false\n',
        ),
        ['linter.rules.avoid_print: true -> false'],
      );
      expect(
        _changes(
          before: _adoptsStrict,
          after: _adoptsStrict,
          filesAfter: {
            'package:assay_lints/sdk_lints.yaml': 'linter:\n  rules: []\n',
          },
        ),
        ['linter.rules.prefer_final_locals: true -> false'],
      );
    });
  });

  group('the changes between two configurations name a severity', () {
    String withErrors(String errors) =>
        '$_adoptsCore\nanalyzer:\n  errors:\n$errors';

    test('that a diagnostic was given under `analyzer.errors`, one that '
        'was changed and one that was taken away again, with no value '
        'where there was no entry', () {
      final ignored = withErrors('    unused_import: ignore\n');
      final asInfo = withErrors('    unused_import: info\n');

      expect(_changes(before: _adoptsCore, after: ignored), [
        'analyzer.errors.unused_import: null -> ignore',
      ]);
      expect(_changes(before: ignored, after: asInfo), [
        'analyzer.errors.unused_import: ignore -> info',
      ]);
      expect(_changes(before: asInfo, after: _adoptsCore), [
        'analyzer.errors.unused_import: info -> null',
      ]);
      final change = configurationChangesBetween(
        _read(_adoptsCore),
        _read(ignored),
      ).single;
      expect(change.before, isNull);
      expect(change.after, 'ignore');
    });

    test('for each of the severities, each diagnostic in the order of the '
        'codes', () {
      final before = withErrors(
        '    unused_import: warning\n'
        '    dead_code: warning\n'
        '    todo: ignore\n'
        '    invalid_assignment: error\n',
      );
      final after = withErrors(
        '    unused_import: info\n'
        '    dead_code: ignore\n'
        '    todo: error\n'
        '    invalid_assignment: warning\n',
      );

      expect(_changes(before: before, after: after), [
        'analyzer.errors.dead_code: warning -> ignore',
        'analyzer.errors.invalid_assignment: error -> warning',
        'analyzer.errors.todo: ignore -> error',
        'analyzer.errors.unused_import: warning -> info',
      ]);
    });

    test('and none where only the case of a code or of a severity '
        'differs, which the analyzer reads alike, nor between `ignore` '
        'and `false`, which it reads as `ignore`', () {
      expect(
        _changes(
          before: withErrors('    unused_import: ignore\n'),
          after: withErrors('    UNUSED_IMPORT: Ignore\n'),
        ),
        isEmpty,
      );
      expect(
        _changes(
          before: withErrors('    unused_import: ignore\n'),
          after: withErrors('    unused_import: false\n'),
        ),
        isEmpty,
      );
    });

    test('and none for a code in upper case over the same code in lower '
        'case of an included file, which the analyzer keeps', () {
      const sharedOptions =
          'include:\n  - package:assay_lints/core.yaml\n  - shared.yaml\n';

      expect(
        _changes(
          before: sharedOptions,
          after:
              '${sharedOptions}analyzer:\n  errors:\n'
              '    UNUSED_IMPORT: ignore\n',
          filesBefore: {
            _inProject('shared.yaml'):
                'analyzer:\n  errors:\n    unused_import: error\n',
          },
        ),
        isEmpty,
      );
    });

    test('that a file the project includes gives, like one its own file '
        'gives, and one the project gives over that file', () {
      const sharedOptions =
          'include:\n  - package:assay_lints/core.yaml\n  - shared.yaml\n';
      final shared = {
        _inProject('shared.yaml'):
            'analyzer:\n  errors:\n    unused_import: error\n',
      };

      expect(
        _changes(
          before: sharedOptions,
          after: sharedOptions,
          filesBefore: shared,
          filesAfter: {
            _inProject('shared.yaml'):
                'analyzer:\n  errors:\n    unused_import: ignore\n',
          },
        ),
        ['analyzer.errors.unused_import: error -> ignore'],
      );
      expect(
        _changes(
          before: sharedOptions,
          after:
              '${sharedOptions}analyzer:\n  errors:\n'
              '    unused_import: ignore\n',
          filesBefore: shared,
        ),
        ['analyzer.errors.unused_import: error -> ignore'],
      );
      expect(
        _changes(
          before: sharedOptions,
          after: _adoptsCore,
          filesBefore: shared,
        ),
        ['analyzer.errors.unused_import: error -> null'],
      );
    });
  });

  group('the changes between two configurations name a strict language '
      'mode', () {
    const strict =
        '${_adoptsCore}analyzer:\n  language:\n'
        '    strict-casts: true\n    strict-inference: true\n';

    test('that was switched off, one that was switched on, and one that '
        'is no longer named, which is off, by its key under '
        '`analyzer.language`', () {
      expect(
        _changes(
          before: strict,
          after:
              '${_adoptsCore}analyzer:\n  language:\n'
              '    strict-casts: false\n    strict-raw-types: true\n',
        ),
        [
          'analyzer.language.strict-casts: true -> false',
          'analyzer.language.strict-inference: true -> false',
          'analyzer.language.strict-raw-types: false -> true',
        ],
      );
    });

    test('that a file the project includes switches on and the project '
        'switches off over it', () {
      const sharedOptions =
          'include:\n  - package:assay_lints/core.yaml\n  - shared.yaml\n';

      expect(
        _changes(
          before: sharedOptions,
          after:
              '${sharedOptions}analyzer:\n  language:\n'
              '    strict-casts: false\n',
          filesBefore: {
            _inProject('shared.yaml'):
                'analyzer:\n  language:\n    strict-casts: true\n',
          },
        ),
        ['analyzer.language.strict-casts: true -> false'],
      );
    });

    test('and none where a mode that no file named is now written as '
        'off', () {
      expect(
        _changes(before: strict, after: '$strict    strict-raw-types: false\n'),
        isEmpty,
      );
    });
  });

  group('the changes between two configurations name a rule whose entry '
      'in the rule map of the adopted preset changed, where the preset is '
      'the same by its name,', () {
    const core = 'package:assay_lints/core.yaml';
    String ruleMapOf(String entries) =>
        'plugins:\n  assay:\n    version: 0.1.0\n    diagnostics:\n$entries';
    const both =
        '      avoid_dynamic: true\n'
        '      avoid_non_null_assertion: true\n';

    List<String> changesTo(String entries) => _changes(
      before: _adoptsCore,
      after: _adoptsCore,
      filesBefore: {core: ruleMapOf(both)},
      filesAfter: {core: ruleMapOf(entries)},
    );

    test('by its key in the rule map: a rule that the rule map no longer '
        'names, and one that it switches off', () {
      expect(changesTo('      avoid_non_null_assertion: true\n'), [
        'plugins.assay.diagnostics.avoid_dynamic: true -> false',
      ]);
      expect(
        changesTo(
          '      avoid_dynamic: false\n'
          '      avoid_non_null_assertion: true\n',
        ),
        ['plugins.assay.diagnostics.avoid_dynamic: true -> false'],
      );
    });

    test('and a rule that the rule map now switches on', () {
      expect(changesTo('$both      no_placeholder_implementation: true\n'), [
        'plugins.assay.diagnostics.no_placeholder_implementation: '
            'false -> true',
      ]);
    });

    test('and none where the rule map only names the same rules in another '
        'form', () {
      expect(
        changesTo('      - avoid_non_null_assertion\n      - avoid_dynamic\n'),
        isEmpty,
      );
    });

    test('and not one by one where another preset was adopted: that is '
        'what the change of the preset says', () {
      expect(
        _changes(
          before: _adoptsCore,
          after: 'include: package:assay_lints/recommended.yaml\n',
        ),
        [
          'preset: core -> recommended',
          'assay.rules.avoid_dynamic.allow_json_maps: true -> false',
        ],
      );
    });
  });

  group('the changes between two configurations, where another preset was '
      'adopted,', () {
    test('name the preset and the severity it gives, like the values it '
        'gives the rule parameters, and not the SDK lints it names: that '
        'they are off is what the change of the preset says', () {
      expect(_changes(before: _adoptsStrict, after: _adoptsCore), [
        'preset: strict -> core',
        'analyzer.errors.unused_import: error -> null',
      ]);
      expect(_changes(before: _adoptsCore, after: _adoptsStrict), [
        'preset: core -> strict',
        'analyzer.errors.unused_import: null -> error',
      ]);
      expect(_changes(before: _adoptsStrict, after: ''), [
        'preset: strict -> null',
        'analyzer.errors.unused_import: error -> null',
      ]);
    });

    test('name an SDK lint whose switch differs and that a file outside '
        'the presets decides, before or after, and none that such a file '
        'keeps as it was under the other preset', () {
      const printOff = 'linter:\n  rules:\n    avoid_print: false\n';
      const printOn = 'linter:\n  rules:\n    - avoid_print\n';
      const presetAndSeverity = [
        'preset: core -> strict',
        'analyzer.errors.unused_import: null -> error',
      ];

      // The project had switched the lint on itself, and switches it off
      // under the preset that names it.
      expect(
        _changes(
          before: '$_adoptsCore$printOn',
          after: '$_adoptsStrict$printOff',
        ),
        [...presetAndSeverity, 'linter.rules.avoid_print: true -> false'],
      );
      // The project switches off itself what the old preset named.
      expect(_changes(before: _adoptsStrict, after: '$_adoptsCore$printOff'), [
        'preset: strict -> core',
        'analyzer.errors.unused_import: error -> null',
        'linter.rules.avoid_print: true -> false',
      ]);
      // Off before, where nothing named it, and off now.
      expect(
        _changes(before: _adoptsCore, after: '$_adoptsStrict$printOff'),
        presetAndSeverity,
      );
      // On before and on now.
      expect(_changes(before: '$_adoptsCore$printOn', after: _adoptsStrict), [
        ...presetAndSeverity,
      ]);
    });
  });

  group('the changes between two configurations', () {
    test('give the severities and the SDK lints after the excluded paths '
        'and before the rules', () {
      const after =
          '''
$_adoptsCore
analyzer:
  exclude: ["lib/generated/**"]
  errors:
    unused_import: ignore
linter:
  rules:
    - avoid_print
assay:
  exclude: ["lib/legacy/**"]
  rules:
    avoid_dynamic: false
''';

      expect(
        [
          for (final change in configurationChangesBetween(
            _read(_adoptsCore),
            _read(after),
          ))
            change.key,
        ],
        [
          'assay.exclude',
          'analyzer.exclude',
          'analyzer.errors.unused_import',
          'linter.rules.avoid_print',
          'assay.rules.avoid_dynamic.enabled',
        ],
      );
    });
  });
}
