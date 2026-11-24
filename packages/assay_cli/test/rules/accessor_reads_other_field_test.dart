import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AccessorReadsOtherField();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'accessor_reads_other_field',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('accessor_reads_other_field declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with no fix', () {
      expect(rule.name, 'accessor_reads_other_field');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('accessor_reads_other_field reports', () {
    test('a copied getter that reads the field of the getter it was copied '
        'from, at its name, with the message and the how-to-fix text of the '
        'rule', () async {
      final violations = await violationsOf(rule, '''
class Size {
  Size(this._width, this._height);
  final int _width;
  final int _height;

  int get width => _width;
  int get height => _width;
}
''');

      expect(violations, [reportedAt(7, 11, 'height')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a getter in a block and through this, a setter, both of which '
        'leave their own field unused, and a getter that reads the field of '
        'another member', () async {
      final violations = await violationsOf(rule, '''
class Box {
  int _width = 0;
  int _height = 0;
  int _depth = 0;

  int get width {
    return this._height;
  }

  set depth(int value) => _width = value;

  set height(int value) {
    _height = value;
  }

  int get height => _height;
  int get area => _depth;
}
''');

      expect(violations, [
        reportedAt(6, 11, 'width'),
        reportedAt(10, 7, 'depth'),
        reportedAt(17, 11, 'area'),
      ]);
    });
  });

  group('accessor_reads_other_field does not report', () {
    test('an accessor whose field has a name of its own, and one that '
        'computes its value', () async {
      final violations = await violationsOf(rule, '''
class Items<T> {
  final List<T> _list = [];
  int _n = 0;

  List<T> get items => _list;
  int get count => _n;
  int get length => _list.length;
  set total(int value) => _n = value * 2;
}
''');

      expect(violations, isEmpty);
    });

    test('an accessor marked as deprecated, which keeps an old name, and '
        'one that reads its own field', () async {
      final violations = await violationsOf(rule, '''
class Size {
  Size(this._width);
  final int _width;

  int get width => _width;

  @Deprecated('Use width.')
  int get w => _width;
}
''');

      expect(violations, isEmpty);
    });

    test('a getter that reads a variable that is no field of the class, and '
        'a method', () async {
      final violations = await violationsOf(rule, '''
int _height = 0;

class Size {
  int _width = 0;

  int get width => _height;
  int height() => _width;
}
''');

      expect(violations, isEmpty);
    });
  });

  group("accessor_reads_other_field, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
class Size {
  Size(this._width, this._height);
  final int _width;
  final int _height;

  int get width => _width;
  // The square's height is its width; the field stays for the old format.
  // ignore: accessor_reads_other_field
  int get height => _width;
  int get depth => _height;
}
''');

      expect(violations, [reportedAt(10, 11, 'depth')]);
    });
  });
}
