import 'package:assay/assay.dart';
import 'package:assay_cli/src/engine/opened_file.dart';
import 'package:assay_cli/src/engine/result_violations.dart';
import 'package:assay_cli/src/engine/rule_pass.dart';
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
  /// [otherConfigurationErrors] itself; with [crossFile] it runs the
  /// cross-file checks on the whole project beside the two engines, and
  /// with [projectFiles] the project-file checks.
  const JudgingCommand(
    this.name, {
    this.otherConfigurationErrors = const [],
    this.crossFile = false,
    this.projectFiles = false,
  });

  /// The name of the command, as a result carries it.
  final String name;

  /// The configuration errors that something else than the configuration
  /// reader found, such as a baseline file that cannot be read.
  final List<ResultConfigurationError> otherConfigurationErrors;

  /// Whether the command runs the cross-file checks on the whole project
  /// beside the two engines, as the gate and the baseline commands do.
  /// assay's engine alone runs no cross-file check, whatever this says.
  final bool crossFile;

  /// Whether the command runs the project-file checks on the project
  /// beside the two engines, as the gate and the baseline commands do,
  /// whatever the files it judges. assay's engine alone runs none of them,
  /// whatever this says.
  final bool projectFiles;
}

/// assay's own engine: the command-line host's way of judging a project.
///
/// It resolves each file through the analyzer library, runs every rule that
/// the configuration switches on with that rule's parameters, and applies
/// excluded paths and suppressions itself, and gives every violation its
/// fingerprint. Where a rule that is on takes over the violation of another
/// at one place, by its `takesOver`, that place carries its violation alone,
/// before any suppression is applied. Where the standard analysis of the
/// SDK reports the defect of a rule itself, by the rule's `reportedBySdk`,
/// the rule leaves the place to it, so that the gate, which runs both,
/// reports one violation there. A file that does not compile is not
/// judged: its compile errors are reported and no rule is applied to it.
/// No suppression changes that: a compile error fails the file also where
/// a suppression names it. Neither is a file judged that cannot be read,
/// or that is not valid UTF-8: the analyzer would read it as empty, and
/// the engine says why it is not judged where the compile errors stand.
///
/// A rule that throws while it judges a file does not end the run. The
/// file is not judged, and the reason names the rule and what it threw;
/// the other files are judged all the same.
final class Engine {
  /// Creates an engine that judges with [rules].
  ///
  /// [neverSilenced] holds the names of the rules that no suppression
  /// silences. [sdk] is the release of the SDK whose standard analysis runs
  /// beside the engine: the one that runs assay unless given.
  const Engine({
    required this.rules,
    this.neverSilenced = rulesNoSuppressionSilences,
    this.sdk = .running,
  });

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

  /// The release of the SDK whose standard analysis runs beside the
  /// engine, as the gate runs it with the SDK that runs assay: a rule
  /// leaves its places to the diagnostic it names, by its
  /// `reportedBySdk`, where that release reports it under the
  /// configuration. `null` stands for no SDK, so that every rule reports
  /// what it finds, as where the rules themselves are tested or measured.
  final SdkRelease? sdk;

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
    for (final path in filesAskedFor(project, configuration, paths: paths)) {
      await judgement.judge(path);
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
    packagesNotFetched: packagesNotFetched(project, configuration),
  );

  /// The pass of the rules that [configuration], the configuration of
  /// [project], switches on, as the engine judges a file of [project] with
  /// it.
  ///
  /// Throws a [StateError] when [configuration] switches on a rule that
  /// [rules] does not have.
  RulePass rulePassOf(Project project, Configuration configuration) {
    final rulesOn = [
      for (final configured in configuration.rulesOn)
        (rule: _ruleNamed(configured.name), parameters: configured.parameters),
    ];
    return RulePass(
      rulesOn,
      project.exclusionsOf(configuration),
      leftToSdk: {
        for (final (:rule, parameters: _) in rulesOn)
          if (rule.reportedBySdk?.isReportedUnder(configuration, sdk: sdk) ??
              false)
            rule.name,
      },
    );
  }

  Rule _ruleNamed(String name) =>
      rules.find(name) ??
      (throw StateError(
        'The configuration switches on the rule `$name`, which is not among '
        'the rules of the engine.',
      ));

  /// Whether one of [suppressions], the suppressions of a file, hides a
  /// violation of the rule named [rule] that starts on [line] of the file.
  ///
  /// The rule's name silences a rule of assay, with the prefix of assay's
  /// plugin or without it, as the analyzer host decides it as well; so does
  /// [blanketForm]. Nothing silences a rule of [neverSilenced], in either
  /// form.
  bool isSilenced(
    String rule, {
    required int line,
    required List<Suppression> suppressions,
  }) {
    if (neverSilenced.contains(rule)) return false;
    return suppressions.any(
      (suppression) =>
          suppression.silencesRule(rule, line: line) ||
          suppression.silences(blanketForm, line: line),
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

/// One judgement of a project by the engine while it runs: the pass of
/// the rules that are on, and what was found in the files judged so far.
final class _Judgement {
  _Judgement(this._engine, this._project, Configuration configuration)
    : _pass = _engine.rulePassOf(_project, configuration);

  final Engine _engine;
  final Project _project;
  final RulePass _pass;

  final files = <ResultFile>[];
  final compileErrors = <CompileError>[];
  final violations = <ResultViolation>[];
  final hiddenViolations = <ResultViolation>[];
  final suppressions = <ResultSuppression>[];

  /// Judges the file at the absolute path [path] and adds what was found.
  Future<void> judge(String path) async {
    final file = _project.relativePath(path);
    final (:unit, :whyNot) = await openFile(_project, path, file: file);
    if (unit == null) {
      _notJudged(file, whyNot);
      return;
    }
    final (:found, takenOver: _, :failed) = _pass.foundIn(unit, path, file);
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
    final fingerprinted = resultViolationsOf(found, unit, file);
    for (final (index, (rule: _, :violation, fixAvailable: _))
        in found.indexed) {
      final silenced = _engine.isSilenced(
        violation.rule,
        line: violation.range.startLine,
        suppressions: inFile,
      );
      (silenced ? hiddenViolations : violations).add(fingerprinted[index]);
    }
  }

  /// Notes that [file] is not judged, because of [errors].
  void _notJudged(String file, List<CompileError> errors) {
    files.add(ResultFile(path: file, status: FileStatus.notJudged));
    compileErrors.addAll(errors);
  }
}

/// Whether [configuration], the configuration of [project], is in error
/// because the packages of the project are not fetched: an options file
/// it includes cannot be read, or cannot be compared with the preset it is
/// the development variant of, and the project has no package
/// `assay_lints`, which holds the presets, among its packages. That is so
/// where the project has no package configuration, as after `flutter
/// clean` and in a fresh checkout, and where the package configuration is
/// older than the adoption of the preset.
bool packagesNotFetched(Project project, Configuration configuration) =>
    configuration.errors.any(
      (error) => _whereAPackageIsMissing.contains(error.kind),
    ) &&
    project.pathOf(Preset.core.address) == null;

/// The configuration errors a package that cannot be resolved leads to.
const Set<ConfigurationErrorKind> _whereAPackageIsMissing = {
  ConfigurationErrorKind.invalidInclude,
  ConfigurationErrorKind.presetNotComparable,
};
