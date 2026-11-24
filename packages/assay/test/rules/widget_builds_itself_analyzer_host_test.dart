import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `widget_builds_itself`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = WidgetBuildsItself();

  group('widget_builds_itself in the analyzer host', () {
    test(
      'a stateless widget whose build returns itself, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class Badge extends StatelessWidget {
  const Badge({super.key});

  @override
  Widget build(BuildContext context) => const Badge();
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'Badge', inside: '=> const Badge()'),
          ]);

          final diagnostic = host
              .violationsAmong(host.result.diagnostics)
              .single;
          expect(diagnostic.message, rule.message);
          expect(diagnostic.correctionMessage, rule.howToFix);
        });
      },
    );

    test(
      'nothing for a widget that builds itself under a condition or in a callback',
      () async {
        await inAnalyzerHost(
          rule,
          (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class Tree extends StatelessWidget {
  const Tree({super.key, required this.depth});

  final int depth;

  @override
  Widget build(BuildContext context) => depth > 0
      ? Tree(depth: depth - 1)
      : Builder(builder: (context) => const Tree(depth: 0));
}
''', const []),
        );
      },
    );

    test('nothing in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
abstract class StatelessWidget {
  const StatelessWidget();

  Object build(Object context);
}

class Badge extends StatelessWidget {
  const Badge();

  @override
  Object build(Object context) => const Badge();
}
''', const []),
      );
    });
  });
}
