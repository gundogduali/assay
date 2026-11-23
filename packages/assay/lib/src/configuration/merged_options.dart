import 'package:assay/src/configuration/yaml_content.dart';
import 'package:meta/meta.dart';
import 'package:yaml/yaml.dart';

/// A value of an options file as the analyzer holds it once the file is
/// merged over the files it includes.
///
/// The analyzer does not apply a file key by key over the files before it.
/// It merges the two, value by value, and the kind of each value decides
/// what becomes of the one below it:
///
/// - two maps are merged key by key, a key as it is written, upper and
///   lower case apart;
/// - two lists are joined;
/// - a list of names and a map that holds only `true` and `false` are
///   merged as two maps, each name of the list switched on;
/// - a value that is not written, or written as nothing, leaves the value
///   below it as it is;
/// - any other value replaces the value below it whole, whatever was there:
///   a number in the place of a map drops the map.
@immutable
sealed class MergedValue {
  const MergedValue();

  /// The value of [node], which the options file at [file] writes.
  factory MergedValue.of(YamlNode node, Uri file) => switch (node) {
    YamlMap() => MergedMap({
      for (final (key, value) in entriesOf(node))
        key: MergedValue.of(value, file),
    }),
    YamlList(:final nodes) => MergedList([
      for (final item in nodes) MergedValue.of(item, file),
    ]),
    _ => MergedScalar(node.value, file),
  };

  /// This value with [over], the same value of a file that is applied over
  /// the file of this one, as the analyzer merges the two.
  MergedValue mergedWith(MergedValue over) => switch ((this, over)) {
    (final MergedMap below, final MergedMap above) => below.withEntriesOf(
      above,
    ),
    (final MergedList below, final MergedList above) => below._joinedWith(
      above,
    ),
    (final MergedList below, final MergedMap above) => below._under(above),
    (final MergedMap below, final MergedList above) => above._over(below),
    (_, MergedScalar(value: null)) => this,
    _ => over,
  };
}

/// A map of an options file, its keys as they are written, in the order
/// the files wrote them.
final class MergedMap extends MergedValue {
  /// Creates a map of [entries].
  const MergedMap([this.entries = const {}]);

  /// The value at each key.
  final Map<String, MergedValue> entries;

  /// The map at [key], or `null` when what is there is no map.
  MergedMap? mapAt(String key) => switch (entries[key]) {
    final MergedMap map => map,
    _ => null,
  };

  bool get _holdsSwitchesOnly => entries.values.every(
    (value) => value is MergedScalar && value.value is bool,
  );

  /// This map with the entries of [over] merged over its own: the value at
  /// a key that both hold is the two merged, and a key that only [over]
  /// holds comes after the keys of this map.
  MergedMap withEntriesOf(MergedMap over) => MergedMap({
    ...entries,
    for (final MapEntry(:key, :value) in over.entries.entries)
      key: entries[key]?.mergedWith(value) ?? value,
  });
}

/// A list of an options file.
final class MergedList extends MergedValue {
  /// Creates a list of [items].
  const MergedList(this.items);

  /// The items, in the order the files wrote them.
  final List<MergedValue> items;

  bool get _holdsNamesOnly =>
      items.every((item) => item is MergedScalar && item.value is String);

  /// Whether the analyzer merges this list with [map] as two maps: it
  /// holds only names, and [map] only `true` and `false`.
  bool _mergesWith(MergedMap map) => _holdsNamesOnly && map._holdsSwitchesOnly;

  /// This list with the map [above] over it.
  MergedValue _under(MergedMap above) =>
      _mergesWith(above) ? _asSwitches().withEntriesOf(above) : above;

  /// This list over the map [below].
  MergedValue _over(MergedMap below) =>
      _mergesWith(below) ? below.withEntriesOf(_asSwitches()) : this;

  /// The names of this list as a map that switches each of them on, where
  /// its file wrote the name.
  MergedMap _asSwitches() => MergedMap({
    for (final item in items.whereType<MergedScalar>())
      '${item.value}': MergedScalar(true, item.file),
  });

  /// This list with the items of [over] after its own. An item that one
  /// file writes twice is held once; the same item of two files is held
  /// for each, since a path is read from where it is written.
  MergedList _joinedWith(MergedList over) => MergedList([
    ...items,
    for (final item in over.items)
      if (!items.any((known) => known == item)) item,
  ]);
}

/// A single value of an options file, with the file that wrote it.
final class MergedScalar extends MergedValue {
  /// Creates the [value] that the options file at [file] writes.
  const MergedScalar(this.value, this.file);

  /// The value as YAML holds it: text, a number, `true`, `false` or
  /// nothing.
  final Object? value;

  /// The address of the options file that wrote the value.
  final Uri file;

  @override
  bool operator ==(Object other) =>
      other is MergedScalar && other.value == value && other.file == file;

  @override
  int get hashCode => Object.hash(value, file);
}
