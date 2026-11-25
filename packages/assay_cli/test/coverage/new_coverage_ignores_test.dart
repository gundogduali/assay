/// Which coverage-ignore comments of a changed file are new: the comparison
/// of the file as it is with its before-state, in memory.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/coverage/new_coverage_ignores.dart';
import 'package:test/test.dart';

const _file = 'lib/a.dart';

/// The text of a file of [lines], each ended by a line break.
String _textOf(List<String> lines) => lines.map((line) => '$line\n').join();

/// The new coverage-ignore comments of [_file], which holds [now] and held
/// [before], each as `<kind> <line>:<column>`.
List<String> _newIn(List<String> now, {required List<String> before}) =>
    _newAgainst(now, BeforeText(_textOf(before)));

/// The new coverage-ignore comments of [_file], which holds [now], against
/// the before-state [before], each as `<kind> <line>:<column>`.
List<String> _newAgainst(List<String> now, BeforeState before) => [
  for (final added in newCoverageIgnoresOf(
    file: _file,
    now: _textOf(now),
    before: before,
  ))
    '${added.ignore.kind.name} ${added.ignore.line}:${added.ignore.column}',
];

/// The identities of the comments of [lines], the text of the file [file].
List<CoverageIgnoreIdentity> _identitiesIn(String file, List<String> lines) => [
  for (final (:identity, ignore: _) in identifiedCoverageIgnoresOf(
    file,
    _textOf(lines),
  ))
    identity,
];

