import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/duplication/code_tokens.dart';
import 'package:assay_cli/src/metrics/declaration_names.dart';
import 'package:assay_cli/src/result/metric_values.dart';

/// Whether a suppression of the file silences a violation of the rule
/// named [rule] that starts on [line].
typedef Silenced = bool Function(String rule, {required int line});

/// The name of the rule whose violation took over the violation of the rule
/// named [rule] that starts on [line] at [column] in a file, or `null` where
/// none did.
typedef TakenOverBy =
    String? Function(String rule, {required int line, required int column});

/// The measurement of one file: the limits in effect in it, which
/// violations of its limit rules the violations of other rules took over,
/// and what says whether a suppression of it silences a violation.
final class FileMeasurement {
  /// Creates the measurement of a file in which [limits] are in effect, one
  /// for each metric that has a limit there, and [silenced] says what its
  /// suppressions silence. [limitsExcluded] are the metrics that have a
  /// limit and none in this file. [takenOverBy] says which violations of
  /// the limit rules the violations of other rules took over in the file;
  /// without it, none did.
  const FileMeasurement({
    required this.limits,
    required this.silenced,
    this.limitsExcluded = const {},
    this.takenOverBy = _noneTakenOver,
  });

  /// The limit of each metric in this file. A metric that is not here has
  /// none.
  final Map<Metric, Limit> limits;

  /// Which violations of the limit rules the violations of other rules
  /// took over in the file, as the engine's pass of the rules found them,
  /// by the `takesOver` of those rules.
  final TakenOverBy takenOverBy;

  /// What the suppressions of the file silence.
  final Silenced silenced;

  /// The metrics that have a limit, and none in this file.
  final Set<Metric> limitsExcluded;

  /// The metric values of [unit], a file that a result names [file].
  ///
  /// Each value is computed by the shared function that the rule limiting
  /// its metric uses, and is over its limit exactly where that rule reports
  /// a violation: at the name of a function, and for a file at its start.
  /// A value over its limit is taken over where [takenOverBy] says that
  /// the violation of another rule took the violation of its rule over
  /// there; a value taken over is never suppressed. Its code lines are
  /// counted as the detection of duplicated code counts them (see
  /// [codeLinesOf]).
  FileMetrics measure(ResolvedUnit unit, {required String file}) => FileMetrics(
    path: file,
    fileLength: _value(
      Metric.fileLength,
      fileLengthOf(unit.content),
      line: 1,
      column: 1,
    ),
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
          line: line,
          column: place.columnNumber,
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
          metric: _value(metric, value, line: line, column: place.columnNumber),
      },
    );
  }

  /// [value], a value of [metric] whose violation would start on [line] at
  /// [column].
  MeasuredValue _value(
    Metric metric,
    int value, {
    required int line,
    required int column,
  }) {
    final limit = limits[metric] ?? const Limit.none();
    final rule = metric.limitRule;
    if (rule == null || !limit.isPassedBy(value)) {
      return MeasuredValue(value, limit: limit);
    }
    final takenOver = takenOverBy(rule, line: line, column: column);
    return MeasuredValue(
      value,
      limit: limit,
      suppressed: takenOver == null && silenced(rule, line: line),
      takenOverBy: takenOver,
    );
  }

  /// Says of every violation that no other rule took it over.
  static String? _noneTakenOver(
    String rule, {
    required int line,
    required int column,
  }) => null;
}
