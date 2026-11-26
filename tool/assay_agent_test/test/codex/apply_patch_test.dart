/// The reader of the patches of Codex's edit tool `apply_patch`, in memory:
/// a patch text in, its hunks out, by the grammar of the patch as Codex
/// reads it at the tag the fakes of Codex follow.
library;

import 'dart:convert';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

/// What [value], hunks of a patch, a hunk or a chunk, says, field by
/// field: the plugin's forms compare by identity, the tests by content.
String _described(Object? value) => switch (value) {
  List<Object?>() => '[${value.map(_described).join(', ')}]',
  AddFileHunk(:final path) => 'add($path)',
  DeleteFileHunk(:final path) => 'delete($path)',
  UpdateFileHunk(:final path, :final movedTo, :final chunks) =>
    'update($path, to: $movedTo, ${_described(chunks)})',
  TextReplaced(:final before, :final after) =>
    '${jsonEncode(before)} -> ${jsonEncode(after)}',
  _ => '$value',
};

/// The hunks of the patch [text], described.
String _hunksOf(String text) => _described(Patch.read(text).hunks);

/// [lines] as a patch: each line ending with a line feed.
String _patch(List<String> lines) => '${lines.join('\n')}\n';

void main() {
  group('a patch of `apply_patch` is read into its hunks:', () {
    test('an addition, a removal and an update that moves the file, in '
        'the order the patch names them', () {
      final text = _patch([
        '*** Begin Patch',
        '*** Add File: path/add.dart',
        '+int a = 1;',
        '+int b = 2;',
        '*** Delete File: path/delete.dart',
        '*** Update File: path/update.dart',
        '*** Move to: path/update2.dart',
        '@@ void f() {',
        '-  return;',
        '+  print(1);',
        '*** End Patch',
      ]);

      expect(
        _hunksOf(text),
        _described([
          const AddFileHunk('path/add.dart'),
          const DeleteFileHunk('path/delete.dart'),
          UpdateFileHunk(
            'path/update.dart',
            movedTo: 'path/update2.dart',
            chunks: const [
              TextReplaced(before: '  return;\n', after: '  print(1);\n'),
            ],
          ),
        ]),
      );
      expect(Patch.read(text).environment, isNull);
    });

    test('an update of several chunks, each the lines that stay and go '
        'against the lines that stay and come, and a first chunk with no '
        '`@@` line', () {
      final text = _patch([
        '*** Begin Patch',
        '*** Update File: lib/a.dart',
        ' import "b.dart";',
        '+import "c.dart";',
        '@@',
        ' int a() {',
        '-  return 1;',
        '+  return 2;',
        ' }',
        '@@ int z() {',
        '-  return 25;',
        '*** End Patch',
      ]);

      expect(
        _hunksOf(text),
        _described([
          UpdateFileHunk(
            'lib/a.dart',
            chunks: const [
              TextReplaced(
                before: 'import "b.dart";\n',
                after: 'import "b.dart";\nimport "c.dart";\n',
              ),
              TextReplaced(
                before: 'int a() {\n  return 1;\n}\n',
                after: 'int a() {\n  return 2;\n}\n',
              ),
              TextReplaced(before: '  return 25;\n', after: ''),
            ],
          ),
        ]),
      );
    });

    test('an empty line in a chunk as an empty line that stays, and a '
        'line of white space as a line that stays and holds the rest', () {
      final text = _patch([
        '*** Begin Patch',
        '*** Update File: lib/a.dart',
        '@@',
        ' int a = 1;',
        '',
        '-int b = 2;',
        '   ',
        '+int c = 3;',
        '*** End Patch',
      ]);

      expect(
        _hunksOf(text),
        _described([
          UpdateFileHunk(
            'lib/a.dart',
            chunks: const [
              TextReplaced(
                before: 'int a = 1;\n\nint b = 2;\n  \n',
                after: 'int a = 1;\n\n  \nint c = 3;\n',
              ),
            ],
          ),
        ]),
      );
    });

    test('a chunk at the end of the file, with empty lines after the mark '
        'and another chunk after them', () {
      final text = _patch([
        '*** Begin Patch',
        '*** Update File: lib/a.dart',
        '@@',
        '+int last = 1;',
        '*** End of File',
        '',
        '@@ int a = 1;',
        '-int b = 2;',
        '+int b = 3;',
        '*** End of File',
        '*** End Patch',
      ]);

      expect(
        _hunksOf(text),
        _described([
          UpdateFileHunk(
            'lib/a.dart',
            chunks: const [
              TextReplaced(before: '', after: 'int last = 1;\n'),
              TextReplaced(before: 'int b = 2;\n', after: 'int b = 3;\n'),
            ],
          ),
        ]),
      );
    });

    test('with white space around the text and around the markers, '
        'carriage returns at the ends of the lines, and empty lines after '
        'the end', () {
      final text = [
        '\n  *** Begin Patch  ',
        '  *** Add File: lib/new.dart  ',
        '+int n = 1;',
        '*** Update File: lib/a.dart   ',
        '@@   ',
        '-int a = 1;',
        '+int a = 2;',
        '*** Delete File: lib/old.dart',
        '*** End Patch',
        '',
        '   *** End Patch  \n\n',
      ].join('\r\n');

      expect(
        _hunksOf(text),
        _described([
          const AddFileHunk('lib/new.dart'),
          UpdateFileHunk(
            'lib/a.dart',
            chunks: const [
              TextReplaced(before: 'int a = 1;\n', after: 'int a = 2;\n'),
            ],
          ),
          const DeleteFileHunk('lib/old.dart'),
        ]),
      );
    });

    test('wrapped in a here-document, which Codex unwraps', () {
      for (final opening in ['<<EOF', "<<'EOF'", '<<"EOF"']) {
        final text = _patch([
          opening,
          '*** Begin Patch',
          '*** Delete File: lib/old.dart',
          '*** End Patch',
          'EOF',
        ]);

        expect(
          _hunksOf(text),
          _described([const DeleteFileHunk('lib/old.dart')]),
          reason: opening,
        );
      }
    });

    test('with absolute paths, as the patch names them', () {
      final text = _patch([
        '*** Begin Patch',
        '*** Add File: /work/project/lib/new.dart',
        '+int n = 1;',
        '*** Delete File: /work/project/lib/old.dart',
        '*** End Patch',
      ]);

      expect(
        _hunksOf(text),
        _described([
          const AddFileHunk('/work/project/lib/new.dart'),
          const DeleteFileHunk('/work/project/lib/old.dart'),
        ]),
      );
    });

    test('with the environment the patch names its files in', () {
      final patch = Patch.read(
        _patch([
          '*** Begin Patch',
          '*** Environment ID:  remote  ',
          '*** Add File: hello.txt',
          '+hello',
          '*** End Patch',
        ]),
      );

      expect(patch.environment, 'remote');
      expect(
        _described(patch.hunks),
        _described([const AddFileHunk('hello.txt')]),
      );
    });

    test('with no hunk at all', () {
      expect(_hunksOf('*** Begin Patch\n*** End Patch'), '[]');
    });

    test('with an added file of no line', () {
      expect(
        _hunksOf(
          _patch([
            '*** Begin Patch',
            '*** Add File: lib/empty.dart',
            '*** End Patch',
          ]),
        ),
        _described([const AddFileHunk('lib/empty.dart')]),
      );
    });
  });
}
