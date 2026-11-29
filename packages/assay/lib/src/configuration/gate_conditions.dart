import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:meta/meta.dart';

/// What the options files set under `assay.gate`, each with the file it
/// came from: the gate conditions, thresholds on measures of the project
/// that a judgement fails below and ceilings that it fails above; and
/// whether the gate fails on advisory violations, which is no condition.
///
/// Whether the gate fails on advisory violations is
/// `assay.gate.fail_on_advisory`: where it is `true`, an advisory
/// violation fails the gate where a blocking one would, with its own
/// failure reason. It is `false` unless an options file writes it.
///
/// The conditions on coverage are under `assay.gate.coverage`: a least
/// share of the new coverable lines of a change that its tests cover, a
/// least share of all coverable lines of the project, and the size under
/// which a change is too small for the first to be judged. The gate judges
/// them only on a coverage report it is given.
///
/// The conditions on duplication are under `assay.gate.duplication`: a
/// largest share of the new code lines of a change that are duplicated, a
/// largest share of all code lines of the project, and the size under
/// which a change is too small for the first to be judged. The gate
/// judges them only where it is asked to judge duplication.
///
/// There is no condition unless an options file writes one; no preset
/// writes one.
@immutable
final class GateConditionsConfiguration {
  /// Creates the gate conditions; a value not given is its default: no
  /// condition, advisory violations failing nothing, and a small change of
  /// fewer than 20 new lines.
  const GateConditionsConfiguration({
    this.failOnAdvisory = const ConfiguredValue(false, null),
    this.minOnNewLines = const ConfiguredValue(Threshold.none(), null),
    this.minOverall = const ConfiguredValue(Threshold.none(), null),
    this.smallChange = const ConfiguredValue(_smallChangeByDefault, null),
    this.maxDuplicationOnNewLines = const ConfiguredValue(Ceiling.none(), null),
    this.maxDuplicationOverall = const ConfiguredValue(Ceiling.none(), null),
    this.duplicationSmallChange = const ConfiguredValue(
      _smallChangeByDefault,
      null,
    ),
  });

  /// The key of whether the gate fails on advisory violations as it does
  /// on blocking ones.
  static const failOnAdvisoryKey = BoolRuleParameter(
    name: 'fail_on_advisory',
    defaultValue: false,
    description:
        'Whether the gate fails on advisory violations as it does on '
        'blocking ones.',
  );

  /// The key of the least share, in percent, of the new coverable lines of
  /// a change that its tests cover.
  static const minOnNewLinesKey = PercentRuleParameter(
    name: 'min_on_new_lines',
    description:
        'The least share of the new coverable lines of a change that its '
        'tests cover, in percent.',
  );

  /// The key of the least share, in percent, of all coverable lines of the
  /// project that its tests cover.
  static const minOverallKey = PercentRuleParameter(
    name: 'min_overall',
    description:
        'The least share of all coverable lines of the project that its '
        'tests cover, in percent.',
  );

  /// The key of the size of a small change: a change of fewer new
  /// coverable lines than this is too small for the condition on the new
  /// lines to be judged.
  static const smallChangeKey = WholeNumberRuleParameter(
    name: 'small_change',
    defaultValue: _smallChangeByDefault,
    description:
        'A change of fewer new coverable lines than this is too small for '
        'the condition on the new lines to be judged.',
  );

  /// The key of the largest share, in percent, of the new code lines of a
  /// change that are duplicated.
  static const maxOnNewLinesKey = CeilingRuleParameter(
    name: 'max_on_new_lines',
    description:
        'The largest share of the new code lines of a change that are '
        'duplicated, in percent.',
  );

  /// The key of the largest share, in percent, of all code lines of the
  /// project that are duplicated.
  static const maxOverallKey = CeilingRuleParameter(
    name: 'max_overall',
    description:
        'The largest share of all code lines of the project that are '
        'duplicated, in percent.',
  );

