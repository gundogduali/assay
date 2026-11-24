import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rules/accessor_reads_other_field.dart';
import 'package:assay/src/rules/ambiguous_if_null_grouping.dart';
import 'package:assay/src/rules/assignment_as_condition.dart';
import 'package:assay/src/rules/avoid_dynamic.dart';
import 'package:assay/src/rules/avoid_global_mutable_state.dart';
import 'package:assay/src/rules/avoid_late.dart';
import 'package:assay/src/rules/avoid_non_null_assertion.dart';
import 'package:assay/src/rules/avoid_shrink_wrap_in_scrollables.dart';
import 'package:assay/src/rules/avoid_swallowed_errors.dart';
import 'package:assay/src/rules/avoid_unused_parameters.dart';
import 'package:assay/src/rules/avoid_widget_returning_methods.dart';
import 'package:assay/src/rules/collection_identity_comparison.dart';
import 'package:assay/src/rules/constant_condition.dart';
import 'package:assay/src/rules/dispose_owned_resources.dart';
import 'package:assay/src/rules/duplicate_cascade_assignment.dart';
import 'package:assay/src/rules/duplicate_map_key.dart';
import 'package:assay/src/rules/duplicate_pattern_alternative.dart';
import 'package:assay/src/rules/identical_operands.dart';
import 'package:assay/src/rules/max_cyclomatic_complexity.dart';
import 'package:assay/src/rules/max_file_length.dart';
import 'package:assay/src/rules/max_function_length.dart';
import 'package:assay/src/rules/max_nesting_depth.dart';
import 'package:assay/src/rules/max_parameters.dart';
import 'package:assay/src/rules/max_widget_nesting.dart';
import 'package:assay/src/rules/no_commented_out_code.dart';
import 'package:assay/src/rules/no_equal_branches.dart';
import 'package:assay/src/rules/no_magic_number.dart';
import 'package:assay/src/rules/no_placeholder_implementation.dart';
import 'package:assay/src/rules/no_side_effects_in_build.dart';
import 'package:assay/src/rules/no_trivial_assertion.dart';
import 'package:assay/src/rules/setstate_after_await.dart';
import 'package:assay/src/rules/suppression_requires_justification.dart';
import 'package:assay/src/rules/test_requires_assertion.dart';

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
  AvoidLate(),
  NoCommentedOutCode(),
  AvoidUnusedParameters(),
  NoMagicNumber(),
  AvoidGlobalMutableState(),
  MaxFunctionLength(),
  MaxCyclomaticComplexity(),
  MaxNestingDepth(),
  MaxParameters(),
  MaxFileLength(),
  DuplicatePatternAlternative(),
  CollectionIdentityComparison(),
  DuplicateCascadeAssignment(),
  ConstantCondition(),
  AccessorReadsOtherField(),
  AmbiguousIfNullGrouping(),
  SetstateAfterAwait(),
  DisposeOwnedResources(),
  NoSideEffectsInBuild(),
  AvoidWidgetReturningMethods(),
  MaxWidgetNesting(),
  AvoidShrinkWrapInScrollables(),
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
}
