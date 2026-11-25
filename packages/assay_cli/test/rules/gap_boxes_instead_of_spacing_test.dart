import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A widget whose `build` gives [built], for the sources of the tests.
String widgetBuilding(String built, {String declarations = ''}) =>
    '''
import 'package:flutter/widgets.dart';

const gap = 8.0;

$declarations
class Card extends StatelessWidget {
  const Card({super.key});

  @override
  Widget build(BuildContext context) => $built;
}
''';

void main() {
  const rule = GapBoxesInsteadOfSpacing();

  /// Asserts that the rule reports the widget that builds [built] exactly
  /// at [places], each a text with the text around it that tells it apart.
  Future<void> expectReported(
    String built,
    List<(String, String)> places, {
    String declarations = '',
  }) async {
    final source = widgetBuilding(built, declarations: declarations);
    expect(await violationsOf(rule, source), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('gap_boxes_instead_of_spacing declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is strict, '
        'with a fix and without rule parameters of its own', () {
      expect(rule.name, 'gap_boxes_instead_of_spacing');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix.description, "Use 'spacing'");
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('gap_boxes_instead_of_spacing reports', () {
    test('a column whose children are kept apart by boxes of one height, at '
        'the constructor name, with the message and the how-to-fix text of '
        'the rule', () async {
      final source = widgetBuilding(
        "Column(children: [Text('a'), SizedBox(height: 8), Text('b'), "
        "SizedBox(height: 8), Text('c')])",
      );
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'Column')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a row of widths, one gap between two, a const list, equal sizes '
        'written apart, a constant, a flex with its direction and an '
        'alignment that keeps the free space out', () async {
      await expectReported(
        '''
Column(children: [
  Row(children: [Text('a'), SizedBox(width: 4), Text('b')]),
  const Row(children: [Text('a'), SizedBox(width: gap), Text('b'), SizedBox(width: 8), Text('c')]),
  Flex(direction: Axis.vertical, children: [Text('a'), SizedBox(height: 2), Text('b')]),
  Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text('a'), SizedBox(width: 4.0), Text('b')]),
])''',
        [
          ('Row', 'Row(children: [Text'),
          ('Row', "Row(children: [Text('a'), SizedBox(width: gap)"),
          ('Flex', 'Flex('),
          ('Row', 'Row(mainAxisAlignment'),
        ],
      );
    });
  });

  group('gap_boxes_instead_of_spacing is silent for', () {
    test('gaps of different sizes, a box at the start or the end, two boxes '
        'side by side and a child between two others with no box', () async {
      await expectReported('''
Column(children: [
  Column(children: [Text('a'), SizedBox(height: 8), Text('b'), SizedBox(height: 4), Text('c')]),
  Column(children: [SizedBox(height: 8), Text('a'), SizedBox(height: 8), Text('b')]),
  Column(children: [Text('a'), SizedBox(height: 8), Text('b'), SizedBox(height: 8)]),
  Column(children: [Text('a'), SizedBox(height: 8), SizedBox(height: 8), Text('b'), SizedBox(height: 8), Text('c')]),
  Column(children: [Text('a'), SizedBox(height: 8), Text('b'), Text('c')]),
])''', []);
    });

    test('a box sized along the cross axis, with a child or a key, with a '
        'size that is no constant, or another box', () async {
      await expectReported(
        '''
Column(children: [
  Column(children: [Text('a'), SizedBox(width: 8), Text('b')]),
  Column(children: [Text('a'), SizedBox(height: 8, child: Text('-')), Text('b')]),
  Column(children: [Text('a'), SizedBox(key: Key('g'), height: 8), Text('b')]),
  Column(children: [Text('a'), SizedBox(height: height()), Text('b')]),
  Column(children: [Text('a'), Padding(padding: EdgeInsets.all(0)), Text('b')]),
])''',
        [],
        declarations: 'double height() => 8;',
      );
    });

    test('a spacing already, an alignment that shares out the free space, a '
        'flex whose direction is not written, children with an if, and a '
        'list that is no literal', () async {
      await expectReported(
        '''
Column(children: [
  Column(spacing: 2, children: [Text('a'), SizedBox(height: 8), Text('b')]),
  Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('a'), SizedBox(height: 8), Text('b')]),
  Flex(children: [Text('a'), SizedBox(width: 8), Text('b')]),
  Column(children: [Text('a'), if (true) SizedBox(height: 8), Text('b')]),
  Column(children: parts),
])''',
        [],
        declarations:
            "const parts = [Text('a'), SizedBox(height: 8), Text('b')];",
      );
    });

    test('a flex of the project, which may lay its children out otherwise, '
        'with a spacing parameter or without', () async {
      await expectReported(
        '''
Column(children: [
  Stripe(children: [Text('a'), SizedBox(width: 8), Text('b')]),
  OldRow(children: [Text('a'), SizedBox(width: 8), Text('b')]),
])''',
        [],
        declarations: '''
class Stripe extends Row {
  const Stripe({super.key, super.spacing, super.children});
}

class OldRow extends Flex {
  const OldRow({super.key, super.children});
}
''',
      );
    });
  });

  group("the fix of gap_boxes_instead_of_spacing in assay's engine", () {
    test('deletes the boxes and gives the flex their size as its spacing, '
        'on a line of its own where the children start one', () async {
      expect(
        await fixedSource(rule, '''
import 'package:flutter/widgets.dart';

Widget card() => Column(
  mainAxisAlignment: MainAxisAlignment.start,
  children: [
    Text('a'),
    SizedBox(height: 8),
    Text('b'),
    SizedBox(height: 8.0),
    Text('c'),
  ],
);

Widget line() => Row(children: [Text('a'), SizedBox(width: 4), Text('b')]);
'''),
        '''
import 'package:flutter/widgets.dart';

Widget card() => Column(
  mainAxisAlignment: MainAxisAlignment.start,
  spacing: 8,
  children: [
    Text('a'),
    Text('b'),
    Text('c'),
  ],
);

Widget line() => Row(spacing: 4, children: [Text('a'), Text('b')]);
''',
      );
    });

    test('is not offered where a comment stands at a box', () async {
      const source = '''
import 'package:flutter/widgets.dart';

Widget card() => Column(
  children: [
    Text('a'),
    // The gap below the title.
    SizedBox(height: 8),
    Text('b'),
  ],
);
''';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
