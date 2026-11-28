import 'package:args/args.dart';
import 'package:assay_cli/src/metrics/metric_collection.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/snapshot/snapshot_comparison.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_reading.dart';
import 'package:meta/meta.dart';

/// The option `--compare-with <file or directory>` of `gate`: the snapshots
/// that the run is compared with, for the Markdown summary, which says how
/// the project moved since one of their points: that of the commit a change
/// is judged since, where they hold one, else their latest.
///
/// They are read before either engine runs, so that snapshots that cannot
/// be read end the run before anything is judged, and before a snapshot of
/// the same run is written, so that a run is never compared with itself.
/// No other report shows the comparison.
@immutable
final class CompareWithOption {
  /// The option asking for the run to be compared with the snapshots at
  /// [target], a path absolute or relative to the project root, as it was
  /// given.
  const CompareWithOption(this.target);

  /// The name of the option.
  static const name = 'compare-with';

  /// Gives a command the option.
  static void addTo(ArgParser parser) => parser.addOption(
    name,
    valueHelp: 'file or directory',
    help:
        'Compare the run with a point of the snapshots in this file or '
        'directory, which --snapshot wrote, by a path absolute or relative '
        'to the project root: the point of the commit given with --base '
        'where they hold one, else their latest. The Markdown summary says '
        'how the project moved since. Where it holds no snapshot, the '
        'summary says so.',
  );

  /// The option as [arguments] give it, or `null` where they do not.
  static CompareWithOption? of(ArgResults? arguments) =>
      switch (arguments?.option(name)) {
        final target? => CompareWithOption(target),
        null => null,
      };

  /// Where the snapshots are, as the option was given.
  final String target;

  /// Reads the snapshots at [target] for a run in [project], and gives a
  /// point of those of the project's package, as a trend makes its points:
  /// that of [base], the commit a change is judged since, where they hold
  /// one, else their latest point; or that none was found, which [note] is
  /// told and which is no error. Compared with its base, a change that
  /// left the target branch before the branch moved on is not given what
  /// the branch did since as its own.
  ///
  /// The snapshots are kept by CI from one run to the next and never
  /// change the verdict or the exit code of the gate: the records of
  /// another package, as of a package renamed, those of a newer version,
  /// and what this version cannot read are passed by, and a path that
  /// names nothing or holds no snapshot of the package is the note that no
  /// earlier snapshot was found, with what was passed by and why. Calls
  /// [usage] where the option is given no path.
  ComparedSnapshots read(
    Project project, {
    required String? base,
    required void Function(String note) note,
    required Never Function(String message) usage,
  }) {
    if (target.isEmpty) {
      usage(
        '`--$name` takes the snapshots to compare with: a file or a '
        'directory that `--snapshot` wrote to.',
      );
    }
    final SnapshotsRead read;
    try {
      read = SnapshotsRead.of(
        [target],
        workingDirectory: project.root,
      ).ofPackage(MetricCollection.packageOf(project));
    } on TrendReadingException catch (exception) {
      final none = NoEarlierSnapshot(
        target,
        why: exception.foundNone ? null : exception.message,
      );
      note(none.text(code: (text) => '`$text`'));
      return ComparedSnapshots._(target, none: none);
    }
    if (read.snapshots.isEmpty) {
      final none = NoEarlierSnapshot(target, passedBy: read.passedBy);
      note(none.text(code: (text) => '`$text`'));
      return ComparedSnapshots._(target, none: none);
    }
    final points = read.trend.points;
    final atBase = [
      for (final point in points)
        if (base != null && point.commit?.id == base) point,
    ].lastOrNull;
    return ComparedSnapshots._(
      target,
      then: atBase ?? points.last,
      notOfTheBase: base != null && atBase == null,
    );
  }
}

/// The snapshots that a run of the gate is compared with, as
/// `--compare-with` read them before the run.
@immutable
final class ComparedSnapshots {
  const ComparedSnapshots._(
    this.target, {
    this.then,
    this.notOfTheBase = false,
    NoEarlierSnapshot? none,
  }) : _none = none;

  /// Where the snapshots are, as the option was given.
  final String target;

  /// The point compared with: that of the base of the change, or the
  /// latest; `null` where none was found.
  final TrendPoint? then;

  /// Whether the run judged a change since a commit of which the snapshots
  /// hold no point, so that [then] is their latest point instead.
  final bool notOfTheBase;

  /// That none was found, and what was passed by, or `null` where one was.
  final NoEarlierSnapshot? _none;

  /// [result], of a run of the gate in [project] at [now], with what it
  /// says of these snapshots: how the project moved since [then], or that
  /// no snapshot was found.
  AssayResult comparedIn(
    AssayResult result, {
    required Project project,
    required DateTime now,
  }) {
    final gate = result.gate;
    if (gate == null) return result;
    return result.withGate(
      gate.withComparison(switch (then) {
        final point? => SnapshotComparison.of(
          point,
          result,
          SnapshotPlace.of(project, now: now),
          notOfTheBase: notOfTheBase,
        ),
        null => _none ?? NoEarlierSnapshot(target),
      }),
    );
  }
}
