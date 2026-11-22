import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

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

/// The analyzer-host tests of `max_widget_nesting`. They state the same
/// places as the own-harness tests in `max_widget_nesting_test.dart`; the
/// two files are kept in step.
void main() {
  const rule = MaxWidgetNesting();

  /// The range of [text], the constructor name of a widget constructor
  /// call, at [column] of line [line] of the statements given to
  /// [screenThatBuilds].
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: linesBefore + line,
    startColumn: column,
    endLine: linesBefore + line,
    endColumn: column + text.length,
  );

  /// Asserts that the rule reports a widget whose `build` holds
  /// [statements], beside the [declarations], at exactly [places] when its
  /// limit is [max], and when it has none if [max] is `null`.
  Future<void> expectViolations(
    String statements,
    List<ViolationRange> places, {
    required int? max,
    String declarations = '',
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations(
      screenThatBuilds(statements, declarations: declarations),
      places,
    ),
    parameters: SetRuleParameters(values: {'max': ?max}),
  );

  group('max_widget_nesting reports in the analyzer host', () {
    test('a widget expression that nests its widgets deeper than the limit, '
        'at the constructor name of its outermost widget, at info severity, '
        'with a message that names its depth and the limit, and with the '
        'how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          screenThatBuilds('''
    return Scaffold(
      body: Center(
        child: Column(
          children: [Text('a')],
        ),
      ),
    );
'''),
          [at(1, 12, 'Scaffold')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(
          diagnostic.message,
          'This widget expression nests its widgets 4 levels deep, which is over the limit of 2.',
        );
        expect(diagnostic.correctionMessage, rule.howToFix);
      }, parameters: const SetRuleParameters(values: {'max': 2}));
    });

    test('a widget expression whose depth is one over the limit', () async {
      await expectViolations(
        '''
    return Scaffold(
      body: Center(
        child: Column(
          children: [Text('a')],
        ),
      ),
    );
''',
        [at(1, 12, 'Scaffold')],
        max: 3,
      );
    });

    test('a single widget when the limit is 0, with a message that says one '
        'level', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          screenThatBuilds('''
    return Text('a');
'''),
          [at(1, 12, 'Text')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(
          diagnostic.message,
          'This widget expression nests its widgets 1 level deep, which is over the limit of 0.',
        );
      }, parameters: const SetRuleParameters(values: {'max': 0}));
    });

    test('a widget expression by the deepest of the widgets that stand '
        'beside each other in a list', () async {
      await expectViolations(
        '''
    return Column(
      children: [
        Text('a'),
        Center(child: SizedBox(child: Text('b'))),
        Text('c'),
      ],
    );
''',
        [at(1, 12, 'Column')],
        max: 3,
      );
    });

    test('a widget expression whose widgets are nested through a '
        'conditional expression, an if element, a for element and a '
        'spread', () async {
      await expectViolations(
        '''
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
''',
        [
          at(1, 25, 'Center'),
          at(4, 18, 'Column'),
          at(7, 19, 'Column'),
          at(10, 22, 'Column'),
        ],
        max: 2,
      );
    });

    test('a widget expression whose widgets are nested through a builder '
        'callback: one with an expression body, one with a block body, one '
        'of a named constructor, one that builds each widget of a list and '
        'one that returns a list of widgets', () async {
      await expectViolations(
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
        [
          at(1, 26, 'Builder'),
          at(4, 21, 'Builder'),
          at(10, 21, 'ListView.builder'),
          at(13, 20, 'Column'),
          at(16, 20, 'Column'),
        ],
        max: 2,
        declarations: '''
List<Widget> listOf(List<Widget> Function() build) => build();
''',
      );
    });

    test('a widget expression whose widgets are nested through a call that '
        'creates no widget', () async {
      await expectViolations(
        '''
    return Center(child: framed(SizedBox(child: Text('a'))));
''',
        [at(1, 12, 'Center')],
        max: 2,
        declarations: '''
Widget framed(Widget child) => child;
''',
      );
    });

    test('a widget expression of widget classes of the project', () async {
      await expectViolations(
        '''
    return Card(child: Card(child: Card(child: Text('a'))));
''',
        [at(1, 12, 'Card')],
        max: 3,
        declarations: '''
class Card extends StatelessWidget {
  const Card({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
''',
      );
    });

    test('a widget expression that starts inside the callback of an event, '
        'at its own outermost widget', () async {
      await expectViolations(
        '''
    return GestureDetector(
      onTap: () {
        show((context) => Center(child: SizedBox(child: Text('a'))));
      },
      child: Text('open'),
    );
''',
        [at(3, 27, 'Center')],
        max: 2,
        declarations: showFunction,
      );
    });

    test('each widget expression that is too deep once, in source order, '
        'and none of the widgets inside it', () async {
      await expectViolations(
        '''
    return Center(child: SizedBox(child: Text('a')));
''',
        [at(1, 12, 'Center'), at(5, 16, 'Center'), at(7, 20, 'Center')],
        max: 2,
        declarations: '''
final header = Center(child: SizedBox(child: Text('b')));

Widget footer() => Center(child: SizedBox(child: Text('c')));
''',
      );
    });

    test('a widget expression under a smaller limit that a larger limit '
        'allows', () async {
      const statements = '''
    return Center(child: SizedBox(child: Text('a')));
''';

      await expectViolations(statements, [at(1, 12, 'Center')], max: 2);
      await expectViolations(statements, const [], max: 7);
    });
  });

  group('max_widget_nesting does not report in the analyzer host', () {
    test('a widget expression whose depth equals the limit', () async {
      await expectViolations(
        '''
    return Scaffold(
      body: Center(
        child: Column(
          children: [Text('a')],
        ),
      ),
    );
''',
        const [],
        max: 4,
      );
    });

    test('a widget expression whose depth is under the limit', () async {
      await expectViolations(
        '''
    return Scaffold(
      body: Center(
        child: Column(
          children: [Text('a')],
        ),
      ),
    );
''',
        const [],
        max: 5,
      );
    });

    test('any widget expression when no limit is given', () async {
      await expectViolations(
        '''
    return Scaffold(
      body: Center(
        child: Column(
          children: [Text('a')],
        ),
      ),
    );
''',
        const [],
        max: null,
      );
    });

    test('widgets that stand beside each other, which add up to no '
        'depth', () async {
      await expectViolations(
        '''
    return Column(
      children: [
        Text('a'),
        Text('b'),
        Text('c'),
        Text('d'),
      ],
    );
''',
        const [],
        max: 2,
      );
    });

    test('a level for a constructor call that creates no widget, or for '
        'a call of a function', () async {
      await expectViolations(
        '''
    return Center(
      key: ValueKey(Label(Label('a').text)),
      child: framed(framed(Text('a'))),
    );
''',
        const [],
        max: 2,
        declarations: '''
Widget framed(Widget child) => child;

class Label {
  const Label(this.text);

  final String text;
}
''',
      );
    });

    test('the widgets that a called function builds, for the widget '
        'expression that calls it', () async {
      await expectViolations(
        '''
    return Center(child: SizedBox(child: body()));
''',
        const [],
        max: 3,
        declarations: '''
Widget body() => Center(child: SizedBox(child: Text('a')));
''',
      );
    });

    test('the widgets that a variable holds, for the widget expression '
        'that names it', () async {
      await expectViolations(
        '''
    final title = Center(child: Text('a'));
    return Column(children: [title]);
''',
        const [],
        max: 2,
      );
    });

    test('the widgets created inside the callback of an event, for the '
        'widget expression around it', () async {
      await expectViolations(
        '''
    return Center(
      child: GestureDetector(
        onTap: () => show((context) => Center(child: Text('a'))),
        child: Text('open'),
      ),
    );
''',
        const [],
        max: 3,
        declarations: showFunction,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        parameters: const SetRuleParameters(values: {'max': 1}),
        (host) => host.assertViolations('''
class Widget {
  const Widget({this.child});

  final Widget? child;
}

class Box extends Widget {
  const Box({super.child});
}

Widget tree() => Box(child: Box(child: Box(child: Box())));
''', const []),
      );
    });
  });
}
