import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A stateful counter whose state has the fields `_count`, `_items` and
/// `_form` and holds the [members] besides.
String counterWith(String members) =>
    '''
import 'package:flutter/widgets.dart';

class Form {
  String name = '';
}

class Counter extends StatefulWidget {
  const Counter({super.key});

  @override
  State<Counter> createState() => _CounterState();
}

class _CounterState extends State<Counter> {
  int _count = 0;
  final List<int> _items = [];
  final Form _form = Form();

$members

  @override
  Widget build(BuildContext context) => Text('\$_count \$_items \${_form.name}');
}
''';

void main() {
  const rule = StateChangedOutsideSetState();

  /// Asserts that the rule reports the counter with [members] exactly at
  /// [places], each a text with the text around it that tells it apart.
  Future<void> expectReported(
    String members,
    List<(String, String)> places,
  ) async {
    final source = counterWith(members);
    expect(await violationsOf(rule, source), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('state_changed_outside_set_state declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'state_changed_outside_set_state');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('state_changed_outside_set_state reports', () {
    test('an empty setState right after an increment of a field, at the '
        'call, with the message and the how-to-fix text of the rule', () async {
      final source = counterWith('''
  void _add() {
    _count++;
    setState(() {});
  }
''');
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'setState(() {})')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an assignment, one through this, an index and a member of a '
        'field, an awaited value, a guard of mounted and a callback with a '
        'comment only', () async {
      await expectReported(
        '''
  Future<int> _load() async => 1;

  void _reset() {
    this._count = 0;
    setState(() {});
  }

  void _first() {
    _items[0] = 1;
    setState(() {});
  }

  void _rename(String name) {
    _form.name = name;
    setState(() {
      // Rebuild with the new name.
    });
  }

  Future<void> _refresh() async {
    _count = await _load();
    if (mounted) setState(() {});
  }

  void _less() {
    --_count;
    if (mounted) {
      setState(() {});
    }
  }
''',
        [
          ('setState(() {})', 'setState(() {});\n  }\n\n  void _first'),
          ('setState(() {})', 'setState(() {});\n  }\n\n  void _rename'),
          (
            'setState(() {\n      // Rebuild with the new name.\n    })',
            'setState(() {\n      // Rebuild with the new name.\n    })',
          ),
          ('setState(() {})', 'setState(() {});\n  }\n\n  void _less'),
          ('setState(() {})', 'setState(() {});\n    }'),
        ],
      );
    });
  });

  group('state_changed_outside_set_state is silent for', () {
    test('an empty setState of a listener, with nothing changed before it, '
        'and one after a change of a local or a call', () async {
      await expectReported('''
  void _listen(ValueNotifier<int> notifier) {
    notifier.addListener(() => setState(() {}));
    notifier.addListener(() {
      setState(() {});
    });
  }

  void _local() {
    var shown = _count;
    shown++;
    setState(() {});
  }

  void _call() {
    _items.add(1);
    setState(() {});
  }
''', []);
    });

    test('a setState whose callback makes the change, a change that does '
        'not stand right before it, and a guard with an else', () async {
      await expectReported('''
  void _add() {
    setState(() => _count++);
    setState(() {
      _count++;
    });
  }

  void _apart() {
    _count++;
    print(_count);
    setState(() {});
  }

  void _guarded() {
    _count++;
    if (mounted) {
      setState(() {});
    } else {
      print('gone');
    }
  }
''', []);
    });

    test(
      'a setState of another object, which is no call on the state',
      () async {
        expect(
          await violationsOf(rule, '''
import 'package:flutter/widgets.dart';

class Board {
  int count = 0;
  void setState(void Function() change) => change();

  void add() {
    count++;
    setState(() {});
  }
}
'''),
          isEmpty,
        );
      },
    );
  });
}
