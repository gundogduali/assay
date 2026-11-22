import 'package:assay/assay.dart';
import 'package:assay_cli/src/reporters/console_reporter.dart';
import 'package:assay_cli/src/reporters/gate_text.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// The GitHub reporter: a result as workflow commands, which GitHub turns
/// into annotations on a pull request when a step of a workflow prints
/// them to its standard output.
///
/// It writes one workflow command on one line for each configuration
/// error, each compile error and each violation of the result, and closes
/// with one line that is no command: the verdict and the totals, as the
/// console reporter words them.
///
/// - A configuration error is an `error` on its options file, with the
///   title `configuration error`.
/// - A compile error is an `error` at its file, line and column, with its
///   code as the title.
/// - A violation is at its file, line and column, with its rule as the
///   title: an `error` for a blocking rule and a `notice` for an advisory
///   one. Its text is its message and, on a line below, its how-to-fix
///   text, where it has one.
/// - A violation that the baseline knows fails no judgement, so it is a
///   `notice` whatever its tier, and its title says that it is in the
///   baseline. At turn end the baseline does not apply to a violation of a
///   rule in a changed file: a blocking one fails the gate also when the
///   baseline holds it, and is an `error` like any other.
///
/// An `error` is therefore what makes a judgement fail, and nothing else.
/// The platform shows a limited number of annotations, so that comes
/// first: the configuration errors, the compile errors, the violations of
/// blocking rules and then those of advisory rules. The format has no
/// place for what the baseline says of a violation, so every violation is
/// written, one the baseline knows after the others of its tier. A
/// violation that a suppression hides is left out, and so is what only the
/// gate finds besides: a new suppression, a configuration change and the
/// growth of the baseline.
///
/// A path is the one of the result: relative to the project root, with
/// forward slashes. Every text is escaped as a workflow command requires,
/// so no message, path or rule ends a command or starts another.
///
/// GitHub reads workflow commands from the standard output of a step only.
/// A report that is written to a file holds the same lines, and annotates
/// nothing until a step prints the file.
final class GithubReporter implements Reporter {
  /// Creates the reporter.
  const GithubReporter();

  /// The title of the annotation of a configuration error.
  static const configurationErrorTitle = 'configuration error';

  /// The command of what makes a judgement fail.
  static const _error = 'error';

  /// The command of what makes no judgement fail.
  static const _notice = 'notice';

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
      for (final error in result.compileErrors)
        _Annotation(
          _error,
          file: error.file,
          range: error.range,
          title: error.code,
          text: error.message,
        ).command,
      for (final tier in const [Tier.blocking, Tier.advisory])
        for (final known in const [false, true])
          for (final violation in result.violations)
            if (violation.tier == tier && _isKnown(violation, result) == known)
              _Annotation(
                _commandOf(tier, known: known),
                file: violation.file,
                range: violation.range,
                title: known
                    ? '${violation.rule} ($inBaseline)'
                    : violation.rule,
                text: violation.messageWithHowToFix,
              ).command,
      const ConsoleReporter().verdict(result),
    ];
    return '${lines.join('\n')}\n';
  }

  /// The command of a violation of a rule of [tier], which the baseline
  /// knows or does not, as [known] says. This is the one place that maps
  /// the tiers to the commands of the format.
  static String _commandOf(Tier tier, {required bool known}) => switch (tier) {
    Tier.blocking when !known => _error,
    Tier.blocking || Tier.advisory => _notice,
  };

  /// Whether the baseline applies to [violation], one of [result], and
  /// knows it.
  static bool _isKnown(ResultViolation violation, AssayResult result) =>
      result.baselineStateOf(violation) == BaselineState.known;
}

/// An annotation of a file, as one workflow command writes it.
final class _Annotation {
  /// Creates the annotation of the kind [kind] with [title] and [text], on
  /// [file] and, when [range] is given, at the place where the range
  /// starts.
  const _Annotation(
    this.kind, {
    required this.file,
    required this.title,
    required this.text,
    this.range,
  });

  /// The name of the workflow command: what kind of annotation it is.
  final String kind;
  final String file;
  final String title;
  final String text;
  final ViolationRange? range;

  /// The workflow command, on one line.
  String get command {
    final range = this.range;
    final properties = [
      'file=${_property(file)}',
      if (range != null) ...[
        'line=${range.startLine}',
        'col=${range.startColumn}',
      ],
      'title=${_property(title)}',
    ];
    return '::$kind ${properties.join(',')}::${_data(text)}';
  }

  /// [text] as the data of a workflow command: a percent sign and the
  /// characters that end a line are written as their percent codes.
  static String _data(String text) => text
      .replaceAll('%', '%25')
      .replaceAll('\r', '%0D')
      .replaceAll('\n', '%0A');

  /// [text] as the value of a property of a workflow command: escaped as
  /// data is, and besides the colon and the comma, which end a property.
  static String _property(String text) =>
      _data(text).replaceAll(':', '%3A').replaceAll(',', '%2C');
}
