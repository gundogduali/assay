/// The agent adapter of Codex after a tool ran: the touches of files it
/// reads from the hook input of its edit tool `apply_patch`, in memory, and
/// what the hook after an edit records of them in the session ledger of a
/// project. The inputs are faked from Codex's hook schemas at the tag the
/// fakes follow.
library;

import 'dart:convert';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/codex_protocol.dart';
import '../support/fake_gate.dart';
import '../support/fake_marker.dart';
import '../support/files.dart';

const _adapter = CodexAdapter();

/// [lines] as a patch, between the lines that begin and end it.
String _patch(List<String> lines) =>
    ['*** Begin Patch', ...lines, '*** End Patch', ''].join('\n');

/// What [value], touches of files, a touch or what was done to a file,
/// says, field by field: the plugin's forms compare by identity, the tests
/// by content.
String _described(Object? value) => switch (value) {
  List<Object?>() => '[${value.map(_described).join(', ')}]',
  FileTouch(:final session, :final file, :final change) =>
    'FileTouch($session, $file, ${_described(change)})',
  PatchApplied(:final replacements) =>
    'PatchApplied(${_described(replacements)})',
  TextReplaced(:final before, :final after) =>
    'TextReplaced(${jsonEncode(before)}, ${jsonEncode(after)})',
  FileWritten(:final existedBefore) => 'FileWritten($existedBefore)',
  _ => '$value',
};

/// The touch of [file] in the session of the inputs that did [change].
FileTouch _touch(String file, FileChange change) =>
    FileTouch(session: codexSession, file: file, change: change);

/// A file with an older suppression, as it was before the session.
const _kept = '''
import 'dart:io';

int a(int? value) {
  // The value is checked by the caller.
  // ignore: assay/avoid_non_null_assertion
  return value!;
}

int b() => 1;
''';

/// [_kept] after the two chunks of [_keptPatch].
const _keptPatched = '''
import 'dart:io';
import 'dart:math';

int a(int? value) {
  // The value is checked by the caller.
  // ignore: assay/avoid_non_null_assertion
  return value!;
}

int b() => 2;
''';

/// The update of [_kept] in two chunks, the second after a line it names.
const _keptPatch = [
  '*** Update File: lib/kept.dart',
  " import 'dart:io';",
  "+import 'dart:math';",
  '@@ int a(int? value) {',
  '-int b() => 1;',
  '+int b() => 2;',
];

