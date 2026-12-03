import 'package:assay_cli/src/project_files/xml_elements.dart';
import 'package:meta/meta.dart';

/// The namespaces bound where an element of an XML document stands, by
/// their prefixes, against which the names of the element and of its
/// attributes are resolved.
@immutable
final class XmlNamespaces {
  const XmlNamespaces._(this._bound, this._default);

  /// The namespaces bound outside every element: `xml`, and `xmlns`, the
  /// prefix of the declarations of namespaces.
  static const outside = XmlNamespaces._({
    'xml': 'http://www.w3.org/XML/1998/namespace',
    'xmlns': 'http://www.w3.org/2000/xmlns/',
  }, null);

  final Map<String, String> _bound;

  /// The default namespace, of an element without a prefix, or `null`
  /// where none is declared.
  final String? _default;

  /// The namespaces of an element whose attributes are [attributes], by
  /// their names as written and their values, which declare namespaces
  /// with `xmlns` and `xmlns:<prefix>` beside those bound around it.
  XmlNamespaces declaring(Iterable<({String name, String value})> attributes) {
    final bound = {..._bound};
    var byDefault = _default;
    for (final (:name, :value) in attributes) {
      if (name == 'xmlns') {
        byDefault = value.isEmpty ? null : value;
      } else if (name.startsWith(_declaration) && value.isNotEmpty) {
        bound[name.substring(_declaration.length)] = value;
      }
    }
    return XmlNamespaces._(bound, byDefault);
  }

  static const _declaration = 'xmlns:';

  /// The local name of [name] and the namespace it is in: that of its
  /// prefix, or for a name without one the default namespace where
  /// [isElement] and no namespace for an attribute. A prefix bound to no
  /// namespace is an error at [at].
  ({String localName, String? namespace}) resolve(
    String name, {
    required bool isElement,
    required int at,
  }) {
    final colon = name.indexOf(':');
    if (colon <= 0) {
      return (localName: name, namespace: isElement ? _default : null);
    }
    final prefix = name.substring(0, colon);
    final namespace =
        _bound[prefix] ??
        (throw XmlFormatException(
          'The prefix $prefix is bound to no namespace',
          at,
        ));
    return (localName: name.substring(colon + 1), namespace: namespace);
  }
}

/// [raw], a text or the value of an attribute that starts at [offset] of
/// its document, with each reference to an entity or a character replaced
/// by what it stands for.
///
/// Only the five entities of XML are known: `&amp;`, `&lt;`, `&gt;`,
/// `&quot;` and `&apos;`; a character is referred to by its number in
/// decimal, `&#65;`, or in hexadecimal, `&#x41;`. An unknown entity and an
/// `&` that starts no reference are errors at their place.
String decodedReferences(String raw, int offset) {
  if (!raw.contains('&')) return raw;
  final decoded = StringBuffer();
  var at = 0;
  for (final match in _reference.allMatches(raw)) {
    decoded
      ..write(raw.substring(at, match.start))
      ..write(_referredTo(match, offset));
    at = match.end;
  }
  final rest = raw.substring(at);
  final lone = rest.indexOf('&');
  if (lone >= 0) {
    throw XmlFormatException(
      'A lone & that starts no reference',
      offset + at + lone,
    );
  }
  return '$decoded$rest';
}

/// [raw] with each line ending, CRLF or CR, read as a line feed, as XML
/// reads the line endings of a text.
String withLineFeeds(String raw) =>
    raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

/// [raw], the value of an attribute as written, with each tab and line
/// ending read as a space, as XML reads the white space of a value.
String withSpaces(String raw) =>
    withLineFeeds(raw).replaceAll(_tabOrLineFeed, ' ');

final _tabOrLineFeed = RegExp('[\t\n]');

/// A reference to an entity or a character.
final _reference = RegExp(r'&(#x[0-9A-Fa-f]+|#[0-9]+|[A-Za-z_][\w.-]*);');

/// What the reference [match], in a text that starts at [offset], stands
/// for.
String _referredTo(RegExpMatch match, int offset) {
  final name = match[1] ?? '';
  final code = _codeOf(name);
  if (code != null && code > 0 && code <= _greatestCharacter) {
    return String.fromCharCode(code);
  }
  return _entities[name] ??
      (throw XmlFormatException(
        'Unknown entity &$name;',
        offset + match.start,
      ));
}

/// The number of the character that [name], the name of a reference, refers
/// to, or `null` where it names an entity.
int? _codeOf(String name) {
  if (name.startsWith(_hexadecimalStart)) {
    return int.tryParse(
      name.substring(_hexadecimalStart.length),
      radix: _hexadecimal,
    );
  }
  return name.startsWith('#') ? int.tryParse(name.substring(1)) : null;
}

/// How the number of a character written in hexadecimal starts, and the
/// base of such a number.
const _hexadecimalStart = '#x';
const _hexadecimal = 16;

/// The entities of XML, by their names.
const Map<String, String> _entities = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
};

/// The greatest code point of Unicode.
const _greatestCharacter = 0x10FFFF;
