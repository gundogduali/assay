import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `lifecycle_super_call_order`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = LifecycleSuperCallOrder();

  group('lifecycle_super_call_order in the analyzer host', () {
    test(
      'a super.initState() after another statement, with the message and the how-to-fix text of the '
      'rule',
      () async {
        const source = '''
import 'package:flutter/material.dart';

class Clock extends StatefulWidget {
  const Clock({super.key});

  @override
  State<Clock> createState() => _ClockState();
}

class _ClockState extends State<Clock> {
  int _ticks = 0;

  @override
  void initState() {
    _ticks = 1;
    super.initState();
  }

  @override
  Widget build(BuildContext context) => Text('clock');
}
''';
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, 'super.initState();'),
          ]);

          final diagnostic = host
              .violationsAmong(host.result.diagnostics)
              .single;
          expect(diagnostic.message, rule.message);
          expect(diagnostic.correctionMessage, rule.howToFix);
        });
      },
    );

    test('nothing for a super.initState() that comes first', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/material.dart';

class Clock extends StatefulWidget {
  const Clock({super.key});

  @override
  State<Clock> createState() => _ClockState();
}

class _ClockState extends State<Clock> {
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    _ticks = 1;
  }

  @override
  Widget build(BuildContext context) => Text('clock');
}
''', const []),
      );
    });

    test('a fix that moves super.initState() to the start', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt('''
import 'package:flutter/material.dart';

class Clock extends StatefulWidget {
  const Clock({super.key});

  @override
  State<Clock> createState() => _ClockState();
}

class _ClockState extends State<Clock> {
  int _ticks = 0;

  @override
  void initState() {
    _ticks = 1;
    super.initState();
  }

  @override
  Widget build(BuildContext context) => Text('clock');
}
''');
      });

      expect(fixed, '''
import 'package:flutter/material.dart';

class Clock extends StatefulWidget {
  const Clock({super.key});

  @override
  State<Clock> createState() => _ClockState();
}

class _ClockState extends State<Clock> {
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    _ticks = 1;
  }

  @override
  Widget build(BuildContext context) => Text('clock');
}
''');
    });

    test('nothing in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
class State {
  void initState() {}
}

class Screen extends State {
  int count = 0;

  @override
  void initState() {
    count = 1;
    super.initState();
  }
}
''', const []),
      );
    });
  });
}
