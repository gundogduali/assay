import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:meta/meta.dart';

/// The rule parameters a rule has: the two common ones, which every rule has,
/// followed by the rule's own.
@immutable
final class RuleParameterSchema {
  /// Creates the schema of a rule whose own rule parameters are [own].
  ///
  /// The common rule parameters [enabled] and [exclude] are part of every
  /// schema and are not listed in [own].
  const RuleParameterSchema([this.own = const []]);

  /// The common rule parameter that switches a rule off for the whole
  /// project. Only `false` has an effect.
  ///
  /// The hosts apply it; a rule never reads it.
  static const enabled = BoolRuleParameter(
    name: 'enabled',
    defaultValue: true,
    description: 'Set to false to switch the rule off for the whole project.',
  );

  /// The common rule parameter that lists the path globs where a rule is
  /// silent.
  ///
  /// The hosts apply it; a rule never reads it.
  static const exclude = StringListRuleParameter(
    name: 'exclude',
    defaultValue: [],
    description: 'Path globs where the rule is silent.',
  );

  /// The rule parameters that only this rule has.
  final List<RuleParameter<Object>> own;

  /// Every rule parameter of the rule: the common two, then the rule's own.
  List<RuleParameter<Object>> get parameters => [enabled, exclude, ...own];

  /// The rule parameter named [name], or `null` when the rule has none of
  /// that name.
  RuleParameter<Object>? find(String name) {
    for (final parameter in parameters) {
      if (parameter.name == name) return parameter;
    }
    return null;
  }
}

/// The values of a rule's parameters in effect for one run of the rule.
@immutable
final class RuleParameters {
  /// Creates the values of [schema]: its defaults, with the entries of
  /// [values] over them.
  ///
  /// Throws an [ArgumentError] when [values] names a rule parameter that
  /// [schema] does not have, or gives one a value of the wrong kind.
  factory RuleParameters(
    RuleParameterSchema schema, [
    Map<String, Object?> values = const {},
  ]) {
    final unknown = values.keys.where((name) => schema.find(name) == null);
    if (unknown.isNotEmpty) {
      throw ArgumentError.value(
        unknown.first,
        'values',
        'The rule has no rule parameter of this name',
      );
    }
    return RuleParameters._({
      for (final parameter in schema.parameters)
        parameter.name: values.containsKey(parameter.name)
            ? _parsed(parameter, values[parameter.name])
            : parameter.defaultValue,
    });
  }

  const RuleParameters._(this._values);

  final Map<String, Object> _values;

  /// Whether the rule is on. The hosts apply this; a rule never reads it.
  bool get enabled => valueOf(RuleParameterSchema.enabled);

  /// The path globs where the rule is silent. The hosts apply this; a rule
  /// never reads it.
  List<String> get exclude => valueOf(RuleParameterSchema.exclude);

  /// The value in effect for [parameter].
  ///
  /// Throws an [ArgumentError] when [parameter] is not in the schema these
  /// values were created for.
  T valueOf<T extends Object>(RuleParameter<T> parameter) {
    final value = parameter.parse(_values[parameter.name]);
    if (value == null) {
      throw ArgumentError.value(
        parameter.name,
        'parameter',
        "Not a rule parameter of this rule's schema",
      );
    }
    return value;
  }

  static Object _parsed(RuleParameter<Object> parameter, Object? raw) {
    final value = parameter.parse(raw);
    if (value == null) {
      throw ArgumentError.value(
        raw,
        parameter.name,
        'Not a value this rule parameter takes',
      );
    }
    return value;
  }
}
