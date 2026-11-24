import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `flexible_outside_flex`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = FlexibleOutsideFlex();

  group('flexible_outside_flex in the analyzer host', () {
    test(
      'an Expanded that is the child of a Center, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class Screen extends StatelessWidget {
  const Screen({super.key});

  @override
  Widget build(BuildContext context) =>
      Center(child: Expanded(child: Text('a')));
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'Expanded', inside: 'Expanded('),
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
      'nothing for an Expanded among the children of a Row, or in a builder',
      () async {
        await inAnalyzerHost(
          rule,
          (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class Screen extends StatelessWidget {
  const Screen({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Row(
      children: [
        Expanded(child: Builder(builder: (context) => Expanded(child: Text('a')))),
      ],
    ),
  );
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
class Flexible {
  const Flexible();
}

class Center {
  const Center({this.child});

  final Flexible? child;
}

const tree = Center(child: Flexible());
''', const []),
      );
    });
  });
}
