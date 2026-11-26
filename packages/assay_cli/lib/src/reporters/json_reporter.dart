import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/printable.dart';
import 'package:assay_cli/src/reporters/json_gate.dart';
import 'package:assay_cli/src/reporters/json_metrics.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/asset_report.dart';
import 'package:assay_cli/src/result/checks_run.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/project_file_report.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/version.dart';

/// The JSON reporter: a result in assay's own result schema, for a tool to
/// read.
///
/// It writes the result unchanged, as indented JSON, with every character
/// that a terminal would act on as an escape of the format: whatever reads
/// the text as JSON reads the same result. The schema is described
/// in `lib/schema/assay_result_3.schema.json`, and a test checks what this
/// reporter writes against that description. A field may be added within a
/// schema version; removing one, or changing what one means, takes a new
/// version.
final class JsonReporter implements Reporter {
  /// Creates the reporter.
  const JsonReporter();

  /// The name and the version of the result schema the reporter writes.
  static const schema = 'assay.result/3';

  /// The name the reporter gives the tool.
  static const toolName = 'assay';

  static const _encoder = JsonEncoder.withIndent('  ');

  @override
  String report(AssayResult result) =>
      '${jsonWithEscapes(_encoder.convert(_result(result)))}\n';

  static Map<String, Object?> _result(AssayResult result) => {
    'schema': schema,
    'tool': {'name': toolName, 'version': assayVersion},
    'command': result.command,
    'scope': result.scope.key,
    'verdict': switch (result.verdict) {
      Verdict.pass => 'pass',
      Verdict.fail => 'fail',
    },
    'failedBecause': [for (final reason in result.failedBecause) reason.key],
    'config': _configuration(result.configuration),
    'summary': _summary(result),
    'files': [for (final file in result.files) _file(file, result)],
    'compileErrors': _compileErrors(result),
    'violations': [
      for (final violation in result.violations) _violation(violation, result),
    ],
    'suppressions': [
      for (final recorded in result.suppressions)
        _suppression(recorded, result),
    ],
    'configurationChanges': _configurationChanges(result),
    ..._ofSomeResults(result),
  };

  /// The fields that only some results have: the baseline where one was
  /// consulted, what only the gate knows, the metrics of the metric report
  /// and what the run of the cross-file checks, of the asset checks or of
  /// the project-file checks says of itself.
  static Map<String, Object?> _ofSomeResults(AssayResult result) => {
    if (result.baseline case final baseline?) 'baseline': _baseline(baseline),
    if (result.gate case final gate?) ...gateFieldsOf(gate),
    if (result.metrics case final metrics?) 'metrics': metricsJson(metrics),
    if (result.crossFile case final report?)
      'crossFileChecks': _crossFile(report),
    if (result.assets case final report?) 'assetChecks': _assets(report),
    if (result.projectFiles case final report?)
      'projectFileChecks': _projectFiles(report),
  };

  /// What the run of the cross-file checks says of itself.
  static Map<String, Object?> _crossFile(CrossFileReport report) => {
    'checks': _checksOf(report),
    'filesRead': report.filesRead,
    'milliseconds': report.took.inMilliseconds,
  };

  /// What the run of the asset checks says of itself.
  static Map<String, Object?> _assets(AssetReport report) => {
    'checks': _checksOf(report),
    'assetsDeclared': report.assetsDeclared,
    'filesRead': report.filesRead,
    'readingMilliseconds': report.passTook.inMilliseconds,
    'milliseconds': report.took.inMilliseconds,
  };

  /// What the run of the project-file checks says of itself.
  static Map<String, Object?> _projectFiles(ProjectFileReport report) => {
    'checks': _checksOf(report),
    'filesRead': report.filesRead,
    'milliseconds': report.took.inMilliseconds,
  };

  /// The checks of [report], each with what became of it.
  static List<Map<String, Object?>> _checksOf(ChecksRun report) => [
    for (final check in report.checks)
      {
        'name': check.name,
        'status': check.status.key,
        'failure': ?check.failure,
      },
  ];

