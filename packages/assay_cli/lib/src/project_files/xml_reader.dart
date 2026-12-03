import 'package:assay_cli/src/project_files/xml_elements.dart';
import 'package:assay_cli/src/project_files/xml_text.dart';

/// Reads [text] as an XML document and returns its root element, with the
/// elements inside it, each at its place in [text].
///
/// It reads what the platform files of an app are written in: elements,
/// attributes in double or single quotes, text, CDATA sections and the
/// references to the five entities of XML and to characters, by number in
/// decimal or hexadecimal. It skips the XML declaration, a DOCTYPE with
/// its internal subset, processing instructions and comments, and a byte
/// order mark at the start. It resolves the prefixes of names against the
/// namespaces declared with `xmlns`. It validates nothing against a
/// schema or a DTD, and an entity a DTD declares is unknown to it.
///
/// It throws an [XmlFormatException] at the place where [text] is no
/// well-formed XML: an element that is not closed or closed by the end tag
/// of another, a second root element, text outside the root element, an
/// unknown entity, a value without quotes or with a `<` in it, an attribute
/// written twice, a prefix bound to no namespace, a comment, a CDATA
/// section or a processing instruction that is not closed.
XmlElement readXml(String text) => _Reader(text).document();

/// The reading of one document, from its start to its end.
final class _Reader {
  _Reader(this._text) : _at = _text.startsWith(_byteOrderMark) ? 1 : 0;

  static const _byteOrderMark = '﻿';

  final String _text;

  /// The offset the reading has come to.
  int _at;

  /// The elements whose start tag is read and whose end tag is not, the
  /// outermost first.
  final _open = <_Open>[];

  /// The root element, once its end tag is read.
  XmlElement? _root;

  XmlElement document() {
    while (_at < _text.length) {
      if (_text.startsWith('<', _at)) {
        _markup();
      } else {
        _characters();
      }
    }
    if (_open.isNotEmpty) {
      final open = _open.last;
      throw XmlFormatException('<${open.name}> is not closed', open.start);
    }
    return _root ?? (throw XmlFormatException('There is no element', _at));
  }

  /// Reads the markup that starts at the `<` the reading has come to.
  void _markup() {
    if (_text.startsWith('<!--', _at)) {
      _skipPast('-->', 'The comment is not closed');
    } else if (_text.startsWith(_cdataStart, _at)) {
      _cdata();
    } else if (_text.startsWith('<?', _at)) {
      _skipPast('?>', 'The processing instruction is not closed');
    } else if (_text.startsWith('<!DOCTYPE', _at)) {
      _doctype();
    } else if (_text.startsWith('</', _at)) {
      _endTag();
    } else {
      _startTag();
    }
  }

  static const _cdataStart = '<![CDATA[';
  static const _cdataEnd = ']]>';

  /// Moves the reading past the first [end] after it, or fails with
  /// [notClosed] where there is none.
  void _skipPast(String end, String notClosed) {
    final found = _text.indexOf(end, _at);
    if (found < 0) throw XmlFormatException(notClosed, _at);
    _at = found + end.length;
  }

  /// Reads the text up to the next `<` into the element it is in. Outside
  /// the root element only white space may stand.
  void _characters() {
    final start = _at;
    final next = _text.indexOf('<', _at);
    _at = next < 0 ? _text.length : next;
    final raw = _text.substring(start, _at);
    if (_open.isNotEmpty) {
      _open.last.text.write(decodedReferences(withLineFeeds(raw), start));
      return;
    }
    final spaces = raw.length - raw.trimLeft().length;
    if (spaces < raw.length) {
      final where = _root == null ? 'before' : 'after';
      throw XmlFormatException('Text $where the root element', start + spaces);
    }
  }

  void _cdata() {
    final start = _at;
    if (_open.isEmpty) {
      throw XmlFormatException('CDATA outside the root element', start);
    }
    final end = _text.indexOf(_cdataEnd, start);
    if (end < 0) throw XmlFormatException('CDATA is not closed', start);
    _open.last.text.write(
      withLineFeeds(_text.substring(start + _cdataStart.length, end)),
    );
    _at = end + _cdataEnd.length;
  }

  /// Skips a DOCTYPE, which may stand only before the root element.
  void _doctype() {
    final start = _at;
    if (_open.isNotEmpty || _root != null) {
      throw XmlFormatException('A DOCTYPE inside the root element', start);
    }
    final match = _doctypePattern.matchAsPrefix(_text, start);
    if (match == null) {
      throw XmlFormatException('The DOCTYPE is not closed', start);
    }
    _at = match.end;
  }

  /// A DOCTYPE: its name and identifiers, quoted texts among them, and its
  /// internal subset in brackets, whose quoted texts may hold `]` and `>`.
  static final _doctypePattern = RegExp(
    r'''<!DOCTYPE(?:[^"'\[>]|"[^"]*"|'[^']*'|\[(?:[^"'\]]|"[^"]*"|'[^']*')*\])*>''',
  );

  void _endTag() {
    final start = _at;
    _at += '</'.length;
    final name = _name();
    _skipWhiteSpace();
    _expect('>', 'A > is expected after </$name');
    if (_open.isEmpty) {
      throw XmlFormatException('</$name> closes no element', start);
    }
    if (_open.last.name != name) {
      throw XmlFormatException(
        '</$name> where </${_open.last.name}> is expected',
        start,
      );
    }
    _close(_open.removeLast());
  }

