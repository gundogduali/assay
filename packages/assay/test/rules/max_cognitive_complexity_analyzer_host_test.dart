import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `max_cognitive_complexity`. They state the same
/// places as the own-harness tests in `max_cognitive_complexity_test.dart`;
/// the two files are kept in step.
void main() {
  const rule = MaxCognitiveComplexity();

  /// The range of [text], the name of a function or the parameter list of a
  /// closure, which starts at [line]:[column].
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  /// Asserts that the rule reports [source] at exactly [places] when its
  /// limit is [max], and when it has none if [max] is `null`.
  Future<void> expectViolations(
    String source,
    List<ViolationRange> places, {
    required int? max,
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations(source, places),
    parameters: SetRuleParameters(values: {'max': ?max}),
  );

  group('max_cognitive_complexity reports in the analyzer host', () {
    test('a function with a higher cognitive complexity than the limit, at '
        'its name, at info severity, with a message that names its '
        'cognitive complexity, the limit, its cyclomatic complexity and its '
        'nesting depth, and with the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(_deep, [at(1, 5, 'deep')]);

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(
          diagnostic.message,
          'This function has a cognitive complexity of 7, which is over the '
          'limit of 6; its cyclomatic complexity is 5 and its nesting depth 3.',
        );
        expect(diagnostic.correctionMessage, rule.howToFix);
      }, parameters: const SetRuleParameters(values: {'max': 6}));
    });

    test('a function whose flow is flat but broken often', () async {
      await expectViolations(
        '''
String label(int count, bool loud) {
  if (count == 0) return 'none';
  if (count == 1) return 'one';
  if (count < 10 && !loud) return 'some';
  return loud ? 'MANY' : 'many';
}
''',
        [at(1, 8, 'label')],
        max: 3,
      );
    });

    test('a method, a getter, a setter, an operator and a constructor that '
        'has a body, each at its name, its initializers counted with its '
        'body', () async {
      await expectViolations(
        '''
class Cart {
  Cart(int count, bool keep) : count = count < 0 && !keep ? 0 : count {
    check();
  }

  Cart.copy(Cart? other, bool keep) : count = 0 {
    if (other != null && keep) count = other.count;
  }

  int count;

  int get twice => count > 0 && count < 100 ? count * 2 : 0;

  set half(int value) {
    if (value > 0 || value < -10) count = value * 2;
  }

  Cart operator +(Cart? other) =>
      other != null && other.count > 0 ? Cart(count + other.count, true) : this;

  void check() {
    if (count < 0 || count > 1000) count = 0;
  }
}
''',
        [
          at(2, 3, 'Cart'),
          at(6, 3, 'Cart.copy'),
          at(12, 11, 'twice'),
          at(14, 7, 'half'),
          at(18, 17, '+'),
          at(21, 8, 'check'),
        ],
        max: 1,
      );
    });

    test('a local function at its name and a closure at its parameter list '
        'for their own breaks, and not the function around them', () async {
      await expectViolations(
        '''
external List<int> where(List<int> items, bool Function(int item) wanted);

List<int> select(List<int> items, int low, int high) {
  bool inside(int item) {
    if (item < low || item > high) return false;
    return true;
  }

  return where(items, (item) => item.isEven && inside(item) || item == 0);
}
''',
        [at(4, 8, 'inside'), at(9, 23, '(item)')],
        max: 1,
      );
    });
  });

  group('max_cognitive_complexity does not report in the analyzer host', () {
    test('a function whose cognitive complexity equals the limit', () async {
      await expectViolations(_deep, const [], max: 7);
    });

    test('a function whose cognitive complexity is under the limit', () async {
      await expectViolations(_deep, const [], max: 8);
    });

    test('a function for the breaks of the functions declared inside '
        'it', () async {
      await expectViolations(
        '''
external void each(List<int> items, void Function(int item) visit);

void report(List<int> items, bool loud) {
  each(items, (item) {
    if (item > 0 && loud) print(item);
  });
  each(items, (item) {
    if (item < 0 || loud) print(-item);
  });
}
''',
        const [],
        max: 2,
      );
    });

    test('a function whose loop and if add up to the limit, for what breaks '
        'no flow: a try and a finally, which add no level, ??, ??=, ?., a ! '
        'after a value, a cascade, an assert, a jump with no label and the '
        '|| of a pattern', () async {
      await expectViolations(
        '''
int length(String? text, int? fallback, List<int> items) {
  fallback ??= 0;
  final measured = text?.length ?? fallback;
  try {
    assert(items.isNotEmpty && measured >= 0 || text == null);
    items
      ..add(measured)
      ..add(text!.length);
    while (items.length > 3) {
      if (items.first case 0 || 1) break;
      items.removeLast();
    }
    return items.length;
  } finally {
    items.clear();
  }
}
''',
        const [],
        max: 3,
      );
    });

    test('any function when no limit is given', () async {
      await expectViolations(_deep, const [], max: null);
    });
  });
}

/// A function of cognitive complexity 7: two nested loops and an `if` on a
/// `&&` inside them. Its cyclomatic complexity is 5 and its nesting depth
/// 3.
const _deep = '''
int deep(List<List<int>> rows, bool strict) {
  var sum = 0;
  for (final row in rows) {
    for (final item in row) {
      if (item > 0 && strict) {
        sum += item;
      }
    }
  }
  return sum;
}
''';
