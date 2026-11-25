import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `late_field_never_assigned`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = LateFieldNeverAssigned();

  const source = '''
class Box {
  late int _value;

  int get value => _value;
}
''';

  group('late_field_never_assigned in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, '_value', inside: 'int _value'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
class Box {
  late int _value;
  late int _unread;

  void set(int value) => _value = value;

  int get value => _value;
}
''', []),
      );
    });
  });
}
