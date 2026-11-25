import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A widget whose `build` returns [built].
String widgetBuilding(String built) =>
    '''
import 'package:flutter/widgets.dart';

class Picture extends StatelessWidget {
  const Picture({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => $built;
}
''';

void main() {
  const rule = ImageWithoutSemantics();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places,
  ) async {
    expect(await violationsOf(rule, source), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('image_without_semantics declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'image_without_semantics');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('image_without_semantics reports', () {
    test('an image with neither a label nor the decorative signal, at its '
        'constructor, with the message and the how-to-fix text of the '
        'rule', () async {
      final source = widgetBuilding("Image.asset('logo.png')");
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'Image.asset')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('the unnamed and the network constructors, an image in a builder, '
        'and one beside a Semantics that does not hold it', () async {
      await expectReported(
        widgetBuilding('''
Column(
        children: [
          const Image(image: AssetImage('a.png')),
          Image.network('https://example.com/b.png', width: 10),
          Builder(builder: (_) => Image.asset('c.png')),
          const Semantics(label: 'Title'),
        ],
      )'''),
        [
          ('Image', 'Image(image'),
          ('Image.network', 'Image.network'),
          ('Image.asset', "Image.asset('c.png')"),
        ],
      );
    });
  });

  group('image_without_semantics is silent for', () {
    test('an image with a label, with excludeFromSemantics true or given any '
        'value, and a label that a wrapper passes on', () async {
      await expectReported(
        widgetBuilding('''
Column(
        children: [
          Image.asset('a.png', semanticLabel: 'Logo'),
          Image.asset('b.png', excludeFromSemantics: true),
          Image.asset('c.png', excludeFromSemantics: label == null),
          Image.asset('d.png', semanticLabel: label),
        ],
      )'''),
        [],
      );
    });

    test('an image that a Semantics or an ExcludeSemantics around it '
        'describes or hides', () async {
      await expectReported(
        widgetBuilding('''
Column(
        children: [
          Semantics(label: 'Logo', child: Image.asset('a.png')),
          ExcludeSemantics(child: Center(child: Image.asset('b.png'))),
        ],
      )'''),
        [],
      );
    });
  });
}
