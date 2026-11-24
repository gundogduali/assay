import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A render object widget with the [members], beside a render object that
/// has a setter for `color` and `radius` and a final `label`.
String widgetWith(String members) =>
    '''
import 'package:flutter/material.dart';

class RenderDot extends RenderBox {
  RenderDot({required int color, double radius = 1, this.label = ''})
    : _color = color,
      _radius = radius;

  final String label;

  int _color;
  int get color => _color;
  set color(int value) {
    _color = value;
    markNeedsPaint();
  }

  double _radius;
  double get radius => _radius;
  set radius(double value) {
    _radius = value;
    markNeedsLayout();
  }
}

class Dot extends LeafRenderObjectWidget {
  const Dot({super.key, required this.color, this.radius = 1});

  final int color;

  final double radius;

$members
}
''';

void main() {
  const rule = UpdateRenderObjectMissesProperty();

  /// A violation that covers [text] within [inside] of the widget with
  /// [members].
  Matcher reportedAt(String members, String text, {String? inside}) =>
      isViolationOf(
        rule.name,
        rangeOfText(widgetWith(members), text, inside: inside),
      );

  group('update_render_object_misses_property declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'update_render_object_misses_property');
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

  group('update_render_object_misses_property reports', () {
    test('a named argument of the render object that updateRenderObject '
        'does not set, at the argument, with the message and the how-to-fix '
        'text of the rule', () async {
      const members = '''
  @override
  RenderDot createRenderObject(BuildContext context) =>
      RenderDot(color: color, radius: radius);

  @override
  void updateRenderObject(BuildContext context, RenderDot renderObject) {
    renderObject.color = color;
  }
''';
      final violations = await violationsOf(rule, widgetWith(members));

      expect(violations, [
        reportedAt(members, 'radius: radius', inside: 'radius: radius)'),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test(
      'every property where the widget declares no updateRenderObject, '
      'given by a named argument, in a cascade and on a local variable',
      () async {
        const members = '''
  @override
  RenderDot createRenderObject(BuildContext context) {
    final dot = RenderDot(color: color);
    dot.radius = this.radius;
    return dot;
  }
''';
        const cascade = '''
  @override
  RenderDot createRenderObject(BuildContext context) =>
      RenderDot(color: 0)..radius = radius;
''';

        expect(await violationsOf(rule, widgetWith(members)), [
          reportedAt(members, 'color: color', inside: '(color: color)'),
          reportedAt(members, 'dot.radius = this.radius'),
        ]);
        expect(await violationsOf(rule, widgetWith(cascade)), [
          reportedAt(cascade, '..radius = radius'),
        ]);
      },
    );
  });

  group('update_render_object_misses_property does not report', () {
    test('properties that updateRenderObject sets directly, in a cascade, '
        'through a cast and on a local variable', () async {
      expect(
        await violationsOf(
          rule,
          widgetWith('''
  @override
  RenderDot createRenderObject(BuildContext context) =>
      RenderDot(color: color, radius: radius);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as RenderDot)..color = color;
    final dot = renderObject as RenderDot;
    dot.radius = radius;
  }
'''),
        ),
        isEmpty,
      );
    });

    test('a property without a setter, and a value that reads neither the '
        'widget nor the context', () async {
      expect(
        await violationsOf(
          rule,
          widgetWith(r'''
  static const _start = 4.0;

  @override
  RenderDot createRenderObject(BuildContext context) =>
      RenderDot(color: color, radius: _start, label: 'dot $color');

  @override
  void updateRenderObject(BuildContext context, RenderDot renderObject) {
    renderObject.color = color;
  }
'''),
        ),
        isEmpty,
      );
    });

    test('an updateRenderObject that hands the render object on or calls '
        'the one it inherits', () async {
      for (final update in [
        '_apply(renderObject);',
        'super.updateRenderObject(context, renderObject);',
      ]) {
        expect(
          await violationsOf(
            rule,
            widgetWith('''
  @override
  RenderDot createRenderObject(BuildContext context) =>
      RenderDot(color: color, radius: radius);

  void _apply(RenderDot dot) => dot
    ..color = color
    ..radius = radius;

  @override
  void updateRenderObject(BuildContext context, RenderDot renderObject) {
    $update
  }
'''),
          ),
          isEmpty,
          reason: update,
        );
      }
    });

    test('a widget without updateRenderObject that extends a widget of the '
        'project that declares one', () async {
      expect(
        await violationsOf(
          rule,
          widgetWith('''
  @override
  RenderDot createRenderObject(BuildContext context) =>
      RenderDot(color: color, radius: radius);

  @override
  void updateRenderObject(BuildContext context, RenderDot renderObject) {
    renderObject
      ..color = color
      ..radius = radius;
  }
}

class BigDot extends Dot {
  const BigDot({super.key, required super.color}) : super(radius: 8);

  @override
  RenderDot createRenderObject(BuildContext context) =>
      RenderDot(color: color, radius: radius);
'''),
        ),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
class RenderThing {
  RenderThing({required this.size});

  int size;
}

abstract class RenderObjectWidget {
  const RenderObjectWidget();

  RenderThing createRenderObject(Object context);
}

class Thing extends RenderObjectWidget {
  const Thing(this.size);

  final int size;

  @override
  RenderThing createRenderObject(Object context) => RenderThing(size: size);
}
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
