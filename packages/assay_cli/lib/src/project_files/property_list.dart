import 'package:assay_cli/src/project_files/xml_elements.dart';
import 'package:meta/meta.dart';

/// Reads the property list whose root element is [root], a `<plist>`, as
/// an `Info.plist` is written in XML, and returns its one value.
///
/// It reads dictionaries of keys and values, arrays, booleans and texts;
/// a number, a date and data are read as a [PlistScalar], whose value no
/// check reads. It throws an [XmlFormatException] at the element where the
/// document is no property list: a root element that is no `<plist>`, a
/// `<plist>` that holds no value or more than one, a value of a dictionary
/// without its key, a key without its value, and an element that is no
/// value of a property list.
PlistValue readPropertyList(XmlElement root) {
  if (root.localName != 'plist' || root.namespace != null) {
    throw XmlFormatException(
      'The root element is <${root.name}>, not <plist>',
      root.start,
    );
  }
  if (root.children.length != 1) {
    throw XmlFormatException(
      'A <plist> holds one value, and this one holds '
      '${root.children.length}',
      root.start,
    );
  }
  return _valueOf(root.children.single);
}

/// One value of a property list, read from its [element].
@immutable
sealed class PlistValue {
  const PlistValue(this.element);

  /// The element the value is written as.
  final XmlElement element;
}

/// A dictionary of a property list: its keys with their values, in the
/// order they are written.
final class PlistDictionary extends PlistValue {
  /// Creates the dictionary written as [element], of [entries].
  PlistDictionary(super.element, List<PlistEntry> entries)
    : entries = List.unmodifiable(entries);

  /// The keys with their values, in the order they are written, a key
  /// written twice twice.
  final List<PlistEntry> entries;

  /// The entry of [key], the last one where the key is written twice, as a
  /// dictionary built in the order of its entries keeps it; or `null`
  /// where the dictionary has no such key.
  PlistEntry? entryOf(String key) {
    for (final entry in entries.reversed) {
      if (entry.name == key) return entry;
    }
    return null;
  }

  /// Whether the dictionary has [key], whatever its value.
  bool holds(String key) => entryOf(key) != null;

  /// Whether the value of [key] is the boolean true, `<true/>`. A text
  /// such as `YES` is no boolean.
  bool isTrue(String key) => switch (entryOf(key)?.value) {
    PlistBoolean(isTrue: true) => true,
    _ => false,
  };

  /// The value of [key] where it is a dictionary, or `null`.
  PlistDictionary? dictionaryOf(String key) => switch (entryOf(key)?.value) {
    final PlistDictionary dictionary => dictionary,
    _ => null,
  };
}

/// One key of a dictionary with its value.
@immutable
final class PlistEntry {
  /// Creates the entry of the key written as [key], of [value].
  const PlistEntry(this.key, this.value);

  /// The `<key>` element.
  final XmlElement key;

  /// The value of the key.
  final PlistValue value;

  /// The key as written, its exact text: a key with white space around it
  /// is another key.
  String get name => key.text;
}

/// An array of a property list.
final class PlistArray extends PlistValue {
  /// Creates the array written as [element], of [items].
  PlistArray(super.element, List<PlistValue> items)
    : items = List.unmodifiable(items);

  /// The values of the array, in their order.
  final List<PlistValue> items;
}

/// A boolean of a property list: `<true/>` or `<false/>`.
final class PlistBoolean extends PlistValue {
  /// Creates the boolean written as [element].
  const PlistBoolean(super.element);

  /// Whether it is `<true/>`.
  bool get isTrue => element.localName == 'true';
}

/// A text of a property list: `<string>`.
final class PlistString extends PlistValue {
  /// Creates the text written as [element].
  const PlistString(super.element);

  /// The text.
  String get text => element.text;
}

/// A number, a date or data of a property list, whose value no check
/// reads.
final class PlistScalar extends PlistValue {
  /// Creates the value written as [element].
  const PlistScalar(super.element);
}

/// The value that [element] is written as.
PlistValue _valueOf(XmlElement element) {
  if (element.namespace != null) throw _noValue(element);
  return switch (element.localName) {
    'dict' => PlistDictionary(element, _entriesOf(element)),
    'array' => PlistArray(element, [
      for (final item in element.children) _valueOf(item),
    ]),
    'true' || 'false' => PlistBoolean(element),
    'string' => PlistString(element),
    'integer' || 'real' || 'date' || 'data' => PlistScalar(element),
    _ => throw _noValue(element),
  };
}

XmlFormatException _noValue(XmlElement element) => XmlFormatException(
  '<${element.name}> is no value of a property list',
  element.start,
);

/// The entries of the dictionary written as [dictionary]: each `<key>`
/// followed by the element of its value.
List<PlistEntry> _entriesOf(XmlElement dictionary) {
  final children = dictionary.children;
  final entries = <PlistEntry>[];
  for (var at = 0; at < children.length; at += 2) {
    final key = children[at];
    if (key.localName != 'key' || key.namespace != null) {
      throw XmlFormatException('A <key> is expected in <dict>', key.start);
    }
    if (at + 1 == children.length) {
      throw XmlFormatException('The key ${key.text} has no value', key.start);
    }
    entries.add(PlistEntry(key, _valueOf(children[at + 1])));
  }
  return entries;
}
