import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `text_field_without_value_channel`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = TextFieldWithoutValueChannel();

  group('text_field_without_value_channel in the analyzer host', () {
    test(
      'a TextField without a controller or a callback, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class Signup extends StatelessWidget {
  const Signup({super.key, required this.name});

  final TextEditingController name;

  @override
  Widget build(BuildContext context) => TextField();
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'TextField', inside: 'TextField()'),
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
      'nothing for a text field with a controller, a validator or readOnly',
      () async {
        await inAnalyzerHost(
          rule,
          (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class Signup extends StatelessWidget {
  const Signup({super.key, required this.name});

  final TextEditingController name;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextField(controller: name),
      TextFormField(validator: (text) => null),
      TextField(readOnly: true),
    ],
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
class TextField {
  const TextField();
}

const field = TextField();
''', const []),
      );
    });
  });
}
