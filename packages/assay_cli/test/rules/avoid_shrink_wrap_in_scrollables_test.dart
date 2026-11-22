import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

/// A widget whose `build` holds [statements], with [declarations] after the
/// class. The first line of [statements] is line 12 of the source.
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

/// The callbacks that the lists of Flutter ask for: what builds an item,
/// what builds an animated item, and what takes an item to another place.
const listCallbacks = '''
Widget tile(BuildContext context, int index) => Text('tile');

Widget row(BuildContext context, int index, Animation<double> animation) =>
    Text('row');

void move(int from, int to) {}
''';

/// A list and a scrollable of a project's own.
const scrollablesOfProject = '''
class Feed extends ListView {
  Feed({super.shrinkWrap});
}

class Sheet extends SingleChildScrollView {
  const Sheet({super.key, super.child});
}
''';

void main() {
  const rule = AvoidShrinkWrapInScrollables();

  /// A violation that covers the argument `shrinkWrap: true` at [column] of
  /// line [line] of the statements given to [screenThatBuilds].
  Matcher reportedAt(int line, int column) => isViolationOf(
    'avoid_shrink_wrap_in_scrollables',
    ViolationRange(
      startLine: linesBefore + line,
      startColumn: column,
      endLine: linesBefore + line,
      endColumn: column + 'shrinkWrap: true'.length,
    ),
  );

  /// The violations of the rule in a widget whose `build` holds
  /// [statements], beside the [declarations].
  Future<List<ResultViolation>> violationsIn(
    String statements, {
    String declarations = '',
  }) => violationsOf(
    rule,
    screenThatBuilds(statements, declarations: declarations),
  );

  group('avoid_shrink_wrap_in_scrollables declares', () {
    test('that it is an advisory Flutter rule', () {
      expect(rule.name, 'avoid_shrink_wrap_in_scrollables');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
    });

    test('no rule parameter beyond the two common ones', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude'],
      );
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(
        rule.documentationAddress.pathSegments.last,
        'avoid_shrink_wrap_in_scrollables',
      );
    });
  });

  group('avoid_shrink_wrap_in_scrollables reports', () {
    test('shrinkWrap: true on a list among the children of another list, '
        'at the argument, with the message and the how-to-fix text of the '
        'rule', () async {
      final violations = await violationsIn('''
    return ListView(
      children: [
        Text('a'),
        ListView(shrinkWrap: true, children: [Text('b')]),
      ],
    );
''');

      expect(violations, [reportedAt(4, 18)]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('shrinkWrap: true on a list that is inside a scrollable through '
        'other widgets', () async {
      final violations = await violationsIn('''
    return SingleChildScrollView(
      child: Column(
        children: [
          Text('a'),
          Center(child: ListView(shrinkWrap: true, children: [Text('b')])),
        ],
      ),
    );
''');

      expect(violations, [reportedAt(5, 34)]);
    });

    test('shrinkWrap: true on each kind of scrollable that takes it: a list '
        'by each of its constructors, a grid, a scroll view of slivers, an '
        'animated list, the two reorderable lists and a list of the '
        'project', () async {
      final violations = await violationsIn('''
    return SingleChildScrollView(
      child: Column(
        children: [
          ListView(shrinkWrap: true),
          ListView.builder(shrinkWrap: true, itemBuilder: tile),
          GridView.count(shrinkWrap: true, crossAxisCount: 2),
          CustomScrollView(shrinkWrap: true),
          AnimatedList(shrinkWrap: true, itemBuilder: row),
          ReorderableList(
            shrinkWrap: true,
            itemBuilder: tile,
            itemCount: 0,
            onReorder: move,
          ),
          ReorderableListView(
            shrinkWrap: true,
            onReorder: move,
            children: const [],
          ),
          Feed(shrinkWrap: true),
        ],
      ),
    );
''', declarations: '$listCallbacks\n$scrollablesOfProject');

      expect(violations, [
        reportedAt(4, 20),
        reportedAt(5, 28),
        reportedAt(6, 26),
        reportedAt(7, 28),
        reportedAt(8, 24),
        reportedAt(10, 13),
        reportedAt(16, 13),
        reportedAt(20, 16),
      ]);
    });

    test('shrinkWrap: true inside each kind of scrollable: a list by each '
        'of its constructors, a grid, a scroll view of slivers, a scroll '
        'view of one child, an animated list, an animated grid, the two '
        'reorderable lists and a scrollable of the project', () async {
      final violations = await violationsIn('''
    final inList = ListView(children: [ListView(shrinkWrap: true)]);
    final inBuiltList = ListView.builder(
      itemBuilder: (context, index) => ListView(shrinkWrap: true),
    );
    final inGrid = GridView.count(
      crossAxisCount: 2,
      children: [ListView(shrinkWrap: true)],
    );
    final inSlivers = CustomScrollView(
      slivers: [Center(child: ListView(shrinkWrap: true))],
    );
    final inOneChild = SingleChildScrollView(
      child: ListView(shrinkWrap: true),
    );
    final inAnimatedList = AnimatedList(
      itemBuilder: (context, index, animation) => ListView(shrinkWrap: true),
    );
    final inAnimatedGrid = AnimatedGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
      ),
      itemBuilder: (context, index, animation) => ListView(shrinkWrap: true),
    );
    final inReorderableList = ReorderableList(
      itemBuilder: (context, index) => ListView(shrinkWrap: true),
      itemCount: 1,
      onReorder: move,
    );
    final inReorderableListView = ReorderableListView(
      onReorder: move,
      children: [ListView(shrinkWrap: true)],
    );
    final inSheet = Sheet(child: ListView(shrinkWrap: true));
    return Column(
      children: [
        inList,
        inBuiltList,
        inGrid,
        inSlivers,
        inOneChild,
        inAnimatedList,
        inAnimatedGrid,
        inReorderableList,
        inReorderableListView,
        inSheet,
      ],
    );
''', declarations: '$listCallbacks\n$scrollablesOfProject');

      expect(violations, [
        reportedAt(1, 49),
        reportedAt(3, 49),
        reportedAt(7, 27),
        reportedAt(10, 40),
        reportedAt(13, 23),
        reportedAt(16, 60),
        reportedAt(22, 60),
        reportedAt(25, 49),
        reportedAt(31, 27),
        reportedAt(33, 43),
      ]);
    });

    test('shrinkWrap: true on a scrollable that is inside another through '
        'an if element, a for element, a spread and a conditional '
        'expression', () async {
      final violations = await violationsIn('''
    return SingleChildScrollView(
      child: Column(
        children: [
          if (items.isEmpty) ListView(shrinkWrap: true),
          for (final item in items) ListView(shrinkWrap: true),
          ...[ListView(shrinkWrap: true)],
          items.isEmpty ? ListView(shrinkWrap: true) : Text('some'),
        ],
      ),
    );
''');

      expect(violations, [
        reportedAt(4, 39),
        reportedAt(5, 46),
        reportedAt(6, 24),
        reportedAt(7, 36),
      ]);
    });

    test('shrinkWrap: true on a scrollable that is inside another through '
        'a builder callback: one with a block body, and one that builds '
        'each widget of a list', () async {
      final violations = await violationsIn('''
    return SingleChildScrollView(
      child: Column(
        children: [
          Builder(
            builder: (context) {
              return ListView(shrinkWrap: true);
            },
          ),
          ...items.map((item) => ListView(shrinkWrap: true)),
        ],
      ),
    );
''');

      expect(violations, [reportedAt(6, 31), reportedAt(9, 43)]);
    });

    test('each shrinkWrap: true of scrollables that are one inside the '
        'other, and not that of the outermost one', () async {
      final violations = await violationsIn('''
    return ListView(
      shrinkWrap: true,
      children: [
        ListView(
          shrinkWrap: true,
          children: [ListView(shrinkWrap: true)],
        ),
      ],
    );
''');

      expect(violations, [reportedAt(5, 11), reportedAt(6, 31)]);
    });

    test('shrinkWrap: true on a scrollable that is inside another one, both '
        'created inside the callback of an event', () async {
      final violations = await violationsIn('''
    return ListView(
      children: [
        GestureDetector(
          onTap: () => show(
            (context) => SingleChildScrollView(
              child: ListView(shrinkWrap: true),
            ),
          ),
        ),
      ],
    );
''', declarations: showFunction);

      expect(violations, [reportedAt(6, 31)]);
    });
  });

  group('avoid_shrink_wrap_in_scrollables does not report', () {
    test('shrinkWrap: true on a scrollable with no scrollable around '
        'it', () async {
      final violations = await violationsIn('''
    return Scaffold(
      body: Column(children: [ListView(shrinkWrap: true)]),
    );
''');

      expect(violations, isEmpty);
    });

    test('shrinkWrap: false, or a scrollable without the argument, inside '
        'another scrollable', () async {
      final violations = await violationsIn('''
    return ListView(
      children: [
        ListView(shrinkWrap: false),
        ListView(),
        GridView.count(crossAxisCount: 2),
      ],
    );
''');

      expect(violations, isEmpty);
    });

    test('a shrinkWrap whose value is not the literal true', () async {
      final violations = await violationsIn('''
    const nested = true;
    return ListView(
      children: [
        ListView(shrinkWrap: nested),
        ListView(shrinkWrap: items.isEmpty),
      ],
    );
''');

      expect(violations, isEmpty);
    });

    test('a scrollable that stands beside another one', () async {
      final violations = await violationsIn('''
    return Column(
      children: [ListView(), ListView(shrinkWrap: true)],
    );
''');

      expect(violations, isEmpty);
    });

    test('a scrollable inside a page view, which is no scrollable for the '
        'rule', () async {
      final violations = await violationsIn('''
    return PageView(children: [ListView(shrinkWrap: true)]);
''');

      expect(violations, isEmpty);
    });

    test('an argument named shrinkWrap of a widget that is no '
        'scrollable', () async {
      final violations = await violationsIn(
        '''
    return ListView(children: [Chips(shrinkWrap: true)]);
''',
        declarations: '''
class Chips extends StatelessWidget {
  const Chips({super.key, this.shrinkWrap = false});

  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) => Text('chips');
}
''',
      );

      expect(violations, isEmpty);
    });

    test('a scrollable created inside the callback of an event, for the '
        'scrollable around the callback', () async {
      final violations = await violationsIn('''
    return ListView(
      children: [
        GestureDetector(
          onTap: () => show((context) => ListView(shrinkWrap: true)),
        ),
      ],
    );
''', declarations: showFunction);

      expect(violations, isEmpty);
    });

    test('a scrollable that a variable holds or a called function builds, '
        'for the scrollable that names it', () async {
      final violations = await violationsIn(
        '''
    final list = ListView(shrinkWrap: true);
    return SingleChildScrollView(child: Column(children: [list, tags()]));
''',
        declarations: '''
Widget tags() => ListView(shrinkWrap: true);
''',
      );

      expect(violations, isEmpty);
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
class Widget {
  const Widget();
}

class ListView extends Widget {
  const ListView({this.shrinkWrap = false, this.children = const []});

  final bool shrinkWrap;

  final List<Widget> children;
}

Widget tree() => ListView(children: [ListView(shrinkWrap: true)]);
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
