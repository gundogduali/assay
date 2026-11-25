import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `image_without_semantics`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = ImageWithoutSemantics();

  const source = '''
import 'package:flutter/widgets.dart';

class Logo extends StatelessWidget {
  const Logo({super.key});

  @override
  Widget build(BuildContext context) => Image.asset('logo.png');
}
''';

  group('image_without_semantics in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) =>
            host.assertViolations(source, [rangeOfText(source, 'Image.asset')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/widgets.dart';

class Logo extends StatelessWidget {
  const Logo({super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Image.asset('a.png', excludeFromSemantics: true),
      Image.asset('b.png', semanticLabel: 'Logo'),
    ],
  );
}
''', []),
      );
    });
  });
}
