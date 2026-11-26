import 'package:assay/assay.dart';
import 'package:assay_cli/src/engine/result_violations.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/result/result_file.dart';

/// A violation that a rule found in a file and that the violation of
/// another rule there took over, by the `takesOver` of that rule, with the
/// name of that rule.
typedef TakenOverViolation = ({Violation violation, String takenOverBy});

/// The pass of the rules that a configuration switches on, each with its
/// rule parameters, over one file of a project at a time, as the engine
/// judges the file: a rule whose own `exclude` covers the file does not
/// judge it, and a rule that leaves its places to a diagnostic of the SDK
/// that the standard analysis reports there reports none but those of a
/// form the diagnostic leaves out.
final class RulePass {
  /// Creates the pass of [rulesOn], each rule with its rule parameters, in
  /// a project whose excluded paths are [exclusions]. The rules named in
  /// [leftToSdk] leave their places to the diagnostic of the SDK that each
  /// names, which the standard analysis reports in the project.
  RulePass(
    List<({Rule rule, RuleParameters parameters})> rulesOn,
    Exclusions exclusions, {
    Set<String> leftToSdk = const {},
  }) : _rulesOn = rulesOn,
       _exclusions = exclusions,
       _leftToSdk = leftToSdk;

  final List<({Rule rule, RuleParameters parameters})> _rulesOn;
  final Exclusions _exclusions;
  final Set<String> _leftToSdk;

  /// Whether the `exclude` of the rule named [rule] covers the file at the
  /// absolute path [path], so that the rule does not judge it.
  bool excludesFileFor(String rule, String path) =>
      _exclusions.excludesFileFor(rule, path);

  /// What the rules that are on find in [unit], the file at the absolute
  /// path [path] that a result names [file]: the violations, in no order,
  /// and apart from them why the file is not judged, for each rule that
  /// threw while it judged the file, or whose fix threw while it said
  /// whether it is available for a violation; with each violation, whether
  /// a fix is available for it. A violation that a violation of another
  /// rule among them takes over is not among them, by the `takesOver` of
  /// that rule, and neither is one that its rule leaves to the SDK, by its
  /// `reportedBySdk`, once the rules have taken over what they take over.
  /// The violations taken over are apart, in `takenOver`, each with the
  /// rule that took it over: what the metric report marks as taken over.
  /// Whatever a rule throws is caught, an error like a stack
  /// that overflowed as well, and the other rules still judge the file, so
  /// that each rule that fails on it is named. What they found is not
  /// reported then: the file was not judged.
  ({
    List<FoundViolation> found,
    List<TakenOverViolation> takenOver,
    List<CompileError> failed,
  })
  foundIn(ResolvedUnit unit, String path, String file) {
    final found = <FoundViolation>[];
    final failed = <CompileError>[];
    for (final (:rule, :parameters) in _rulesOn) {
      if (_exclusions.excludesFileFor(rule.name, path)) continue;
      try {
        for (final violation in rule.violationsIn(unit, parameters)) {
          final site = FixSite.at(
            unit,
            violation.range,
            parameters: parameters,
          );
          final fixAvailable = rule.fix?.isAvailableAt(site) ?? false;
          found.add((
            rule: rule,
            violation: violation,
            fixAvailable: fixAvailable,
          ));
        }
      } on Object catch (error) {
        failed.add(_failedOn(file, rule: rule, error: error));
      }
    }
    final (:kept, :takenOver) = _takenOverIn(found);
    return (
      found: _withoutLeftToSdk(kept),
      takenOver: takenOver,
      failed: failed,
    );
  }

  /// Why the file that a result names [file] is not judged, where [rule]
  /// threw [error] while it judged the file.
  static CompileError _failedOn(
    String file, {
    required Rule rule,
    required Object error,
  }) {
    final thrown = firstLineOf('$error');
    return CompileError.notJudged(
      file: file,
      code: CompileError.ruleFailed,
      message:
          'assay could not judge this file: the rule `${rule.name}` '
          'failed while it judged the file, with '
          '`${thrown.isEmpty ? error.runtimeType : thrown}` That is a '
          'defect of the rule, not of the file.',
    );
  }

  /// [found] without each violation that its rule leaves to the SDK.
  List<FoundViolation> _withoutLeftToSdk(List<FoundViolation> found) {
    if (_leftToSdk.isEmpty) return found;
    return [
      for (final one in found)
        if (!_leftToSdk.contains(one.rule.name) ||
            one.violation.isOutsideSdkDiagnostic)
          one,
    ];
  }
}

/// [found], the violations of the rules that judge one file, parted into
/// those that no other one of them takes over, `kept`, and those that one
/// does, each with the rule of the first violation that takes it over.
({List<FoundViolation> kept, List<TakenOverViolation> takenOver}) _takenOverIn(
  List<FoundViolation> found,
) {
  final taking = [
    for (final one in found)
      if (one.rule.takesOver.isNotEmpty) one,
  ];
  if (taking.isEmpty) return (kept: found, takenOver: const []);
  final kept = <FoundViolation>[];
  final takenOver = <TakenOverViolation>[];
  for (final one in found) {
    final taker = taking
        .where(
          (taker) =>
              taker.rule.takesOverViolation(taker.violation, one.violation),
        )
        .firstOrNull;
    if (taker == null) {
      kept.add(one);
    } else {
      takenOver.add((violation: one.violation, takenOverBy: taker.rule.name));
    }
  }
  return (kept: kept, takenOver: takenOver);
}
