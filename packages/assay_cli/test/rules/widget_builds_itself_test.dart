import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = WidgetBuildsItself();

  /// A violation at [text] of [source], within [inside] where it is given.
  Matcher reportedAt(String source, String text, {String? inside}) =>
      isViolationOf(rule.name, rangeOfText(source, text, inside: inside));

  group('widget_builds_itself declares', () {
    test('that it is a blocking Flutter rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'widget_builds_itself');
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

  group('widget_builds_itself reports', () {
    test('a stateless widget whose build returns the widget itself, at the '
        'name of the constructor, with the message and the how-to-fix text '
        'of the rule', () async {
      const source = '''
import 'package:flutter/material.dart';

class Badge extends StatelessWidget {
  const Badge({super.key});

  @override
  Widget build(BuildContext context) => const Badge();
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        reportedAt(source, 'Badge', inside: '=> const Badge()'),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a state whose build creates its widget inside the tree it '
        'returns, and a generic widget that builds itself with another '
        'type argument', () async {
      const source = '''
import 'package:flutter/material.dart';

class Counter extends StatefulWidget {
  const Counter({super.key});

  @override
  State<Counter> createState() => _CounterState();
}

class _CounterState extends State<Counter> {
  @override
  Widget build(BuildContext context) {
    final label = Text('count');
    return Column(children: [label, Center(child: Counter())]);
  }
}

class Cell<T> extends StatelessWidget {
  const Cell({super.key});

  @override
  Widget build(BuildContext context) => Center(child: Cell<int>());
}
''';

      expect(await violationsOf(rule, source), [
        reportedAt(source, 'Counter', inside: 'child: Counter()'),
        reportedAt(source, 'Cell<int>'),
      ]);
    });
  });

  group('widget_builds_itself does not report', () {
    test('a widget that builds a smaller one of itself under an if, a '
        'conditional expression, a switch, a loop, a for element, the '
        'right side of && and ?? and after an if that returns', () async {
      expect(
        await violationsOf(rule, '''
import 'package:flutter/material.dart';

class Tree extends StatelessWidget {
  const Tree({super.key, required this.depth, this.children = const []});

  final int depth;

  final List<Tree> children;

  @override
  Widget build(BuildContext context) {
    if (depth > 3) return Tree(depth: depth - 1);
    final nested = depth > 2 ? Tree(depth: depth - 1) : null;
    final picked = switch (depth) {
      2 => Tree(depth: 1),
      _ => null,
    };
    final rows = <Widget>[];
    for (final child in children) {
      rows.add(Tree(depth: child.depth));
    }
    final shown = depth > 1 && Tree(depth: 0).depth == 0;
    final fallback = nested ?? Tree(depth: 0);
    if (depth == 0) return Text('leaf');
    return Column(
      children: [
        for (final child in children) Tree(depth: child.depth),
        ?picked,
        fallback,
        if (shown) Text('shown'),
        Tree(depth: depth - 1),
      ],
    );
  }
}
'''),
        isEmpty,
      );
    });

    test('a widget created inside a builder or the callback of an event in '
        'its own build', () async {
      expect(
        await violationsOf(rule, '''
import 'package:flutter/material.dart';

class Page extends StatelessWidget {
  const Page({super.key});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => open(context, (context) => const Page()),
      child: Builder(builder: (context) => Text('page')),
    );
  }
}

void open(BuildContext context, WidgetBuilder builder) {}
'''),
        isEmpty,
      );
    });

    test('a widget created in another method than build, and another widget '
        'class built in a build', () async {
      expect(
        await violationsOf(rule, '''
import 'package:flutter/material.dart';

class Badge extends StatelessWidget {
  const Badge({super.key});

  Badge copy() => const Badge();

  @override
  Widget build(BuildContext context) => const Label();
}

class Label extends StatelessWidget {
  const Label({super.key});

  @override
  Widget build(BuildContext context) => const Badge();
}
'''),
        isEmpty,
      );
    });

    test('a class that is no widget and no state, with a build of its '
        'own', () async {
      expect(
        await violationsOf(rule, '''
class Builder {
  const Builder();

  Builder build() => const Builder();
}
'''),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
abstract class StatelessWidget {
  const StatelessWidget();

  StatelessWidget build(Object context);
}

class Badge extends StatelessWidget {
  const Badge();

  @override
  StatelessWidget build(Object context) => const Badge();
}
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
