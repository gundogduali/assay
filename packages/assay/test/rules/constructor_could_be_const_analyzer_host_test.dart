import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `constructor_could_be_const`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = ConstructorCouldBeConst();

  const source = '''
class _Entry {
  _Entry(this.key);
  final String key;
}

String read() => _Entry('a').key;
''';

  group('constructor_could_be_const in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, '_Entry', inside: '  _Entry('),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
class Point {
  Point(this.x);
  final int x;
}

class _Counter {
  _Counter(this.count);
  int count;
}

int read() => Point(1).x + _Counter(1).count;
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
class _Entry {
  const _Entry(this.key);
  final String key;
}

String read() => _Entry('a').key;
''');
    });
  });
}
