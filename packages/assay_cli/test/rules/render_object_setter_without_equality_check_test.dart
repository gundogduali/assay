import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A render object with the fields `_color` and `_radius` and the
/// [members].
String renderObjectWith(String members) =>
    '''
import 'package:flutter/material.dart';

class RenderDot extends RenderBox {
  int _color = 0;

  double _radius = 1;

  bool _visible = true;
$members
}
''';

void main() {
  const rule = RenderObjectSetterWithoutEqualityCheck();

  /// A violation that covers the name of the setter [setter] of the render
  /// object with [members].
  Matcher reportedAt(String members, String setter) => isViolationOf(
    rule.name,
    rangeOfText(renderObjectWith(members), setter, inside: 'set $setter('),
  );

  group('render_object_setter_without_equality_check declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is '
        'strict, without a fix and without rule parameters of its own', () {
      expect(rule.name, 'render_object_setter_without_equality_check');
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

  group('render_object_setter_without_equality_check reports', () {
    test(
      'a setter that marks the render object without a comparison, at '
      'its name, with the message and the how-to-fix text of the rule',
      () async {
        const members = '''
  set color(int value) {
    _color = value;
    markNeedsPaint();
  }
''';
        final violations = await violationsOf(rule, renderObjectWith(members));

        expect(violations, [reportedAt(members, 'color')]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test('a setter whose comparison reads another field or not the '
        'parameter, and one whose early return does not leave', () async {
      const members = '''
  set color(int value) {
    if (!_visible) return;
    _color = value;
    this.markNeedsLayout();
  }

  set radius(double value) {
    if (_radius == 0) return;
    _radius = value;
    markNeedsLayout();
  }

  set visible(bool value) {
    if (value == _visible) {
      debugPrint('same');
    }
    _visible = value;
    markNeedsSemanticsUpdate();
  }
''';

      expect(await violationsOf(rule, renderObjectWith(members)), [
        reportedAt(members, 'color'),
        reportedAt(members, 'radius'),
        reportedAt(members, 'visible'),
      ]);
    });
  });

  group('render_object_setter_without_equality_check does not report', () {
    test('a setter that returns early on an equal value, or marks only '
        'where the value differs, compared either way', () async {
      expect(
        await violationsOf(
          rule,
          renderObjectWith('''
  set color(int value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  set radius(double value) {
    if (_radius != value) {
      _radius = value;
      markNeedsLayout();
    }
  }

  set visible(bool value) {
    if (identical(_visible, value)) {
      return;
    }
    _visible = value;
    markNeedsPaint();
  }
'''),
        ),
        isEmpty,
      );
    });

    test('a setter that marks nothing or assigns no field, and a setter of '
        'a class that is no render object', () async {
      expect(
        await violationsOf(
          rule,
          renderObjectWith(r'''
  set color(int value) {
    _color = value;
  }

  set shade(int value) {
    debugPrint('$value');
    markNeedsPaint();
  }
}

class Painter {
  int _color = 0;

  set color(int value) {
    _color = value;
    debugPrint('$_color');
  }
'''),
        ),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
abstract class RenderObject {
  void markNeedsPaint() {}
}

class RenderDot extends RenderObject {
  int _color = 0;

  set color(int value) {
    _color = value;
    markNeedsPaint();
  }
}
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
