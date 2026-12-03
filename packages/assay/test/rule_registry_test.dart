import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  group("assay's rule registry", () {
    test('lists the 159 rules of assay, each with its tier, the kind of '
        'code it applies to and its lowest preset', () {
      expect(
        [
          for (final rule in ruleRegistry.rules)
            (rule.name, rule.tier, rule.scope, rule.lowestPreset),
        ],
        const [
          ('avoid_dynamic', Tier.blocking, RuleScope.dart, Preset.core),
          (
            'avoid_non_null_assertion',
            Tier.blocking,
            RuleScope.dart,
            Preset.core,
          ),
          (
            'avoid_swallowed_errors',
            Tier.blocking,
            RuleScope.dart,
            Preset.core,
          ),
          (
            'no_placeholder_implementation',
            Tier.blocking,
            RuleScope.dart,
            Preset.core,
          ),
          (
            'suppression_requires_justification',
            Tier.blocking,
            RuleScope.dart,
            Preset.core,
          ),
          ('no_equal_branches', Tier.blocking, RuleScope.dart, Preset.core),
          (
            'test_requires_assertion',
            Tier.blocking,
            RuleScope.dart,
            Preset.core,
          ),
          ('no_trivial_assertion', Tier.blocking, RuleScope.dart, Preset.core),
          (
            'identical_operands',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'duplicate_map_key',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'assignment_as_condition',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'impossible_type_test',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'json_cast_to_typed_collection',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'recursive_to_string',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'return_unawaited_in_try',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'for_loop_updates_wrong_variable',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          ('missing_throw', Tier.blocking, RuleScope.dart, Preset.recommended),
          (
            'test_file_not_collected',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'misspelled_pragma',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'receiver_passed_to_itself',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'future_awaited_too_late',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'incomplete_enum_map_lookup',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'subscription_never_cancelled',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'late_field_never_assigned',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'certificate_check_switched_off',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'cleartext_request',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'hard_coded_credential',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'deterministic_encryption',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'discarded_new_value',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'json_number_cast_to_double',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'collection_as_map_key',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'truncating_comparator',
            Tier.blocking,
            RuleScope.dart,
            Preset.recommended,
          ),
          ('avoid_late', Tier.advisory, RuleScope.dart, Preset.recommended),
          (
            'no_commented_out_code',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'avoid_unused_parameters',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          ('no_magic_number', Tier.advisory, RuleScope.dart, Preset.strict),
          (
            'avoid_global_mutable_state',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'max_function_length',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'max_cyclomatic_complexity',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'max_cognitive_complexity',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'max_nesting_depth',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          ('max_parameters', Tier.advisory, RuleScope.dart, Preset.recommended),
          (
            'max_file_length',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'duplicate_pattern_alternative',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'collection_identity_comparison',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'duplicate_cascade_assignment',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'constant_condition',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'accessor_reads_other_field',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'unencodable_value_in_to_json',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'cast_to_extension_type',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'enum_value_by_index',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'null_into_non_nullable_future',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'complete_error_without_stack_trace',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'stringified_async_value',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'tear_off_in_string',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'default_to_string',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'thrown_object_without_to_string',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'loop_exits_on_first_pass',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'overwritten_before_read',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'private_field_never_assigned',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'unreachable_extension_member',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'override_changes_default_value',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'doubled_slash_in_uri',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'duplicate_test_name',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'duplicate_test_assertion',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'empty_test_group',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'call_method_written_out',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'one_element_collection_read_back',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'compare_to_for_equality',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'continue_at_loop_end',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'empty_enum_constant_arguments',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'extends_object_written_out',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'local_variable_only_copied',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'foldable_negation',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'return_at_function_end',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'super_call_written_out',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'type_filter_keeps_everything',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'cast_to_own_type',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'catch_only_rethrows',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'mixin_applied_again',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'spread_of_empty_collection',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'keyword_on_wildcard',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'contains_on_map_keys',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'inline_pragma_without_body',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'where_tested_for_emptiness',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'typed_source_copied_with_from',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'null_guarded_spread',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'pattern_only_tests_null',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'wildcard_type_matches_everything',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'duplicate_local_value',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'ambiguous_if_null_grouping',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'catch_all_case_on_closed_type',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'unused_type_parameter',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'type_parameter_shadows_type',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          ('nullable_to_string', Tier.advisory, RuleScope.dart, Preset.strict),
          ('nested_future', Tier.advisory, RuleScope.dart, Preset.strict),
          (
            'async_callback_to_void_parameter',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          ('always_returns_null', Tier.advisory, RuleScope.dart, Preset.strict),
          (
            'always_returns_same_constant',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'loop_over_known_empty',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'constant_index_in_indexed_loop',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          ('empty_block', Tier.advisory, RuleScope.dart, Preset.strict),
          (
            'getter_hides_super_field',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'top_level_shadows_inherited_member',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'copy_with_misses_field',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'else_after_leaving_branch',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          ('uneven_digit_groups', Tier.advisory, RuleScope.dart, Preset.strict),
          (
            'inferable_type_arguments_written_out',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          ('chained_assignment', Tier.advisory, RuleScope.dart, Preset.strict),
          (
            'record_inside_record',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'shorthand_inside_shorthand',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'named_positional_record_field',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'getter_renames_representation',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'local_declared_outside_its_block',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'mergeable_switch_cases',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'enum_compared_in_if_chain',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'static_field_without_shorthand',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'constructor_could_be_const',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'public_representation_field',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'private_exception_thrown',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'duplicate_enum_constant',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'element_read_from_filter',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'weak_random_for_secret',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'weak_hash_for_secret',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          ('secret_in_log', Tier.advisory, RuleScope.dart, Preset.recommended),
          (
            'mutating_cascade_assigned',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'remainder_for_wrapping',
            Tier.advisory,
            RuleScope.dart,
            Preset.recommended,
          ),
          (
            'first_where_without_or_else',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'exposed_mutable_collection',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'typedef_for_primitive',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'same_type_positional_fields',
            Tier.advisory,
            RuleScope.dart,
            Preset.strict,
          ),
          (
            'setstate_after_await',
            Tier.blocking,
            RuleScope.flutter,
            Preset.core,
          ),
          (
            'dispose_owned_resources',
            Tier.blocking,
            RuleScope.flutter,
            Preset.core,
          ),
          (
            'no_side_effects_in_build',
            Tier.blocking,
            RuleScope.flutter,
            Preset.core,
          ),
          (
            'flexible_outside_flex',
            Tier.blocking,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'widget_builds_itself',
            Tier.blocking,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'widget_access_in_state_constructor',
            Tier.blocking,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'lookup_through_outer_context',
            Tier.blocking,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'avoid_widget_returning_methods',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'max_widget_nesting',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'avoid_shrink_wrap_in_scrollables',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'listener_never_removed',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'lifecycle_super_call_order',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'update_render_object_misses_property',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'text_field_without_value_channel',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'gesture_detector_without_handler',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'media_query_of_for_one_property',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'opacity_around_image',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'stateful_widget_without_state',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'render_object_setter_without_equality_check',
            Tier.advisory,
            RuleScope.flutter,
            Preset.strict,
          ),
          (
            'state_changed_outside_set_state',
            Tier.advisory,
            RuleScope.flutter,
            Preset.strict,
          ),
          (
            'several_public_widgets_in_file',
            Tier.advisory,
            RuleScope.flutter,
            Preset.strict,
          ),
          (
            'gap_boxes_instead_of_spacing',
            Tier.advisory,
            RuleScope.flutter,
            Preset.strict,
          ),
          (
            'image_without_semantics',
            Tier.advisory,
            RuleScope.flutter,
            Preset.strict,
          ),
          (
            'javascript_channel_open_to_any_page',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'link_parameter_opened_unchecked',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'secret_in_plain_preferences',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'parse_of_user_input',
            Tier.advisory,
            RuleScope.flutter,
            Preset.recommended,
          ),
          (
            'substring_of_display_text',
            Tier.advisory,
            RuleScope.flutter,
            Preset.strict,
          ),
        ],
      );
    });

    test('holds 131 rules for any Dart code and 28 for code that uses '
        'Flutter, 39 of them blocking and 120 advisory', () {
      int count(bool Function(Rule rule) test) =>
          ruleRegistry.rules.where(test).length;

      expect(ruleRegistry.rules, hasLength(159));
      expect(count((rule) => rule.scope == RuleScope.dart), 131);
      expect(count((rule) => rule.scope == RuleScope.flutter), 28);
      expect(count((rule) => rule.tier == Tier.blocking), 39);
      expect(count((rule) => rule.tier == Tier.advisory), 120);
    });

    test('gives a limit rule no limit of its own: each of the seven has the '
        'rule parameter max, which is no limit until a preset or the project '
        'gives one', () {
      final limitRules = {
        for (final rule in ruleRegistry.rules)
          for (final parameter in rule.parameterSchema.own)
            if (parameter is LimitRuleParameter) rule.name: parameter,
      };

      expect(limitRules.keys, [
        'max_function_length',
        'max_cyclomatic_complexity',
        'max_cognitive_complexity',
        'max_nesting_depth',
        'max_parameters',
        'max_file_length',
        'max_widget_nesting',
      ]);
      for (final parameter in limitRules.values) {
        expect(parameter.name, 'max');
        expect(parameter.defaultValue, const Limit.none());
      }
    });

    test('finds a rule by its name', () {
      final rule = ruleRegistry.find('avoid_non_null_assertion');

      expect(rule, isA<AvoidNonNullAssertion>());
    });

    test('finds nothing for an unknown name', () {
      expect(ruleRegistry.find('no_such_rule'), isNull);
      expect(ruleRegistry.find(''), isNull);
      expect(ruleRegistry.find('AVOID_NON_NULL_ASSERTION'), isNull);
    });

    test('has three rules that take over the violations of others, each at '
        'the same place: incomplete_enum_map_lookup those of '
        'avoid_non_null_assertion, late_field_never_assigned those of '
        'avoid_late, each a broader rule, and max_cognitive_complexity those '
        'of max_cyclomatic_complexity and max_nesting_depth, which limit '
        'other metrics of the same function', () {
      expect(
        {
          for (final rule in ruleRegistry.rules)
            if (rule.takesOver.isNotEmpty) rule.name: rule.takesOver,
        },
        {
          'incomplete_enum_map_lookup': {'avoid_non_null_assertion'},
          'late_field_never_assigned': {'avoid_late'},
          'max_cognitive_complexity': {
            'max_cyclomatic_complexity',
            'max_nesting_depth',
          },
        },
      );
    });

    test('names in what a rule takes over only rules of the registry other '
        'than itself, none of which takes over a rule that takes it over', () {
      for (final rule in ruleRegistry.rules) {
        for (final name in rule.takesOver) {
          final taken = ruleRegistry.find(name);

          expect(taken, isNotNull, reason: '${rule.name} takes over $name');
          expect(name, isNot(rule.name));
          expect(taken?.takesOver, isNot(contains(rule.name)));
        }
      }
    });

    test('has three rules that leave their places to a diagnostic of the '
        'SDK, each from the first release of the SDK that reports their '
        'defect: a warning of the analyzer and two SDK lints', () {
      expect(
        {for (final rule in ruleRegistry.rules) rule.name: ?rule.reportedBySdk},
        {
          'return_unawaited_in_try': const SdkDiagnostic.warning(
            'unawaited_return_in_try_block',
            since: SdkRelease(3, 13),
          ),
          'doubled_slash_in_uri': const SdkDiagnostic.lint(
            'simple_directive_paths',
            since: SdkRelease(3, 12),
          ),
          'null_guarded_spread': const SdkDiagnostic.lint(
            'use_null_aware_elements',
            since: SdkRelease(3, 12),
          ),
        },
      );
    });

    test('has ten rules of security, each with its security class: the '
        'definite flaws of a switched-off check of certificates, a request '
        'in clear text, a credential written into the source and an '
        'encryption that gives equal ciphertexts, and the findings to review '
        'of a predictable random value, a broken hash, a secret in a log, a '
        'bridge of a WebView open to any page, a link opened unchecked and '
        'a secret kept in plain text', () {
      expect(
        {for (final rule in ruleRegistry.rules) rule.name: ?rule.security},
        {
          'certificate_check_switched_off': const SecurityClass(
            [295],
            MobileRisk.m5,
            8.1,
          ),
          'cleartext_request': const SecurityClass([319], MobileRisk.m5, 7.4),
          'hard_coded_credential': const SecurityClass(
            [798, 321],
            MobileRisk.m1,
            7.8,
          ),
          'deterministic_encryption': const SecurityClass(
            [327, 1204],
            MobileRisk.m10,
            7,
          ),
          'weak_random_for_secret': const SecurityClass(
            [338],
            MobileRisk.m10,
            5.9,
          ),
          'weak_hash_for_secret': const SecurityClass(
            [328, 916],
            MobileRisk.m10,
            5.3,
          ),
          'secret_in_log': const SecurityClass([532], MobileRisk.m9, 4.3),
          'javascript_channel_open_to_any_page': const SecurityClass(
            [749],
            MobileRisk.m8,
            6.1,
          ),
          'link_parameter_opened_unchecked': const SecurityClass(
            [601, 939],
            MobileRisk.m4,
            6.1,
          ),
          'secret_in_plain_preferences': const SecurityClass(
            [312, 922],
            MobileRisk.m9,
            5.5,
          ),
        },
      );
    });

    test('keeps every rule of security out of core', () {
      for (final rule in ruleRegistry.rules) {
        if (rule.security == null) continue;
        expect(rule.lowestPreset, isNot(Preset.core), reason: rule.name);
      }
    });

    test('names no diagnostic of the SDK that two rules leave their places '
        'to, and none under the name of a rule of assay', () {
      final codes = [
        for (final rule in ruleRegistry.rules)
          if (rule.reportedBySdk case final diagnostic?) diagnostic.code,
      ];

      expect(codes.toSet(), hasLength(codes.length));
      expect(codes.where((code) => ruleRegistry.find(code) != null), isEmpty);
    });

    test('builds every documentation address from the rule name and the one '
        'base address', () {
      for (final rule in ruleRegistry.rules) {
        expect(
          rule.documentationAddress.toString(),
          'https://assay-docs.vercel.app/rules/${rule.name}',
        );
      }
    });
  });

  group('a rule registry', () {
    test('lists its rules in the order given', () {
      final registry = RuleRegistry(const [_Named('second'), _Named('first')]);

      expect(registry.rules.map((rule) => rule.name), ['second', 'first']);
      expect(registry.find('first')?.name, 'first');
    });

    test('finds the rules that take over the violations of a rule, in the '
        'order given', () {
      const taken = _Named('taken');
      final registry = RuleRegistry(const [
        _Named('other'),
        _TakingOver('second', {'taken'}),
        taken,
        _TakingOver('first', {'taken', 'other'}),
      ]);

      expect(registry.rulesTakingOver(taken).map((rule) => rule.name), [
        'second',
        'first',
      ]);
      expect(registry.rulesTakingOver(const _Named('second')), isEmpty);
    });

    test('refuses two rules of one name', () {
      expect(
        () => RuleRegistry(const [_Named('twice'), _Named('twice')]),
        throwsArgumentError,
      );
    });
  });

  test('the documentation address of a rule is the base address followed by '
      'its name', () {
    expect(
      ruleDocumentationAddress('some_rule').toString(),
      'https://assay-docs.vercel.app/rules/some_rule',
    );
    expect(
      const _Named('some_rule').documentationAddress.toString(),
      'https://assay-docs.vercel.app/rules/some_rule',
    );
  });
}

final class _Named extends Rule {
  const _Named(this.name);

  @override
  final String name;

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A test message.';

  @override
  String get howToFix => 'A test how-to-fix text.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      const [];
}

final class _TakingOver extends _Named {
  const _TakingOver(super.name, this.takesOver);

  @override
  final Set<String> takesOver;
}
