import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A widget whose `build` returns [tree].
String screenOf(String tree) =>
    '''
import 'package:flutter/material.dart';

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.faded});

  final double faded;

  @override
  Widget build(BuildContext context) {
    return $tree;
  }
}
''';

void main() {
  const rule = OpacityAroundImage();

  /// A violation that covers [text] within [inside] of the widget that
  /// returns [tree].
  Matcher reportedAt(String tree, String text, {String? inside}) =>
      isViolationOf(
        rule.name,
        rangeOfText(screenOf(tree), text, inside: inside),
      );

  group('opacity_around_image declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'opacity_around_image');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.recommended);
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

  group('opacity_around_image reports', () {
    test('an Opacity whose child is an Image, at the name of its '
        'constructor, with the message and the how-to-fix text of the '
        'rule', () async {
      const tree =
          "Opacity(opacity: 0.5, child: Image.asset('assets/face.png'))";
      final violations = await violationsOf(rule, screenOf(tree));

      expect(violations, [reportedAt(tree, 'Opacity')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an Opacity of a value of the widget around an Image by its other '
        'constructors', () async {
      const tree = '''
Column(
      children: [
        Opacity(opacity: faded, child: Image.network('https://a.b/c.png')),
        Opacity(
          opacity: faded,
          child: (Image(image: const AssetImage('d.png'))),
        ),
      ],
    )''';

      expect(await violationsOf(rule, screenOf(tree)), [
        reportedAt(tree, 'Opacity', inside: 'Opacity(opacity: faded, child'),
        reportedAt(tree, 'Opacity', inside: 'Opacity(\n'),
      ]);
    });
  });

  group('opacity_around_image does not report', () {
    test('an Opacity of 0 or 1, which paints no layer', () async {
      expect(
        await violationsOf(
          rule,
          screenOf('''
Column(
      children: [
        Opacity(opacity: 0, child: Image.asset('a.png')),
        Opacity(opacity: 1.0, child: Image.asset('b.png')),
      ],
    )'''),
        ),
        isEmpty,
      );
    });

    test('an Opacity around another widget, or around an Image that is not '
        'its child itself', () async {
      expect(
        await violationsOf(
          rule,
          screenOf('''
Column(
      children: [
        Opacity(opacity: faded, child: Text('a')),
        Opacity(
          opacity: faded,
          child: Center(child: Image.asset('b.png')),
        ),
        Image.asset('c.png', opacity: const AlwaysStoppedAnimation(0.5)),
      ],
    )'''),
        ),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
class Image {
  const Image();
}

class Opacity {
  const Opacity({required this.opacity, this.child});

  final double opacity;

  final Image? child;
}

const faded = Opacity(opacity: 0.5, child: Image());
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
