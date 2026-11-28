import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/cross_file_analysis.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/cross_file/duplicated_code.dart';
import 'package:assay_cli/src/cross_file/unnecessary_nullable.dart';
import 'package:assay_cli/src/cross_file/unused_code.dart';
import 'package:assay_cli/src/cross_file/unused_files.dart';
import 'package:assay_cli/src/cross_file/unused_l10n.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The cross-file checks that exist, in the order of the checks.
const List<CrossFileAnalysis> crossFileAnalyses = [
  UnusedCode(),
  UnusedFiles(),
  UnusedL10n(),
  UnnecessaryNullable(),
  DuplicatedCode(),
];

/// A run of the cross-file checks on the whole project: the one pass that
/// they share, then each check that is on over what the pass collected.
///
/// Every result is a violation with the source `cross_file`, the check's
/// name as its rule, the advisory tier and a fingerprint. No result is
/// placed in a file that `assay.exclude` or `analyzer.exclude` covers, or
/// that declares itself generated code, except a result of `unused_l10n`
/// in a generated localization class, nor in one that the check's own
/// `exclude` covers. Nor is a result kept whose defect a diagnostic of the
/// SDK reports itself at the same place, the one the result names by its
/// `reportedBySdk`, where the engine's `sdk`, the release whose standard
/// analysis runs beside it, reports that diagnostic under the
/// configuration: the place is left to the SDK, so that the gate, which
/// runs both, reports one violation there. The files
/// of the result are the files `check` judges, each judged, or not judged
/// with why not; the pass reads the files in excluded paths as well, and
/// they are not among them.
///
/// A check that throws ends nothing: it is reported as failed, with what
/// it threw, and the other checks run all the same. The run judges
/// nothing that fails: only a configuration error, under which nothing
/// runs, does.
final class CrossFileChecks {
  /// Creates the run of [analyses], which are the checks that exist unless
  /// given, through [engine], which names the configuration in the result.
  const CrossFileChecks(
    this.engine, {
    this.analyses = crossFileAnalyses,
    this.pass = const CrossFilePass(),
  });

  /// The name of the command the run is made for, as a result carries it.
  static const command = 'cross-file';

  /// The engine whose rules the configuration is read against.
  final Engine engine;

  /// The checks that can run.
  final List<CrossFileAnalysis> analyses;

  /// The pass the checks share.
  final CrossFilePass pass;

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
    final asked = [
      for (final analysis in analyses)
        if (only.isEmpty || only.contains(analysis.check.key)) analysis,
    ];
    final resultConfiguration = engine.configurationOf(project, configuration);
    if (resultConfiguration.errors.isNotEmpty) {
      return AssayResult.ofNoFile(
        command: command,
        scope: ResultScope.project,
        configuration: resultConfiguration,
        crossFile: CrossFileReport(
          checks: const [],
          filesRead: 0,
          took: watch.elapsed,
        ),
      );
    }
    final facts = await pass.read(
      project,
      configuration,
      forChecks: {
        for (final analysis in asked)
          if (configuration.crossFileCheck(analysis.check).enabled.value)
            analysis.check,
      },
    );
    final ran = _Ran(project, configuration, facts, engine.sdk);
    asked.forEach(ran.run);
    return ran.resultOf(resultConfiguration, watch);
  }
}

/// The checks of one run while they run: what each became, and what they
/// found where a result may be placed.
final class _Ran {
  _Ran(this._project, this._configuration, this._facts, this._sdk)
    : _exclusions = _project.exclusionsOf(_configuration),
      _isSource = _project.sourceUnder(_configuration);

  final Project _project;
  final Configuration _configuration;
  final ProjectFacts _facts;
  final SdkRelease? _sdk;
  final Exclusions _exclusions;
  final bool Function(String file) _isSource;

  final _outcomes = <CrossFileCheckOutcome>[];
  final _found = <(CrossFileCheck, CrossFileFinding)>[];

  /// The result of the run, made under [configuration], with the time
  /// [watch] has run when the result is made as the time of the run.
  AssayResult resultOf(ResultConfiguration configuration, Stopwatch watch) {
    final files = [
      for (final file in _facts.files)
        if (!file.isExcluded) file,
    ];
    final violations = _violations();
    return AssayResult(
      command: CrossFileChecks.command,
      scope: ResultScope.project,
      configuration: configuration,
      files: [
        for (final file in files)
          ResultFile(
            path: file.file,
            status: file.isJudged ? FileStatus.judged : FileStatus.notJudged,
          ),
      ],
      compileErrors: [for (final file in files) ...file.whyNotJudged],
      violations: violations,
      hiddenViolations: const [],
      suppressions: const [],
      crossFile: _report(watch),
    );
  }

  /// What the run says of itself, with the time [watch] has run as the
  /// time of the run.
  CrossFileReport _report(Stopwatch watch) => CrossFileReport(
    checks: _outcomes,
    filesRead: _facts.files.length,
    took: watch.elapsed,
    notChecked: [
      for (final file in _facts.files)
        if ((file.isExcluded && !file.isJudged) ||
            _facts.packages.isInPackageOfUnknownType(file.path))
          file.file,
      ..._facts.localizationSources.notChecked,
    ],
    whyNotChecked: [
      for (final package in _facts.packages.ofUnknownType)
        whyNotCheckedIn(
          _project.relativePath(
            _project.pathContext.join(package.root, 'pubspec.yaml'),
          ),
          package.whyTypeIsNotKnown ?? '',
        ),
    ],
    duplication: _outcomes.any(_isDuplicationFound) ? _facts.duplication : null,
  );

