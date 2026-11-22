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

  /// The change under judgement adds entries to the baseline. Only the gate
  /// at turn end fails in this way.
  baselineGrowth('baseline_growth'),

  /// The configuration is in error, so nothing is judged.
  configurationError('configuration_error');

  const FailureReason(this.key);

  /// The name of the reason in the result schema.
  final String key;
}

/// What a judgement covers.
enum ResultScope {
  /// The whole project.
  project('project'),

  /// The changed files: what the gate judges at turn end.
  changed('changed'),

  /// The paths the command was given.
  paths('paths');

  const ResultScope(this.key);

  /// The name of the scope in the result schema.
  final String key;
}

/// Whether rules were applied to a file.
enum FileStatus {
  /// The file compiles and the rules that are on judged it.
  judged('judged'),

  /// The file does not compile, or assay could not judge it for a reason
  /// the compile errors name: what is reported of it are its compile
  /// errors, and no rule is applied to it.
  notJudged('not_judged');

  const FileStatus(this.key);

  /// The name of the status in the result schema.
  final String key;
}

/// One file a judgement covers, with its status.
@immutable
final class ResultFile {
  /// Creates the record of the file at [path].
  const ResultFile({
    required this.path,
    required this.status,
    this.changed = false,
  });

  /// The path of the file relative to the project root, with forward slashes.
  final String path;

  /// Whether rules were applied to the file.
  final FileStatus status;

  /// Whether the file is a changed file of the change under judgement. Only
  /// the gate at turn end judges a change, so it is `false` everywhere else.
  final bool changed;
}

/// One error-severity diagnostic of a file that does not compile, or the
/// reason assay could not judge a file, see [CompileError.notJudged].
@immutable
final class CompileError {
  /// Creates a compile error.
  const CompileError({
    required this.file,
    required this.range,
    required this.code,
    required this.message,
  });

  /// Creates the record that assay could not judge [file], for the reason
  /// [message] gives, under [code], a code of assay's own. It stands where
  /// the compile errors of a file that does not compile stand, at the
  /// start of the file: such a file is not judged either, and fails a
  /// judgement in the same way.
  const CompileError.notJudged({
    required this.file,
    required this.code,
    required this.message,
  }) : range = const ViolationRange(
         startLine: 1,
         startColumn: 1,
         endLine: 1,
         endColumn: 1,
       );

  /// The code under which assay's engine says that a file is not judged
  /// because what it holds is not valid UTF-8.
  static const fileIsNotUtf8 = 'file_is_not_utf8';

  /// The code under which assay's engine says that a file is not judged
  /// because it cannot be read.
  static const fileCannotBeRead = 'file_cannot_be_read';

  /// The code under which the gate says that a changed Dart file is not
  /// among the files assay's engine judges, although the configuration
  /// does not exclude it.
  static const fileCouldNotBeJudged = 'file_could_not_be_judged';

  /// The path of the file relative to the project root, with forward slashes.
  final String file;

  /// Where in [file] the error is.
  final ViolationRange range;

  /// The analyzer's name of the diagnostic, or a code of assay's own for a
  /// file assay could not judge.
  final String code;

  /// The analyzer's message.
  final String message;

  /// Two compile errors are equal when they are alike in every part: the
  /// two engines of the gate report the same compile error alike.
  @override
  bool operator ==(Object other) =>
      other is CompileError &&
      other.file == file &&
      other.range == range &&
      other.code == code &&
      other.message == message;

  @override
  int get hashCode => Object.hash(file, range, code, message);

  @override
  String toString() => '$code at $file:$range: $message';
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

/// What the baseline says of a violation it applies to.
enum BaselineState {
  /// The baseline holds the violation.
  known('known'),

  /// A baseline was consulted, and it does not hold the violation.
  notKnown('new');

  const BaselineState(this.key);

  /// The name of the state in the result schema.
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
    this.fixAvailable = false,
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

  /// Whether a fix removes the violation.
  final bool fixAvailable;

