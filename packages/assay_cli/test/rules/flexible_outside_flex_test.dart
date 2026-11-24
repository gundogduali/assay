import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A widget whose `build` returns [tree], with [declarations] after it.
String screenOf(String tree, {String declarations = ''}) =>
    '''
import 'package:flutter/material.dart';

class Screen extends StatelessWidget {
  const Screen({super.key, required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    return $tree;
  }
}

$declarations
''';

void main() {
  const rule = FlexibleOutsideFlex();

  /// The violations of the rule in a widget whose build returns [tree].
  Future<List<ResultViolation>> violationsIn(
    String tree, {
    String declarations = '',
  }) => violationsOf(rule, screenOf(tree, declarations: declarations));

  /// A violation at the [occurrence]th [text] of the widget that returns
  /// [tree].
  Matcher reportedAt(
    String tree,
    String text, {
    int occurrence = 0,
    String declarations = '',
  }) => isViolationOf(
    rule.name,
    rangeOfText(
      screenOf(tree, declarations: declarations),
      text,
      occurrence: occurrence,
    ),
  );

  group('flexible_outside_flex declares', () {
    test('that it is a blocking Flutter rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'flexible_outside_flex');
      expect(rule.tier, Tier.blocking);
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

  group('flexible_outside_flex reports', () {
    test('an Expanded that is the child of a Padding, at the name of its '
        'constructor, with the message and the how-to-fix text of the '
        'rule', () async {
      const tree =
          'Padding(padding: const EdgeInsets.all(8), '
          "child: Expanded(child: Text('a')))";
      final violations = await violationsIn(tree);

      expect(violations, [reportedAt(tree, 'Expanded')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a Flexible or an Expanded as the child of a Center, a SizedBox '
        'and an Opacity, and among the children of a Stack, a Wrap and a '
        'list', () async {
      const tree = '''
Column(
      children: [
        Center(child: Flexible(child: Text('a'))),
        SizedBox(child: Expanded(child: Text('b'))),
        Opacity(opacity: 0.5, child: Expanded(child: Text('c'))),
        Stack(children: [Text('d'), Expanded(child: Text('e'))]),
        Wrap(children: [Flexible(child: Text('f'))]),
        ListView(children: [Expanded(child: Text('g'))]),
        SingleChildScrollView(child: Expanded(child: Text('h'))),
      ],
    )''';

      expect(await violationsIn(tree), [
        reportedAt(tree, 'Flexible'),
        reportedAt(tree, 'Expanded'),
        reportedAt(tree, 'Expanded', occurrence: 1),
        reportedAt(tree, 'Expanded', occurrence: 2),
        reportedAt(tree, 'Flexible', occurrence: 1),
        reportedAt(tree, 'Expanded', occurrence: 3),
        reportedAt(tree, 'Expanded', occurrence: 4),
      ]);
    });

    test('an Expanded that reaches the children of a Stack through an if '
        'element, a for element and a conditional expression', () async {
      const tree = '''
Stack(
      children: [
        if (wide) Expanded(child: Text('a')),
        for (final word in ['b']) Expanded(child: Text(word)),
        wide ? Expanded(child: Text('c')) : Text('d'),
      ],
    )''';

      expect(await violationsIn(tree), [
        reportedAt(tree, 'Expanded'),
        reportedAt(tree, 'Expanded', occurrence: 1),
        reportedAt(tree, 'Expanded', occurrence: 2),
      ]);
    });

    test('a widget of a class of the project that extends Flexible', () async {
      const tree = "Center(child: Stretch(child: Text('a')))";
      const declarations = '''
class Stretch extends Flexible {
  const Stretch({super.key, required super.child});
}
''';

      expect(await violationsIn(tree, declarations: declarations), [
        reportedAt(tree, 'Stretch', declarations: declarations),
      ]);
    });
  });

  group('flexible_outside_flex does not report', () {
    test('a Flexible or an Expanded among the children of a Row, a Column '
        'and a Flex', () async {
      expect(
        await violationsIn('''
Column(
      children: [
        Row(children: [Expanded(child: Text('a'))]),
        Flex(children: [Flexible(child: Text('b'))]),
        Expanded(child: Text('c')),
      ],
    )'''),
        isEmpty,
      );
    });

    test('a Flexible in a widget of the project, which may build a Row '
        'around its child', () async {
      expect(
        await violationsIn(
          "Line(child: Expanded(child: Text('a')))",
          declarations: '''
class Line extends StatelessWidget {
  const Line({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Row(children: [child]);
}
''',
        ),
        isEmpty,
      );
    });

    test('a Flexible that a builder callback, a variable or a function '
        'gives, whose parent is not certain', () async {
      expect(
        await violationsIn(
          '''
Center(
      child: Builder(builder: (context) => Expanded(child: Text('a'))),
    )''',
          declarations: '''
Widget stretched() => Expanded(child: Text('b'));

Widget framed() {
  final stretch = Expanded(child: Text('c'));
  return Center(child: Row(children: [stretch, stretched()]));
}
''',
        ),
        isEmpty,
      );
    });

    test('a Flexible as the child of a widget that does not lay out a '
        'child itself, such as a GestureDetector or a Container', () async {
      expect(
        await violationsIn('''
Row(
      children: [
        GestureDetector(child: Expanded(child: Text('a'))),
        Container(child: Expanded(child: Text('b'))),
      ],
    )'''),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
class Widget {
  const Widget();
}

class Flexible extends Widget {
  const Flexible({required this.child});

  final Widget child;
}

class Center extends Widget {
  const Center({required this.child});

  final Widget child;
}

Widget tree() => Center(child: Flexible(child: Widget()));
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
