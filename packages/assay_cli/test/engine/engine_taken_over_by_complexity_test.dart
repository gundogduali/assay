import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/memory_project.dart';

/// One function over two or three limits of its complexity is one violation
/// in assay's engine: where max_cognitive_complexity judges a file, a
/// function it reports carries its violation alone, and the violations of
/// max_cyclomatic_complexity and max_nesting_depth at that function are
/// taken over; where it does not judge the file, or reports no function
/// there, those two report as they always do. The test of the plugin
/// adapter in the `assay` package states the same for the analyzer host.
void main() {
  final rules = RuleRegistry(const [
    MaxCyclomaticComplexity(),
    MaxNestingDepth(),
    MaxCognitiveComplexity(),
  ]);

  const all = [
    'max_cyclomatic_complexity',
    'max_nesting_depth',
    'max_cognitive_complexity',
  ];

  /// What the engine reports in [files] under a preset that switches on the
  /// rules named [rulesOn], where the root options file gives cyclomatic
  /// complexity the limit 3, nesting depth 2, and max_cognitive_complexity
  /// the rule parameters [cognitive], written as a map.
  Future<AssayResult> judge(
    Map<String, String> files, {
    Iterable<String> rulesOn = all,
    String cognitive = '{max: 5}',
  }) async {
    final project = memoryProject({
      'analysis_options.yaml':
          '''
${adoptsPreset}assay:
  rules:
    max_cyclomatic_complexity: {max: 3}
    max_nesting_depth: {max: 2}
    max_cognitive_complexity: $cognitive
''',
      ...files,
    }, rulesOn: rulesOn);
    try {
      final configuration = project.readConfiguration(rules);
      expect(configuration.errors, isEmpty);
      return await Engine(rules: rules).judge(project, configuration);
    } finally {
      await project.dispose();
    }
  }

  String place(ResultViolation violation) =>
      '${violation.rule} ${violation.file}:${violation.range.startLine}:'
      '${violation.range.startColumn}';

  /// What the two other rules report in [_functions] at [path], as they
  /// report it with no rule that takes their violations over.
  List<String> reportedByTheOtherTwo(String path) => [
    'max_cyclomatic_complexity $path:1:5',
    'max_nesting_depth $path:1:5',
    'max_cyclomatic_complexity $path:13:8',
    'max_nesting_depth $path:26:6',
  ];

  group('in the engine, max_cognitive_complexity, where it judges a file,', () {
    test('carries the violation alone at a function over all three limits, '
        'and leaves a function over the cyclomatic limit alone and one over '
        'the nesting limit alone to those rules', () async {
      final result = await judge({'lib/a.dart': _functions});

      expect(result.violations.map(place), [
        'max_cognitive_complexity lib/a.dart:1:5',
        'max_cyclomatic_complexity lib/a.dart:13:8',
        'max_nesting_depth lib/a.dart:26:6',
      ]);
      expect(result.violations.first.message, contains('of 7,'));
      expect(result.hiddenViolations, isEmpty);
    });

    test('leaves the violations it takes over unreported where a suppression '
        'hides its own violation', () async {
      final result = await judge({
        'lib/a.dart': _functions.replaceFirst(
          'int deep(',
          '// The two loops walk a table of rows.\n'
              '// ignore: max_cognitive_complexity\n'
              'int deep(',
        ),
      });

      expect(result.violations.map(place), [
        'max_cyclomatic_complexity lib/a.dart:15:8',
        'max_nesting_depth lib/a.dart:28:6',
      ]);
      expect(result.hiddenViolations.map(place), [
        'max_cognitive_complexity lib/a.dart:3:5',
      ]);
    });
  });

  group('in the engine, max_cyclomatic_complexity and max_nesting_depth '
      'report every function over their limits', () {
    test('where the rule map does not switch max_cognitive_complexity '
        'on', () async {
      final result = await judge(
        {'lib/a.dart': _functions},
        rulesOn: ['max_cyclomatic_complexity', 'max_nesting_depth'],
      );

      expect(result.violations.map(place), reportedByTheOtherTwo('lib/a.dart'));
    });

    test('where max_cognitive_complexity is switched off', () async {
      final result = await judge({
        'lib/a.dart': _functions,
      }, cognitive: '{max: 5, enabled: false}');

      expect(result.violations.map(place), reportedByTheOtherTwo('lib/a.dart'));
    });

    test('where max_cognitive_complexity has no limit', () async {
      final result = await judge({'lib/a.dart': _functions}, cognitive: '{}');

      expect(result.violations.map(place), reportedByTheOtherTwo('lib/a.dart'));
    });

    test('in a file that the own exclude of max_cognitive_complexity covers, '
        'and not at the function it takes over beside it', () async {
      final result = await judge({
        'lib/legacy/a.dart': _functions,
        'lib/b.dart': _functions,
      }, cognitive: '{max: 5, exclude: ["lib/legacy/**"]}');

      expect(result.violations.map(place), [
        'max_cognitive_complexity lib/b.dart:1:5',
        'max_cyclomatic_complexity lib/b.dart:13:8',
        'max_nesting_depth lib/b.dart:26:6',
        ...reportedByTheOtherTwo('lib/legacy/a.dart'),
      ]);
    });
  });
}

/// Three functions, against the limits of the tests: `deep` is over all
/// three (cognitive complexity 7, cyclomatic complexity 5, nesting depth
/// 3), `nameOf` over the cyclomatic limit alone (1, 4, 1) and `guarded`
/// over the nesting limit alone (3, 3, 3).
const _functions = '''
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

String nameOf(int day) {
  switch (day) {
    case 1:
      return 'Monday';
    case 2:
      return 'Tuesday';
    case 3:
      return 'Wednesday';
    default:
      return 'Another day';
  }
}

void guarded(List<int> items, bool loud) {
  try {
    if (loud) {
      if (items.isNotEmpty) print(items);
    }
  } finally {
    items.clear();
  }
}
''';
