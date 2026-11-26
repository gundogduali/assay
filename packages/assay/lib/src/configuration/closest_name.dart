import 'package:assay/src/configuration/asset_check.dart';
import 'package:assay/src/configuration/cross_file_check.dart';
import 'package:assay/src/configuration/project_file_check.dart';
import 'package:assay/src/rule_registry.dart';

/// What is said of [name], which none of [rules] has: with the rule it is
/// closest to when it reads like a slip of the pen for one.
String noRuleNamed(String name, RuleRegistry rules) {
  final closest = _closestTo(name, [for (final rule in rules.rules) rule.name]);
  return closest == null
      ? 'assay has no rule named `$name`.'
      : 'assay has no rule named `$name`. Did you mean `$closest`?';
}

/// What is said of [name], which none of the cross-file checks has: with
/// the check it is closest to when it reads like a slip of the pen for one,
/// and else with the names of the checks.
String noCrossFileCheckNamed(String name) {
  final names = [for (final check in CrossFileCheck.values) check.key];
  final closest = _closestTo(name, names);
  final [...others, last] = names;
  return closest == null
      ? 'assay has no cross-file check named `$name`. Its checks are '
            "${others.join(', ')} and $last."
      : 'assay has no cross-file check named `$name`. Did you mean '
            '`$closest`?';
}

/// What is said of [name], which none of the asset checks has: with the
/// check it is closest to when it reads like a slip of the pen for one, and
/// else with the names of the checks.
String noAssetCheckNamed(String name) {
  final names = [for (final check in AssetCheck.values) check.key];
  final closest = _closestTo(name, names);
  final [...others, last] = names;
  return closest == null
      ? 'assay has no asset check named `$name`. Its checks are '
            "${others.join(', ')} and $last."
      : 'assay has no asset check named `$name`. Did you mean `$closest`?';
}

/// What is said of [name], which none of the project-file checks has:
/// with the check it is closest to when it reads like a slip of the pen for
/// one, and else with the names of the checks.
String noProjectFileCheckNamed(String name) {
  final names = [for (final check in ProjectFileCheck.values) check.key];
  final closest = _closestTo(name, names);
  if (closest != null) {
    return 'assay has no project-file check named `$name`. Did you mean '
        '`$closest`?';
  }
  final last = names.removeLast();
  return 'assay has no project-file check named `$name`. Its checks are '
      "${names.join(', ')} and $last.";
}

/// What is said of [name], which none of [keys], the keys of the key
/// [under], is: with the key it is closest to when it reads like a slip of
/// the pen for one, and else with the keys.
String noKeyNamed(
  String name, {
  required String under,
  required List<String> keys,
}) {
  final head = 'The `$under` key has no key `$name`.';
  final closest = _closestTo(name, keys);
  if (closest != null) return '$head Did you mean `$closest`?';
  final quoted = [for (final key in keys) '`$key`'];
  if (quoted case [final only]) return '$head Its only key is $only.';
  final [...others, last] = quoted;
  return '$head Its keys are ${others.join(', ')} and $last.';
}

/// The one of [candidates] that [name] is closest to, when it is close enough
/// to be a misspelling of it: at most a quarter of the candidate's letters
/// differ, and never fewer than two are allowed. `null` when none is.
String? _closestTo(String name, Iterable<String> candidates) {
  const lettersForOneDifference = 4;
  const alwaysAllowed = 2;
  String? closest;
  var closestDistance = 0;
  for (final candidate in candidates) {
    final byLength = candidate.length ~/ lettersForOneDifference;
    final allowed = byLength < alwaysAllowed ? alwaysAllowed : byLength;
    final distance = _editDistance(name, candidate);
    if (distance > allowed) continue;
    if (closest == null || distance < closestDistance) {
      closest = candidate;
      closestDistance = distance;
    }
  }
  return closest;
}

/// The number of single-letter insertions, deletions and replacements that
/// turn [a] into [b].
int _editDistance(String a, String b) {
  var previous = [for (var i = 0; i <= b.length; i++) i];
  for (var i = 1; i <= a.length; i++) {
    final current = [i];
    for (var j = 1; j <= b.length; j++) {
      final replaced =
          previous[j - 1] +
          (a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1);
      final inserted = current[j - 1] + 1;
      final deleted = previous[j] + 1;
      current.add(
        [replaced, inserted, deleted].reduce((x, y) => x < y ? x : y),
      );
    }
    previous = current;
  }
  return previous.last;
}
