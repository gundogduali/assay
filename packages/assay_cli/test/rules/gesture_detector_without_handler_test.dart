import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A widget whose `build` returns [tree], with [declarations] after it.
String screenOf(String tree, {String declarations = ''}) =>
    '''
import 'package:flutter/material.dart';

class Card extends StatelessWidget {
  const Card({super.key, this.onOpen});

  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    return $tree;
  }
}

$declarations
''';

void main() {
  const rule = GestureDetectorWithoutHandler();

  /// A violation that covers [text] within [inside] of the widget that
  /// returns [tree].
  Matcher reportedAt(String tree, String text, {String? inside}) =>
      isViolationOf(
        rule.name,
        rangeOfText(screenOf(tree), text, inside: inside),
      );

  group('gesture_detector_without_handler declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'gesture_detector_without_handler');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.recommended);
      expect(
        rule.fix.description,
        'Replace the GestureDetector with its child',
      );
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('gesture_detector_without_handler reports', () {
    test('a GestureDetector with a child only, at the name of its '
        'constructor, with the message and the how-to-fix text of the '
        'rule', () async {
      const tree = "GestureDetector(child: Text('open'))";
      final violations = await violationsOf(rule, screenOf(tree));

      expect(violations, [reportedAt(tree, 'GestureDetector')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a GestureDetector whose handlers are the literal null, one with '
        'a behavior only, and one with no argument', () async {
      const tree = '''
Column(
      children: [
        GestureDetector(onTap: null, onLongPress: (null), child: Text('a')),
        GestureDetector(behavior: HitTestBehavior.opaque, child: Text('b')),
        GestureDetector(),
      ],
    )''';

      expect(await violationsOf(rule, screenOf(tree)), [
        reportedAt(tree, 'GestureDetector', inside: 'GestureDetector(onTap'),
        reportedAt(tree, 'GestureDetector', inside: 'GestureDetector(beh'),
        reportedAt(tree, 'GestureDetector', inside: 'GestureDetector()'),
      ]);
    });
  });

  group('gesture_detector_without_handler does not report', () {
    test('a GestureDetector with any handler, one that may be null '
        'included', () async {
      expect(
        await violationsOf(
          rule,
          screenOf('''
Column(
      children: [
        GestureDetector(onTap: () {}, child: Text('a')),
        GestureDetector(onDoubleTap: onOpen, child: Text('b')),
        GestureDetector(onLongPress: onOpen),
      ],
    )'''),
        ),
        isEmpty,
      );
    });

    test('a widget of a class of the project that extends GestureDetector, '
        'and another widget without a handler', () async {
      expect(
        await violationsOf(
          rule,
          screenOf(
            "Column(children: [Tap(child: Text('a')), Center()])",
            declarations: '''
class Tap extends GestureDetector {
  const Tap({super.key, super.child}) : super(onTap: _tapped);

  static void _tapped() {}
}
''',
          ),
        ),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
class GestureDetector {
  const GestureDetector({this.child});

  final Object? child;
}

const detector = GestureDetector(child: 'a');
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });

  group("the fix of gesture_detector_without_handler in assay's engine", () {
    test('puts the child of the detector in its place', () async {
      expect(
        await fixedSource(
          rule,
          screenOf('''
Center(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        child: Text('open'),
      ),
    )'''),
        ),
        screenOf('''
Center(
      child: Text('open'),
    )'''),
      );
    });

    test('is not offered for a detector without a child, or whose child is '
        'the literal null', () async {
      final source = screenOf('''
Column(
      children: [GestureDetector(), GestureDetector(child: null)],
    )''');

      expect(await violationsOf(rule, source), hasLength(2));
      expect(await fixedSource(rule, source), source);
    });
  });
}
