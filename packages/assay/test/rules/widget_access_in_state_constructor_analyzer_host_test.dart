import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `widget_access_in_state_constructor`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = WidgetAccessInStateConstructor();

  group('widget_access_in_state_constructor in the analyzer host', () {
    test(
      'a read of the widget in the constructor of a state, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class Profile extends StatefulWidget {
  const Profile({super.key, required this.name});

  final String name;

  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  _ProfileState() {
    title = widget.name;
  }

  String title = '';

  @override
  Widget build(BuildContext context) => Text(title);
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'widget', inside: 'widget.name;'),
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
      'nothing for a use in a function literal of the constructor or in initState',
      () async {
        await inAnalyzerHost(
          rule,
          (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class Profile extends StatefulWidget {
  const Profile({super.key, required this.name});

  final String name;

  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  _ProfileState() {
    refresh = () => setState(() => title = widget.name);
  }

  String title = '';

  late final VoidCallback refresh;

  @override
  void initState() {
    super.initState();
    title = widget.name;
  }

  @override
  Widget build(BuildContext context) => Text(title);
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
abstract class State {
  Object get widget;
}

class Screen extends State {
  Screen() {
    seen = widget;
  }

  Object? seen;

  @override
  Object get widget => 'screen';
}
''', const []),
      );
    });
  });
}
