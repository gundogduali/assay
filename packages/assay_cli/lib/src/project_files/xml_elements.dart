import 'package:meta/meta.dart';

/// The namespace of the attributes of an Android manifest and of its
/// resources, which a manifest binds to the prefix `android`.
const androidNamespace = 'http://schemas.android.com/apk/res/android';

/// The namespace of the build tools' markers in an Android manifest, which
/// a manifest binds to the prefix `tools`.
const toolsNamespace = 'http://schemas.android.com/tools';

/// One element of an XML document as the reader of the project-file checks
/// reads it: its name, its attributes, the elements inside it and the text
/// directly inside it, and where in the text of the document it stands.
///
/// Its name and the names of its attributes are resolved against the
/// namespaces declared on it and on the elements around it.
@immutable
final class XmlElement {
  /// Creates the element named [name] as written, whose [localName] is in
  /// [namespace], standing from [start] up to [end] of the text of its
  /// document.
  XmlElement({
    required this.name,
    required this.localName,
    required this.namespace,
    required List<XmlAttribute> attributes,
    required List<XmlElement> children,
    required this.text,
    required this.start,
    required this.end,
  }) : attributes = List.unmodifiable(attributes),
       children = List.unmodifiable(children);

  /// The name of the element as written, with its prefix where it has one:
  /// `application`, `android:label`.
  final String name;

  /// The name of the element without its prefix.
  final String localName;

  /// The namespace the name of the element is in, or `null` for one in no
  /// namespace.
  final String? namespace;

  /// The attributes of the element, in the order they are written.
  final List<XmlAttribute> attributes;

  /// The elements directly inside the element, in their order.
  final List<XmlElement> children;

  /// The text directly inside the element, its character data and CDATA
  /// sections, with the references to characters and entities replaced by
  /// what they stand for and each line ending read as a line feed.
  final String text;

  /// Where the element starts in the text of its document: the offset of
  /// the `<` of its start tag.
  final int start;

  /// Where the element ends in the text of its document: the offset past
  /// the `>` of its end tag, or of its start tag where it is empty.
  final int end;

  /// The attribute of the element whose local name is [localName] in
  /// [namespace], or in no namespace where none is given, or `null` where
  /// the element has no such attribute.
  XmlAttribute? attribute(String localName, {String? namespace}) {
    for (final attribute in attributes) {
      if (attribute.localName == localName &&
          attribute.namespace == namespace) {
        return attribute;
      }
    }
    return null;
  }

  /// The elements directly inside the element whose local name is
  /// [localName] and that are in no namespace, as the elements of a
  /// manifest and of a property list are.
  Iterable<XmlElement> childrenNamed(String localName) => children.where(
    (child) => child.localName == localName && child.namespace == null,
  );
}

/// One attribute of an [XmlElement]: its name, its value and where it
/// stands in the text of its document.
@immutable
final class XmlAttribute {
  /// Creates the attribute named [name] as written, whose [localName] is in
  /// [namespace], of [value], standing from [start] up to [end] of the text
  /// of its document.
  const XmlAttribute({
    required this.name,
    required this.localName,
    required this.namespace,
    required this.value,
    required this.start,
    required this.end,
  });

  /// The name of the attribute as written, with its prefix where it has
  /// one: `android:exported`.
  final String name;

  /// The name of the attribute without its prefix: `exported`.
  final String localName;

  /// The namespace the name of the attribute is in, or `null` for one
  /// without a prefix, which is in no namespace.
  final String? namespace;

  /// The value of the attribute, with the references to characters and
  /// entities replaced by what they stand for and each tab and line ending
  /// read as a space.
  final String value;

  /// Where the attribute starts in the text of its document: the offset of
  /// the first character of its name.
  final int start;

  /// Where the attribute ends in the text of its document: the offset past
  /// the quote that closes its value.
  final int end;

  /// Whether the value is the boolean `true`, in any case and with white
  /// space around it, as the Android build reads a boolean attribute. A
  /// reference to a resource, such as `@bool/debug`, is no `true`.
  bool get isTrue => value.trim().toLowerCase() == 'true';
}

/// A text that is not a well-formed XML document, or not of the structure a
/// reader expects of one, and where in the text that is so.
@immutable
final class XmlFormatException implements Exception {
  /// Creates the exception that [message] describes, found at [offset] of
  /// the text.
  const XmlFormatException(this.message, this.offset);

  /// What is wrong, in a sentence without its full stop.
  final String message;

  /// Where in the text it is wrong, as an offset.
  final int offset;

  @override
  String toString() => 'XmlFormatException: $message at offset $offset';
}
