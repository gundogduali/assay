import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/duplication/code_tokens.dart';
import 'package:assay_cli/src/metrics/declaration_names.dart';
import 'package:assay_cli/src/result/metric_values.dart';

/// Whether a suppression of the file silences a violation of the rule
/// named [rule] that starts on [line].
typedef Silenced = bool Function(String rule, {required int line});

/// The measurement of one file: the limits in effect in it, and what says
/// whether a suppression of it silences a violation.
final class FileMeasurement {
  /// Creates the measurement of a file in which [limits] are in effect, one
  /// for each metric that has a limit there, and [silenced] says what its
  /// suppressions silence. [limitsExcluded] are the metrics that have a
  /// limit and none in this file.
  const FileMeasurement({
    required this.limits,
    required this.silenced,
    this.limitsExcluded = const {},
  });

  /// The limit of each metric in this file. A metric that is not here has
  /// none.
  final Map<Metric, Limit> limits;

  /// What the suppressions of the file silence.
  final Silenced silenced;

  /// The metrics that have a limit, and none in this file.
  final Set<Metric> limitsExcluded;

  /// The metric values of [unit], a file that a result names [file].
  ///
  /// Each value is computed by the shared function that the rule limiting
  /// its metric uses, and is over its limit exactly where that rule reports
  /// a violation: at the name of a function, and for a file at its start.
  /// Its code lines are counted as the detection of duplicated code counts
  /// them (see [codeLinesOf]).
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
    MeasuredValue value(Metric metric, int value) =>
        _value(metric, value, line);
    return MeasuredDeclaration(
      name: nameOfFunction(function),
      line: line,
      column: place.columnNumber,
      values: {
        Metric.cyclomaticComplexity: value(
          Metric.cyclomaticComplexity,
          cyclomaticComplexityOf(function),
        ),
        Metric.cognitiveComplexity: value(
          Metric.cognitiveComplexity,
          cognitiveComplexityOf(function),
        ),
        Metric.functionLength: value(
          Metric.functionLength,
          functionLengthOf(function, lineInfo),
        ),
        Metric.nestingDepth: value(
          Metric.nestingDepth,
          nestingDepthOf(function),
        ),
        Metric.parameterCount: value(
          Metric.parameterCount,
          parameterCountOf(function),
        ),
      },
    );
  }

  /// [value], a value of [metric] whose violation would start on [line].
  MeasuredValue _value(Metric metric, int value, int line) {
    final limit = limits[metric] ?? const Limit.none();
    final rule = metric.limitRule;
    return MeasuredValue(
      value,
      limit: limit,
      suppressed:
          rule != null && limit.isPassedBy(value) && silenced(rule, line: line),
    );
  }
}
