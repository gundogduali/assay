import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/temporary_project.dart';

void main() {
  group('config, on a fixture project that adopts the core preset through a '
      'chain of options files,', () {
    late _Run run;

    setUpAll(() async {
      run = await _config(fixtureProject('tuned_project'));
    });

    test('exits with 0', () {
      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
    });

    test('prints a summary: the preset, the root options file, the '
        'versions, the rules with their tier, a rule parameter only where '
        'its value is not the default, the excluded paths cut short, and '
        'that there is no configuration error', () {
      expect(run.out, '''
assay config

  Preset    core (development variant)
  Options   analysis_options.yaml
  Versions  assay_cli $assayVersion = assay_lints $assayVersion  ok

Rules  [11 on * 0 off * 136 not in the rule map]
  + avoid_dynamic                                blocking
      exclude: ["lib/interop/**"]
      allow_json_maps: false
  + avoid_non_null_assertion                     blocking
  + avoid_swallowed_errors                       blocking
  + no_placeholder_implementation                blocking
  + suppression_requires_justification           blocking
  + no_equal_branches                            blocking
  + test_requires_assertion                      blocking
  + no_trivial_assertion                         blocking
  + setstate_after_await                         blocking
  + dispose_owned_resources                      blocking
  + no_side_effects_in_build                     blocking
$_rulesNotInCore

Excluded paths  [6 patterns]
  assay     **/*.g.dart  **/*.freezed.dart  +4
  analyzer  none

ok No configuration errors
''');
    });

    test('writes ASCII characters only, and no line wider than 80 '
        'columns', () {
      expect(nonAsciiIn(run.out), isEmpty);
      expect(widestLine(run.out), lessThanOrEqualTo(80));
    });
  });

  group('config --verbose, on a fixture project that adopts the core preset '
      'through a chain of options files,', () {
    late _Run run;

    setUpAll(() async {
      run = await _config(fixtureProject('tuned_project'), ['--verbose']);
    });

    test('exits with 0', () {
      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
    });

    test('prints in the same layout what the summary leaves out: the file '
        'of the rule map, every rule parameter with the file its value '
        'came from or that it is the default, and every pattern of the '
        'excluded paths with the file that declares it', () {
      expect(run.out, '''
assay config

  Preset    core (development variant)
  Options   analysis_options.yaml
  Rule map  ${developmentVariantAddress('core')}
  Versions  assay_cli $assayVersion = assay_lints $assayVersion  ok

Rules  [11 on * 0 off * 136 not in the rule map]
  + avoid_dynamic                                blocking
      exclude: ["lib/interop/**"]  (analysis_options.yaml)
      allow_json_maps: false  (options/shared.yaml)
  + avoid_non_null_assertion                     blocking
      exclude: []  (default)
      allow_guarded: true  (default)
  + avoid_swallowed_errors                       blocking
      exclude: []  (default)
  + no_placeholder_implementation                blocking
      exclude: []  (default)
      markers: ["TODO","FIXME"]  (default)
  + suppression_requires_justification           blocking
      exclude: []  (default)
  + no_equal_branches                            blocking
      exclude: []  (default)
  + test_requires_assertion                      blocking
      exclude: []  (default)
      test_functions: ["test","testWidgets"]  (default)
      assertion_patterns: ["expect*","verify*","assert*","check*","fail"]  (default)
  + no_trivial_assertion                         blocking
      exclude: []  (default)
  + setstate_after_await                         blocking
      exclude: []  (default)
  + dispose_owned_resources                      blocking
      exclude: []  (default)
      extra_disposables: {}  (default)
  + no_side_effects_in_build                     blocking
      exclude: []  (default)
$_rulesNotInCore

Cross-file checks  [5 on * 0 off]
  + unused_code
      exclude: []  (default)
  + unused_files
      exclude: []  (default)
  + unused_l10n
      exclude: []  (default)
  + unnecessary_nullable
      exclude: []  (default)
  + duplicated_code
      exclude: []  (default)
      min_tokens: 100  (default)
      min_lines: 10  (default)

Asset checks  [3 on * 0 off]
  + unused_assets
      exclude: []  (default)
  + oversized_assets
      exclude: []  (default)
      max_kb:
        1.0x: 500  (default)
        2.0x: 1000  (default)
        3.0x: 1500  (default)
      image_extensions: ["png","jpg","jpeg","gif","webp","bmp","wbmp"]  (default)
  + missing_asset_variants
      exclude: []  (default)
      variants: ["2.0x","3.0x"]  (default)
      image_extensions: ["png","jpg","jpeg","gif","webp","bmp","wbmp"]  (default)

Project-file checks  [5 on * 0 off]
  + secret_in_shipped_file
      exclude: []  (default)
  + cleartext_traffic_allowed
      exclude: []  (default)
      allowed_hosts: []  (default)
  + debuggable_app
      exclude: []  (default)
  + app_backup_allowed
      exclude: []  (default)
  + exported_component_without_permission
      exclude: []  (default)

Gate conditions  [0 conditions]
  coverage
      min_on_new_lines: no threshold  (default)
      min_overall: no threshold  (default)
      small_change: 20  (default)
  duplication
      max_on_new_lines: no ceiling  (default)
      max_overall: no ceiling  (default)
      small_change: 20  (default)

Excluded paths  [6 patterns]
  assay     (default)
    **/*.g.dart
    **/*.freezed.dart
    **/*.gen.dart
    **/*.mocks.dart
    **/app_localizations.dart
    **/app_localizations_*.dart
  analyzer  none

ok No configuration errors
''');
    });
  });

  group('config, in the form for a terminal,', () {
    test('draws the same layout with Unicode marks', () async {
      final run = await _config(fixtureProject('switched_off_project'), [
        '--color=always',
      ]);

      expect(withoutColour(run.out), '''
assay config

  Preset    core (development variant)
  Options   analysis_options.yaml
  Versions  assay_cli $assayVersion = assay_lints $assayVersion  ✓

Rules  [10 on · 1 off · 136 not in the rule map]
  ● avoid_non_null_assertion                     blocking
  ● avoid_swallowed_errors                       blocking
  ● no_placeholder_implementation                blocking
  ● suppression_requires_justification           blocking
  ● no_equal_branches                            blocking
  ● test_requires_assertion                      blocking
  ● no_trivial_assertion                         blocking
  ● setstate_after_await                         blocking
  ● dispose_owned_resources                      blocking
  ● no_side_effects_in_build                     blocking
  ○ avoid_dynamic                                blocking  off in analysis_options.yaml
${_rulesNotInCore.replaceAll('  - ', '  ○ ')}

Excluded paths  [6 patterns]
  assay     **/*.g.dart  **/*.freezed.dart  +4
  analyzer  none

✓ No configuration errors
''');
    });

    test('colours the marks, dims what is secondary, and colours nothing '
        'when standard output is not a terminal', () async {
      final project = fixtureProject('switched_off_project');
      final onTerminal = await _config(project, [], true);
      final forced = await _config(project, ['--color=always']);
      final piped = await _config(project);

      expect(onTerminal.out, forced.out);
      expect(forced.out, startsWith('\x1B[1massay config\x1B[0m\n'));
      expect(forced.out, contains('  \x1B[32m●\x1B[0m avoid_non_null_'));
      expect(forced.out, contains('  \x1B[33m○\x1B[0m avoid_dynamic '));
      expect(
        forced.out,
        contains('\x1B[2m[10 on · 1 off · 136 not in the rule map]\x1B[0m'),
      );
      expect(
        forced.out,
        endsWith('\x1B[32m✓\x1B[0m No configuration errors\n'),
      );
      expect(piped.out, isNot(contains('\x1B')));
      expect((await _config(project, ['--color=never'], true)).out, piped.out);
    });
  });

  group('config', () {
    test('names a rule that the project switched off, with the file that '
        'switches it off, and no longer lists it as on', () async {
      final run = await _config(fixtureProject('switched_off_project'));

      expect(run.exitCode, 0);
      expect(
        run.out,
        contains(
          '\nRules  [10 on * 1 off * 136 not in the rule map]\n'
          '  + avoid_non_null_assertion                     blocking\n',
        ),
      );
      expect(
        run.out,
        contains(
          '\n  - avoid_dynamic                                blocking  '
          'off in analysis_options.yaml\n',
        ),
      );
      expect(run.out, isNot(contains('+ avoid_dynamic')));
    });

    test('names the asset checks where the project changed one of them: '
        'each that is on with its keys that are not at their default, the '
        'limits of oversized_assets as they are in effect, laid over the '
        'default, each that is off with the file that switches it off, and '
        'with --verbose every key with the file it came from, and each '
        'resolution of the limits with the file it came from', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': '''
include: package:assay_lints/core.yaml
assay:
  assets:
    oversized_assets:
      max_kb: {1x: 300, 3x: 2000}
    missing_asset_variants: false
''',
      });

      final summary = await _config(project);
      final verbose = await _config(project, ['--verbose']);

      expect(summary.exitCode, 0);
      expect(
        summary.out,
        contains(
          '\n\nAsset checks  [2 on * 1 off]\n'
          '  + unused_assets\n'
          '  + oversized_assets\n'
          '      max_kb: {"1.0x":300,"2.0x":1000,"3.0x":2000}\n'
          '  - missing_asset_variants  off in analysis_options.yaml\n'
          '\nExcluded paths  ',
        ),
      );
      expect(
        verbose.out,
        contains(
          '\n  + oversized_assets\n'
          '      exclude: []  (default)\n'
          '      max_kb:\n'
          '        1.0x: 300  (analysis_options.yaml)\n'
          '        2.0x: 1000  (default)\n'
          '        3.0x: 2000  (analysis_options.yaml)\n'
          '      image_extensions: ["png","jpg","jpeg","gif","webp","bmp",'
          '"wbmp"]  (default)\n'
          '  - missing_asset_variants  off in analysis_options.yaml\n',
        ),
      );
    });

    test('names the project-file checks where the project changed one of '
        'them, after the asset checks: each that is on with its keys that are '
        'not at their default, each that is off with the file that switches '
        'it off, and with --verbose every key with the file it came '
        'from', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': '''
include: package:assay_lints/core.yaml
assay:
  project_files:
    secret_in_shipped_file:
      exclude: ["assets/fixtures/**"]
    cleartext_traffic_allowed:
      allowed_hosts: [printer.lan]
    debuggable_app: false
''',
      });

      final summary = await _config(project);
      final verbose = await _config(project, ['--verbose']);

      expect(summary.exitCode, 0);
      expect(
        summary.out,
        contains(
          '\n\nProject-file checks  [4 on * 1 off]\n'
          '  + secret_in_shipped_file\n'
          '      exclude: ["assets/fixtures/**"]\n'
          '  + cleartext_traffic_allowed\n'
          '      allowed_hosts: ["printer.lan"]\n'
          '  - debuggable_app  off in analysis_options.yaml\n'
          '  + app_backup_allowed\n'
          '  + exported_component_without_permission\n'
          '\nExcluded paths  ',
        ),
      );
      expect(summary.out, isNot(contains('Asset checks')));
      expect(
        verbose.out,
        contains(
          '\n\nProject-file checks  [4 on * 1 off]\n'
          '  + secret_in_shipped_file\n'
          '      exclude: ["assets/fixtures/**"]  (analysis_options.yaml)\n'
          '  + cleartext_traffic_allowed\n'
          '      exclude: []  (default)\n'
          '      allowed_hosts: ["printer.lan"]  (analysis_options.yaml)\n'
          '  - debuggable_app  off in analysis_options.yaml\n'
          '  + app_backup_allowed\n'
          '      exclude: []  (default)\n'
          '  + exported_component_without_permission\n'
          '      exclude: []  (default)\n'
          '\nGate conditions  ',
        ),
      );
    });

    test('names the cross-file checks where the project changed one of '
        'them: each that is on with its exclude where it is set, each that '
        'is off with the file that switches it off, and with --verbose the '
        'exclude of each with the file it came from', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': '''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    unused_code:
      exclude: ["lib/legacy/**"]
    unused_l10n: false
''',
      });

      final summary = await _config(project);
      final verbose = await _config(project, ['--verbose']);

      expect(summary.exitCode, 0);
      expect(
        summary.out,
        contains(
          '\n\nCross-file checks  [4 on * 1 off]\n'
          '  + unused_code\n'
          '      exclude: ["lib/legacy/**"]\n'
          '  + unused_files\n'
          '  - unused_l10n  off in analysis_options.yaml\n'
          '  + unnecessary_nullable\n'
          '  + duplicated_code\n'
          '\nExcluded paths  ',
        ),
      );
      expect(
        verbose.out,
        contains(
          '\n  + unused_code\n'
          '      exclude: ["lib/legacy/**"]  (analysis_options.yaml)\n'
          '  + unused_files\n'
          '      exclude: []  (default)\n'
          '  - unused_l10n  off in analysis_options.yaml\n',
        ),
      );
    });

    test('names the keys of duplicated_code where the project set one not '
        'at its default, and with --verbose each with the file it came '
        'from', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': '''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    duplicated_code:
      min_tokens: 150
      min_lines: 10
''',
      });

      final summary = await _config(project);
      final verbose = await _config(project, ['--verbose']);

      expect(summary.exitCode, 0);
      expect(
        summary.out,
        contains(
          '\n\nCross-file checks  [5 on * 0 off]\n'
          '  + unused_code\n'
          '  + unused_files\n'
          '  + unused_l10n\n'
          '  + unnecessary_nullable\n'
          '  + duplicated_code\n'
          '      min_tokens: 150\n'
          '\nExcluded paths  ',
        ),
      );
      expect(
        verbose.out,
        contains(
          '\n  + duplicated_code\n'
          '      exclude: []  (default)\n'
          '      min_tokens: 150  (analysis_options.yaml)\n'
          '      min_lines: 10  (analysis_options.yaml)\n'
          '\nAsset checks  ',
        ),
      );
    });

    test('prints no cross-file check in the summary where the project wrote '
        'each key of duplicated_code at its default, and names it where it '
        'switched it off', () async {
      final atDefault = await temporaryProject({
        'analysis_options.yaml': '''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    duplicated_code: {min_tokens: 100, min_lines: 10}
''',
      });
      final off = await temporaryProject({
        'analysis_options.yaml': '''
include: package:assay_lints/core.yaml
assay:
  cross_file:
    duplicated_code: false
''',
      });

      expect((await _config(atDefault)).out, isNot(contains('Cross-file')));
      expect(
        (await _config(off)).out,
        contains(
          '\n\nCross-file checks  [4 on * 1 off]\n'
          '  + unused_code\n'
          '  + unused_files\n'
          '  + unused_l10n\n'
          '  + unnecessary_nullable\n'
          '  - duplicated_code  off in analysis_options.yaml\n',
        ),
      );
    });

    test('names the gate conditions on duplication where the project set a '
        'key of them, counted with those on coverage, and only those on '
        'coverage that it set', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': '''
include: [package:assay_lints/core.yaml, options/team.yaml]
assay:
  gate:
    duplication:
      max_on_new_lines: 3
      small_change: 20
''',
        'options/team.yaml': '''
assay:
  gate:
    duplication: {max_overall: 4.5}
    coverage: {min_overall: 70}
''',
      });

      final summary = await _config(project);
      final verbose = await _config(project, ['--verbose']);
      final onlyDuplication = await temporaryProject({
        'analysis_options.yaml': '''
include: package:assay_lints/core.yaml
assay:
  gate:
    duplication: {max_overall: 5}
''',
      });

      expect(summary.exitCode, 0);
      expect(
        summary.out,
        contains(
          '\n\nGate conditions  [3 conditions]\n'
          '  coverage\n'
          '      min_overall: 70\n'
          '  duplication\n'
          '      max_on_new_lines: 3\n'
          '      max_overall: 4.5\n'
          '\nExcluded paths  ',
        ),
      );
      expect(
        verbose.out,
        contains(
          '\n\nGate conditions  [3 conditions]\n'
          '  coverage\n'
          '      min_on_new_lines: no threshold  (default)\n'
          '      min_overall: 70  (options/team.yaml)\n'
          '      small_change: 20  (default)\n'
          '  duplication\n'
          '      max_on_new_lines: 3  (analysis_options.yaml)\n'
          '      max_overall: 4.5  (options/team.yaml)\n'
          '      small_change: 20  (analysis_options.yaml)\n'
          '\nExcluded paths  ',
        ),
      );
      expect(
        (await _config(onlyDuplication)).out,
        contains(
          '\n\nGate conditions  [1 condition]\n'
          '  duplication\n'
          '      max_overall: 5\n'
          '\nExcluded paths  ',
        ),
      );
    });

    test('names the gate conditions where the project set a key of them: '
        'each key that is not at its default, and with --verbose every key '
        'with the file it came from', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': '''
include: [package:assay_lints/core.yaml, options/team.yaml]
assay:
  gate:
    coverage:
      min_on_new_lines: 80
      small_change: 10
''',
        'options/team.yaml': '''
assay:
  gate:
    coverage: {min_overall: 72.5, min_on_new_lines: 90}
''',
      });

      final summary = await _config(project);
      final verbose = await _config(project, ['--verbose']);

      expect(summary.exitCode, 0);
      expect(
        summary.out,
        contains(
          '\n\nGate conditions  [2 conditions]\n'
          '  coverage\n'
          '      min_on_new_lines: 80\n'
          '      min_overall: 72.5\n'
          '      small_change: 10\n'
          '\nExcluded paths  ',
        ),
      );
      expect(
        verbose.out,
        contains(
          '\n\nGate conditions  [2 conditions]\n'
          '  coverage\n'
          '      min_on_new_lines: 80  (analysis_options.yaml)\n'
          '      min_overall: 72.5  (options/team.yaml)\n'
          '      small_change: 10  (analysis_options.yaml)\n'
          '  duplication\n'
          '      max_on_new_lines: no ceiling  (default)\n'
          '      max_overall: no ceiling  (default)\n'
          '      small_change: 20  (default)\n'
          '\nExcluded paths  ',
        ),
      );
    });

    test('prints no gate condition in the summary where the project wrote '
        'each key at its default', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': '''
include: package:assay_lints/core.yaml
assay:
  gate:
    coverage: {small_change: 20}
''',
      });

      final summary = await _config(project);

      expect(summary.exitCode, 0);
      expect(summary.out, isNot(contains('Gate conditions')));
    });

    test('names the excluded paths, and with --verbose the file each '
        'pattern came from', () async {
      final summary = await _config(fixtureProject('violating_project'));
      final verbose = await _config(fixtureProject('violating_project'), [
        '--verbose',
      ]);

      expect(
        summary.out,
        contains(
          '\nExcluded paths  [2 patterns]\n'
          '  assay     lib/legacy/**\n'
          '  analyzer  lib/vendored/**\n',
        ),
      );
      expect(
        verbose.out,
        contains(
          '\nExcluded paths  [2 patterns]\n'
          '  assay     (analysis_options.yaml)\n'
          '    lib/legacy/**\n'
          '  analyzer  (analysis_options.yaml)\n'
          '    lib/vendored/**\n',
        ),
      );
    });

    test('prints the exclude of a rule that an options file sets, and '
        'nothing below a rule that is left as it is', () async {
      final run = await _config(fixtureProject('violating_project'));

      expect(
        run.out,
        contains(
          '  + avoid_dynamic                                blocking\n'
          '  + avoid_non_null_assertion                     blocking\n'
          '      exclude: ["lib/interop/**"]\n'
          '  + avoid_swallowed_errors                       blocking\n',
        ),
      );
    });

    test('cuts a list of excluded paths short after two patterns, and '
        'counts the patterns of every options file of the chain', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': '''
include: [package:assay_lints/core.yaml, shared.yaml]
analyzer:
  exclude:
    - build/**
    - lib/generated/**
''',
        'shared.yaml': '''
analyzer:
  exclude:
    - lib/vendored/**
''',
      });

      final summary = await _config(project);
      final verbose = await _config(project, ['--verbose']);

      expect(
        summary.out,
        contains(
          '\nExcluded paths  [9 patterns]\n'
          '  assay     **/*.g.dart  **/*.freezed.dart  +4\n'
          '  analyzer  ',
        ),
      );
      expect(summary.out, contains(RegExp(r'\n  analyzer  \S+  \S+  \+1\n')));
      expect(
        verbose.out,
        allOf(
          contains('\n  analyzer  (shared.yaml)\n    lib/vendored/**\n'),
          contains(
            '\n  analyzer  (analysis_options.yaml)\n'
            '    build/**\n'
            '    lib/generated/**\n',
          ),
        ),
      );
    });

    test('names the preset a project adopts as package:assay_lints/core.yaml, '
        'and does not call it a development variant', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
      });

      final run = await _config(project);

      expect(run.exitCode, 0);
      expect(
        run.out,
        startsWith(
          'assay config\n'
          '\n'
          '  Preset    core\n'
          '  Options   analysis_options.yaml\n'
          '  Versions  ',
        ),
      );
      expect(run.out, contains(_coreRulesOn));
      expect(run.out, endsWith('\n\nok No configuration errors\n'));
      expect(
        (await _config(project, ['--verbose'])).out,
        contains('\n  Rule map  package:assay_lints/core.yaml\n'),
      );
    });

    test('prints under the recommended preset every rule as on but the '
        'thirty-eight that wait in strict, each limit rule with the limit of the preset, '
        'and the four rules that are silent in the test directories with '
        'those directories', () async {
      final project = await temporaryProject({
        'analysis_options.yaml':
            'include: package:assay_lints/recommended.yaml\n',
      });

      final run = await _config(project);

      expect(run.exitCode, 0);
      expect(run.out, contains('\n  Preset    recommended\n'));
      expect(
        run.out,
        contains('\nRules  [109 on * 0 off * 38 not in the rule map]\n'),
      );
      expect(
        run.out,
        contains(
          '  + avoid_late                                   advisory\n'
          '      exclude: ["test/**","integration_test/**","test_driver/**"]\n'
          '  + no_commented_out_code                        advisory\n'
          '  + avoid_unused_parameters                      advisory\n'
          '  + no_magic_number                              advisory\n'
          '      exclude: ["test/**","integration_test/**","test_driver/**"]\n'
          '  + avoid_global_mutable_state                   advisory\n'
          '  + max_function_length                          advisory\n'
          '      exclude: ["test/**","integration_test/**","test_driver/**"]\n'
          '      max: 60\n'
          '  + max_cyclomatic_complexity                    advisory\n'
          '      max: 15\n'
          '  + max_nesting_depth                            advisory\n'
          '      max: 4\n'
          '  + max_parameters                               advisory\n'
          '      max: 6\n'
          '  + max_file_length                              advisory\n'
          '      exclude: ["test/**","integration_test/**","test_driver/**"]\n'
          '      max: 600\n'
          '  + duplicate_pattern_alternative                advisory\n'
          '  + collection_identity_comparison               advisory\n'
          '  + duplicate_cascade_assignment                 advisory\n'
          '  + constant_condition                           advisory\n'
          '  + accessor_reads_other_field                   advisory\n'
          '  + unencodable_value_in_to_json                 advisory\n'
          '  + cast_to_extension_type                       advisory\n'
          '  + enum_value_by_index                          advisory\n'
          '  + null_into_non_nullable_future                advisory\n'
          '  + complete_error_without_stack_trace           advisory\n'
          '  + stringified_async_value                      advisory\n'
          '  + tear_off_in_string                           advisory\n'
          '  + default_to_string                            advisory\n'
          '  + thrown_object_without_to_string              advisory\n'
          '  + loop_exits_on_first_pass                     advisory\n'
          '  + overwritten_before_read                      advisory\n'
          '  + private_field_never_assigned                 advisory\n'
          '  + unreachable_extension_member                 advisory\n'
          '  + override_changes_default_value               advisory\n'
          '  + doubled_slash_in_uri                         advisory\n'
          '  + duplicate_test_name                          advisory\n'
          '  + duplicate_test_assertion                     advisory\n'
          '  + empty_test_group                             advisory\n'
          '  + call_method_written_out                      advisory\n'
          '  + one_element_collection_read_back             advisory\n'
          '  + compare_to_for_equality                      advisory\n'
          '  + continue_at_loop_end                         advisory\n'
          '  + empty_enum_constant_arguments                advisory\n'
          '  + extends_object_written_out                   advisory\n'
          '  + local_variable_only_copied                   advisory\n'
          '  + foldable_negation                            advisory\n'
          '  + return_at_function_end                       advisory\n'
          '  + super_call_written_out                       advisory\n'
          '  + type_filter_keeps_everything                 advisory\n'
          '  + cast_to_own_type                             advisory\n'
          '  + catch_only_rethrows                          advisory\n'
          '  + mixin_applied_again                          advisory\n'
          '  + spread_of_empty_collection                   advisory\n'
          '  + keyword_on_wildcard                          advisory\n'
          '  + contains_on_map_keys                         advisory\n'
          '  + inline_pragma_without_body                   advisory\n'
          '  + where_tested_for_emptiness                   advisory\n'
          '  + typed_source_copied_with_from                advisory\n'
          '  + null_guarded_spread                          advisory\n'
          '  + pattern_only_tests_null                      advisory\n'
          '  + wildcard_type_matches_everything             advisory\n'
          '  + duplicate_local_value                        advisory\n'
          '  + weak_random_for_secret                       advisory\n'
          '  + weak_hash_for_secret                         advisory\n'
          '  + secret_in_log                                advisory\n'
          '  + setstate_after_await                         blocking\n'
          '  + dispose_owned_resources                      blocking\n'
          '  + no_side_effects_in_build                     blocking\n'
          '  + flexible_outside_flex                        blocking\n'
          '  + widget_builds_itself                         blocking\n'
          '  + widget_access_in_state_constructor           blocking\n'
          '  + lookup_through_outer_context                 blocking\n'
          '  + avoid_widget_returning_methods               advisory\n'
          '  + max_widget_nesting                           advisory\n'
          '      max: 10\n'
          '  + avoid_shrink_wrap_in_scrollables             advisory\n'
          '  + listener_never_removed                       advisory\n'
          '  + lifecycle_super_call_order                   advisory\n'
          '  + update_render_object_misses_property         advisory\n'
          '  + text_field_without_value_channel             advisory\n'
          '  + gesture_detector_without_handler             advisory\n'
          '  + media_query_of_for_one_property              advisory\n'
          '  + opacity_around_image                         advisory\n'
          '  + stateful_widget_without_state                advisory\n'
          '  + javascript_channel_open_to_any_page          advisory\n'
          '  + link_parameter_opened_unchecked              advisory\n'
          '  + secret_in_plain_preferences                  advisory\n'
          '  - max_cognitive_complexity                     advisory  '
          'not in the rule map\n'
          '  - ambiguous_if_null_grouping                   advisory  '
          'not in the rule map\n'
          '  - catch_all_case_on_closed_type                advisory  '
          'not in the rule map\n'
          '  - unused_type_parameter                        advisory  '
          'not in the rule map\n'
          '  - type_parameter_shadows_type                  advisory  '
          'not in the rule map\n'
          '  - nullable_to_string                           advisory  '
          'not in the rule map\n'
          '  - nested_future                                advisory  '
          'not in the rule map\n'
          '  - async_callback_to_void_parameter             advisory  '
          'not in the rule map\n'
          '  - always_returns_null                          advisory  '
          'not in the rule map\n'
          '  - always_returns_same_constant                 advisory  '
          'not in the rule map\n'
          '  - loop_over_known_empty                        advisory  '
          'not in the rule map\n'
          '  - constant_index_in_indexed_loop               advisory  '
          'not in the rule map\n'
          '  - empty_block                                  advisory  '
          'not in the rule map\n'
          '  - getter_hides_super_field                     advisory  '
          'not in the rule map\n'
          '  - top_level_shadows_inherited_member           advisory  '
          'not in the rule map\n'
          '  - copy_with_misses_field                       advisory  '
          'not in the rule map\n'
          '  - else_after_leaving_branch                    advisory  '
          'not in the rule map\n'
          '  - uneven_digit_groups                          advisory  '
          'not in the rule map\n'
          '  - inferable_type_arguments_written_out         advisory  '
          'not in the rule map\n'
          '  - chained_assignment                           advisory  '
          'not in the rule map\n'
          '  - record_inside_record                         advisory  '
          'not in the rule map\n'
          '  - shorthand_inside_shorthand                   advisory  '
          'not in the rule map\n'
          '  - named_positional_record_field                advisory  '
          'not in the rule map\n'
          '  - getter_renames_representation                advisory  '
          'not in the rule map\n'
          '  - local_declared_outside_its_block             advisory  '
          'not in the rule map\n'
          '  - mergeable_switch_cases                       advisory  '
          'not in the rule map\n'
          '  - enum_compared_in_if_chain                    advisory  '
          'not in the rule map\n'
          '  - static_field_without_shorthand               advisory  '
          'not in the rule map\n'
          '  - constructor_could_be_const                   advisory  '
          'not in the rule map\n'
          '  - public_representation_field                  advisory  '
          'not in the rule map\n'
          '  - private_exception_thrown                     advisory  '
          'not in the rule map\n'
          '  - duplicate_enum_constant                      advisory  '
          'not in the rule map\n'
          '  - element_read_from_filter                     advisory  '
          'not in the rule map\n'
          '  - render_object_setter_without_equality_check  advisory  '
          'not in the rule map\n'
          '  - state_changed_outside_set_state              advisory  '
          'not in the rule map\n'
          '  - several_public_widgets_in_file               advisory  '
          'not in the rule map\n'
          '  - gap_boxes_instead_of_spacing                 advisory  '
          'not in the rule map\n'
          '  - image_without_semantics                      advisory  '
          'not in the rule map\n'
          '\n',
        ),
      );
      expect(widestLine(run.out), lessThanOrEqualTo(80));
    });

    test('names with --verbose the preset file as where a limit of the '
        "preset came from, and the project's own file where the project "
        'gives another', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': '''
include: package:assay_lints/strict.yaml
assay:
  rules:
    max_parameters: {max: 5}
''',
      });

      final run = await _config(project, ['--verbose']);

      expect(run.exitCode, 0);
      expect(run.out, contains('\n  Preset    strict\n'));
      expect(
        run.out,
        contains(
          '  + max_cyclomatic_complexity                    advisory\n'
          '      exclude: []  (default)\n'
          '      max: 10  (package:assay_lints/strict.yaml)\n',
        ),
      );
      expect(
        run.out,
        contains(
          '  + max_parameters                               advisory\n'
          '      exclude: []  (default)\n'
          '      max: 5  (analysis_options.yaml)\n',
        ),
      );
    });

    test('says of a limit rule that is on and was given no limit that it '
        'has no limit, with --verbose, and prints nothing below it in the '
        'summary', () async {
      // No preset of assay leaves a limit rule without a limit, so the
      // project has an `assay_lints` package of its own whose preset does.
      final project = await temporaryProject({
        'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
        'assay_lints/lib/core.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      max_parameters: true
''',
        '.dart_tool/package_config.json': jsonEncode({
          'configVersion': 2,
          'packages': [
            {
              'name': 'assay_lints',
              'rootUri': '../assay_lints/',
              'packageUri': 'lib/',
            },
          ],
        }),
      });

      final verbose = await _config(project, ['--verbose']);
      final summary = await _config(project);

      expect(
        verbose.out,
        contains(
          '  + max_parameters                               advisory\n'
          '      exclude: []  (default)\n'
          '      max: no limit  (default)\n',
        ),
      );
      expect(verbose.out, isNot(contains(': null')));
      expect(
        summary.out,
        contains(
          '\nRules  [1 on * 0 off * 146 not in the rule map]\n'
          '  + max_parameters                               advisory\n'
          '  - avoid_dynamic  ',
        ),
      );
    });

    test('exits with 2 on a configuration error, names each error with its '
        'file and its key, and still prints the configuration in '
        'effect', () async {
      final run = await _config(fixtureProject('misconfigured_project'));

      expect(run.exitCode, 2);
      expect(run.err, isEmpty);
      expect(
        run.out,
        endsWith('''

Configuration errors  [2]
  x analysis_options.yaml: assay.excluded
    The `assay:` key has no key `excluded`. Its keys are `exclude`, `rules`,
    `cross_file`, `assets`, `project_files` and `gate`.
  x analysis_options.yaml: assay.rules.avoid_non_null_assertion.max
    The rule `avoid_non_null_assertion` has no rule parameter named `max`.
'''),
      );
      expect(run.out, isNot(contains('No configuration errors')));
      expect(
        run.out,
        startsWith(
          'assay config\n'
          '\n'
          '  Preset    core (development variant)\n'
          '  Options   analysis_options.yaml\n',
        ),
      );
      // The entries in error change nothing: the rule is on, and
      // `assay.exclude` has its default.
      expect(run.out, contains(_coreRulesOn));
      expect(
        run.out,
        contains('  assay     **/*.g.dart  **/*.freezed.dart  +4\n'),
      );
      final verbose = await _config(fixtureProject('misconfigured_project'), [
        '--verbose',
      ]);
      expect(verbose.exitCode, 2);
      expect(
        verbose.out,
        contains(
          '  + avoid_non_null_assertion                     blocking\n'
          '      exclude: []  (default)\n',
        ),
      );
      expect(verbose.out, contains('  assay     (default)\n    **/*.g.dart\n'));
    });

    test('exits with 2 and names the error in an included file by that '
        'file', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': 'include: options/team.yaml\n',
        'options/team.yaml': '''
include: package:assay_lints/core.yaml
assay:
  rules:
    avoid_dynamic: {allow_json_maps: sometimes}
''',
      });

      final run = await _config(project);

      expect(run.exitCode, 2);
      expect(
        run.out,
        endsWith(
          '\n\n'
          'Configuration errors  [1]\n'
          '  x options/team.yaml: assay.rules.avoid_dynamic.allow_json_maps\n'
          '    The value has the wrong type: expected true or false.\n',
        ),
      );
      // The value in effect is the default, so the summary leaves it out.
      expect(run.out, isNot(contains('allow_json_maps: ')));
      expect(
        (await _config(project, ['--verbose'])).out,
        contains('      allow_json_maps: true  (default)\n'),
      );
    });

    test("exits with 2 on a plugins.assay entry in the project's own file "
        "over a preset's, and keeps the preset's rule map", () async {
      final project = await temporaryProject({
        'analysis_options.yaml': '''
include: package:assay_lints/core.yaml
plugins:
  assay:
    path: ../assay
    diagnostics:
      avoid_dynamic: true
''',
      });

      final run = await _config(project);

      expect(run.exitCode, 2);
      expect(run.out, contains('\n  Preset    core\n'));
      expect(run.out, contains(_coreRulesOn));
      expect(run.out, contains('\n  x analysis_options.yaml: plugins.assay\n'));
      expect(
        (await _config(project, ['--verbose'])).out,
        contains('\n  Rule map  package:assay_lints/core.yaml\n'),
      );
    });

    test('exits with 2 on a plugins.assay entry in an included file that '
        "is not a preset over a preset's, names that file, and keeps the "
        "preset's rule map", () async {
      final project = await temporaryProject({
        'analysis_options.yaml':
            'include: [package:assay_lints/core.yaml, local.yaml]\n',
        'local.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
''',
      });

      final run = await _config(project);

      expect(run.exitCode, 2);
      expect(
        run.out,
        startsWith(
          'assay config\n'
          '\n'
          '  Preset    core\n'
          '  Options   analysis_options.yaml\n',
        ),
      );
      expect(run.out, contains(_coreRulesOn));
      expect(
        run.out,
        endsWith('''

Configuration errors  [1]
  x local.yaml: plugins.assay
    This file is not a preset and replaces the entry of the adopted preset
    `core`, which drops its rule map. Remove it, and switch a rule off or tune
    it under the top-level `assay:` key.
'''),
      );
    });

    test('exits with 2 on a hand-written file that is named like a preset '
        'and included over the preset or over its development variant: '
        "it is no preset, and the preset's rule map stays", () async {
      for (final (preset, head) in [
        (
          'package:assay_lints/core.yaml',
          '  Preset    core\n'
              '  Options   analysis_options.yaml\n'
              '  Rule map  package:assay_lints/core.yaml\n',
        ),
        (
          developmentVariantAddress('core'),
          '  Preset    core (development variant)\n'
              '  Options   analysis_options.yaml\n'
              '  Rule map  ${developmentVariantAddress('core')}\n',
        ),
      ]) {
        final project = await temporaryProject({
          'analysis_options.yaml': 'include: [$preset, config/core.yaml]\n',
          'config/core.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
''',
        });

        final run = await _config(project, ['--verbose']);

        expect(run.exitCode, 2, reason: preset);
        expect(run.out, startsWith('assay config\n\n$head'));
        expect(
          run.out,
          contains('\nRules  [11 on * 0 off * 136 not in the rule map]\n'),
        );
        expect(run.out, contains('\n  + avoid_dynamic  '));
        expect(
          run.out,
          contains(
            '\n\n'
            'Configuration errors  [1]\n'
            '  x config/core.yaml: plugins.assay\n',
          ),
        );
        expect(
          unbroken(run.out),
          endsWith(
            ' This file is named like the '
            'preset `core` but differs from `package:assay_lints/core.yaml` in '
            'more than the source of the plugin, so it is not a preset and '
            'replaces the entry of the adopted preset `core`, which drops '
            'its rule map. Remove it, and switch a rule off or tune it '
            'under the top-level `assay:` key. ',
          ),
        );
      }
    });

    test('exits with 2 on a plugins.assay entry where no preset is '
        "adopted, in the project's own file or in an included one: no "
        'rule is on, and the error says what to do instead', () async {
      const entry = '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
      avoid_non_null_assertion: true
''';
      for (final (files, file, start) in [
        (
          {'analysis_options.yaml': entry},
          'analysis_options.yaml',
          "The project's own file is not a preset",
        ),
        (
          {
            'analysis_options.yaml': 'include: local.yaml\n',
            'local.yaml': entry,
          },
          'local.yaml',
          'This file is not a preset',
        ),
      ]) {
        final run = await _config(await temporaryProject(files));

        expect(run.exitCode, 2, reason: file);
        expect(
          run.out,
          startsWith(
            'assay config\n'
            '\n'
            '  Preset    none\n'
            '  Options   analysis_options.yaml\n',
          ),
        );
        expect(
          run.out,
          contains('\nRules  [0 on * 0 off * 147 not in the rule map]\n'),
        );
        expect(run.out, contains('\n  x $file: plugins.assay\n'));
        expect(
          unbroken(run.out),
          endsWith(
            ' $start, and only a preset carries a '
            '`plugins.assay` entry. Remove it, adopt a preset with '
            '`include: package:assay_lints/core.yaml`, and switch a rule off '
            'or tune it under the top-level `assay:` key. ',
          ),
        );
      }
    });

    test('exits with 2 on a file named like a preset in a project that '
        'has no assay_lints package to compare it with', () async {
      final project = await temporaryProject({
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('core')}\n',
        '.dart_tool/package_config.json':
            '{"configVersion": 2, "packages": []}',
      });

      final run = await _config(project);

      expect(run.exitCode, 2);
      expect(run.out, contains('\n  Preset    none\n'));
      expect(
        run.out,
        contains('\n  x ${developmentVariantAddress('core')}: plugins.assay\n'),
      );
      expect(
        unbroken(run.out),
        endsWith(
          ' This file '
          'is named like the preset `core`, and whether it is the '
          'development variant of that preset cannot be told: the preset '
          '`package:assay_lints/core.yaml` cannot be read to compare it with. '
          'Add `assay_lints` to the `dev_dependencies` of the project and '
          'fetch its packages. ',
        ),
      );
    });

    test('exits with 2 in a project that adopts no preset: no rule is on, '
        'and the error points to `init`', () async {
      final project = await temporaryProject({'analysis_options.yaml': ''});

      final run = await _config(project);

      expect(run.exitCode, 2);
      expect(
        run.out,
        startsWith(
          'assay config\n'
          '\n'
          '  Preset    none\n'
          '  Options   analysis_options.yaml\n',
        ),
      );
      expect(
        run.out,
        contains('''

Rules  [0 on * 0 off * 147 not in the rule map]
  - avoid_dynamic                                blocking  not in the rule map
  - avoid_non_null_assertion                     blocking  not in the rule map
  - avoid_swallowed_errors                       blocking  not in the rule map
  - no_placeholder_implementation                blocking  not in the rule map
  - suppression_requires_justification           blocking  not in the rule map
  - no_equal_branches                            blocking  not in the rule map
  - test_requires_assertion                      blocking  not in the rule map
  - no_trivial_assertion                         blocking  not in the rule map
'''),
      );
      expect(
        unbroken(run.out),
        contains('Run `assay init` to adopt a preset.'),
      );
      expect(
        (await _config(project, ['--verbose'])).out,
        contains('\n  Rule map  none\n'),
      );
    });

    test('exits with 2 on a root options file that cannot be read, not '
        'text in UTF-8 or a directory of that name, and says so where it '
        'would say of an empty file that no preset is adopted', () async {
      final notText = await temporaryProject({});
      File(
        p.join(notText, 'analysis_options.yaml'),
      ).writeAsBytesSync(const [0xff, 0xfe, 0x00, 0x80, 0xc3, 0x28]);
      final directory = await temporaryProject({});
      Directory(p.join(directory, 'analysis_options.yaml')).createSync();

      for (final project in [notText, directory]) {
        final run = await _config(project);

        expect(run.exitCode, 2);
        expect(unbroken(run.out), contains('The file cannot be read'));
        expect(unbroken(run.out), isNot(contains('No preset is adopted')));
      }
    });

    test('exits with 2 when it is given an argument', () async {
      final run = await _config(fixtureProject('clean_project'), ['lib']);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(run.err, contains('takes no argument'));
    });

    test('exits with 2 on an option it does not have', () async {
      final run = await _config(fixtureProject('clean_project'), ['--loud']);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(run.err, contains('loud'));
    });

    test('is listed among the commands of the program', () async {
      final run = await _run(['--help'], fixtureProject('clean_project'));

      expect(run.exitCode, 0);
      expect(run.out, contains('  config '));
    });
  });
}

/// The block of the rules, in the plain form, when the eleven rules of the
/// core preset are on and none carries a rule parameter that is printed.
const _coreRulesOn =
    '''

Rules  [11 on * 0 off * 136 not in the rule map]
  + avoid_dynamic                                blocking
  + avoid_non_null_assertion                     blocking
  + avoid_swallowed_errors                       blocking
  + no_placeholder_implementation                blocking
  + suppression_requires_justification           blocking
  + no_equal_branches                            blocking
  + test_requires_assertion                      blocking
  + no_trivial_assertion                         blocking
  + setstate_after_await                         blocking
  + dispose_owned_resources                      blocking
  + no_side_effects_in_build                     blocking
$_rulesNotInCore

''';

/// The lines of the 136 rules under the core preset whose lowest preset is
/// a later one, so that its rule map does not switch them on: twenty-four
/// blocking rules and the advisory ones, in the plain form and without
/// the line break after the last.
const _rulesNotInCore = '''
  - identical_operands                           blocking  not in the rule map
  - duplicate_map_key                            blocking  not in the rule map
  - assignment_as_condition                      blocking  not in the rule map
  - impossible_type_test                         blocking  not in the rule map
  - json_cast_to_typed_collection                blocking  not in the rule map
  - recursive_to_string                          blocking  not in the rule map
  - return_unawaited_in_try                      blocking  not in the rule map
  - for_loop_updates_wrong_variable              blocking  not in the rule map
  - missing_throw                                blocking  not in the rule map
  - test_file_not_collected                      blocking  not in the rule map
  - misspelled_pragma                            blocking  not in the rule map
  - receiver_passed_to_itself                    blocking  not in the rule map
  - future_awaited_too_late                      blocking  not in the rule map
  - incomplete_enum_map_lookup                   blocking  not in the rule map
  - subscription_never_cancelled                 blocking  not in the rule map
  - late_field_never_assigned                    blocking  not in the rule map
  - certificate_check_switched_off               blocking  not in the rule map
  - cleartext_request                            blocking  not in the rule map
  - hard_coded_credential                        blocking  not in the rule map
  - deterministic_encryption                     blocking  not in the rule map
  - avoid_late                                   advisory  not in the rule map
  - no_commented_out_code                        advisory  not in the rule map
  - avoid_unused_parameters                      advisory  not in the rule map
  - no_magic_number                              advisory  not in the rule map
  - avoid_global_mutable_state                   advisory  not in the rule map
  - max_function_length                          advisory  not in the rule map
  - max_cyclomatic_complexity                    advisory  not in the rule map
  - max_cognitive_complexity                     advisory  not in the rule map
  - max_nesting_depth                            advisory  not in the rule map
  - max_parameters                               advisory  not in the rule map
  - max_file_length                              advisory  not in the rule map
  - duplicate_pattern_alternative                advisory  not in the rule map
  - collection_identity_comparison               advisory  not in the rule map
  - duplicate_cascade_assignment                 advisory  not in the rule map
  - constant_condition                           advisory  not in the rule map
  - accessor_reads_other_field                   advisory  not in the rule map
  - unencodable_value_in_to_json                 advisory  not in the rule map
  - cast_to_extension_type                       advisory  not in the rule map
  - enum_value_by_index                          advisory  not in the rule map
  - null_into_non_nullable_future                advisory  not in the rule map
  - complete_error_without_stack_trace           advisory  not in the rule map
  - stringified_async_value                      advisory  not in the rule map
  - tear_off_in_string                           advisory  not in the rule map
  - default_to_string                            advisory  not in the rule map
  - thrown_object_without_to_string              advisory  not in the rule map
  - loop_exits_on_first_pass                     advisory  not in the rule map
  - overwritten_before_read                      advisory  not in the rule map
  - private_field_never_assigned                 advisory  not in the rule map
  - unreachable_extension_member                 advisory  not in the rule map
  - override_changes_default_value               advisory  not in the rule map
  - doubled_slash_in_uri                         advisory  not in the rule map
  - duplicate_test_name                          advisory  not in the rule map
  - duplicate_test_assertion                     advisory  not in the rule map
  - empty_test_group                             advisory  not in the rule map
  - call_method_written_out                      advisory  not in the rule map
  - one_element_collection_read_back             advisory  not in the rule map
  - compare_to_for_equality                      advisory  not in the rule map
  - continue_at_loop_end                         advisory  not in the rule map
  - empty_enum_constant_arguments                advisory  not in the rule map
  - extends_object_written_out                   advisory  not in the rule map
  - local_variable_only_copied                   advisory  not in the rule map
  - foldable_negation                            advisory  not in the rule map
  - return_at_function_end                       advisory  not in the rule map
  - super_call_written_out                       advisory  not in the rule map
  - type_filter_keeps_everything                 advisory  not in the rule map
  - cast_to_own_type                             advisory  not in the rule map
  - catch_only_rethrows                          advisory  not in the rule map
  - mixin_applied_again                          advisory  not in the rule map
  - spread_of_empty_collection                   advisory  not in the rule map
  - keyword_on_wildcard                          advisory  not in the rule map
  - contains_on_map_keys                         advisory  not in the rule map
  - inline_pragma_without_body                   advisory  not in the rule map
  - where_tested_for_emptiness                   advisory  not in the rule map
  - typed_source_copied_with_from                advisory  not in the rule map
  - null_guarded_spread                          advisory  not in the rule map
  - pattern_only_tests_null                      advisory  not in the rule map
  - wildcard_type_matches_everything             advisory  not in the rule map
  - duplicate_local_value                        advisory  not in the rule map
  - ambiguous_if_null_grouping                   advisory  not in the rule map
  - catch_all_case_on_closed_type                advisory  not in the rule map
  - unused_type_parameter                        advisory  not in the rule map
  - type_parameter_shadows_type                  advisory  not in the rule map
  - nullable_to_string                           advisory  not in the rule map
  - nested_future                                advisory  not in the rule map
  - async_callback_to_void_parameter             advisory  not in the rule map
  - always_returns_null                          advisory  not in the rule map
  - always_returns_same_constant                 advisory  not in the rule map
  - loop_over_known_empty                        advisory  not in the rule map
  - constant_index_in_indexed_loop               advisory  not in the rule map
  - empty_block                                  advisory  not in the rule map
  - getter_hides_super_field                     advisory  not in the rule map
  - top_level_shadows_inherited_member           advisory  not in the rule map
  - copy_with_misses_field                       advisory  not in the rule map
  - else_after_leaving_branch                    advisory  not in the rule map
  - uneven_digit_groups                          advisory  not in the rule map
  - inferable_type_arguments_written_out         advisory  not in the rule map
  - chained_assignment                           advisory  not in the rule map
  - record_inside_record                         advisory  not in the rule map
  - shorthand_inside_shorthand                   advisory  not in the rule map
  - named_positional_record_field                advisory  not in the rule map
  - getter_renames_representation                advisory  not in the rule map
  - local_declared_outside_its_block             advisory  not in the rule map
  - mergeable_switch_cases                       advisory  not in the rule map
  - enum_compared_in_if_chain                    advisory  not in the rule map
  - static_field_without_shorthand               advisory  not in the rule map
  - constructor_could_be_const                   advisory  not in the rule map
  - public_representation_field                  advisory  not in the rule map
  - private_exception_thrown                     advisory  not in the rule map
  - duplicate_enum_constant                      advisory  not in the rule map
  - element_read_from_filter                     advisory  not in the rule map
  - weak_random_for_secret                       advisory  not in the rule map
  - weak_hash_for_secret                         advisory  not in the rule map
  - secret_in_log                                advisory  not in the rule map
  - flexible_outside_flex                        blocking  not in the rule map
  - widget_builds_itself                         blocking  not in the rule map
  - widget_access_in_state_constructor           blocking  not in the rule map
  - lookup_through_outer_context                 blocking  not in the rule map
  - avoid_widget_returning_methods               advisory  not in the rule map
  - max_widget_nesting                           advisory  not in the rule map
  - avoid_shrink_wrap_in_scrollables             advisory  not in the rule map
  - listener_never_removed                       advisory  not in the rule map
  - lifecycle_super_call_order                   advisory  not in the rule map
  - update_render_object_misses_property         advisory  not in the rule map
  - text_field_without_value_channel             advisory  not in the rule map
  - gesture_detector_without_handler             advisory  not in the rule map
  - media_query_of_for_one_property              advisory  not in the rule map
  - opacity_around_image                         advisory  not in the rule map
  - stateful_widget_without_state                advisory  not in the rule map
  - render_object_setter_without_equality_check  advisory  not in the rule map
  - state_changed_outside_set_state              advisory  not in the rule map
  - several_public_widgets_in_file               advisory  not in the rule map
  - gap_boxes_instead_of_spacing                 advisory  not in the rule map
  - image_without_semantics                      advisory  not in the rule map
  - javascript_channel_open_to_any_page          advisory  not in the rule map
  - link_parameter_opened_unchecked              advisory  not in the rule map
  - secret_in_plain_preferences                  advisory  not in the rule map''';

typedef _Run = ({int exitCode, String out, String err});

/// Runs `config` with [arguments] in the project at [project].
Future<_Run> _config(
  String project, [
  List<String> arguments = const [],
  bool outIsTerminal = false,
]) => _run(['config', ...arguments], project, outIsTerminal: outIsTerminal);

Future<_Run> _run(
  List<String> arguments,
  String workingDirectory, {
  bool outIsTerminal = false,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    CommandEnvironment(
      workingDirectory: workingDirectory,
      out: out,
      err: err,
      outIsTerminal: outIsTerminal,
    ),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
