import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:meta/meta.dart';

/// The gate conditions as the options files set them under `assay.gate`:
/// thresholds on measures of the project that a judgement fails below,
/// each with the file it came from.
///
/// The conditions on coverage are under `assay.gate.coverage`: a least
/// share of the new coverable lines of a change that its tests cover, a
/// least share of all coverable lines of the project, and the size under
/// which a change is too small for the first to be judged. There is no
/// condition unless an options file writes one; no preset writes one.
/// The gate judges them only on a coverage report it is given.
@immutable
final class GateConditionsConfiguration {
  /// Creates the gate conditions; a value not given is its default: no
  /// condition, and a small change of fewer than 20 new coverable lines.
  const GateConditionsConfiguration({
    this.minOnNewLines = const ConfiguredValue(Threshold.none(), null),
    this.minOverall = const ConfiguredValue(Threshold.none(), null),
    this.smallChange = const ConfiguredValue(_smallChangeByDefault, null),
  });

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

  static const _smallChangeByDefault = 20;

  /// The keys under `assay.gate.coverage`, in the order they are listed.
  /// They are read and compared as the rule parameters of a rule are, and
  /// have no `enabled` and no `exclude`: a condition is off unless written.
  static const List<RuleParameter<Object>> coverageKeys = [
    minOnNewLinesKey,
    minOverallKey,
    smallChangeKey,
  ];

  /// The least share of the new coverable lines of a change that its tests
  /// cover, or no threshold, which is no condition.
  final ConfiguredValue<Threshold> minOnNewLines;

  /// The least share of all coverable lines of the project that its tests
  /// cover, or no threshold, which is no condition.
  final ConfiguredValue<Threshold> minOverall;

  /// The number of new coverable lines that a change has at least to have
  /// the condition on its new lines judged.
  final ConfiguredValue<int> smallChange;

  /// Every key under `assay.gate.coverage` in effect by its name, in the
  /// order of [coverageKeys], each with the file it came from.
  Map<String, ConfiguredValue<Object>> get coverageValues => {
    minOnNewLinesKey.name: minOnNewLines,
    minOverallKey.name: minOverall,
    smallChangeKey.name: smallChange,
  };
}
