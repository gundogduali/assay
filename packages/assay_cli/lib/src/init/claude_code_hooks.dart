import 'dart:convert';

import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/agent_adapters/claude_code_adapter.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/init/same_in_order.dart';
import 'package:meta/meta.dart';

/// One of the three hooks that hold Claude Code to the gate, as the
/// settings of a project wire it.
enum ClaudeCodeHook {
  /// The hook at session start, which notes the commit that is checked out.
  sessionStart(
    event: 'SessionStart',
    command: 'session start',
    moment: 'at session start',
  ),

  /// The hook after each edit, which records the file in the session
  /// ledger. It runs after the two tools that write a file.
  afterEdit(
    event: 'PostToolUse',
    matcher: 'Edit|Write',
    command: 'ledger record',
    moment: 'after each edit',
  ),

  /// The hook at turn end, which runs the gate.
  turnEnd(event: 'Stop', command: Gate.command, moment: 'at turn end');

  const ClaudeCodeHook({
    required this.event,
    required this.command,
    required this.moment,
    this.matcher,
  });

  /// The event of Claude Code the hook runs at.
  final String event;

  /// The tools the hook runs after, as Claude Code matches them, or `null`
  /// for an event that takes no matcher.
  final String? matcher;

  /// The command of assay the hook starts, after the name of the program.
  final String command;

  /// When the hook runs, in words.
  final String moment;

  /// What the program is asked to do, after its name: the command, and the
  /// agent whose hook input it reads.
  String get arguments => '$command --$agentOption ${ClaudeCodeAdapter.name}';

  /// The command line the settings hold: the bare command `assay`, run
  /// from the project root. Claude Code starts a hook in the directory the
  /// agent is working in at that moment, so the command goes to the root
  /// of the project first.
  String get commandLine => 'cd "\$CLAUDE_PROJECT_DIR" && assay $arguments';

  /// The same command of assay where the directory of activated programs
  /// is not on the PATH of the hooks: started through the Dart tool, which
  /// stands in the place of `assay` in [commandLine] then. It is printed
  /// for a person and never written by assay, since the settings can be
  /// shared by everyone who works on the project.
  String get fallbackCommand =>
      'dart pub global run assay_cli:assay $arguments';

  /// The entry of the settings that wires the hook: one group of the
  /// hooks of its event.
  Map<String, Object?> get _group => {
    'matcher': ?matcher,
    'hooks': [
      {'type': 'command', 'command': commandLine},
    ],
  };

  /// Whether [commandLine], the command of a hook, starts this command of
  /// assay: as the bare command, through the Dart tool, or from a checkout
  /// of the source.
  bool _isStartedBy(String commandLine) => RegExp(
    r'''(?<![\w-])assay(?:\.dart)?["']?\s+'''
    '${command.replaceAll(' ', r'\s+')}'
    r'\s+--'
    '$agentOption'
    r'(?:=|\s+)'
    '${RegExp.escape(ClaudeCodeAdapter.name)}'
    r'(?![\w-])',
  ).hasMatch(commandLine);
}

/// The settings files of Claude Code in a project, each by its path
/// relative to the project root, with forward slashes.
abstract final class ClaudeCodeSettings {
  /// The file that is shared with everyone who works on the project.
  static const shared = '.claude/settings.json';

  /// The file of one person, which is not shared.
  static const local = '.claude/settings.local.json';
}

/// A settings text that cannot be read: it is not JSON, or not an object.
final class UnreadableSettings implements Exception {
  /// Creates the failure with why the text cannot be read.
  const UnreadableSettings(this.reason);

  /// Why: a clause that goes on a sentence which names the file.
  final String reason;

  @override
  String toString() => reason;
}

/// The hooks of assay that [text], the text of a settings file of Claude
/// Code, wires already: under the event of each, a command that starts the
/// command of assay, whichever way the program is named.
///
/// Throws an [UnreadableSettings] when [text] is no JSON object.
Set<ClaudeCodeHook> hooksWiredIn(String text) => _wiredIn(_settingsOf(text));

Set<ClaudeCodeHook> _wiredIn(Map<String, Object?> settings) {
  final hooks = settings['hooks'];
  if (hooks is! Map<String, Object?>) return const {};
  bool starts(ClaudeCodeHook hook, Object? group) => switch (group) {
    {'hooks': final List<Object?> commands} => commands.any(
      (one) => switch (one) {
        {'command': final String command} => hook._isStartedBy(command),
        _ => false,
      },
    ),
    _ => false,
  };
  return {
    for (final hook in ClaudeCodeHook.values)
      if (hooks[hook.event] case final List<Object?> groups)
        if (groups.any((group) => starts(hook, group))) hook,
  };
}

Map<String, Object?> _settingsOf(String text) {
  final Object? settings;
  try {
    settings = jsonDecode(text);
  } on FormatException catch (exception) {
    throw UnreadableSettings(
      'it cannot be read as JSON (${exception.message}'
      '${_placeOf(exception, text)}). JSON takes no comment and no comma '
      'after a last entry',
    );
  }
  if (settings is! Map<String, Object?>) {
    throw const UnreadableSettings('its content is not a JSON object');
  }
  return settings;
}

/// Where in [text] it stops being JSON, by line and column, when
/// [exception] says where.
String _placeOf(FormatException exception, String text) {
  final offset = exception.offset;
  if (offset == null || offset > text.length) return '';
  final before = text.substring(0, offset);
  final line = '\n'.allMatches(before).length + 1;
  final column = offset - (before.lastIndexOf('\n') + 1) + 1;
  return ' at line $line, column $column';
}

