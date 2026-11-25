import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

/// A widget and its State, with [members] as the members of the State before
/// its `build`. The first line of [members] is line 13 of the source.
String stateWith(String members) =>
    '''
import 'package:flutter/widgets.dart';

class Page extends StatefulWidget {
  const Page({super.key});

  @override
  State<Page> createState() => PageState();
}

Future<int> load() async => 0;

class PageState extends State<Page> {
$members
  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

/// The number of lines of [stateWith] before the members it is given.
const linesBefore = 12;

void main() {
  const rule = SetstateAfterAwait();

  /// A violation that covers the word `setState` at [column] of line [line]
  /// of the members given to [stateWith].
  Matcher reportedAt(int line, int column) => isViolationOf(
    'setstate_after_await',
    ViolationRange(
      startLine: linesBefore + line,
      startColumn: column,
      endLine: linesBefore + line,
      endColumn: column + 'setState'.length,
    ),
  );

  /// The violations of the rule in a State with the members [members].
  Future<List<Object>> violationsIn(String members) =>
      violationsOf(rule, stateWith(members));

  group('setstate_after_await declares', () {
    test('that it is a blocking Flutter rule', () {
      expect(rule.name, 'setstate_after_await');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.flutter);
    });

    test('no rule parameters beyond the common two', () {
      expect(rule.parameterSchema.own, isEmpty);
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
        'setstate_after_await',
      );
    });
  });

  group('setstate_after_await reports', () {
    test('a setState after an await, at the word setState, with the message '
        'and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(
        rule,
        stateWith('''
  int count = 0;

  Future<void> refresh() async {
    final loaded = await load();
    setState(() {
      count = loaded;
    });
  }
'''),
      );

      expect(violations, [reportedAt(5, 5)]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a setState on this and on super after an await', () async {
      expect(
        await violationsIn('''
  Future<void> refresh() async {
    await load();
    this.setState(() {});
    super.setState(() {});
  }
'''),
        [reportedAt(3, 10), reportedAt(4, 11)],
      );
    });

    test('a setState after an await in a function that is declared inside '
        'a method', () async {
      expect(
        await violationsIn('''
  void Function() get onTap => () async {
    await load();
    setState(() {});
  };

  void start() {
    Future<void> run() async {
      await load();
      setState(() {});
    }

    run();
  }
'''),
        [reportedAt(3, 5), reportedAt(9, 7)],
      );
    });

    test('a setState in a function that is declared after the await of the '
        'function around it', () async {
      expect(
        await violationsIn('''
  Future<void> refresh(List<int> ids) async {
    await load();
    ids.forEach((id) {
      setState(() {});
    });
  }
'''),
        [reportedAt(4, 7)],
      );
    });

    test('a setState in and after an await for loop', () async {
      expect(
        await violationsIn('''
  Future<void> follow(Stream<int> events) async {
    await for (final event in events) {
      setState(() {});
    }
    setState(() {});
  }
'''),
        [reportedAt(3, 7), reportedAt(5, 5)],
      );
    });

    test('a setState after an await whose callback tests mounted inside: '
        'the test runs only once setState is called, which has thrown by '
        'then', () async {
      expect(
        await violationsIn('''
  Future<void> refresh() async {
    final value = await load();
    setState(() {
      if (mounted) print(value);
    });
    setState(() {
      if (!mounted) return;
      print(value);
    });
  }
'''),
        [reportedAt(3, 5), reportedAt(6, 5)],
      );
    });

    test('a setState in the catch clause and in the finally block of a try '
        'statement whose body awaits', () async {
      expect(
        await violationsIn('''
  Future<void> refresh() async {
    try {
      await load();
      if (!mounted) return;
      setState(() {});
    } on Exception {
      setState(() {});
    } finally {
      setState(() {});
    }
  }
'''),
        [reportedAt(7, 7), reportedAt(9, 7)],
      );
    });

    test('a setState when the mounted check stands before the await', () async {
      expect(
        await violationsIn('''
  Future<void> refresh() async {
    if (!mounted) return;
    await load();
    setState(() {});
  }
