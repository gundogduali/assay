import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `parse_of_user_input`: a part of the places
/// of its own-harness tests in the `assay_cli` package.
void main() {
  const rule = ParseOfUserInput();

  group('parse_of_user_input in the analyzer host', () {
    test('an int.parse of the text of a controller and of the parameter of '
        'onChanged, with the message and the how-to-fix text of the '
        'rule', () async {
      const source = r'''
import 'package:flutter/material.dart';

class Amount extends StatelessWidget {
  const Amount({super.key, required this.amount, required this.changed});

  final TextEditingController amount;

  final ValueChanged<int> changed;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('${int.parse(amount.text)}'),
      TextField(onChanged: (text) => changed(int.parse(text))),
    ],
  );
}
''';
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(source, [
          rangeOfText(source, 'int.parse(amount.text)'),
          rangeOfText(source, 'int.parse(text)'),
        ]);

        final diagnostic = host.violationsAmong(host.result.diagnostics).first;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for tryParse, a parse in a try that catches a '
        'FormatException, or onSaved', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(r'''
import 'package:flutter/material.dart';

class Amount extends StatelessWidget {
  const Amount({super.key, required this.amount, required this.changed});

  final TextEditingController amount;

  final ValueChanged<int> changed;

  int read() {
    try {
      return int.parse(amount.text);
    } on FormatException {
      return 0;
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('${int.tryParse(amount.text)}'),
      TextFormField(onSaved: (text) => changed(int.parse(text!))),
    ],
  );
}
''', const []),
      );
    });

    test('nothing in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
class TextEditingController {
  String get text => '';
}

int read(TextEditingController amount) => int.parse(amount.text);
''', const []),
      );
    });
  });
}
