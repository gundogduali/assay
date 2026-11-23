import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of the fix of `no_commented_out_code`: source
/// before and after, as the editor applies the fix at one violation. They
/// state the same texts as the own-harness tests in
/// `no_commented_out_code_fix_test.dart`; the two files are kept in step.
void main() {
  const rule = NoCommentedOutCode();

  /// [source] as the fix leaves it, applied at the violation that is [at]
  /// in source order.
  Future<String?> fixed(String source, {int at = 0}) async {
    String? text;
    await inAnalyzerHost(rule, (host) async {
      text = await host.fixedAt(source, at: at);
    });
    return text;
  }

  group('the fix of no_commented_out_code in the analyzer host', () {
    test('is offered as deleting the commented-out code, under a kind of '
        'its own', () async {
      await inAnalyzerHost(rule, (host) async {
        final fix = await host.fixAt('''
void save(List<String> names) {
  // names.sort();
}
''');

        expect(fix?.message, 'Delete the commented-out code');
        expect(fix?.id, 'assay.fix.no_commented_out_code');
      });
    });

    test('deletes a run of comment lines with their line breaks, and leaves '
        'no blank line where they stood', () async {
      expect(
        await fixed('''
int total(List<int> prices) {
  var sum = 0;
  // for (final price in prices) {
  //   sum += price;
  // }
  return sum;
}
'''),
        '''
int total(List<int> prices) {
  var sum = 0;
  return sum;
}
''',
      );
    });

    test('deletes a comment after code, with the space before it, and keeps '
        'the code', () async {
      expect(
        await fixed('''
void save(List<String> names) {
  store(names); // names.sort();
}

void store(List<String> names) {}
'''),
        '''
void save(List<String> names) {
  store(names);
}

void store(List<String> names) {}
''',
      );
    });

    test('deletes a block comment before code, with the space after it, and '
        'keeps the code where it was indented', () async {
      expect(
        await fixed('''
void save(List<String> names) {
  /* names.sort(); */ store(names);
}

void store(List<String> names) {}
'''),
        '''
void save(List<String> names) {
  store(names);
}

void store(List<String> names) {}
''',
      );
    });

    test('deletes a block comment of several lines that has its lines to '
        'itself', () async {
      expect(
        await fixed('''
/*
void start() {
  run();
}
*/
void run() {}
'''),
        '''
void run() {}
''',
      );
    });

    test('deletes runs that are one piece of code across a blank line, with '
        'the blank line between them, and one of the blank lines around '
        'them, so that the code they stood between stays apart by '
        'one', () async {
      expect(
        await fixed('''
void run() {}

// void start() {
//   run();

//   run();
// }

void stop() {}
'''),
        '''
void run() {}

void stop() {}
''',
      );
    });

    test('deletes only the comment of the violation: the prose comments and '
        'the blank line beside it stay', () async {
      expect(
        await fixed('''
void save(List<String> names) {
  // Sorted when saved.

  // names.sort();
  store(names); // Stored as given.
}

void store(List<String> names) {}
'''),
        '''
void save(List<String> names) {
  // Sorted when saved.

  store(names); // Stored as given.
}

void store(List<String> names) {}
''',
      );
    });

    test('deletes the comment of the one violation it is applied at, and '
        'leaves another one', () async {
      expect(
        await fixed('''
void run() {
  // start();
  stop();
  // stop();
}

void start() {}
void stop() {}
''', at: 1),
        '''
void run() {
  // start();
  stop();
}

void start() {}
void stop() {}
''',
      );
    });

    test('deletes the blank lines above a comment that ends the file, so '
        'that the file ends where its last code line ends', () async {
      expect(
        await fixed('''
void run() {}


// void stop() {
//   run();
// }
'''),
        '''
void run() {}
''',
      );
    });

    test('keeps a blank line that stands above the comment where code '
        'follows it directly', () async {
      expect(
        await fixed('''
void run() {
  stop();

  // stop();
  stop();
}

void stop() {}
'''),
        '''
void run() {
  stop();

  stop();
}

void stop() {}
''',
      );
    });

    test('deletes the last line of a file that ends without a line '
        'break', () async {
      expect(await fixed('void run() {}\n// run();'), 'void run() {}\n');
    });

    test('writes a pair of braces that holds nothing but the comment as the '
        'formatter writes an empty pair', () async {
      expect(
        await fixed('void save(List<String> names) {\n  // names.sort();\n}\n'),
        'void save(List<String> names) {}\n',
      );
      expect(await fixed('void run() { // run();\n}\n'), 'void run() {}\n');
      expect(
        await fixed('class Store {\n  // int count = 0;\n}\n'),
        'class Store {}\n',
      );
      expect(
        await fixed('''
void run(bool ready) {
  if (ready) {
    /* run(false); */
  }
}
'''),
        '''
void run(bool ready) {
  if (ready) {}
}
''',
      );
      expect(
        await fixed('''
void run() {
  try {
    run();
  } catch (_) {
    // run();
  }
}
'''),
        '''
void run() {
  try {
    run();
  } catch (_) {}
}
''',
      );
    });

    test('writes one space where the comment stood between two characters '
        'that would make one token without it, and nothing where they stay '
        'two tokens', () async {
      expect(await fixed('int/*final k = 1;*/y = 0;\n'), 'int y = 0;\n');
      expect(await fixed('int/*final k = 1;*/ y = 0;\n'), 'int y = 0;\n');
      expect(
        await fixed('const n = 2;\nfinal m = -/*return m;*/-n;\n'),
        'const n = 2;\nfinal m = - -n;\n',
      );
      expect(
        await fixed('const y = 2;\nfinal n = y/*return n;*/-1;\n'),
        'const y = 2;\nfinal n = y-1;\n',
      );
    });

    test('keeps the line breaks of a file that ends its lines with a '
        'carriage return and a line feed', () async {
      expect(
        await fixed(
          'void run() {\r\n  // stop();\r\n  stop(); // run();\r\n}\r\n'
          '\r\nvoid stop() {}\r\n',
        ),
        'void run() {\r\n  stop(); // run();\r\n}\r\n\r\nvoid stop() {}\r\n',
      );
      expect(
        await fixed(
          'void run() {\r\n  stop(); // run();\r\n}\r\n\r\nvoid stop() {}\r\n',
        ),
        'void run() {\r\n  stop();\r\n}\r\n\r\nvoid stop() {}\r\n',
      );
    });
  });

  group('the fix of no_commented_out_code is not offered in the analyzer '
      'host', () {
    test('for a comment in a catch clause that holds no statement, which '
        'empty_catches would report once the comment is gone', () async {
      expect(await fixed(_emptiedCatch), isNull);
      expect(await fixed(_emptiedCatchOfAType), isNull);
    });

    test('for a comment in a constructor body that holds no statement, '
        'which empty_constructor_bodies would report once the comment is '
        'gone', () async {
      expect(await fixed(_emptiedConstructor), isNull);
    });
  });
}

/// A catch clause whose only content is commented-out code.
const _emptiedCatch = '''
void run() {
  try {
    run();
  } catch (e) {
    // print(e);
  }
}
''';

/// A catch clause of a type, with no exception parameter, whose only
/// content is commented-out code.
const _emptiedCatchOfAType = '''
void run() {
  try {
    run();
  } on Exception {
    /* run(); */
  }
}
''';

/// A constructor whose body holds only commented-out code.
const _emptiedConstructor = '''
class Store {
  Store() {
    // load();
  }

  void load() {}
}
''';
