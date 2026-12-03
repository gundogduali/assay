/// The end-to-end matrix of the program on an application that uses
/// Flutter and is not published: every command of the program, both hosts
/// under each preset, the fixes, the cross-file checks in the gate on a
/// change and the asset checks, which stay out of it. See
/// `../support/matrix_runs.dart` for what the matrix is and how its files
/// share the program and the analysis servers.
///
/// The fixture has one violation of each of the 159 rules of assay, one
/// result of each of the five cross-file checks (two of `duplicated_code`,
/// one in each of two cards that copy one another) and one of each of the
/// three asset checks: every rule and check that the program has. The
/// places of the violations are read off the fixture's source by hand.
///
/// Where the SDK that runs the tests reports the defect of a rule itself,
/// under the preset in effect, by the diagnostic the rule names, both hosts
/// leave its violation to that diagnostic, which the standard analysis then
/// reports at the same line: the expectations below take the rules from
/// the SDK and the configuration as the hosts do, so that they hold on every
/// SDK the tests run on.
///
/// It is slow, and needs the network: the activation and the analysis
/// server fetch the packages the program and the plugin depend on.
@Tags(['slow', 'end_to_end'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/hosts.dart';
import '../support/json_schema.dart';
import '../support/markup.dart';
import '../support/matrix_project.dart';
import '../support/matrix_runs.dart';
import '../support/sarif_structure.dart';

const _fixture = 'matrix_application';

/// The violations of the rules of the core preset, one of each, which every
/// preset reports: the blocking rules but those that wait in a later preset.
const _ofCoreRules = [
  'avoid_swallowed_errors lib/errors.dart:5:5',
  'no_placeholder_implementation lib/errors.dart:11:17',
  'no_equal_branches lib/errors.dart:15:3',
  'suppression_requires_justification lib/errors.dart:22:1',
  'dispose_owned_resources lib/search.dart:13:9',
  'setstate_after_await lib/search.dart:18:5',
  'no_side_effects_in_build lib/search.dart:27:18',
  'avoid_dynamic lib/values.dart:2:1',
  'avoid_non_null_assertion lib/values.dart:5:35',
  'test_requires_assertion test/app_tests.dart:5:3',
  'no_trivial_assertion test/app_tests.dart:11:5',
];

/// The violations of every rule, one of each, in the order of the files and
/// of the places in each, which the strict preset reports, and the
/// recommended preset but for the forty-four rules that wait in strict. The
/// limits of the fixture's own options file and the limits of both presets
/// put the same functions over them.
const _ofEveryRule = [
  'accessor_reads_other_field lib/checks.dart:13:11',
  'identical_operands lib/checks.dart:30:25',
  'duplicate_map_key lib/checks.dart:33:51',
  'assignment_as_condition lib/checks.dart:38:7',
  'collection_identity_comparison lib/checks.dart:43:45',
  'constant_condition lib/checks.dart:46:38',
  'duplicate_pattern_alternative lib/checks.dart:50:17',
  'duplicate_cascade_assignment lib/checks.dart:57:3',
  'ambiguous_if_null_grouping lib/checks.dart:60:24',
  'discarded_new_value lib/collections.dart:5:3',
  'json_number_cast_to_double lib/collections.dart:11:5',
  'collection_as_map_key lib/collections.dart:14:21',
  'mutating_cascade_assigned lib/collections.dart:18:39',
  'doubled_slash_in_uri lib/copies.dart:1:8',
  'override_changes_default_value lib/copies.dart:12:17',
  'copy_with_misses_field lib/copies.dart:27:36',
  'avoid_swallowed_errors lib/errors.dart:5:5',
  'no_placeholder_implementation lib/errors.dart:11:17',
  'no_equal_branches lib/errors.dart:15:3',
  'suppression_requires_justification lib/errors.dart:22:1',
  'no_commented_out_code lib/errors.dart:28:3',
  'avoid_unused_parameters lib/errors.dart:36:33',
  'missing_throw lib/flow.dart:4:5',
  'overwritten_before_read lib/flow.dart:10:7',
  'always_returns_null lib/flow.dart:16:9',
  'always_returns_same_constant lib/flow.dart:22:6',
  'empty_block lib/flow.dart:33:14',
  'recursive_to_string lib/futures.dart:6:32',
  'return_unawaited_in_try lib/futures.dart:22:12',
  'inferable_type_arguments_written_out lib/futures.dart:29:44',
  'null_into_non_nullable_future lib/futures.dart:29:56',
  'complete_error_without_stack_trace lib/futures.dart:36:5',
  'stringified_async_value lib/futures.dart:41:52',
  'tear_off_in_string lib/futures.dart:47:30',
  'default_to_string lib/futures.dart:50:31',
  'thrown_object_without_to_string lib/futures.dart:53:21',
  'nullable_to_string lib/futures.dart:56:45',
  'nested_future lib/futures.dart:59:23',
  'async_callback_to_void_parameter lib/futures.dart:62:47',
  'late_field_never_assigned lib/guarded.dart:11:12',
  'duplicate_local_value lib/guarded.dart:31:9',
  'element_read_from_filter lib/guarded.dart:36:72',
  'lookup_through_outer_context lib/guarded.dart:43:40',
  'state_changed_outside_set_state lib/layout.dart:15:5',
  'gap_boxes_instead_of_spacing lib/layout.dart:19:41',
  'max_parameters lib/limits.dart:2:8',
  'max_nesting_depth lib/limits.dart:13:5',
  'max_cyclomatic_complexity lib/limits.dart:30:6',
  'max_cognitive_complexity lib/limits.dart:50:14',
  'max_file_length lib/long_function.dart:1:1',
  'max_function_length lib/long_function.dart:2:8',
  'for_loop_updates_wrong_variable lib/loops.dart:13:38',
  'loop_exits_on_first_pass lib/loops.dart:23:5',
  'loop_over_known_empty lib/loops.dart:31:5',
  'constant_index_in_indexed_loop lib/loops.dart:41:14',
  'empty_enum_constant_arguments lib/needless.dart:2:17',
  'extends_object_written_out lib/needless.dart:5:13',
  'super_call_written_out lib/needless.dart:7:13',
  'call_method_written_out lib/needless.dart:11:47',
  'one_element_collection_read_back lib/needless.dart:14:27',
  'compare_to_for_equality lib/needless.dart:17:38',
  'foldable_negation lib/needless.dart:20:30',
  'type_filter_keeps_everything lib/needless.dart:23:53',
  'cast_to_own_type lib/needless.dart:26:50',
  'continue_at_loop_end lib/needless.dart:32:5',
  'local_variable_only_copied lib/needless.dart:34:9',
  'return_at_function_end lib/needless.dart:37:3',
  'else_after_leaving_branch lib/needless.dart:44:5',
  'catch_only_rethrows lib/needless.dart:53:5',
  'truncating_comparator lib/numbers.dart:5:33',
  'remainder_for_wrapping lib/numbers.dart:8:40',
  'first_where_without_or_else lib/numbers.dart:12:12',
  'parse_of_user_input lib/numbers.dart:24:46',
  'where_tested_for_emptiness lib/patterns.dart:5:35',
  'typed_source_copied_with_from lib/patterns.dart:8:38',
  'null_guarded_spread lib/patterns.dart:13:3',
  'pattern_only_tests_null lib/patterns.dart:18:12',
  'wildcard_type_matches_everything lib/patterns.dart:25:3',
  'enum_compared_in_if_chain lib/patterns.dart:31:3',
  'constructor_could_be_const lib/patterns.dart:40:3',
  'private_exception_thrown lib/patterns.dart:46:7',
  'duplicate_enum_constant lib/precise.dart:5:3',
  'incomplete_enum_map_lookup lib/precise.dart:16:32',
  'misspelled_pragma lib/precise.dart:19:9',
  'receiver_passed_to_itself lib/precise.dart:23:35',
  'future_awaited_too_late lib/precise.dart:27:9',
  'subscription_never_cancelled lib/precise.dart:36:5',
  'render_object_setter_without_equality_check lib/render.dart:12:7',
  'update_render_object_misses_property lib/render.dart:27:67',
  'stateful_widget_without_state lib/render.dart:31:7',
  'max_widget_nesting lib/screens.dart:9:47',
  'avoid_shrink_wrap_in_scrollables lib/screens.dart:37:18',
  'dispose_owned_resources lib/search.dart:13:9',
  'static_field_without_shorthand lib/search.dart:17:32',
  'setstate_after_await lib/search.dart:18:5',
  'avoid_widget_returning_methods lib/search.dart:23:10',
  'no_side_effects_in_build lib/search.dart:27:18',
  'hard_coded_credential lib/security.dart:13:22',
  'certificate_check_switched_off lib/security.dart:17:44',
  'cleartext_request lib/security.dart:21:14',
  'deterministic_encryption lib/security.dart:25:30',
  'weak_random_for_secret lib/security.dart:28:32',
  'weak_hash_for_secret lib/security.dart:32:5',
  'secret_in_log lib/security.dart:35:43',
  'typedef_for_primitive lib/shapes.dart:4:9',
  'same_type_positional_fields lib/shapes.dart:7:1',
  'exposed_mutable_collection lib/shapes.dart:15:21',
  'substring_of_display_text lib/shapes.dart:27:46',
  'getter_hides_super_field lib/src/members.dart:22:11',
  'top_level_shadows_inherited_member lib/src/members.dart:25:31',
  'private_field_never_assigned lib/src/members.dart:30:8',
  'unreachable_extension_member lib/src/members.dart:39:12',
  'mixin_applied_again lib/style.dart:10:31',
  'inline_pragma_without_body lib/style.dart:15:3',
  'spread_of_empty_collection lib/style.dart:24:33',
  'keyword_on_wildcard lib/style.dart:28:3',
  'contains_on_map_keys lib/style.dart:33:54',
  'mergeable_switch_cases lib/style.dart:40:5',
  'uneven_digit_groups lib/tidy.dart:2:15',
  'chained_assignment lib/tidy.dart:11:3',
  'record_inside_record lib/tidy.dart:16:1',
  'named_positional_record_field lib/tidy.dart:19:6',
  'shorthand_inside_shorthand lib/tidy.dart:46:29',
  'public_representation_field lib/tidy.dart:49:27',
  'getter_renames_representation lib/tidy.dart:51:11',
  'local_declared_outside_its_block lib/tidy.dart:56:9',
  'unencodable_value_in_to_json lib/types.dart:21:64',
  'impossible_type_test lib/types.dart:25:27',
  'json_cast_to_typed_collection lib/types.dart:28:37',
  'cast_to_extension_type lib/types.dart:31:32',
  'enum_value_by_index lib/types.dart:34:28',
  'catch_all_case_on_closed_type lib/types.dart:40:3',
  'unused_type_parameter lib/types.dart:44:14',
  'type_parameter_shadows_type lib/types.dart:47:13',
  'avoid_dynamic lib/values.dart:2:1',
  'avoid_non_null_assertion lib/values.dart:5:35',
  'no_magic_number lib/values.dart:8:65',
  'avoid_global_mutable_state lib/values.dart:11:5',
  'avoid_late lib/values.dart:16:15',
  'javascript_channel_open_to_any_page lib/web_bridge.dart:11:14',
  'link_parameter_opened_unchecked lib/web_bridge.dart:21:26',
  'secret_in_plain_preferences lib/web_bridge.dart:27:17',
  'flexible_outside_flex lib/widgets.dart:14:21',
  'media_query_of_for_one_property lib/widgets.dart:15:23',
  'opacity_around_image lib/widgets.dart:16:7',
  'image_without_semantics lib/widgets.dart:16:38',
  'gesture_detector_without_handler lib/widgets.dart:17:7',
  'text_field_without_value_channel lib/widgets.dart:18:7',
  'widget_builds_itself lib/widgets.dart:19:7',
  'several_public_widgets_in_file lib/widgets.dart:25:7',
  'widget_access_in_state_constructor lib/widgets.dart:38:14',
  'listener_never_removed lib/widgets.dart:45:5',
  'lifecycle_super_call_order lib/widgets.dart:46:5',
  'test_file_not_collected test/app_tests.dart:4:6',
  'test_requires_assertion test/app_tests.dart:5:3',
  'no_trivial_assertion test/app_tests.dart:11:5',
  'duplicate_test_assertion test/app_tests.dart:18:7',
  'duplicate_test_name test/app_tests.dart:21:10',
  'empty_test_group test/app_tests.dart:26:3',
];

/// The violations of the 42 rules that have a fix there under the
/// recommended preset.
const _fixable = [
  'duplicate_pattern_alternative lib/checks.dart:50:17',
  'json_number_cast_to_double lib/collections.dart:11:5',
  'mutating_cascade_assigned lib/collections.dart:18:39',
  'doubled_slash_in_uri lib/copies.dart:1:8',
  'no_commented_out_code lib/errors.dart:28:3',
  'missing_throw lib/flow.dart:4:5',
  'overwritten_before_read lib/flow.dart:10:7',
  'return_unawaited_in_try lib/futures.dart:22:12',
  'complete_error_without_stack_trace lib/futures.dart:36:5',
  'tear_off_in_string lib/futures.dart:47:30',
  'empty_enum_constant_arguments lib/needless.dart:2:17',
  'extends_object_written_out lib/needless.dart:5:13',
  'super_call_written_out lib/needless.dart:7:13',
  'call_method_written_out lib/needless.dart:11:47',
  'one_element_collection_read_back lib/needless.dart:14:27',
  'compare_to_for_equality lib/needless.dart:17:38',
  'foldable_negation lib/needless.dart:20:30',
  'cast_to_own_type lib/needless.dart:26:50',
  'continue_at_loop_end lib/needless.dart:32:5',
  'local_variable_only_copied lib/needless.dart:34:9',
  'return_at_function_end lib/needless.dart:37:3',
  'catch_only_rethrows lib/needless.dart:53:5',
  'truncating_comparator lib/numbers.dart:5:33',
  'remainder_for_wrapping lib/numbers.dart:8:40',
  'where_tested_for_emptiness lib/patterns.dart:5:35',
  'typed_source_copied_with_from lib/patterns.dart:8:38',
  'null_guarded_spread lib/patterns.dart:13:3',
  'pattern_only_tests_null lib/patterns.dart:18:12',
  'wildcard_type_matches_everything lib/patterns.dart:25:3',
  'dispose_owned_resources lib/search.dart:13:9',
  'setstate_after_await lib/search.dart:18:5',
  'weak_random_for_secret lib/security.dart:28:32',
  'mixin_applied_again lib/style.dart:10:31',
  'inline_pragma_without_body lib/style.dart:15:3',
  'spread_of_empty_collection lib/style.dart:24:33',
  'keyword_on_wildcard lib/style.dart:28:3',
  'contains_on_map_keys lib/style.dart:33:54',
  'cast_to_extension_type lib/types.dart:31:32',
  'media_query_of_for_one_property lib/widgets.dart:15:23',
  'gesture_detector_without_handler lib/widgets.dart:17:7',
  'lifecycle_super_call_order lib/widgets.dart:46:5',
  'duplicate_test_assertion test/app_tests.dart:18:7',
];

/// The results of each cross-file check, in the order of the files: one of
/// each, but `duplicated_code`, which reports the region of each copy.
const _ofEveryCrossFileCheck = [
  'unused_l10n assets/translations/en.json:3:3',
  'unnecessary_nullable lib/greetings.dart:2:22',
  'unused_code lib/greetings.dart:8:8',
  'unused_files lib/leftover.dart:1:1',
  'duplicated_code lib/order_card.dart:6:18',
  'duplicated_code lib/return_card.dart:6:19',
];

/// The result of each asset check, which has no line, in the order of the
/// files.
const _ofEveryAssetCheck = [
  'missing_asset_variants assets/images/icon.png',
  'oversized_assets assets/images/logo.png',
  'unused_assets assets/images/unused.png',
];

/// The result of each project-file check, in the order of the files: the
/// manifest's three, the shipped secret and the property list's.
const _ofEveryProjectFileCheck = [
  'debuggable_app android/app/src/main/AndroidManifest.xml:6:9',
  'app_backup_allowed android/app/src/main/AndroidManifest.xml:7:9',
  'exported_component_without_permission '
      'android/app/src/main/AndroidManifest.xml:19:13',
  'secret_in_shipped_file assets/config/service.json:3:19',
  'cleartext_traffic_allowed ios/Runner/Info.plist:11:3',
];

/// The results of the project-file checks in [sarif], a SARIF document,
/// each as `<baseline state> <level> <check>`.
List<String> _ofProjectFilesIn(Object? sarif) {
  final checks = {
    for (final analysis in projectFileAnalyses) analysis.check.key,
  };
  return [
    if (sarif case {'runs': [{'results': final List<Object?> results}]})
      for (final result in results)
        if (result case {
          'ruleId': final String rule,
          'level': final String level,
          'baselineState': final String state,
        } when checks.contains(rule))
          '$state $level $rule',
  ];
}

/// How many entries the baseline of the fixture has: one for each violation
/// of a rule, or of the diagnostic of the SDK that the rule leaves its place
/// to, and one for each whole-project result, of the cross-file checks and
/// of the project-file checks. The recommended preset reports no other SDK
/// lint in the fixture.
const _entriesOfTheFixture = 126;

/// What `lib/greetings.dart` holds once a violation of `avoid_dynamic` is
/// added at 5:1, in a function that the application uses.
String _withDynamic(String greetings) =>
    greetings.replaceFirst('String farewell(', 'dynamic farewell(');

/// The violations of [_ofEveryRule] that [preset] reports: those of the
/// rules whose lowest preset it is or comes after.
List<String> _ofRulesOf(Preset preset) => [
  for (final violation in _ofEveryRule)
    if ((ruleRegistry.find(violation.split(' ').first)?.lowestPreset.index ??
            Preset.values.length) <=
        preset.index)
      violation,
];

/// The rules whose violations in the project at [root] both hosts leave to
/// the standard analysis of the SDK that runs the tests, under the
/// configuration the project has now: that analysis reports the diagnostic
/// each names by its `reportedBySdk` there. The violation each of them has
/// in the fixture is of a form that the diagnostic reports.
Future<Set<String>> _leftToSdkIn(String root) async {
  final project = Project(root);
  try {
    final configuration = project.readConfiguration(ruleRegistry);
    return {
      for (final rule in ruleRegistry.rules)
        if (rule.reportedBySdk?.isReportedUnder(configuration, sdk: .running) ??
            false)
          rule.name,
    };
  } finally {
    await project.dispose();
  }
}

/// [violations] but those of the rules named in [left].
List<String> _without(Iterable<String> violations, Set<String> left) => [
  for (final violation in violations)
    if (!left.contains(violation.split(' ').first)) violation,
];

/// What the standard analysis reports at the line of each of [violations]
/// whose rule is named in [left], by the diagnostic that rule names: each
/// as `<code> <file>:<line>`.
Set<String> _ofSdkAt(Iterable<String> violations, Set<String> left) => {
  for (final violation in violations)
    if (violation.split(' ') case [
      final rule,
      final place,
    ] when left.contains(rule))
      if (ruleRegistry.find(rule)?.reportedBySdk case final diagnostic?)
        '${diagnostic.code} ${place.substring(0, place.lastIndexOf(':'))}',
};

/// Each diagnostic of [analyzed] as `<code> <file>:<line>`.
Set<String> _codesAndLinesOf(AnalysisRun analyzed) => {
  for (final diagnostic in analyzed.diagnostics)
    if (diagnostic.split(' ') case [_, final code, final place])
      '$code ${place.substring(0, place.lastIndexOf(':'))}',
};

/// How [violations] count in the last line of a console report:
/// `<blocking> blocking * <advisory> advisory`.
String _counted(Iterable<String> violations) {
  final blocking = violations
      .where(
        (violation) =>
            ruleRegistry.find(violation.split(' ').first)?.tier ==
            Tier.blocking,
      )
      .length;
  return '$blocking blocking * ${violations.length - blocking} advisory';
}

/// The rules of [violations], each as `<rule> <file>:<line>:<column>`.
Set<String> _rulesOf(Iterable<String> violations) => {
  for (final violation in violations) violation.split(' ').first,
};

void main() {
  final runs = MatrixRuns(_fixture);

  group('the fixture application', () {
    test('uses Flutter, is not published, has assay_lints, by path, as its '
        'one development dependency, names neither the rules and the '
        'plugin nor the program, adopts the development variant of the '
        'recommended preset and declares its assets', () {
      final root = fixtureProject(_fixture);
      final pubspec =
          loadYaml(File(p.join(root, 'pubspec.yaml')).readAsStringSync())
              as YamlMap;
      final options =
          loadYaml(File(p.join(root, optionsFile)).readAsStringSync())
              as YamlMap;

      expect(pubspec['publish_to'], 'none');
      expect(pubspec['dev_dependencies'], {
        'assay_lints': {'path': '../../../../assay_lints'},
      });
      expect(
        (pubspec['dependencies'] as YamlMap).keys,
        allOf(contains('flutter'), isNot(contains('assay'))),
      );
      expect(pubspec.keys, isNot(contains('dependency_overrides')));
      expect(pubspec['flutter'], {
        'assets': ['assets/config/', 'assets/images/', 'assets/translations/'],
      });
      expect(
        options['include'],
        '../../../../../development_variants/recommended.yaml',
      );
    });

    test('holds one violation of each rule of assay, a result of each '
        'cross-file check, one of each asset check and one of each '
        'project-file check', () {
      expect(_rulesOf(_ofEveryRule), {
        for (final rule in ruleRegistry.rules) rule.name,
      });
      expect(_ofEveryRule, hasLength(ruleRegistry.rules.length));
      expect(_rulesOf(_ofEveryCrossFileCheck), {
        for (final analysis in crossFileAnalyses) analysis.check.key,
      });
      expect(_rulesOf(_ofEveryAssetCheck), {
        for (final check in AssetCheck.values) check.key,
      });
      expect(_rulesOf(_ofEveryProjectFileCheck), {
        for (final analysis in projectFileAnalyses) analysis.check.key,
      });
      expect(_ofCoreRules, _ofRulesOf(Preset.core));
      expect(_ofCoreRules, [
        for (final violation in _ofCoreRules)
          if (ruleRegistry.find(violation.split(' ').first)?.tier ==
              Tier.blocking)
            violation,
      ]);
    });
  });

  group('the application, with the real program and the real standard '
      'analysis command:', () {
    test('under each of the three presets, both hosts report the same '
        'violations of the rules of assay, by rule, file, line and '
        'column: under core one of each rule of core, under recommended one '
        'of each rule but the forty-four that wait in strict, and under '
        'strict one of each rule; neither host warns of the options file or '
        'the pubspec, and both fail', () async {
      final project = await runs.setUpProject();
      final options = project.read(optionsFile);
      final expected = {
        'core': _ofCoreRules,
        'recommended': _ofRulesOf(Preset.recommended),
        'strict': _ofEveryRule,
      };

      for (final MapEntry(key: preset, value: every) in expected.entries) {
        project.write(optionsFile, adopting(options, preset));
        final left = await _leftToSdkIn(project.root);
        final violations = _without(every, left);
        final analyzed = await runs.analyze(project, preset);
        final checked = await runs.assay(project, [
          'check',
          '--reporter',
          'json',
        ]);

        expect(ofAssay(analyzed), violations.toSet(), reason: preset);
        expect(violationsOf(checked), violations, reason: preset);
        expect(
          _codesAndLinesOf(analyzed),
          containsAll(_ofSdkAt(every, left)),
          reason: preset,
        );
        expect(
          resultOf(checked)['config'],
          containsPair('preset', preset),
          reason: preset,
        );
        expect(
          analyzed.diagnostics,
          everyElement(
            isNot(anyOf(contains(optionsFile), contains('pubspec.yaml'))),
          ),
          reason: preset,
        );
        expect(analyzed.exitCode, isNot(0), reason: preset);
        expect(checked.exitCode, 1, reason: '$preset: ${checked.err}');
      }
    });

    test('check fails on the standing violations and `baseline update '
        '--add` records them with the cross-file results; check then '
        'passes, and fails with --no-baseline; config prints the preset, '
        'the versions, the rules and the asset checks; and once a later '
        'violation is recorded, `gate --scope project` passes against the '
        'baseline and prints its size and its two growth records', () async {
      final project = await runs.setUpProject();
      final counted = _counted(
        _without(
          _ofRulesOf(Preset.recommended),
          await _leftToSdkIn(project.root),
        ),
      );

      final before = await runs.assay(project, ['check']);
      final adopting = await runs.assay(project, [
        'baseline',
        'update',
        '--add',
      ]);
      final adopted = Baseline.parse(project.read(Baseline.fileName));
      final known = await runs.assay(project, ['check']);
      final everything = await runs.assay(project, ['check', '--no-baseline']);
      final config = await runs.assay(project, ['config']);
      project.write(
        'lib/greetings.dart',
        _withDynamic(project.read('lib/greetings.dart')),
      );
      final growing = await runs.assay(project, [
        'baseline',
        'update',
        '--add',
      ]);
      final judged = await runs.assay(project, ['gate', '--scope', 'project']);

      expect(before.exitCode, 1, reason: before.err);
      expect(rowsOfBox(before.out, 'x FAIL').first, startsWith('$counted * '));
      expect(adopting.exitCode, 0, reason: adopting.err);
      expect(adopted.entries, hasLength(_entriesOfTheFixture));
      expect(known.exitCode, 0, reason: known.err);
      expect(
        rowsOfBox(known.out, 'ok PASS').first,
        startsWith('0 blocking * 0 advisory * '),
      );
      expect(everything.exitCode, 1, reason: everything.err);
      expect(rowsOfBox(everything.out, 'x FAIL').first, startsWith(counted));
      expect(config.exitCode, 0, reason: config.err);
      expect(
        config.out,
        allOf(
          startsWith('+- assay config ---'),
          contains('\n| Preset    recommended (development variant) '),
          contains('\n| Options   analysis_options.yaml '),
          contains(
            '\n| Versions  assay_cli $assayVersion = assay_lints '
            '$assayVersion  ok ',
          ),
          contains(' 115 on * 0 off * 44 not in the rule map -+\n'),
        ),
      );
      expect(
        config.out,
        allOf(
          stringContainsInOrder([
            '\n| +  max_file_length                              advisory ',
            '\n|      exclude: ["test/**","integration_test/**",'
                '"test_driver/**"] ',
            '\n|      max: 64 ',
          ]),
          stringContainsInOrder([
            '\n+- Asset checks -',
            ' 3 on * 0 off -+\n',
            '\n| + unused_assets ',
            '\n| + oversized_assets ',
            '\n|   max_kb  {"1.0x":1,"2.0x":1000,"3.0x":1500} ',
            '\n| + missing_asset_variants ',
          ]),
          contains('\n| ok No configuration errors '),
        ),
      );
      expect(growing.exitCode, 0, reason: growing.err);
      expect(judged.exitCode, 0, reason: judged.err);
      expect(
        boxesIn(judged.out).firstWhere((box) => box.title == 'Baseline').right,
        '${_entriesOfTheFixture + 1} entries',
      );
      expect(rowsOfBox(judged.out, 'Baseline'), [
        'Removed in this run  none',
        '',
        'Growth record  Time                  Added',
        '------------------------------------------',
        matches(
          RegExp(
            r'^ +1  \d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ +'
            '$_entriesOfTheFixture\$',
          ),
        ),
        matches(RegExp(r'^ +2  \d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ +1$')),
      ]);
      expect(
        rowsOfBox(judged.out, 'ok PASS').first,
        startsWith('0 blocking * 0 advisory * '),
      );
    });

    test('in a throwaway repository, as CI judges it, one run of `gate '
        '--scope project` writes the SARIF, GitHub and GitLab reports to '
        'files, with the new violation as failing and the known ones as '
        'known, the results of the project-file checks among them as '
        'advisory, and the security class of each rule and project-file '
        'check of security in the SARIF, prints how much the baseline grew '
        'since the previous commit, and fails', () async {
      final project = await runs.setUpProject(inRepository: true);
      final repository =
          project.repository ?? fail('The project is in no repository.');
      final adopting = await runs.assay(project, [
        'baseline',
        'update',
        '--add',
      ]);
      final before = repository.currentCommit;
      repository.commit('Adopt assay with a baseline');
      project.write(
        'lib/greetings.dart',
        _withDynamic(project.read('lib/greetings.dart')),
      );
      final judged = await runs.assay(project, [
        'gate',
        '--scope',
        'project',
        '--reporter',
        'console',
        '--reporter',
        'sarif:reports/assay.sarif',
        '--reporter',
        'github:reports/github.txt',
        '--reporter',
        'gitlab:reports/gitlab.json',
      ]);

      expect(adopting.exitCode, 0, reason: adopting.err);
      expect(judged.exitCode, 1, reason: judged.err);
      expect(rowsOfBox(judged.out, 'Baseline'), [
        'Removed in this run  none',
        'Added since          the previous commit ${before.substring(0, 12)}: '
            '$_entriesOfTheFixture entries',
      ]);
      expect(
        boxesIn(judged.out).firstWhere((box) => box.title == 'Baseline').right,
        '$_entriesOfTheFixture entries',
      );
      expect(judged.out, contains('lib/greetings.dart'));
      expect(
        rowsOfBox(judged.out, 'x FAIL').first,
        startsWith('1 blocking * 0 advisory * '),
      );
      final sarif = jsonDecode(project.read('reports/assay.sarif'));
      expect(sarifMismatches(sarif), isEmpty);
      expect(
        {
          if (sarif case {
            'runs': [
              {'tool': {'driver': {'rules': final List<Object?> rules}}},
            ],
          })
            for (final rule in rules)
              if (rule case {
                'id': final String id,
                'properties': {
                  'tags': final List<Object?> tags,
                  'security-severity': final String severity,
                },
              })
                id: [...tags, severity],
        },
        {
          'hard_coded_credential': [
            'security',
            'external/cwe/cwe-798',
            'external/cwe/cwe-321',
            'external/owasp-mobile-2024/m1',
            '7.8',
          ],
          'certificate_check_switched_off': [
            'security',
            'external/cwe/cwe-295',
            'external/owasp-mobile-2024/m5',
            '8.1',
          ],
          'cleartext_request': [
            'security',
            'external/cwe/cwe-319',
            'external/owasp-mobile-2024/m5',
            '7.4',
          ],
          'deterministic_encryption': [
            'security',
            'external/cwe/cwe-327',
            'external/cwe/cwe-1204',
            'external/owasp-mobile-2024/m10',
            '7.0',
          ],
          'weak_random_for_secret': [
            'security',
            'external/cwe/cwe-338',
            'external/owasp-mobile-2024/m10',
            '5.9',
          ],
          'weak_hash_for_secret': [
            'security',
            'external/cwe/cwe-328',
            'external/cwe/cwe-916',
            'external/owasp-mobile-2024/m10',
            '5.3',
          ],
          'secret_in_log': [
            'security',
            'external/cwe/cwe-532',
            'external/owasp-mobile-2024/m9',
            '4.3',
          ],
          'javascript_channel_open_to_any_page': [
            'security',
            'external/cwe/cwe-749',
            'external/owasp-mobile-2024/m8',
            '6.1',
          ],
          'link_parameter_opened_unchecked': [
            'security',
            'external/cwe/cwe-601',
            'external/cwe/cwe-939',
            'external/owasp-mobile-2024/m4',
            '6.1',
          ],
          'secret_in_plain_preferences': [
            'security',
            'external/cwe/cwe-312',
            'external/cwe/cwe-922',
            'external/owasp-mobile-2024/m9',
            '5.5',
          ],
          'debuggable_app': [
            'security',
            'external/cwe/cwe-489',
            'external/owasp-mobile-2024/m8',
            '6.5',
          ],
          'app_backup_allowed': [
            'security',
            'external/cwe/cwe-530',
            'external/owasp-mobile-2024/m9',
            '3.9',
          ],
          'exported_component_without_permission': [
            'security',
            'external/cwe/cwe-926',
            'external/owasp-mobile-2024/m8',
            '5.3',
          ],
          'secret_in_shipped_file': [
            'security',
            'external/cwe/cwe-798',
            'external/cwe/cwe-540',
            'external/owasp-mobile-2024/m1',
            '7.8',
          ],
          'cleartext_traffic_allowed': [
            'security',
            'external/cwe/cwe-319',
            'external/owasp-mobile-2024/m5',
            '5.9',
          ],
        },
      );
      final results = [
        if (sarif case {'runs': [{'results': final List<Object?> results}]})
          for (final result in results)
            if (result case {
              'ruleId': final String rule,
              'baselineState': final String state,
            })
              '$state $rule',
      ];
      expect(results, hasLength(_entriesOfTheFixture + 1));
      expect(results.where((result) => result.startsWith('new ')), [
        'new avoid_dynamic',
      ]);
      expect(_ofProjectFilesIn(sarif), [
        'unchanged note debuggable_app',
        'unchanged note app_backup_allowed',
        'unchanged note exported_component_without_permission',
        'unchanged note secret_in_shipped_file',
        'unchanged note cleartext_traffic_allowed',
      ]);
      final github = LineSplitter.split(project.read('reports/github.txt'));
      expect(github.where((line) => line.startsWith('::error ')), [
        startsWith('::error file=lib/greetings.dart,line=5,'),
      ]);
      expect(
        github.where((line) => line.startsWith('::notice ')),
        hasLength(_entriesOfTheFixture),
      );
      final gitlab = jsonDecode(project.read('reports/gitlab.json'));
      expect(gitlab, isA<List<Object?>>());
      expect(
        [
          for (final entry in gitlab as List<Object?>)
            if (entry case {
              'check_name': final String rule,
              'location': {'path': final String path},
            })
              '$rule $path',
        ],
        allOf(
          hasLength(_entriesOfTheFixture + 1),
          contains('avoid_dynamic lib/greetings.dart'),
        ),
      );
    });

    test('`metrics` prints the metric report on the console and writes it '
        'as JSON and as HTML in one run, with the two cards that copy one '
        'another among the files with most duplicated lines, and exits with '
        '0', () async {
      final project = await runs.setUpProject();

      final measured = await runs.assay(project, [
        'metrics',
        '--reporter',
        'console',
        '--reporter',
        'json:reports/metrics.json',
        '--reporter',
        'html:reports/metrics.html',
      ]);

      expect(measured.exitCode, 0, reason: measured.err);
      expect(
        measured.out,
        allOf(
          startsWith('+- assay metrics ---'),
          contains('| Preset  recommended (development variant) '),
          contains('| Files   34 '),
          matches(RegExp(r'\| ! +16  lib/limits\.dart +30:6 +isEarly ')),
          matches(RegExp(r'\| ! +64  lib/long_function\.dart +2:8 +song ')),
          matches(
            RegExp(
              r'\| +91\.4% +21/23  lib/order_card\.dart +\|\n'
              r'\| +91\.4% +21/23  lib/return_card\.dart +\|\n',
            ),
          ),
        ),
      );
      final report = jsonDecode(project.read('reports/metrics.json'));
      expect(mismatches(report, readResultSchema()), isEmpty);
      expect(report, containsPair('command', 'metrics'));
      final page = project.read('reports/metrics.html');
      expect(page, startsWith('<!DOCTYPE html>'));
      expect(markupProblems(page), isEmpty);
      expect(
        textOf(page),
        allOf(contains('lib/limits.dart'), contains('isEarly')),
      );
    });

    test('`fix --dry-run` prints the edits of the 42 fixes and writes '
        'nothing; `fix` repairs the one violation of each of the 42 '
        'rules that have a fix there, and both hosts then report every other '
        'violation and nothing that does not compile; a violation that both '
        'hosts leave to the SDK has no fix of assay applied', () async {
      final project = await runs.setUpProject();
      final left = await _leftToSdkIn(project.root);
      final fixable = _without(_fixable, left);
      final fixedFiles = {
        for (final violation in fixable)
          violation.split(' ').last.split(':').first,
      };
      final fixes =
          '${fixable.length} violations in ${fixedFiles.length} files';

      /// [fixed] where the fix of [rule] is applied, and [unfixed] where
      /// both hosts leave its violation to the SDK.
      Matcher fixedUnless(String rule, Matcher fixed, Matcher unfixed) =>
          left.contains(rule) ? unfixed : fixed;
      final before = {
        for (final file in [
          'lib/checks.dart',
          'lib/collections.dart',
          'lib/copies.dart',
          'lib/errors.dart',
          'lib/flow.dart',
          'lib/futures.dart',
          'lib/needless.dart',
          'lib/numbers.dart',
          'lib/patterns.dart',
          'lib/search.dart',
          'lib/security.dart',
          'lib/style.dart',
          'lib/types.dart',
          'lib/widgets.dart',
          'test/app_tests.dart',
        ])
          file: project.read(file),
      };

      final dryRun = await runs.assay(project, ['fix', '--dry-run']);
      final unchanged = {
        for (final file in before.keys) file: project.read(file),
      };
      final fixed = await runs.assay(project, ['fix']);
      final checked = await runs.assay(project, [
        'check',
        '--reporter',
        'json',
      ]);
      final analyzed = await runs.analyze(project, 'recommended');

      expect(dryRun.exitCode, 0, reason: dryRun.err);
      expect(
        dryRun.out,
        allOf(
          _fixRow('50:17', 'duplicate_pattern_alternative'),
          _fixRow('28:3', 'no_commented_out_code'),
          _fixRow('13:9', 'dispose_owned_resources'),
          _fixRow('18:5', 'setstate_after_await'),
          _fixRow('31:32', 'cast_to_extension_type'),
          contains('Would fix $fixes. Nothing was written.'),
        ),
      );
      expect(
        dryRun.out,
        allOf(
          fixedUnless(
            'return_unawaited_in_try',
            _fixRow('22:12', 'return_unawaited_in_try'),
            isNot(contains('return_unawaited_in_try ')),
          ),
          _fixRow('36:5', 'complete_error_without_stack_trace'),
          _fixRow('47:30', 'tear_off_in_string'),
          _fixRow('15:23', 'media_query_of_for_one_property'),
          _fixRow('17:7', 'gesture_detector_without_handler'),
          _fixRow('46:5', 'lifecycle_super_call_order'),
        ),
      );
      expect(
        dryRun.out,
        allOf(
          _fixRow('4:5', 'missing_throw'),
          _fixRow('11:5', 'json_number_cast_to_double'),
          _fixRow('18:39', 'mutating_cascade_assigned'),
          _fixRow('10:7', 'overwritten_before_read'),
          _fixRow('1:8', 'doubled_slash_in_uri'),
          _fixRow('18:7', 'duplicate_test_assertion'),
          _fixRow('28:32', 'weak_random_for_secret'),
        ),
      );
      expect(
        dryRun.out,
        allOf(
          _fixRow('11:47', 'call_method_written_out'),
          _fixRow('34:9', 'local_variable_only_copied'),
          _fixRow('53:5', 'catch_only_rethrows'),
          _fixRow('5:33', 'truncating_comparator'),
          _fixRow('8:40', 'remainder_for_wrapping'),
        ),
      );
      expect(
        dryRun.out,
        allOf(
          _fixRow('10:31', 'mixin_applied_again'),
          _fixRow('15:3', 'inline_pragma_without_body'),
          _fixRow('33:54', 'contains_on_map_keys'),
        ),
      );
      expect(
        dryRun.out,
        allOf(
          _fixRow('5:35', 'where_tested_for_emptiness'),
          fixedUnless(
            'null_guarded_spread',
            _fixRow('13:3', 'null_guarded_spread'),
            isNot(contains('null_guarded_spread ')),
          ),
          _fixRow('25:3', 'wildcard_type_matches_everything'),
        ),
      );
      expect(unchanged, before);
      expect(fixed.exitCode, 0, reason: fixed.err);
      expect(fixed.out, contains('Fixed $fixes.'));
      expect(
        project.read('test/app_tests.dart'),
        contains('      expect(length, 0);\n    });'),
      );
      expect(
        project.read('lib/flow.dart'),
        allOf(
          contains('    throw ArgumentError.value(count);'),
          contains('  String text;\n  text = title.trim();'),
        ),
      );
      expect(
        project.read('lib/checks.dart'),
        contains("  'a' || 'b' => true,"),
      );
      expect(
        project.read('lib/collections.dart'),
        allOf(
          contains(
            "    ((jsonDecode(text) as Map<String, Object?>)['rate'] as num)"
            '.toDouble();',
          ),
          contains(
            'List<int> ranked(List<int> scores) => [...scores]..sort();',
          ),
        ),
      );
      expect(
        project.read('lib/numbers.dart'),
        allOf(
          contains('    [...prices]..sort((a, b) => a.compareTo(b));'),
          contains(
            'int pageBefore(int page, int count) => (page - 1) % count;',
          ),
        ),
      );
      expect(
        project.read('lib/copies.dart'),
        startsWith("import 'src/members.dart';"),
      );
      expect(
        project.read('lib/types.dart'),
        contains('Meters inMeters(int length) => Meters(length);'),
      );
      expect(
        project.read('lib/futures.dart'),
        allOf(
          fixedUnless(
            'return_unawaited_in_try',
            contains('    return await countOf(seed);'),
            contains('    return countOf(seed);'),
          ),
          contains(
            '  } on PaymentFailed catch (error, stackTrace) {\n'
            '    done.completeError(error, stackTrace);',
          ),
          contains(r"String seedText() => 'Seed: ${seedOf()}';"),
        ),
      );
      expect(project.read('lib/errors.dart'), isNot(contains('// sum =')));
      expect(
        project.read('lib/needless.dart'),
        allOf(
          contains('enum Tone { soft, loud }'),
          contains(
            'class Plain {\n  /// Creates the plain object.\n  Plain();',
          ),
          contains(
            '    into.add(value);\n  }\n  final copied = values.length;',
          ),
          contains('  into.add(copied);\n}'),
          contains('bool differ(int a, int b) => a != b;'),
          contains('names) => names;\n'),
          contains('async {\n  await load();\n}'),
        ),
      );
      expect(
        project.read('lib/style.dart'),
        allOf(
          contains('class Panel extends Base {}'),
          contains('  /// The area of the shape.\n  double get area;'),
          contains('into.addAll(<int>[...items]);'),
          contains('  int _ => 1,'),
          contains('=> prices.containsKey(name);'),
        ),
      );
      expect(
        project.read('lib/patterns.dart'),
        allOf(
          contains('=> sizes.any((size) => size > 1);'),
          contains('=> List.of(sizes);'),
          fixedUnless(
            'null_guarded_spread',
            contains('  ...sizes,\n  ...?extra,\n];'),
            contains('  ...sizes,\n  if (extra != null) ...extra,\n];'),
          ),
          contains('  if (name != null) return name.length;'),
          contains('  int() => 1,\n  _ => 0,'),
        ),
      );
      expect(
        project.read('lib/widgets.dart'),
        allOf(
          contains('SizedBox(width: MediaQuery.sizeOf(context).width),'),
          contains("      Text('tap'),\n      TextField(),"),
          contains(
            '    super.initState();\n'
            '    widget.controller.addListener(_changed);\n  }',
          ),
        ),
      );
      expect(
        project.read('lib/search.dart'),
        allOf(
          contains('    if (!mounted) return;\n    setState(() {'),
          contains('    _query.dispose();\n    super.dispose();'),
        ),
      );
      expect(
        project.read('lib/security.dart'),
        contains(
          r"String newSessionToken() => '${Random.secure().nextDouble()}';",
        ),
      );
      final remaining = [
        for (final violation in _without(_ofRulesOf(Preset.recommended), left))
          if (!_fixable.contains(violation)) violation,
      ];
      // The fixes add lines to lib/search.dart, so its later violations
      // move down: the rule and the file are compared.
      String withoutPlace(String violation) => violation.substring(
        0,
        violation.lastIndexOf(':', violation.lastIndexOf(':') - 1),
      );
      expect(
        violationsOf(checked).map(withoutPlace),
        remaining.map(withoutPlace),
      );
      expect(
        ofAssay(analyzed).map(withoutPlace).toSet(),
        remaining.map(withoutPlace).toSet(),
      );
      expect(analyzed.diagnostics, everyElement(isNot(startsWith('ERROR '))));
    });

    test('`cross-file` runs the five cross-file checks and reports the '
        'results of each, and exits with 0; `assets` runs the three asset '
        'checks and `project-files` the project-file checks, each reports '
        'one result of each, and exits with 0', () async {
      final project = await runs.setUpProject();

      final crossFile = await runs.assay(project, [
        'cross-file',
        '--reporter',
        'json',
      ]);
      final assets = await runs.assay(project, [
        'assets',
        '--reporter',
        'json',
      ]);
      final projectFiles = await runs.assay(project, [
        'project-files',
        '--reporter',
        'json',
      ]);

      expect(crossFile.exitCode, 0, reason: crossFile.err);
      expect(violationsOf(crossFile), _ofEveryCrossFileCheck);
      expect(
        resultOf(crossFile)['crossFileChecks'],
        containsPair('checks', [
          for (final analysis in crossFileAnalyses)
            {'name': analysis.check.key, 'status': 'ran'},
        ]),
      );
      expect(assets.exitCode, 0, reason: assets.err);
      expect(rulesAndFilesOf(assets), _ofEveryAssetCheck);
      expect(
        resultOf(assets)['assetChecks'],
        containsPair('checks', [
          for (final check in AssetCheck.values)
            {'name': check.key, 'status': 'ran'},
        ]),
      );
      expect(projectFiles.exitCode, 0, reason: projectFiles.err);
      expect(violationsOf(projectFiles), _ofEveryProjectFileCheck);
      expect(
        resultOf(projectFiles)['projectFileChecks'],
        containsPair('checks', [
          for (final analysis in projectFileAnalyses)
            {'name': analysis.check.key, 'status': 'ran'},
        ]),
      );
    });
  });
}

/// Matches a console report of `assay fix` that has the row of the fix at
/// [place] of the violation of [rule]: its mark, its place and its rule, in
/// the columns of the table, in the plain form.
Matcher _fixRow(String place, String rule) => matches(
  RegExp('\\| \\+ +${RegExp.escape(place)} +${RegExp.escape(rule)} '),
);
