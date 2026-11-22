import 'package:assay/src/metrics/file_length.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/limits.dart';

/// Reports a file that has more lines than the limit.
///
/// The length of a file is the number of its lines, every line counted: a
/// blank line and a comment like any other.
///
/// The limit is the rule parameter [max]. The rule gives it no number, a
/// preset does; with no limit the rule reports nothing. A file whose length
/// equals the limit is no violation.
///
/// A file has at most one violation, and it is of the file as a whole: no
/// line of the file is what is wrong. It is shown at the start of the file.
final class MaxFileLength extends Rule {
  /// Creates the rule.
  const MaxFileLength();

  /// The rule parameter that is the limit: the largest number of lines a
  /// file may have.
  static const max = LimitRuleParameter(
    name: 'max',
    description:
        'The largest number of lines a file may have. The rule gives no '
        'number itself: a preset does.',
  );

  @override
  String get name => 'max_file_length';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'This file has more lines than the limit allows.';

  @override
  String get howToFix =>
      'Move a class or a group of functions that belong together into a '
      'file of their own.';

  @override
  RuleParameterSchema get parameterSchema => const RuleParameterSchema([max]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final limit = parameters.valueOf(max);
    final most = limit.max;
    if (most == null) return const [];
    final lines = fileLengthOf(unit.content);
    if (!limit.isPassedBy(lines)) return const [];
    return [
      Violation(
        rule: name,
        file: unit.path,
        range: _startOfFile,
        message:
            'This file has ${counted(lines, 'line', 'lines')}, which is '
            'over the limit of $most.',
        howToFix: howToFix,
        isOfWholeFile: true,
      ),
    ];
  }

  /// Where a violation of the file as a whole is shown.
  static const _startOfFile = ViolationRange(
    startLine: 1,
    startColumn: 1,
    endLine: 1,
    endColumn: 1,
  );
}