  /// The [message] and, on a line below it, the [howToFix] text, where the
  /// violation has one: what a reporter writes of the violation where its
  /// format has one text for both.
  String get messageWithHowToFix =>
      [message, if (howToFix.isNotEmpty) howToFix].join('\n');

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

/// A suppression that the change under judgement added.
@immutable
final class NewSuppression {
  /// Creates the record of [suppression], which the change added to [file].
  const NewSuppression({
    required this.file,
    required this.suppression,
    required this.identity,
  });

  /// The path of the file relative to the project root, with forward slashes.
  final String file;

  /// The suppression as the suppression scanner read it.
  final Suppression suppression;

  /// The identity by which the suppression is recognised again after the
  /// code around it has moved, as the comparison with the state before the
  /// change made it. The gate hands a new suppression to an agent once per
  /// session by it.
  final String identity;
}

/// One change of the configuration that the change under judgement made.
@immutable
final class ConfigurationChange {
  /// Creates the record of a configuration change.
  const ConfigurationChange({
    required this.key,
    required this.before,
    required this.after,
  });

  /// The key of the entry, its parts joined by dots, such as
  /// `assay.rules.avoid_dynamic.enabled`.
  final String key;

  /// The value before the change, as JSON holds it; `null` when the entry
  /// was not there.
  final Object? before;

  /// The value after the change, as JSON holds it; `null` when the entry is
  /// gone.
  final Object? after;
}

/// One growth record of the baseline: the trace that one run of the command
/// that adds entries leaves in the baseline file.
@immutable
final class BaselineGrowthRecord {
  /// Creates a growth record.
  const BaselineGrowthRecord({
    required this.seq,
    required this.at,
    required this.added,
  });

  /// The sequence number of the record in the baseline file.
  final int seq;

  /// When the entries were added.
  final DateTime at;

  /// How many entries the run added.
  final int added;
}

/// One entry of the baseline that is there now and was not there before:
/// before the change under judgement at turn end, and in the project
/// judgement at the commit before the one that is checked out.
@immutable
final class BaselineGrowthEntry {
  /// Creates the record of the added entry of the violation with
  /// [fingerprint].
  const BaselineGrowthEntry({required this.fingerprint, required this.addedIn});

  /// The fingerprint of the violation the entry stands for: what the entry
  /// is told by from every other.
  final Fingerprint fingerprint;

  /// The sequence number of the growth record the entry is stamped with, or
  /// `null` for an entry without a stamp, as one written by hand can be.
  final int? addedIn;

  /// The name of the rule of the violation the entry stands for.
  String get rule => fingerprint.rule;

  /// The file of that violation, relative to the project root, with forward
  /// slashes.
  String get file => fingerprint.file;
}

/// How the baseline grew since the commit before the one that is checked
/// out: what the project judgement of the gate says of the growth of the
/// baseline in a repository.
@immutable
final class BaselineGrowthSince {
  /// Creates the record of [added] entries added since [commit].
  const BaselineGrowthSince({required this.commit, required this.added});

  /// The name of the commit the baseline is compared with: the first parent
  /// of the commit that is checked out.
  final String commit;

  /// How many entries the baseline holds now that it did not hold at
  /// [commit].
  final int added;
}

/// What the baseline says of a result: the state of the baseline file after
/// the run, and which violations of the result it holds.
@immutable
final class ResultBaseline {
  /// Creates the baseline's part of a result. Its growth records are kept
  /// in the order given.
  ResultBaseline({
    required this.file,
    required this.size,
    required this.removedNow,
    required Iterable<BaselineGrowthRecord> growth,
    required Iterable<Fingerprint> known,
    this.sincePreviousCommit,
  }) : growth = List.unmodifiable(growth),
       known = Set.unmodifiable(known);

  /// The baseline file, relative to the project root, with forward slashes.
  final String file;

  /// How many entries the baseline holds after the run.
  final int size;

  /// How many entries the run removed because they no longer match.
  final int removedNow;

