import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `gesture_detector_without_handler`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = GestureDetectorWithoutHandler();

  group('gesture_detector_without_handler in the analyzer host', () {
    test(
      'a GestureDetector without a handler, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class Card extends StatelessWidget {
  const Card({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(child: Text('open')),
  );
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'GestureDetector'),
          ]);

          final diagnostic = host
              .violationsAmong(host.result.diagnostics)
              .single;
          expect(diagnostic.message, rule.message);
          expect(diagnostic.correctionMessage, rule.howToFix);
        });
      },
    );

    test('nothing for a GestureDetector with a handler', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class Card extends StatelessWidget {
  const Card({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(onTap: () {}, child: Text('open')),
  );
}
''', const []),
      );
    });

    test('a fix that puts the child in the place of the detector', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt('''
import 'package:flutter/material.dart';

class Card extends StatelessWidget {
  const Card({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(child: Text('open')),
  );
}
''');
      });

      expect(fixed, '''
import 'package:flutter/material.dart';

class Card extends StatelessWidget {
  const Card({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Text('open'),
  );
}
''');
    });

    test('nothing in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
class GestureDetector {
  const GestureDetector({this.child});

  final Object? child;
}

const detector = GestureDetector(child: 'a');
''', const []),
      );
    });
  });
}
