import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/version.dart';

/// The JSON reporter: a result in assay's own result schema, for a tool to
/// read.
///
/// It writes the result unchanged, as indented JSON. The schema is described
/// in `lib/schema/assay_result_1.schema.json`, and a test checks what this
/// reporter writes against that description. A field may be added within a
/// schema version; removing one, or changing what one means, takes a new
/// version.
final class JsonReporter implements Reporter {
  /// Creates the reporter.
  const JsonReporter();

  /// The name and the version of the result schema the reporter writes.
  static const schema = 'assay.result/1';

  /// The name the reporter gives the tool.
  static const toolName = 'assay';

  static const _encoder = JsonEncoder.withIndent('  ');

  @override
  String report(AssayResult result) => '${_encoder.convert(_result(result))}\n';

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
    'config': {
      'optionsFile': result.configuration.optionsFile,
      'preset': result.configuration.preset,
      'rulesOff': result.configuration.rulesOff,
      'errors': [
        for (final error in result.configuration.errors)
          {'file': error.file, 'key': error.key, 'message': error.message},
      ],
    },
    'summary': {
      'filesJudged': result.filesJudged,
      'filesNotJudged': result.filesNotJudged,
      'blocking': result.blocking,
      'advisory': result.advisory,
      // Only the gate finds a new suppression.
      'newSuppressions': result.gate?.newSuppressions.length ?? 0,
      'inBaseline': result.inBaseline.length,
      'crossFile': result.violations
          .where((violation) => violation.source == ViolationSource.crossFile)
          .length,
    },
    'files': [
      for (final file in result.files)
        {'path': file.path, 'changed': file.changed, 'status': file.status.key},
    ],
    'compileErrors': [
      for (final error in result.compileErrors)
        {
          'file': error.file,
          'range': _range(error.range),
          'code': error.code,
          'message': error.message,
        },
    ],
    'violations': [
      for (final violation in result.violations)
        {
          'rule': violation.rule,
          'source': violation.source.key,
          'tier': switch (violation.tier) {
            Tier.blocking => 'blocking',
            Tier.advisory => 'advisory',
          },
          'file': violation.file,
          'range': _range(violation.range),
          'message': violation.message,
          'howToFix': violation.howToFix,
          'fingerprint': violation.fingerprint.published,
          'baseline': !_baselineAppliesTo(violation, result)
              ? null
              : result.inBaseline.contains(violation.fingerprint)
              ? 'known'
              : 'new',
          'fixAvailable': violation.fixAvailable,
        },
    ],
    'suppressions': [
      for (final recorded in result.suppressions)
        {
          'file': recorded.file,
          'line': recorded.suppression.line,
          'scope': switch (recorded.suppression.scope) {
            SuppressionScope.line => 'line',
            SuppressionScope.file => 'file',
          },
          'codes': recorded.suppression.codes,
          'justified': recorded.suppression.isJustified,
          'new': result.isNew(recorded),
        },
    ],
    // Only the gate finds a configuration change.
    'configurationChanges': [
      for (final change
          in result.gate?.configurationChanges ?? const <ConfigurationChange>[])
        {'key': change.key, 'before': change.before, 'after': change.after},
    ],
    if (result.baseline case final baseline?)
      'baseline': {
        'file': baseline.file,
        'size': baseline.size,
        'removedNow': baseline.removedNow,
        'growth': [
          for (final record in baseline.growth)
            {
              'seq': record.seq,
              'at': growthTimeText(record.at),
              'added': record.added,
            },
        ],
      },
    if (result.gate case final gate?) ...{
      'message': {'text': gate.message.text, 'deliver': gate.message.deliver},
      'report': {'path': gate.reportPath},
    },
  };

  /// Whether the baseline applies to [violation], one of [result]: a
  /// baseline was consulted, and the violation is not one of a rule at
  /// turn end, where every violation in a changed file counts whatever the
  /// baseline holds.
  static bool _baselineAppliesTo(
    ResultViolation violation,
    AssayResult result,
  ) =>
      result.baseline != null &&
      (result.scope != ResultScope.changed ||
          violation.source == ViolationSource.crossFile);

  static Map<String, Object?> _range(ViolationRange range) => {
    'startLine': range.startLine,
    'startColumn': range.startColumn,
    'endLine': range.endLine,
    'endColumn': range.endColumn,
  };
}