  /// The growth records of the baseline file.
  final List<BaselineGrowthRecord> growth;

  /// The fingerprints the baseline holds among those of the violations of
  /// the result: the `known` violations. Every other violation is `new`.
  final Set<Fingerprint> known;

  /// How the baseline grew since the commit before the one that is checked
  /// out. Only the project judgement of the gate says it, and only where
  /// there is such a commit to read the baseline file at: `null` everywhere
  /// else, where [growth] is what is known of how the baseline grew.
  final BaselineGrowthSince? sincePreviousCommit;
}

/// What the gate tells an agent: the ordered text within the budget, and
/// whether there is anything to hand over.
@immutable
final class GateMessage {
  /// Creates a message.
  const GateMessage({
    required this.text,
    required this.deliver,
    required this.counts,
  });

  /// The most characters a message has: about 8,000. The hook protocol of
  /// an agent caps the text a hook hands to the model, and cuts what is over
  /// its cap down to a short preview.
  static const budget = 8000;

  /// The text for the agent: plain text without escape codes.
  final String text;

  /// Whether [text] is to be handed to the agent. It is `false` when the
  /// gate passes and nothing is new since the earlier gate runs of the
  /// session: the agent then stops.
  final bool deliver;

  /// The counts of the first line of [text] by themselves, without the
  /// verdict and the scope before them: what was judged and what was
  /// found, such as `1 blocking, 0 advisory, 1 changed file`. A notice for
  /// the person names them. The result schema does not carry them apart.
  final String counts;
}

/// What only the gate knows of a result: why it fails, what the baseline
/// says, what the change added besides violations, and what is handed to
/// an agent.
@immutable
final class GateDetails {
  /// Creates the gate's part of a result. Its lists are kept in the order
  /// given.
  GateDetails({
    required Iterable<FailureReason> failedBecause,
    required Iterable<Fingerprint> inBaseline,
    required Iterable<BaselineGrowthEntry> baselineGrowth,
    required Iterable<BaselineGrowthRecord> growthRecords,
    required Iterable<NewSuppression> newSuppressions,
    required Iterable<ConfigurationChange> configurationChanges,
    required this.message,
    required this.reportPath,
  }) : failedBecause = List.unmodifiable(failedBecause),
       inBaseline = Set.unmodifiable(inBaseline),
       baselineGrowth = List.unmodifiable(baselineGrowth),
       growthRecords = List.unmodifiable(growthRecords),
       newSuppressions = List.unmodifiable(newSuppressions),
       configurationChanges = List.unmodifiable(configurationChanges);

  /// The ways in which the gate fails; empty when it passes.
  final List<FailureReason> failedBecause;

  /// The fingerprints of the violations of the result that the baseline
  /// knows.
  final Set<Fingerprint> inBaseline;

  /// The entries the change added to the baseline; in the project
  /// judgement, those added since the commit before the one that is
  /// checked out.
  final List<BaselineGrowthEntry> baselineGrowth;

  /// The growth records that [baselineGrowth] belongs to.
  final List<BaselineGrowthRecord> growthRecords;

  /// The suppressions the change added.
  final List<NewSuppression> newSuppressions;

  /// The changes the change made to the configuration.
  final List<ConfigurationChange> configurationChanges;

  /// What the gate tells an agent.
  final GateMessage message;

  /// The path of the full report, relative to the project root, with
  /// forward slashes: the console form of the result, with nothing cut.
  final String reportPath;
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
    this.baseline,
    this.gate,
  }) : files = List.unmodifiable(files),
       compileErrors = List.unmodifiable(compileErrors),
       violations = List.unmodifiable(violations),
       hiddenViolations = List.unmodifiable(hiddenViolations),
       suppressions = List.unmodifiable(suppressions);

  /// Creates the result of a judgement that judged no file, such as one
  /// under a configuration in error: it holds no file and nothing that was
  /// found in one.
  AssayResult.ofNoFile({
    required String command,
    required ResultScope scope,
    required ResultConfiguration configuration,
  }) : this(
         command: command,
         scope: scope,
         configuration: configuration,
         files: const [],
         compileErrors: const [],
         violations: const [],
         hiddenViolations: const [],
         suppressions: const [],
       );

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

