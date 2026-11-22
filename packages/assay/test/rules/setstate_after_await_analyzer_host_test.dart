import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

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

/// The analyzer-host tests of `setstate_after_await`. They state the same
/// places as the own-harness tests in `setstate_after_await_test.dart`; the
/// two files are kept in step.
void main() {
  const rule = SetstateAfterAwait();

  /// The range of the word `setState` at [column] of line [line] of the
  /// members given to [stateWith].
  ViolationRange at(int line, int column) => ViolationRange(
    startLine: linesBefore + line,
    startColumn: column,
    endLine: linesBefore + line,
    endColumn: column + 'setState'.length,
  );

  /// Asserts that the rule reports a State with the members [members] at
  /// exactly [places].
  Future<void> expectViolations(String members, List<ViolationRange> places) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(stateWith(members), places),
      );

  group('setstate_after_await reports in the analyzer host', () {
    test('a setState after an await, at the word setState, with the message '
        'and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          stateWith('''
  int count = 0;

  Future<void> refresh() async {
    final loaded = await load();
    setState(() {
      count = loaded;
    });
  }
'''),
          [at(5, 5)],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a setState on this and on super after an await', () async {
      await expectViolations(
        '''
  Future<void> refresh() async {
    await load();
    this.setState(() {});
    super.setState(() {});
  }
''',
        [at(3, 10), at(4, 11)],
      );
    });

    test('a setState after an await in a function that is declared inside '
        'a method', () async {
      await expectViolations(
        '''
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
''',
        [at(3, 5), at(9, 7)],
      );
    });

    test('a setState in a function that is declared after the await of the '
        'function around it', () async {
      await expectViolations(
        '''
  Future<void> refresh(List<int> ids) async {
    await load();
    ids.forEach((id) {
      setState(() {});
    });
  }
''',
        [at(4, 7)],
      );
    });

    test('a setState in and after an await for loop', () async {
      await expectViolations(
        '''
  Future<void> follow(Stream<int> events) async {
    await for (final event in events) {
      setState(() {});
    }
    setState(() {});
  }
''',
        [at(3, 7), at(5, 5)],
      );
    });

    test('a setState in the catch clause and in the finally block of a try '
        'statement whose body awaits', () async {
      await expectViolations(
        '''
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
''',
        [at(7, 7), at(9, 7)],
      );
    });

    test('a setState when the mounted check stands before the await', () async {
      await expectViolations(
        '''
  Future<void> refresh() async {
    if (!mounted) return;
    await load();
    setState(() {});
  }
''',
        [at(4, 5)],
      );
    });

    test('a setState after a second await that follows the mounted '
        'check', () async {
      await expectViolations(
        '''
  Future<void> refresh() async {
    await load();
    if (!mounted) return;
    setState(() {});
    await load();
    setState(() {});
  }
''',
        [at(6, 5)],
      );
    });

    test('a setState that one path reaches without the mounted check of '
        'another', () async {
      await expectViolations(
        '''
  Future<void> refresh(bool careful) async {
    await load();
    if (careful) {
      if (!mounted) return;
    }
    setState(() {});
  }
''',
        [at(6, 5)],
      );
    });

    test('a setState after a mounted check that does not leave, and one '
        'where mounted is false', () async {
      await expectViolations(
        '''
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
''',
        [at(6, 5), at(10, 7)],
      );
    });

    test('a setState that stands before the await of a loop and runs after '
        'it from the second round on', () async {
      await expectViolations(
        '''
  Future<void> poll(int times) async {
    for (var round = 0; round < times; round++) {
      setState(() {});
      await load();
    }
  }
''',
        [at(3, 7)],
      );
    });

    test('a setState on the path of a loop or of a switch statement that '
        'made no mounted check', () async {
      await expectViolations(
        '''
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
''',
        [at(5, 7), at(16, 9)],
      );
    });

    test('a setState after an await when only an assert or a flag of the '
        "State's own stands between", () async {
      await expectViolations(
        '''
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
''',
        [at(6, 5), at(12, 5)],
      );
    });

    test('a setState after an await in a mixin on State', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(
          '''
import 'package:flutter/widgets.dart';

mixin Refreshing<T extends StatefulWidget> on State<T> {
  Future<void> refresh(Future<void> Function() load) async {
    await load();
    setState(() {});
  }
}
''',
          const [
            ViolationRange(
              startLine: 6,
              startColumn: 5,
              endLine: 6,
              endColumn: 13,
            ),
          ],
        ),
      );
    });
  });

  group('setstate_after_await does not report in the analyzer host', () {
    test('a setState before the first await, or in a function that does '
        'not await', () async {
      await expectViolations('''
  Future<void> refresh() async {
    setState(() {});
    await load();
  }

  void reset() {
    setState(() {});
  }
''', const []);
    });

    test('a setState after an early return on !mounted that follows the '
        'await', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a setState in an enclosing if (mounted) that follows the '
        'await', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a setState after a check of the mounted of the context', () async {
      await expectViolations('''
  Future<void> refresh() async {
    await load();
    if (!context.mounted) return;
    setState(() {});
  }

  Future<void> reload(BuildContext context) async {
    await load();
    if (context.mounted) setState(() {});
  }
''', const []);
    });

    test('a setState that no path reaches after the await', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a setState in a loop that checks mounted after its await in each '
        'round', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a setState in a loop that a continue or a break to a label '
        'leaves where mounted is false', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a setState in the finally block of a try statement, inside '
        'if (mounted)', () async {
      await expectViolations('''
  bool loading = false;

  Future<void> refresh() async {
    setState(() => loading = true);
    try {
      await load();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }
''', const []);
    });

    test('a setState after a try statement that checks mounted where it '
        'completes', () async {
      await expectViolations('''
  Future<void> refresh() async {
    try {
      await load();
      if (!mounted) return;
    } finally {
      print('loaded');
    }
    setState(() {});
  }
''', const []);
    });

    test('a setState after a function that awaits was declared, which does '
        'not suspend the function around it', () async {
      await expectViolations('''
  void start() {
    Future<void> run() async {
      await load();
    }

    run();
    setState(() {});
  }
''', const []);
    });

    test('a setState in a callback that is not awaited', () async {
      await expectViolations('''
  void start(Stream<int> events) {
    load().then((value) {
      setState(() {});
    });
    events.listen((event) => setState(() {}));
  }
''', const []);
    });

    test('a call of something else that is named setState', () async {
      await expectViolations('''
  Future<void> refresh(void Function(void Function()) setState) async {
    await load();
    setState(() {});
  }
''', const []);
    });

    test('a setState of another State', () async {
      await expectViolations('''
  Future<void> refresh(GlobalKey<PageState> other) async {
    await load();
    other.currentState?.setState(() {});
  }
''', const []);
    });

    test('anything in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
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
''', const []),
      );
    });
  });
}
