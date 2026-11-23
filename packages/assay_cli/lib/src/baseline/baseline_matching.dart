import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:meta/meta.dart';

/// What one run found and what it judged, as far as the baseline is
/// concerned: the fingerprints of its violations, and which entries of a
/// baseline it can speak for.
@immutable
final class BaselineRun {
  /// Creates the record of a run.
  ///
  /// [violations] are the fingerprints of the violations the run reports;
  /// one that a suppression hides is not among them. [judgedFiles] are the
  /// files rules were applied to, and [goneFiles] the files a baseline
  /// names that are in the project no longer; both by their paths relative
  /// to the project root, with forward slashes. [judgesRule] says whether an
  /// engine of the run is responsible for the rule of that name, whether or
  /// not the rule is switched on.
  ///
  /// [checkedEverywhere] names the cross-file checks that ran on the whole
  /// project in the run, which speaks for their entries in every file but
  /// those of [notChecked]: the files the pass could not judge.
  BaselineRun({
    required Iterable<Fingerprint> violations,
    required Iterable<String> judgedFiles,
    required this.judgesRule,
    Iterable<String> goneFiles = const [],
    Iterable<String> checkedEverywhere = const [],
    Iterable<String> notChecked = const [],
  }) : violations = Set.unmodifiable(violations),
       judgedFiles = Set.unmodifiable(judgedFiles),
       goneFiles = Set.unmodifiable(goneFiles),
       checkedEverywhere = Set.unmodifiable(checkedEverywhere),
       notChecked = Set.unmodifiable(notChecked);

  /// The fingerprints of the violations the run reports.
  final Set<Fingerprint> violations;

  /// The files the run judged. A file that does not compile is not among
  /// them, nor is a file outside the paths the run was given.
  final Set<String> judgedFiles;

  /// The files that are gone.
  final Set<String> goneFiles;

  /// Whether an engine of the run is responsible for the rule named so.
  final bool Function(String rule) judgesRule;

  /// The cross-file checks that ran on the whole project.
  final Set<String> checkedEverywhere;

  /// The files in which the checks of [checkedEverywhere] did not judge,
  /// because the pass they share could not judge them.
  final Set<String> notChecked;

  /// Whether the run says that the violation of [entry] is gone when it
  /// reports none with that fingerprint: it judged the file of the entry
  /// with the engine responsible for its rule, the cross-file check of the
  /// entry ran on the whole project and judged its file, or the file is
  /// gone.
  bool speaksFor(BaselineEntry entry) =>
      goneFiles.contains(entry.file) ||
      (judgedFiles.contains(entry.file) && judgesRule(entry.rule)) ||
      (checkedEverywhere.contains(entry.rule) &&
          !notChecked.contains(entry.file));
}

/// What the baseline says of a run, and the run of the baseline.
@immutable
final class BaselineMatch {
  BaselineMatch._({
    required Iterable<Fingerprint> known,
    required Iterable<Fingerprint> newViolations,
    required Iterable<BaselineEntry> matched,
    required Iterable<BaselineEntry> noLongerMatching,
    required Iterable<BaselineEntry> notJudged,
  }) : known = Set.unmodifiable(known),
       newViolations = Set.unmodifiable(newViolations),
       matched = List.unmodifiable(matched),
       noLongerMatching = List.unmodifiable(noLongerMatching),
       notJudged = List.unmodifiable(notJudged);

  /// The fingerprints of the violations of the run that the baseline holds:
  /// the `known` ones.
  final Set<Fingerprint> known;

  /// The fingerprints of the violations of the run that the baseline does
  /// not hold: the `new` ones.
  final Set<Fingerprint> newViolations;

  /// The entries a violation of the run matches.
  final List<BaselineEntry> matched;

  /// The entries that no longer match: the run speaks for them and reports
  /// no violation with their fingerprint. They are the ones the baseline
  /// shrinks by.
  final List<BaselineEntry> noLongerMatching;

  /// The entries the run cannot speak for, which are left alone: those
  /// whose rule belongs to an engine the run did not run, and those whose
  /// file it did not judge.
  final List<BaselineEntry> notJudged;
}

/// Matches the violations of [run] with the entries of [baseline], by
/// fingerprint. It is pure: it reads no file and changes nothing.
///
/// A violation is `known` when an entry has its fingerprint, all four parts
/// of it, and `new` otherwise. An entry that no violation matches no longer
/// matches when [run] speaks for it, and is left alone when it does not.
///
/// The ordinals of the violations on identical lines can shift from one run
/// to the next: those of an SDK lint count only what the standard analysis
/// command reports, so they move up when a suppression hides one of them.
/// Matching does not follow such a shift, and need not: never more
/// violations on such lines are known than the baseline has entries for
/// them, and an entry that no violation matches goes, so that the baseline
/// never knows more of them than the last run that judged them found.
BaselineMatch matchBaseline(Baseline baseline, BaselineRun run) {
  final held = baseline.fingerprints;
  bool isMatched(BaselineEntry entry) =>
      run.violations.contains(entry.fingerprint);
  final unmatched = baseline.entries.where((entry) => !isMatched(entry));
  return BaselineMatch._(
    known: run.violations.where(held.contains),
    newViolations: run.violations.where(
      (violation) => !held.contains(violation),
    ),
    matched: baseline.entries.where(isMatched),
    noLongerMatching: unmatched.where(run.speaksFor),
    notJudged: unmatched.where((entry) => !run.speaksFor(entry)),
  );
}
