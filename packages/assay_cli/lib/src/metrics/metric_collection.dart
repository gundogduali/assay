import 'package:assay/assay.dart';
import 'package:assay_cli/src/coverage/lcov_report.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/engine/opened_file.dart';
import 'package:assay_cli/src/engine/rule_pass.dart';
import 'package:assay_cli/src/metrics/duplication_collection.dart';
import 'package:assay_cli/src/metrics/file_measurement.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/metric_values.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:yaml/yaml.dart';

/// The collection of the metric report: every metric value of a project,
/// or of the given paths in it, measured through assay's engine.
///
/// It measures the files the engine judges, opened as the engine opens
/// them: a file in an excluded path is not measured, and a file that does
/// not compile, or cannot be read, is listed as not measured with why not.
/// So is a file on which a rule that is on throws, or a fix while it says
/// whether it is available: the collection runs the engine's pass of the
/// rules over each file for that, and leaves what they find aside.
/// The values are those of the shared functions the limit rules use, and
/// the limits those of the configuration, so a value over its limit is
/// exactly a violation of the matching limit rule in `check`. In a file
/// that the rule's own `exclude` covers, the metric has no limit, as the
/// rule is silent there. A value over its limit that a suppression silences
/// is still over it, and is marked as suppressed: a metric is a
/// measurement, and the suppression a judgement about it. So is a value
/// whose violation the violation of another limit rule at the same function
/// takes over, by that rule's `takesOver`, which is marked as taken over:
/// the values over their limit that are neither suppressed nor taken over
/// are exactly the violations of the limit rules that `check` reports.
///
/// Given a coverage report, the collection adds the line coverage of the
/// files it measures that are under `lib/`, by that report: a measurement
/// as well, which judges nothing (see [ProjectCoverage]).
///
/// Where the check `duplicated_code` is on, it adds the duplicated code of
/// the files it measures that the check reads, found over every file the
/// check reads, the files not asked for among them (see
/// [DuplicationCollection]). Every file measured has its code lines,
/// whether the check is on or not.
///
/// The collection judges nothing: its result holds no violation, and
/// nothing but a configuration error fails it.
final class MetricCollection {
  /// Creates the collection through [engine], whose rules give the limits.
  const MetricCollection(this.engine);

  /// The name of the command the collection is made for, as a result
  /// carries it.
  static const command = 'metrics';

  /// The engine the files are opened and the suppressions applied as.
  final Engine engine;

  /// The metric report of [project] under [configuration].
  ///
  /// [paths] are absolute paths of files and directories inside the
  /// project. When there are any, only the files at and below them are
  /// measured, and the scope of the result is the paths.
  ///
  /// [coverageReport] is the path of a coverage report in the lcov format,
  /// absolute or relative to the project root; with it, the result holds
  /// the line coverage of the files asked for that are under `lib/`. The
  /// report is read before anything is measured, and one that cannot be
  /// read, is not lcov or names no file of the project throws a
  /// [CoverageReportException].
  ///
  /// Where `duplicated_code` is on, the result holds the duplicated code of
  /// the files asked for that the check reads, with the copies of their
  /// code in the other files it reads counted.
  ///
  /// When [configuration] is in error nothing is measured, and no coverage
  /// report is read: the result names the configuration errors, holds the
  /// limits as far as they can be read and no file, and fails.
  Future<AssayResult> collect(
    Project project,
    Configuration configuration, {
    List<String> paths = const [],
    String? coverageReport,
  }) async {
    final scope = paths.isEmpty ? ResultScope.project : ResultScope.paths;
    final resultConfiguration = engine.configurationOf(project, configuration);
    final limits = limitsOf(configuration, engine.rules);
    final package = packageOf(project);
    if (resultConfiguration.errors.isNotEmpty) {
      return AssayResult.ofNoFile(
        command: command,
        scope: scope,
        configuration: resultConfiguration,
        metrics: MetricReport(
          limits: limits,
          files: const [],
          package: package,
        ),
      );
    }
    final asked = filesAskedFor(project, configuration, paths: paths);
    final collected = _Collected(
      engine,
      project,
      pass: engine.rulePassOf(project, configuration),
      limits: limits,
      coverage: _coverageOf(project, configuration, coverageReport, paths),
      duplication: DuplicationCollection.under(
        project,
        configuration,
        asked: asked,
      ),
    );
    for (final path in asked) {
      await collected.measure(path);
    }
    return collected.resultOf(
      scope: scope,
      configuration: resultConfiguration,
      package: package,
    );
  }

  /// The line coverage of the files of [paths] in [project] under
  /// [configuration] by the coverage report at [report], or `null` where no
  /// report was given.
  static ProjectCoverage? _coverageOf(
    Project project,
    Configuration configuration,
    String? report,
    List<String> paths,
  ) => report == null
      ? null
      : ProjectCoverage.of(
          project,
          configuration,
          reportPath: report,
          paths: paths,
        );

  /// The name of [project]'s package, as the pubspec at its root states
  /// it; `null` when there is no such pubspec, when it cannot be read, and
  /// when it states no name.
  static String? packageOf(Project project) {
    final text = project.textOf(project.absolutePath('pubspec.yaml'));
    try {
      return switch (loadYaml(text)) {
        YamlMap(value: {'name': final String name}) => name,
        _ => null,
      };
    } on YamlException {
      // A pubspec that is not YAML states no name.
      return null;
    }
  }

