import 'dart:convert';

/// A JSON text that is edited in place: what is added is written between
/// what is there, and nothing that is there is written anew.
final class JsonText {
  /// Creates the editor of [text], which is a JSON object.
  JsonText(this.text);

  /// The text as it is.
  final String text;

  late final String _lineBreak = text.contains('\r\n') ? '\r\n' : '\n';

  /// What one level of the text is indented with: what the first indented
  /// line starts with, and two spaces in a text with no such line.
  late final String _unit =
      RegExp(r'\n([ \t]+)\S').firstMatch(text)?.group(1) ?? '  ';

  /// The text with [group] as the last group of the hooks of [event]. The
  /// `hooks` object and the list of the event are added where the text has
  /// none.
  ///
  /// The text is a JSON object whose `hooks`, where it has them, are an
  /// object, and whose list of the event, where it has one, is a list.
  String withHookGroup(String event, Object? group) {
    final root = _Scanner(text).value() as _Object;
    final hooks = root.valueOf('hooks');
    if (hooks is! _Object) {
      return _withMember(root, 'hooks', {
        event: [group],
      });
    }
    final groups = hooks.valueOf(event);
    if (groups is! _Array) {
      return _withMember(hooks, event, [group]);
    }
    return _withChild(groups, (indent) => _written(group, indent));
  }

  String _withMember(_Object object, String key, Object? value) => _withChild(
    object,
    (indent) => '${jsonEncode(key)}: ${_written(value, indent)}',
  );

  /// The text with one more child in [parent], after the children it has.
  /// [child] writes the child for a line that starts with the indentation
  /// it is given, or on one line when it is given none.
  String _withChild(_Node parent, String Function(String? indent) child) {
    final children = switch (parent) {
      _Object(:final members) => [for (final member in members) member.key],
      _Array(:final elements) => elements,
      _Scalar() => const <_Node>[],
    };
    final ends = switch (parent) {
      _Object(:final members) => [for (final member in members) member.value],
      _ => children,
    };
    if (children.isEmpty) {
      // On one line in a text of one line; else on a line of its own, one
      // level below the line its parent opens on.
      if (!text.contains('\n')) {
        return text.replaceRange(parent.start + 1, parent.end - 1, child(null));
      }
      final outer = _indentOfLineAt(parent.start);
      final inner = '$outer$_unit';
      return text.replaceRange(
        parent.start + 1,
        parent.end - 1,
        '$_lineBreak$inner${child(inner)}$_lineBreak$outer',
      );
    }
    final after = ends.last.end;
    final first = children.first.start;
    final lineStart = text.lastIndexOf('\n', first) + 1;
    final indent = text.substring(lineStart, first);
    // Children that share a line with what opens their parent are joined
    // by a comma and a space; children on lines of their own get a line.
    return indent.trim().isNotEmpty
        ? text.replaceRange(after, after, ', ${child(null)}')
        : text.replaceRange(
            after,
            after,
            ',$_lineBreak$indent${child(indent)}',
          );
  }

  /// What the line of the character at [offset] is indented with.
  String _indentOfLineAt(int offset) {
    final lineStart = offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
    return RegExp(r'[ \t]*').matchAsPrefix(text, lineStart)?.group(0) ?? '';
  }

  /// [value] as JSON: on one line when [indent] is `null`, and else over
  /// lines, each after the first starting with [indent].
  String _written(Object? value, String? indent) => indent == null
      ? jsonEncode(value)
      : JsonEncoder.withIndent(
          _unit,
        ).convert(value).replaceAll('\n', '$_lineBreak$indent');
}

/// A value of a JSON text, with where it starts and ends in the text.
sealed class _Node {
  _Node(this.start, this.end);

  /// The offset of its first character.
  final int start;

  /// The offset after its last character.
  final int end;
}

final class _Object extends _Node {
  _Object(super.start, super.end, this.members);

  final List<({_Scalar key, String name, _Node value})> members;

  /// The value of the member named [name], the last of them where the
  /// text names it more than once, as a JSON reader takes it.
  _Node? valueOf(String name) {
    for (final member in members.reversed) {
      if (member.name == name) return member.value;
    }
    return null;
  }
}

final class _Array extends _Node {
  _Array(super.start, super.end, this.elements);

  final List<_Node> elements;
}

final class _Scalar extends _Node {
  _Scalar(super.start, super.end);
}

/// Finds where the values of a JSON text are. The text is valid JSON: it
/// was read by a JSON reader before.
final class _Scanner {
  _Scanner(this._text);

  final String _text;
  int _at = 0;

  static const _space = {' ', '\t', '\r', '\n'};
  static const Set<String> _endsScalar = {',', ']', '}', ..._space};

  void _skipSpace() {
    while (_at < _text.length && _space.contains(_text[_at])) {
      _at++;
    }
  }

  /// The next value of the text.
  _Node value() {
    _skipSpace();
    final start = _at;
    switch (_text[_at]) {
      case '{':
        return _object();
      case '[':
        return _array();
      case '"':
        return _string();
      default:
        while (_at < _text.length && !_endsScalar.contains(_text[_at])) {
          _at++;
        }
        return _Scalar(start, _at);
    }
  }

  /// The object that starts where the scanner stands.
  _Object _object() {
    final start = _at;
    _at++;
    final members = <({_Scalar key, String name, _Node value})>[];
    _skipSpace();
    while (_text[_at] != '}') {
      final key = _string();
      final name = jsonDecode(_text.substring(key.start, key.end));
      _skipSpace();
      _at++; // The colon.
      members.add((key: key, name: name as String, value: value()));
      _skipSpace();
      if (_text[_at] == ',') _at++;
      _skipSpace();
    }
    _at++;
    return _Object(start, _at, members);
  }

  /// The list that starts where the scanner stands.
  _Array _array() {
    final start = _at;
    _at++;
    final elements = <_Node>[];
    _skipSpace();
    while (_text[_at] != ']') {
      elements.add(value());
      _skipSpace();
      if (_text[_at] == ',') _at++;
      _skipSpace();
    }
    _at++;
    return _Array(start, _at, elements);
  }

  _Scalar _string() {
    final start = _at;
    _at++;
    while (_text[_at] != '"') {
      _at += _text[_at] == r'\' ? 2 : 1;
    }
    _at++;
    return _Scalar(start, _at);
  }
}
