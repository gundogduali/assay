import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:meta/meta.dart';

/// The rules that no suppression silences in assay's engine.
///
/// A suppression that names one of them is recorded like any other and hides
/// nothing: the rule is always judged. Neither does a blanket form hide a
/// violation of one of them.
///
/// The one such rule is `suppression_requires_justification`: a suppression
/// of it would take the need for a justification away from every other
/// suppression it covers.
const Set<String> rulesNoSuppressionSilences = {
  SuppressionRequiresJustification.ruleName,
};

/// The command a judgement is made for: its name, and the configuration
/// errors the command found itself, before anything was judged.
@immutable
final class JudgingCommand {
  /// Creates the command named [name], which found
  /// [otherConfigurationErrors] itself.
  const JudgingCommand(this.name, {this.otherConfigurationErrors = const []});

  /// The name of the command, as a result carries it.
  final String name;

  /// The configuration errors that something else than the configuration
  /// reader found, such as a baseline file that cannot be read.
  final List<ResultConfigurationError> otherConfigurationErrors;
}

/// assay's own engine: the command-line host's way of judging a project.
///
/// It resolves each file through the analyzer library, runs every rule that
/// the configuration switches on with that rule's parameters, and applies
/// excluded paths and suppressions itself, and gives every violation its
/// fingerprint. A file that does not compile is not judged: its compile
/// errors are reported and no rule is applied to it. No suppression changes
/// that: a compile error fails the file also where a suppression names it.
/// Neither is a file judged that cannot be read, or that is not valid
/// UTF-8: the analyzer would read it as empty, and the engine says why it
/// is not judged where the compile errors stand.
///
/// A rule that throws while it judges a file does not end the run. The
/// file is not judged, and the reason names the rule and what it threw;
/// the other files are judged all the same.
final class Engine {
  /// Creates an engine that judges with [rules].
  ///
  /// [neverSilenced] holds the names of the rules that no suppression
  /// silences.
  const Engine({
    required this.rules,
    this.neverSilenced = rulesNoSuppressionSilences,
  });

  /// The prefix a suppression names a rule of assay with: the name of
  /// assay's analyzer plugin. The unprefixed form silences no rule of assay.
  static const pluginPrefix = 'assay';

  /// The code under which the engine says that a file is not judged
  /// because a rule threw while it judged the file.
  static const ruleFailed = 'rule_failed';

  /// The blanket form that silences every rule of assay where it applies.
  ///
  /// The engine follows the analyzer host. There a rule of assay is a lint
  /// whatever its tier, so this form silences it, and the forms that name
  /// warnings or hints do not.
  static const blanketForm = 'type=lint';

  /// The rules the engine judges with. The names in a configuration are
  /// resolved through them.
  final RuleRegistry rules;

  /// The names of the rules that no suppression silences.
  final Set<String> neverSilenced;

  /// Judges [project] under [configuration] and returns what it found.
  ///
  /// [paths] are absolute paths of files and directories inside the project.
  /// When there are any, only the files at and below them are judged, and
  /// the scope of the result is the paths; otherwise it is the project.
  /// [command] is the command the judgement is made for, which is `check`
  /// unless given.
  ///
  /// When [configuration] is in error, or [command] found a configuration
  /// error itself, nothing is judged: the result names the configuration
  /// errors, holds no file and fails.
  ///
  /// Throws a [StateError] when [configuration] switches on a rule that
  /// [rules] does not have.
  Future<AssayResult> judge(
    Project project,
    Configuration configuration, {
    List<String> paths = const [],
    JudgingCommand command = const JudgingCommand('check'),
  }) async {
    final scope = paths.isEmpty ? ResultScope.project : ResultScope.paths;
    final resultConfiguration = configurationOf(
      project,
      configuration,
      otherConfigurationErrors: command.otherConfigurationErrors,
    );
    if (resultConfiguration.errors.isNotEmpty) {
      return AssayResult.ofNoFile(
        command: command.name,
        scope: scope,
        configuration: resultConfiguration,
      );
    }

    final judgement = _Judgement(this, project, configuration);
    final context = project.pathContext;
    bool isAsked(String file) =>
        paths.isEmpty ||
        paths.any((path) => path == file || context.isWithin(path, file));

    for (final path in project.judgedFiles(configuration)) {
      if (isAsked(path)) await judgement.judge(path);
    }
    return AssayResult(
      command: command.name,
      scope: scope,
      configuration: resultConfiguration,
      files: judgement.files,
      compileErrors: judgement.compileErrors,
      violations: judgement.violations,
      hiddenViolations: judgement.hiddenViolations,
      suppressions: judgement.suppressions,
    );
  }

