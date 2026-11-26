import 'package:yaml/yaml.dart';

/// The entries of [map], each key as text.
Iterable<(String, YamlNode)> entriesOf(YamlMap map) => [
  for (final MapEntry(:key, :value) in map.nodes.entries)
    ('${key is YamlNode ? key.value : key}', value),
];

/// The value of [node] as plain maps, lists and scalars.
Object? plain(YamlNode node) => switch (node) {
  YamlMap() => {for (final (key, value) in entriesOf(node)) key: plain(value)},
  YamlList(:final nodes) => [for (final item in nodes) plain(item)],
  _ => node.value,
};

/// The rule map [ruleMap] as the analyzer reads it: a list switches every
/// name on, and a map switches a name on with `true` or a severity.
Map<String, bool> ruleMapOf(YamlNode? ruleMap) => switch (ruleMap) {
  YamlList(:final nodes) => {
    for (final node in nodes)
      if (node case YamlScalar(value: final String name)) name: true,
  },
  YamlMap(:final nodes) => {
    for (final MapEntry(:key, :value) in nodes.entries)
      if (key case YamlScalar(value: final String name))
        name: ?_switchOf(value),
  },
  _ => const {},
};

/// Whether [value], the value of a name in a rule map, switches the name
/// on: `true` and a severity other than `disable` do, `false` and
/// `disable` do not; `null` for any other value, which leaves the name
/// out.
bool? _switchOf(YamlNode value) => switch (value) {
  YamlScalar(value: final bool isOn) => isOn,
  YamlScalar(value: final String severity) => severity != 'disable',
  _ => null,
};
