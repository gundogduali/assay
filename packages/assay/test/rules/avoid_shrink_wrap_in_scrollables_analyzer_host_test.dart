import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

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

/// The analyzer-host tests of `avoid_shrink_wrap_in_scrollables`. They state
/// the same places as the own-harness tests in
/// `avoid_shrink_wrap_in_scrollables_test.dart`; the two files are kept in
/// step.
void main() {
  const rule = AvoidShrinkWrapInScrollables();

  /// The range of the argument `shrinkWrap: true` at [column] of line
  /// [line] of the statements given to [screenThatBuilds].
  ViolationRange at(int line, int column) => ViolationRange(
    startLine: linesBefore + line,
    startColumn: column,
    endLine: linesBefore + line,
    endColumn: column + 'shrinkWrap: true'.length,
  );

  /// Asserts that the rule reports a widget whose `build` holds
  /// [statements], beside the [declarations], at exactly [places].
  Future<void> expectViolations(
    String statements,
    List<ViolationRange> places, {
    String declarations = '',
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations(
      screenThatBuilds(statements, declarations: declarations),
      places,
    ),
  );

  group('avoid_shrink_wrap_in_scrollables reports in the analyzer host', () {
    test('shrinkWrap: true on a list among the children of another list, '
        'at the argument, at info severity, with the message and the '
        'how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          screenThatBuilds('''
    return ListView(
      children: [
        Text('a'),
        ListView(shrinkWrap: true, children: [Text('b')]),
      ],
    );
'''),
          [at(4, 18)],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('shrinkWrap: true on a list that is inside a scrollable through '
        'other widgets', () async {
      await expectViolations(
        '''
    return SingleChildScrollView(
      child: Column(
        children: [
          Text('a'),
          Center(child: ListView(shrinkWrap: true, children: [Text('b')])),
        ],
      ),
    );
''',
        [at(5, 34)],
      );
    });

    test('shrinkWrap: true on each kind of scrollable that takes it: a list '
        'by each of its constructors, a grid, a scroll view of slivers, an '
        'animated list, the two reorderable lists and a list of the '
        'project', () async {
      await expectViolations(
        '''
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
''',
        [
          at(4, 20),
          at(5, 28),
          at(6, 26),
          at(7, 28),
          at(8, 24),
          at(10, 13),
          at(16, 13),
          at(20, 16),
        ],
        declarations: '$listCallbacks\n$scrollablesOfProject',
      );
    });

    test('shrinkWrap: true inside each kind of scrollable: a list by each '
        'of its constructors, a grid, a scroll view of slivers, a scroll '
        'view of one child, an animated list, an animated grid, the two '
        'reorderable lists and a scrollable of the project', () async {
      await expectViolations(
        '''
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
''',
        [
          at(1, 49),
          at(3, 49),
          at(7, 27),
          at(10, 40),
          at(13, 23),
          at(16, 60),
          at(22, 60),
          at(25, 49),
          at(31, 27),
          at(33, 43),
        ],
        declarations: '$listCallbacks\n$scrollablesOfProject',
      );
    });

    test('shrinkWrap: true on a scrollable that is inside another through '
        'an if element, a for element, a spread and a conditional '
        'expression', () async {
      await expectViolations(
        '''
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
''',
        [at(4, 39), at(5, 46), at(6, 24), at(7, 36)],
      );
    });

    test('shrinkWrap: true on a scrollable that is inside another through '
        'a builder callback: one with a block body, and one that builds '
        'each widget of a list', () async {
      await expectViolations(
        '''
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
''',
        [at(6, 31), at(9, 43)],
      );
    });

    test('each shrinkWrap: true of scrollables that are one inside the '
        'other, and not that of the outermost one', () async {
      await expectViolations(
        '''
    return ListView(
      shrinkWrap: true,
      children: [
        ListView(
          shrinkWrap: true,
          children: [ListView(shrinkWrap: true)],
        ),
      ],
    );
''',
        [at(5, 11), at(6, 31)],
      );
    });

    test('shrinkWrap: true on a scrollable that is inside another one, both '
        'created inside the callback of an event', () async {
      await expectViolations(
        '''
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
''',
        [at(6, 31)],
        declarations: showFunction,
      );
    });
  });

  group('avoid_shrink_wrap_in_scrollables does not report in the analyzer '
      'host', () {
    test('shrinkWrap: true on a scrollable with no scrollable around '
        'it', () async {
      await expectViolations('''
    return Scaffold(
      body: Column(children: [ListView(shrinkWrap: true)]),
    );
''', const []);
    });

    test('shrinkWrap: false, or a scrollable without the argument, inside '
        'another scrollable', () async {
      await expectViolations('''
    return ListView(
      children: [
        ListView(shrinkWrap: false),
        ListView(),
        GridView.count(crossAxisCount: 2),
      ],
    );
''', const []);
    });

    test('a shrinkWrap whose value is not the literal true', () async {
      await expectViolations('''
    const nested = true;
    return ListView(
      children: [
        ListView(shrinkWrap: nested),
        ListView(shrinkWrap: items.isEmpty),
      ],
    );
''', const []);
    });

    test('a scrollable that stands beside another one', () async {
      await expectViolations('''
    return Column(
      children: [ListView(), ListView(shrinkWrap: true)],
    );
''', const []);
    });

    test('a scrollable inside a page view, which is no scrollable for the '
        'rule', () async {
      await expectViolations('''
    return PageView(children: [ListView(shrinkWrap: true)]);
''', const []);
    });

    test('an argument named shrinkWrap of a widget that is no '
        'scrollable', () async {
      await expectViolations(
        '''
    return ListView(children: [Chips(shrinkWrap: true)]);
''',
        const [],
        declarations: '''
class Chips extends StatelessWidget {
  const Chips({super.key, this.shrinkWrap = false});

  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) => Text('chips');
}
''',
      );
    });

    test('a scrollable created inside the callback of an event, for the '
        'scrollable around the callback', () async {
      await expectViolations(
        '''
    return ListView(
      children: [
        GestureDetector(
          onTap: () => show((context) => ListView(shrinkWrap: true)),
        ),
      ],
    );
''',
        const [],
        declarations: showFunction,
      );
    });

    test('a scrollable that a variable holds or a called function builds, '
        'for the scrollable that names it', () async {
      await expectViolations(
        '''
    final list = ListView(shrinkWrap: true);
    return SingleChildScrollView(child: Column(children: [list, tags()]));
''',
        const [],
        declarations: '''
Widget tags() => ListView(shrinkWrap: true);
''',
      );
    });

    test('anything in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
class Widget {
  const Widget();
}

class ListView extends Widget {
  const ListView({this.shrinkWrap = false, this.children = const []});

  final bool shrinkWrap;

  final List<Widget> children;
}

Widget tree() => ListView(children: [ListView(shrinkWrap: true)]);
''', const []),
      );
    });
  });
}
