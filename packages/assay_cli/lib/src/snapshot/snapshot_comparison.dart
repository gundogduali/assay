/// What `gate --compare-with` makes of a run: how the project moved since
/// the snapshot it names, for the Markdown summary alone.
library;

import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/snapshot/snapshot_of_result.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:assay_cli/src/trend/snapshots_passed_by.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_events.dart';
import 'package:assay_cli/src/trend/trend_series.dart';
import 'package:meta/meta.dart';

/// What a run of the gate that `--compare-with` names snapshots for says
/// of them: how the project moved since their latest point, or that none
/// was found.
///
/// It is shown in the Markdown summary alone: the JSON result, the other
/// reports and what the agent plugin reads do not carry it.
@immutable
sealed class GateComparison {
  /// Creates what a run says of the snapshots it was compared with.
  const GateComparison();
}

/// No earlier snapshot was found where `--compare-with` named: a path that
/// names nothing, or a directory or a file that holds no snapshot of the
/// project's package that this version reads, as a store of snapshots that
/// holds none yet does. The summary notes it, with what was passed by; it
/// is never an error, since what a store holds must not fail a pull
/// request.
final class NoEarlierSnapshot extends GateComparison {
  /// Creates the note that no snapshot was found at [path]; [why] says why
  /// the path itself cannot be read, where that is so, and [passedBy] what
  /// the reading passed by.
  NoEarlierSnapshot(this.path, {this.why, SnapshotsPassedBy? passedBy})
    : passedBy = passedBy ?? SnapshotsPassedBy();

  /// The path `--compare-with` named, as it was given.
  final String path;

  /// Why the path itself cannot be read, a sentence, or `null` where it
  /// names nothing or could be read.
  final String? why;

  /// What the reading passed by.
  final SnapshotsPassedBy passedBy;

  /// The note, with every path and name written as [code] writes it and
  /// the sentence of [why] as [sentence] writes it: that no earlier
  /// snapshot was found at [path], and why the path cannot be read or what
  /// was passed by.
  String text({
    required String Function(String text) code,
    String Function(String text)? sentence,
  }) {
    final phrases = passedBy.phrases(code: code);
    return [
      'No earlier snapshot was found at ${code(path)}.',
      if (why case final why?) sentence?.call(why) ?? why,
      if (phrases.isNotEmpty)
        'It passed by ${SnapshotsPassedBy.joined(phrases)}.',
    ].join(' ');
  }
}

/// One measure that both the point compared with and the run hold.
@immutable
final class ComparedMeasure {
  /// Creates the measure [series], of [then] at the point compared with
  /// and of [now] in the run.
  const ComparedMeasure(this.series, {required this.then, required this.now});

  /// The series of the trend the measure is.
  final TrendSeries series;

  /// Its value at the point compared with.
  final TrendValue then;

  /// Its value in the run.
  final TrendValue now;

  /// How it moved, as the trend writes it: `+2`, `-0.2 points` or `no
  /// change`.
  String get change => series.change(then, now) ?? '';
}

/// How the project moved from [then], a point of the snapshots that
/// `--compare-with` named, to the run of the gate.
@immutable
final class SnapshotComparison extends GateComparison {
  SnapshotComparison._(
    this.then, {
    required Iterable<ComparedMeasure> measures,
    required Iterable<TrendEvent> events,
    required this.notOfTheBase,
  }) : measures = List.unmodifiable(measures),
       events = List.unmodifiable(events);

  /// The comparison of [result], the result of a run of the gate at
  /// [place], with [then].
  ///
  /// The run is taken as its snapshot would record it, and on a change as
  /// the parts of it that are of the whole project: the configuration, the
  /// baseline, and the line coverage and the duplicated code overall. A
  /// measure is compared where both hold it, in the order of the series of
  /// a trend, and the events are those a trend of the two finds. The
  /// verdict of the gate is no measure; on a change, where it is the
  /// verdict of the changed files, it is no event either. [notOfTheBase]
  /// says that the run judged a change since a commit of which the
  /// snapshots hold no point, so that [then] is their latest point.
  factory SnapshotComparison.of(
    TrendPoint then,
    AssayResult result,
    SnapshotPlace place, {
    bool notOfTheBase = false,
  }) {
    final now = Trend.of([snapshotOf(result, place)]).points.single;
    final ofAChange = result.scope == ResultScope.changed;
    return SnapshotComparison._(
      then,
      measures: [
        for (final series in TrendSeries.all)
          if (series.form != SeriesForm.verdict)
            if ((series.valueAt(then), series.valueAt(now)) case (
              final before?,
              final after?,
            ))
              ComparedMeasure(series, then: before, now: after),
      ],
      events: [
        for (final event in eventsOf([then, now]))
          if (!(ofAChange && event is GateChanged)) event,
      ],
      notOfTheBase: notOfTheBase,
    );
  }

  /// The point compared with: that of the commit a change is judged since,
  /// where the snapshots hold one, else their latest point.
  final TrendPoint then;

  /// Whether [then] is the latest point because the snapshots hold none of
  /// the commit the change is judged since.
  final bool notOfTheBase;

  /// The measures both hold, in the order of the series of a trend.
  final List<ComparedMeasure> measures;

  /// What changed between the point and the run, in the order of the
  /// kinds of events.
  final List<TrendEvent> events;
}