  void _startTag() {
    final start = _at;
    if (_open.isEmpty && _root != null) {
      throw XmlFormatException('A second root element', start);
    }
    _at++;
    final name = _name();
    final written = _attributes();
    final empty = _text.startsWith('/>', _at);
    _expect(empty ? '/>' : '>', 'A > is expected to end <$name');
    final open = _Open.of(
      name,
      start,
      written,
      around: _open.isEmpty ? XmlNamespaces.outside : _open.last.namespaces,
    );
    if (empty) {
      _close(open);
    } else {
      _open.add(open);
    }
  }

  /// Makes [open] an element that ends where the reading has come to, and
  /// puts it in the element around it, or makes it the root element.
  void _close(_Open open) {
    final element = open.endingAt(_at);
    if (_open.isEmpty) {
      _root = element;
    } else {
      _open.last.children.add(element);
    }
  }

  /// Reads the attributes of a start tag up to its `>` or `/>`.
  List<_Written> _attributes() {
    final attributes = <_Written>[];
    while (true) {
      final spaced = _skipWhiteSpace();
      if (_at >= _text.length ||
          _text.startsWith('>', _at) ||
          _text.startsWith('/>', _at)) {
        return attributes;
      }
      if (!spaced) {
        throw XmlFormatException(
          'White space is expected between attributes',
          _at,
        );
      }
      final attribute = _attribute();
      if (attributes.any((other) => other.name == attribute.name)) {
        throw XmlFormatException(
          'The attribute ${attribute.name} is written twice',
          attribute.start,
        );
      }
      attributes.add(attribute);
    }
  }

  /// Reads one attribute: its name, `=` and its value in quotes.
  _Written _attribute() {
    final start = _at;
    final name = _name();
    _skipWhiteSpace();
    _expect('=', 'A = is expected after $name');
    _skipWhiteSpace();
    final opening = _at;
    final quote = opening < _text.length ? _text[opening] : '';
    if (quote != '"' && quote != "'") {
      throw XmlFormatException('A quote is expected after $name=', opening);
    }
    final closing = _text.indexOf(quote, opening + 1);
    if (closing < 0) {
      throw XmlFormatException('The value of $name is not closed', opening);
    }
    final raw = _text.substring(opening + 1, closing);
    final less = raw.indexOf('<');
    if (less >= 0) {
      throw XmlFormatException('A < in the value of $name', opening + 1 + less);
    }
    _at = closing + 1;
    return (
      name: name,
      value: decodedReferences(withSpaces(raw), opening + 1),
      start: start,
      end: _at,
    );
  }

  /// Reads a name at the place the reading has come to.
  String _name() {
    final match = _namePattern.matchAsPrefix(_text, _at);
    if (match == null) throw XmlFormatException('A name is expected', _at);
    _at = match.end;
    return match[0] ?? '';
  }

  /// The names of elements and attributes.
  static final _namePattern = RegExp('[A-Za-z_:À-￿][A-Za-z0-9._:·À-￿-]*');

  /// Moves the reading past white space, and says whether there was any.
  bool _skipWhiteSpace() {
    final start = _at;
    while (_at < _text.length && _whiteSpace.contains(_text[_at])) {
      _at++;
    }
    return _at > start;
  }

  static const _whiteSpace = {' ', '\t', '\n', '\r'};

  /// Moves the reading past [expected], or fails with [message] where it
  /// does not stand there.
  void _expect(String expected, String message) {
    if (!_text.startsWith(expected, _at)) {
      throw XmlFormatException(message, _at);
    }
    _at += expected.length;
  }
}

/// An attribute as written in a start tag, before its namespace is known.
typedef _Written = ({String name, String value, int start, int end});

/// An element whose start tag is read and whose end tag is not yet: its
/// name and attributes resolved against the namespaces it declares and
/// those declared around it, and what is read inside it so far.
final class _Open {
  _Open._({
    required this.name,
    required this.start,
    required this.namespaces,
    required this.localName,
    required this.namespace,
    required this.attributes,
  });

  /// The element named [name] whose start tag is at [start] and holds
  /// [written], in the namespaces declared [around] it.
  factory _Open.of(
    String name,
    int start,
    List<_Written> written, {
    required XmlNamespaces around,
  }) {
    final namespaces = around.declaring([
      for (final attribute in written)
        (name: attribute.name, value: attribute.value),
    ]);
    final (:localName, :namespace) = namespaces.resolve(
      name,
      isElement: true,
      at: start + 1,
    );
    return _Open._(
      name: name,
      start: start,
      namespaces: namespaces,
      localName: localName,
      namespace: namespace,
      attributes: [
        for (final attribute in written) _resolved(attribute, namespaces),
      ],
    );
  }

  final String name;
  final int start;
  final XmlNamespaces namespaces;
  final String localName;
  final String? namespace;
  final List<XmlAttribute> attributes;
  final children = <XmlElement>[];
  final text = StringBuffer();

  /// The element, which ends at [end].
  XmlElement endingAt(int end) => XmlElement(
    name: name,
    localName: localName,
    namespace: namespace,
    attributes: attributes,
    children: children,
    text: '$text',
    start: start,
    end: end,
  );

  static XmlAttribute _resolved(_Written written, XmlNamespaces namespaces) {
    final (:localName, :namespace) = namespaces.resolve(
      written.name,
      isElement: false,
      at: written.start,
    );
    return XmlAttribute(
      name: written.name,
      localName: localName,
      namespace: namespace,
      value: written.value,
      start: written.start,
      end: written.end,
    );
  }
}
