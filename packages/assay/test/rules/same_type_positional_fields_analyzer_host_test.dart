import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `same_type_positional_fields`: a part of the
/// places of its own-harness tests in the `assay_cli` package.
void main() {
  const rule = SameTypePositionalFields();

  group('same_type_positional_fields in the analyzer host', () {
    test('the record type a public function returns and a public alias of a '
        'function type, each with its own message and how-to-fix '
        'text', () async {
      const source = '''
(double, double) locate(String place) => (41.0, 29.0);

typedef Move = void Function(int from, int to);
''';
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(source, [
          rangeOfText(source, '(double, double)'),
          rangeOfText(source, 'Move'),
        ]);

        final [record, alias] = host.violationsAmong(host.result.diagnostics);
        expect(
          record.message,
          'Two positional fields of this record have the same type, so '
          'their values can be swapped and the code still compiles.',
        );
        expect(
          record.correctionMessage,
          "Name the fields, such as '({double lat, double lng})'.",
        );
        expect(
          alias.message,
          'Two positional parameters of this function type have the same '
          'type, so the arguments can be swapped and the code still '
          'compiles.',
        );
        expect(alias.correctionMessage, 'Make the parameters named.');
      });
    });

    test('nothing for named fields, a local record or an alias over a type '
        'parameter', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
typedef Compare<T> = int Function(T a, T b);

({double lat, double lng}) locate(String place) {
  final (int, int) zoom = (1, 2);
  print(zoom);
  return (lat: 41.0, lng: 29.0);
}
''', []),
      );
    });
  });
}
