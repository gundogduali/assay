import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rules/accessor_reads_other_field.dart';
import 'package:assay/src/rules/always_returns_null.dart';
import 'package:assay/src/rules/always_returns_same_constant.dart';
import 'package:assay/src/rules/ambiguous_if_null_grouping.dart';
import 'package:assay/src/rules/assignment_as_condition.dart';
import 'package:assay/src/rules/async_callback_to_void_parameter.dart';
import 'package:assay/src/rules/avoid_dynamic.dart';
import 'package:assay/src/rules/avoid_global_mutable_state.dart';
import 'package:assay/src/rules/avoid_late.dart';
import 'package:assay/src/rules/avoid_non_null_assertion.dart';
import 'package:assay/src/rules/avoid_shrink_wrap_in_scrollables.dart';
import 'package:assay/src/rules/avoid_swallowed_errors.dart';
import 'package:assay/src/rules/avoid_unused_parameters.dart';
import 'package:assay/src/rules/avoid_widget_returning_methods.dart';
import 'package:assay/src/rules/call_method_written_out.dart';
import 'package:assay/src/rules/cast_to_extension_type.dart';
import 'package:assay/src/rules/cast_to_own_type.dart';
import 'package:assay/src/rules/catch_all_case_on_closed_type.dart';
import 'package:assay/src/rules/catch_only_rethrows.dart';
import 'package:assay/src/rules/certificate_check_switched_off.dart';
import 'package:assay/src/rules/chained_assignment.dart';
import 'package:assay/src/rules/cleartext_request.dart';
import 'package:assay/src/rules/collection_as_map_key.dart';
import 'package:assay/src/rules/collection_identity_comparison.dart';
import 'package:assay/src/rules/compare_to_for_equality.dart';
import 'package:assay/src/rules/complete_error_without_stack_trace.dart';
import 'package:assay/src/rules/constant_condition.dart';
import 'package:assay/src/rules/constant_index_in_indexed_loop.dart';
import 'package:assay/src/rules/constructor_could_be_const.dart';
import 'package:assay/src/rules/contains_on_map_keys.dart';
import 'package:assay/src/rules/continue_at_loop_end.dart';
import 'package:assay/src/rules/copy_with_misses_field.dart';
import 'package:assay/src/rules/default_to_string.dart';
import 'package:assay/src/rules/deterministic_encryption.dart';
import 'package:assay/src/rules/discarded_new_value.dart';
import 'package:assay/src/rules/dispose_owned_resources.dart';
import 'package:assay/src/rules/doubled_slash_in_uri.dart';
import 'package:assay/src/rules/duplicate_cascade_assignment.dart';
import 'package:assay/src/rules/duplicate_enum_constant.dart';
import 'package:assay/src/rules/duplicate_local_value.dart';
import 'package:assay/src/rules/duplicate_map_key.dart';
import 'package:assay/src/rules/duplicate_pattern_alternative.dart';
import 'package:assay/src/rules/duplicate_test_assertion.dart';
import 'package:assay/src/rules/duplicate_test_name.dart';
import 'package:assay/src/rules/element_read_from_filter.dart';
import 'package:assay/src/rules/else_after_leaving_branch.dart';
import 'package:assay/src/rules/empty_block.dart';
import 'package:assay/src/rules/empty_enum_constant_arguments.dart';
import 'package:assay/src/rules/empty_test_group.dart';
import 'package:assay/src/rules/enum_compared_in_if_chain.dart';
import 'package:assay/src/rules/enum_value_by_index.dart';
import 'package:assay/src/rules/exposed_mutable_collection.dart';
import 'package:assay/src/rules/extends_object_written_out.dart';
import 'package:assay/src/rules/first_where_without_or_else.dart';
import 'package:assay/src/rules/flexible_outside_flex.dart';
import 'package:assay/src/rules/foldable_negation.dart';
import 'package:assay/src/rules/for_loop_updates_wrong_variable.dart';
import 'package:assay/src/rules/future_awaited_too_late.dart';
import 'package:assay/src/rules/gap_boxes_instead_of_spacing.dart';
import 'package:assay/src/rules/gesture_detector_without_handler.dart';
import 'package:assay/src/rules/getter_hides_super_field.dart';
import 'package:assay/src/rules/getter_renames_representation.dart';
import 'package:assay/src/rules/hard_coded_credential.dart';
import 'package:assay/src/rules/identical_operands.dart';
import 'package:assay/src/rules/image_without_semantics.dart';
import 'package:assay/src/rules/impossible_type_test_rule.dart';
import 'package:assay/src/rules/incomplete_enum_map_lookup.dart';
import 'package:assay/src/rules/inferable_type_arguments_written_out.dart';
import 'package:assay/src/rules/inline_pragma_without_body.dart';
import 'package:assay/src/rules/javascript_channel_open_to_any_page.dart';
import 'package:assay/src/rules/json_cast_to_typed_collection.dart';
import 'package:assay/src/rules/json_number_cast_to_double.dart';
import 'package:assay/src/rules/keyword_on_wildcard.dart';
import 'package:assay/src/rules/late_field_never_assigned.dart';
import 'package:assay/src/rules/lifecycle_super_call_order.dart';
import 'package:assay/src/rules/link_parameter_opened_unchecked.dart';
import 'package:assay/src/rules/listener_never_removed.dart';
import 'package:assay/src/rules/local_declared_outside_its_block.dart';
import 'package:assay/src/rules/local_variable_only_copied.dart';
import 'package:assay/src/rules/lookup_through_outer_context.dart';
import 'package:assay/src/rules/loop_exits_on_first_pass.dart';
import 'package:assay/src/rules/loop_over_known_empty.dart';
import 'package:assay/src/rules/max_cognitive_complexity.dart';
import 'package:assay/src/rules/max_cyclomatic_complexity.dart';
import 'package:assay/src/rules/max_file_length.dart';
import 'package:assay/src/rules/max_function_length.dart';
import 'package:assay/src/rules/max_nesting_depth.dart';
import 'package:assay/src/rules/max_parameters.dart';
import 'package:assay/src/rules/max_widget_nesting.dart';
import 'package:assay/src/rules/media_query_of_for_one_property.dart';
import 'package:assay/src/rules/mergeable_switch_cases.dart';
import 'package:assay/src/rules/missing_throw.dart';
import 'package:assay/src/rules/misspelled_pragma.dart';
import 'package:assay/src/rules/mixin_applied_again.dart';
import 'package:assay/src/rules/mutating_cascade_assigned.dart';
import 'package:assay/src/rules/named_positional_record_field.dart';
import 'package:assay/src/rules/nested_future.dart';
import 'package:assay/src/rules/no_commented_out_code.dart';
import 'package:assay/src/rules/no_equal_branches.dart';
import 'package:assay/src/rules/no_magic_number.dart';
import 'package:assay/src/rules/no_placeholder_implementation.dart';
import 'package:assay/src/rules/no_side_effects_in_build.dart';
import 'package:assay/src/rules/no_trivial_assertion.dart';
import 'package:assay/src/rules/null_guarded_spread.dart';
import 'package:assay/src/rules/null_into_non_nullable_future.dart';
import 'package:assay/src/rules/nullable_to_string.dart';
import 'package:assay/src/rules/one_element_collection_read_back.dart';
import 'package:assay/src/rules/opacity_around_image.dart';
import 'package:assay/src/rules/override_changes_default_value.dart';
import 'package:assay/src/rules/overwritten_before_read.dart';
import 'package:assay/src/rules/parse_of_user_input.dart';
import 'package:assay/src/rules/pattern_only_tests_null.dart';
import 'package:assay/src/rules/private_exception_thrown.dart';
import 'package:assay/src/rules/private_field_never_assigned.dart';
import 'package:assay/src/rules/public_representation_field.dart';
import 'package:assay/src/rules/receiver_passed_to_itself.dart';
import 'package:assay/src/rules/record_inside_record.dart';
import 'package:assay/src/rules/recursive_to_string.dart';
import 'package:assay/src/rules/remainder_for_wrapping.dart';
import 'package:assay/src/rules/render_object_setter_without_equality_check.dart';
import 'package:assay/src/rules/return_at_function_end.dart';
import 'package:assay/src/rules/return_unawaited_in_try.dart';
import 'package:assay/src/rules/same_type_positional_fields.dart';
import 'package:assay/src/rules/secret_in_log.dart';
import 'package:assay/src/rules/secret_in_plain_preferences.dart';
import 'package:assay/src/rules/setstate_after_await.dart';
import 'package:assay/src/rules/several_public_widgets_in_file.dart';
import 'package:assay/src/rules/shorthand_inside_shorthand.dart';
import 'package:assay/src/rules/spread_of_empty_collection.dart';
import 'package:assay/src/rules/state_changed_outside_set_state.dart';
import 'package:assay/src/rules/stateful_widget_without_state.dart';
import 'package:assay/src/rules/static_field_without_shorthand.dart';
import 'package:assay/src/rules/stringified_async_value.dart';
import 'package:assay/src/rules/subscription_never_cancelled.dart';
import 'package:assay/src/rules/substring_of_display_text.dart';
import 'package:assay/src/rules/super_call_written_out.dart';
import 'package:assay/src/rules/suppression_requires_justification.dart';
import 'package:assay/src/rules/tear_off_in_string.dart';
import 'package:assay/src/rules/test_file_not_collected.dart';
import 'package:assay/src/rules/test_requires_assertion.dart';
import 'package:assay/src/rules/text_field_without_value_channel.dart';
import 'package:assay/src/rules/thrown_object_without_to_string.dart';
import 'package:assay/src/rules/top_level_shadows_inherited_member.dart';
import 'package:assay/src/rules/truncating_comparator.dart';
import 'package:assay/src/rules/type_filter_keeps_everything.dart';
import 'package:assay/src/rules/type_parameter_shadows_type.dart';
import 'package:assay/src/rules/typed_source_copied_with_from.dart';
import 'package:assay/src/rules/typedef_for_primitive.dart';
import 'package:assay/src/rules/unencodable_value_in_to_json.dart';
import 'package:assay/src/rules/uneven_digit_groups.dart';
import 'package:assay/src/rules/unreachable_extension_member.dart';
import 'package:assay/src/rules/unused_type_parameter.dart';
import 'package:assay/src/rules/update_render_object_misses_property.dart';
import 'package:assay/src/rules/weak_hash_for_secret.dart';
import 'package:assay/src/rules/weak_random_for_secret.dart';
import 'package:assay/src/rules/where_tested_for_emptiness.dart';
import 'package:assay/src/rules/widget_access_in_state_constructor.dart';
import 'package:assay/src/rules/widget_builds_itself.dart';
import 'package:assay/src/rules/wildcard_type_matches_everything.dart';

