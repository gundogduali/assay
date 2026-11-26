import 'package:assay/assay.dart';
import 'package:assay/src/plugin/configured_rule_parameters.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The plugin adapters of max_cyclomatic_complexity and max_nesting_depth,
/// whose violations max_cognitive_complexity takes over, bound to the
/// `assay:` key, in the analyzer host: whether a function over the limit of
/// the rule under test carries its violation depends on whether
/// max_cognitive_complexity judges the file, by the rule map, `enabled`,
/// its own `exclude` and its limit, and reports that function. The project
/// of each test adopts a `core` preset of its own, the one its
/// `assay_lints` package ships, and gives each rule its limit under the
/// `assay:` key: cyclomatic complexity 3, nesting depth 2 and cognitive
/// complexity 5 unless a test says otherwise.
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

  /// Runs [body] against [rule] in a project whose preset switches on the
  /// rules named [rulesOn] and whose root options file gives
  /// max_cognitive_complexity the rule parameters [cognitive], written as a
  /// map.
  Future<void> inProject(
    Rule rule,
    Future<void> Function(AnalyzerHost host) body, {
    Iterable<String> rulesOn = all,
    String cognitive = '{max: 5}',
  }) => inAnalyzerHostTakenOverBy(
    [const MaxCognitiveComplexity()],
    rule,
    parameters: ConfiguredRuleParameters(rules),
    (host) async {
      host
        ..shipPreset('core', _presetOf(rulesOn))
        ..writeOptions('''
include: package:assay_lints/core.yaml
assay:
  rules:
    max_cyclomatic_complexity: {max: 3}
    max_nesting_depth: {max: 2}
    max_cognitive_complexity: $cognitive
''');
      await body(host);
    },
  );

  /// The names of the functions at which the rule under test reports
  /// [source], placed at [path].
  Future<List<String>> reportedIn(
    AnalyzerHost host, {
    String path = 'lib/a.dart',
    String source = _functions,
  }) async => [
    for (final diagnostic in await host.violationsAt(path, source))
      source.substring(
        diagnostic.offset,
        diagnostic.offset + diagnostic.length,
      ),
  ];

  for (final (rule, alone, every) in [
    (const MaxCyclomaticComplexity(), ['nameOf'], ['deep', 'nameOf']),
    (const MaxNestingDepth(), ['guarded'], ['deep', 'guarded']),
  ]) {
    group('${rule.name}, which max_cognitive_complexity takes over, in the '
        'analyzer host,', () {
      test('is silent at a function that max_cognitive_complexity reports, '
          'and still reports a function over its own limit alone', () async {
        await inProject(rule, (host) async {
          expect(await reportedIn(host), alone);
        });
      });

      test('is silent there as well where a suppression hides the violation '
          'of max_cognitive_complexity', () async {
        await inProject(rule, (host) async {
          expect(
            await reportedIn(
              host,
              source: _functions.replaceFirst(
                'int deep(',
                '// The two loops walk a table of rows.\n'
                    '// ignore: max_cognitive_complexity\n'
                    'int deep(',
              ),
            ),
            alone,
          );
        });
      });

      test('reports every function over its limit where the rule map does '
          'not switch max_cognitive_complexity on', () async {
        await inProject(rule, rulesOn: [rule.name], (host) async {
          expect(await reportedIn(host), every);
        });
      });

      test('reports every function over its limit where '
          'max_cognitive_complexity is switched off', () async {
        await inProject(rule, cognitive: '{max: 5, enabled: false}', (
          host,
        ) async {
          expect(await reportedIn(host), every);
        });
      });

      test('reports every function over its limit where '
          'max_cognitive_complexity has no limit', () async {
        await inProject(rule, cognitive: '{}', (host) async {
          expect(await reportedIn(host), every);
        });
      });

      test('reports every function over its limit in a file that the own '
          'exclude of max_cognitive_complexity covers, and is silent at the '
          'one it takes over beside it', () async {
        await inProject(
          rule,
          cognitive: '{max: 5, exclude: ["lib/legacy/**"]}',
          (host) async {
            expect(await reportedIn(host, path: 'lib/legacy/a.dart'), every);
            expect(await reportedIn(host, path: 'lib/b.dart'), alone);
          },
        );
      });

      test('reports every function over its limit where the configuration is '
          'in error, as the analyzer may then not run '
          'max_cognitive_complexity', () async {
        await inProject(rule, cognitive: '{max: 5, enabled: sometimes}', (
          host,
        ) async {
          expect(await reportedIn(host), every);
        });
      });
    });
  }
}

/// The text of a preset file that switches on the rules named [rules].
String _presetOf(Iterable<String> rules) => [
  'plugins:',
  '  assay:',
  '    version: 0.1.0-dev',
  '    diagnostics:',
  for (final rule in rules) '      $rule: true',
  '',
].join('\n');

/// Three functions, against the limits of the tests: `deep` is over all
/// three (cognitive complexity 7, cyclomatic complexity 5, nesting depth
/// 3), `nameOf` over the cyclomatic limit alone (1, 4, 1) and `guarded`
/// over the nesting limit alone (3, 3, 3). The engine's test of the same
/// takeover judges the same functions.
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
