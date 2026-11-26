import 'package:assay/assay.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// A violation that a rule found in a file, with the rule, and whether a
/// fix is available for it.
typedef FoundViolation = ({Rule rule, Violation violation, bool fixAvailable});

/// The violations of [found] as a result carries them: each with the tier
/// and the security class of its rule, with [file], with its fingerprint,
/// and with whether a fix is available for it.
///
/// [found] holds every violation in the resolved compilation unit [unit],
/// in source order: the ordinal of a fingerprint counts among them all.
List<ResultViolation> resultViolationsOf(
  List<FoundViolation> found,
  ResolvedUnit unit,
  String file,
) {
  final fingerprints = fingerprintsOf([
    for (final (rule: _, :violation, fixAvailable: _) in found)
      (
        rule: violation.rule,
        file: file,
        line: violation.isOfWholeFile
            ? ''
            : lineAt(unit.content, unit.lineInfo, violation.range.startLine),
      ),
  ]);
  return [
    for (final (index, (:rule, :violation, :fixAvailable)) in found.indexed)
      ResultViolation(
        rule: violation.rule,
        source: ViolationSource.assay,
        tier: rule.tier,
        file: file,
        range: violation.range,
        message: violation.message,
        howToFix: violation.howToFix,
        fingerprint: fingerprints[index],
        fixAvailable: fixAvailable,
        security: rule.security,
      ),
  ];
}
