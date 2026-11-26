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
/// the project moved since their latest point.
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
        'Compare the run with the latest point of the snapshots in this file '
        'or directory, which --snapshot wrote, by a path absolute or relative '
        'to the project root: the Markdown summary says how the project '
        'moved since. Where it holds no snapshot, the summary says so.',
  );

  /// The option as [arguments] give it, or `null` where they do not.
  static CompareWithOption? of(ArgResults? arguments) =>
      switch (arguments?.option(name)) {
        final target? => CompareWithOption(target),
        null => null,
      };

  /// Where the snapshots are, as the option was given.
  final String target;

  /// Reads the snapshots at [target] for a run in [project], and gives
  /// their latest point, as a trend makes its points; or that none was
  /// found, a path that names nothing and a directory or a file that holds
  /// no snapshot, which [note] is told and which is no error.
  ///
  /// Calls [usage] where what is there cannot be read or is refused, as
  /// `trend` refuses it, and where the snapshots are of another package
  /// than [project].
  ComparedSnapshots read(
    Project project, {
    required void Function(String note) note,
    required Never Function(String message) usage,
  }) {
    final SnapshotsRead read;
    try {
      read = SnapshotsRead.of([target], workingDirectory: project.root);
    } on TrendReadingException catch (exception) {
      if (!exception.foundNone) usage(exception.message);
      note('No earlier snapshot was found at `$target`.');
      return ComparedSnapshots._(target, null);
    }
    final then = read.trend.points.last;
    final package = MetricCollection.packageOf(project);
    final theirs = then.latest.place.package;
    if (theirs != package) {
      usage(
        'The snapshots at `$target` are of ${_packageText(theirs)}, and the '
        'project is ${_packageText(package)}: compare with snapshots of the '
        'project. A package whose pubspec changed its name is another '
        'package.',
      );
    }
    return ComparedSnapshots._(target, then);
  }

  static String _packageText(String? package) => switch (package) {
    final name? => 'the package `$name`',
    null => 'a package whose pubspec states no name',
  };
}

/// The snapshots that a run of the gate is compared with, as
/// `--compare-with` read them before the run.
@immutable
final class ComparedSnapshots {
  const ComparedSnapshots._(this.target, this.then);

  /// Where the snapshots are, as the option was given.
  final String target;

  /// Their latest point, or `null` where none was found.
  final TrendPoint? then;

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
        ),
        null => NoEarlierSnapshot(target),
      }),
    );
  }
}
