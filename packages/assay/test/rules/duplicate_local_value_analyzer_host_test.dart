import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `duplicate_local_value`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = DuplicateLocalValue();

  const source = '''
class Size {
  const Size(this.width, this.height);

  final double width;
  final double height;
}

double area(Size size) {
  final w = size.width;
  final h = size.width;
  return w * h;
}
''';

  group('duplicate_local_value in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'h', inside: 'final h'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
int count(List<int> items) {
  final before = items.length;
  items.add(1);
  final after = items.length;
  var i = 0;
  var j = 0;
  return before + after + i++ + j++;
}
''', []),
      );
    });
  });
}
