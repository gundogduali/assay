import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:meta/meta.dart';

/// Writes the source edits that remove the violation at [site] into
/// [builder], the analyzer's edit builder for the file of the violation.
///
/// It writes nothing where it finds that it cannot remove the violation
/// safely; the violation then stays as it is.
typedef FixWriter = void Function(FixSite site, DartFileEditBuilder builder);

/// Whether a fix can remove the violation at [site] at all.
///
/// Where it cannot, the fix is not offered for that violation: the editor
/// offers nothing there, `assay fix` leaves the violation alone, and a
/// result says of the violation that no fix is available.
typedef FixAvailability = bool Function(FixSite site);

/// The fix of a rule: a mechanical source edit that removes one violation of
/// the rule.
///
/// A fix is defined once, next to its rule, and the rule returns it from
/// [Rule.fix]. Both hosts take it from there: the editor offers it at the
/// violation, and `assay fix` applies it across a project. Nothing else
/// registers it.
///
/// A fix stays within the file of its violation, and never removes
/// behaviour: a false positive of its rule must not cost code that runs.
/// A fix that cannot remove some violations of its rule mechanically says
/// so with [isAvailableAt].
@immutable
final class RuleFix {
  /// Creates the fix that [write] writes, offered under [description], for
  /// each violation of its rule where [isAvailableAt] says yes: for every
  /// one unless it is given.
  const RuleFix({
    required this.description,
    required this.write,
    this.isAvailableAt = _everywhere,
  });

  /// What the fix does, as one short line in the imperative, such as
  /// "Delete the commented-out code": the text an editor offers it under.
  final String description;

  /// Writes the edits of the fix for one violation.
  final FixWriter write;

  /// Whether the fix is available for one violation. It is asked before
  /// [write] is: [write] is never asked for the edits of a violation for
  /// which the fix is not available.
  final FixAvailability isAvailableAt;

  static bool _everywhere(FixSite _) => true;
}

/// The place one fix is written for: one violation of the fix's rule in a
/// resolved compilation unit, with the rule parameters the rule found it
/// under.
@immutable
final class FixSite {
  /// Creates the place of the violation that covers [length] characters of
  /// [unit] from [offset] on, which its rule found under [parameters].
  const FixSite({
    required this.unit,
    required this.offset,
    required this.length,
    required this.parameters,
  });

  /// The place of the violation at [range] in [unit], which its rule found
  /// under [parameters].
  factory FixSite.at(
    ResolvedUnit unit,
    ViolationRange range, {
    required RuleParameters parameters,
  }) {
    int offsetOf(int line, int column) =>
        unit.lineInfo.getOffsetOfLine(line - 1) + column - 1;
    final offset = offsetOf(range.startLine, range.startColumn);
    return FixSite(
      unit: unit,
      offset: offset,
      length: offsetOf(range.endLine, range.endColumn) - offset,
      parameters: parameters,
    );
  }

  /// The resolved compilation unit the violation is in.
  final ResolvedUnit unit;

  /// The rule parameters under which the rule found the violation: a fix
  /// that depends on them reads them here, as the rule does.
  final RuleParameters parameters;

  /// Where the violation starts in the text of [unit].
  final int offset;

  /// How many characters the violation covers.
  final int length;

  /// Where the violation ends in the text of [unit]: the offset directly
  /// after its last character.
  int get end => offset + length;
}
