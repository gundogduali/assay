import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A stateful widget whose state class `_LabelState` has [header] after its
/// name and holds the [members], with [declarations] after it.
String widgetWith({
  String header = 'extends State<Label>',
  String members = '',
  String declarations = '',
}) =>
    '''
import 'package:flutter/material.dart';

class Label extends StatefulWidget {
  const Label({super.key, required this.text});

  final String text;

  @override
  State<Label> createState() => _LabelState();
}

class _LabelState $header {
$members
  @override
  Widget build(BuildContext context) => Text(widget.text);
}

$declarations
''';

void main() {
  const rule = StatefulWidgetWithoutState();

  group('stateful_widget_without_state declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'stateful_widget_without_state');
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

  group('stateful_widget_without_state reports', () {
    test(
      'a widget whose state has a build only, at the name of the widget '
      'class, with the message and the how-to-fix text of the rule',
      () async {
        final source = widgetWith();
        final violations = await violationsOf(rule, source);

        expect(violations, [
          isViolationOf(
            rule.name,
            rangeOfText(source, 'Label', inside: 'class Label'),
          ),
        ]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test('a widget whose state has methods of its own, a static field and '
        'a createState with a block body', () async {
      const source = r'''
import 'package:flutter/material.dart';

class Price extends StatefulWidget {
  const Price({super.key});

  @override
  State<Price> createState() {
    return _PriceState();
  }
}

class _PriceState extends State<Price> {
  static const _currency = 'EUR';

  String _format(int cents) => '$cents $_currency';

  @override
  Widget build(BuildContext context) => Text(_format(100));
}
''';

      expect(await violationsOf(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'Price', inside: 'class Price'),
        ),
      ]);
    });
    test('a widget in a library with another part that does not name the '
        'state class', () async {
      final source = widgetWith().replaceFirst(
        "import 'package:flutter/material.dart';\n",
        "import 'package:flutter/material.dart';\n\npart 'keys.dart';\n",
      );

      expect(
        await violationsOf(
          rule,
          source,
          placed: const Placed(
            beside: {
              'lib/keys.dart': """
part of 'source.dart';

final labelKey = GlobalKey<State<Label>>();
""",
            },
          ),
        ),
        [
          isViolationOf(
            rule.name,
            rangeOfText(source, 'Label', inside: 'class Label'),
          ),
        ],
      );
    });
  });

  group('stateful_widget_without_state does not report', () {
    test('a state with a field, a lifecycle method, a setState or a read of '
        'mounted', () async {
      for (final members in [
        '  int _taps = 0;',
        '  @override\n  void initState() {\n    super.initState();\n  }',
        '  @override\n  void dispose() {\n    super.dispose();\n  }',
        '  @override\n  void didUpdateWidget(Label oldWidget) {\n'
            '    super.didUpdateWidget(oldWidget);\n  }',
        '  void _tap() => setState(() {});',
        '  bool get _shown => mounted;',
      ]) {
        expect(
          await violationsOf(rule, widgetWith(members: members)),
          isEmpty,
          reason: members,
        );
      }
    });

    test(
      'a state that takes a mixin or extends a state of the project',
      () async {
        expect(
          await violationsOf(
            rule,
            widgetWith(
              header: 'extends State<Label> with Shine',
              declarations: 'mixin Shine on State<Label> {}',
            ),
          ),
          isEmpty,
        );
        expect(
          await violationsOf(
            rule,
            widgetWith(
              header: 'extends BaseState<Label>',
              declarations: '''
abstract class BaseState<T extends StatefulWidget> extends State<T> {}
''',
            ),
          ),
          isEmpty,
        );
      },
    );

    test('a state that the file names as a type elsewhere, as by a '
        'GlobalKey', () async {
      expect(
        await violationsOf(
          rule,
          widgetWith(
            declarations: '''
final labelKey = GlobalKey<_LabelState>();
''',
          ),
        ),
        isEmpty,
      );
    });

    test('a state that another file declares, an abstract widget and a '
        'createState that returns what a call gives', () async {
      expect(
        await violationsOf(
          rule,
          '''
import 'package:flutter/material.dart';

import 'states.dart';

class Remote extends StatefulWidget {
  const Remote({super.key});

  @override
  State<Remote> createState() => RemoteState();
}

abstract class Base extends StatefulWidget {
  const Base({super.key});

  @override
  State<Base> createState() => _BaseState();
}

class _BaseState extends State<Base> {
  @override
  Widget build(BuildContext context) => Text('base');
}

class Made extends StatefulWidget {
  const Made({super.key});

  @override
  State<Made> createState() => make();
}

State<Made> make() => _MadeState();

class _MadeState extends State<Made> {
  @override
  Widget build(BuildContext context) => Text('made');
}
''',
          placed: const Placed(
            beside: {
              'lib/states.dart': '''
import 'package:flutter/material.dart';

import 'source.dart';

class RemoteState extends State<Remote> {
  @override
  Widget build(BuildContext context) => Text('remote');
}
''',
            },
          ),
        ),
        isEmpty,
      );
    });

    test('a public state class, which another library may name', () async {
      expect(
        await violationsOf(
          rule,
          widgetWith().replaceAll('_LabelState', 'LabelState'),
        ),
        isEmpty,
      );
    });

    test('a state class that another part of the library names', () async {
      final source = widgetWith().replaceFirst(
        "import 'package:flutter/material.dart';\n",
        "import 'package:flutter/material.dart';\n\npart 'keys.dart';\n",
      );

      expect(
        await violationsOf(
          rule,
          source,
          placed: const Placed(
            beside: {
              'lib/keys.dart': """
part of 'source.dart';

final labelKey = GlobalKey<_LabelState>();
""",
            },
          ),
        ),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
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
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