void main() {
  group("what Codex's hook input after `apply_patch` says of the touches, "
      'as of $codexTag', () {
    test('one for each file of the patch, in its order: a new file for an '
        'addition, the replacements of an update, a removal at the old path '
        'and the replacements of the update at the new one for a move, and a '
        'removal for a deletion', () {
      final touches = _adapter.readFileTouches(
        codexPatchInput(
          _patch([
            '*** Add File: lib/new.dart',
            '+int n = 1;',
            ..._keptPatch,
            '*** Update File: lib/old_name.dart',
            '*** Move to: lib/new_name.dart',
            '@@',
            '-int m = 1;',
            '+int m = 2;',
            '*** Delete File: /work/project/lib/gone.dart',
          ]),
        ),
      );

      expect(
        _described(touches),
        _described([
          _touch('lib/new.dart', const FileWritten(existedBefore: false)),
          _touch(
            'lib/kept.dart',
            PatchApplied(const [
              TextReplaced(
                before: "import 'dart:io';\n",
                after: "import 'dart:io';\nimport 'dart:math';\n",
              ),
              TextReplaced(before: 'int b() => 1;\n', after: 'int b() => 2;\n'),
            ]),
          ),
          _touch('lib/old_name.dart', const FileRemoved()),
          _touch(
            'lib/new_name.dart',
            PatchApplied(const [
              TextReplaced(before: 'int m = 1;\n', after: 'int m = 2;\n'),
            ]),
          ),
          _touch('/work/project/lib/gone.dart', const FileRemoved()),
        ]),
      );
    });

    test('for a move whose chunks only name lines that stay, a removal at '
        'the old path and a patch that replaced nothing at the new one: the '
        'file only moved', () {
      final touches = _adapter.readFileTouches(
        codexPatchInput(
          _patch([
            '*** Update File: lib/old_name.dart',
            '*** Move to: lib/new_name.dart',
            '@@',
            ' int m = 1;',
          ]),
        ),
      );

      expect(
        _described(touches),
        _described([
          _touch('lib/old_name.dart', const FileRemoved()),
          _touch('lib/new_name.dart', PatchApplied(const [])),
        ]),
      );
    });

    test('one touch for a file the patch updates twice, by the chunks of '
        'both in their order, where it is patched in place; a chunk that '
        'only names lines that stay replaces nothing', () {
      final touches = _adapter.readFileTouches(
        codexPatchInput(
          _patch([
            '*** Update File: lib/a.dart',
            '-int a = 1;',
            '+int a = 2;',
            '*** Update File: lib/b.dart',
            ' int b = 1;',
            '*** Update File: lib/a.dart',
            '@@',
            ' int c = 1;',
            '*** Update File: lib/a.dart',
            '-int d = 1;',
            '+int d = 2;',
          ]),
        ),
      );

      expect(
        _described(touches),
        _described([
          _touch(
            'lib/a.dart',
            PatchApplied(const [
              TextReplaced(before: 'int a = 1;\n', after: 'int a = 2;\n'),
              TextReplaced(before: 'int d = 1;\n', after: 'int d = 2;\n'),
            ]),
          ),
          _touch('lib/b.dart', PatchApplied(const [])),
        ]),
      );
    });

    test('none for a patch that names its own environment: the hook cannot '
        'tell which directory it holds', () {
      expect(
        _adapter.readFileTouches(
          codexPatchInput(
            _patch([
              '*** Environment ID: remote',
              '*** Add File: lib/new.dart',
              '+int n = 1;',
            ]),
          ),
        ),
        isEmpty,
      );
    });

    test('none for a tool that is not `apply_patch`, whatever its input', () {
      for (final (tool, toolInput) in [
        ('Bash', {'command': 'dart format lib/a.dart'}),
        ('mcp__files__write', {'path': 'lib/a.dart', 'text': 'int a;'}),
        ('Edit', 'lib/a.dart'),
        ('a_tool_of_a_later_version', null),
      ]) {
        expect(
          _adapter.readFileTouches(codexAfterToolInput(tool, toolInput)),
          isEmpty,
          reason: 'the tool `$tool`',
        );
      }
    });

    test('is read without the fields it does not need, with no transcript, '
        'and with a field it does not know', () {
      final patch = _patch(['*** Delete File: lib/gone.dart']);
      final least = jsonEncode({
        'session_id': codexSession,
        'hook_event_name': 'PostToolUse',
        'tool_name': 'apply_patch',
        'tool_input': {'command': patch},
      });
      final more = codexPatchInput(
        patch,
        more: {'transcript_path': null, 'agent_id': 'agent-1', 'later': true},
      );

      for (final input in [least, more]) {
        expect(
          _described(_adapter.readFileTouches(input)),
          _described([_touch('lib/gone.dart', const FileRemoved())]),
        );
      }
    });

    test('cannot be read from an input that is not the one of the hook '
        'after `apply_patch` applied a patch', () {
      final patch = _patch(['*** Delete File: lib/gone.dart']);
      final malformed = {
        'no text at all': ('', startsWith('The hook input is not JSON')),
        'no JSON object': (
          '["apply_patch"]',
          'The hook input is not a JSON '
              'object',
        ),
        'no session': (
          codexPatchInput(patch, more: {'session_id': null}),
          'The hook input has no `session_id`',
        ),
        'an empty session': (
          codexPatchInput(patch, more: {'session_id': ''}),
          'The hook input names an empty `session_id`',
        ),
        'no tool': (
          codexPatchInput(patch, more: {'tool_name': 7}),
          'The hook input has a `tool_name` that is not a text',
        ),
        'no input of the tool': (
          codexPatchInput(patch, more: {'tool_input': patch}),
          'The hook input has no `tool_input` that is a JSON object',
        ),
        'no patch': (
          codexAfterToolInput('apply_patch', {'patch': patch}),
          'The `tool_input` of `apply_patch` has no `command`',
        ),
        'a patch that is no text': (
          codexAfterToolInput('apply_patch', {'command': 1}),
          'The `tool_input` of `apply_patch` has a `command` that is not a '
              'text',
        ),
        'a text that is no patch': (
          codexPatchInput('delete lib/gone.dart'),
          'The patch does not begin with `*** Begin Patch`',
        ),
        // Before the tool ran the file does not hold the edit yet.
        'another event': (
          codexPatchInput(patch, more: {'hook_event_name': 'PreToolUse'}),
          'The hook input is the one of the event `PreToolUse`, and not of '
              '`PostToolUse`',
        ),
      };

      for (final MapEntry(key: what, value: (input, message))
          in malformed.entries) {
        expect(
          () => _adapter.readFileTouches(input),
          throwsA(
            isA<FormatException>().having((e) => e.message, 'message', message),
          ),
          reason: what,
        );
      }
    });
  });

  group('the hook after an edit of Codex records in the session ledger', () {
    /// The hooks of the project at [root] for Codex, with assay found and
    /// usable, after the session of the inputs started.
    Future<AgentHooks> startedHooks(String root) async {
      final hooks = AgentHooks(
        projectRoot: root,
        adapter: _adapter,
        assay: AssayMeans(
          find: (_) => FoundAssay(['assay'], foundBy: 'PATH'),
          check: (command) async => UsableAssay(command, version: '0.1.0-dev'),
          marker: (_) => FakeMarker(),
          gate: (_) => FakeGate(const AssayNotStarted('not run')),
        ),
      );
      await hooks.sessionStart(codexSessionStartInput('startup'));
      return hooks;
    }

    /// What the session ledger of the project at [root] holds, by path.
    Map<String, LedgerBefore> ledgerOf(String root) => {
      for (final file in SessionLedger.of(
        SessionStore(root).read(codexSession),
      ).files)
        file.path: file.before,
    };

    test('what each file of one patch was before it: a new file, the text '
        'of a file updated in two chunks, a file moved away and, at the path '
        'it was moved to, the text it held at the old one, and a file '
        'deleted', () async {
      final root = temporaryDirectory();
      final hooks = await startedHooks(root);
      // The project as the patch left it.
      writeFile(root, 'lib/new.dart', 'int n = 1;\n');
      writeFile(root, 'lib/kept.dart', _keptPatched);
      writeFile(root, 'lib/new_name.dart', 'int m = 2;\n');

      await hooks.afterEdit(
        codexPatchInput(
          _patch([
            '*** Add File: lib/new.dart',
            '+int n = 1;',
            ..._keptPatch,
            '*** Update File: lib/old_name.dart',
            '*** Move to: lib/new_name.dart',
            '@@',
            '-int m = 1;',
            '+int m = 2;',
            '*** Delete File: ${pathIn(root, 'lib/gone.dart')}',
          ]),
        ),
      );

      final ledger = ledgerOf(root);
      expect(
        ledger.keys,
        unorderedEquals([
          'lib/new.dart',
          'lib/kept.dart',
          'lib/old_name.dart',
          'lib/new_name.dart',
          'lib/gone.dart',
        ]),
      );
      expect(ledger['lib/new.dart'], isA<NoBeforeState>());
      expect(
        ledger['lib/kept.dart'],
        isA<BeforeText>().having((it) => it.text, 'text', _kept),
      );
      expect(ledger['lib/old_name.dart'], isA<UnknownBeforeState>());
      expect(
        ledger['lib/new_name.dart'],
        isA<BeforeText>().having((it) => it.text, 'text', 'int m = 1;\n'),
      );
      expect(ledger['lib/gone.dart'], isA<UnknownBeforeState>());
      expect(
        HookLog(root).failuresOf(HookLog.afterEdit, since: DateTime.utc(2000)),
        0,
      );
    });

    test('for a file moved with an older suppression, the text with the '
        'suppression, so that it is not new where it now stands; for a file '
        'that only moved, its text as it stands', () async {
      final root = temporaryDirectory();
      final hooks = await startedHooks(root);
      writeFile(root, 'lib/renamed.dart', _keptPatched);
      writeFile(root, 'lib/same.dart', 'int s = 1;\n');

      await hooks.afterEdit(
        codexPatchInput(
          _patch([
            _keptPatch.first,
            '*** Move to: lib/renamed.dart',
            ..._keptPatch.skip(1),
            '*** Update File: lib/kept_name.dart',
            '*** Move to: lib/same.dart',
            '@@',
            ' int s = 1;',
          ]),
        ),
      );

      final ledger = ledgerOf(root);
      expect(
        ledger['lib/renamed.dart'],
        isA<BeforeText>().having((it) => it.text, 'text', _kept),
      );
      expect(
        ledger['lib/same.dart'],
        isA<BeforeText>().having((it) => it.text, 'text', 'int s = 1;\n'),
      );
      expect(ledger['lib/kept.dart'], isA<UnknownBeforeState>());
      expect(ledger['lib/kept_name.dart'], isA<UnknownBeforeState>());
    });

    test('for a file moved whose patched lines do not stand once where it '
        'now stands, a before-state that is not known', () async {
      final root = temporaryDirectory();
      final hooks = await startedHooks(root);
      writeFile(root, 'lib/renamed.dart', 'int m = 2;\nint m = 2;\n');

      await hooks.afterEdit(
        codexPatchInput(
          _patch([
            '*** Update File: lib/moved.dart',
            '*** Move to: lib/renamed.dart',
            '@@',
            '-int m = 1;',
            '+int m = 2;',
          ]),
        ),
      );

      expect(ledgerOf(root)['lib/renamed.dart'], isA<UnknownBeforeState>());
    });

    test('nothing for a text that is no patch, and logs it as a failure of '
        'the hook', () async {
      final root = temporaryDirectory();
      final hooks = await startedHooks(root);

      await hooks.afterEdit(codexPatchInput('*** Begin Patch\nlib/a.dart'));

      expect(ledgerOf(root), isEmpty);
      expect(
        HookLog(root).failuresOf(HookLog.afterEdit, since: DateTime.utc(2000)),
        1,
      );
    });
  });
}