  /// [configuration], the configuration of [project], as a result names the
  /// configuration it was made under, with [otherConfigurationErrors] among
  /// its errors. It is what a result carries that was made without a file
  /// being judged.
  ResultConfiguration configurationOf(
    Project project,
    Configuration configuration, {
    List<ResultConfigurationError> otherConfigurationErrors = const [],
  }) => ResultConfiguration(
    optionsFile: project.relativePath(project.optionsFile),
    preset: configuration.preset?.name,
    presetIsDevelopmentVariant:
        configuration.preset?.isDevelopmentVariant ?? false,
    rulesOn: [for (final rule in configuration.rulesOn) rule.name],
    rulesOff: [for (final rule in configuration.rulesOff) rule.name],
    errors: [
      for (final error in configuration.errors)
        ResultConfigurationError(
          file: project.nameOf(error.file),
          key: error.key,
          message: error.message,
        ),
      ...otherConfigurationErrors,
    ],
  );

  /// The violations of [found] as a result carries them: each with the tier
  /// of its rule, with [file] and with its fingerprint.
  ///
  /// [found] holds every violation in the resolved compilation unit [unit],
  /// in source order: the ordinal of a fingerprint counts among them all.
  static List<ResultViolation> _fingerprinted(
    List<({Rule rule, Violation violation})> found,
    ResolvedUnit unit,
    String file,
  ) {
    final fingerprints = fingerprintsOf([
      for (final (rule: _, :violation) in found)
        (
          rule: violation.rule,
          file: file,
          line: violation.isOfWholeFile
              ? ''
              : lineAt(unit.content, unit.lineInfo, violation.range.startLine),
        ),
    ]);
    return [
      for (final (index, (:rule, :violation)) in found.indexed)
        ResultViolation(
          rule: violation.rule,
          source: ViolationSource.assay,
          tier: rule.tier,
          file: file,
          range: violation.range,
          message: violation.message,
          howToFix: violation.howToFix,
          fingerprint: fingerprints[index],
        ),
    ];
  }

  Rule _ruleNamed(String name) =>
      rules.find(name) ??
      (throw StateError(
        'The configuration switches on the rule `$name`, which is not among '
        'the rules of the engine.',
      ));

  /// Whether one of [suppressions], the suppressions of the file [violation]
  /// is in, hides it.
  ///
  /// The prefixed form of the rule's name silences a rule of assay, and so
  /// does [blanketForm]; the unprefixed form does not. Nothing silences a
  /// rule of [neverSilenced].
  bool _isSilenced(Violation violation, List<Suppression> suppressions) {
    if (neverSilenced.contains(violation.rule)) return false;
    final code = '$pluginPrefix/${violation.rule}';
    final line = violation.range.startLine;
    return suppressions.any(
      (suppression) =>
          suppression.silences(code, line: line) ||
          suppression.silences(blanketForm, line: line),
    );
  }

  static bool _hasCompileError(ResolvedUnitResult resolved) => resolved
      .diagnostics
      .any((diagnostic) => diagnostic.severity == Severity.error);

  /// The error-severity diagnostics of [resolved], the file a result names
  /// [file], in source order.
  static List<CompileError> _compileErrorsOf(
    ResolvedUnitResult resolved,
    String file,
  ) {
    final errors =
        resolved.diagnostics
            .where((diagnostic) => diagnostic.severity == Severity.error)
            .toList()
          ..sort((a, b) => a.offset.compareTo(b.offset));
    return [
      for (final error in errors)
        CompileError(
          file: file,
          range: _rangeOf(resolved, error.offset, error.length),
          code: error.diagnosticCode.lowerCaseName,
          message: error.message,
        ),
    ];
  }

  static ViolationRange _rangeOf(
    ResolvedUnitResult resolved,
    int offset,
    int length,
  ) {
    final start = resolved.lineInfo.getLocation(offset);
    final end = resolved.lineInfo.getLocation(offset + length);
    return ViolationRange(
      startLine: start.lineNumber,
      startColumn: start.columnNumber,
      endLine: end.lineNumber,
      endColumn: end.columnNumber,
    );
  }

  /// Source order, and the rule name where two violations start together.
  static int _compare(Violation a, Violation b) {
    final byLine = a.range.startLine.compareTo(b.range.startLine);
    if (byLine != 0) return byLine;
    final byColumn = a.range.startColumn.compareTo(b.range.startColumn);
    return byColumn != 0 ? byColumn : a.rule.compareTo(b.rule);
  }
}

