import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `lookup_through_outer_context`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = LookupThroughOuterContext();

  const source = '''
import 'package:flutter/material.dart';

class Page extends StatelessWidget {
  const Page({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: GestureDetector(onTap: () => Scaffold.of(context).openDrawer()),
  );
}
''';

  group('lookup_through_outer_context in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'Scaffold.of(context)'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class Page extends StatelessWidget {
  const Page({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Builder(
      builder: (inner) =>
          GestureDetector(onTap: () => Scaffold.of(inner).openDrawer()),
    ),
  );
}
''', []),
      );
    });
  });
}
