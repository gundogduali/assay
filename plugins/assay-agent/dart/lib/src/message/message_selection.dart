import 'package:assay_agent/src/result/gate_result.dart';
import 'package:assay_agent/src/result/result_items.dart';
import 'package:assay_agent/src/result/result_kinds.dart';

/// What a message says of a result: the violations by their tier without
/// those the baseline takes out of it, the compile errors that fail the
/// gate and those that are only reported, each in the order it is said in.
final class MessageSelection {
  /// Creates the selection of what a message says of [result].
  MessageSelection(this.result);

  /// The result the message is composed from.
  final GateResult result;

  /// Whether the message is one of the judgement at turn end.
  bool get atTurnEnd => result.scope == ResultScope.changed;

  /// Whether [file] does not compile and fails the gate by it: any such
  /// file in the project judgement, a changed file at turn end.
  bool failsWhenNotCompiling(ResultFile file) =>
      file.status == FileStatus.notJudged && (!atTurnEnd || file.changed);

  late final Set<String> _failingFiles = {
    for (final file in result.files.where(failsWhenNotCompiling)) file.path,
  };

  /// The compile errors that fail the gate.
  Iterable<CompileError> get failingCompileErrors =>
      result.compileErrors.where((error) => _failingFiles.contains(error.file));

  /// The compile errors that are only reported: those in files the change
  /// did not touch.
  Iterable<CompileError> get reportedCompileErrors => result.compileErrors
      .where((error) => !_failingFiles.contains(error.file));

  /// Whether the baseline takes [violation] out of the message: it never
  /// does for a violation of a rule in a changed file.
  bool _isKnown(ResultViolation violation) =>
      violation.inBaseline && (!atTurnEnd || violation.source.isWholeProject);

  Iterable<ResultViolation> get _ofRules => result.violations.where(
    (violation) => !violation.source.isWholeProject && !_isKnown(violation),
  );

  /// The blocking violations of the rules that the message says.
  late final List<ResultViolation> blocking = _ofRules
      .where((violation) => violation.tier == Tier.blocking)
      .toList();

  /// The advisory violations of the rules that the message says.
  late final List<ResultViolation> advisory = _ofRules
      .where((violation) => violation.tier == Tier.advisory)
      .toList();

  /// The results of the cross-file and the project-file checks that the
  /// message says: at turn end only those that did not stand in the mark
  /// the change is judged since.
  late final List<ResultViolation> wholeProject = result.violations
      .where(
        (violation) =>
            violation.source.isWholeProject &&
            !_isKnown(violation) &&
            !(atTurnEnd && (violation.inMark ?? false)),
      )
      .toList();

  /// How many whole-project results there are: the results of the
  /// cross-file and the project-file checks and the compile errors that
  /// are only reported.
  int get wholeProjectCount =>
      wholeProject.length + reportedCompileErrors.length;

  /// The new suppressions, in the order of their files and in source
  /// order in each.
  List<NewSuppression> sortedSuppressions() =>
      result.newSuppressions.toList()..sort((a, b) {
        final byFile = a.file.compareTo(b.file);
        if (byFile != 0) return byFile;
        final byLine = a.line.compareTo(b.line);
        return byLine != 0 ? byLine : a.column.compareTo(b.column);
      });

  /// The new coverage-ignore comments, in the order of their files and in
  /// source order in each.
  List<NewCoverageIgnore> sortedCoverageIgnores() =>
      result.newCoverageIgnores.toList()..sort((a, b) {
        final byFile = a.file.compareTo(b.file);
        if (byFile != 0) return byFile;
        final byLine = a.line.compareTo(b.line);
        return byLine != 0 ? byLine : a.column.compareTo(b.column);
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

  static int _compareRanges(ResultRange a, ResultRange b) {
    final byLine = a.startLine.compareTo(b.startLine);
    return byLine != 0 ? byLine : a.startColumn.compareTo(b.startColumn);
  }
}
