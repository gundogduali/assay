import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `return_unawaited_in_try`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = ReturnUnawaitedInTry();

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

  group('return_unawaited_in_try in the analyzer host', () {
    test('a future returned from the body of a try, with the message and '
        'the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
Future<int> load() async => 1;

Future<int> run() async {
  try {
    return load();
  } on Exception {
    return 0;
  }
}
''',
          [at(5, 12, 'load()')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for an awaited future and one returned from a catch '
        'clause', () async {
      await expectViolations('''
Future<int> load() async => 1;

Future<int> run() async {
  try {
    return await load();
  } on Exception {
    return load();
  }
}
''', []);
    });

    test('the fix awaits the returned future', () async {
      expect(
        await fixed('''
Future<int> load() async => 1;

Future<int> run() async {
  try {
    return load();
  } on Exception {
    return 0;
  }
}
'''),
        '''
Future<int> load() async => 1;

Future<int> run() async {
  try {
    return await load();
  } on Exception {
    return 0;
  }
}
''',
      );
    });
  });
}