void main() {
  group('a coverage-ignore comment in a changed file', () {
    test('is new when the before-state holds none of its kind on the line '
        'it stands on, and not when it was there', () {
      final before = ['int a() => f(); // coverage:ignore-line', 'int b = 1;'];
      final now = [
        'int a() => f(); // coverage:ignore-line',
        'int b() => f(); // coverage:ignore-line',
      ];

      final found = newCoverageIgnoresOf(
        file: _file,
        now: _textOf(now),
        before: BeforeText(_textOf(before)),
      );

      expect(_newIn(now, before: before), ['line 2:17']);
      expect(found.single.file, _file);
      expect(found.single.ignore.kind, CoverageIgnoreKind.line);
    });

    test('is not new when it only moved: lines were added and removed '
        'around it, and none among the lines it takes out', () {
      final before = [
        'int zero = 0;',
        'void log() {',
        '  // coverage:ignore-start',
        '  print(1);',
        '  // coverage:ignore-end',
        '}',
        'int a() => f(); // coverage:ignore-line',
      ];
      final now = [
        'int a()   =>  f(); // coverage:ignore-line',
        'void log() {',
        '  // coverage:ignore-start',
        '  print(1);',
        '  // coverage:ignore-end',
        '  print(2);',
        '}',
      ];

      expect(_newIn(now, before: before), isEmpty);
    });

    test('for the whole file is not new where the change only took lines '
        'out of the file', () {
      final before = ['// coverage:ignore-file', 'int a = 1;', 'int b = 2;'];
      final now = ['// coverage:ignore-file', 'int b = 2;'];

      expect(_newIn(now, before: before), isEmpty);
    });

    test('of one line is new when the line it stands on was edited', () {
      final before = ['int a() => f(); // coverage:ignore-line'];
      final now = ['int a() => g(); // coverage:ignore-line'];

      expect(_newIn(now, before: before), ['line 1:17']);
    });

    test('is new when its kind changed', () {
      final before = ['f(); // coverage:ignore-line'];
      final now = ['f(); // coverage:ignore-file'];

      expect(_newIn(now, before: before), ['file 1:6']);
    });

    test('of a region that the change added is new at both ends', () {
      final before = ['void log() {', '  print(1);', '}'];
      final now = [
        'void log() {',
        '  // coverage:ignore-start',
        '  print(1);',
        '  // coverage:ignore-end',
        '}',
      ];

      expect(_newIn(now, before: before), ['start 2:3', 'end 4:3']);
    });

    test('of a region is new at both ends where the change added a line '
        'inside it, so that the region hides no new line unlisted', () {
      final before = [
        'void a() {',
        '  // coverage:ignore-start',
        "  print('old');",
        '  // coverage:ignore-end',
        '}',
      ];
      final now = [
        'void a() {',
        '  // coverage:ignore-start',
        "  print('old');",
        "  if (DateTime.now().isUtc) throw StateError('new');",
        "  print('new');",
        '  // coverage:ignore-end',
        '}',
      ];

      expect(_newIn(now, before: before), ['start 2:3', 'end 6:3']);
    });

    test('of a region is new at both ends where the change moved its end '
        'below new lines, or the whole region around them', () {
      final before = [
        'void debugDump() {',
        '  // coverage:ignore-start',
        "  print('debug');",
        '  // coverage:ignore-end',
        '}',
        'int feature(int x) {',
        '  return x;',
        '}',
      ];
      final widened = [
        'void debugDump() {',
        '  // coverage:ignore-start',
        "  print('debug');",
        '}',
        'int feature(int x) {',
        '  if (x < 0) return -x;',
        '  return x;',
        '  // coverage:ignore-end',
        '}',
      ];
      final moved = [
        'void debugDump() {',
        "  print('debug');",
        '}',
        'int feature(int x) {',
        '  // coverage:ignore-start',
        '  if (x < 0) return -x;',
        '  return x;',
        '  // coverage:ignore-end',
        '}',
      ];

      expect(_newIn(widened, before: before), ['start 2:3', 'end 8:3']);
      expect(_newIn(moved, before: before), ['start 5:3', 'end 8:3']);
    });

    test('of a region is new where a line of it was edited, and not where '
        'only a line after it was', () {
      final before = [
        '// coverage:ignore-start',
        'f();',
        '// coverage:ignore-end',
        'g();',
      ];

      expect(
        _newIn([before[0], 'f(1);', before[2], before[3]], before: before),
        ['start 1:1', 'end 3:1'],
      );
      expect(_newIn([...before.take(3), 'g(1);'], before: before), isEmpty);
    });

    test('for the whole file is new where the change added a line anywhere '
        'in the file, as every line of it is taken out', () {
      final before = ['// coverage:ignore-file', 'int a = 1;'];
      final now = ['// coverage:ignore-file', 'int a = 1;', 'int b() => 2;'];

      expect(_newIn(now, before: before), ['file 1:1']);
    });

    test('of a region that is new because of what it takes out keeps its '
        'identity, so that the same state gives the same comments', () {
      final before = [
        '// coverage:ignore-start',
        'f();',
        '// coverage:ignore-end',
      ];
      final now = [before[0], 'f();', 'g();', before[2]];
      final found = newCoverageIgnoresOf(
        file: _file,
        now: _textOf(now),
        before: BeforeText(_textOf(before)),
      );

      expect(
        [for (final added in found) added.identity],
        [
          for (final identity in _identitiesIn(_file, before))
            identity.published,
        ],
      );
    });

    test('of one line is not new where only its own line moved, as the '
        'line it applies to is what it is', () {
      final before = ['f(); // coverage:ignore-line', 'g();'];
      final now = ['g();', 'f(); // coverage:ignore-line'];

      expect(_newIn(now, before: before), isEmpty);
    });

    test('is told from an identical one by its position among them: of '
        'two alike of which the change added one, one is new, and it is '
        'the later one', () {
      final one = [
        '// coverage:ignore-start',
        'f();',
        '// coverage:ignore-end',
      ];
      final two = [...one, 'g();', ...one];

      expect(_newIn(two, before: one), ['start 5:1', 'end 7:1']);
      expect(_newIn(one, before: two), isEmpty);
      expect(_newIn(two, before: two), isEmpty);
    });

    test('is listed where the text of a string reads as one, as it takes '
        'lines out of the count all the same', () {
      final before = ['const text = 1;'];
      final now = ["const text = '''", '// coverage:ignore-file', "''';"];

      expect(_newIn(now, before: before), ['file 2:1']);
    });

    test('is never one of a file that holds none now, whatever its '
        'before-state', () {
      expect(
        _newIn(['int a = 1;'], before: ['f(); // coverage:ignore-line']),
        isEmpty,
      );
      expect(_newAgainst(['int a = 1;'], const UnknownBeforeState()), isEmpty);
    });

    test('is not new where only the line breaks of the file changed', () {
      const now = 'f(); // coverage:ignore-line\r\ng();\r\n';
      const before = 'f(); // coverage:ignore-line\ng();\n';

      expect(
        newCoverageIgnoresOf(
          file: _file,
          now: now,
          before: const BeforeText(before),
        ),
        isEmpty,
      );
    });
  });

  group('against a before-state', () {
    final now = [
      '// coverage:ignore-file',
      'int a() => f(); // coverage:ignore-line',
      '// coverage:ignore-start',
      'int b() => f();',
      '// coverage:ignore-end',
    ];
    const all = ['file 1:1', 'line 2:17', 'start 3:1', 'end 5:1'];

    test('that is none, of a file that did not exist before, every comment '
        'in the file is new', () {
      expect(_newAgainst(now, const NoBeforeState()), all);
    });

    test('that is not known every comment in the file is new', () {
      expect(_newAgainst(now, const UnknownBeforeState()), all);
    });

    test('that could not be read every comment in the file is new', () {
      expect(_newAgainst(now, const UnreadableBeforeState()), all);
    });
  });

  group('the identity of a coverage-ignore comment', () {
    test('names its kind, its file, the digest of the normalised text of '
        'its own line and its position among identical ones', () {
      final identities = _identitiesIn(_file, [
        'f();  // coverage:ignore-line',
        'f(); // coverage:ignore-line',
      ]);

      expect(
        [
          for (final identity in identities)
            (
              identity.kind,
              identity.file,
              identity.lineDigest,
              identity.ordinal,
            ),
        ],
        [
          for (final ordinal in [0, 1])
            (
              CoverageIgnoreKind.line,
              _file,
              lineDigestOf('f(); // coverage:ignore-line'),
              ordinal,
            ),
        ],
      );
      expect(identities.first, isNot(identities.last));
      expect(identities.first.published, matches(r'^[0-9a-f]{64}$'));
    });

    test('of a comment for the whole file is made of no line: it stays '
        'whatever line it stands on and whatever that line holds', () {
      final identity = _identitiesIn(_file, ['// coverage:ignore-file']).single;

      expect(identity.lineDigest, lineDigestOf(''));
      expect(
        _identitiesIn(_file, [
          'int a = 1;',
          'f(); // coverage:ignore-file because it is generated',
        ]).single,
        identity,
      );
    });

    test('stays when the comment moves in its file, and is another one in '
        'another file', () {
      final lines = ['f(); // coverage:ignore-line'];
      final identity = _identitiesIn(_file, lines).single;

      expect(
        _identitiesIn(_file, ['int a = 1;', '', ...lines]).single,
        identity,
      );
      expect(_identitiesIn('lib/b.dart', lines).single, isNot(identity));
    });

    test('is what a new comment carries, in its published form', () {
      final lines = ['f(); // coverage:ignore-line'];
      final found = newCoverageIgnoresOf(
        file: _file,
        now: _textOf(lines),
        before: const NoBeforeState(),
      );

      expect(
        found.single.identity,
        _identitiesIn(_file, lines).single.published,
      );
    });
  });
}
