import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:meta/meta.dart';

/// One growth record of the baseline: the trace that one run of the command
/// that adds entries leaves in the baseline file.
@immutable
final class BaselineGrowthRecord {
  /// Creates a growth record.
  const BaselineGrowthRecord({
    required this.seq,
    required this.at,
    required this.added,
  });

  /// The sequence number of the record in the baseline file.
  final int seq;

  /// When the entries were added.
  final DateTime at;

  /// How many entries the run added.
  final int added;
}

/// One entry of the baseline that is there now and was not there before:
/// before the change under judgement on a change, and in the project
/// judgement at the commit before the one that is checked out.
@immutable
final class BaselineGrowthEntry {
  /// Creates the record of the added entry of the violation with
  /// [fingerprint].
  const BaselineGrowthEntry({required this.fingerprint, required this.addedIn});

  /// The fingerprint of the violation the entry stands for: what the entry
  /// is told by from every other.
  final Fingerprint fingerprint;

  /// The sequence number of the growth record the entry is stamped with, or
  /// `null` for an entry without a stamp, as one written by hand can be.
  final int? addedIn;

  /// The name of the rule of the violation the entry stands for.
  String get rule => fingerprint.rule;

  /// The file of that violation, relative to the project root, with forward
  /// slashes.
  String get file => fingerprint.file;
}

/// How the baseline grew since the commit before the one that is checked
/// out: what the project judgement of the gate says of the growth of the
/// baseline in a repository.
@immutable
final class BaselineGrowthSince {
  /// Creates the record of [added] entries added since [commit].
  const BaselineGrowthSince({required this.commit, required this.added});

  /// The name of the commit the baseline is compared with: the first parent
  /// of the commit that is checked out.
  final String commit;

  /// How many entries the baseline holds now that it did not hold at
  /// [commit].
  final int added;
}

/// What the baseline says of a result: the state of the baseline file after
/// the run, and which violations of the result it holds.
@immutable
final class ResultBaseline {
  /// Creates the baseline's part of a result. Its growth records are kept
  /// in the order given.
  ResultBaseline({
    required this.file,
    required this.size,
    required this.removedNow,
    required Iterable<BaselineGrowthRecord> growth,
    required Iterable<Fingerprint> known,
    this.sincePreviousCommit,
  }) : growth = List.unmodifiable(growth),
       known = Set.unmodifiable(known);

  /// The baseline file, relative to the project root, with forward slashes.
  final String file;

  /// How many entries the baseline holds after the run.
  final int size;

  /// How many entries the run removed because they no longer match.
  final int removedNow;

  /// The growth records of the baseline file.
  final List<BaselineGrowthRecord> growth;

  /// The fingerprints the baseline holds among those of the violations of
  /// the result: the `known` violations. Every other violation is `new`.
  final Set<Fingerprint> known;

  /// How the baseline grew since the commit before the one that is checked
  /// out. Only the project judgement of the gate says it, and only where
  /// there is such a commit to read the baseline file at: `null` everywhere
  /// else, where [growth] is what is known of how the baseline grew.
  final BaselineGrowthSince? sincePreviousCommit;
}
