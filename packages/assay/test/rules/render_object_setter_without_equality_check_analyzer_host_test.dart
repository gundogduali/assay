import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `render_object_setter_without_equality_check`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = RenderObjectSetterWithoutEqualityCheck();

  group('render_object_setter_without_equality_check in the analyzer host', () {
    test(
      'a setter of a render object that marks it without a comparison, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class RenderDot extends RenderBox {
  int _color = 0;

  set color(int value) {
    debugPrint('set');
    _color = value;
    markNeedsPaint();
  }
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'color', inside: 'set color('),
          ]);

          final diagnostic = host
              .violationsAmong(host.result.diagnostics)
              .single;
          expect(diagnostic.message, rule.message);
          expect(diagnostic.correctionMessage, rule.howToFix);
        });
      },
    );

    test('nothing for a setter that returns early on an equal value', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class RenderDot extends RenderBox {
  int _color = 0;

  set color(int value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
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
''', const []),
      );
    });
  });
}
