import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/duplication/clone_detection.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/copied_code.dart';
import '../support/fixtures.dart';
import '../support/temporary_project.dart';

/// The limit rules, each by the metric it limits.
const _limitRules = {
  'max_cyclomatic_complexity',
  'max_cognitive_complexity',
  'max_function_length',
  'max_nesting_depth',
  'max_parameters',
  'max_file_length',
};

void main() {
  group('the metric collection, on a fixture project that adopts the strict '
      'preset with a tuned file length limit,', () {
    late AssayResult result;
    late MetricReport report;

    setUpAll(() async {
      result = await _collect(fixtureProject('metrics_project'));
      report = _metricsOf(result);
    });

    /// The values of the function named [name] in [file].
    Map<Metric, int> valuesOf(String file, String name) {
      final declaration = _file(
        report,
        file,
      ).functions.singleWhere((function) => function.name == name);
      return {
        for (final MapEntry(key: metric, :value) in declaration.values.entries)
          metric: value.value,
      };
    }

    test('measures every function of a file in source order, each named by '
        'its class or the function it is declared in, at its name', () {
      expect(
        [
          for (final function in _file(report, 'lib/measured.dart').functions)
            '${function.line}:${function.column} ${function.name}',
        ],
        [
          '3:3 Cart',
          '9:11 Cart.count',
          '11:7 Cart.total',
          '21:15 Cart.empty',
          '26:11 Priced.price',
          '28:8 Priced.isFree',
          '32:5 largest',
          '33:7 pick in largest',
          '34:25 closure in largest',
        ],
      );
    });

    test('gives a function its cyclomatic complexity, cognitive complexity, '
        'length, nesting depth and parameter count', () {
      expect(valuesOf('lib/measured.dart', 'Cart.total'), {
        Metric.cyclomaticComplexity: 3,
        Metric.cognitiveComplexity: 3,
        Metric.functionLength: 9,
        Metric.nestingDepth: 2,
        Metric.parameterCount: 1,
      });
      expect(valuesOf('lib/measured.dart', 'largest'), {
        Metric.cyclomaticComplexity: 1,
        Metric.cognitiveComplexity: 0,
        Metric.functionLength: 4,
        Metric.nestingDepth: 0,
        Metric.parameterCount: 1,
      });
      expect(valuesOf('lib/measured.dart', 'pick in largest'), {
        Metric.cyclomaticComplexity: 2,
        Metric.cognitiveComplexity: 1,
        Metric.functionLength: 1,
        Metric.nestingDepth: 0,
        Metric.parameterCount: 2,
      });
      expect(valuesOf('lib/measured.dart', 'Priced.price'), {
        Metric.cyclomaticComplexity: 1,
        Metric.cognitiveComplexity: 0,
        Metric.functionLength: 0,
        Metric.nestingDepth: 0,
        Metric.parameterCount: 0,
      });
    });

    test('gives a class its methods per class, and a file its length', () {
      final file = _file(report, 'lib/measured.dart');

      expect(
        [
          for (final declaration in file.classes)
            (
              declaration.name,
              declaration.kind,
              declaration.values[Metric.methodsPerClass]?.value,
            ),
        ],
        [
          ('Cart', ClassKind.classDeclaration, 2),
          ('Priced', ClassKind.mixinDeclaration, 1),
        ],
      );
      expect(file.fileLength.value, 35);
    });

    test('gives a file its code lines, blank lines and comments left '
        'out', () {
      expect(_file(report, 'lib/measured.dart').codeLines, 25);
      expect(_file(report, 'test/long_test.dart').codeLines, 46);
    });

    test('carries the limits of the configuration, none for a metric that '
        'no rule limits, with the exclude of each limit rule', () {
      expect(
        {for (final limit in report.limits) limit.metric: limit.max.max},
        {
          Metric.cyclomaticComplexity: 10,
          Metric.cognitiveComplexity: 15,
          Metric.functionLength: 40,
          Metric.nestingDepth: 3,
          Metric.parameterCount: 4,
          Metric.methodsPerClass: null,
          Metric.fileLength: 30,
        },
      );
      expect(
        report.limitOf(Metric.fileLength).exclude,
        containsAll(['test/**', 'integration_test/**']),
      );
      expect(report.limitOf(Metric.parameterCount).exclude, isEmpty);
    });

    test('measures a value where the exclude of its limit rule covers the '
        'file, and gives it no limit there', () {
      final file = _file(report, 'test/long_test.dart');
      final main = _valueOf(file.functions.first, Metric.functionLength);

      expect(file.limitsExcluded, {Metric.functionLength, Metric.fileLength});
      expect(main.value, 46);
      expect(main.limit, const Limit.none());
      expect(main.isOverLimit, isFalse);
      expect(
        _valueOf(file.functions.first, Metric.parameterCount).limit,
        const Limit(4),
      );
    });

    test('marks a value over its limit, one that a suppression silences as '
        'suppressed and one whose violation another limit rule takes over '
        'as taken over, each over its limit all the same', () {
      final over = [
        for (final metric in Metric.values)
          for (final item in report.itemsOf(metric))
            if (item.value.isOverLimit)
              '${metric.name} ${item.file}:${item.line} '
                  '${_stateOf(item.value)}',
      ];

      expect(over, [
        'cyclomaticComplexity lib/over_limits.dart:27 reported',
        'cognitiveComplexity lib/over_limits.dart:99 reported',
        'functionLength lib/over_limits.dart:53 reported',
        'nestingDepth lib/over_limits.dart:13 reported',
        'nestingDepth lib/over_limits.dart:99 taken over by '
            'max_cognitive_complexity',
        'parameterCount lib/over_limits.dart:7 reported',
        'parameterCount lib/over_limits.dart:11 suppressed',
        'fileLength lib/measured.dart:1 reported',
        'fileLength lib/over_limits.dart:1 suppressed',
      ]);
    });

    test('sums each metric up: how many were measured, the highest and '
        'where it is, how many are over the limit and how many of those '
        'are suppressed', () {
      final parameters = report.summaryOf(Metric.parameterCount);

      expect(parameters.measured, 16);
      expect(parameters.highest?.value.value, 5);
      expect(parameters.highest?.file, 'lib/over_limits.dart');
      expect(parameters.highest?.name, 'manyParameters');
      expect(parameters.overLimit, 2);
      expect(parameters.suppressed, 1);
      expect(parameters.takenOver, 0);
      expect(report.summaryOf(Metric.nestingDepth).overLimit, 2);
      expect(report.summaryOf(Metric.nestingDepth).takenOver, 1);
      expect(report.summaryOf(Metric.methodsPerClass).measured, 2);
      expect(report.summaryOf(Metric.fileLength).measured, 3);
    });

    test('does not measure a path that assay.exclude or analyzer.exclude '
        'covers, and lists a file that does not compile as not '
        'measured', () {
      expect(
        [for (final file in result.files) '${file.path} ${file.status.key}'],
        [
          'lib/broken.dart not_judged',
          'lib/measured.dart judged',
          'lib/over_limits.dart judged',
          'test/long_test.dart judged',
        ],
      );
      expect(result.compileErrors.single.file, 'lib/broken.dart');
      expect(
        [for (final file in report.files) file.path],
        ['lib/measured.dart', 'lib/over_limits.dart', 'test/long_test.dart'],
      );
    });

    test('judges nothing: it holds no violation and passes', () {
      expect(result.command, 'metrics');
      expect(result.violations, isEmpty);
      expect(result.verdict, Verdict.pass);
      expect(ExitCodes.of(result), 0);
    });

    test('marks over its limit, neither suppressed nor taken over, exactly '
        'the violations of the limit rules that check reports on the same '
        'project, as suppressed exactly those a suppression hides there, and '
        'as taken over exactly those it does not find at all', () async {
      final judged = await _judge(fixtureProject('metrics_project'));
      final found = {
        ..._limitViolations(judged.violations),
        ..._limitViolations(judged.hiddenViolations),
      };

      expect(_overLimit(report, 'reported'), isNotEmpty);
      expect(_overLimit(report, 'suppressed'), isNotEmpty);
      expect(_overLimit(report, 'taken over'), isNotEmpty);
      expect(
        _overLimit(report, 'reported'),
        _limitViolations(judged.violations),
      );
      expect(
        _overLimit(report, 'suppressed'),
        _limitViolations(judged.hiddenViolations),
      );
      expect(
        _overLimit(report, 'taken over'),
        {
          for (final metric in Metric.values)
            for (final item in report.itemsOf(metric))
              if (item.value.isOverLimit) _asViolation(metric, item),
        }.difference(found),
      );
    });
  });

  group('the metric collection, where duplicated_code is on,', () {
    test('holds the duplication of the files measured under lib/, found '
        'over every file the detection reads, under the thresholds of the '
        'configuration', () async {
      final result = await _collect(
        await projectWithCopies(
          {
            ..._twoScreens,
            'test/home_test.dart': summaryLibrary('testedSummary'),
            'lib/screens/generated.dart':
                '// GENERATED CODE - DO NOT MODIFY BY HAND\n'
                '${summaryLibrary('generatedSummary')}',
            'lib/legacy/home.dart': summaryLibrary('legacySummary'),
          },
          options:
              'assay:\n'
              '  cross_file:\n'
              '    duplicated_code:\n'
              '      exclude: ["lib/legacy/**"]\n'
              '      min_tokens: 150\n',
        ),
      );
      final duplication = _duplicationOf(result);

      expect(_linesOf(duplication), [
        'lib/screens/detail.dart 29/30 1',
        'lib/screens/home.dart 29/30 1',
        'lib/src/order.dart 0/11 0',
      ]);
      expect(duplication.blocks, 1);
      expect(
        duplication.settings,
        const CloneSettings(minTokens: 150, minLines: 10),
      );
      expect([
        for (final file in _metricsOf(result).files) file.path,
      ], containsAll(['lib/legacy/home.dart', 'test/home_test.dart']));
    });

    test('holds the files of the given paths alone, with the copies of '
        'their code in the other files counted', () async {
      final root = await projectWithCopies(_twoScreens);

      final result = await _collect(
        root,
        paths: [p.join(root, 'lib', 'screens', 'home.dart')],
      );

      expect(_linesOf(_duplicationOf(result)), [
        'lib/screens/home.dart 29/30 1',
      ]);
      expect(_duplicationOf(result).blocks, 1);
    });

    test(
      'pairs nothing with a file measured that does not compile, and, '
      'outside the given paths, with one that does not parse alone',
      () async {
        final root = await projectWithCopies({
          'lib/screens/home.dart': summaryLibrary('homeSummary'),
          ..._copiesThatDoNotCompile,
        });

        final whole = await _collect(root);
        final home = await _collect(
          root,
          paths: [p.join(root, 'lib', 'screens', 'home.dart')],
        );

        expect(_linesOf(_duplicationOf(whole)), [
          'lib/screens/home.dart 0/30 0',
          'lib/src/order.dart 0/11 0',
        ]);
        expect(_linesOf(_duplicationOf(home)), [
          'lib/screens/home.dart 29/30 1',
        ]);
        expect(
          _duplicationOf(
            home,
          ).files.values.single.regions.single.places.single.path,
          endsWith('lib/screens/mistyped.dart'),
        );
      },
    );
  });

  test('the metric collection holds no duplication where duplicated_code is '
      'switched off, and the code lines of each file all the same', () async {
    final result = await _collect(
      await projectWithCopies(
        _twoScreens,
        options: 'assay:\n  cross_file:\n    duplicated_code: false\n',
      ),
    );

    expect(_metricsOf(result).duplication, isNull);
    expect(
      [for (final file in _metricsOf(result).files) file.codeLines],
      [30, 30, 11],
    );
  });

  group('the seven metrics', () {
    test('name as their limit rule only rules of the registry that have a '
        'limit, and none for methods per class', () {
      final limited = {
        for (final metric in Metric.values) metric: metric.limitRule,
      };

      expect(limited[Metric.methodsPerClass], isNull);
      for (final rule in limited.values.nonNulls) {
        expect(
          ruleRegistry.find(rule)?.parameterSchema.own,
          contains(isA<LimitRuleParameter>()),
          reason: rule,
        );
      }
    });

    test('leave out max_widget_nesting, the one other rule with a limit, '
        'which has a count of its own', () {
      final rulesWithLimits = {
        for (final rule in ruleRegistry.rules)
          if (rule.parameterSchema.own.any(
            (parameter) => parameter is LimitRuleParameter,
          ))
            rule.name,
      };

      expect(
        rulesWithLimits.difference({
          for (final metric in Metric.values) ?metric.limitRule,
        }),
        {'max_widget_nesting'},
      );
    });
  });

  group('the metric collection', () {
    test('measures only the given paths', () async {
      final root = fixtureProject('metrics_project');
      final result = await _collect(
        root,
        paths: [p.join(root, 'lib', 'measured.dart')],
      );

      expect(result.scope, ResultScope.paths);
      expect(
        [for (final file in _metricsOf(result).files) file.path],
        ['lib/measured.dart'],
      );
    });

    test('carries no limit, and no value over one, for a project that '
        'switches on no limit rule', () async {
      final project = await temporaryProject({
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('core')}\n',
        'lib/a.dart': 'int f(int a, int b, int c, int d, int e) => a;\n',
      });

      final report = _metricsOf(await _collect(project));

      expect(
        [for (final limit in report.limits) limit.max],
        [for (final _ in Metric.values) const Limit.none()],
      );
      expect(report.summaryOf(Metric.parameterCount).highest?.value.value, 5);
      expect(report.summaryOf(Metric.parameterCount).overLimit, 0);
    });

    test('carries no limit for a limit rule that the project switches '
        'off', () async {
      final project = await temporaryProject({
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  rules:\n'
            '    max_parameters: false\n',
        'lib/a.dart': 'int f(int a, int b, int c, int d, int e) => a;\n',
      });

      final report = _metricsOf(await _collect(project));

      expect(report.limitOf(Metric.parameterCount).max, const Limit.none());
      expect(report.limitOf(Metric.nestingDepth).max, const Limit(3));
      expect(report.summaryOf(Metric.parameterCount).overLimit, 0);
    });

    test('measures nothing under a configuration error, and fails by '
        'it', () async {
      final project = await temporaryProject({
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  rules:\n'
            '    max_parameters:\n'
            '      max: many\n',
        'lib/a.dart': 'int f() => 1;\n',
      });

      final result = await _collect(project);

      expect(_metricsOf(result).files, isEmpty);
      expect(result.files, isEmpty);
      expect(result.failedBecause, [FailureReason.configurationError]);
    });
  });
}

