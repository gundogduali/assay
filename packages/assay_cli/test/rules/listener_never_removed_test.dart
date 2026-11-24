import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A stateful widget that is handed a controller and a notifier, whose
/// state has the [members].
String stateWith(String members) =>
    '''
import 'package:flutter/material.dart';

class Search extends StatefulWidget {
  const Search({super.key, required this.controller, required this.count});

  final TextEditingController controller;

  final ValueNotifier<int> count;

  @override
  State<Search> createState() => _SearchState();
}

class Settings {
  static final ValueNotifier<bool> dark = ValueNotifier(false);
}

class _SearchState extends State<Search> {
$members
  void _changed() {}

  @override
  Widget build(BuildContext context) => Text('search');
}
''';

void main() {
  const rule = ListenerNeverRemoved();

  /// A violation that covers the call [call] of the state with [members].
  Matcher reportedAt(String members, String call) =>
      isViolationOf(rule.name, rangeOfText(stateWith(members), call));

  group('listener_never_removed declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'listener_never_removed');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.recommended);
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

  group('listener_never_removed reports', () {
    test('a listener added to the controller of the widget and never '
        'removed, at the call, with the message and the how-to-fix text of '
        'the rule', () async {
      const members = '''
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }
''';
      final violations = await violationsOf(rule, stateWith(members));

      expect(violations, [
        reportedAt(members, 'widget.controller.addListener(_changed)'),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a function literal added to what the state does not own, though '
        'a removal is written, and a listener removed from another object '
        'or another callback', () async {
      const members = '''
  @override
  void initState() {
    super.initState();
    widget.count.addListener(() => setState(() {}));
    Settings.dark.addListener(_changed);
    widget.controller.addListener(_changed);
  }

  void _other() {}

  @override
  void dispose() {
    widget.count.removeListener(() => setState(() {}));
    widget.count.removeListener(_changed);
    Settings.dark.removeListener(_other);
    super.dispose();
  }
''';

      expect(await violationsOf(rule, stateWith(members)), [
        reportedAt(members, 'widget.count.addListener(() => setState(() {}))'),
        reportedAt(members, 'Settings.dark.addListener(_changed)'),
        reportedAt(members, 'widget.controller.addListener(_changed)'),
      ]);
    });

    test('a listener added with ?. and in a cascade to a field the state '
        'is handed', () async {
      const members = '''
  late final ValueNotifier<int> _count = widget.count;
  ValueNotifier<int>? _maybe;

  @override
  void initState() {
    super.initState();
    _maybe = widget.count;
    _maybe?.addListener(_changed);
    _count..addListener(_changed);
  }
''';

      expect(await violationsOf(rule, stateWith(members)), [
        reportedAt(members, '_maybe?.addListener(_changed)'),
        reportedAt(members, '..addListener(_changed)'),
      ]);
    });
  });

  group('listener_never_removed does not report', () {
    test('a listener removed with the same callback from the same target, '
        'in dispose and in didUpdateWidget from the old widget', () async {
      expect(
        await violationsOf(
          rule,
          stateWith('''
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    this.widget.count.addListener(this._changed);
    Settings.dark.addListener(_changed);
  }

  @override
  void didUpdateWidget(Search oldWidget) {
    super.didUpdateWidget(oldWidget);
    oldWidget.controller.removeListener(_changed);
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.count.removeListener(_changed);
    Settings.dark.removeListener(_changed);
    _detach(widget.controller);
    super.dispose();
  }

  void _detach(TextEditingController controller) {
    controller.removeListener(_changed);
  }
'''),
        ),
        isEmpty,
      );
    });

    test(
      'a listener, a function literal too, added to an object the state '
      'creates, whether or not it releases it, or to one it releases',
      () async {
        expect(
          await violationsOf(
            rule,
            stateWith('''
  final _query = TextEditingController();
  late final ScrollController _scroll;
  late final FocusNode _focus = FocusNode();
  late final TextEditingController _handed = widget.controller;

  @override
  void initState() {
    super.initState();
    _scroll = ScrollController();
    _query.addListener(() => setState(() {}));
    _scroll.addListener(_changed);
    _focus.addListener(() {});
    _handed.addListener(_changed);
  }

  @override
  void dispose() {
    _query.dispose();
    _handed.dispose();
    super.dispose();
  }
'''),
          ),
          isEmpty,
        );
      },
    );

    test('a listener added to a local variable, a parameter or what a call '
        'gives, and a callback that a call gives', () async {
      expect(
        await violationsOf(
          rule,
          stateWith('''
  VoidCallback _listener() => _changed;

  ValueNotifier<int> _counter() => widget.count;

  void _attach(ValueNotifier<int> count) {
    final controller = widget.controller;
    controller.addListener(_changed);
    count.addListener(_changed);
    _counter().addListener(_changed);
    widget.count.addListener(_listener());
  }
'''),
        ),
        isEmpty,
      );
    });

    test('addListener of a class outside the state, and of an object that '
        'is no Listenable', () async {
      expect(
        await violationsOf(rule, '''
import 'package:flutter/material.dart';

class Bus {
  void addListener(VoidCallback listener) {}
}

class Watcher {
  Watcher(this.count) {
    count.addListener(_changed);
  }

  final ValueNotifier<int> count;

  void _changed() {}
}

class Panel extends StatefulWidget {
  const Panel({super.key, required this.bus});

  final Bus bus;

  @override
  State<Panel> createState() => _PanelState();
}

class _PanelState extends State<Panel> {
  @override
  void initState() {
    super.initState();
    widget.bus.addListener(() {});
  }

  @override
  Widget build(BuildContext context) => Text('panel');
}
'''),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
abstract class Listenable {
  void addListener(void Function() listener);
}

abstract class State {
  Listenable get widget;

  void initState() {
    widget.addListener(() {});
  }
}
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
