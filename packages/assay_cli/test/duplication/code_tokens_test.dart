/// The tokens of the code of one Dart file as the detector of duplicated
/// code reads them: which tokens are left out, what each is normalised to,
/// and the lines the code lies on. The texts are read in memory.
library;

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:assay_cli/src/duplication/code_tokens.dart';
import 'package:test/test.dart';

/// The tokens of [source], read with [words] or a dictionary of their own.
CodeTokens _tokensOf(String source, [TokenDictionary? words]) {
  final parsed = parseString(content: source, throwIfDiagnostics: false);
  return CodeTokens.of(
    parsed.unit,
    parsed.lineInfo,
    words ?? TokenDictionary(),
  );
}

/// The words of the tokens of [source], in order.
List<String> _wordsOf(String source) {
  final words = TokenDictionary();
  final tokens = _tokensOf(source, words);
  return [for (final id in tokens.ids) words.wordOf(id)];
}

/// The text of a file of [lines], each ended by a line break.
String _textOf(List<String> lines) => lines.map((line) => '$line\n').join();

void main() {
  group('the tokens of a file', () {
    test('keep identifiers, keywords, operators and punctuation as they are '
        'written, const and new among them', () {
      expect(_wordsOf('final a = const Text(b) + new C();'), [
        'final',
        'a',
        '=',
        'const',
        'Text',
        '(',
        'b',
        ')',
        '+',
        'new',
        'C',
        '(',
        ')',
        ';',
      ]);
    });

    test('make every string literal one word, each part of an interpolated '
        'one, a raw one and a multi-line one too', () {
      expect(
        _wordsOf(
          "var a = 'x'; var b = r'y'; var c = '''\nz\n'''; "
          r"var d = 'one $e two ${f + 1} three';",
        ),
        [
          ...['var', 'a', '=', '<string>', ';'],
          ...['var', 'b', '=', '<string>', ';'],
          ...['var', 'c', '=', '<string>', ';'],
          ...['var', 'd', '=', '<string>', r'$', 'e', '<string>', r'${'],
          ...['f', '+', '<number>', '}', '<string>', ';'],
        ],
      );
    });

    test('make every number one word, a double, a hexadecimal one and one '
        'with digit separators among them', () {
      expect(_wordsOf('var a = [1, 2.5, 0xFF, 1_000, 1.5e3];'), [
        ...['var', 'a', '=', '['],
        ...['<number>', ',', '<number>', ',', '<number>', ','],
        ...['<number>', ',', '<number>', ']', ';'],
      ]);
    });

    test('leave out the directives, their annotations and doc comments '
        'with them, and the script tag', () {
      final words = _wordsOf(
        _textOf([
          '#!/usr/bin/env dart',
          '/// The library.',
          "@TestOn('vm')",
          'library;',
          "import 'package:a/a.dart' as a show b;",
          "export 'src/c.dart';",
          "part 'd.dart';",
          'void main() {}',
        ]),
      );
      expect(words, ['void', 'main', '(', ')', '{', '}']);
    });

    test('leave out the tokens of a part-of directive', () {
      expect(_wordsOf("part of 'a.dart';\nint b = 1;\n"), [
        'int',
        'b',
        '=',
        '<number>',
        ';',
      ]);
    });

    test('leave out a comma directly before a closing parenthesis, bracket '
        'or brace, in an argument, parameter, collection or record, and '
        'keep every other comma', () {
      expect(_wordsOf('var a = f(b, c,) + [d,] + {e,};'), [
        ...['var', 'a', '=', 'f', '(', 'b', ',', 'c', ')', '+'],
        ...['[', 'd', ']', '+', '{', 'e', '}', ';'],
      ]);
      expect(_wordsOf("(int, String,) g(int a, {int b = 1,}) => (a, '',);"), [
        ...['(', 'int', ',', 'String', ')', 'g', '(', 'int', 'a', ','],
        ...['{', 'int', 'b', '=', '<number>', '}', ')', '=>'],
        ...['(', 'a', ',', '<string>', ')', ';'],
      ]);
    });

    test('hold no comment, which is no token', () {
      expect(_wordsOf('// One.\nint a /* two */ = 1; /// Three.\n'), [
        'int',
        'a',
        '=',
        '<number>',
        ';',
      ]);
    });

    test('are numbered by one dictionary across files, so that the same '
        'word has the same number in each', () {
      final words = TokenDictionary();
      final first = _tokensOf("var a = 'x';", words);
      final second = _tokensOf("final b = 'y'; var a = 1;", words);

      expect(second.ids[3], first.ids[3], reason: 'the string literals');
      expect(second.ids[5], first.ids[0], reason: 'var');
      expect(second.ids[6], first.ids[1], reason: 'a');
      expect(second.ids[0], isNot(first.ids[0]), reason: 'final and var');
    });

    test('leave out every token of a section of generated code, from the '
        'comment that begins it to the one that ends it, in any case, and '
        'make the section one word that no other token and no other '
        'section has', () {
      final words = _wordsOf(
        _textOf([
          'int a = 1;',
          '',
          '// BEGIN GENERATED TOKEN PROPERTIES - Chip',
          '',
          '// Do not edit by hand. The code between the "BEGIN GENERATED" and',
          '// "END GENERATED" comments is generated.',
          '',
          'class B {}',
          '',
          '// END GENERATED TOKEN PROPERTIES - Chip',
          'int c = 2;',
          '/* begin generated icons */',
          'int d = 3;',
        ]),
      );
      expect(words, [
        ...['int', 'a', '=', '<number>', ';'],
        '<generated code 5>',
        ...['int', 'c', '=', '<number>', ';'],
        '<generated code 7>',
      ]);
    });

    test('make each section of generated code a word of its own, also in '
        'another file read with the same dictionary', () {
      final words = TokenDictionary();
      final section = _textOf([
        '// BEGIN GENERATED ICONS',
        'int a = 1;',
        '// END GENERATED ICONS',
      ]);
      final first = _tokensOf('${section}int b = 2;\n$section', words);
      final second = _tokensOf(section, words);

      final sections = [first.ids.first, first.ids.last, second.ids.single];
      expect(first.ids, hasLength(7));
      expect(sections.toSet(), hasLength(3));
      expect(sections.map(words.isName), everyElement(isFalse));
    });

    test('keep a section of generated code among the code lines', () {
      final lines = _textOf([
        '// BEGIN GENERATED ICONS',
        'int a = 1;',
        '// END GENERATED ICONS',
        'int b = 2;',
      ]);
      final tokens = _tokensOf(lines);
      expect(tokens.length, 6);
      expect(tokens.firstLineOf(0), 2, reason: 'the section');
      expect(tokens.codeLines.toList(), [2, 4]);
    });

    test('keep a comment that names the marks of generated code without '
        'beginning with one', () {
      expect(
        _wordsOf(
          _textOf([
            '// The code between "BEGIN GENERATED" and "END GENERATED" is new.',
            'int a = 1;',
          ]),
        ),
        ['int', 'a', '=', '<number>', ';'],
      );
    });

    test('give the offsets of each token and the lines it lies on', () {
      const source = "int a =\n    '''\nb\n''';\n";
      final tokens = _tokensOf(source);

      expect(tokens.length, 5);
      expect(tokens.starts.toList(), [0, 4, 6, 12, 21]);
      expect(tokens.ends.toList(), [3, 5, 7, 21, 22]);
      expect(tokens.firstLineOf(3), 2);
      expect(tokens.lastLineOf(3), 4);
      expect(tokens.firstLineOf(4), 4);
    });
  });

  group('the dictionary of the words', () {
    test('knows a name of a class, a function, a variable, a field or a '
        'named argument, and no keyword, literal or punctuation', () {
      final words = TokenDictionary();
      final tokens = _tokensOf(
        "final user = User(name: 'a', age: 1); var get = required;",
        words,
      );
      final names = [
        for (final id in tokens.ids)
          if (words.isName(id)) words.wordOf(id),
      ];

      expect(names, ['user', 'User', 'name', 'age']);
    });
  });

  group('the code lines of a file', () {
    test('are the lines a token lies on, the directives included', () {
      final lines = _textOf([
        "import 'a.dart';",
        '',
        'int f() {',
        '  return 1;',
        '}',
      ]);
      expect(_tokensOf(lines).codeLines.toList(), [1, 3, 4, 5]);
    });

    test('are not a comment line, a blank line or a doc comment', () {
      final lines = _textOf([
        '/// Doc.',
        '/// More doc.',
        'int f() {',
        '  // A comment.',
        '',
        '  /* A block',
        '     comment. */',
        '  return 1; // After code.',
        '}',
      ]);
      expect(_tokensOf(lines).codeLines.toList(), [3, 8, 9]);
    });

    test('are each line of a multi-line string', () {
      final lines = _textOf([
        'var a = """',
        'one',
        '',
        'three""";',
        'var b = 1;',
      ]);
      expect(_tokensOf(lines).codeLines.toList(), [1, 2, 3, 4, 5]);
    });

    test('are counted the same by the function that counts them alone', () {
      final source = _textOf([
        '#!/usr/bin/env dart',
        "import 'a.dart';",
        '// A comment.',
        'var a = """',
        '',
        'x""";',
      ]);
      final parsed = parseString(content: source, throwIfDiagnostics: false);

      expect(codeLinesOf(parsed.unit, parsed.lineInfo), [1, 2, 4, 5, 6]);
      expect(_tokensOf(source).codeLines.toList(), [1, 2, 4, 5, 6]);
    });
  });
}
