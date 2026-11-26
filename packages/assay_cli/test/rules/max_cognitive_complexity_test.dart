import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = MaxCognitiveComplexity();

  /// A violation that covers [text], the name of a function or the
  /// parameter list of a closure, which starts at [line]:[column].
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'max_cognitive_complexity',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  /// The violations of the rule in [source] when its limit is [max], and
  /// when it has none if [max] is `null`.
  Future<List<ResultViolation>> violationsUnder(int? max, String source) =>
      violationsOf(rule, source, parameters: {'max': ?max});

  group('max_cognitive_complexity declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix', () {
      expect(rule.name, 'max_cognitive_complexity');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix, isNull);
      expect(rule.security, isNull);
      expect(rule.reportedBySdk, isNull);
    });

    test('that it takes over the violations of max_cyclomatic_complexity '
        'and max_nesting_depth, which report the same function, and of '
        'no other limit rule', () {
      expect(rule.takesOver, {
        'max_cyclomatic_complexity',
        'max_nesting_depth',
      });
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

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
      expect(
        rule.documentationAddress.pathSegments.last,
        'max_cognitive_complexity',
      );
    });
  });

  group('max_cognitive_complexity reports', () {
    test('a function with a higher cognitive complexity than the limit, at '
        'its name, with a message that names its cognitive complexity, the '
        'limit, its cyclomatic complexity and its nesting depth, and with '
        'the how-to-fix text of the rule', () async {
      final violations = await violationsUnder(6, _deep);

      expect(violations, [reportedAt(1, 5, 'deep')]);
      expect(
        violations.single.message,
        'This function has a cognitive complexity of 7, which is over the '
        'limit of 6; its cyclomatic complexity is 5 and its nesting depth 3.',
      );
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a function whose flow is flat but broken often, with each of its '
        'values in the message', () async {
      final violations = await violationsUnder(3, '''
String label(int count, bool loud) {
  if (count == 0) return 'none';
  if (count == 1) return 'one';
  if (count < 10 && !loud) return 'some';
  return loud ? 'MANY' : 'many';
}
''');

      expect(violations, [reportedAt(1, 8, 'label')]);
      expect(
        violations.single.message,
        'This function has a cognitive complexity of 5, which is over the '
        'limit of 3; its cyclomatic complexity is 6 and its nesting depth 1.',
      );
    });

    test('a method, a getter, a setter, an operator and a constructor that '
        'has a body, each at its name, its initializers counted with its '
        'body', () async {
      final violations = await violationsUnder(1, '''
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
''');

      expect(violations, [
        reportedAt(2, 3, 'Cart'),
        reportedAt(6, 3, 'Cart.copy'),
        reportedAt(12, 11, 'twice'),
        reportedAt(14, 7, 'half'),
        reportedAt(18, 17, '+'),
        reportedAt(21, 8, 'check'),
      ]);
    });

    test('a local function at its name and a closure at its parameter list '
        'for their own breaks, and not the function around them', () async {
      final violations = await violationsUnder(1, '''
external List<int> where(List<int> items, bool Function(int item) wanted);

List<int> select(List<int> items, int low, int high) {
  bool inside(int item) {
    if (item < low || item > high) return false;
    return true;
  }

  return where(items, (item) => item.isEven && inside(item) || item == 0);
}
''');

      expect(violations, [
        reportedAt(4, 8, 'inside'),
        reportedAt(9, 23, '(item)'),
      ]);
    });
  });

  group('max_cognitive_complexity does not report', () {
    test('a function whose cognitive complexity equals the limit', () async {
      final violations = await violationsUnder(7, _deep);

      expect(violations, isEmpty);
    });

    test('a function whose cognitive complexity is under the limit', () async {
      final violations = await violationsUnder(8, _deep);

      expect(violations, isEmpty);
    });

    test('a function for the breaks of the functions declared inside '
        'it', () async {
      final violations = await violationsUnder(2, '''
external void each(List<int> items, void Function(int item) visit);

void report(List<int> items, bool loud) {
  each(items, (item) {
    if (item > 0 && loud) print(item);
  });
  each(items, (item) {
    if (item < 0 || loud) print(-item);
  });
}
''');

      expect(violations, isEmpty);
    });

    test('a function whose loop and if add up to the limit, for what breaks '
        'no flow: a try and a finally, which add no level, ??, ??=, ?., a ! '
        'after a value, a cascade, an assert, a jump with no label and the '
        '|| of a pattern', () async {
      final violations = await violationsUnder(3, '''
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
''');

      expect(violations, isEmpty);
    });

    test('any function when no limit is given', () async {
      final violations = await violationsUnder(null, _deep);

      expect(violations, isEmpty);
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