/// One judgement of a project by the engine while it runs: the rules that
/// are on, and what was found in the files judged so far.
final class _Judgement {
  _Judgement(this._engine, this._project, Configuration configuration)
    : _rulesOn = [
        for (final configured in configuration.rulesOn)
          (
            rule: _engine._ruleNamed(configured.name),
            parameters: configured.parameters,
          ),
      ],
      _exclusions = _project.exclusionsOf(configuration);

  final Engine _engine;
  final Project _project;
  final List<({Rule rule, RuleParameters parameters})> _rulesOn;
  final Exclusions _exclusions;

  final files = <ResultFile>[];
  final compileErrors = <CompileError>[];
  final violations = <ResultViolation>[];
  final hiddenViolations = <ResultViolation>[];
  final suppressions = <ResultSuppression>[];

  /// Judges the file at the absolute path [path] and adds what was found.
  Future<void> judge(String path) async {
    final file = _project.relativePath(path);
    // The analyzer reads a file it cannot read as text as an empty one,
    // and finds nothing in it. Such a file is not judged with nothing
    // found: it is not judged, and why stands where its compile errors
    // would.
    if (_project.whyNotRead(path, file: file) case final why?) {
      _notJudged(file, [why]);
      return;
    }
    final resolved = await _resolved(path);
    final errors = Engine._compileErrorsOf(resolved, file);
    if (errors.isNotEmpty) {
      _notJudged(file, errors);
      return;
    }
    final unit = ResolvedUnit.of(resolved);
    final (:found, :failed) = _foundIn(unit, path, file);
    if (failed.isNotEmpty) {
      _notJudged(file, failed);
      return;
    }
    files.add(ResultFile(path: file, status: FileStatus.judged));
    final inFile = suppressionsOf(unit);
    suppressions.addAll([
      for (final suppression in inFile)
        ResultSuppression(file: file, suppression: suppression),
    ]);
    found.sort((a, b) => Engine._compare(a.violation, b.violation));
    // The reported violations and the hidden ones are counted together:
    // an ordinal says which of the violations on identical lines one is,
    // whether or not a suppression hides it. So no two violations of a
    // file share a fingerprint, and a violation keeps its fingerprint when
    // another one on an identical line becomes suppressed or is
    // suppressed no longer.
    final fingerprinted = Engine._fingerprinted(found, unit, file);
    for (final (index, (rule: _, :violation)) in found.indexed) {
      (_engine._isSilenced(violation, inFile) ? hiddenViolations : violations)
          .add(fingerprinted[index]);
    }
  }

  /// What the rules that are on find in [unit], the file at the absolute
  /// path [path] that a result names [file]: the violations, in no order,
  /// and apart from them why the file is not judged, for each rule that
  /// threw while it judged the file. Whatever a rule throws is caught, an
  /// error like a stack that overflowed as well, and the other rules still
  /// judge the file, so that each rule that fails on it is named. What
  /// they found is not reported then: the file was not judged.
  ({List<({Rule rule, Violation violation})> found, List<CompileError> failed})
  _foundIn(ResolvedUnit unit, String path, String file) {
    final found = <({Rule rule, Violation violation})>[];
    final failed = <CompileError>[];
    for (final (:rule, :parameters) in _rulesOn) {
      if (_exclusions.excludesFileFor(rule.name, path)) continue;
      try {
        for (final violation in rule.violationsIn(unit, parameters)) {
          found.add((rule: rule, violation: violation));
        }
      } on Object catch (error) {
        final thrown = firstLineOf('$error');
        failed.add(
          CompileError.notJudged(
            file: file,
            code: Engine.ruleFailed,
            message:
                'assay could not judge this file: the rule `${rule.name}` '
                'failed while it judged the file, with '
                '`${thrown.isEmpty ? error.runtimeType : thrown}` That is a '
                'defect of the rule, not of the file.',
          ),
        );
      }
    }
    return (found: found, failed: failed);
  }

  /// The file at [path] as the analyzer resolves it.
  ///
  /// The analyzer hands out no compile error that a suppression of the
  /// file names. A file with a suppression is therefore asked for its
  /// compile errors without its suppressions first; that answer holds
  /// them all.
  Future<ResolvedUnitResult> _resolved(String path) async {
    final unsuppressed = await _project.resolveWithoutSuppressions(path);
    return unsuppressed == null || !Engine._hasCompileError(unsuppressed)
        ? await _project.resolve(path)
        : unsuppressed;
  }

  /// Notes that [file] is not judged, because of [errors].
  void _notJudged(String file, List<CompileError> errors) {
    files.add(ResultFile(path: file, status: FileStatus.notJudged));
    compileErrors.addAll(errors);
  }
}