  /// The key of the size of a small change for the conditions on
  /// duplication: a change of fewer new code lines than this is too small
  /// for the condition on the new lines to be judged.
  static const duplicationSmallChangeKey = WholeNumberRuleParameter(
    name: 'small_change',
    defaultValue: _smallChangeByDefault,
    description:
        'A change of fewer new code lines than this is too small for the '
        'condition on the new lines to be judged.',
  );

  static const _smallChangeByDefault = 20;

  /// The keys directly under `assay.gate` that hold a value, in the order
  /// they are listed, read and compared as those on coverage are.
  static const List<RuleParameter<Object>> directKeys = [failOnAdvisoryKey];

  /// The keys under `assay.gate.coverage`, in the order they are listed.
  /// They are read and compared as the rule parameters of a rule are, and
  /// have no `enabled` and no `exclude`: a condition is off unless written.
  static const List<RuleParameter<Object>> coverageKeys = [
    minOnNewLinesKey,
    minOverallKey,
    smallChangeKey,
  ];

  /// The keys under `assay.gate.duplication`, in the order they are
  /// listed, read and compared as those on coverage are.
  static const List<RuleParameter<Object>> duplicationKeys = [
    maxOnNewLinesKey,
    maxOverallKey,
    duplicationSmallChangeKey,
  ];

  /// Whether the gate fails on advisory violations as it does on blocking
  /// ones.
  final ConfiguredValue<bool> failOnAdvisory;

  /// The least share of the new coverable lines of a change that its tests
  /// cover, or no threshold, which is no condition.
  final ConfiguredValue<Threshold> minOnNewLines;

  /// The least share of all coverable lines of the project that its tests
  /// cover, or no threshold, which is no condition.
  final ConfiguredValue<Threshold> minOverall;

  /// The number of new coverable lines that a change has at least to have
  /// the condition on its new lines judged.
  final ConfiguredValue<int> smallChange;

  /// The largest share of the new code lines of a change that are
  /// duplicated, or no ceiling, which is no condition.
  final ConfiguredValue<Ceiling> maxDuplicationOnNewLines;

  /// The largest share of all code lines of the project that are
  /// duplicated, or no ceiling, which is no condition.
  final ConfiguredValue<Ceiling> maxDuplicationOverall;

  /// The number of new code lines that a change has at least to have the
  /// condition on the duplication of its new lines judged.
  final ConfiguredValue<int> duplicationSmallChange;

  /// How many conditions the options files write: each threshold and each
  /// ceiling. Whether the gate fails on advisory violations is no
  /// condition: it decides what fails the gate besides them.
  int get written => [
    minOnNewLines.value != const Threshold.none(),
    minOverall.value != const Threshold.none(),
    maxDuplicationOnNewLines.value != const Ceiling.none(),
    maxDuplicationOverall.value != const Ceiling.none(),
  ].where((isWritten) => isWritten).length;

  /// Every key directly under `assay.gate` that holds a value, in effect by
  /// its name, in the order of [directKeys], each with the file it came
  /// from.
  Map<String, ConfiguredValue<Object>> get directValues => {
    failOnAdvisoryKey.name: failOnAdvisory,
  };

  /// Every key under `assay.gate.coverage` in effect by its name, in the
  /// order of [coverageKeys], each with the file it came from.
  Map<String, ConfiguredValue<Object>> get coverageValues => {
    minOnNewLinesKey.name: minOnNewLines,
    minOverallKey.name: minOverall,
    smallChangeKey.name: smallChange,
  };

  /// Every key under `assay.gate.duplication` in effect by its name, in
  /// the order of [duplicationKeys], each with the file it came from.
  Map<String, ConfiguredValue<Object>> get duplicationValues => {
    maxOnNewLinesKey.name: maxDuplicationOnNewLines,
    maxOverallKey.name: maxDuplicationOverall,
    duplicationSmallChangeKey.name: duplicationSmallChange,
  };
}
