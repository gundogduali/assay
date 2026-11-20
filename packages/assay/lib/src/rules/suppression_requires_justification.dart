import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/suppression/suppression.dart';
import 'package:assay/src/suppression/suppression_scanner.dart';

/// Reports each suppression that has no justification.
///
/// The rule judges every suppression comment of a file, for one location or
/// for the whole file, whatever it names: a rule of assay, an SDK lint, a
/// rule of another plugin or a whole class of diagnostics. It takes the
/// suppressions and whether each is justified from the suppression scanner,
/// so a suppression is justified here exactly when assay's engine records it
/// as justified. It does not judge what the justification says.
///
/// No suppression silences this rule in assay's engine: the engine ignores a
/// suppression that names it. In the analyzer host the analyzer applies
/// suppressions itself, so there a suppression that names this rule does
/// silence it.
///
/// Each violation covers the suppression comment.
final class SuppressionRequiresJustification extends Rule {
  /// Creates the rule.
  const SuppressionRequiresJustification();

  /// The name of the rule, for the one place outside the rule that has to
  /// know it: the list of the rules that no suppression silences in assay's
  /// engine.
  static const ruleName = 'suppression_requires_justification';

  @override
  String get name => ruleName;

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This suppression has no justification: the line directly above it '
      'is not a plain comment that says why it is needed.';

  @override
  String get howToFix =>
      'Fix what the suppression hides and delete it, or write the reason in '
      "a '//' comment on the line directly above the suppression (above the "
      'code line, when the suppression ends one); each suppression needs its '
      'own.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      [
        for (final suppression in suppressionsOf(unit))
          if (!suppression.isJustified) _violationAt(unit, suppression),
      ];

  /// A violation that covers the comment of [suppression], which runs to the
  /// end of its line.
  Violation _violationAt(ResolvedUnit unit, Suppression suppression) {
    final content = unit.content;
    final start =
        unit.lineInfo.getOffsetOfLine(suppression.line - 1) +
        suppression.column -
        1;
    var end = start;
    while (end < content.length && !_lineEnds.contains(content[end])) {
      end++;
    }
    return Violation(
      rule: name,
      file: unit.path,
      range: ViolationRange(
        startLine: suppression.line,
        startColumn: suppression.column,
        endLine: suppression.line,
        endColumn: suppression.column + end - start,
      ),
      message: message,
      howToFix: howToFix,
    );
  }

  static const _lineEnds = {'\n', '\r'};
}
