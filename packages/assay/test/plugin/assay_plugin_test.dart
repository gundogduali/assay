import 'package:analysis_server_plugin/registry.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/error/error.dart';
import 'package:assay/assay.dart';
import 'package:assay/main.dart' as entry_point;
import 'package:assay/src/plugin/assay_plugin.dart';
import 'package:assay/src/plugin/rule_adapter.dart';
import 'package:test/test.dart';

void main() {
  group('the plugin entry point', () {
    test('is the plugin named assay', () {
      expect(entry_point.plugin.name, 'assay');
    });

    test('registers every rule of the rule registry, through the plugin '
        'adapter', () {
      final registered = _RecordingRegistry();

      entry_point.plugin.register(registered);

      expect(
        registered.switchedOnByOptions.map((rule) => rule.name),
        ruleRegistry.rules.map((rule) => rule.name),
      );
      expect(registered.switchedOnByOptions, everyElement(isA<RuleAdapter>()));
    });

    test('registers no rule that is on without an options file saying '
        'so', () {
      final registered = _RecordingRegistry();

      entry_point.plugin.register(registered);

      expect(registered.alwaysOn, isEmpty);
    });

    test('registers the fix of each rule that has one for its diagnostic: '
        'return_unawaited_in_try, missing_throw, json_number_cast_to_double, '
        'truncating_comparator, no_commented_out_code, '
        'duplicate_pattern_alternative, duplicate_cascade_assignment, '
        'constant_condition, cast_to_extension_type, '
        'complete_error_without_stack_trace, tear_off_in_string, '
        'overwritten_before_read, doubled_slash_in_uri, '
        'duplicate_test_assertion, call_method_written_out, one_element_collection_read_back, compare_to_for_equality, continue_at_loop_end, empty_enum_constant_arguments, extends_object_written_out, local_variable_only_copied, foldable_negation, return_at_function_end, super_call_written_out, cast_to_own_type, catch_only_rethrows, '
        'mixin_applied_again, spread_of_empty_collection, '
        'keyword_on_wildcard, contains_on_map_keys, '
        'inline_pragma_without_body, where_tested_for_emptiness, '
        'typed_source_copied_with_from, null_guarded_spread, '
        'pattern_only_tests_null, wildcard_type_matches_everything, '
        'ambiguous_if_null_grouping, else_after_leaving_branch, '
        'inferable_type_arguments_written_out, '
        'named_positional_record_field, static_field_without_shorthand, '
        'constructor_could_be_const, weak_random_for_secret, '
        'mutating_cascade_assigned, remainder_for_wrapping, '
        'setstate_after_await, dispose_owned_resources, '
        'lifecycle_super_call_order, '
        'gesture_detector_without_handler, '
        'media_query_of_for_one_property and gap_boxes_instead_of_spacing, '
        'in the order of the registry, and '
        'a fix '
        'for no rule that has none', () {
      final registered = _RecordingRegistry();

      entry_point.plugin.register(registered);

      const withFix = [
        'return_unawaited_in_try',
        'missing_throw',
        'json_number_cast_to_double',
        'truncating_comparator',
        'no_commented_out_code',
        'duplicate_pattern_alternative',
        'duplicate_cascade_assignment',
        'constant_condition',
        'cast_to_extension_type',
        'complete_error_without_stack_trace',
        'tear_off_in_string',
        'overwritten_before_read',
        'doubled_slash_in_uri',
        'duplicate_test_assertion',
        'call_method_written_out',
        'one_element_collection_read_back',
        'compare_to_for_equality',
        'continue_at_loop_end',
        'empty_enum_constant_arguments',
        'extends_object_written_out',
        'local_variable_only_copied',
        'foldable_negation',
        'return_at_function_end',
        'super_call_written_out',
        'cast_to_own_type',
        'catch_only_rethrows',
        'mixin_applied_again',
        'spread_of_empty_collection',
        'keyword_on_wildcard',
        'contains_on_map_keys',
        'inline_pragma_without_body',
        'where_tested_for_emptiness',
        'typed_source_copied_with_from',
        'null_guarded_spread',
        'pattern_only_tests_null',
        'wildcard_type_matches_everything',
        'ambiguous_if_null_grouping',
        'else_after_leaving_branch',
        'inferable_type_arguments_written_out',
        'named_positional_record_field',
        'static_field_without_shorthand',
        'constructor_could_be_const',
        'weak_random_for_secret',
        'mutating_cascade_assigned',
        'remainder_for_wrapping',
        'setstate_after_await',
        'dispose_owned_resources',
        'lifecycle_super_call_order',
        'gesture_detector_without_handler',
        'media_query_of_for_one_property',
        'gap_boxes_instead_of_spacing',
      ];
      expect(registered.fixesFor, withFix);
      final adapters = registered.switchedOnByOptions.whereType<RuleAdapter>();
      expect(registered.fixCodes, [
        for (final name in withFix)
          same(
            adapters.singleWhere((rule) => rule.name == name).diagnosticCode,
          ),
      ]);
    });
  });

  group('the plugin', () {
    test('gives the adapter of avoid_non_null_assertion the rule '
        'incomplete_enum_map_lookup, the adapter of avoid_late the rule '
        'late_field_never_assigned and the adapters of '
        'max_cyclomatic_complexity and max_nesting_depth the rule '
        'max_cognitive_complexity, which take their violations over, and '
        'every other adapter no rule', () {
      final registered = _RecordingRegistry();

      entry_point.plugin.register(registered);

      expect(
        {
          for (final adapter
              in registered.switchedOnByOptions.whereType<RuleAdapter>())
            if (adapter.takenOverBy.isNotEmpty)
              adapter.name: [for (final rule in adapter.takenOverBy) rule.name],
        },
        {
          'avoid_non_null_assertion': ['incomplete_enum_map_lookup'],
          'avoid_late': ['late_field_never_assigned'],
          'max_cyclomatic_complexity': ['max_cognitive_complexity'],
          'max_nesting_depth': ['max_cognitive_complexity'],
        },
      );
    });

    test('gives each adapter whatever rules of its registry take over its '
        'rule, so a later such rule needs no change to it', () {
      final registered = _RecordingRegistry();
      AssayPlugin(
        rules: RuleRegistry(const [
          _Named('taken_over', Tier.advisory),
          _TakingOver(),
          _Named('other', Tier.blocking),
        ]),
      ).register(registered);

      expect(
        [
          for (final adapter
              in registered.switchedOnByOptions.whereType<RuleAdapter>())
            [for (final rule in adapter.takenOverBy) rule.name],
        ],
        [
          ['taking_over'],
          <String>[],
          <String>[],
        ],
      );
    });

    test('registers whatever rules its registry lists, in their order, so a '
        'later rule needs no change to it', () {
      final registered = _RecordingRegistry();
      AssayPlugin(
        rules: RuleRegistry(const [
          _Named('second', Tier.advisory),
          _Named('first', Tier.blocking),
        ]),
      ).register(registered);

      expect(registered.switchedOnByOptions.map((rule) => rule.name), [
        'second',
        'first',
      ]);
    });

    test('registers the fix of whatever rule of its registry has one, with '
        'no code of the rule for it', () {
      final registered = _RecordingRegistry();
      AssayPlugin(
        rules: RuleRegistry(const [
          _Named('without_fix', Tier.blocking),
          _WithFix(),
        ]),
      ).register(registered);

      expect(registered.fixesFor, ['with_fix']);
    });
  });
}

