import 'package:assay/assay.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/session/cross_file_mark.dart';

/// What a message of the gate is composed from: what the gate judged and
/// what it decided.
final class GateMessageParts {
  /// Creates the parts of one message.
  GateMessageParts({
    required this.scope,
    required this.failedBecause,
    required this.configurationErrors,
    required this.files,
    required this.compileErrors,
    required this.violations,
    required this.inBaseline,
    required this.baselineGrowth,
    required this.growthRecords,
    required this.newSuppressions,
    required this.configurationChanges,
    required this.reportPath,
    this.packagesNotFetched = false,
    CrossFileMark? standing,
  }) : standing = standing ?? CrossFileMark.empty;

  /// What the gate judged: the changed files or the project.
  final ResultScope scope;

  /// The ways in which the gate fails; empty when it passes.
  final List<FailureReason> failedBecause;

  /// Every configuration error.
  final List<ResultConfigurationError> configurationErrors;

  /// Whether the configuration is in error because the packages of the
  /// project are not fetched, so that what to do next is to fetch them.
  final bool packagesNotFetched;

  /// The files of the result, each with its status and whether it is a
  /// changed file.
  final List<ResultFile> files;

  /// The compile errors of the files that are not judged.
  final List<CompileError> compileErrors;

  /// The violations of the result, the results of the cross-file checks
  /// among them.
  final List<ResultViolation> violations;

  /// The fingerprints of the violations that the baseline knows.
  final Set<Fingerprint> inBaseline;

  /// The results of the cross-file checks that stood when the session was
  /// first observed, which the message at turn end does not say.
  final CrossFileMark standing;

  /// The entries the change added to the baseline.
  final List<BaselineGrowthEntry> baselineGrowth;

  /// The growth records that [baselineGrowth] belongs to.
  final List<BaselineGrowthRecord> growthRecords;

  /// The suppressions the change added.
  final List<NewSuppression> newSuppressions;

  /// The changes the change made to the configuration.
  final List<ConfigurationChange> configurationChanges;

  /// The path of the full report, relative to the project root.
  final String reportPath;
}

/// What a message says of its parts: the violations by their tier without
/// those the baseline takes out of it, the compile errors that fail the
/// gate and those that are only reported, each in the order it is said in.
final class MessageSelection {
  /// Creates the selection of what a message says of [parts].
  MessageSelection(this.parts);

  /// The parts the message is composed from.
  final GateMessageParts parts;

  /// Whether the message is one of the judgement at turn end.
  bool get atTurnEnd => parts.scope == ResultScope.changed;

  /// Whether [file] does not compile and fails the gate by it: any such
  /// file in the project judgement, a changed file at turn end.
  bool failsWhenNotCompiling(ResultFile file) =>
      file.status == FileStatus.notJudged && (!atTurnEnd || file.changed);

  late final Set<String> _failingFiles = {
    for (final file in parts.files.where(failsWhenNotCompiling)) file.path,
  };

  /// The compile errors that fail the gate.
  Iterable<CompileError> get failingCompileErrors =>
      parts.compileErrors.where((error) => _failingFiles.contains(error.file));

  /// The compile errors that are only reported: those in files the change
  /// did not touch.
  Iterable<CompileError> get reportedCompileErrors =>
      parts.compileErrors.where((error) => !_failingFiles.contains(error.file));

  /// Whether the baseline takes [violation] out of the message: it never
  /// does for a violation of a rule in a changed file.
  bool _isKnown(ResultViolation violation) =>
      parts.inBaseline.contains(violation.fingerprint) &&
      (!atTurnEnd || violation.source == ViolationSource.crossFile);

  Iterable<ResultViolation> get _ofRules => parts.violations.where(
    (violation) =>
        violation.source != ViolationSource.crossFile && !_isKnown(violation),
  );

  /// The blocking violations of the rules that the message says.
  late final List<ResultViolation> blocking = _ofRules
      .where((violation) => violation.tier == Tier.blocking)
      .toList();

  /// The advisory violations of the rules that the message says.
  late final List<ResultViolation> advisory = _ofRules
      .where((violation) => violation.tier == Tier.advisory)
      .toList();

  /// The results of the cross-file checks that the message says: at turn
  /// end only those that did not stand when the session was first
  /// observed.
  late final List<ResultViolation> crossFile = parts.violations
      .where(
        (violation) =>
            violation.source == ViolationSource.crossFile &&
            !_isKnown(violation) &&
            !(atTurnEnd && parts.standing.contains(violation.fingerprint)),
      )
      .toList();

  /// How many whole-project results there are: the results of the
  /// cross-file checks and the compile errors that are only reported.
  int get wholeProjectCount => crossFile.length + reportedCompileErrors.length;

  /// The new suppressions, in the order of their files and in source
  /// order in each.
  List<NewSuppression> sortedSuppressions() =>
      parts.newSuppressions.toList()..sort((a, b) {
        final byFile = a.file.compareTo(b.file);
        if (byFile != 0) return byFile;
        final byLine = a.suppression.line.compareTo(b.suppression.line);
        return byLine != 0
            ? byLine
            : a.suppression.column.compareTo(b.suppression.column);
      });

  /// [violations] in the order of their files, and in source order in
  /// each.
  static List<ResultViolation> sortedViolations(
    Iterable<ResultViolation> violations,
  ) => violations.toList()
    ..sort((a, b) {
      final byFile = a.file.compareTo(b.file);
      if (byFile != 0) return byFile;
      final byPlace = _compareRanges(a.range, b.range);
      return byPlace != 0 ? byPlace : a.rule.compareTo(b.rule);
    });

  /// [errors] in the order of their files, and in source order in each.
  static List<CompileError> sortedErrors(Iterable<CompileError> errors) =>
      errors.toList()..sort((a, b) {
        final byFile = a.file.compareTo(b.file);
        if (byFile != 0) return byFile;
        final byPlace = _compareRanges(a.range, b.range);
        return byPlace != 0 ? byPlace : a.code.compareTo(b.code);
      });

  static int _compareRanges(ViolationRange a, ViolationRange b) {
    final byLine = a.startLine.compareTo(b.startLine);
    return byLine != 0 ? byLine : a.startColumn.compareTo(b.startColumn);
  }
}