  /// The limit of each metric under [configuration], in the order of the
  /// metrics: the `max` of the rule that limits it, with that rule's
  /// `exclude`, when the rule is on, and none otherwise. The rules are
  /// found in [rules], each with its rule parameter that is a limit.
  static List<MetricLimit> limitsOf(
    Configuration configuration,
    RuleRegistry rules,
  ) => [
    for (final metric in Metric.values)
      _limitOf(metric, configuration, rules) ?? MetricLimit(metric),
  ];

  static MetricLimit? _limitOf(
    Metric metric,
    Configuration configuration,
    RuleRegistry rules,
  ) {
    final name = metric.limitRule;
    if (name == null) return null;
    final configured = configuration.rule(name);
    final rule = rules.find(name);
    if (configured == null || !configured.isOn || rule == null) return null;
    final parameter = rule.parameterSchema.own
        .whereType<LimitRuleParameter>()
        .firstOrNull;
    if (parameter == null) return null;
    final parameters = configured.parameters;
    return MetricLimit(
      metric,
      max: parameters.valueOf(parameter),
      exclude: parameters.valueOf(RuleParameterSchema.exclude),
    );
  }
}

/// One collection of the metric report while it runs: what was measured so
/// far, and what was not.
final class _Collected {
  _Collected(
    this._engine,
    this._project, {
    required RulePass pass,
    required List<MetricLimit> limits,
    required ProjectCoverage? coverage,
    required DuplicationCollection? duplication,
  }) : _pass = pass,
       _limits = limits,
       _coverage = coverage,
       _duplication = duplication,
       _withNumber = [
         for (final limit in limits)
           if (limit.max.max != null) limit,
       ],
       _takesOver = _takesOverOf(limits, _engine.rules);

  final Engine _engine;
  final Project _project;

  /// The pass of the rules that are on, which says on which files a rule
  /// fails.
  final RulePass _pass;

  /// The limit of each metric.
  final List<MetricLimit> _limits;

  /// The limits that have a number.
  final List<MetricLimit> _withNumber;

  /// For each metric whose limit has a number and whose limit rule takes
  /// over the violations of the limit rules of other metrics, those
  /// metrics.
  final Map<Metric, Set<Metric>> _takesOver;

  /// The line coverage by the report given, or `null` without one.
  final ProjectCoverage? _coverage;

  /// The collection of the duplicated code, or `null` where
  /// `duplicated_code` is switched off.
  final DuplicationCollection? _duplication;

  final files = <ResultFile>[];
  final compileErrors = <CompileError>[];
  final measured = <FileMetrics>[];

  /// The result of the collection so far, the metric report of [package]
  /// measured in [scope] under [configuration].
  AssayResult resultOf({
    required ResultScope scope,
    required ResultConfiguration configuration,
    required String? package,
  }) => AssayResult(
    command: MetricCollection.command,
    scope: scope,
    configuration: configuration,
    files: files,
    compileErrors: compileErrors,
    violations: const [],
    hiddenViolations: const [],
    suppressions: const [],
    metrics: MetricReport(
      limits: _limits,
      files: measured,
      package: package,
      coverage: _coverage,
      duplication: _duplication?.report(),
    ),
  );

  /// Measures the file at the absolute path [path], or notes why it is not
  /// measured.
  Future<void> measure(String path) async {
    final file = _project.relativePath(path);
    final (:unit, :whyNot) = await openFile(_project, path, file: file);
    final failed = unit == null
        ? whyNot
        : _pass.foundIn(unit, path, file).failed;
    if (unit == null || failed.isNotEmpty) {
      files.add(ResultFile(path: file, status: FileStatus.notJudged));
      compileErrors.addAll(failed);
      return;
    }
    files.add(ResultFile(path: file, status: FileStatus.judged));
    measured.add(_measurementOf(unit, path).measure(unit, file: file));
    _duplication?.addMeasured(unit, file: file);
  }

  /// The measurement of [unit], the file at [path]: the limits that have a
  /// number are in effect in it, except those whose rule's `exclude`
  /// covers it.
  FileMeasurement _measurementOf(ResolvedUnit unit, String path) {
    final excluded = {
      for (final limit in _withNumber)
        if (limit.metric.limitRule case final rule?
            when _pass.excludesFileFor(rule, path))
          limit.metric,
    };
    final suppressions = suppressionsOf(unit);
    return FileMeasurement(
      limits: {
        for (final limit in _withNumber)
          if (!excluded.contains(limit.metric)) limit.metric: limit.max,
      },
      limitsExcluded: excluded,
      takesOver: _takesOver,
      silenced: (rule, {required line}) =>
          _engine.isSilenced(rule, line: line, suppressions: suppressions),
    );
  }

  /// For each metric of [limits] that has a number, the metrics whose
  /// limit rules its own limit rule takes over, by the `takesOver` of that
  /// rule in [rules]; a metric whose rule takes nothing over is not there.
  static Map<Metric, Set<Metric>> _takesOverOf(
    List<MetricLimit> limits,
    RuleRegistry rules,
  ) => {
    for (final limit in limits)
      if ((limit.max.max, limit.metric.limitRule) case (_?, final name?))
        if (rules.find(name)?.takesOver case final names? when names.isNotEmpty)
          limit.metric: _limitedBy(names),
  };

  /// The metrics that the rules named [names] limit.
  static Set<Metric> _limitedBy(Set<String> names) => {
    for (final metric in Metric.values)
      if (names.contains(metric.limitRule)) metric,
  };
}
