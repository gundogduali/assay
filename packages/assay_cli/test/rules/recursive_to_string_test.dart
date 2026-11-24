import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = RecursiveToString();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'recursive_to_string',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('recursive_to_string declares', () {
    test(
      'that it is a blocking Dart rule whose lowest preset is '
      'recommended, without a fix and without rule parameters of its own',
      () {
        expect(rule.name, 'recursive_to_string');
        expect(rule.tier, Tier.blocking);
        expect(rule.scope, RuleScope.dart);
        expect(rule.lowestPreset, Preset.recommended);
        expect(rule.fix, isNull);
        expect(rule.parameterSchema.own, isEmpty);
      },
    );

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('recursive_to_string reports', () {
    test(r'an interpolation of $this in a toString, with the message and '
        'the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, r'''
class Point {
  final int x = 0;

  @override
  String toString() => 'Point($x, $this)';
}
''');

      expect(violations, [reportedAt(5, 36, 'this')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test(r'${this} in braces, this.toString(), toString() without a '
        'receiver and a write of this to a string buffer, in a class, a '
        'mixin and an enum', () async {
      final violations = await violationsOf(rule, r'''
class Point {
  @override
  String toString() => 'Point(${this})';
}

mixin Named {
  @override
  String toString() {
    if (identical(this, this)) return this.toString();
    return toString();
  }
}

enum Stage {
  open;

  @override
  String toString() {
    final buffer = StringBuffer()..write('Stage ');
    buffer.write(this);
    return '$buffer';
  }
}
''');

      expect(violations, [
        reportedAt(3, 33, 'this'),
        reportedAt(9, 39, 'this.toString()'),
        reportedAt(10, 12, 'toString()'),
        reportedAt(20, 5, 'buffer.write(this)'),
      ]);
    });
  });

  group('recursive_to_string does not report', () {
    test('super.toString(), the text of a field or of another object, and a '
        'method of another name', () async {
      final violations = await violationsOf(rule, r'''
class Point {
  Point(this.other);

  final Object other;

  @override
  String toString() => 'Point(${super.toString()}, $other, ${other.toString()})';

  String describe() => 'Point $this';
}
''');

      expect(violations, isEmpty);
    });

    test('this inside a closure of the toString, which may run where the '
        'object is made text otherwise', () async {
      final violations = await violationsOf(rule, r'''
class Point {
  @override
  String toString() {
    final later = () => '$this';
    return later.runtimeType.toString();
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a write of this to something that is no sink of text', () async {
      final violations = await violationsOf(rule, '''
class Log {
  void write(Object value) {}
}

class Point {
  Point(this.log);

  final Log log;

  @override
  String toString() {
    log.write(this);
    return 'Point';
  }
}
''');

      expect(violations, isEmpty);
    });
  });

  group("recursive_to_string, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, r'''
class Point {
  @override
  String toString() =>
      // The test of the overflow needs it.
      // ignore: recursive_to_string
      '$this'
      '$this';
}
''');

      expect(violations, [reportedAt(7, 9, 'this')]);
    });
  });
}
