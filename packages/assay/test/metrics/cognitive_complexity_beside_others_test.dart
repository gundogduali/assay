import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/parsed_source.dart';

/// Functions where the three complexity metrics agree and where they part:
/// among them `nameOf` and `deeplyNested` of the metric report's fixture
/// project, and `sumOf` and `isEarly` of the fixture application of the
/// rule matrix, as they are written there.
const _source = '''
String nameOf(int digit) {
  switch (digit) {
    case 0:
      return 'zero';
    case 1:
      return 'one';
    case 2:
      return 'two';
    case 3:
      return 'three';
    case 4:
      return 'four';
    case 5:
      return 'five';
    case 6:
      return 'six';
    case 7:
      return 'seven';
    case 8:
      return 'eight';
    case 9:
      return 'nine';
  }
  return 'many';
}

bool isEarly(String letter) =>
    letter == 'a' ||
    letter == 'b' ||
    letter == 'c' ||
    letter == 'd' ||
    letter == 'e' ||
    letter == 'f' ||
    letter == 'g' ||
    letter == 'h' ||
    letter == 'i' ||
    letter == 'j' ||
    letter == 'k' ||
    letter == 'l' ||
    letter == 'm' ||
    letter == 'n' ||
    letter == 'o' ||
    letter == 'p';

int allPositive(int a, int b, int c, int d) {
  if (a > 0 && b > 0 && c > 0 && d > 0) return 1;
  return 0;
}

int band(int a) {
  if (a > 1000) {
    return 4;
  } else if (a > 100) {
    return 3;
  } else if (a > 10) {
    return 2;
  } else if (a > 0) {
    return 1;
  } else {
    return 0;
  }
}

int nestedIfs(int a, int b, int c) {
  if (a > 0) {
    if (b > 0) {
      if (c > 0) {
        return a > b ? a : b;
      }
    }
  }
  return 0;
}

int deeplyNested(List<List<int>> rows) {
  var count = 0;
  for (final row in rows) {
    for (final cell in row) {
      if (cell > 0) {
        while (count < cell) {
          count++;
        }
      }
    }
  }
  return count;
}

int sumOf(List<List<List<List<List<int>>>>> grid) {
  var sum = 0;
  for (final plane in grid) {
    for (final row in plane) {
      for (final cell in row) {
        for (final part in cell) {
          for (final number in part) {
            sum += number;
          }
        }
      }
    }
  }
  return sum;
}
''';

void main() {
  final parsed = ParsedSource(_source);

  /// The cyclomatic complexity, the nesting depth and the cognitive
  /// complexity of the function named [name].
  (int, int, int) valuesOf(String name) {
    final function = parsed.function(name);
    return (
      cyclomaticComplexityOf(function),
      nestingDepthOf(function),
      cognitiveComplexityOf(function),
    );
  }

  group('beside the cyclomatic complexity and the nesting depth, the '
      'cognitive complexity of a function', () {
    test('is low on a flat switch and on a long chain of one operator, '
        'where only the cyclomatic complexity is high', () {
      expect(valuesOf('nameOf'), (11, 1, 1));
      expect(valuesOf('isEarly'), (16, 0, 1));
      expect(valuesOf('allPositive'), (5, 1, 2));
    });

    test('counts each branch of a chain of else if once, at no level', () {
      expect(valuesOf('band'), (5, 1, 5));
    });

    test('grows with each level on deep, branching code, where the other '
        'two grow as well', () {
      expect(valuesOf('nestedIfs'), (5, 3, 10));
      expect(valuesOf('deeplyNested'), (5, 4, 10));
      expect(valuesOf('sumOf'), (6, 5, 15));
    });
  });
}