'''),
        [reportedAt(4, 5)],
      );
    });

    test('a setState after a second await that follows the mounted '
        'check', () async {
      expect(
        await violationsIn('''
  Future<void> refresh() async {
    await load();
    if (!mounted) return;
    setState(() {});
    await load();
    setState(() {});
  }
'''),
        [reportedAt(6, 5)],
      );
    });

    test('a setState that one path reaches without the mounted check of '
        'another', () async {
      expect(
        await violationsIn('''
  Future<void> refresh(bool careful) async {
    await load();
    if (careful) {
      if (!mounted) return;
    }
    setState(() {});
  }
'''),
        [reportedAt(6, 5)],
      );
    });

    test('a setState after a mounted check that does not leave, and one '
        'where mounted is false', () async {
      expect(
        await violationsIn('''
  Future<void> refresh() async {
    await load();
    if (!mounted) {
      print('gone');
    }
    setState(() {});
    if (mounted) {
      print('here');
    } else {
      setState(() {});
    }
  }
'''),
        [reportedAt(6, 5), reportedAt(10, 7)],
      );
    });

    test('a setState that stands before the await of a loop and runs after '
        'it from the second round on', () async {
      expect(
        await violationsIn('''
  Future<void> poll(int times) async {
    for (var round = 0; round < times; round++) {
      setState(() {});
      await load();
    }
  }
'''),
        [reportedAt(3, 7)],
      );
    });

    test('a setState on the path of a loop or of a switch statement that '
        'made no mounted check', () async {
      expect(
        await violationsIn('''
  Future<void> poll() async {
    while (true) {
      await load();
      if (mounted) continue;
      setState(() {});
    }
  }

  Future<void> apply(int kind) async {
    await load();
    switch (kind) {
      case 0:
        if (!mounted) return;
        setState(() {});
      default:
        setState(() {});
    }
  }
'''),
        [reportedAt(5, 7), reportedAt(16, 9)],
      );
    });

    test('a setState after an await when only an assert or a flag of the '
        "State's own stands between", () async {
      expect(
        await violationsIn('''
  bool disposed = false;

  Future<void> refresh() async {
    await load();
    assert(mounted);
    setState(() {});
  }

  Future<void> reload() async {
    await load();
    if (disposed) return;
    setState(() {});
  }
'''),
        [reportedAt(6, 5), reportedAt(12, 5)],
      );
    });

    test('a setState after an await in a mixin on State', () async {
      final violations = await violationsOf(rule, '''
import 'package:flutter/widgets.dart';

mixin Refreshing<T extends StatefulWidget> on State<T> {
  Future<void> refresh(Future<void> Function() load) async {
    await load();
    setState(() {});
  }
}
''');

      expect(violations, [
        isViolationOf(
          'setstate_after_await',
          const ViolationRange(
            startLine: 6,
            startColumn: 5,
            endLine: 6,
            endColumn: 13,
          ),
        ),
      ]);
    });
  });

  group('setstate_after_await does not report', () {
    test('a setState before the first await, or in a function that does '
        'not await', () async {
      expect(
        await violationsIn('''
  Future<void> refresh() async {
    setState(() {});
    await load();
  }

  void reset() {
    setState(() {});
  }
'''),
        isEmpty,
      );
    });

    test('a setState after an early return on !mounted that follows the '
        'await', () async {
      expect(
        await violationsIn('''
  Future<void> refresh() async {
    await load();
    if (!mounted) return;
    setState(() {});
  }

  Future<void> reload() async {
    await load();
    if (!mounted) {
      print('gone');
      return;
    }
    setState(() {});
  }

  Future<void> restart() async {
    await load();
    if (mounted == false) return;
    setState(() {});
  }

  Future<void> retry() async {
    await load();
    if (!mounted) throw Exception('gone');
    setState(() {});
  }
