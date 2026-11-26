import 'package:assay/assay.dart';
import 'package:meta/meta.dart';

/// What a metric is measured for: a function, a class or a file.
enum MetricUnit {
  /// A function: a top-level function, a method, a getter, a setter, an
  /// operator, a constructor that has a body, a local function or a closure.
  function('function', 'functions'),

  /// A class, a mixin, an extension, an enum or an extension type.
  classDeclaration('class', 'classes'),

  /// A Dart file.
  file('file', 'files');

  const MetricUnit(this.noun, this.plural);

  /// What one of them is called, as in `1 function`.
  final String noun;

  /// What more than one of them are called, as in `2 classes`.
  final String plural;

  /// [count] of them, as `1 class` or `3 classes`.
  String counted(int count) => count == 1 ? '1 $noun' : '$count $plural';
}

/// One of the seven metrics, with what it is measured for and the rule that
/// limits it.
///
/// A metric over its limit is a violation of the rule that limits it,
/// unless another rule takes it over, and the values are those of the
/// shared functions that rule uses. A metric
/// that no rule limits, such as methods per class, is reported only.
enum Metric {
  /// The cyclomatic complexity of a function.
  cyclomaticComplexity(
    'cyclomatic complexity',
    MetricUnit.function,
    limitRule: 'max_cyclomatic_complexity',
  ),

  /// The cognitive complexity of a function: how hard its flow is to follow.
  cognitiveComplexity(
    'cognitive complexity',
    MetricUnit.function,
    limitRule: 'max_cognitive_complexity',
  ),

  /// The lines of code of the body of a function.
  functionLength(
    'function length',
    MetricUnit.function,
    limitRule: 'max_function_length',
  ),

  /// The deepest nesting of control-flow statements in a function.
  nestingDepth(
    'nesting depth',
    MetricUnit.function,
    limitRule: 'max_nesting_depth',
  ),

  /// The parameters of a function, positional and named.
  parameterCount(
    'parameter count',
    MetricUnit.function,
    limitRule: 'max_parameters',
  ),

  /// The methods a class declares.
  methodsPerClass('methods per class', MetricUnit.classDeclaration),

  /// The lines of a file.
  fileLength('file length', MetricUnit.file, limitRule: 'max_file_length');

  const Metric(this.label, this.unit, {this.limitRule});

  /// The name of the metric in running text, in lower case.
  final String label;

  /// What the metric is measured for.
  final MetricUnit unit;

  /// The name of the rule that limits the metric, or `null` when none does.
  final String? limitRule;

  /// The metrics measured for [unit], in the order of the values.
  static List<Metric> of(MetricUnit unit) => [
    for (final metric in values)
      if (metric.unit == unit) metric,
  ];
}

/// The limit of one metric that the configuration sets: the limit of its
/// rule, and the paths where that rule is silent.
@immutable
final class MetricLimit {
  /// Creates the limit [max] of [metric], with the [exclude] of its rule.
  const MetricLimit(
    this.metric, {
    this.max = const Limit.none(),
    this.exclude = const [],
  });

  /// The metric.
  final Metric metric;

  /// The limit. It is none for a metric that no rule limits, for a limit
  /// rule that is not on, and for one that has no number.
  final Limit max;

  /// The path globs of the rule's own `exclude`: in a file they cover, the
  /// metric has no limit.
  final List<String> exclude;
}

/// One value of a metric, with the limit in effect where it was measured.
@immutable
final class MeasuredValue {
  /// Creates the value [value] under [limit]; [suppressed] says whether a
  /// suppression silences the violation it is, and [takenOverBy] names the
  /// rule whose violation takes it over.
  const MeasuredValue(
    this.value, {
    this.limit = const Limit.none(),
    this.suppressed = false,
    this.takenOverBy,
  });

  /// The value.
  final int value;

  /// The limit in effect where the value was measured. It is none where the
  /// metric has no limit, and in a file the limit rule's `exclude` covers.
  final Limit limit;

  /// Whether a suppression silences the violation of the limit rule that
  /// the value is: `check` does not report it then. Always `false` for a
  /// value that is not over its limit, and for one taken over.
  final bool suppressed;

  /// The name of the rule whose violation takes over the violation that
  /// the value is, or `null` where none does: a rule that takes over the
  /// violations of the rule limiting this metric, by its `takesOver`, and
  /// reports at the same place, such as the limit rule of another metric
  /// that reports the same function, its own metric being over its limit
  /// there as well. `check` does not report the violation then. Set only
  /// for a value over its limit, and never with [suppressed]: a takeover
  /// comes before any suppression.
  final String? takenOverBy;

  /// Whether the value is over its limit, and so a violation of the rule
  /// that limits the metric, unless another rule takes it over (see
  /// [takenOverBy]). A value equal to the limit is not.
  bool get isOverLimit => limit.isPassedBy(value);

  /// Whether the value is a violation that `check` reports: over its
  /// limit, neither suppressed nor taken over.
  bool get isReported => isOverLimit && !suppressed && takenOverBy == null;
}

/// A function or a class that was measured: its name, its place, and the
/// value of each metric measured for it.
@immutable
final class MeasuredDeclaration {
  /// Creates the declaration [name], named at [line] and [column], with
  /// [values].
  MeasuredDeclaration({
    required this.name,
    required this.line,
    required this.column,
    required Map<Metric, MeasuredValue> values,
    this.kind,
  }) : values = Map.unmodifiable(values);

  /// The name of the declaration: a method by its class, as `Cart.total`,
  /// a local function or a closure by the function it is declared in.
  final String name;

  /// The one-based line its name starts on.
  final int line;

  /// The one-based column its name starts at.
  final int column;

  /// The kind of a class; `null` for a function.
  final ClassKind? kind;

  /// The value of each metric measured for it.
  final Map<Metric, MeasuredValue> values;
}

/// The metric values of one file: of the file, of its classes and of its
/// functions.
@immutable
final class FileMetrics {
  /// Creates the values of the file at [path], which has [codeLines] code
  /// lines.
  FileMetrics({
    required this.path,
    required this.fileLength,
    required this.codeLines,
    required Iterable<MeasuredDeclaration> classes,
    required Iterable<MeasuredDeclaration> functions,
    Iterable<Metric> limitsExcluded = const [],
  }) : classes = List.unmodifiable(classes),
       functions = List.unmodifiable(functions),
       limitsExcluded = Set.unmodifiable(limitsExcluded);

  /// The path of the file, relative to the project root with forward
  /// slashes.
  final String path;

  /// The length of the file.
  final MeasuredValue fileLength;

  /// The number of code lines of the file: the lines a token of its code
  /// lies on, a token that spans several lines counting each of them and
  /// the directives counting too. A blank line and a line that holds only a
  /// comment are none. It is a count beside the metrics, which no rule
  /// limits, and the measure the share of duplicated code is taken of.
  final int codeLines;

  /// The classes of the file, in source order.
  final List<MeasuredDeclaration> classes;

  /// The functions of the file, in source order: a function comes before
  /// the functions declared inside it.
  final List<MeasuredDeclaration> functions;

  /// The metrics that have a limit, and none in this file: the `exclude` of
  /// the rule that limits them covers it.
  final Set<Metric> limitsExcluded;
}
