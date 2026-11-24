import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `empty_block`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = EmptyBlock();

  /// Asserts that the rule reports [source] exactly at the first appearance
  /// of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts) rangeOfText(source, text),
        ]),
      );

  group('empty_block in the analyzer host', () {
    test('the empty block of an if', () async {
      await expectViolations(
        '''
void save(bool ready) {
  if (ready) {}
}
''',
        ['{}'],
      );
    });

    test(
      'nothing for a function body, a catch clause and a block with a comment',
      () async {
        await expectViolations('''
void save(bool ready) {
  if (ready) {
    // Nothing to do yet.
  }
  try {
    print(ready);
  } on FormatException {}
}

void open() {}
''', []);
      },
    );
  });
}
