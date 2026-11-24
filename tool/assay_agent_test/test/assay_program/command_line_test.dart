import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

List<String> _posix(String line) => commandLineWords(line, windows: false);

List<String> _windows(String line) => commandLineWords(line, windows: true);

Matcher _malformed(Object message) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', message),
);

void main() {
  group('the words of a command line, split without a shell,', () {
    test('are separated by white space, however much of it', () {
      expect(_posix('dart /path/assay.dill'), ['dart', '/path/assay.dill']);
      expect(_posix('  dart \t /path/assay.dill  '), [
        'dart',
        '/path/assay.dill',
      ]);
    });

    test('hold what quotes hold as it stands, white space among it, and '
        'join it to the word the quotes are in', () {
      expect(_posix("dart '/my path/assay.dill'"), [
        'dart',
        '/my path/assay.dill',
      ]);
      expect(_posix('dart "/my path/assay.dill"'), [
        'dart',
        '/my path/assay.dill',
      ]);
      expect(_posix('dart /my" "path/a.dill'), ['dart', '/my path/a.dill']);
      expect(_posix("a '' b"), ['a', '', 'b']);
    });

    test('expand nothing: no variable, no home directory, no pattern and '
        'no command', () {
      expect(_posix(r'$HOME/assay ~/assay *.dill $(rm -rf x) `id`; ls'), [
        r'$HOME/assay',
        '~/assay',
        '*.dill',
        r'$(rm',
        '-rf',
        'x)',
        '`id`;',
        'ls',
      ]);
    });

    test('take a backslash for the character after it, but in single '
        'quotes, and in double quotes before a quote or a backslash', () {
      expect(_posix(r'/my\ path/assay'), ['/my path/assay']);
      expect(_posix(r"'a\ b'"), [r'a\ b']);
      expect(_posix(r'"a \"b\" \\ \n"'), [r'a "b" \ \n']);
    });

    test('on Windows take a backslash for itself, and group with double '
        'quotes only', () {
      expect(
        _windows(r'"C:\Program Files\Dart\dart.exe" C:\tools\assay.dill'),
        [r'C:\Program Files\Dart\dart.exe', r'C:\tools\assay.dill'],
      );
      expect(_windows("it's"), ["it's"]);
    });

    test('cannot be read where a quote is not closed, or there is no '
        'word', () {
      expect(() => _posix("dart 'x"), _malformed("The quote ' is not closed"));
      expect(() => _posix('dart "x'), _malformed('The quote " is not closed'));
      expect(() => _posix('   '), _malformed('The command line holds no word'));
    });
  });
}