/// The two copies of the function of [summaryLibrary] in two screens.
final Map<String, String> _twoScreens = {
  'lib/screens/home.dart': summaryLibrary('homeSummary'),
  'lib/screens/detail.dart': summaryLibrary('detailSummary'),
};

/// A copy of the function of [summaryLibrary] in a file that does not
/// compile by a type, and in one that does not parse.
final Map<String, String> _copiesThatDoNotCompile = {
  'lib/screens/mistyped.dart':
      "${summaryLibrary('mistypedSummary')}int mistyped() => 'one';\n",
  'lib/screens/broken.dart':
      '${summaryLibrary('brokenSummary')}int broken() {\n  return 1\n}\n',
};

/// The duplication the metric report [result] holds.
ReportedDuplication _duplicationOf(AssayResult result) =>
    _metricsOf(result).duplication ??
    (throw StateError('The metric report holds no duplication.'));

/// Each file of [duplication] as its path, its duplicated lines over its
/// code lines, and the number of its regions.
List<String> _linesOf(ReportedDuplication duplication) => [
  for (final MapEntry(key: path, value: file) in duplication.files.entries)
    '$path ${file.duplicatedLines.length}/${file.codeLines} '
        '${file.regions.length}',
];

/// The metric report of the project at [root], or of [paths] in it.
Future<AssayResult> _collect(String root, {List<String> paths = const []}) {
  final project = Project(root);
  addTearDown(project.dispose);
  return MetricCollection(
    Engine(rules: ruleRegistry),
  ).collect(project, project.readConfiguration(ruleRegistry), paths: paths);
}

