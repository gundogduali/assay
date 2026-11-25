/// Which lines of a changed file are new lines: a line diff of the file as
/// it is with its before-state, in memory.
library;

import 'dart:math';

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:test/test.dart';

/// The new lines of a file that holds [now] and held [before], each by its
/// number in [now].
Set<int> _newIn(String now, {required String before}) =>
    switch (newLinesOf(before: BeforeText(before), now: now)) {
      SomeLinesNew(:final lines) => lines,
      AllLinesNew() => fail('Every line is new against a before-text.'),
    };

/// The text of a file of [lines], each ended by a line break.
String _textOf(List<String> lines) => lines.map((line) => '$line\n').join();

/// The lines of [now] that are not new against [before]: those the change
/// kept, in order.
List<String> _keptOf(List<String> now, {required List<String> before}) {
  final added = _newIn(_textOf(now), before: _textOf(before));
  return [
    for (final (index, line) in now.indexed)
      if (!added.contains(index + 1)) line,
  ];
}

/// Whether [lines] are in [sequence] in this order, with other lines
/// between them or none.
bool _isInOrderIn(List<String> lines, List<String> sequence) {
  var next = 0;
  for (final line in sequence) {
    if (next < lines.length && lines[next] == line) next++;
  }
  return next == lines.length;
}

/// The length of the longest run of lines that [a] and [b] both hold in
/// this order, by the table of every pair of their beginnings.
int _longestInCommon(List<String> a, List<String> b) {
  var previous = List.filled(b.length + 1, 0);
  for (final line in a) {
    final row = List.filled(b.length + 1, 0);
    for (var j = 1; j <= b.length; j++) {
      row[j] = line == b[j - 1]
          ? previous[j - 1] + 1
          : max(previous[j], row[j - 1]);
    }
    previous = row;
  }
  return previous.last;
}

/// The fewest milliseconds that one of three diffs of [now] against
/// [before] took, and the lines of [now] the last one kept.
({int milliseconds, List<String> kept}) _fastestOfThree(
  List<String> now, {
  required List<String> before,
}) {
  final times = <int>[];
  var kept = <String>[];
  for (var run = 0; run < 3; run++) {
    final watch = Stopwatch()..start();
    kept = _keptOf(now, before: before);
    times.add(watch.elapsedMilliseconds);
  }
  return (milliseconds: times.reduce(min), kept: kept);
}

