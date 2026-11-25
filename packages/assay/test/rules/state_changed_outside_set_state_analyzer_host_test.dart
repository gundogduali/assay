import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `state_changed_outside_set_state`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = StateChangedOutsideSetState();

  const source = r'''
import 'package:flutter/widgets.dart';

class Counter extends StatefulWidget {
  const Counter({super.key});

  @override
  State<Counter> createState() => _CounterState();
}

class _CounterState extends State<Counter> {
  int _count = 0;

  void _add() {
    _count++;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Text('$_count');
}
''';

  group('state_changed_outside_set_state in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'setState(() {})'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(r'''
import 'package:flutter/widgets.dart';

class Counter extends StatefulWidget {
  const Counter({super.key});

  @override
  State<Counter> createState() => _CounterState();
}

class _CounterState extends State<Counter> {
  int _count = 0;

  void _listen(ValueNotifier<int> notifier) {
    notifier.addListener(() => setState(() {}));
  }

  void _add() => setState(() => _count++);

  @override
  Widget build(BuildContext context) => Text('$_count');
}
''', []),
      );
    });
  });
}
