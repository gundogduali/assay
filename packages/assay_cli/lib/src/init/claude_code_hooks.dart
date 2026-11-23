import 'dart:convert';

import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/agent_adapters/claude_code_adapter.dart';
import 'package:assay_cli/src/gate/gate.dart';
import 'package:assay_cli/src/init/json_text.dart';
import 'package:assay_cli/src/init/same_in_order.dart';
import 'package:meta/meta.dart';

/// One of the three hooks that hold Claude Code to the gate, as the
/// settings of a project wire it.
enum ClaudeCodeHook {
  /// The hook at session start, which notes the commit that is checked out.
  /// It runs for every way a session starts: a session that is resumed or
  /// whose conversation was compacted is observed by it like a new one.
  sessionStart(
    event: 'SessionStart',
    command: 'session start',
    moment: 'at session start',
    runsFor: ['startup', 'resume', 'clear', 'compact', 'fork'],
  ),

  /// The hook after each edit, which records the file in the session
  /// ledger. It runs after the two tools that write a file.
  afterEdit(
    event: 'PostToolUse',
    matcher: 'Edit|Write',
    command: 'ledger record',
    moment: 'after each edit',
    runsFor: ['Edit', 'Write'],
  ),

  /// The hook at turn end, which runs the gate.
  turnEnd(event: 'Stop', command: Gate.command, moment: 'at turn end');

  const ClaudeCodeHook({
    required this.event,
    required this.command,
    required this.moment,
    this.matcher,
    this.runsFor = const [],
  });

  /// The event of Claude Code the hook runs at.
  final String event;

  /// The matcher assay writes for the hook: the tools it runs after, as
  /// Claude Code matches them, or `null` where the hook runs at every
  /// occurrence of its event.
  final String? matcher;

  /// What the matcher of the event is compared with, each value the hook
  /// has to run for: the two tools that write a file, and the ways a
  /// session starts as the hooks reference of Claude Code names them, a
  /// new one, a resumed one, the one after the conversation was cleared,
  /// the one after it was compacted, and one forked from another. Empty
  /// for an event that takes no matcher, where Claude Code reads none.
  final List<String> runsFor;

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
  /// assay for the agent: as the bare command, through the Dart tool, or
  /// from a checkout of the source, with or without other options between
  /// the command and the one that names the agent. What follows the end of
  /// the command in a line of several is not read as its options.
  bool _isStartedBy(String commandLine) => RegExp(
    r'''(?<![\w-])assay(?:\.dart)?["']?\s+'''
    '${command.replaceAll(' ', r'\s+')}'
    r'\s+(?:[^|;&]*\s)?--'
    '$agentOption'
    r'(?:=|\s+)'
    '${RegExp.escape(ClaudeCodeAdapter.name)}'
    r'(?![\w-])',
  ).hasMatch(commandLine);

  /// Whether [groups], the groups of the event of this hook in a settings
  /// file, wire it: a group starts its command, and for every value of
  /// [runsFor] one of those groups runs. A hook after one of the tools
  /// only, or after another tool, leaves edits unrecorded, and a hook at
  /// session start that runs for a new session only leaves a session that
  /// is resumed, cleared or compacted unobserved: neither is the hook.
  bool _isWiredBy(List<Object?> groups) {
    final starting = groups.where(_isStartedIn);
    return starting.isNotEmpty &&
        runsFor.every(
          (value) => starting.any((group) => _runsFor(value, group)),
        );
  }

  /// Whether a command of [group], one group of hooks, starts this
  /// command of assay.
  bool _isStartedIn(Object? group) => switch (group) {
    {'hooks': final List<Object?> commands} => commands.any(
      (one) => switch (one) {
        {'command': final String command} => _isStartedBy(command),
        _ => false,
      },
    ),
    _ => false,
  };

  /// Whether the hooks of [group] run for [value], the name of a tool or
  /// of a way a session starts, as Claude Code reads the matcher of a
  /// group: none, an empty one and `*` are every value; names, with `|` or
  /// a comma between them, are those values exactly; anything else is a
  /// regular expression that matches anywhere in the value.
  static bool _runsFor(String value, Object? group) {
    if (group is! Map<String, Object?>) return false;
    final matcher = group['matcher'];
    if (matcher == null || matcher == '' || matcher == '*') return true;
    if (matcher is! String) return false;
    if (_namesOnly.hasMatch(matcher)) {
      return matcher.split(_betweenNames).any((name) => name.trim() == value);
    }
    try {
      return RegExp(matcher).hasMatch(value);
    } on FormatException {
      return false;
    }
  }

  static final _namesOnly = RegExp(r'^[\w\- ,|]+$');

  static final _betweenNames = RegExp('[|,]');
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
/// command of assay, whichever way the program is named and whatever
/// other options it is given; for the hook after each edit, in groups
/// that run after both tools that write a file, and for the hook at
/// session start, in groups that run for every way a session starts.
///
/// Throws an [UnreadableSettings] when [text] is no JSON object.
Set<ClaudeCodeHook> hooksWiredIn(String text) => _wiredIn(_settingsOf(text));

Set<ClaudeCodeHook> _wiredIn(Map<String, Object?> settings) {
  final hooks = settings['hooks'];
  if (hooks is! Map<String, Object?>) return const {};
  return {
    for (final hook in ClaudeCodeHook.values)
      if (hooks[hook.event] case final List<Object?> groups)
        if (hook._isWiredBy(groups)) hook,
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
    settings = _settingsOrNone(text);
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
  final refusal = _addGroupsOf(missing, expected);
  if (refusal != null) return refusal;
  if (text == null || settings.isEmpty) {
    // Nothing is there to keep: no file, an empty one, or an empty object.
    return HooksWired(
      '${const JsonEncoder.withIndent('  ').convert(expected)}\n',
      added: missing,
    );
  }
  return _writtenInto(text, missing, expected);
}

/// The settings that [text] holds, the text of a settings file: none for a
/// project that has no such file, and for a file that holds nothing.
///
/// Throws an [UnreadableSettings] when [text] is no JSON object.
Map<String, Object?> _settingsOrNone(String? text) =>
    text == null || text.trim().isEmpty ? {} : _settingsOf(text);

/// Adds the group of each of [missing] to [settings] as the last group of
/// its event. Returns `null`, or why the settings are refused: their
/// `hooks` are not in the form Claude Code reads.
HookWiringRefused? _addGroupsOf(
  List<ClaudeCodeHook> missing,
  Map<String, Object?> settings,
) {
  for (final hook in missing) {
    final hooks = settings.putIfAbsent('hooks', () => <String, Object?>{});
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
  return null;
}

/// [text], the text of a settings file, with the group of each of
/// [missing] written into it, once it is read again and holds [expected].
/// A text that does not is refused.
HookWiring _writtenInto(
  String text,
  List<ClaudeCodeHook> missing,
  Map<String, Object?> expected,
) {
  var edited = text;
  for (final hook in missing) {
    edited = JsonText(edited).withHookGroup(hook.event, hook._group);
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
