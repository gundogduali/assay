import 'dart:io';

import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/baseline/baseline_file.dart';
import 'package:assay_cli/src/baseline/baseline_matching.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/gate/gate_input.dart';
import 'package:assay_cli/src/result/result_baseline.dart';

/// What the baseline of a project was before, and the name of the commit it
/// was read at, or `null` where it was read at none.
typedef BaselineBefore = ({BeforeState before, String? commit});

/// What one run of the gate made of the baseline of the project.
final class ConsultedBaseline {
  ConsultedBaseline._({
    required this.left,
    required this.removed,
    required this.known,
    required this.grown,
    required this.comparedWith,
    required this.beforeIsKnown,
    required this.failure,
  });

  /// Consults the baseline that [file] holds for the run of the gate that
  /// [run] describes. [baseline] is what the file held when the run began.
  ///
  /// The entries that no longer match are removed from the file: the run
  /// speaks for the entry of a file it judged, and a file that is in the
  /// project no longer is gone. They are removed from the baseline as the
  /// file holds it at that moment, which is read again for it: what was
  /// added to the file while the run judged stays, and is consulted like
  /// the rest. When the file cannot be written, nothing was removed, and
  /// the run says why.
  ///
  /// [grownSince] is what the baseline was before, and the commit it was
  /// read at where it was read at one. What the baseline holds now and did
  /// not hold then is how it grew. Where [grownSince] is `null`, and where
  /// it holds no baseline that can be read, it is not known how the
  /// baseline grew, and no entry counts as added.
  factory ConsultedBaseline.of(
    BaselineFile file,
    Baseline baseline,
    BaselineRun run, {
    required BaselineBefore? grownSince,
  }) {
    final (:held, :left, :known, :failure) = _shrunk(file, baseline, run);
    final before = switch (grownSince?.before) {
      NoBeforeState() => Baseline.empty,
      BeforeText(:final text) => _baselineIn(text),
      _ => null,
    };
    final was = before?.fingerprints;
    return ConsultedBaseline._(
      left: left,
      removed: held.size - left.size,
      known: known,
      grown: [
        if (was != null)
          for (final entry in left.entries)
            if (!was.contains(entry.fingerprint)) entry,
      ],
      comparedWith: before == null ? null : grownSince?.commit,
      beforeIsKnown: before != null,
      failure: failure,
    );
  }

  /// Removes from [file] the entries that no longer match for [run]: the
  /// baseline shrinks by itself as the gate runs. [baseline] is what the
  /// file held when the run began, and what is taken where the file is
  /// there no longer.
  ///
  /// Gives the baseline the entries were removed from, what is left of it,
  /// the violations of the run that it knows, and what to tell the person
  /// when the file could not be written: all of it is then left.
  static ({
    Baseline held,
    Baseline left,
    Set<Fingerprint> known,
    String? failure,
  })
  _shrunk(BaselineFile file, Baseline baseline, BaselineRun run) {
    var held = baseline;
    var match = matchBaseline(baseline, run);
    String? failure;
    Baseline? left;
    try {
      left = file.update((now) {
        if (now == null) return null;
        held = now;
        match = matchBaseline(now, run);
        final shrunk = now.without(match.noLongerMatching);
        return shrunk.size == now.size ? null : shrunk;
      });
    } on FileSystemException catch (exception) {
      failure = baselineNotWritten(exception);
    } on BaselineException catch (exception) {
      failure =
          'assay could not write the baseline to `${Baseline.fileName}`: '
          '${exception.message}';
    }
    return (
      held: held,
      left: failure == null ? left ?? held : held,
      known: match.known,
      failure: failure,
    );
  }

  /// The baseline that [text] holds, the text of a baseline file as it was
  /// before, or `null` when it holds none that can be read.
  static Baseline? _baselineIn(String text) {
    try {
      return Baseline.parse(text);
    } on BaselineException {
      return null;
    }
  }

  /// The baseline as its file holds it after the run.
  final Baseline left;

  /// How many entries the run removed because they no longer match.
  final int removed;

  /// The fingerprints of the violations of the run that the baseline
  /// holds.
  final Set<Fingerprint> known;

  /// The entries the baseline holds now and did not hold before.
  final List<BaselineEntry> grown;

  /// The commit the baseline before was read at, or `null` where it was
  /// read at none.
  final String? comparedWith;

  /// Whether it is known what the baseline held before, so that [grown]
  /// says how it grew.
  final bool beforeIsKnown;

  /// What to tell the person when the baseline file could not be written,
  /// or `null` when it was written, or needed no writing.
  final String? failure;

  /// What the baseline says about the judgement, for the decision of the
  /// gate: with the growth records that [grown] belongs to.
  GateBaseline get forTheDecision {
    final stamps = {for (final entry in grown) entry.addedIn};
    return GateBaseline(
      known: known,
      growth: [
        for (final entry in grown)
          BaselineGrowthEntry(
            fingerprint: entry.fingerprint,
            addedIn: entry.addedIn,
          ),
      ],
      growthRecords: left.growth.where((record) => stamps.contains(record.seq)),
    );
  }

  /// The state of the baseline after the run, for the result.
  ResultBaseline get state => ResultBaseline(
    file: Baseline.fileName,
    size: left.size,
    removedNow: removed,
    growth: left.growth,
    known: known,
    sincePreviousCommit: switch (comparedWith) {
      final commit? => BaselineGrowthSince(commit: commit, added: grown.length),
      null => null,
    },
  );
}
