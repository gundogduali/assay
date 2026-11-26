/// The metric collection marks a value over its limit as taken over exactly
/// where the engine's pass of the rules took the violation of its limit rule
/// over, whatever rule took it over and wherever that rule takes over: a
/// rule that limits no metric, and a limit rule whose violation takes over
/// at another place than its own.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/memory_project.dart';

/// The root options file of the tests under [rules]: the limits
/// cyclomatic complexity 3, nesting depth 2 and, where [rules] has its rule,
/// cognitive complexity 5.
String _optionsUnder(RuleRegistry rules) => [
  '${adoptsPreset}assay:',
  '  rules:',
  '    max_cyclomatic_complexity: {max: 3}',
  '    max_nesting_depth: {max: 2}',
  if (rules.find('max_cognitive_complexity') != null)
    '    max_cognitive_complexity: {max: 5}',
  '',
].join('\n');

/// A test rule that limits no metric and takes over the violations of
/// max_cyclomatic_complexity at the name of every top-level function whose
/// name starts with `taken`, which it reports.
final class _TakesOverNamedFunctions extends Rule {
  const _TakesOverNamedFunctions();

  @override
  String get name => 'takes_over_named_functions';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'This function is named to be taken over.';

  @override
  String get howToFix => 'Rename the function.';

  @override
  Set<String> get takesOver => const {'max_cyclomatic_complexity'};

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      [
        for (final function
            in unit.unit.declarations.whereType<FunctionDeclaration>())
          if (function.name.lexeme.startsWith('taken'))
            violationAt(unit, function.name),
      ];
}

/// A test stand-in of max_cognitive_complexity that reports what that rule
/// reports, and whose violation takes over at the start of the line of the
/// function's name, where no limit rule reports, instead of at the name.
final class _CognitiveTakingOverElsewhere extends Rule {
  const _CognitiveTakingOverElsewhere();

  static const _rule = MaxCognitiveComplexity();

  @override
  String get name => _rule.name;

  @override
  Tier get tier => _rule.tier;

  @override
  RuleScope get scope => _rule.scope;

  @override
  String get message => _rule.message;

  @override
  String get howToFix => _rule.howToFix;

  @override
  RuleParameterSchema get parameterSchema => _rule.parameterSchema;

  @override
  Set<String> get takesOver => _rule.takesOver;

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      [
        for (final violation in _rule.violationsIn(unit, parameters))
          Violation(
            rule: violation.rule,
            file: violation.file,
            range: violation.range,
            message: violation.message,
            howToFix: violation.howToFix,
            takesOverAt: ViolationRange(
              startLine: violation.range.startLine,
              startColumn: 1,
              endLine: violation.range.startLine,
              endColumn: 1,
            ),
          ),
      ];
}

void main() {
  group('the metric collection marks as taken over exactly what check does '
      'not report', () {
    test('where a rule that limits no metric takes the violation of a limit '
        'rule over', () async {
      final (:marks, :reported) = await _measureAndJudge(
        RuleRegistry(const [
          MaxCyclomaticComplexity(),
          MaxNestingDepth(),
          _TakesOverNamedFunctions(),
        ]),
        _branches,
      );

      expect(marks, [
        'max_cyclomatic_complexity 1:5 taken over by '
            'takes_over_named_functions',
        'max_cyclomatic_complexity 8:5 reported',
      ]);
      expect(reported, [
        'takes_over_named_functions 1:5',
        'max_cyclomatic_complexity 8:5',
      ]);
    });

    test('where a limit rule that takes over does so at another place than '
        'its own', () async {
      final (:marks, :reported) = await _measureAndJudge(
        RuleRegistry(const [
          MaxCyclomaticComplexity(),
          MaxNestingDepth(),
          _CognitiveTakingOverElsewhere(),
        ]),
        _deep,
      );

      expect(marks, [
        'max_cyclomatic_complexity 1:5 reported',
        'max_cognitive_complexity 1:5 reported',
        'max_nesting_depth 1:5 reported',
      ]);
      expect(reported, [
        'max_cognitive_complexity 1:5',
        'max_cyclomatic_complexity 1:5',
        'max_nesting_depth 1:5',
      ]);
    });
  });
}

/// The marks of the metric collection on a project whose `lib/a.dart` is
/// [source] under [rules], all on, with the limits of [_optionsUnder]: each value
/// over its limit as the violation of its limit rule it is, in the order of
/// the metrics, with whether `check` reports it or which rule takes it over;
/// and what `check` reports there.
Future<({List<String> marks, List<String> reported})> _measureAndJudge(
  RuleRegistry rules,
  String source,
) async {
  final project = memoryProject(
    {'analysis_options.yaml': _optionsUnder(rules), 'lib/a.dart': source},
    rulesOn: [for (final rule in rules.rules) rule.name],
  );
  addTearDown(project.dispose);
  final configuration = project.readConfiguration(rules);
  expect(configuration.errors, isEmpty);
  final engine = Engine(rules: rules);
  final measured = await MetricCollection(
    engine,
  ).collect(project, configuration);
  final judged = await engine.judge(project, configuration);
  final report = measured.metrics ?? (fail('The result has no metric report.'));
  return (
    marks: [
      for (final metric in Metric.values)
        for (final item in report.itemsOf(metric))
          if (item.value.isOverLimit)
            '${metric.limitRule} ${item.line}:${item.column} '
                '${switch (item.value) {
                  MeasuredValue(takenOverBy: final rule?) => 'taken over by $rule',
                  MeasuredValue(suppressed: true) => 'suppressed',
                  _ => 'reported',
                }}',
    ],
    reported: [
      for (final violation in judged.violations)
        '${violation.rule} ${violation.range.startLine}:'
            '${violation.range.startColumn}',
    ],
  );
}

/// Two functions over the cyclomatic limit alone (4, nesting depth 1,
/// cognitive complexity 3), the first named to be taken over.
const _branches = '''
int takenBranches(int a) {
  if (a > 0) return 1;
  if (a > 1) return 2;
  if (a > 2) return 3;
  return 0;
}

int keptBranches(int a) {
  if (a > 0) return 1;
  if (a > 1) return 2;
  if (a > 2) return 3;
  return 0;
}
''';

/// A function over all three limits: cognitive complexity 7, cyclomatic
/// complexity 5, nesting depth 3.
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
