import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A stateful widget whose state has the constructor [constructor] and the
/// further [members].
String stateWith(String constructor, {String members = ''}) =>
    '''
import 'package:flutter/material.dart';

class Profile extends StatefulWidget {
  const Profile({super.key, required this.name});

  final String name;

  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
$constructor

  String title = '';

  late final VoidCallback onRefresh;
$members
  @override
  Widget build(BuildContext context) => Text(title);
}
''';

void main() {
  const rule = WidgetAccessInStateConstructor();

  /// A violation at [text] within [inside] of the state with the
  /// constructor [constructor].
  Matcher reportedAt(String constructor, String text, {String? inside}) =>
      isViolationOf(
        rule.name,
        rangeOfText(stateWith(constructor), text, inside: inside),
      );

  group('widget_access_in_state_constructor declares', () {
    test('that it is a blocking Flutter rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'widget_access_in_state_constructor');
      expect(rule.tier, Tier.blocking);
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

  group('widget_access_in_state_constructor reports', () {
    test('a read of the widget in the constructor body, at the name, with '
        'the message and the how-to-fix text of the rule', () async {
      const constructor = '''
  _ProfileState() {
    title = widget.name;
  }''';
      final violations = await violationsOf(rule, stateWith(constructor));

      expect(violations, [
        reportedAt(constructor, 'widget', inside: 'widget.name'),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a read of the context, a lookup through it, a call and a '
        'tear-off of setState and a read of this.widget', () async {
      const constructor = r'''
  _ProfileState() {
    final shown = context.mounted;
    final query = Localizations.of<String>(context, String);
    setState(() => title = '$shown $query');
    final refresh = setState;
    title = this.widget.name;
    refresh(() {});
  }''';

      expect(await violationsOf(rule, stateWith(constructor)), [
        reportedAt(constructor, 'context', inside: 'context.mounted'),
        reportedAt(constructor, 'context', inside: '<String>(context'),
        reportedAt(constructor, 'setState', inside: 'setState(() => title'),
        reportedAt(constructor, 'setState', inside: 'refresh = setState'),
        reportedAt(constructor, 'widget', inside: 'this.widget'),
      ]);
    });
  });

  group('widget_access_in_state_constructor does not report', () {
    test('field setup that uses nothing of the mounted state, and a read of '
        'mounted', () async {
      expect(
        await violationsOf(
          rule,
          stateWith('''
  _ProfileState() {
    title = 'none';
    if (!mounted) title = 'later';
  }'''),
        ),
        isEmpty,
      );
    });

    test('a use inside a function written in the constructor, which runs '
        'once the state is mounted', () async {
      expect(
        await violationsOf(
          rule,
          stateWith('''
  _ProfileState() {
    onRefresh = () => setState(() => title = widget.name);
  }'''),
        ),
        isEmpty,
      );
    });

    test('a use of the widget, the context and setState in initState and '
        'build, and of a widget of another state in a constructor', () async {
      expect(
        await violationsOf(
          rule,
          stateWith(
            '''
  _ProfileState({_ProfileState? previous}) {
    title = previous?.widget.name ?? '';
  }''',
            members: '''

  @override
  void initState() {
    super.initState();
    title = widget.name;
    setState(() {});
  }
''',
          ),
        ),
        isEmpty,
      );
    });

    test('a constructor of a class that is no state', () async {
      expect(
        await violationsOf(rule, '''
import 'package:flutter/material.dart';

class Header {
  Header(this.context) {
    widget = context.widget;
  }

  final BuildContext context;

  late final Widget widget;
}
'''),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
abstract class State {
  Object get widget;
}

class Screen extends State {
  Screen() {
    print(widget);
  }

  @override
  Object get widget => 'screen';
}
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
