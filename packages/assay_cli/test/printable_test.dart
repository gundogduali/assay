import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

void main() {
  group('a text as it is printed', () {
    test('is the text itself when nothing in it acts on a terminal', () {
      for (final text in [
        '',
        'lib/a.dart',
        r'a back\slash and a \x1B that was typed',
        'lib/日本語😀.dart',
        'naïve — café',
      ]) {
        expect(printable(text), text);
      }
    });

    test('shows every control character in the form a Dart string has for '
        'it: those below the space, the delete character and those of the '
        'second set', () {
      expect(
        printable('avoid_dynamix\x1B[2J\x1B]0;owned\x07'),
        r'avoid_dynamix\x1B[2J\x1B]0;owned\x07',
      );
      expect(
        printable('a\x00b\x7Fc\x80d\x9Be\x9F'),
        r'a\x00b\x7Fc\x80d\x9Be\x9F',
      );
      expect(printable('a\tb\rc\nd'), r'a\tb\rc\nd');
    });

    test('shows the characters that set the direction of the text and '
        'that break a line outside the first sets', () {
      expect(
        printable('a\u202Eb\u2066c\u2069d\u2028e\u2029f'),
        r'a\u202Eb\u2066c\u2069d\u2028e\u2029f',
      );
    });

    test('leaves no such character in any text, whatever it holds', () {
      final everything = String.fromCharCodes([
        for (var code = 0; code < 0x3000; code++) code,
      ]);
      final seen = printable(everything);

      expect(
        seen.runes.where(
          (rune) =>
              rune < 0x20 ||
              (rune >= 0x7F && rune <= 0x9F) ||
              rune == 0x2028 ||
              rune == 0x2029 ||
              (rune >= 0x202A && rune <= 0x202E) ||
              (rune >= 0x2066 && rune <= 0x2069),
        ),
        isEmpty,
      );
      expect(printable(seen), seen);
    });

    test('keeps the ends of the lines of a text that is made of lines, '
        'and shows a carriage return that ends none', () {
      expect(
        printable('one\x1B[2J\ntwo\r\nthree\rfour\n', keepsLines: true),
        'one\\x1B[2J\ntwo\r\nthree\\rfour\n',
      );
    });

    test('keeps what it is told to keep, and nothing that only looks '
        'like it', () {
      final own = RegExp(r'\x1B\[(?:0|31)m');

      expect(
        printable(
          '\x1B[31mred\x1B[0m \x1B[5mblink\x1B[0m \x1B[31;5m\n',
          keepsLines: true,
          keeping: own,
        ),
        '\x1B[31mred\x1B[0m \\x1B[5mblink\x1B[0m \\x1B[31;5m\n',
      );
    });
  });

  group('a JSON text with escapes', () {
    test('writes the characters that the escapes of an encoder leave as '
        'they are, and says the same to what reads it', () {
      final value = {
        'a\x7F': ['\x9B[2J', 'b\u202Ec', 'plain 日本語', 'line\nfeed\x1B'],
      };
      final encoded = const JsonEncoder.withIndent('  ').convert(value);
      final written = jsonWithEscapes(encoded);

      expect(written, contains(r'"a\u007f"'));
      expect(written, contains(r'"\u009b[2J"'));
      expect(written, contains(r'"b\u202ec"'));
      expect(written, contains('"plain 日本語"'));
      expect(written, contains(r'"line\nfeed\u001b"'));
      expect(jsonDecode(written), value);
      expect(printable(written, keepsLines: true), written);
    });
  });
}
