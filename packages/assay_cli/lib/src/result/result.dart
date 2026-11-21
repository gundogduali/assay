import 'package:assay/assay.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:meta/meta.dart';

/// Whether a judgement passes.
enum Verdict {
  /// Nothing makes the judgement fail.
  pass,

  /// At least one [FailureReason] applies.
  fail,
}

/// A way in which a judgement fails.
enum FailureReason {
  /// A blocking rule is violated.
  blockingViolation('blocking_violation'),

  /// A file does not compile.
  compileError('compile_error'),

  /// The configuration is in error, so nothing is judged.
  configurationError('configuration_error');

  const FailureReason(this.key);

  /// The name of the reason in the result schema.
  final String key;
}

/// What a judgement covers.
enum ResultScope {
  /// The whole project.
  project,

  /// The paths the command was given.
  paths,
}

/// Whether rules were applied to a file.
enum FileStatus {
  /// The file compiles and the rules that are on judged it.
  judged('judged'),

  /// The file does not compile: its compile errors are reported and no rule
  /// is applied to it.
  notJudged('not_judged');

  const FileStatus(this.key);

  /// The name of the status in the result schema.
  final String key;
}

/// One file a judgement covers, with its status.
@immutable
final class ResultFile {
  /// Creates the record of the file at [path].
  const ResultFile({required this.path, required this.status});

  /// The path of the file relative to the project root, with forward slashes.
  final String path;

  /// Whether rules were applied to the file.
  final FileStatus status;
}

/// One error-severity diagnostic of a file that does not compile.
@immutable
final class CompileError {
  /// Creates a compile error.
  const CompileError({
    required this.file,
    required this.range,
    required this.code,
    required this.message,
  });

  /// The path of the file relative to the project root, with forward slashes.
  final String file;

  /// Where in [file] the error is.
  final ViolationRange range;

  /// The analyzer's name of the diagnostic.
  final String code;

  /// The analyzer's message.
  final String message;
}

/// What a violation in a result comes from.
enum ViolationSource {
  /// A rule of assay, judged by assay's engine.
  assay('assay'),

  /// The standard analysis command: an SDK lint, or a warning of the
  /// analyzer's own.
  sdk('sdk'),

  /// A cross-file check.
  crossFile('cross_file');

  const ViolationSource(this.key);

  /// The name of the source in the result schema.
  final String key;
}

/// One violation in a result: what the rule returned, with the rule's tier,
/// the file as the result names it and the fingerprint of the violation.
@immutable
final class ResultViolation {
  /// Creates a violation of the rule named [rule].
  const ResultViolation({
    required this.rule,
    required this.source,
    required this.tier,
    required this.file,
    required this.range,
    required this.message,
    required this.howToFix,
    required this.fingerprint,
  });

  /// The name of the rule that is violated.
  final String rule;

  /// What the violation comes from.
  final ViolationSource source;

  /// The tier of that rule.
  final Tier tier;

  /// The path of the file relative to the project root, with forward slashes.
  final String file;

  /// Where in [file] the violation is.
  final ViolationRange range;

  /// What is wrong at this place.
  final String message;

  /// One line that says how to fix the violation. It is empty for a
  /// violation from the standard analysis command for which the command
  /// gave no correction text.
  final String howToFix;

  /// The identity by which the violation is recognised again after the code
  /// around it has moved.
  final Fingerprint fingerprint;

  @override
  String toString() => '$rule at $file:$range: $message';
}

/// One suppression of a judged file.
@immutable
final class ResultSuppression {
  /// Creates the record of [suppression] in [file].
  const ResultSuppression({required this.file, required this.suppression});

  /// The path of the file relative to the project root, with forward slashes.
  final String file;

  /// The suppression as the suppression scanner read it.
  final Suppression suppression;
}

/// One configuration error, as a result names it.
@immutable
final class ResultConfigurationError {
  /// Creates the record of a configuration error.
  const ResultConfigurationError({
    required this.file,
    required this.key,
    required this.message,
  });

  /// The options file the entry in error is written in: its path relative to
  /// the project root, with forward slashes, or its address when the file is
  /// outside the project.
  final String file;