  /// Whether [outcome] is that of `duplicated_code`, which ran.
  static bool _isDuplicationFound(CrossFileCheckOutcome outcome) =>
      outcome.name == CrossFileCheck.duplicatedCode.key &&
      outcome.status == CrossFileCheckStatus.ran;

  /// Why no cross-file check judged a Dart file of the package whose
  /// pubspec is [pubspec], a path relative to the project root, which
  /// [why] says of the pubspec.
  static String whyNotCheckedIn(String pubspec, String why) =>
      '`$pubspec` $why, so it is not known whether its package is '
      'published: no cross-file check judges a Dart file of the package, '
      'and the baseline keeps their entries in them.';

  /// Runs [analysis] unless the configuration switches it off, and keeps
  /// what it found, or that it failed.
  void run(CrossFileAnalysis analysis) {
    final check = analysis.check;
    if (!_configuration.crossFileCheck(check).enabled.value) {
      _outcomes.add(CrossFileCheckOutcome(check.key, CrossFileCheckStatus.off));
      return;
    }
    final List<CrossFileFinding> findings;
    try {
      findings = analysis.findingsIn(_facts);
    } on Object catch (error) {
      final thrown = firstLineOf('$error');
      _outcomes.add(
        CrossFileCheckOutcome(
          check.key,
          CrossFileCheckStatus.failed,
          failure:
              'The check failed with '
              '`${thrown.isEmpty ? error.runtimeType : thrown}`. That is a '
              'defect of the check, not of the project.',
        ),
      );
      return;
    }
    _outcomes.add(CrossFileCheckOutcome(check.key, CrossFileCheckStatus.ran));
    _found.addAll([
      for (final finding in findings)
        if (_isPlaceOfAResult(check, finding) && !_isLeftToSdk(finding))
          (check, finding),
    ]);
  }

  /// Whether the SDK whose standard analysis runs beside the engine
  /// reports [finding] itself, by the diagnostic it names, under the
  /// configuration.
  bool _isLeftToSdk(CrossFileFinding finding) =>
      finding.reportedBySdk?.isReportedUnder(_configuration, sdk: _sdk) ??
      false;

  /// Whether [finding], a result of [check], may be placed where it is: in
  /// no path that the check's own `exclude` covers, and in a Dart file of
  /// the project in no excluded path, or one in an excluded path that the
  /// finding is placed in all the same, in a package of a known type; or
  /// in another file of the project, in no excluded path and in no
  /// directory that holds no source.
  bool _isPlaceOfAResult(CrossFileCheck check, CrossFileFinding finding) {
    final path = finding.path;
    if (_exclusions.excludesFileForCheck(check, path)) return false;
    if (_facts.byPath[path] case final file?) {
      return (!file.isExcluded || finding.evenWhereExcluded) &&
          !_facts.packages.isInPackageOfUnknownType(path);
    }
    return _project.contains(path) && _isSource(_project.relativePath(path));
  }

  /// What the checks found, as violations in the order of their files, by
  /// place and check in each.
  List<ResultViolation> _violations() {
    final ordered = [..._found]..sort(_inOrder);
    final fingerprints = fingerprintsOf([
      for (final (check, finding) in ordered)
        (
          rule: check.key,
          file: _project.relativePath(finding.path),
          line: _lineOf(finding),
        ),
    ]);
    return [
      for (final (index, (check, finding)) in ordered.indexed)
        ResultViolation(
          rule: check.key,
          source: ViolationSource.crossFile,
          tier: Tier.advisory,
          file: _project.relativePath(finding.path),
          range: finding.range,
          message: finding.message,
          howToFix: finding.howToFix,
          fingerprint: fingerprints[index],
          relatedPlaces: _relatedOf(finding),
        ),
    ];
  }

  /// The related places of the violation of [finding]: the first of the
  /// places it is about, in their order, as many as a violation holds.
  List<RelatedPlace> _relatedOf(CrossFileFinding finding) => [
    for (final place in finding.related.take(ResultViolation.mostRelatedPlaces))
      RelatedPlace(file: _project.relativePath(place.path), range: place.range),
  ];

  /// The text of the line [finding] starts on, as its fingerprint is made
  /// of: the empty text for a result of the whole file.
  String _lineOf(CrossFileFinding finding) {
    if (finding.ofTheWholeFile) return '';
    final (:content, :lines) = _texts[finding.path] ??= _textOf(finding.path);
    return lineAt(content, lines, finding.range.startLine);
  }

  /// The text of each file a result is placed in, with its lines, read
  /// once for all the results in it.
  final _texts = <String, ({String content, LineInfo lines})>{};

  ({String content, LineInfo lines}) _textOf(String path) {
    final content = _project.textOf(path);
    return (content: content, lines: LineInfo.fromContent(content));
  }

  int _inOrder(
    (CrossFileCheck, CrossFileFinding) a,
    (CrossFileCheck, CrossFileFinding) b,
  ) {
    final (checkOfA, foundA) = a;
    final (checkOfB, foundB) = b;
    final byFile = _project
        .relativePath(foundA.path)
        .compareTo(_project.relativePath(foundB.path));
    if (byFile != 0) return byFile;
    final byPlace = compareRanges(foundA.range, foundB.range);
    return byPlace != 0 ? byPlace : checkOfA.key.compareTo(checkOfB.key);
  }
}
