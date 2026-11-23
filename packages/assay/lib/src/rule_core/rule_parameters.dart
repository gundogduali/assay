import 'package:assay/src/rule_core/limit.dart';
import 'package:assay/src/rule_core/resolution_limits.dart';
import 'package:meta/meta.dart';

export 'package:assay/src/rule_core/limit.dart';

/// One rule parameter in a rule's schema: its name, the kind of value it
/// takes and the value it has when a project does not choose one.
@immutable
sealed class RuleParameter<T extends Object> {
  const RuleParameter({
    required this.name,
    required this.defaultValue,
    required this.description,
  });

  /// The key a project writes under the rule's name in its configuration.
  final String name;

  /// The value in effect when a project does not choose one.
  final T defaultValue;

  /// One sentence that says what the rule parameter tunes.
  final String description;

  /// The kind of value this rule parameter takes, in words, as a
  /// configuration error names it: `true or false`, for example.
  String get valueKind;

  /// The typed value of [raw], or `null` when [raw] is not a value this rule
  /// parameter takes.
  T? parse(Object? raw);

  /// The value in effect when an options file writes [written] over the
  /// first argument, the value in effect before it: the default, or what
  /// the files before it set. A written value takes the place of the earlier
  /// one as a whole, unless the kind lays it over the earlier one part by
  /// part.
  T over(T _, T written) => written;

  /// The parts of the value given by their names, each as an options file
  /// writes it, where the kind lays a written value over the earlier one part by
  /// part; `null` where a written value takes the place of the earlier one
  /// as a whole.
  Map<String, Object>? partsOf(T _) => null;
}

/// A rule parameter that is either `true` or `false`.
final class BoolRuleParameter extends RuleParameter<bool> {
  /// Creates a boolean rule parameter.
  const BoolRuleParameter({
    required super.name,
    required super.defaultValue,
    required super.description,
  });

  @override
  String get valueKind => 'true or false';

  @override
  bool? parse(Object? raw) => raw is bool ? raw : null;
}

/// A rule parameter that is a map from a string to a string, such as the
/// name of a method for each name of a type.
final class StringMapRuleParameter extends RuleParameter<Map<String, String>> {
  /// Creates a string-map rule parameter.
  const StringMapRuleParameter({
    required super.name,
    required super.defaultValue,
    required super.description,
  });

  @override
  String get valueKind => 'a map of strings';

  @override
  Map<String, String>? parse(Object? raw) {
    if (raw is! Map<Object?, Object?>) return null;
    final strings = <String, String>{};
    for (final MapEntry(:key, :value) in raw.entries) {
      if (key is! String || value is! String) return null;
      strings[key] = value;
    }
    return Map.unmodifiable(strings);
  }
}

/// A rule parameter that is a whole number above zero for each of some
/// resolutions, such as the largest size of an image by the resolution it
/// is made for.
///
/// A written map is laid over the one in effect before it, resolution by
/// resolution: the resolutions it names take its numbers, and the others
/// keep theirs, so `{3.0x: 2000}` over the default changes only 3.0x.
final class ResolutionLimitsRuleParameter
    extends RuleParameter<ResolutionLimits> {
  /// Creates a rule parameter of a whole number for each resolution.
  const ResolutionLimitsRuleParameter({
    required super.name,
    required super.defaultValue,
    required super.description,
  });

  @override
  String get valueKind =>
      'a map from a resolution, such as 2.0x, to a whole number above zero';

  @override
  ResolutionLimits? parse(Object? raw) => ResolutionLimits.parse(raw);

  @override
  ResolutionLimits over(ResolutionLimits earlier, ResolutionLimits written) =>
      earlier.overriddenBy(written);

  @override
  Map<String, Object> partsOf(ResolutionLimits value) => value.toJson();
}

/// A rule parameter that is a list of strings, such as a list of path globs.
final class StringListRuleParameter extends RuleParameter<List<String>> {
  /// Creates a string-list rule parameter.
  const StringListRuleParameter({
    required super.name,
    required super.defaultValue,
    required super.description,
  });

  @override
  String get valueKind => 'a list of strings';

  @override
  List<String>? parse(Object? raw) {
    if (raw is! List<Object?>) return null;
    final strings = raw.whereType<String>().toList(growable: false);
    return strings.length == raw.length ? List.unmodifiable(strings) : null;
  }
}

