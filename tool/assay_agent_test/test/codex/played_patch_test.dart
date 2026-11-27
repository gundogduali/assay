/// The patches that the sessions of Codex of the end-to-end tests play,
/// held to the plugin itself in memory: the text of each is a patch the
/// agent adapter of Codex reads into the touches the patch made, and a
/// patch applied to a project and told to the hook after an edit leaves in
/// the session ledger what each file was before it.
library;

import 'dart:convert';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/agent_dialect.dart';
import '../support/codex_patch.dart';
import '../support/codex_protocol.dart';
import '../support/fake_gate.dart';
import '../support/fake_marker.dart';
import '../support/files.dart';

const _adapter = CodexAdapter();

/// A file with an older suppression, and two functions.
const _updated =
    '// The caller has checked the text.\n'
    '// ignore: assay/avoid_non_null_assertion\n'
    'int lengthOf(String? text) => text!.length;\n'
    '\n'
    'int sum(int a, int b) => a + b;\n';

/// A patch of each kind of hunk, the update of [_updated] in two chunks.
final _patch = CodexPatch([
  AddedFile('lib/added.dart', 'int difference(int a, int b) => a - b;\n'),
  UpdatedFile('lib/updated.dart', [
    PatchChunk.replacing(
      _updated,
      replace: 'The caller has checked',
      by: 'Every caller checks',
    ),
    PatchChunk.replacing(_updated, replace: 'sum', by: 'total'),
  ]),
  UpdatedFile('lib/moved.dart', [
    PatchChunk('int one() => 1;\n', 'int first() => 1;\n'),
  ], movedTo: 'lib/renamed.dart'),
  const DeletedFile('lib/deleted.dart'),
]);

/// What [value], touches of files or what was done to a file, says, field
/// by field.
String _described(Object? value) => switch (value) {
  List<Object?>() => '[${value.map(_described).join(', ')}]',
  FileTouch(:final file, :final change) => '$file: ${_described(change)}',
  PatchApplied(:final replacements) =>
    'PatchApplied(${_described(replacements)})',
  TextReplaced(:final before, :final after) =>
    '${jsonEncode(before)} -> ${jsonEncode(after)}',
  FileWritten(:final existedBefore) => 'FileWritten($existedBefore)',
  _ => '$value',
};

