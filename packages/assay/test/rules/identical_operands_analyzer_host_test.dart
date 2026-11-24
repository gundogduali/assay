import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `identical_operands`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = IdenticalOperands();

  /// The range of [text], which starts at [line]:[column] and stays on that
  /// line.
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  group('identical_operands reports in the analyzer host', () {
    test('a comparison of a final field of one object with itself, with the '
        'message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
class Item {
  Item(this.id);
  final int id;
}

bool same(Item a, Item b) => a.id == a.id;
''',
          [at(6, 30, 'a.id == a.id')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('the operators on locals, and nothing for a getter of the source, '
        'a call or a double', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(
          '''
class Clock {
  int _ticks = 0;
  int get ticks => _ticks++;
}

void run(int width, bool ready, double d, Clock clock, int Function() f) {
  print(width - width);
  print(ready && ready);
  print(clock.ticks - clock.ticks);
  print(f() == f());
  print(d == d);
}
''',
          [at(7, 9, 'width - width'), at(8, 9, 'ready && ready')],
        ),
      );
    });

    test('nothing under a suppression that names the rule by its name '
        'alone', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
void run(int width) {
  // The width is compared with itself to keep the shape of the call.
  // ignore: identical_operands
  print(width - width);
}
''', []),
      );
    });
  });
}