/// Records what a plugin registers. Only the two calls that register a rule
/// and the one that registers a fix are answered.
final class _RecordingRegistry implements PluginRegistry {
  /// The rules registered to be on only where an options file switches them
  /// on.
  final List<AbstractAnalysisRule> switchedOnByOptions = [];

  /// The rules registered to be on everywhere.
  final List<AbstractAnalysisRule> alwaysOn = [];

  @override
  void registerLintRule(AbstractAnalysisRule rule) =>
      switchedOnByOptions.add(rule);

  @override
  void registerWarningRule(AbstractAnalysisRule rule) => alwaysOn.add(rule);

  /// The codes of the diagnostics a fix is registered for, in the order of
  /// the registrations.
  final List<DiagnosticCode> fixCodes = [];

  /// The names of those codes.
  List<String> get fixesFor => [
    for (final code in fixCodes) code.lowerCaseName,
  ];

  @override
  void registerFixForRule(DiagnosticCode code, Object? generator) =>
      fixCodes.add(code);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Named extends Rule {
  const _Named(this.name, this.tier);

  @override
  final String name;

  @override
  final Tier tier;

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

/// A rule that takes over the violations of the rule named `taken_over`.
final class _TakingOver extends _Named {
  const _TakingOver() : super('taking_over', Tier.blocking);

  @override
  Set<String> get takesOver => const {'taken_over'};
}

/// A rule with a fix, which writes nothing.
final class _WithFix extends _Named {
  const _WithFix() : super('with_fix', Tier.advisory);

  @override
  RuleFix get fix =>
      const RuleFix(description: 'Do nothing', write: _writeNothing);

  static void _writeNothing(FixSite site, DartFileEditBuilder builder) {}
}
