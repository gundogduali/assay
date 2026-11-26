import 'dart:io';

import 'package:args/args.dart';
import 'package:assay_cli/src/commands/environment.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_file.dart';
import 'package:assay_cli/src/snapshot/snapshot_of_result.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// The option `--snapshot <file or directory>` of `gate` and `metrics`:
/// where the snapshot of the run is written, once the reports are.
///
/// A snapshot is of the whole project, so the option does not go with a
/// judgement of the changed files or a metric report of some paths. It is
/// written only where the option asks for it, and never read.
@immutable
final class SnapshotOption {
  /// The option asking for the snapshot to be written to [target], a path
  /// absolute or relative to the project root, as it was given.
  const SnapshotOption(this.target);

  /// The name of the option.
  static const name = 'snapshot';

  /// Gives a command the option.
  static void addTo(ArgParser parser) => parser.addOption(
    name,
    valueHelp: 'file or directory',
    help:
        'Write a snapshot of the run on the whole project, one line of JSON '
        'of the record ${Snapshot.schema}, to this file, or to a file of its '
        'own in this directory: one there is, or a path that ends with /. By '
        'a path absolute or relative to the project root.',
  );

  /// The option as [arguments] give it, or `null` where they do not.
  static SnapshotOption? of(ArgResults? arguments) =>
      switch (arguments?.option(name)) {
        final target? => SnapshotOption(target),
        null => null,
      };

  /// Where the snapshot is to be written, as the option was given.
  final String target;

  /// Writes the snapshot of [result], the result of a run in [project],
  /// with the moment of the run and the git of [environment], and returns
  /// what to tell the person where it could not be written, or `null`
  /// where it was. What the target held before is then as it was.
  String? write(
    AssayResult result,
    Project project,
    CommandEnvironment environment,
  ) {
    final snapshot = snapshotOf(
      result,
      SnapshotPlace.of(project, now: environment.now(), git: environment.git),
    );
    final absolute = project.absolutePath(target);
    final isDirectory = target.endsWith('/') || target.endsWith(p.separator);
    try {
      SnapshotFile.at(
        isDirectory ? '$absolute${p.separator}' : absolute,
        snapshot,
      ).write(snapshot);
      return null;
    } on FileSystemException catch (exception) {
      return 'assay could not write the snapshot to `$target`: '
          '${fileErrorText(exception)}.';
    }
  }
}
