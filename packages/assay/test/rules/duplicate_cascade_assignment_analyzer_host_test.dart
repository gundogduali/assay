import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `duplicate_cascade_assignment`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = DuplicateCascadeAssignment();

  /// The range of [text], which starts at [line]:[column] and stays on that
  /// line.
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  /// Asserts that the rule reports [source] at exactly [places].
  Future<void> expectViolations(String source, List<ViolationRange> places) =>
      inAnalyzerHost(rule, (host) => host.assertViolations(source, places));

  /// [source] as the fix leaves it, applied at the violation that is [at]
  /// in source order, or `null` where no fix is offered there.
  Future<String?> fixed(String source, {int at = 0}) async {
    String? text;
    await inAnalyzerHost(rule, (host) async {
      text = await host.fixedAt(source, at: at);
    });
    return text;
  }

  group('duplicate_cascade_assignment in the analyzer host', () {
    test('a section that sets a field to the value an earlier section set it '
        'to, with the message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
class Box {
  int width = 0;
  int height = 0;
}

Box make() => Box()
  ..width = 1
  ..height = 2
  ..width = 1;
''',
          [at(9, 3, '..width = 1')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test(
      'nothing for a method section between, or a value that a call gives',
      () async {
        await expectViolations('''
class Box {
  int width = 0;
  void reset() => width = 0;
}

int next() => 1;

Box make() => Box()
  ..width = 1
  ..reset()
  ..width = 1
  ..width = next()
  ..width = next();
''', []);
      },
    );

    test('the fix deletes the repeated section of a field, and is not '
        'offered where a setter written in the source runs', () async {
      const source = '''
class Box {
  int width = 0;
  int _depth = 0;
  int get depth => _depth;
  set depth(int value) => _depth = value;
}

Box make() => Box()
  ..width = 1
  ..width = 1
  ..depth = 2
  ..depth = 2;
''';

      expect(await fixed(source), '''
class Box {
  int width = 0;
  int _depth = 0;
  int get depth => _depth;
  set depth(int value) => _depth = value;
}

Box make() => Box()
  ..width = 1
  ..depth = 2
  ..depth = 2;
''');
      expect(await fixed(source, at: 1), isNull);
    });
  });
}
