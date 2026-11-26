/// What the session ledger holds of a file before a patch was applied to
/// it, or before it was removed: a patch replaces texts in several places
/// of a file at once, and its replacements are undone from the last to the
/// first to recover the earlier text of a Dart file.
library;

import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/fake_marker.dart';
import '../support/files.dart';

const _session = 'session-1';

/// A file with one suppression, as it was before the session.
const _before = '''
int a(int? value) {
  // The value is checked by the caller.
  // ignore: assay/avoid_non_null_assertion
  return value!;
}

int b() => 1;
''';

/// The two replacements of a patch of [_before], in the order of their
/// places in the file: the first adds a suppression, the second changes a
/// value.
final _patch = PatchApplied(const [
  TextReplaced(
    before: 'int a(int? value) {\n',
    after:
        '// ignore: assay/avoid_dynamic\ndynamic d;\n\nint a(int? value) {\n',
  ),
  TextReplaced(before: 'int b() => 1;\n', after: 'int b() => 2;\n'),
]);

/// [_before] with [_patch] applied.
const _patched = '''
// ignore: assay/avoid_dynamic
dynamic d;

int a(int? value) {
  // The value is checked by the caller.
  // ignore: assay/avoid_non_null_assertion
  return value!;
}

int b() => 2;
''';

/// Records in the session ledger of the project at [root] that the agent
/// did [change] to the file at [path], relative to [root], as the hook
/// after an edit does: the file already holds the change; and returns
/// what the ledger holds of the file.
Future<TouchedFile?> _recorded(
  String root,
  String path,
  FileChange change,
) async {
  await recordFileTouch(
    projectRoot: root,
    touch: FileTouch(session: _session, file: path, change: change),
    means: ObservationMeans(
      marker: FakeMarker(),
      now: () => DateTime.utc(2026, 11, 27),
    ),
  );
  return SessionLedger.of(SessionStore(root).read(_session))[path];
}

void main() {
  group('the session ledger, of a Dart file a patch was applied to,', () {
    test('holds the text it held before, the replacements undone from the '
        'last to the first', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', _patched);

      final file = await _recorded(root, 'lib/a.dart', _patch);

      expect(file?.existedBefore, isTrue);
      expect(
        file?.before,
        isA<BeforeText>().having((it) => it.text, 'text', _before),
      );
    });

    test('undoes the last first, so that a text the last put in, which '
        'holds the text an earlier one put in, does not hide where the '
        'earlier one stands', () async {
      final root = temporaryDirectory();
      writeFile(
        root,
        'lib/a.dart',
        'int a = 0;\nvoid f() {\n  int a = 0;\n}\n',
      );

      final file = await _recorded(
        root,
        'lib/a.dart',
        PatchApplied(const [
          TextReplaced(before: 'int a = 1;\n', after: 'int a = 0;\n'),
          TextReplaced(
            before: 'void f() {}\n',
            after: 'void f() {\n  int a = 0;\n}\n',
          ),
        ]),
      );

      expect(
        file?.before,
        isA<BeforeText>().having(
          (it) => it.text,
          'text',
          'int a = 1;\nvoid f() {}\n',
        ),
      );
    });

    test('says before-state unknown where a replacement cannot be undone: '
        'what it put in stands twice, stands nowhere, or is nothing', () async {
      final root = temporaryDirectory();
      const twice = 'int a = 2;\nint b = 2;\nint a = 2;\n';
      writeFile(root, 'lib/twice.dart', twice);
      writeFile(root, 'lib/nowhere.dart', 'int a = 2;\nint b = 3;\n');
      writeFile(root, 'lib/nothing.dart', 'int a = 2;\n');
      const first = TextReplaced(before: 'int b = 1;\n', after: 'int b = 2;\n');
      const second = TextReplaced(
        before: 'int a = 1;\n',
        after: 'int a = 2;\n',
      );

      final ledger = [
        await _recorded(root, 'lib/twice.dart', PatchApplied([first, second])),
        await _recorded(
          root,
          'lib/nowhere.dart',
          PatchApplied([second, first]),
        ),
        await _recorded(
          root,
          'lib/nothing.dart',
          PatchApplied(const [
            TextReplaced(before: 'int a = 1;\n', after: 'int a = 2;\n'),
            TextReplaced(before: '// ignore: unused_element\n', after: ''),
          ]),
        ),
      ];

      for (final file in ledger) {
        expect(file?.existedBefore, isTrue, reason: file?.path);
        expect(file?.before, isA<UnknownBeforeState>(), reason: file?.path);
      }
    });

    test('says before-state unknown where the file cannot be read', () async {
      final root = temporaryDirectory();

      final file = await _recorded(root, 'lib/gone.dart', _patch);

      expect(file?.before, isA<UnknownBeforeState>());
    });
  });

  group('the session ledger, of a file a patch was applied to that is no '
      'Dart source,', () {
    test('keeps nothing of what it held', () async {
      final root = temporaryDirectory();
      writeFile(root, 'pubspec.yaml', 'name: b\n');

      final file = await _recorded(
        root,
        'pubspec.yaml',
        PatchApplied(const [
          TextReplaced(before: 'name: a\n', after: 'name: b\n'),
        ]),
      );

      expect(file?.before, isA<BeforeNotKept>());
    });
  });

  group('the session ledger, of a file that was removed,', () {
    test('holds that it existed and, of a Dart file, that what it held is '
        'not known; of another, that it is not kept', () async {
      final root = temporaryDirectory();

      final dart = await _recorded(root, 'lib/a.dart', const FileRemoved());
      final other = await _recorded(root, 'README.md', const FileRemoved());

      expect(dart?.existedBefore, isTrue);
      expect(dart?.before, isA<UnknownBeforeState>());
      expect(other?.existedBefore, isTrue);
      expect(other?.before, isA<BeforeNotKept>());
    });

    test('keeps what a file created earlier in the session was before, '
        'which is that it did not exist', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/new.dart', 'int n = 1;\n');
      await _recorded(
        root,
        'lib/new.dart',
        const FileWritten(existedBefore: false),
      );
      File(pathIn(root, 'lib/new.dart')).deleteSync();

      final file = await _recorded(root, 'lib/new.dart', const FileRemoved());

      expect(file?.before, isA<NoBeforeState>());
    });
  });
}
