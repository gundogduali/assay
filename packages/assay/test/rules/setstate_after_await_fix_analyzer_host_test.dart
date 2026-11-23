import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import 'setstate_after_await_analyzer_host_test.dart' show stateWith;

/// The analyzer-host tests of the fix of `setstate_after_await`: source
/// before and after, as the editor applies the fix at one violation. They
/// state the same texts as the own-harness tests in
/// `setstate_after_await_fix_test.dart` of the `assay_cli` package; the two
/// files are kept in step. Where `assay fix` applies the fixes of several
/// violations in one pass, the editor applies the fix of one: the tests
/// here apply it at each violation in turn, from the first, until the
/// rule reports nothing.
void main() {
  const rule = SetstateAfterAwait();

  /// [source] as the editor leaves it once the fix is applied at the first
  /// violation, then at the first violation of the text that leaves, and so
  /// on until the rule reports nothing. Asserts that the fix is offered at
  /// each of them.
  Future<String> fixedSource(String source) async {
    var text = source;
    while (true) {
      String? next;
      var reported = false;
      await inAnalyzerHost(rule, (host) async {
        final violations = host.violationsAmong(await host.diagnosticsOf(text));
        reported = violations.isNotEmpty;
        if (reported) next = await host.fixedAt(text);
      });
      if (!reported) return text;
      text = next ?? fail('The editor was offered no fix in:\n$text');
    }
  }

  /// A State with the members [members] as the editor leaves it, see
  /// [fixedSource].
  Future<String> fixed(String members) => fixedSource(stateWith(members));

  /// Asserts that the editor is offered no fix at any of the violations in
  /// a State with the members [members], of which there is at least one.
  Future<void> expectNoFix(String members) async {
    final source = stateWith(members);
    await inAnalyzerHost(rule, (host) async {
      final count = host
          .violationsAmong(await host.diagnosticsOf(source))
          .length;
      expect(count, greaterThan(0));
      for (var at = 0; at < count; at++) {
        expect(await host.fixAt(source, at: at), isNull);
      }
    });
  }

  group('the fix of setstate_after_await in the analyzer host', () {
    test('is offered as adding the check, under a kind of its own', () async {
      await inAnalyzerHost(rule, (host) async {
        final fix = await host.fixAt(
          stateWith('''
  Future<void> refresh() async {
    await load();
    setState(() {});
  }
'''),
        );

        expect(fix?.message, "Add 'if (!mounted) return;' before the call");
        expect(fix?.id, 'assay.fix.setstate_after_await');
      });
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

    test('adds, at any of the setState calls after one gap, the one check '
        'before the first of them', () async {
      final source = stateWith('''
  int count = 0;

  Future<void> refresh() async {
    final loaded = await load();
    setState(() => count = loaded);
    count++;
    setState(() => count = loaded);
  }
''');
      await inAnalyzerHost(rule, (host) async {
        final atFirst = await host.fixedAt(source);
        expect(atFirst, contains('if (!mounted) return;'));
        expect(await host.fixedAt(source, at: 1), atFirst);
      });
    });

    test('adds, at a setState after the second of two gaps, the check after '
        'that gap only', () async {
      await inAnalyzerHost(rule, (host) async {
        expect(
          await host.fixedAt(
            stateWith('''
  int count = 0;

  Future<void> refresh() async {
    count = await load();
    setState(() {});
    count += await load();
    setState(() {});
  }
'''),
            at: 1,
          ),
          stateWith('''
  int count = 0;

  Future<void> refresh() async {
    count = await load();
    setState(() {});
    count += await load();
    if (!mounted) return;
    setState(() {});
  }
'''),
        );
      });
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
        await fixedSource(source),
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
