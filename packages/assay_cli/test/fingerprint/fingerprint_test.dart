import 'package:analyzer/source/line_info.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

// The digests in this file were computed outside assay, with another
// implementation of SHA-256.
const _digestOfEmptyText =
    'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
const _digestOfTheLine =
    '5c4698b230872a53fd6349084df7788ae56925394985a383c958413040a6a2de';

void main() {
  group('the fingerprint of a violation', () {
    test('is made of the rule, the file, a digest of the normalised text of '
        'the line and the ordinal', () {
      final fingerprint = _fingerprints(
        '''
void main() {
  final dynamic value = read();
}
''',
        lines: [2],
      ).single;

      expect(fingerprint.rule, 'avoid_dynamic');
      expect(fingerprint.file, 'lib/a.dart');
      expect(fingerprint.lineDigest, _digestOfTheLine);
      expect(fingerprint.ordinal, 0);
    });

    test('is published as one hexadecimal digest of the four parts, of a '
        'fixed length', () {
      final first = _fingerprints('final dynamic value = read();', lines: [1]);
      final other = _fingerprints(
        'x',
        lines: [1],
        rule: 'avoid_non_null_assertion',
        file: 'lib/deeply/nested/directory/of/the/project/file.dart',
      );

      expect(
        first.single.published,
        'a867da1320d743da7afb3119a7bb6b31d4b040c8c79b2ddbb79d25cd9f781e26',
      );
      expect(other.single.published, matches(RegExp(r'^[0-9a-f]{64}$')));
    });

    test('is unchanged by lines inserted above the violation', () {
      final before = _fingerprints(
        '''
void main() {
  final dynamic value = read();
}
''',
        lines: [2],
      );
      final after = _fingerprints(
        '''
import 'dart:io';

/// Reads a value.
void main() {
  stdout.writeln('reading');

  final dynamic value = read();
}
''',
        lines: [7],
      );

      expect(after.single, before.single);
      expect(after.single.published, before.single.published);
    });

    test('is unchanged by a whitespace-only change to its line', () {
      final before = _fingerprints(
        '  final dynamic value = read();\n',
        lines: [1],
      );

      for (final line in [
        'final dynamic value = read();\n',
        '        final dynamic value = read();\n',
        '\tfinal dynamic value = read();\n',
        '  final   dynamic\tvalue =  read();\n',
        '  final dynamic value = read();   \n',
        '  final dynamic value = read();\r\n',
        '  final dynamic value = read();',
      ]) {
        final after = _fingerprints(line, lines: [1]);
        expect(after.single.published, before.single.published, reason: line);
      }
    });

    test('changes with an edit to its line', () {
      final before = _fingerprints(
        '  final dynamic value = read();\n',
        lines: [1],
      );

      for (final line in [
        '  final dynamic values = read();\n',
        '  final dynamic value = read(); // Checked.\n',
        '  final dynamic value=read();\n',
        '  FINAL DYNAMIC VALUE = READ();\n',
      ]) {
        final after = _fingerprints(line, lines: [1]);
        expect(
          after.single.published,
          isNot(before.single.published),
          reason: line,
        );
        expect(after.single.lineDigest, isNot(before.single.lineDigest));
      }
    });

    test('changes when the file is moved or renamed', () {
      const content = '  final dynamic value = read();\n';
      final before = _fingerprints(content, lines: [1], file: 'lib/a.dart');
      final moved = _fingerprints(content, lines: [1], file: 'lib/src/a.dart');
      final renamed = _fingerprints(content, lines: [1], file: 'lib/b.dart');

      expect(moved.single.published, isNot(before.single.published));
      expect(renamed.single.published, isNot(before.single.published));
      expect(moved.single.lineDigest, before.single.lineDigest);
      expect(renamed.single.lineDigest, before.single.lineDigest);
    });

    test('changes with the rule', () {
      const content = '  final dynamic value = read();\n';
      final one = _fingerprints(content, lines: [1], rule: 'avoid_dynamic');
      final other = _fingerprints(content, lines: [1], rule: 'avoid_late');

      expect(other.single.published, isNot(one.single.published));
    });

    test('differs through the ordinal for two violations of one rule on one '
        'line', () {
      final onOneLine = _fingerprints(
        '  final dynamic value = read() as dynamic;\n',
        lines: [1, 1],
      );

      expect(onOneLine.map((fingerprint) => fingerprint.ordinal), [0, 1]);
      expect(onOneLine[0].lineDigest, onOneLine[1].lineDigest);
      expect(onOneLine[0].published, isNot(onOneLine[1].published));
    });

    test('counts identical lines of one file in source order', () {
      final fingerprints = _fingerprints(
        '''
void first() {
  final dynamic value = read();
}

void second() {
  final dynamic other = read();
    final dynamic value = read();
}

void third() {
  final dynamic value = read();
}
''',
        lines: [2, 6, 7, 11],
      );

      expect(fingerprints.map((fingerprint) => fingerprint.ordinal), [
        0,
        0,
        1,
        2,
      ]);
      expect(
        fingerprints[2].published,
        '77491a89241899c01afc4dcfea0153f70e762c14be081111eaac46bcda7511f5',
      );
      expect(
        fingerprints.map((fingerprint) => fingerprint.published).toSet(),
        hasLength(4),
      );
    });

    test('counts each rule and each file by itself', () {
      const line = 'final dynamic value = read();';
      final fingerprints = fingerprintsOf([
        (rule: 'avoid_dynamic', file: 'lib/a.dart', line: line),
        (rule: 'avoid_late', file: 'lib/a.dart', line: line),
        (rule: 'avoid_dynamic', file: 'lib/b.dart', line: line),
        (rule: 'avoid_dynamic', file: 'lib/a.dart', line: line),
      ]);

      expect(fingerprints.map((fingerprint) => fingerprint.ordinal), [
        0,
        0,
        0,
        1,
      ]);
    });

    test('uses the empty text for a violation with no meaningful line', () {
      final fingerprint = fingerprintsOf([
        (rule: 'max_file_length', file: 'lib/a.dart', line: ''),
      ]).single;

      expect(fingerprint.lineDigest, _digestOfEmptyText);
      expect(fingerprint.ordinal, 0);
      expect(
        fingerprint.published,
        '79f79a7181d615b7f83df0fa9dd37b01354e6b2bd0379cf84fbaf319348cf435',
      );
    });

    test('equals another one of the same four parts', () {
      Fingerprint create({int ordinal = 0}) => Fingerprint(
        rule: 'avoid_dynamic',
        file: 'lib/a.dart',
        lineDigest: _digestOfTheLine,
        ordinal: ordinal,
      );

      expect(create(), create());
      expect(create().hashCode, create().hashCode);
      expect(create(ordinal: 1), isNot(create()));
    });
  });

  group('normalising a line', () {
    test('trims it and collapses each run of whitespace to one space', () {
      expect(normalisedLine('  return  a\t+   b;  \r\n'), 'return a + b;');
      expect(normalisedLine('return a + b;'), 'return a + b;');
      expect(normalisedLine(' \t \n'), '');
      expect(normalisedLine(''), '');
    });
  });

  group('the text of a line', () {
    const content = 'first\nsecond\r\n\nfourth';
    final lineInfo = LineInfo.fromContent(content);

    test('is the line with the given one-based number', () {
      expect(normalisedLine(lineAt(content, lineInfo, 1)), 'first');
      expect(normalisedLine(lineAt(content, lineInfo, 2)), 'second');
      expect(normalisedLine(lineAt(content, lineInfo, 3)), '');
      expect(lineAt(content, lineInfo, 4), 'fourth');
    });

    test('is empty for a line the file does not have', () {
      expect(lineAt(content, lineInfo, 5), '');
      expect(lineAt(content, lineInfo, 0), '');
    });
  });
}

/// The fingerprints of violations of [rule] that start on the one-based
/// [lines] of [content], the text of the file at [file].
List<Fingerprint> _fingerprints(
  String content, {
  required List<int> lines,
  String rule = 'avoid_dynamic',
  String file = 'lib/a.dart',
}) {
  final lineInfo = LineInfo.fromContent(content);
  return fingerprintsOf([
    for (final line in lines)
      (rule: rule, file: file, line: lineAt(content, lineInfo, line)),
  ]);
}