  /// The key of the entry, its parts joined by dots, such as
  /// `assay.rules.avoid_dynamic.enabled`. `null` when the file as a whole is
  /// in error.
  final String? key;

  /// What is wrong and what to do about it, in one line.
  final String message;
}

/// The configuration a judgement was made under, as a result names it.
@immutable
final class ResultConfiguration {
  /// Creates the record of a configuration. Its lists are kept in the order
  /// given.
  ResultConfiguration({
    required this.optionsFile,
    required this.preset,
    required this.presetIsDevelopmentVariant,
    required Iterable<String> rulesOn,
    required Iterable<String> rulesOff,
    required Iterable<ResultConfigurationError> errors,
  }) : rulesOn = List.unmodifiable(rulesOn),
       rulesOff = List.unmodifiable(rulesOff),
       errors = List.unmodifiable(errors);

  /// The project's root options file, relative to the project root.
  final String optionsFile;

  /// The name of the adopted preset, or `null` when the rule map in effect is
  /// not one of a preset.
  final String? preset;

  /// Whether the adopted preset is the development variant of [preset].
  /// The result schema does not carry it; the console reporter says it.
  final bool presetIsDevelopmentVariant;

  /// The names of the rules that are on. The result schema does not carry
  /// them; the console reporter counts them.
  final List<String> rulesOn;

  /// The names of the rules that the project switched off.
  final List<String> rulesOff;

  /// Every configuration error. When there is one, nothing is judged.
  final List<ResultConfigurationError> errors;
}

/// What one judgement found: the one in-memory result that every reporter is
/// a projection of.
@immutable
final class AssayResult {
  /// Creates a result. Its lists are kept in the order given.
  AssayResult({
    required this.command,
    required this.scope,
    required this.configuration,
    required Iterable<ResultFile> files,
    required Iterable<CompileError> compileErrors,
    required Iterable<ResultViolation> violations,
    required Iterable<ResultViolation> hiddenViolations,
    required Iterable<ResultSuppression> suppressions,
  }) : files = List.unmodifiable(files),
       compileErrors = List.unmodifiable(compileErrors),
       violations = List.unmodifiable(violations),
       hiddenViolations = List.unmodifiable(hiddenViolations),
       suppressions = List.unmodifiable(suppressions);

  /// The name of the command that judged, such as `check`.
  final String command;

  /// What the judgement covers.
  final ResultScope scope;

  /// The configuration the judgement was made under.
  final ResultConfiguration configuration;

  /// Every file the judgement covers. A file in an excluded path is not
  /// among them.
  final List<ResultFile> files;

  /// The compile errors of the files that are not judged.
  final List<CompileError> compileErrors;

  /// The violations in the judged files.
  final List<ResultViolation> violations;

  /// The violations that a suppression hides. They are no part of
  /// [violations] and of no count; they are kept so that they can be reported
  /// on. The ordinal of a fingerprint counts among these and [violations]
  /// together, so no two violations of a file share a fingerprint.
  final List<ResultViolation> hiddenViolations;

  /// Every suppression in the judged files.
  final List<ResultSuppression> suppressions;

  /// How many files were judged.
  int get filesJudged => _filesWith(FileStatus.judged);

  /// How many files are not judged because they do not compile.
  int get filesNotJudged => _filesWith(FileStatus.notJudged);

  /// How many violations of blocking rules there are.
  int get blocking => _violationsOf(Tier.blocking);

  /// How many violations of advisory rules there are.
  int get advisory => _violationsOf(Tier.advisory);

  /// The ways in which the judgement fails; empty when it passes.
  List<FailureReason> get failedBecause => [
    if (blocking > 0) FailureReason.blockingViolation,
    if (filesNotJudged > 0) FailureReason.compileError,
    if (configuration.errors.isNotEmpty) FailureReason.configurationError,
  ];

  /// Whether the judgement passes: it fails on a blocking violation, on a
  /// file that does not compile and on a configuration error.
  Verdict get verdict => failedBecause.isEmpty ? Verdict.pass : Verdict.fail;

  int _filesWith(FileStatus status) =>
      files.where((file) => file.status == status).length;

  int _violationsOf(Tier tier) =>
      violations.where((violation) => violation.tier == tier).length;
}
