import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `opacity_around_image`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = OpacityAroundImage();

  group('opacity_around_image in the analyzer host', () {
    test(
      'an Opacity whose child is an Image, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class Avatar extends StatelessWidget {
  const Avatar({super.key});

  @override
  Widget build(BuildContext context) =>
      Opacity(opacity: 0.5, child: Image.asset('face.png'));
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'Opacity', inside: 'Opacity('),
          ]);

          final diagnostic = host
              .violationsAmong(host.result.diagnostics)
              .single;
          expect(diagnostic.message, rule.message);
          expect(diagnostic.correctionMessage, rule.howToFix);
        });
      },
    );

    test('nothing for an Opacity of 1, which paints no layer', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class Avatar extends StatelessWidget {
  const Avatar({super.key});

  @override
  Widget build(BuildContext context) =>
      Opacity(opacity: 1, child: Image.asset('face.png'));
}
''', const []),
      );
    });

    test('nothing in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
class Image {
  const Image();
}

class Opacity {
  const Opacity({required this.opacity, this.child});

  final double opacity;

  final Image? child;
}

const faded = Opacity(opacity: 0.5, child: Image());
''', const []),
      );
    });
  });
}
