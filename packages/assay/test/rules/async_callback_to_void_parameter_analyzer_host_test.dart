import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `async_callback_to_void_parameter`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = AsyncCallbackToVoidParameter();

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

  group('async_callback_to_void_parameter in the analyzer host', () {
    test(
      'an async closure with an await outside a try for a void '
      'callback, with the message and the how-to-fix text of the rule',
      () async {
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(
            '''
Future<void> save() async {}

void later(void Function() callback) {}

void run() => later(() async {
  await save();
});
''',
            [at(5, 21, '() async')],
          );

          final diagnostic = host
              .violationsAmong(host.result.diagnostics)
              .single;
          expect(diagnostic.message, rule.message);
          expect(diagnostic.correctionMessage, rule.howToFix);
        });
      },
    );

    test('nothing for a closure whose await is inside a try with a catch '
        'clause', () async {
      await expectViolations('''
Future<void> save() async {}

void later(void Function() callback) {}

void run() => later(() async {
  try {
    await save();
  } on Exception {
    return;
  }
});
''', []);
    });

    test(
      'an async closure given to a constructor for a void callback',
      () async {
        await expectViolations(
          '''
Future<void> save() async {}

class Later {
  Later(Duration delay, void Function() callback);
}

Later run() => Later(Duration.zero, () async => await save());
''',
          [at(7, 37, '() async')],
        );
      },
    );
  });
}
