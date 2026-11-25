import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `static_field_without_shorthand`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = StaticFieldWithoutShorthand();

  const source = '''
class Size {
  const Size(this.width);
  final int width;
  static const small = Size(1);
}

int job({required Size size}) => size.width;

int run() => job(size: Size.small);
''';

  group('static_field_without_shorthand in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'Size', inside: 'Size.small);'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
class Size {
  const Size(this.width);
  final int width;
  static const small = Size(1);
}

enum Mode { dark }

int run({Mode mode = Mode.dark}) {
  final untyped = Size.small;
  return untyped.width + mode.index;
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
class Size {
  const Size(this.width);
  final int width;
  static const small = Size(1);
}

int job({required Size size}) => size.width;

int run() => job(size: .small);
''');
    });
  });
}
