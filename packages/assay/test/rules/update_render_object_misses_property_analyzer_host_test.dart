import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `update_render_object_misses_property`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = UpdateRenderObjectMissesProperty();

  group('update_render_object_misses_property in the analyzer host', () {
    test(
      'a property that updateRenderObject does not set, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class RenderDot extends RenderBox {
  RenderDot({required int color, double radius = 1})
    : _color = color,
      _radius = radius;

  int _color;
  set color(int value) {
    _color = value;
    markNeedsPaint();
  }

  double _radius;
  set radius(double value) {
    _radius = value;
    markNeedsLayout();
  }
}

class Dot extends LeafRenderObjectWidget {
  const Dot({super.key, required this.color, this.radius = 1});

  final int color;

  final double radius;

  @override
  RenderDot createRenderObject(BuildContext context) =>
      RenderDot(color: color, radius: radius);

  @override
  void updateRenderObject(BuildContext context, RenderDot renderObject) {
    renderObject.color = color;
  }
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'radius: radius', inside: 'radius: radius)'),
          ]);

          final diagnostic = host
              .violationsAmong(host.result.diagnostics)
              .single;
          expect(diagnostic.message, rule.message);
          expect(diagnostic.correctionMessage, rule.howToFix);
        });
      },
    );

    test('nothing where updateRenderObject sets every property', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class RenderDot extends RenderBox {
  RenderDot({required int color, double radius = 1})
    : _color = color,
      _radius = radius;

  int _color;
  set color(int value) {
    _color = value;
    markNeedsPaint();
  }

  double _radius;
  set radius(double value) {
    _radius = value;
    markNeedsLayout();
  }
}

class Dot extends LeafRenderObjectWidget {
  const Dot({super.key, required this.color, this.radius = 1});

  final int color;

  final double radius;

  @override
  RenderDot createRenderObject(BuildContext context) =>
      RenderDot(color: color, radius: radius);

  @override
  void updateRenderObject(BuildContext context, RenderDot renderObject) {
    renderObject.color = color;
    renderObject.radius = radius;
  }
}
''', const []),
      );
    });

    test('nothing in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
class RenderThing {
  RenderThing({required this.size});

  int size;
}

class Thing {
  const Thing(this.size);

  final int size;

  RenderThing createRenderObject(Object context) => RenderThing(size: size);
}
''', const []),
      );
    });
  });
}