  /// What the baseline says of the result; `null` when no baseline was
  /// consulted: there is no baseline file, or the command was told to leave
  /// it aside.
  final ResultBaseline? baseline;

  /// What only the gate knows of the result; `null` for the result of any
  /// other command.
  final GateDetails? gate;

  /// The fingerprints of the violations of the result that the baseline
  /// holds: the `known` ones. The gate says which they are itself.
  late final Set<Fingerprint> inBaseline =
      gate?.inBaseline ??
      {
        for (final violation in violations)
          if (baseline?.known.contains(violation.fingerprint) ?? false)
            violation.fingerprint,
      };

  /// What the baseline says of [violation], one of [violations], or `null`
  /// when the baseline does not apply to it: no baseline was consulted, or
  /// the violation is one of a rule at turn end, where every violation in a
  /// changed file counts whatever the baseline holds.
  BaselineState? baselineStateOf(ResultViolation violation) {
    final applies =
        baseline != null &&
        (scope != ResultScope.changed ||
            violation.source == ViolationSource.crossFile);
    if (!applies) return null;
    return inBaseline.contains(violation.fingerprint)
        ? BaselineState.known
        : BaselineState.notKnown;
  }

  /// Whether [recorded], one of [suppressions], is a new suppression: one
  /// that the change under judgement added. Only the gate at turn end finds
  /// one, so it is `false` everywhere else.
  bool isNew(ResultSuppression recorded) =>
      _newSuppressions.contains(_placeOf(recorded.file, recorded.suppression));

  late final Set<(String, int, int)> _newSuppressions = {
    for (final added in gate?.newSuppressions ?? const <NewSuppression>[])
      _placeOf(added.file, added.suppression),
  };

  /// Where a suppression stands: no two of a result stand in one place.
  static (String, int, int) _placeOf(String file, Suppression suppression) =>
      (file, suppression.line, suppression.column);

  /// This result with what [baseline] says of it.
  AssayResult withBaseline(ResultBaseline baseline) => AssayResult(
    command: command,
    scope: scope,
    configuration: configuration,
    files: files,
    compileErrors: compileErrors,
    violations: violations,
    hiddenViolations: hiddenViolations,
    suppressions: suppressions,
    baseline: baseline,
    gate: gate,
  );

  /// How many files were judged.
  int get filesJudged => _filesWith(FileStatus.judged);

  /// How many files are not judged because they do not compile.
  int get filesNotJudged => _filesWith(FileStatus.notJudged);

  /// How many violations of blocking rules there are.
  int get blocking => _violationsOf(Tier.blocking);

  /// How many violations of advisory rules there are.
  int get advisory => _violationsOf(Tier.advisory);

  /// The ways in which the judgement fails; empty when it passes.
  ///
  /// The gate decides them itself: it judges a change, or the project
  /// against a baseline, so not every blocking violation and not every file
  /// that does not compile fails it.
  List<FailureReason> get failedBecause =>
      gate?.failedBecause ??
      [
        if (violations.any(
          (violation) =>
              violation.tier == Tier.blocking &&
              !inBaseline.contains(violation.fingerprint),
        ))
          FailureReason.blockingViolation,
        if (filesNotJudged > 0) FailureReason.compileError,
        if (configuration.errors.isNotEmpty) FailureReason.configurationError,
      ];

  /// Whether the judgement passes. Outside the gate it fails on a blocking
  /// violation that the baseline does not hold, on a file that does not
  /// compile and on a configuration error.
  Verdict get verdict => failedBecause.isEmpty ? Verdict.pass : Verdict.fail;

  int _filesWith(FileStatus status) =>
      files.where((file) => file.status == status).length;

  int _violationsOf(Tier tier) =>
      violations.where((violation) => violation.tier == tier).length;
}