/// A rule parameter that is a list of file extensions, each written
/// without the dot, such as the extensions of the files that are images.
/// An extension is compared without regard to case.
final class FileExtensionListRuleParameter extends RuleParameter<List<String>> {
  /// Creates a rule parameter of a list of file extensions.
  const FileExtensionListRuleParameter({
    required super.name,
    required super.defaultValue,
    required super.description,
  });

  /// What an extension is: letters, digits, `_`, `+` and `-`, and no dot.
  static final _extension = RegExp(r'^[A-Za-z0-9_+-]+$');

  @override
  String get valueKind =>
      'a list of file extensions without the dot, such as png';

  @override
  List<String>? parse(Object? raw) {
    if (raw is! List<Object?>) return null;
    final extensions = [
      for (final entry in raw)
        if (entry is String && _extension.hasMatch(entry)) entry,
    ];
    return extensions.length == raw.length
        ? List.unmodifiable(extensions)
        : null;
  }

  /// Whether the name of the file at [path] ends with a dot and one of
  /// [extensions], compared without regard to case. A name that starts
  /// with its only dot has no extension.
  static bool hasOneOf(String path, List<String> extensions) {
    final name = path.substring(path.lastIndexOf('/') + 1);
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return false;
    final extension = name.substring(dot + 1).toLowerCase();
    return extensions.any((one) => one.toLowerCase() == extension);
  }
}

/// A rule parameter that is a list of resolutions, such as the resolution
/// variants an image is asked to have. A resolution is written as Flutter
/// names a resolution directory, such as `2x`, `2.0x` or `1.5x`, and is
/// held as `2.0x`, the lowest first.
final class ResolutionListRuleParameter extends RuleParameter<List<String>> {
  /// Creates a rule parameter of a list of resolutions.
  const ResolutionListRuleParameter({
    required super.name,
    required super.defaultValue,
    required super.description,
  });

  @override
  String get valueKind => 'a list of resolutions, such as [2.0x, 3.0x]';

  /// The list that [raw] is, each resolution as `2.0x`, the lowest first;
  /// `null` for an entry that is no resolution above zero, a resolution
  /// named twice, such as `2x` and `2.0x`, or anything that is no list.
  @override
  List<String>? parse(Object? raw) {
    if (raw is! List<Object?>) return null;
    final resolutions = {
      for (final entry in raw)
        if (entry is String) ?ResolutionLimits.resolutionNamed(entry),
    };
    if (resolutions.length != raw.length) return null;
    return List.unmodifiable([
      for (final resolution in [...resolutions]..sort())
        ResolutionLimits.nameOf(resolution),
    ]);
  }
}

/// A rule parameter that is a list of numbers, whole or not, such as the
/// numbers a rule allows.
final class NumberListRuleParameter extends RuleParameter<List<num>> {
  /// Creates a number-list rule parameter.
  const NumberListRuleParameter({
    required super.name,
    required super.defaultValue,
    required super.description,
  });

  @override
  String get valueKind => 'a list of numbers';

  @override
  List<num>? parse(Object? raw) {
    if (raw is! List<Object?>) return null;
    final numbers = raw.whereType<num>().toList(growable: false);
    return numbers.length == raw.length ? List.unmodifiable(numbers) : null;
  }
}

/// A rule parameter that is a limit: a whole number, zero or more, that a
/// measured value may reach and not pass.
///
/// A rule gives its limit no number: a preset or the project does. The
/// default is therefore no limit at all, which no value is over, so a rule
/// reports nothing until a limit is chosen.
final class LimitRuleParameter extends RuleParameter<Limit> {
  /// Creates a limit rule parameter.
  const LimitRuleParameter({required super.name, required super.description})
    : super(defaultValue: const Limit.none());

  @override
  String get valueKind => 'a whole number, zero or more';

  /// The limit that [raw] is: a whole number that is not negative, as a
  /// configuration writes it, or a limit itself, as rule parameters hold it.
  @override
  Limit? parse(Object? raw) => switch (raw) {
    Limit() => raw,
    int() when raw >= 0 => Limit(raw),
    _ => null,
  };
}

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
