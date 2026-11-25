import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A stateful widget whose state has the [members].
String stateWith(String members) =>
    '''
import 'package:flutter/material.dart';

class Clock extends StatefulWidget {
  const Clock({super.key});

  @override
  State<Clock> createState() => _ClockState();
}

class _ClockState extends State<Clock> {
  final _scroll = ScrollController();

  int _ticks = 0;
$members
  @override
  Widget build(BuildContext context) => Text('\$_ticks');
}
''';

void main() {
  const rule = LifecycleSuperCallOrder();

  /// A violation that covers [call] in the state with [members].
  Matcher reportedAt(String members, String call) =>
      isViolationOf(rule.name, rangeOfText(stateWith(members), call));

  group('lifecycle_super_call_order declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'lifecycle_super_call_order');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Move the inherited call');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('lifecycle_super_call_order reports', () {
    test('a super.initState() after another statement, at the statement, '
        'with the message and the how-to-fix text of the rule', () async {
      const members = '''
  @override
  void initState() {
    _ticks = 1;
    super.initState();
  }
''';
      final violations = await violationsOf(rule, stateWith(members));

      expect(violations, [reportedAt(members, 'super.initState();')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a super.dispose() before a statement that uses a field, a method '
        'of the state, its widget or this', () async {
      for (final after in [
        '_scroll.dispose();',
        '_reset();',
        'debugPrint(widget.toString());',
        'debugPrint(this.toString());',
      ]) {
        final members =
            '''
  void _reset() {}

  @override
  void dispose() {
    super.dispose();
    $after
  }
''';

        expect(await violationsOf(rule, stateWith(members)), [
          reportedAt(members, 'super.dispose();'),
        ], reason: after);
      }
    });
  });

  group('lifecycle_super_call_order does not report', () {
    test('a super.initState() that comes first, or after an assert only, '
        'and a super.dispose() that comes last', () async {
      expect(
        await violationsOf(
          rule,
          stateWith('''
  @override
  void initState() {
    assert(_ticks == 0);
    super.initState();
    _ticks = 1;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }
'''),
        ),
        isEmpty,
      );
    });

    test('a super.dispose() followed by a log line, an assert and a local '
        'that use nothing of the state', () async {
      expect(
        await violationsOf(
          rule,
          stateWith('''
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
    const done = 'disposed';
    debugPrint(done);
    assert(_ticks >= 0);
  }
'''),
        ),
        isEmpty,
      );
    });

    test('a call that is not a statement of the body itself, and a method '
        'that leaves the call out, which the analyzer reports', () async {
      expect(
        await violationsOf(
          rule,
          stateWith('''
  @override
  void initState() {
    _ticks = 1;
    if (_ticks > 0) {
      super.initState();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
  }
'''),
        ),
        isEmpty,
      );
    });

    test('initState and dispose of a class that is no state', () async {
      expect(
        await violationsOf(rule, '''
import 'package:flutter/material.dart';

class Base {
  void initState() {}

  void dispose() {}
}

class Store extends Base {
  int count = 0;

  @override
  void initState() {
    count = 1;
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
    count = 0;
  }
}
'''),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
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
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });

  group("the fix of lifecycle_super_call_order in assay's engine", () {
    test('moves super.initState() to the start of initState and '
        'super.dispose() to the end of dispose', () async {
      expect(
        await fixedSource(
          rule,
          stateWith('''
  @override
  void initState() {
    _ticks = 1;
    _scroll.jumpTo(0);
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
    _scroll.dispose();
    debugPrint('gone');
  }
'''),
        ),
        stateWith('''
  @override
  void initState() {
    super.initState();
    _ticks = 1;
    _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    debugPrint('gone');
    super.dispose();
  }
'''),
      );
    });

    test('is not offered where the call shares its line, or where a return '
        'in dispose would skip the moved call', () async {
      final source = stateWith('''
  @override
  void initState() {
    _ticks = 1; super.initState();
  }

  @override
  void dispose() {
    super.dispose();
    if (_ticks > 1) return;
    _scroll.dispose();
  }
''');

      expect(await violationsOf(rule, source), hasLength(2));
      expect(await fixedSource(rule, source), source);
    });
  });
}
