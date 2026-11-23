import 'package:assay/assay.dart';
import 'package:assay_cli/src/assets/asset_inventory.dart';
import 'package:assay_cli/src/assets/asset_references.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:meta/meta.dart';

/// One result of an asset check, as the check finds it, before it becomes
/// a violation of the result. An asset has no line: the result is of the
/// file as a whole.
@immutable
final class AssetFinding {
  /// Creates the result at the file at [path].
  const AssetFinding({
    required this.path,
    required this.message,
    required this.howToFix,
  });

  /// The path of the file the result is placed at, relative to the package
  /// root, with forward slashes.
  final String path;

  /// What is wrong.
  final String message;

  /// One line that says how to fix it.
  final String howToFix;
}

/// What the asset checks of one run read: the asset inventory, read once,
/// and what the project's source names, read once and only when a check
/// asks for it.
final class AssetFacts {
  /// Creates the facts of [_project], whose inventory is [inventory].
  AssetFacts(this._project, this.inventory);

  final Project _project;

  /// The assets the package declares.
  final AssetInventory inventory;

  Future<AssetReferences>? _references;

  final Stopwatch _reading = Stopwatch();

  /// What the project's source names; read when first asked for.
  Future<AssetReferences> references() => _references ??= _read();

  /// How many Dart files were read for [references]: none when no check
  /// asked for them, and none when the reading failed, which the check
  /// that asked for them reports as failed.
  int get filesRead => _filesRead;
  int _filesRead = 0;

  /// How long the reading of the Dart files took.
  Duration get readingTook => _reading.elapsed;

  Future<AssetReferences> _read() async {
    _reading.start();
    try {
      final references = await AssetReferences.read(_project, inventory);
      _filesRead = references.filesRead;
      return references;
    } finally {
      _reading.stop();
    }
  }
}

/// The implementation of one asset check: what it finds in the facts that
/// a run of the asset checks read.
///
/// Every result is advisory and reports only. A result placed in an
/// excluded path, or in a path that the check's own `exclude` covers, is
/// left out by the run of the checks and not by the check.
abstract interface class AssetAnalysis {
  /// The check, by which the configuration names it and switches it.
  AssetCheck get check;

  /// The results of the check in [facts], under the values of its keys in
  /// effect, [parameters], in any order.
  Future<List<AssetFinding>> findingsIn(
    AssetFacts facts,
    RuleParameters parameters,
  );
}
