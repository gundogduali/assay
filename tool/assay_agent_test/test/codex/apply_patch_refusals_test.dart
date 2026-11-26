/// The reader of the patches of Codex's edit tool `apply_patch`, in memory:
/// the texts it refuses, as Codex refuses them at the tag the fakes of
/// Codex follow, each with the message that the hook after an edit logs.
library;

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

/// [lines] as a patch: each line ending with a line feed.
String _patch(List<String> lines) => '${lines.join('\n')}\n';

/// Matches the [FormatException] of a text that is no patch, whose message
/// [message] matches.
Matcher _refused(Object message) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', message),
);

void main() {
  group('a text that is not a patch is refused:', () {
    test('one that does not begin with `*** Begin Patch`', () {
      for (final text in [
        '',
        'apply this',
        '*** Add File: a.dart\n+int a = 1;\n*** End Patch',
        // The here-document must open and close with its markers.
        '<<"EOF\'\n*** Begin Patch\n*** Delete File: a.dart\n*** End Patch\nEOF',
      ]) {
        expect(
          () => Patch.read(text),
          _refused('The patch does not begin with `*** Begin Patch`'),
          reason: text,
        );
      }
    });

    test('one that does not end with `*** End Patch`', () {
      for (final text in [
        '*** Begin Patch',
        '*** Begin Patch\n*** Delete File: a.dart',
        '<<EOF\n*** Begin Patch\n*** Delete File: a.dart\nEOF',
      ]) {
        expect(
          () => Patch.read(text),
          _refused('The patch does not end with `*** End Patch`'),
          reason: text,
        );
      }
    });

    test('one with a line that is no header of a hunk where one is due', () {
      for (final (lines, message) in [
        (['', '*** Delete File: a.dart'], 'Line 2 of the patch, ``, is not'),
        (['*** Delete File: a.dart', 'x'], 'Line 3 of the patch, `x`, is not'),
        (['*** Add File: a.dart', 'int a;'], 'Line 3 of the patch, `int a;`'),
        (['*** Add File: a.dart', ''], 'Line 3 of the patch, ``, is not'),
        (['*** Update: a.dart'], 'Line 2 of the patch, `*** Update: a.dart`'),
      ]) {
        expect(
          () => Patch.read(
            _patch(['*** Begin Patch', ...lines, '*** End Patch']),
          ),
          _refused(startsWith(message)),
          reason: '$lines',
        );
      }
    });

    test('one whose update has no line, or ends with a chunk of none', () {
      for (final lines in [
        ['*** Update File: a.dart'],
        ['*** Update File: a.dart', '*** Move to: b.dart'],
        ['*** Update File: a.dart', '@@'],
        ['*** Update File: a.dart', '-int a;', '@@ int b;'],
        ['*** Update File: a.dart', '*** End of File'],
      ]) {
        expect(
          () => Patch.read(
            _patch([
              '*** Begin Patch',
              ...lines,
              '*** Delete File: b.dart',
              '*** End Patch',
            ]),
          ),
          _refused(
            'The update of `a.dart` at line 2 of the patch ends with no line '
            'in a chunk',
          ),
          reason: '$lines',
        );
      }
    });

    test('one whose update holds a line that is none of a chunk', () {
      for (final (lines, message) in [
        (['@@', '@@'], 'Line 4 of the patch, `@@`, begins a chunk after'),
        (['@@', '*** End of File'], 'Line 4 of the patch, `*** End of File`'),
        (['@@', 'int a;'], 'Line 4 of the patch, `int a;`, begins with none'),
        (['-int a;', '*** Move to: b.dart'], 'Line 4 of the patch, `***'),
        (['-int a;', '*** End of File', ' int b;'], 'Line 5 of the patch'),
      ]) {
        expect(
          () => Patch.read(
            _patch([
              '*** Begin Patch',
              '*** Update File: a.dart',
              ...lines,
              '*** End Patch',
            ]),
          ),
          _refused(startsWith(message)),
          reason: '$lines',
        );
      }
    });

    test('one with lines after its end', () {
      expect(
        () => Patch.read(
          _patch([
            '*** Begin Patch',
            '*** End Patch',
            '*** Delete File: a.dart',
            '*** End Patch',
          ]),
        ),
        _refused(
          'Line 3 of the patch, `*** Delete File: a.dart`, stands after '
          '`*** End Patch`',
        ),
      );
    });

    test('one that names an empty environment, two, or one after a '
        'hunk', () {
      String patchWith(List<String> lines) =>
          _patch(['*** Begin Patch', ...lines, '*** End Patch']);

      expect(
        () => Patch.read(patchWith(['*** Environment ID:   '])),
        _refused('The patch names an empty environment'),
      );
      expect(
        () => Patch.read(
          patchWith(['*** Environment ID: a', '*** Environment ID: b']),
        ),
        _refused('The patch names its environment twice'),
      );
      expect(
        () => Patch.read(
          patchWith(['*** Delete File: a.dart', '*** Environment ID: a']),
        ),
        _refused(startsWith('Line 3 of the patch')),
      );
    });
  });
}
