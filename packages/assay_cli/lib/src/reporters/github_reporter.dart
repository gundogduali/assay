import 'package:assay/assay.dart';
import 'package:assay_cli/src/printable.dart';
import 'package:assay_cli/src/reporters/console_conditions.dart';
import 'package:assay_cli/src/reporters/console_coverage.dart';
import 'package:assay_cli/src/reporters/console_reporter.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/gate_text.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The GitHub reporter: a result as workflow commands, which GitHub turns
/// into annotations on a pull request when a step of a workflow prints
/// them to its standard output.
///
/// It writes one workflow command on one line for each configuration
/// error, each gate condition that failed, the growth of the baseline,
/// each compile error and each violation of the result, and closes with
/// one line that is no command: the verdict and the totals, as the console
/// reporter words them, the number of the gate conditions that failed,
/// where one did, and the number of the entries added to the baseline,
/// where any were.
///
/// - A configuration error is an `error` on its options file, with the
///   title `configuration error`.
/// - A gate condition that failed is an `error` of no file, with the title
///   `gate condition`: what it measured, its threshold and how far to raise
///   or to lower what it measures. GitHub shows such an annotation on the run of the
///   workflow. A condition that passed or was not judged fails nothing, and
///   is not written.
/// - Entries added to the baseline fail the gate, and are one `error` of no
///   file, with the title `baseline growth`: how many there are and what to
///   do about them. Each entry is in the console report and the full
///   report.
/// - A compile error is an `error` at its file, line and column, with its
///   code as the title. On a change the gate does not fail by a file that
///   is not a changed file: a compile error in such a file is a `notice`,
///   and its title says that its file is not a changed file.
/// - A violation is at its file, line and column, with its rule as the
///   title: an `error` for a blocking rule and a `notice` for an advisory
///   one, unless the gate fails on advisory violations, as
///   `assay.gate.fail_on_advisory` asks: then a violation of an advisory
///   rule is an `error` as well, and a whole-project result, of a cross-file
///   or a project-file check, stays a `notice`. Its text is its message and, on a line below, its how-to-fix
///   text, where it has one. A result of an asset check is of its file as
///   a whole, an image or another file that is not Dart source: it has no
///   line and no column, and GitHub shows it on the file, as it shows a
///   configuration error. A line would be shown as a place in the file
///   that does not exist in it.
/// - A violation that the baseline knows fails no judgement, so it is a
///   `notice` whatever its tier, and its title says that it is in the
///   baseline. On a change the baseline does not apply to a violation of a
///   rule in a changed file: a blocking one, and an advisory one where the
///   gate fails on advisory violations, fails the gate also when the
///   baseline holds it, and is an `error` like any other.
///
/// An `error` is therefore what makes a judgement fail, and nothing else.
/// The platform shows a limited number of annotations, so that comes
/// first: the configuration errors, the gate conditions that failed, the
/// growth of the baseline, the compile errors that fail the judgement, the
/// violations of blocking rules and those of advisory rules that fail it,
/// then the compile errors that do not fail it, and then the other
/// violations of advisory rules. The format has no
/// place for what the baseline says of a violation, so every violation is
/// written, one the baseline knows after the others of its tier. A
/// violation that a suppression hides is left out, and so is what only the
/// gate finds besides that fails nothing: a new suppression, a new
/// coverage-ignore comment and a configuration change. An annotation has
/// one place: the related places of a violation, the other copies of a
/// duplicated region, are named by its message.
///
/// A path is the one of the result: relative to the project root, with
/// forward slashes. Every text is escaped as a workflow command requires,
/// so no message, path or rule ends a command or starts another. The
/// format has an escape for the percent sign and the two characters that
/// end a line, and for nothing else: any other character that a terminal
/// or a log would act on is written in a form that is seen, as the console
/// reporter writes it, since an annotation is read by a person. A tab in a
/// path stays a tab, so that the annotation names the file.
///
/// GitHub reads workflow commands from the standard output of a step only.
/// A report that is written to a file holds the same lines, and annotates
/// nothing until a step prints the file.
final class GithubReporter implements Reporter {
  /// Creates the reporter.
  const GithubReporter();

