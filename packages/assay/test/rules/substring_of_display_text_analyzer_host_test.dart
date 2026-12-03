import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `substring_of_display_text`: a part of the
/// places of its own-harness tests in the `assay_cli` package.
void main() {
  const rule = SubstringOfDisplayText();

  group('substring_of_display_text in the analyzer host', () {
    test('a substring and an index read that a Text shows, each with its '
        'message and how-to-fix text', () async {
      const source = r'''
import 'package:flutter/material.dart';

class Card extends StatelessWidget {
  const Card({super.key, required this.name, required this.title});

  final String name;

  final String title;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('${title.substring(0, 20)}...'),
      Text(name[0].toUpperCase()),
    ],
  );
}
''';
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(source, [
          rangeOfText(source, 'title.substring(0, 20)'),
          rangeOfText(source, 'name[0]'),
        ]);

        final [cut, index] = host.violationsAmong(host.result.diagnostics);
        expect(cut.message, rule.message);
        expect(cut.correctionMessage, rule.howToFix);
        expect(
          index.message,
          'This index reads one UTF-16 code unit of text shown on screen, '
          'which can be half an emoji or a letter without its combining '
          'mark.',
        );
        expect(
          index.correctionMessage,
          "Read the text by characters, such as 'name.characters.first'; "
          "Flutter's widgets library exports package:characters.",
        );
      });
    });

    test('nothing for a whole string or a cut kept in a local first', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/widgets.dart';

Widget initial(String name) {
  final first = name.substring(0, 1);
  return Column(children: [Text(name), Text(first)]);
}
''', []),
      );
    });
  });
}