/// What wiring the hooks does to the text of a settings file.
@immutable
sealed class HookWiring {
  const HookWiring();
}

/// The settings wire the hooks once they hold [text].
final class HooksWired extends HookWiring {
  /// Creates the outcome of a text that was changed.
  const HooksWired(this.text, {required this.added});

  /// The new text of the settings file: the text it had, with the hooks in
  /// [added] written into it.
  final String text;

  /// The hooks that were added, in the order of [ClaudeCodeHook.values].
  final List<ClaudeCodeHook> added;
}

/// Nothing is to add, and the settings stay as they are.
final class HooksAlreadyWired extends HookWiring {
  /// Creates the outcome of a text that needs no change.
  const HooksAlreadyWired();
}

/// The settings stay as they are, because the hooks cannot be written into
/// them safely.
final class HookWiringRefused extends HookWiring {
  /// Creates the outcome of a text that is not changed.
  const HookWiringRefused(this.reason);

  /// Why: a clause that goes on a sentence which names the file.
  final String reason;
}

/// Writes the three hooks into [text], the text of a settings file of
/// Claude Code, or `null` for a project that has no such file.
///
/// A hook the text wires already is not added a second time, whichever
/// way its command names the program, and neither is a hook in
/// [wiredElsewhere]: one that the other settings file of the project
/// wires, where both files are read by Claude Code.
///
/// The text is edited, not written anew: every key, every other hook and
/// the order and the form of everything stay as they are, and a hook is
/// added as the last group of its event. Nothing is written into a text
/// that is not JSON, which is also what a comment or a comma after a last
/// entry makes of it, nor into one whose `hooks` are not in the form
/// Claude Code reads. Whatever the edit gives is read again and compared
/// with what it should hold, and a text that fails the comparison is
/// refused as well.
HookWiring wireHooks(
  String? text, {
  Set<ClaudeCodeHook> wiredElsewhere = const {},
}) {
  final Map<String, Object?> settings;
  try {
    settings = text == null || text.trim().isEmpty ? {} : _settingsOf(text);
  } on UnreadableSettings catch (unreadable) {
    return HookWiringRefused(unreadable.reason);
  }
  final wired = _wiredIn(settings);
  final missing = [
    for (final hook in ClaudeCodeHook.values)
      if (!wired.contains(hook) && !wiredElsewhere.contains(hook)) hook,
  ];
  if (missing.isEmpty) return const HooksAlreadyWired();

  final expected = _copyOfObject(settings);
  for (final hook in missing) {
    final hooks = expected.putIfAbsent('hooks', () => <String, Object?>{});
    if (hooks is! Map<String, Object?>) {
      return const HookWiringRefused(
        'its `hooks` entry is not an object of events, the form Claude Code '
        'reads',
      );
    }
    final groups = hooks.putIfAbsent(hook.event, () => <Object?>[]);
    if (groups is! List<Object?>) {
      return HookWiringRefused(
        'its `hooks.${hook.event}` entry is not a list, the form Claude '
        'Code reads',
      );
    }
    groups.add(hook._group);
  }
  if (text == null || settings.isEmpty) {
    // Nothing is there to keep: no file, an empty one, or an empty object.
    return HooksWired(
      '${const JsonEncoder.withIndent('  ').convert(expected)}\n',
      added: missing,
    );
  }

  var edited = text;
  for (final hook in missing) {
    edited = _JsonText(edited).withGroupOf(hook);
  }
  const refused = HookWiringRefused(
    'the hooks cannot be written into it without the risk of losing content',
  );
  try {
    return sameInOrder(jsonDecode(edited), expected)
        ? HooksWired(edited, added: missing)
        : refused;
  } on FormatException {
    // What was written is no JSON.
    return refused;
  }
}

Map<String, Object?> _copyOfObject(Map<String, Object?> object) => {
  for (final MapEntry(:key, :value) in object.entries) key: _copyOf(value),
};

Object? _copyOf(Object? value) => switch (value) {
  final Map<String, Object?> map => _copyOfObject(map),
  final List<Object?> list => [for (final one in list) _copyOf(one)],
  _ => value,
};

/// A JSON text that is edited in place: what is added is written between
/// what is there, and nothing that is there is written anew.
final class _JsonText {
  _JsonText(this.text);

  final String text;

  late final String _lineBreak = text.contains('\r\n') ? '\r\n' : '\n';

  /// What one level of the text is indented with: what the first indented
  /// line starts with, and two spaces in a text with no such line.
  late final String _unit =
      RegExp(r'\n([ \t]+)\S').firstMatch(text)?.group(1) ?? '  ';

  /// The text with the group of [hook] as the last group of the hooks of
  /// its event. The `hooks` object and the list of the event are added
  /// where the text has none.
  ///
  /// The text is a JSON object whose `hooks`, where it has them, are an
  /// object, and whose list of the event, where it has one, is a list.
  String withGroupOf(ClaudeCodeHook hook) {
    final root = _Scanner(text).value() as _Object;
    final hooks = root.valueOf('hooks');
    if (hooks is! _Object) {
      return _withMember(root, 'hooks', {
        hook.event: [hook._group],
      });
    }
    final groups = hooks.valueOf(hook.event);
    if (groups is! _Array) {
      return _withMember(hooks, hook.event, [hook._group]);
    }
    return _withChild(groups, (indent) => _written(hook._group, indent));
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
      case '[':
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
      case '"':
        return _string();
      default:
        while (_at < _text.length && !_endsScalar.contains(_text[_at])) {
          _at++;
        }
        return _Scalar(start, _at);
    }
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
