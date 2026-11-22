import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:meta/meta.dart';

/// What a call of the second engine ended in: a [SecondEngineResult], or a
/// [SecondEngineFailure] when the standard analysis command could not be
/// run or its report could not be read.
sealed class SecondEngineOutcome {
  SecondEngineOutcome({required this.duration});

  /// How long the call took, from its start to this outcome.
  final Duration duration;
}

/// What the standard analysis command reported, without what assay's own
/// engine judges.
@immutable
final class SecondEngineResult extends SecondEngineOutcome {
  /// Creates a result. Its lists are kept in the order given.
  SecondEngineResult({
    required Iterable<CompileError> compileErrors,
    required Iterable<ResultViolation> violations,
    required super.duration,
  }) : compileErrors = List.unmodifiable(compileErrors),
       violations = List.unmodifiable(violations);

  /// The diagnostics of error severity, in the order of their files and in
  /// source order in each.
  final List<CompileError> compileErrors;

  /// The diagnostics of warning severity, as blocking violations, and those
  /// of info severity, as advisory ones: each from the source
  /// [ViolationSource.sdk], under its code as the rule name. They are in the
  /// order of their files and in source order in each.
  ///
  /// The how-to-fix of a violation is the command's correction text, and
  /// empty where the command gave none.
  final List<ResultViolation> violations;
}

/// The standard analysis command could not be started, or what it wrote
/// could not be read: nothing is known about the files it was run on.
///
/// For a command this is "assay could not run". It is an exception so that
/// a command can throw it as it is.
@immutable
final class SecondEngineFailure extends SecondEngineOutcome
    implements Exception {
  /// Creates the failure that [reason] describes.
  SecondEngineFailure(this.reason, {required super.duration});

  /// What went wrong, in one line that names the standard analysis command.
  final String reason;

  @override
  String toString() => reason;
}