/// assay's rules: the one place that lists them.
///
/// Both hosts and the callers of the configuration reader take their rules
/// from here. A preset's rule map is checked against it: each preset
/// switches on exactly the rules listed here whose lowest preset it is or
/// comes after: `core` the blocking rules but those that wait in a later
/// preset, `recommended` every rule but those that wait in `strict`, and
/// `strict` every rule.
///
/// The rules for any Dart code come first and those for code that uses
/// Flutter after them, and in each of the two the blocking rules come before
/// the advisory ones.
final RuleRegistry ruleRegistry = RuleRegistry(const [
  AvoidDynamic(),
  AvoidNonNullAssertion(),
  AvoidSwallowedErrors(),
  NoPlaceholderImplementation(),
  SuppressionRequiresJustification(),
  NoEqualBranches(),
  TestRequiresAssertion(),
  NoTrivialAssertion(),
  IdenticalOperands(),
  DuplicateMapKey(),
  AssignmentAsCondition(),
  ImpossibleTypeTest(),
  JsonCastToTypedCollection(),
  RecursiveToString(),
  ReturnUnawaitedInTry(),
  ForLoopUpdatesWrongVariable(),
  MissingThrow(),
  TestFileNotCollected(),
  MisspelledPragma(),
  ReceiverPassedToItself(),
  FutureAwaitedTooLate(),
  IncompleteEnumMapLookup(),
  SubscriptionNeverCancelled(),
  LateFieldNeverAssigned(),
  CertificateCheckSwitchedOff(),
  CleartextRequest(),
  HardCodedCredential(),
  DeterministicEncryption(),
  DiscardedNewValue(),
  JsonNumberCastToDouble(),
  CollectionAsMapKey(),
  TruncatingComparator(),
  AvoidLate(),
  NoCommentedOutCode(),
  AvoidUnusedParameters(),
  NoMagicNumber(),
  AvoidGlobalMutableState(),
  MaxFunctionLength(),
  MaxCyclomaticComplexity(),
  MaxCognitiveComplexity(),
  MaxNestingDepth(),
  MaxParameters(),
  MaxFileLength(),
  DuplicatePatternAlternative(),
  CollectionIdentityComparison(),
  DuplicateCascadeAssignment(),
  ConstantCondition(),
  AccessorReadsOtherField(),
  UnencodableValueInToJson(),
  CastToExtensionType(),
  EnumValueByIndex(),
  NullIntoNonNullableFuture(),
  CompleteErrorWithoutStackTrace(),
  StringifiedAsyncValue(),
  TearOffInString(),
  DefaultToString(),
  ThrownObjectWithoutToString(),
  LoopExitsOnFirstPass(),
  OverwrittenBeforeRead(),
  PrivateFieldNeverAssigned(),
  UnreachableExtensionMember(),
  OverrideChangesDefaultValue(),
  DoubledSlashInUri(),
  DuplicateTestName(),
  DuplicateTestAssertion(),
  EmptyTestGroup(),
  CallMethodWrittenOut(),
  OneElementCollectionReadBack(),
  CompareToForEquality(),
  ContinueAtLoopEnd(),
  EmptyEnumConstantArguments(),
  ExtendsObjectWrittenOut(),
  LocalVariableOnlyCopied(),
  FoldableNegation(),
  ReturnAtFunctionEnd(),
  SuperCallWrittenOut(),
  TypeFilterKeepsEverything(),
  CastToOwnType(),
  CatchOnlyRethrows(),
  MixinAppliedAgain(),
  SpreadOfEmptyCollection(),
  KeywordOnWildcard(),
  ContainsOnMapKeys(),
  InlinePragmaWithoutBody(),
  WhereTestedForEmptiness(),
  TypedSourceCopiedWithFrom(),
  NullGuardedSpread(),
  PatternOnlyTestsNull(),
  WildcardTypeMatchesEverything(),
  DuplicateLocalValue(),
  AmbiguousIfNullGrouping(),
  CatchAllCaseOnClosedType(),
  UnusedTypeParameter(),
  TypeParameterShadowsType(),
  NullableToString(),
  NestedFuture(),
  AsyncCallbackToVoidParameter(),
  AlwaysReturnsNull(),
  AlwaysReturnsSameConstant(),
  LoopOverKnownEmpty(),
  ConstantIndexInIndexedLoop(),
  EmptyBlock(),
  GetterHidesSuperField(),
  TopLevelShadowsInheritedMember(),
  CopyWithMissesField(),
  ElseAfterLeavingBranch(),
  UnevenDigitGroups(),
  InferableTypeArgumentsWrittenOut(),
  ChainedAssignment(),
  RecordInsideRecord(),
  ShorthandInsideShorthand(),
  NamedPositionalRecordField(),
  GetterRenamesRepresentation(),
  LocalDeclaredOutsideItsBlock(),
  MergeableSwitchCases(),
  EnumComparedInIfChain(),
  StaticFieldWithoutShorthand(),
  ConstructorCouldBeConst(),
  PublicRepresentationField(),
  PrivateExceptionThrown(),
  DuplicateEnumConstant(),
  ElementReadFromFilter(),
  WeakRandomForSecret(),
  WeakHashForSecret(),
  SecretInLog(),
  MutatingCascadeAssigned(),
  RemainderForWrapping(),
  FirstWhereWithoutOrElse(),
  ExposedMutableCollection(),
  TypedefForPrimitive(),
  SameTypePositionalFields(),
  SetstateAfterAwait(),
  DisposeOwnedResources(),
  NoSideEffectsInBuild(),
  FlexibleOutsideFlex(),
  WidgetBuildsItself(),
  WidgetAccessInStateConstructor(),
  LookupThroughOuterContext(),
  AvoidWidgetReturningMethods(),
  MaxWidgetNesting(),
  AvoidShrinkWrapInScrollables(),
  ListenerNeverRemoved(),
  LifecycleSuperCallOrder(),
  UpdateRenderObjectMissesProperty(),
  TextFieldWithoutValueChannel(),
  GestureDetectorWithoutHandler(),
  MediaQueryOfForOneProperty(),
  OpacityAroundImage(),
  StatefulWidgetWithoutState(),
  RenderObjectSetterWithoutEqualityCheck(),
  StateChangedOutsideSetState(),
  SeveralPublicWidgetsInFile(),
  GapBoxesInsteadOfSpacing(),
  ImageWithoutSemantics(),
  JavascriptChannelOpenToAnyPage(),
  LinkParameterOpenedUnchecked(),
  SecretInPlainPreferences(),
  ParseOfUserInput(),
  SubstringOfDisplayText(),
]);

/// A list of rules in which a rule is found by its name.
final class RuleRegistry {
  /// Creates a registry of [rules], kept in the order given.
  ///
  /// Throws an [ArgumentError] when two of the rules have the same name.
  RuleRegistry(Iterable<Rule> rules) : rules = List.unmodifiable(rules) {
    for (final rule in this.rules) {
      if (_byName.containsKey(rule.name)) {
        throw ArgumentError.value(
          rule.name,
          'rules',
          'Two rules have this name',
        );
      }
      _byName[rule.name] = rule;
    }
  }

  /// Every rule of the registry.
  final List<Rule> rules;

  final Map<String, Rule> _byName = {};

  /// The rule named [name], or `null` when the registry has no rule of that
  /// name.
  Rule? find(String name) => _byName[name];

  /// The rules of the registry that take over the violations of [rule], by
  /// their `takesOver`, in the order of the registry.
  List<Rule> rulesTakingOver(Rule rule) => [
    for (final other in rules)
      if (other.takesOver.contains(rule.name)) other,
  ];
}
