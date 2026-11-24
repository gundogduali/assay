import 'package:assay_cli/src/result/checks_run.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';
import 'package:meta/meta.dart';

/// What a run of the asset checks says of itself, beside its results:
/// which checks it ran, what it read and how long it took. Only the result
/// of `assets` holds one.
@immutable
final class AssetReport implements ChecksRun {
  /// Creates the report of a run that found [assetsDeclared] assets, read
  /// [filesRead] Dart files in [passTook], and took [took] in all.
  AssetReport({
    required Iterable<CrossFileCheckOutcome> checks,
    required this.assetsDeclared,
    required this.filesRead,
    required this.passTook,
    required this.took,
    Iterable<String> whyNotChecked = const [],
  }) : checks = List.unmodifiable(checks),
       whyNotChecked = List.unmodifiable(whyNotChecked);

  @override
  final List<CrossFileCheckOutcome> checks;

  /// How many assets the package declares, each counted once with its
  /// variants.
  final int assetsDeclared;

  /// How many Dart files were read for what they name: none when no check
  /// that ran needed them.
  final int filesRead;

  /// How long the reading of the Dart files took.
  final Duration passTook;

  /// How long the inventory, the reading of the Dart files and the checks
  /// took together.
  @override
  final Duration took;

  @override
  final List<String> whyNotChecked;

  @override
  List<String> namesWith(CrossFileCheckStatus status) => [
    for (final check in checks)
      if (check.status == status) check.name,
  ];
}
