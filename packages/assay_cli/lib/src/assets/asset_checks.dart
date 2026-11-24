import 'package:assay/assay.dart';
import 'package:assay_cli/src/assets/asset_analysis.dart';
import 'package:assay_cli/src/assets/asset_inventory.dart';
import 'package:assay_cli/src/assets/declared_asset.dart';
import 'package:assay_cli/src/assets/missing_asset_variants.dart';
import 'package:assay_cli/src/assets/oversized_assets.dart';
import 'package:assay_cli/src/assets/unused_assets.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/asset_report.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The asset checks that exist, in the order of the checks.
const List<AssetAnalysis> assetAnalyses = [
  UnusedAssets(),
  OversizedAssets(),
  MissingAssetVariants(),
];

/// A run of the asset checks on the package at the project root: the
/// asset inventory, read once, then each check that is on.
///
/// Every result is a violation with the source `assets`, the check's name
/// as its rule, the advisory tier, and a fingerprint of the check's name,
/// the asset's path and the empty text. The asset checks report and never
/// judge: no result enters the gate or the baseline, and none fails the
/// run. No result is placed in a path that `assay.exclude` or
/// `analyzer.exclude` covers, nor in one that the check's own `exclude`
/// covers. The files of the result are the declared assets, each by the
/// file its results are placed at.
///
/// A check that throws ends nothing: it is reported as failed, with what
/// it threw, and the other checks run all the same. Only a configuration
/// error, under which nothing runs, fails the run.
final class AssetChecks {
  /// Creates the run of [analyses], which are the checks that exist unless
  /// given, through [engine], which names the configuration in the result.
  const AssetChecks(this.engine, {this.analyses = assetAnalyses});

  /// The name of the command the run is made for, as a result carries it.
  static const command = 'assets';

  /// The engine whose rules the configuration is read against.
  final Engine engine;

  /// The checks that can run.
  final List<AssetAnalysis> analyses;

  /// The names of the checks that can run, in their order.
  List<String> get names => [
    for (final analysis in analyses) analysis.check.key,
  ];

  /// Runs the checks named [only] on [project] under [configuration], or
  /// every check when [only] is empty. A check that the configuration
  /// switches off does not run, named or not.
  ///
  /// When [configuration] is in error nothing runs: the result names the
  /// configuration errors, holds no file and fails.
  Future<AssayResult> run(
    Project project,
    Configuration configuration, {
    Set<String> only = const {},
  }) async {
    final watch = Stopwatch()..start();
    final resultConfiguration = engine.configurationOf(project, configuration);
    if (resultConfiguration.errors.isNotEmpty) {
      return AssayResult.ofNoFile(
        command: command,
        scope: ResultScope.project,
        configuration: resultConfiguration,
        assets: AssetReport(
          checks: const [],
          assetsDeclared: 0,
          filesRead: 0,
          passTook: Duration.zero,
          took: watch.elapsed,
        ),
      );
    }
    final ran = _Ran(project, configuration, AssetInventory.read(project));
    for (final analysis in analyses) {
      if (only.isEmpty || only.contains(analysis.check.key)) {
        await ran.run(analysis);
      }
    }
    return ran.resultOf(resultConfiguration, watch);
  }
}

/// The checks of one run while they run: what each became, and what they
/// found where a result may be placed.
final class _Ran {
  _Ran(this._project, this._configuration, AssetInventory inventory)
    : _facts = AssetFacts(_project, inventory),
      _exclusions = _project.exclusionsOf(_configuration);

  final Project _project;
  final Configuration _configuration;
  final AssetFacts _facts;
  final Exclusions _exclusions;

  final _outcomes = <CrossFileCheckOutcome>[];
  final _found = <(AssetCheck, AssetFinding)>[];

  static const _start = ViolationRange(
    startLine: 1,
    startColumn: 1,
    endLine: 1,
    endColumn: 1,
  );

