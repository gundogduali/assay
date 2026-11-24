import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `media_query_of_for_one_property`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = MediaQueryOfForOneProperty();

  group('media_query_of_for_one_property in the analyzer host', () {
    test(
      'MediaQuery.of(context).size, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class Banner extends StatelessWidget {
  const Banner({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    return SizedBox(width: width);
  }
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'MediaQuery.of(context).size'),
          ]);

          final diagnostic = host
              .violationsAmong(host.result.diagnostics)
              .single;
          expect(diagnostic.message, rule.message);
          expect(diagnostic.correctionMessage, rule.howToFix);
        });
      },
    );

    test('nothing for the method of the property', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class Banner extends StatelessWidget {
  const Banner({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return SizedBox(width: width);
  }
}
''', const []),
      );
    });

    test('a fix that calls the method of the property', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt('''
import 'package:flutter/material.dart';

class Banner extends StatelessWidget {
  const Banner({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    return SizedBox(width: width);
  }
}
''');
      });

      expect(fixed, '''
import 'package:flutter/material.dart';

class Banner extends StatelessWidget {
  const Banner({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return SizedBox(width: width);
  }
}
''');
    });

    test('nothing in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
class MediaQuery {
  const MediaQuery(this.size);

  final int size;

  static MediaQuery of(Object context) => const MediaQuery(1);

  static int sizeOf(Object context) => 1;
}

int width(Object context) => MediaQuery.of(context).size;
''', const []),
      );
    });
  });
}
