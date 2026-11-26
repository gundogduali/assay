import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/duplication/code_tokens.dart';
import 'package:assay_cli/src/metrics/declaration_names.dart';
import 'package:assay_cli/src/result/metric_values.dart';

/// Whether a suppression of the file silences a violation of the rule
/// named [rule] that starts on [line].
typedef Silenced = bool Function(String rule, {required int line});

/// The measurement of one file: the limits in effect in it, which limit
/// rules take over the violations of which others, and what says whether a
/// suppression of it silences a violation.
final class FileMeasurement {
  /// Creates the measurement of a file in which [limits] are in effect, one
  /// for each metric that has a limit there, and [silenced] says what its
  /// suppressions silence. [limitsExcluded] are the metrics that have a
  /// limit and none in this file. [takesOver] gives each metric whose limit
  /// rule takes over the violations of the limit rules of other metrics
  /// those metrics.
  const FileMeasurement({
    required this.limits,
    required this.silenced,
    this.limitsExcluded = const {},
    this.takesOver = const {},
  });

  /// The limit of each metric in this file. A metric that is not here has
  /// none.
  final Map<Metric, Limit> limits;

  /// For each metric whose limit rule takes over the violations of the
  /// limit rules of other metrics, by its `takesOver`, those metrics. A
  /// metric that has no limit in this file takes nothing over here, as its
  /// rule reports nothing in it.
  final Map<Metric, Set<Metric>> takesOver;

  /// What the suppressions of the file silence.
  final Silenced silenced;

  /// The metrics that have a limit, and none in this file.
  final Set<Metric> limitsExcluded;

  /// The metric values of [unit], a file that a result names [file].
  ///
  /// Each value is computed by the shared function that the rule limiting
  /// its metric uses, and is over its limit exactly where that rule reports
  /// a violation: at the name of a function, and for a file at its start.
  /// A value of a function over its limit is taken over where the value of
  /// a metric that [takesOver] it is over its own limit in the same
  /// function, as the violation of that metric's rule takes the other over
  /// there; a value taken over is never suppressed. Its code lines are
  /// counted as the detection of duplicated code counts them (see
  /// [codeLinesOf]).
  FileMetrics measure(ResolvedUnit unit, {required String file}) => FileMetrics(
    path: file,
    fileLength: _value(Metric.fileLength, fileLengthOf(unit.content), 1),
    codeLines: codeLinesOf(unit.unit, unit.lineInfo).length,
    limitsExcluded: limitsExcluded,
    classes: [
      for (final declaration in classesOf(unit.unit))
        _ofClass(declaration, unit.lineInfo),
    ],
    functions: [
      for (final function in functionsOf(unit.unit))
        _ofFunction(function, unit.lineInfo),
    ],
  );

  /// The values of [declaration], a class of the file whose lines start
  /// where [lineInfo] says.
  MeasuredDeclaration _ofClass(ClassSyntax declaration, LineInfo lineInfo) {
    final place = lineInfo.getLocation(declaration.nameRange.offset);
    final line = place.lineNumber;
    return MeasuredDeclaration(
      name: nameOfClass(declaration),
      kind: declaration.kind,
      line: line,
      column: place.columnNumber,
      values: {
        Metric.methodsPerClass: _value(
          Metric.methodsPerClass,
          methodsPerClassOf(declaration),
          line,
        ),
      },
    );
  }

  /// The values of [function], a function of the file whose lines start
  /// where [lineInfo] says.
  MeasuredDeclaration _ofFunction(FunctionSyntax function, LineInfo lineInfo) {
    final place = lineInfo.getLocation(function.nameRange.offset);
    final line = place.lineNumber;
    final values = {
      Metric.cyclomaticComplexity: cyclomaticComplexityOf(function),
      Metric.cognitiveComplexity: cognitiveComplexityOf(function),
      Metric.functionLength: functionLengthOf(function, lineInfo),
      Metric.nestingDepth: nestingDepthOf(function),
      Metric.parameterCount: parameterCountOf(function),
    };
    return MeasuredDeclaration(
      name: nameOfFunction(function),
      line: line,
      column: place.columnNumber,
      values: {
        for (final MapEntry(key: metric, :value) in values.entries)
          metric: _value(
            metric,
            value,
            line,
            takenOverBy: _takerOf(metric, values),
          ),
      },
    );
  }

  /// The name of the limit rule whose violation takes over that of
  /// [metric] at a function whose values are [values], or `null` where none
  /// does: the rule of a metric that takes [metric] over and whose value is
  /// over its limit there.
  String? _takerOf(Metric metric, Map<Metric, int> values) {
    for (final MapEntry(key: taker, value: taken) in takesOver.entries) {
      if (!taken.contains(metric)) continue;
      final limit = limits[taker];
      final value = values[taker];
      if (limit != null && value != null && limit.isPassedBy(value)) {
        return taker.limitRule;
      }
    }
    return null;
  }

  /// [value], a value of [metric] whose violation would start on [line],
  /// and which the violation of the rule named [takenOverBy] takes over
  /// where it is over its limit.
  MeasuredValue _value(
    Metric metric,
    int value,
    int line, {
    String? takenOverBy,
  }) {
    final limit = limits[metric] ?? const Limit.none();
    final rule = metric.limitRule;
    if (rule == null || !limit.isPassedBy(value)) {
      return MeasuredValue(value, limit: limit);
    }
    return MeasuredValue(
      value,
      limit: limit,
      suppressed: takenOverBy == null && silenced(rule, line: line),
      takenOverBy: takenOverBy,
    );
  }
}