void main() {
  group('the new lines of a changed file', () {
    test('are none where it holds what it held', () {
      const text =
          'int one = 1;\n'
          'int two = 2;\n';

      expect(_newIn(text, before: text), isEmpty);
    });

    test('are exactly the lines of a block the change inserted', () {
      const before =
          'int one = 1;\n'
          'int four = 4;\n';
      const now =
          'int one = 1;\n'
          'int two = 2;\n'
          'int three = 3;\n'
          'int four = 4;\n';

      expect(_newIn(now, before: before), {2, 3});
    });

    test('hold a changed line, and no line the change did not touch', () {
      const before =
          'int one = 1;\n'
          'int two = 2;\n'
          'int three = 3;\n';
      const now =
          'int one = 1;\n'
          'int two = 22;\n'
          'int three = 3;\n';

      expect(_newIn(now, before: before), {2});
    });

    test('hold none of the lines the change deleted', () {
      const before =
          'int one = 1;\n'
          'int two = 2;\n'
          'int three = 3;\n';
      const now =
          'int one = 1;\n'
          'int three = 3;\n';

      expect(_newIn(now, before: before), isEmpty);
    });

    test('hold a block that moved at its new place, and not the lines it '
        'moved past', () {
      const before =
          'void first() {\n'
          '  print(1);\n'
          '}\n'
          'int one = 1;\n'
          'int two = 2;\n'
          'int three = 3;\n'
          'int four = 4;\n';
      const now =
          'int one = 1;\n'
          'int two = 2;\n'
          'int three = 3;\n'
          'int four = 4;\n'
          'void first() {\n'
          '  print(1);\n'
          '}\n';

      expect(_newIn(now, before: before), {5, 6, 7});
    });

    test('are none where only the line breaks changed, from CRLF to LF and '
        'back, or the last line gained or lost its own', () {
      const lf = 'int one = 1;\nint two = 2;\n';
      const crlf = 'int one = 1;\r\nint two = 2;\r\n';

      expect(_newIn(lf, before: crlf), isEmpty);
      expect(_newIn(crlf, before: lf), isEmpty);
      expect(_newIn('int one = 1;\nint two = 2;', before: lf), isEmpty);
      expect(_newIn(lf, before: 'int one = 1;\rint two = 2;'), isEmpty);
    });

    test('count each line of the text now by its number, whatever breaks '
        'the lines before it', () {
      const before = 'int one = 1;\r\nint three = 3;\r\n';
      const now = 'int one = 1;\r\nint two = 2;\rint three = 3;\n';

      expect(_newIn(now, before: before), {2});
    });

    test('are every line where the before-text is empty', () {
      const now =
          'int one = 1;\n'
          '\n'
          'int two = 2;\n';

      expect(_newIn(now, before: ''), {1, 2, 3});
      expect(_newIn('', before: ''), isEmpty);
    });

    test('are every line where the file did not exist before the change, '
        'and where what it held is not known or could not be read', () {
      for (final before in const [
        NoBeforeState(),
        UnknownBeforeState(),
        UnreadableBeforeState(),
      ]) {
        final found = newLinesOf(before: before, now: 'int one = 1;\n');

        expect(found, const AllLinesNew(), reason: '$before');
        expect(found.contains(1), isTrue);
      }
    });

    test('keep a longest run of lines in common, whatever the change', () {
      final random = Random(20261125);
      const texts = ['}', '', 'int one = 1;', '  return;', 'a();'];
      List<String> linesOfAFile() => [
        for (var line = random.nextInt(60); line > 0; line--)
          texts[random.nextInt(texts.length)],
      ];

      for (var change = 0; change < 400; change++) {
        final before = linesOfAFile();
        final now = linesOfAFile();
        final kept = _keptOf(now, before: before);

        final reason = 'before: $before, now: $now';
        expect(_isInOrderIn(kept, before), isTrue, reason: reason);
        expect(kept, hasLength(_longestInCommon(before, now)), reason: reason);
      }
    });

    test('keep lines in common in order, and nearly as many as there can '
        'be, where the change holds more differences than the diff searches '
        'through at once', () {
      final random = Random(7);
      const texts = ['}', '', 'int one = 1;', '  return;', 'a();'];
      List<String> linesOfAFile() => [
        for (var line = 0; line < 4000; line++)
          texts[random.nextInt(texts.length)],
      ];
      final before = linesOfAFile();
      final now = linesOfAFile();

      final kept = _keptOf(now, before: before);

      expect(_isInOrderIn(kept, before), isTrue);
      final most = _longestInCommon(before, now);
      expect(kept.length, inInclusiveRange(most * 0.99, most));
    });

    test('of a file of 10,000 lines with 5,000 of them changed are found in '
        'under 200 milliseconds', () {
      final before = [
        for (var line = 0; line < 10000; line++)
          if (line.isEven) '  final value$line = compute($line);' else '}',
      ];
      final spread = [
        for (final (line, text) in before.indexed)
          if (line.isEven) '  final changed$line = other($line);' else text,
      ];
      final intoLinesHeldElsewhere = [
        for (final (line, text) in before.indexed)
          if (line.isEven) const ['}', '', '  ],'][line % 3] else text,
      ];

      final ofSpread = _fastestOfThree(spread, before: before);
      final ofHeld = _fastestOfThree(intoLinesHeldElsewhere, before: before);

      expect(ofSpread.milliseconds, lessThan(200));
      expect(ofSpread.kept, hasLength(5000));
      expect(ofHeld.milliseconds, lessThan(200));
      expect(_isInOrderIn(ofHeld.kept, before), isTrue);
      expect(ofHeld.kept.length, greaterThanOrEqualTo(5000));
    });

    test('say of each line whether it is new', () {
      final found = newLinesOf(
        before: const BeforeText('int one = 1;\n'),
        now: 'int one = 1;\nint two = 2;\n',
      );

      expect(found, SomeLinesNew(const {2}));
      expect([found.contains(1), found.contains(2)], [false, true]);
    });
  });
}
