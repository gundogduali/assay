import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `enum_compared_in_if_chain`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = EnumComparedInIfChain();

  const source = '''
enum Mode { dark, light }

int brightness(Mode mode) {
  if (mode == Mode.dark) {
    return 0;
  } else if (mode == Mode.light) {
    return 1;
  }
  return 2;
}
''';

  group('enum_compared_in_if_chain in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'if (mode == Mode.dark)'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
enum Mode { dark, light }

int brightness(Mode mode, bool high) {
  if (mode == Mode.dark) {
    return 0;
  } else if (high) {
    return 1;
  }
  return 2;
}
''', []),
      );
    });
  });
}
