import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `copy_with_misses_field`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = CopyWithMissesField();

  /// Asserts that the rule reports [source] exactly at the constructor name
  /// of the first appearance of each creation of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts)
            rangeOfText(source, text.split('(').first, inside: text),
        ]),
      );

  group('copy_with_misses_field in the analyzer host', () {
    test('a copy that leaves out a field parameter', () async {
      await expectViolations(
        '''
class Item {
  const Item({this.label, this.count = 0});

  final String? label;
  final int count;

  Item copyWith({String? label}) => Item(label: label ?? this.label);
}
''',
        ['Item(label'],
      );
    });

    test('nothing for a copy that passes every field parameter', () async {
      await expectViolations('''
class Item {
  const Item({this.label, this.count = 0});

  final String? label;
  final int count;

  Item copyWith({String? label}) =>
      Item(label: label ?? this.label, count: count);
}
''', []);
    });
  });
}
