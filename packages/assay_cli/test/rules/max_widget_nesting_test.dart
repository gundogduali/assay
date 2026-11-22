import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

/// A widget whose `build` holds [statements], with [declarations] after the
/// class. The first line of [statements] is line 12 of the source, and the
/// first line of [declarations] is four lines after the last of them.
String screenThatBuilds(String statements, {String declarations = ''}) =>
    '''
import 'package:flutter/material.dart';

class Screen extends StatelessWidget {
  const Screen({super.key, required this.items, this.onOpen});

  final List<String> items;

  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
$statements  }
}

$declarations
''';

/// The number of lines of [screenThatBuilds] before the statements it is
/// given.
const linesBefore = 11;

/// A function that shows what a builder callback builds, as the function
/// that opens a dialog does.
const showFunction = '''
void show(WidgetBuilder builder) {}
''';

void main() {
  const rule = MaxWidgetNesting();

  /// A violation that covers [text], the constructor name of a widget
  /// constructor call, at [column] of line [line] of the statements given to
  /// [screenThatBuilds].
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'max_widget_nesting',
    ViolationRange(
      startLine: linesBefore + line,
      startColumn: column,
      endLine: linesBefore + line,
      endColumn: column + text.length,
    ),
  );

  /// The violations of the rule in a widget whose `build` holds
  /// [statements], beside the [declarations], when its limit is [max], and
  /// when it has none if [max] is `null`.
  Future<List<ResultViolation>> violationsUnder(
    int? max,
    String statements, {
    String declarations = '',
  }) => violationsOf(
    rule,
    screenThatBuilds(statements, declarations: declarations),
    parameters: {'max': ?max},
  );

  group('max_widget_nesting declares', () {
    test('that it is an advisory Flutter rule', () {
      expect(rule.name, 'max_widget_nesting');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
    });

    test('the rule parameter max, a limit that the rule gives no number', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude', 'max'],
      );

      final max = rule.parameterSchema.find('max');
      expect(max, isA<LimitRuleParameter>());
      expect(max?.defaultValue, const Limit.none());
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(rule.documentationAddress.pathSegments.last, 'max_widget_nesting');
    });
  });

  group('max_widget_nesting reports', () {
    test('a widget expression that nests its widgets deeper than the limit, '
        'at the constructor name of its outermost widget, with a message '
        'that names its depth and the limit, and with the how-to-fix text '
        'of the rule', () async {
      final violations = await violationsUnder(2, '''
    return Scaffold(
      body: Center(
        child: Column(
          children: [Text('a')],
        ),
      ),
    );
''');

      expect(violations, [reportedAt(1, 12, 'Scaffold')]);
      expect(
        violations.single.message,
        'This widget expression nests its widgets 4 levels deep, which is over the limit of 2.',
      );
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a widget expression whose depth is one over the limit', () async {
      final violations = await violationsUnder(3, '''
    return Scaffold(
      body: Center(
        child: Column(
          children: [Text('a')],
        ),
      ),
    );
''');

      expect(violations, [reportedAt(1, 12, 'Scaffold')]);
    });

    test('a single widget when the limit is 0, with a message that says one '
        'level', () async {
      final violations = await violationsUnder(0, '''
    return Text('a');
''');

      expect(violations, [reportedAt(1, 12, 'Text')]);
      expect(
        violations.single.message,
        'This widget expression nests its widgets 1 level deep, which is over the limit of 0.',
      );
    });

    test('a widget expression by the deepest of the widgets that stand '
        'beside each other in a list', () async {
      final violations = await violationsUnder(3, '''
    return Column(
      children: [
        Text('a'),
        Center(child: SizedBox(child: Text('b'))),
        Text('c'),
      ],
    );
''');

      expect(violations, [reportedAt(1, 12, 'Column')]);
    });

    test('a widget expression whose widgets are nested through a '
        'conditional expression, an if element, a for element and a '
        'spread', () async {
      final violations = await violationsUnder(2, '''
    final byCondition = Center(
      child: items.isEmpty ? Text('none') : SizedBox(child: Text('some')),
    );
    final byIf = Column(
      children: [if (items.isEmpty) Center(child: Text('none'))],
    );
    final byFor = Column(
      children: [for (final item in items) Center(child: Text(item))],
    );
    final bySpread = Column(
      children: [...[Center(child: Text('a'))]],
    );
    return Column(children: [byCondition, byIf, byFor, bySpread]);
''');

      expect(violations, [
        reportedAt(1, 25, 'Center'),
        reportedAt(4, 18, 'Column'),
        reportedAt(7, 19, 'Column'),
        reportedAt(10, 22, 'Column'),
      ]);
    });

    test('a widget expression whose widgets are nested through a builder '
        'callback: one with an expression body, one with a block body, one '
        'of a named constructor, one that builds each widget of a list and '
        'one that returns a list of widgets', () async {
      final violations = await violationsUnder(
        2,
        '''
    final byExpression = Builder(
      builder: (context) => Center(child: Text('a')),
    );
    final byBlock = Builder(
      builder: (context) {
        if (items.isEmpty) return Text('none');
        return Center(child: Text('some'));
      },
    );
    final byIndex = ListView.builder(
      itemBuilder: (context, index) => Center(child: Text(items[index])),
    );
    final byItem = Column(
      children: items.map((item) => Center(child: Text(item))).toList(),
    );
    final byList = Column(
      children: listOf(() => [Center(child: Text('a'))]),
    );
    return Column(children: [byExpression, byBlock, byIndex, byItem, byList]);
''',
        declarations: '''
List<Widget> listOf(List<Widget> Function() build) => build();
''',
      );

      expect(violations, [
        reportedAt(1, 26, 'Builder'),
        reportedAt(4, 21, 'Builder'),
        reportedAt(10, 21, 'ListView.builder'),
        reportedAt(13, 20, 'Column'),
        reportedAt(16, 20, 'Column'),
      ]);
    });

    test('a widget expression whose widgets are nested through a call that '
        'creates no widget', () async {
      final violations = await violationsUnder(
        2,
        '''
    return Center(child: framed(SizedBox(child: Text('a'))));
''',
        declarations: '''
Widget framed(Widget child) => child;
''',
      );

      expect(violations, [reportedAt(1, 12, 'Center')]);
    });

    test('a widget expression of widget classes of the project', () async {
      final violations = await violationsUnder(
        3,
        '''
    return Card(child: Card(child: Card(child: Text('a'))));
''',
        declarations: '''
class Card extends StatelessWidget {
  const Card({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
''',
      );

      expect(violations, [reportedAt(1, 12, 'Card')]);
    });

    test('a widget expression that starts inside the callback of an event, '
        'at its own outermost widget', () async {
      final violations = await violationsUnder(2, '''
    return GestureDetector(
      onTap: () {
        show((context) => Center(child: SizedBox(child: Text('a'))));
      },
      child: Text('open'),
    );
''', declarations: showFunction);

      expect(violations, [reportedAt(3, 27, 'Center')]);
    });

    test('each widget expression that is too deep once, in source order, '
        'and none of the widgets inside it', () async {
      final violations = await violationsUnder(
        2,
        '''
    return Center(child: SizedBox(child: Text('a')));
''',
        declarations: '''
final header = Center(child: SizedBox(child: Text('b')));

Widget footer() => Center(child: SizedBox(child: Text('c')));
''',
      );

      expect(violations, [
        reportedAt(1, 12, 'Center'),
        reportedAt(5, 16, 'Center'),
        reportedAt(7, 20, 'Center'),
      ]);
    });

    test('a widget expression under a smaller limit that a larger limit '
        'allows', () async {
      const statements = '''
    return Center(child: SizedBox(child: Text('a')));
''';

      expect(await violationsUnder(2, statements), [
        reportedAt(1, 12, 'Center'),
      ]);
      expect(await violationsUnder(7, statements), isEmpty);
    });
  });

  group('max_widget_nesting does not report', () {
    test('a widget expression whose depth equals the limit', () async {
      final violations = await violationsUnder(4, '''
    return Scaffold(
      body: Center(
        child: Column(
          children: [Text('a')],
        ),
      ),
    );
''');

      expect(violations, isEmpty);
    });

    test('a widget expression whose depth is under the limit', () async {
      final violations = await violationsUnder(5, '''
    return Scaffold(
      body: Center(
        child: Column(
          children: [Text('a')],
        ),
      ),
    );
''');

      expect(violations, isEmpty);
    });

    test('any widget expression when no limit is given', () async {
      final violations = await violationsUnder(null, '''
    return Scaffold(
      body: Center(
        child: Column(
          children: [Text('a')],
        ),
      ),
    );
''');

      expect(violations, isEmpty);
    });

    test('widgets that stand beside each other, which add up to no '
        'depth', () async {
      final violations = await violationsUnder(2, '''
    return Column(
      children: [
        Text('a'),
        Text('b'),
        Text('c'),
        Text('d'),
      ],
    );
''');

      expect(violations, isEmpty);
    });

    test('a level for a constructor call that creates no widget, or for '
        'a call of a function', () async {
      final violations = await violationsUnder(
        2,
        '''
    return Center(
      key: ValueKey(Label(Label('a').text)),
      child: framed(framed(Text('a'))),
    );
''',
        declarations: '''
Widget framed(Widget child) => child;

class Label {
  const Label(this.text);

  final String text;
}
''',
      );

      expect(violations, isEmpty);
    });

    test('the widgets that a called function builds, for the widget '
        'expression that calls it', () async {
      final violations = await violationsUnder(
        3,
        '''
    return Center(child: SizedBox(child: body()));
''',
        declarations: '''
Widget body() => Center(child: SizedBox(child: Text('a')));
''',
      );

      expect(violations, isEmpty);
    });

    test('the widgets that a variable holds, for the widget expression '
        'that names it', () async {
      final violations = await violationsUnder(2, '''
    final title = Center(child: Text('a'));
    return Column(children: [title]);
''');

      expect(violations, isEmpty);
    });

    test('the widgets created inside the callback of an event, for the '
        'widget expression around it', () async {
      final violations = await violationsUnder(3, '''
    return Center(
      child: GestureDetector(
        onTap: () => show((context) => Center(child: Text('a'))),
        child: Text('open'),
      ),
    );
''', declarations: showFunction);

      expect(violations, isEmpty);
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(
        rule,
        '''
class Widget {
  const Widget({this.child});

  final Widget? child;
}

class Box extends Widget {
  const Box({super.child});
}

Widget tree() => Box(child: Box(child: Box(child: Box())));
''',
        parameters: {'max': 1},
        placed: const Placed(usesFlutter: false),
      );

      expect(violations, isEmpty);
    });
  });
}