  /// The result of the run, made under [configuration], with the time
  /// [watch] has run when the result is made as the time of the run.
  AssayResult resultOf(ResultConfiguration configuration, Stopwatch watch) {
    final assets = _facts.inventory.assets;
    final placesOfResults = {for (final (_, finding) in _found) finding.path};
    final files = [
      for (final asset in assets)
        for (final path in _filesOf(asset, placesOfResults))
          if (!_exclusions.excludesFile(_absolute(path)))
            ResultFile(path: path, status: FileStatus.judged),
    ];
    final violations = _violations();
    return AssayResult(
      command: AssetChecks.command,
      scope: ResultScope.project,
      configuration: configuration,
      files: files,
      compileErrors: const [],
      violations: violations,
      hiddenViolations: const [],
      suppressions: const [],
      assets: AssetReport(
        checks: _outcomes,
        assetsDeclared: assets.length,
        filesRead: _facts.filesRead,
        passTook: _facts.readingTook,
        took: watch.elapsed,
        whyNotChecked: [?_whyUnusedAssetsNotChecked()],
      ),
    );
  }

  /// Why `unused_assets` judged no asset where it ran in a package whose
  /// type is not known: whether the package can be published decides
  /// whether it reports anything.
  String? _whyUnusedAssetsNotChecked() {
    final why = _facts.inventory.whyTypeIsNotKnown;
    final ran = _outcomes.any(
      (outcome) =>
          outcome.name == AssetCheck.unusedAssets.key &&
          outcome.status == CrossFileCheckStatus.ran,
    );
    if (why == null || !ran) return null;
    return whyUnusedAssetsNotChecked(why);
  }

  /// Why `unused_assets` judged no asset, where [why] says what is wrong
  /// with the pubspec.
  static String whyUnusedAssetsNotChecked(String why) =>
      '`pubspec.yaml` $why, so it is not known whether the package is '
      'published: `unused_assets` judges no asset.';

  /// The files of [asset] that the result lists: the one its results on
  /// the asset as a whole are placed at, then each other file of it that a
  /// result is placed at, such as a variant that is too large, by
  /// [placesOfResults], the files that results are placed at.
  static List<String> _filesOf(
    DeclaredAsset asset,
    Set<String> placesOfResults,
  ) {
    final place = asset.place;
    return [
      place,
      for (final path in asset.paths)
        if (path != place && placesOfResults.contains(path)) path,
    ];
  }

  /// Runs [analysis] unless the configuration switches it off, and keeps
  /// what it found, or that it failed.
  Future<void> run(AssetAnalysis analysis) async {
    final check = analysis.check;
    final configured = _configuration.assetCheck(check);
    if (!configured.enabled.value) {
      _outcomes.add(CrossFileCheckOutcome(check.key, CrossFileCheckStatus.off));
      return;
    }
    final List<AssetFinding> findings;
    try {
      findings = await analysis.findingsIn(_facts, configured.parameters);
    } on Object catch (error) {
      _outcomes.add(_failed(check, error));
      return;
    }
    _outcomes.add(CrossFileCheckOutcome(check.key, CrossFileCheckStatus.ran));
    _found.addAll([
      for (final finding in findings)
        if (_isPlaceOfAResult(check, _absolute(finding.path))) (check, finding),
    ]);
  }

  static CrossFileCheckOutcome _failed(AssetCheck check, Object error) {
    final thrown = firstLineOf('$error');
    return CrossFileCheckOutcome(
      check.key,
      CrossFileCheckStatus.failed,
      failure:
          'The check failed with '
          '`${thrown.isEmpty ? error.runtimeType : thrown}`. That is a '
          'defect of the check, not of the project.',
    );
  }

  /// Whether a result of [check] may be placed at the file at the absolute
  /// [path]: in no excluded path, and in none that the check's own
  /// `exclude` covers.
  bool _isPlaceOfAResult(AssetCheck check, String path) =>
      !_exclusions.excludesFile(path) &&
      !_exclusions.excludesFileForAssetCheck(check, path);

  String _absolute(String path) => _project.absolutePath(path);

  /// What the checks found, as violations in the order of their files, by
  /// check in each.
  List<ResultViolation> _violations() {
    final ordered = [..._found]
      ..sort((a, b) {
        final byFile = a.$2.path.compareTo(b.$2.path);
        return byFile != 0 ? byFile : a.$1.index.compareTo(b.$1.index);
      });
    final fingerprints = fingerprintsOf([
      for (final (check, finding) in ordered)
        (rule: check.key, file: finding.path, line: ''),
    ]);
    return [
      for (final (index, (check, finding)) in ordered.indexed)
        ResultViolation(
          rule: check.key,
          source: ViolationSource.assets,
          tier: Tier.advisory,
          file: finding.path,
          range: _start,
          message: finding.message,
          howToFix: finding.howToFix,
          fingerprint: fingerprints[index],
        ),
    ];
  }
}
