import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `else_after_leaving_branch`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = ElseAfterLeavingBranch();

  const source = '''
int sign(int value) {
  if (value < 0) {
    return -1;
  } else {
    print(value);
  }
  return 1;
}
''';

  group('else_after_leaving_branch in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [rangeOfText(source, 'else')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
int parse(String text) {
  if (text.isNotEmpty) {
    try {
      return int.parse(text);
    } on FormatException {
      print('not a number');
    }
  } else {
    print('empty');
  }
  return 0;
}
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
int sign(int value) {
  if (value < 0) {
    return -1;
  }
  print(value);
  return 1;
}
''');
    });
  });
}