/// What `check` finds on the project at [root].
Future<AssayResult> _judge(String root) {
  final project = Project(root);
  addTearDown(project.dispose);
  return Engine(
    rules: ruleRegistry,
  ).judge(project, project.readConfiguration(ruleRegistry));
}

/// The metric report that [result] carries.
MetricReport _metricsOf(AssayResult result) =>
    result.metrics ?? (throw StateError('The result has no metric report.'));

/// The value of [metric] that [declaration] has.
MeasuredValue _valueOf(MeasuredDeclaration declaration, Metric metric) =>
    declaration.values[metric] ??
    (throw StateError('${declaration.name} has no ${metric.label}.'));

FileMetrics _file(MetricReport report, String path) =>
    report.files.singleWhere((file) => file.path == path);

/// What [value], a value over its limit, is to `check`: `reported`,
/// `suppressed`, or `taken over` with the rule that takes it over.
String _stateOf(MeasuredValue value) => switch (value) {
  MeasuredValue(takenOverBy: final rule?) => 'taken over by $rule',
  MeasuredValue(suppressed: true) => 'suppressed',
  _ => 'reported',
};

/// Each value of [report] over its limit that is [state] to `check`, by
/// the first word of [_stateOf], as the violation of its limit rule it is.
Set<String> _overLimit(MetricReport report, String state) => {
  for (final metric in Metric.values)
    for (final item in report.itemsOf(metric))
      if (item.value.isOverLimit && _stateOf(item.value).startsWith(state))
        _asViolation(metric, item),
};

/// [item], a value of [metric], as the violation of its limit rule it is:
/// the rule, the file, and the line and the column it starts at.
String _asViolation(Metric metric, MeasuredItem item) =>
    '${metric.limitRule} ${item.file} ${item.line}:${item.column}';

/// Each of [violations] that is of a limit rule, in the form of
/// [_overLimit].
Set<String> _limitViolations(Iterable<ResultViolation> violations) => {
  for (final violation in violations)
    if (_limitRules.contains(violation.rule))
      '${violation.rule} ${violation.file} '
          '${violation.range.startLine}:${violation.range.startColumn}',
};
