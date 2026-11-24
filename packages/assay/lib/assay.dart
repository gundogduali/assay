/// The rule core of assay: the interface a rule is written against, the
/// violations it returns, the fix a rule can have with the edits it writes,
/// and the registry that lists assay's rules. With it,
/// what both hosts share: the configuration reader and the configuration it
/// returns, the options files a project is read from, the excluded paths of a
/// configuration, and the suppression scanner.
library;

// A fix writes its edits through the analyzer's edit builder for a Dart
// file: the one type of it that a fix is given.
export 'package:analysis_server_plugin/edit/change_builder/change_builder.dart'
    show DartFileEditBuilder;
export 'src/configuration/asset_check.dart';
export 'src/configuration/configuration.dart';
export 'src/configuration/configuration_error.dart';
export 'src/configuration/configuration_reader.dart';
export 'src/configuration/exclusions.dart';
export 'src/configuration/options_files.dart';
export 'src/configuration/path_globs.dart';
export 'src/configuration/preset_content.dart';
export 'src/metrics/class_syntax.dart';
export 'src/metrics/cyclomatic_complexity.dart';
export 'src/metrics/file_length.dart';
export 'src/metrics/function_length.dart';
export 'src/metrics/function_syntax.dart';
export 'src/metrics/methods_per_class.dart';
export 'src/metrics/nesting_depth.dart';
export 'src/metrics/parameter_count.dart';
export 'src/rule_core/documentation.dart';
export 'src/rule_core/fix_edits.dart';
export 'src/rule_core/resolution_limits.dart';
export 'src/rule_core/resolved_unit.dart';
export 'src/rule_core/rule.dart';
export 'src/rule_core/rule_fix.dart';
export 'src/rule_core/rule_parameters.dart';
export 'src/rule_core/tier.dart';
export 'src/rule_core/violation.dart';
export 'src/rule_registry.dart';
export 'src/rules/accessor_reads_other_field.dart';
export 'src/rules/ambiguous_if_null_grouping.dart';
export 'src/rules/assignment_as_condition.dart';
export 'src/rules/async_callback_to_void_parameter.dart';
export 'src/rules/avoid_dynamic.dart';
export 'src/rules/avoid_global_mutable_state.dart';
export 'src/rules/avoid_late.dart';
export 'src/rules/avoid_non_null_assertion.dart';
export 'src/rules/avoid_shrink_wrap_in_scrollables.dart';
export 'src/rules/avoid_swallowed_errors.dart';
export 'src/rules/avoid_unused_parameters.dart';
export 'src/rules/avoid_widget_returning_methods.dart';
export 'src/rules/cast_to_extension_type.dart';
export 'src/rules/catch_all_case_on_closed_type.dart';
export 'src/rules/collection_identity_comparison.dart';
export 'src/rules/complete_error_without_stack_trace.dart';
export 'src/rules/constant_condition.dart';
export 'src/rules/default_to_string.dart';
export 'src/rules/dispose_owned_resources.dart';
export 'src/rules/duplicate_cascade_assignment.dart';
export 'src/rules/duplicate_map_key.dart';
export 'src/rules/duplicate_pattern_alternative.dart';
export 'src/rules/enum_value_by_index.dart';
export 'src/rules/flexible_outside_flex.dart';
export 'src/rules/gesture_detector_without_handler.dart';
export 'src/rules/identical_operands.dart';
export 'src/rules/impossible_type_test_rule.dart';
export 'src/rules/json_cast_to_typed_collection.dart';
export 'src/rules/lifecycle_super_call_order.dart';
export 'src/rules/listener_never_removed.dart';
export 'src/rules/max_cyclomatic_complexity.dart';
export 'src/rules/max_file_length.dart';
export 'src/rules/max_function_length.dart';
export 'src/rules/max_nesting_depth.dart';
export 'src/rules/max_parameters.dart';
export 'src/rules/max_widget_nesting.dart';
export 'src/rules/media_query_of_for_one_property.dart';
export 'src/rules/nested_future.dart';
export 'src/rules/no_commented_out_code.dart';
export 'src/rules/no_equal_branches.dart';
export 'src/rules/no_magic_number.dart';
export 'src/rules/no_placeholder_implementation.dart';
export 'src/rules/no_side_effects_in_build.dart';
export 'src/rules/no_trivial_assertion.dart';
export 'src/rules/null_into_non_nullable_future.dart';
export 'src/rules/nullable_to_string.dart';
export 'src/rules/opacity_around_image.dart';
export 'src/rules/recursive_to_string.dart';
export 'src/rules/render_object_setter_without_equality_check.dart';
export 'src/rules/return_unawaited_in_try.dart';
export 'src/rules/setstate_after_await.dart';
export 'src/rules/stateful_widget_without_state.dart';
export 'src/rules/stringified_async_value.dart';
export 'src/rules/suppression_requires_justification.dart';
export 'src/rules/tear_off_in_string.dart';
export 'src/rules/test_requires_assertion.dart';
export 'src/rules/text_field_without_value_channel.dart';
export 'src/rules/thrown_object_without_to_string.dart';
export 'src/rules/type_parameter_shadows_type.dart';
export 'src/rules/unencodable_value_in_to_json.dart';
export 'src/rules/unused_type_parameter.dart';
export 'src/rules/update_render_object_misses_property.dart';
export 'src/rules/widget_access_in_state_constructor.dart';
export 'src/rules/widget_builds_itself.dart';
export 'src/suppression/suppression.dart';
export 'src/suppression/suppression_scanner.dart';