'''),
        isEmpty,
      );
    });

    test('a setState in an enclosing if (mounted) that follows the '
        'await', () async {
      expect(
        await violationsIn('''
  Future<void> refresh(bool wanted) async {
    await load();
    if (mounted) setState(() {});
    if (mounted) {
      setState(() {});
    }
    if (wanted && mounted) {
      setState(() {});
    }
    mounted ? setState(() {}) : print('gone');
    final done = mounted && update();
    print(done);
  }

  bool update() {
    setState(() {});
    return true;
  }
'''),
        isEmpty,
      );
    });

    test('a setState after a check of the mounted of the context', () async {
      expect(
        await violationsIn('''
  Future<void> refresh() async {
    await load();
    if (!context.mounted) return;
    setState(() {});
  }

  Future<void> reload(BuildContext context) async {
    await load();
    if (context.mounted) setState(() {});
  }
'''),
        isEmpty,
      );
    });

    test('a setState that no path reaches after the await', () async {
      expect(
        await violationsIn('''
  Future<void> refresh(bool again) async {
    if (again) {
      await load();
      return;
    }
    setState(() {});
  }

  Future<void> reload(bool again) async {
    if (again) {
      setState(() {});
    } else {
      await load();
    }
  }
'''),
        isEmpty,
      );
    });

    test('a setState in a loop that checks mounted after its await in each '
        'round', () async {
      expect(
        await violationsIn('''
  Future<void> poll(int times) async {
    for (var round = 0; round < times; round++) {
      await load();
      if (!mounted) return;
      setState(() {});
    }
  }

  Future<void> follow(Stream<int> events) async {
    await for (final event in events) {
      if (!mounted) break;
      setState(() {});
    }
  }
'''),
        isEmpty,
      );
    });

    test('a setState in a loop that a continue or a break to a label '
        'leaves where mounted is false', () async {
      expect(
        await violationsIn('''
  Future<void> poll() async {
    do {
      await load();
      if (!mounted) continue;
      setState(() {});
    } while (mounted);
  }

  Future<void> search(List<int> ids) async {
    outer:
    for (final id in ids) {
      while (true) {
        await load();
        if (!mounted) break outer;
        setState(() => print(id));
        break;
      }
    }
  }
'''),
        isEmpty,
      );
    });

    test('a setState in the finally block of a try statement, inside '
        'if (mounted)', () async {
      expect(
        await violationsIn('''
  bool loading = false;

  Future<void> refresh() async {
    setState(() => loading = true);
    try {
      await load();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }
'''),
        isEmpty,
      );
    });

    test('a setState after a try statement that checks mounted where it '
        'completes', () async {
      expect(
        await violationsIn('''
  Future<void> refresh() async {
    try {
      await load();
      if (!mounted) return;
    } finally {
      print('loaded');
    }
    setState(() {});
  }
'''),
        isEmpty,
      );
    });

    test('a setState after a function that awaits was declared, which does '
        'not suspend the function around it', () async {
      expect(
        await violationsIn('''
  void start() {
    Future<void> run() async {
      await load();
    }

    run();
    setState(() {});
  }
'''),
        isEmpty,
      );
    });

    test('a setState in a callback that is not awaited', () async {
      expect(
        await violationsIn('''
  void start(Stream<int> events) {
    load().then((value) {
      setState(() {});
    });
    events.listen((event) => setState(() {}));
  }
'''),
        isEmpty,
      );
    });

    test('a call of something else that is named setState', () async {
      expect(
        await violationsIn('''
  Future<void> refresh(void Function(void Function()) setState) async {
    await load();
    setState(() {});
  }
'''),
        isEmpty,
      );
    });

    test('a setState of another State', () async {
      expect(
        await violationsIn('''
  Future<void> refresh(GlobalKey<PageState> other) async {
    await load();
    other.currentState?.setState(() {});
  }
'''),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
class State {
  bool get mounted => true;

  void setState(void Function() update) => update();
}

class Counter extends State {
  int count = 0;

  Future<void> refresh(Future<int> Function() load) async {
    final loaded = await load();
    setState(() => count = loaded);
  }
}
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
