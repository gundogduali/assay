import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `gap_boxes_instead_of_spacing`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = GapBoxesInsteadOfSpacing();

  const source = '''
import 'package:flutter/widgets.dart';

Widget line() => Row(children: [Text('a'), SizedBox(width: 4), Text('b')]);
''';

  group('gap_boxes_instead_of_spacing in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [rangeOfText(source, 'Row')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/widgets.dart';

Widget lines() => Column(children: [
  Row(children: [Text('a'), SizedBox(width: 4), Text('b'), SizedBox(width: 2), Text('c')]),
  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('a'), SizedBox(width: 4), Text('b')]),
]);
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
import 'package:flutter/widgets.dart';

Widget line() => Row(spacing: 4, children: [Text('a'), Text('b')]);
''');
    });
  });
}
