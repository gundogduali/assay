import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `listener_never_removed`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = ListenerNeverRemoved();

  group('listener_never_removed in the analyzer host', () {
    test(
      'a listener added to the controller of the widget and never removed, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class Search extends StatefulWidget {
  const Search({super.key, required this.controller});

  final TextEditingController controller;

  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> {
  final _own = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _own.addListener(() => setState(() {}));
  }

  void _changed() {}

  @override
  Widget build(BuildContext context) => Text('search');
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'widget.controller.addListener(_changed)'),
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
      'nothing for a listener removed in dispose, or added to a controller the state owns',
      () async {
        await inAnalyzerHost(
          rule,
          (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class Search extends StatefulWidget {
  const Search({super.key, required this.controller});

  final TextEditingController controller;

  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> {
  final _own = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _own.addListener(() => setState(() {}));
  }

  void _changed() {}

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _own.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text('search');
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
abstract class Listenable {
  void addListener(void Function() listener);
}

abstract class State {
  Listenable get widget;

  void initState() {
    widget.addListener(() {});
  }
}
''', const []),
      );
    });
  });
}
