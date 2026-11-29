import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `overwritten_before_read`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = OverwrittenBeforeRead();

  /// Asserts that the rule reports [source] exactly at the first appearance
  /// of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts) rangeOfText(source, text),
        ]),
      );

  /// [source] as the fix leaves it, applied at the violation that is [at]
  /// in source order, or `null` where no fix is offered there.
  Future<String?> fixed(String source, {int at = 0}) async {
    String? text;
    await inAnalyzerHost(rule, (host) async {
      text = await host.fixedAt(source, at: at);
    });
    return text;
  }

  group('overwritten_before_read in the analyzer host', () {
    test('a value replaced before it is read', () async {
      await expectViolations(
        '''
int size(List<int> items) {
  var count = 0;
  count = items.length;
  return count;
}
''',
        ['count = 0'],
      );
    });

    test('nothing for a value read first and one a closure sees', () async {
      await expectViolations('''
int size(List<int> items) {
  var count = 0;
  print(count);
  count = items.length;
  var seen = 0;
  final show = () => seen;
  seen = 1;
  seen = 2;
  return count + show();
}
''', []);
    });

    test('nothing for writes inside a closure to a variable that another '
        'closure of the function around it reads', () async {
      await expectViolations('''
Future<int> fetch() async => 0;

void watch(void Function(void Function(int)) listen, void Function(int) add) {
  var isPolling = false;
  late final Future<void> Function() poll;
  poll = () async {
    if (isPolling) return;
    isPolling = true;
    final result = await fetch();
    isPolling = false;
    add(result);
  };
  listen((status) {
    if (isPolling) return;
    poll();
  });
}
''', []);
    });

    test('a variable that a closure declares, beside closures of the function '
        'around it', () async {
      await expectViolations(
        '''
void Function() later(List<int> items) {
  var shown = 0;
  final show = () => print(shown);
  return () {
    var count = 0;
    count = items.length;
    show();
    print(count);
  };
}
''',
        ['count = 0'],
      );
    });

    test('nothing for a late variable, whether the first of the two writes '
        'is its declaration or an assignment', () async {
      await expectViolations('''
int lazy(int Function() compute) {
  late int first;
  first = 1;
  first = 2;
  late var second = compute();
  second = 2;
  second = 3;
  late final int third;
  third = compute();
  return first + second + third;
}
''', []);
    });

    test('the fix applies at the violation', () async {
      expect(
        await fixed('''
int size(List<int> items) {
  int count = 0;
  count = items.length;
  return count;
}
'''),
        '''
int size(List<int> items) {
  int count;
  count = items.length;
  return count;
}
''',
      );
    });
  });
}