  /// The title of the annotation of a configuration error.
  static const configurationErrorTitle = 'configuration error';

  /// The title of the annotation of a gate condition that failed.
  static const gateConditionTitle = 'gate condition';

  /// The title of the annotation of the entries added to the baseline.
  static const baselineGrowthTitle = 'baseline growth';

  /// The command of what makes a judgement fail.
  static const _error = 'error';

  /// The command of what makes no judgement fail.
  static const _notice = 'notice';

  /// What is said in the title of a compile error that does not fail the
  /// judgement on a change.
  static const notAChangedFile = 'not a changed file';

  @override
  String report(AssayResult result) {
    final lines = [
      for (final error in result.configuration.errors)
        _Annotation(
          _error,
          file: error.file,
          title: configurationErrorTitle,
          text: [?error.key, error.message].join(': '),
        ).command,
      for (final condition in _failedConditions(result))
        _Annotation(
          _error,
          title: gateConditionTitle,
          text: _conditionText(condition),
        ).command,
      if (_grownBy(result) case final added when added > 0)
        _Annotation(
          _error,
          title: baselineGrowthTitle,
          text:
              '${added == 1 ? '1 entry was' : '$added entries were'} added '
              'to the baseline: remove ${added == 1 ? 'it' : 'them'}, and fix '
              'the violation${added == 1 ? ' it stands' : 's they stand'} '
              'for.',
        ).command,
      ..._compileErrors(result, failing: true),
      ..._violations(result, Tier.blocking, known: false),
      ..._violations(result, Tier.advisory, known: false, failing: true),
      ..._compileErrors(result, failing: false),
      ..._violations(result, Tier.blocking, known: true),
      ..._violations(result, Tier.advisory, known: false, failing: false),
      ..._violations(result, Tier.advisory, known: true),
      _closing(result),
    ];
    return '${lines.join('\n')}\n';
  }

  /// The line the report closes with: the verdict and the totals of
  /// [result], as the console reporter words them, and how many gate
  /// conditions failed, where one did, so that it counts every `error`.
  static String _closing(AssayResult result) {
    final failed = _failedConditions(result).length;
    final added = _grownBy(result);
    return [
      const ConsoleReporter().verdict(result),
      if (failed > 0) ConsoleStyle.count(failed, 'failed gate condition'),
      if (added > 0)
        '${added == 1 ? '1 entry' : '$added entries'} added to the baseline',
    ].join(ConsoleStyle.plain.separator);
  }

  /// How many entries were added to the baseline, which fail the gate of
  /// [result]: none for a result of another command.
  static int _grownBy(AssayResult result) =>
      result.failedBecause.contains(FailureReason.baselineGrowth)
      ? result.gate?.baselineGrowth.length ?? 0
      : 0;

  /// The gate conditions of [result] that failed, in their order.
  static List<ConditionOutcome> _failedConditions(AssayResult result) => [
    for (final condition
        in result.gate?.conditions ?? const <ConditionOutcome>[])
      if (condition.status == ConditionStatus.failed) condition,
  ];

  /// What the annotation of [condition], one that failed, says: what it
  /// measured, its threshold, and how far to raise or to lower what it
  /// measures.
  static String _conditionText(ConditionOutcome condition) {
    final measured = switch (condition.value) {
      final value? =>
        ' is ${CoverageBlock.percentText(value, decimals: condition.decimals)}',
      null => '',
    };
    final threshold = switch (condition.bound) {
      ConditionBound.least =>
        'below the ${condition.threshold}% the condition asks for',
      ConditionBound.most =>
        'above the ${condition.threshold}% the condition allows',
    };
    return '${ConditionsBlock.nameOf(condition)}$measured, $threshold: '
        '${ConditionsBlock.stepOf(condition)}.';
  }