void main() {
  test('the text of a played patch is a patch of $codexTag, which the agent '
      'adapter of Codex reads into one touch for each file, each chunk with '
      'the lines before and after it that stay', () {
    expect(
      _patch.text,
      '*** Begin Patch\n'
      '*** Add File: lib/added.dart\n'
      '+int difference(int a, int b) => a - b;\n'
      '*** Update File: lib/updated.dart\n'
      '@@\n'
      '-// The caller has checked the text.\n'
      '+// Every caller checks the text.\n'
      ' // ignore: assay/avoid_non_null_assertion\n'
      '@@\n'
      ' \n'
      '-int sum(int a, int b) => a + b;\n'
      '+int total(int a, int b) => a + b;\n'
      '*** Update File: lib/moved.dart\n'
      '*** Move to: lib/renamed.dart\n'
      '@@\n'
      '-int one() => 1;\n'
      '+int first() => 1;\n'
      '*** Delete File: lib/deleted.dart\n'
      '*** End Patch',
    );
    expect(
      _described(_adapter.readFileTouches(codexPatchInput(_patch.text))),
      _described([
        const FileTouch(
          session: codexSession,
          file: 'lib/added.dart',
          change: FileWritten(existedBefore: false),
        ),
        FileTouch(
          session: codexSession,
          file: 'lib/updated.dart',
          change: PatchApplied(const [
            TextReplaced(
              before:
                  '// The caller has checked the text.\n'
                  '// ignore: assay/avoid_non_null_assertion\n',
              after:
                  '// Every caller checks the text.\n'
                  '// ignore: assay/avoid_non_null_assertion\n',
            ),
            TextReplaced(
              before: '\nint sum(int a, int b) => a + b;\n',
              after: '\nint total(int a, int b) => a + b;\n',
            ),
          ]),
        ),
        const FileTouch(
          session: codexSession,
          file: 'lib/moved.dart',
          change: FileRemoved(),
        ),
        FileTouch(
          session: codexSession,
          file: 'lib/renamed.dart',
          change: PatchApplied(const [
            TextReplaced(
              before: 'int one() => 1;\n',
              after: 'int first() => 1;\n',
            ),
          ]),
        ),
        const FileTouch(
          session: codexSession,
          file: 'lib/deleted.dart',
          change: FileRemoved(),
        ),
      ]),
    );
  });

  test('a played patch applied to a project and told to the hook after an '
      'edit as Codex tells it leaves in the session ledger what each file was '
      'before it: the text of the updated file as it was, and the text of the '
      'moved file as it was at its old path', () async {
    final root = temporaryDirectory();
    writeFile(root, 'lib/updated.dart', _updated);
    writeFile(root, 'lib/moved.dart', 'int one() => 1;\n');
    writeFile(root, 'lib/deleted.dart', 'int gone() => 0;\n');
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
    const at = (session: codexSession, workingDirectory: '/work/project');
    await hooks.sessionStart(
      const CodexDialect().sessionStartInput(at, 'startup'),
    );

    _patch.applyIn(root);
    await hooks.afterEdit(
      const CodexDialect().afterEditInput(at, PlayedPatch(_patch)),
    );

    expect(filesBelow(pathIn(root, 'lib')), [
      'added.dart',
      'renamed.dart',
      'updated.dart',
    ]);
    expect(
      ledgerChanges(SessionLedger.of(SessionStore(root).read(codexSession))),
      {
        'changed': [
          {
            'path': 'lib/added.dart',
            'before': {'absent': true},
          },
          {
            'path': 'lib/deleted.dart',
            'before': {'unknown': true},
          },
          {
            'path': 'lib/moved.dart',
            'before': {'unknown': true},
          },
          {
            'path': 'lib/renamed.dart',
            'before': {'text': 'int one() => 1;\n'},
          },
          {
            'path': 'lib/updated.dart',
            'before': {'text': _updated},
          },
        ],
      },
    );
  });

  test('an edit of a session of Codex is one patch: a file written where '
      'there was none is added, one written over is updated whole, and a '
      'replacement updates the lines it stands in', () {
    const at = (session: codexSession, workingDirectory: '/work/project');
    String patchOf(PlayedEdit edit) =>
        switch (jsonDecode(const CodexDialect().afterEditInput(at, edit))) {
          {'tool_input': {'command': final String patch}} => patch,
          final other => fail('No patch: $other'),
        };

    expect(
      patchOf(
        const PlayedWrite(
          path: '/work/project/lib/a.dart',
          relative: 'lib/a.dart',
          before: null,
          content: 'int a = 1;\n',
        ),
      ),
      '*** Begin Patch\n*** Add File: lib/a.dart\n+int a = 1;\n*** End Patch',
    );
    expect(
      patchOf(
        const PlayedWrite(
          path: '/work/project/lib/a.dart',
          relative: 'lib/a.dart',
          before: 'int a = 1;\nint b = 1;\n',
          content: 'int a = 2;\nint b = 1;\n',
        ),
      ),
      '*** Begin Patch\n*** Update File: lib/a.dart\n@@\n-int a = 1;\n'
      '+int a = 2;\n int b = 1;\n*** End Patch',
    );
    expect(
      patchOf(
        const PlayedReplacement(
          path: '/work/project/lib/a.dart',
          relative: 'lib/a.dart',
          before: 'int a = 1;\nint b = 1;\nint c = 1;\nint d = 1;\n',
          replace: 'int b = 1;\n',
          by: '',
        ),
      ),
      '*** Begin Patch\n*** Update File: lib/a.dart\n@@\n int a = 1;\n'
      '-int b = 1;\n int c = 1;\n*** End Patch',
    );
  });
}
