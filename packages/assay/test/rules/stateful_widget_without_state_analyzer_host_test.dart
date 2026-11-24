import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `stateful_widget_without_state`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = StatefulWidgetWithoutState();

  group('stateful_widget_without_state in the analyzer host', () {
    test(
      'a stateful widget whose state has a build only, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class Label extends StatefulWidget {
  const Label({super.key, required this.text});

  final String text;

  @override
  State<Label> createState() => _LabelState();
}

class _LabelState extends State<Label> {
  @override
  Widget build(BuildContext context) => Text(widget.text);
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'Label', inside: 'class Label'),
          ]);

          final diagnostic = host
              .violationsAmong(host.result.diagnostics)
              .single;
          expect(diagnostic.message, rule.message);
          expect(diagnostic.correctionMessage, rule.howToFix);
        });
      },
    );

    test('nothing for a state with a field', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class Label extends StatefulWidget {
  const Label({super.key, required this.text});

  final String text;

  @override
  State<Label> createState() => _LabelState();
}

class _LabelState extends State<Label> {
  int _taps = 0;

  @override
  Widget build(BuildContext context) => Text(widget.text);
}
''', const []),
      );
    });

    test('nothing in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
abstract class StatefulWidget {
  const StatefulWidget();

  State createState();
}

abstract class State {}

class Label extends StatefulWidget {
  const Label();

  @override
  State createState() => _LabelState();
}

class _LabelState extends State {}
''', const []),
      );
    });
  });
}