  static List<Map<String, Object?>> _compileErrors(AssayResult result) => [
    for (final error in result.compileErrors)
      {
        'file': error.file,
        'range': rangeJson(error.range),
        'code': error.code,
        'message': error.message,
      },
  ];

  /// The configuration changes of [result]. Only the gate finds one.
  static List<Map<String, Object?>> _configurationChanges(
    AssayResult result,
  ) => [
    for (final change
        in result.gate?.configurationChanges ?? const <ConfigurationChange>[])
      configurationChangeJson(change),
  ];

  static Map<String, Object?> _configuration(
    ResultConfiguration configuration,
  ) => {
    'optionsFile': configuration.optionsFile,
    'preset': configuration.preset,
    'packagesNotFetched': configuration.packagesNotFetched,
    'rulesOff': configuration.rulesOff,
    'errors': [
      for (final error in configuration.errors)
        {'file': error.file, 'key': error.key, 'message': error.message},
    ],
  };

  static Map<String, Object?> _summary(AssayResult result) => {
    'filesJudged': result.filesJudged,
    'filesNotJudged': result.filesNotJudged,
    'blocking': result.blocking,
    'advisory': result.advisory,
    // Only the gate finds a new suppression or coverage-ignore comment.
    'newSuppressions': result.gate?.newSuppressions.length ?? 0,
    'newCoverageIgnores': result.gate?.newCoverageIgnores.length ?? 0,
    'inBaseline': result.inBaseline.length,
    'crossFile': _countOf(result, ViolationSource.crossFile),
    'projectFile': _countOf(result, ViolationSource.projectFile),
  };

  /// How many violations of [result] come from [source].
  static int _countOf(AssayResult result, ViolationSource source) =>
      result.violations.where((violation) => violation.source == source).length;

  /// [file], one of [result], with why it is not judged: the codes of its
  /// compile errors, each of assay's own as it is and every other as
  /// `compile_error`, without repeats; none for a file that is judged.
  static Map<String, Object?> _file(ResultFile file, AssayResult result) => {
    'path': file.path,
    'changed': file.changed,
    'status': file.status.key,
    'notJudgedBecause': {
      if (file.status == FileStatus.notJudged)
        for (final error in result.compileErrors)
          if (error.file == file.path)
            if (CompileError.codesOfAssay.contains(error.code))
              error.code
            else
              'compile_error',
    }.toList(),
  };

  /// [violation], one of [result], which says what the baseline knows of
  /// it. Its related places follow its range where it has any, and only
  /// there, so that a violation without them is written as it was before a
  /// violation could have them.
  static Map<String, Object?> _violation(
    ResultViolation violation,
    AssayResult result,
  ) => {
    'rule': violation.rule,
    'source': violation.source.key,
    'tier': switch (violation.tier) {
      Tier.blocking => 'blocking',
      Tier.advisory => 'advisory',
    },
    'file': violation.file,
    'range': rangeJson(violation.range),
    if (violation.relatedPlaces.isNotEmpty)
      'relatedLocations': [
        for (final place in violation.relatedPlaces)
          {'file': place.file, 'range': rangeJson(place.range)},
      ],
    'message': violation.message,
    'howToFix': violation.howToFix,
    'fingerprint': violation.fingerprint.published,
    'baseline': result.baselineStateOf(violation)?.key,
    'inBaseline': result.inBaseline.contains(violation.fingerprint),
    if (result.gate case final gate?)
      'inMark': gate.standing.contains(violation.fingerprint),
    'fixAvailable': violation.fixAvailable,
  };

  /// [recorded], a suppression of [result], which says whether it is new.
  static Map<String, Object?> _suppression(
    ResultSuppression recorded,
    AssayResult result,
  ) => {
    'file': recorded.file,
    'line': recorded.suppression.line,
    'scope': suppressionScopeKey(recorded.suppression.scope),
    'codes': recorded.suppression.codes,
    'justified': recorded.suppression.isJustified,
    'new': result.isNew(recorded),
  };

  static Map<String, Object?> _baseline(ResultBaseline baseline) => {
    'file': baseline.file,
    'size': baseline.size,
    'removedNow': baseline.removedNow,
    'growth': [for (final record in baseline.growth) growthRecordJson(record)],
  };
}
