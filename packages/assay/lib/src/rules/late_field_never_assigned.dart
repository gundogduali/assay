import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/unassigned_late_variables.dart';

/// Reports a private `late` field, static or not, or a private `late`
/// top-level variable, that has no initializer, that nothing in its
/// library assigns, and that is read: the first read throws a
/// `LateInitializationError`.
///
/// Only a private one is judged, since only for one of those can every
/// writer be seen: they are all in its library. Every file of the library
/// is searched, its parts and generated parts as well, and a write of any
/// declaration of the same name counts: an assignment, an increment, a
/// field formal parameter or a field initializer of a constructor; a part
/// that cannot be read may assign it. One that is not read is left to
/// `avoid_late`, which says that nothing assigns it. One that is read
/// `avoid_late` reports as well, and this rule takes that violation over,
/// so that the place carries one violation, the blocking one, where this
/// rule judges the file. An abstract or an external variable is not
/// reported, nor a field of a class that declares a `noSuchMethod`. A
/// local `late` variable read before it is assigned is the analyzer's
/// error.
///
/// A violation covers the name of the variable.
final class LateFieldNeverAssigned extends Rule {
  /// Creates the rule.
  const LateFieldNeverAssigned();

  @override
  String get name => 'late_field_never_assigned';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      "Nothing in this library assigns this 'late' variable and it has no "
      'initializer, so its first read throws.';

  @override
  String get howToFix =>
      'Assign it where its value comes from, give it an initializer, or '
      'remove it and the code that reads it.';

  @override
  Set<String> get takesOver => const {'avoid_late'};

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = [
      for (final MapEntry(key: name, value: isRead)
          in unassignedLateVariablesOf(unit).entries)
        if (isRead) name,
    ]..sort((a, b) => a.offset.compareTo(b.offset));
    return [for (final name in names) violationAt(unit, name)];
  }
}
