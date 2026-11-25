import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `getter_renames_representation`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = GetterRenamesRepresentation();

  const source = '''
extension type Meters(int value) {
  int get meters => value;
}
''';

  group('getter_renames_representation in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'meters', inside: 'get meters'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
extension type Id._(String _text) {
  String get text => _text;
}

extension type Meters(int value) {
  int get doubled => value * 2;
}
''', []),
      );
    });
  });
}