  /// The commands of the compile errors of [result] in the files the
  /// judgement fails by, or in those it does not fail by, as [failing]
  /// says.
  static Iterable<String> _compileErrors(
    AssayResult result, {
    required bool failing,
  }) {
    final notFailing = {
      for (final file in result.files)
        if (!result.failsByNotJudged(file)) file.path,
    };
    return [
      for (final error in result.compileErrors)
        if (notFailing.contains(error.file) != failing)
          _Annotation(
            failing ? _error : _notice,
            file: error.file,
            range: error.range,
            title: failing ? error.code : '${error.code} ($notAChangedFile)',
            text: error.message,
          ).command,
    ];
  }

  /// The commands of the violations of [result] of a rule of [tier] that
  /// the baseline knows, or of those it does not, as [known] says; of
  /// those only that fail the judgement, or that do not, where [failing]
  /// is given.
  static Iterable<String> _violations(
    AssayResult result,
    Tier tier, {
    required bool known,
    bool? failing,
  }) => [
    for (final violation in result.violations)
      if (violation.tier == tier &&
          _isKnown(violation, result) == known &&
          (failing == null ||
              (_commandOf(violation, result, known: known) == _error) ==
                  failing))
        _Annotation(
          _commandOf(violation, result, known: known),
          file: violation.file,
          range: violation.isOfWholeFile ? null : violation.range,
          title: known ? '${violation.rule} ($inBaseline)' : violation.rule,
          text: violation.messageWithHowToFix,
        ).command,
  ];

  /// The command of [violation] of [result], which the baseline knows or
  /// does not, as [known] says: an `error` where it fails the judgement,
  /// as a blocking one does, and an advisory one where the gate fails on
  /// advisory violations. This is the one place that maps the violations
  /// to the commands of the format.
  static String _commandOf(
    ResultViolation violation,
    AssayResult result, {
    required bool known,
  }) => !known && result.blocks(violation) ? _error : _notice;

  /// Whether the baseline applies to [violation], one of [result], and
  /// knows it.
  static bool _isKnown(ResultViolation violation, AssayResult result) =>
      result.baselineStateOf(violation) == BaselineState.known;
}

/// An annotation of a file, as one workflow command writes it.
final class _Annotation {
  /// Creates the annotation of the kind [kind] with [title] and [text], on
  /// [file] where it is given and, when [range] is given, at the place
  /// where the range starts.
  const _Annotation(
    this.kind, {
    required this.title,
    required this.text,
    this.file,
    this.range,
  });

  /// The name of the workflow command: what kind of annotation it is.
  final String kind;

  /// The file the annotation is on, or `null` for one of the run as a
  /// whole.
  final String? file;
  final String title;
  final String text;
  final ViolationRange? range;

  /// The workflow command, on one line.
  String get command {
    final file = this.file;
    final range = this.range;
    final properties = [
      if (file != null) 'file=${_path(file)}',
      if (range != null) ...[
        'line=${range.startLine}',
        'col=${range.startColumn}',
      ],
      'title=${_property(title)}',
    ];
    return '::$kind ${properties.join(',')}::${_data(text)}';
  }

  /// [text] as the data of a workflow command: a percent sign and the
  /// line feeds are written as their percent codes, and every other
  /// character that is not shown as [printable] writes it, but for what
  /// [keeping] matches.
  static String _data(String text, {Pattern? keeping}) => printable(
    text,
    keepsLines: true,
    keeping: keeping,
  ).replaceAll('%', '%25').replaceAll('\r', '%0D').replaceAll('\n', '%0A');

  /// [text] as the value of a property of a workflow command: escaped as
  /// data is, and besides the colon and the comma, which end a property.
  static String _property(String text, {Pattern? keeping}) => _data(
    text,
    keeping: keeping,
  ).replaceAll(':', '%3A').replaceAll(',', '%2C');

  /// [path] as the file property of a workflow command: escaped as any
  /// other property, but for a tab, which stays as it is. The format has no
  /// escape for a tab and leaves it as it is, so a tab written in a form
  /// that is seen would name a file that does not exist.
  static String _path(String path) => _property(path, keeping: '\t');
}
