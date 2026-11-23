import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import 'setstate_after_await_test.dart' show stateWith;

/// The own-harness tests of the fix of `setstate_after_await`: source
/// before and after, as `assay fix` applies the fix at every violation of a
/// file. They state the same texts as the analyzer-host tests in
/// `setstate_after_await_fix_analyzer_host_test.dart` of the `assay`
/// package; the two files are kept in step.
void main() {
  const rule = SetstateAfterAwait();

  /// A State with the members [members] as `assay fix` leaves it, after it
  /// is asserted that the rule reports nothing in what it leaves.
  Future<String> fixed(String members) async {
    final text = await fixedSource(rule, stateWith(members));
    expect(await violationsOf(rule, text), isEmpty, reason: text);
    return text;
  }

  /// Asserts that the fix is available for none of the violations in a
  /// State with the members [members], of which there is at least one, and
  /// that `assay fix` leaves the State as it is.
  Future<void> expectNoFix(String members) async {
    final source = stateWith(members);
    final violations = await violationsOf(rule, source);
    expect(violations, isNotEmpty);
    expect(
      violations.map((violation) => violation.fixAvailable),
      everyElement(isFalse),
    );
    expect(await fixedSource(rule, source), source);
  }

  group("the fix of setstate_after_await in assay's engine", () {
    test('is available for a setState after an await', () async {
      final violations = await violationsOf(
        rule,
        stateWith('''
  Future<void> refresh() async {
    await load();
    setState(() {});
  }
'''),
      );

      expect(violations.single.fixAvailable, isTrue);
    });

    test('adds the check on a line of its own directly before the statement '
        'that holds the setState, with its indentation', () async {
      expect(
        await fixed('''
  int count = 0;

  Future<void> refresh() async {
    final loaded = await load();
    setState(() {
      count = loaded;
    });
  }
'''),
        stateWith('''
  int count = 0;

  Future<void> refresh() async {
    final loaded = await load();
    if (!mounted) return;
    setState(() {
      count = loaded;
    });
  }
'''),
      );
    });

    test('adds one check for the setState calls after one gap, before the '
        'first of them, and leaves the code between them where it '
        'is', () async {
      expect(
        await fixed('''
  int count = 0;

  Future<void> refresh() async {
    final loaded = await load();
    setState(() => count = loaded);
    count++;
    setState(() => count = loaded);
  }
'''),
        stateWith('''
  int count = 0;

  Future<void> refresh() async {
    final loaded = await load();
    if (!mounted) return;
    setState(() => count = loaded);
    count++;
    setState(() => count = loaded);
  }
'''),
      );
    });

    test('adds a check after each of two gaps', () async {
      expect(
        await fixed('''
  int count = 0;

  Future<void> refresh() async {
    count = await load();
    setState(() {});
    count += await load();
    setState(() {});
  }
'''),
        stateWith('''
  int count = 0;

  Future<void> refresh() async {
    count = await load();
    if (!mounted) return;
    setState(() {});
    count += await load();
    if (!mounted) return;
    setState(() {});
  }
'''),
      );
    });

    test('adds the check inside a nested block, before the setState there, '
        'and one before a setState after the block on the path that skips '
        'it', () async {
      expect(
        await fixed('''
  int count = 0;

  Future<void> refresh(bool all) async {
    count = await load();
    if (all) {
      count++;
      setState(() {});
    }
    setState(() {});
  }
'''),
        stateWith('''
  int count = 0;

  Future<void> refresh(bool all) async {
    count = await load();
    if (all) {
      count++;
      if (!mounted) return;
      setState(() {});
    }
    if (!mounted) return;
    setState(() {});
  }
'''),
      );
    });

    test('adds no check inside a block where the check before it holds for '
        'the setState there too', () async {
      expect(
        await fixed('''
  int count = 0;

  Future<void> refresh(bool all) async {
    count = await load();
    setState(() {});
    if (all) {
      setState(() {});
    }
  }
'''),
        stateWith('''
  int count = 0;

  Future<void> refresh(bool all) async {
    count = await load();
    if (!mounted) return;
    setState(() {});
    if (all) {
      setState(() {});
    }
  }
'''),
      );
    });

    test('adds the check in the body of a loop, where it ends the loop and '
        'the function once the State is gone', () async {
      expect(
        await fixed('''
  int count = 0;

  Future<void> refresh(List<int> ids) async {
    for (final id in ids) {
      setState(() => count = id);
      await load();
    }
  }
'''),
        stateWith('''
  int count = 0;

  Future<void> refresh(List<int> ids) async {
    for (final id in ids) {
      if (!mounted) return;
      setState(() => count = id);
      await load();
    }
  }
'''),
      );
    });

    test('adds the check inside a callback that is declared after the gap, '
        'where it leaves the callback', () async {
      expect(
        await fixed('''
  void later(VoidCallback callback) {}

  Future<void> refresh() async {
    await load();
    later(() {
      setState(() {});
    });
  }
'''),
        stateWith('''
  void later(VoidCallback callback) {}

  Future<void> refresh() async {
    await load();
    later(() {
      if (!mounted) return;
      setState(() {});
    });
  }
'''),
      );
    });

    test('adds the check inside a local function that is declared after '
        'the gap, where it leaves the local function', () async {
      expect(
        await fixed('''
  void later(VoidCallback callback) {}

  Future<void> refresh() async {
    await load();
    void show() {
      setState(() {});
    }

    later(show);
  }
'''),
        stateWith('''
  void later(VoidCallback callback) {}

  Future<void> refresh() async {
    await load();
    void show() {
      if (!mounted) return;
      setState(() {});
    }

    later(show);
  }
'''),
      );
    });

    test('adds the check above the comments directly before the statement, '
        'which stay with it, and below a comment at the end of the line '
        'before', () async {
      expect(
        await fixed('''
  Future<void> refresh() async {
    await load(); // Takes a while.
    // Shows what was loaded.
    setState(() {});
  }
'''),
        stateWith('''
  Future<void> refresh() async {
    await load(); // Takes a while.
    if (!mounted) return;
    // Shows what was loaded.
    setState(() {});
  }
'''),
      );
    });

    test('adds the check with the line breaks of the file', () async {
      final source = stateWith('''
  Future<void> refresh() async {
    await load();
    setState(() {});
  }
''').replaceAll('\n', '\r\n');

      expect(
        await fixedSource(rule, source),
        stateWith('''
  Future<void> refresh() async {
    await load();
    if (!mounted) return;
    setState(() {});
  }
''').replaceAll('\n', '\r\n'),
      );
    });

    test('adds the check on the line of the statement, directly before it, '
        'where the statement follows other code on its line', () async {
      expect(
        await fixed('''
  Future<void> refresh() async {
    { await load(); setState(() {}); }
  }
'''),
        stateWith('''
  Future<void> refresh() async {
    { await load(); if (!mounted) return; setState(() {}); }
  }
'''),
      );
    });

    test('adds the check in a mixin on State', () async {
      expect(
        await fixed('''
  @override
  Widget build(BuildContext context) => const SizedBox();
}

mixin Refreshing on State<Page> {
  Future<void> refresh() async {
    await load();
    setState(() {});
  }
'''),
        stateWith('''
  @override
  Widget build(BuildContext context) => const SizedBox();
}

mixin Refreshing on State<Page> {
  Future<void> refresh() async {
    await load();
    if (!mounted) return;
    setState(() {});
  }
'''),
      );
    });
  });

  group('the fix of setstate_after_await is not available', () {
    test('where the function returns a value, which leaving it would '
        'need', () async {
      await expectNoFix('''
  Future<bool> save() async {
    await load();
    setState(() {});
    return true;
  }
''');
    });

    test('in a finally block, where a return would drop an error on its '
        'way', () async {
      await expectNoFix('''
  bool saving = false;

  Future<void> save() async {
    try {
      await load();
    } finally {
      setState(() => saving = false);
    }
  }
''');
    });

    test('where the gap is in the statement that holds the setState, so no '
        'check before the statement closes it', () async {
      await expectNoFix('''
  Future<void> refresh() async {
    if (await load() > 0) setState(() {});
  }
''');
    });

    test('where mounted would not be the mounted of the State, as a local '
        'variable takes the name', () async {
      await expectNoFix('''
  Future<void> refresh() async {
    final mounted = await load();
    setState(() {});
    if (mounted > 0) return;
  }
''');
    });

    test('where mounted would not be the mounted of the State, as the State '
        'declares one of its own', () async {
      await expectNoFix('''
  @override
  bool get mounted => true;

  Future<void> refresh() async {
    await load();
    setState(() {});
  }
''');
    });

    test('where a setState in a function written as an expression has no '
        'statement to stand before', () async {
      await expectNoFix('''
  VoidCallback update(int value) => () {};

  Future<void> refresh() async => setState(update(await load()));
''');
    });
  });
}
