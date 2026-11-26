import 'dart:convert';

import 'package:assay_agent/src/result/json_fields.dart';
import 'package:assay_agent/src/result/result_items.dart';
import 'package:assay_agent/src/result/result_kinds.dart';

/// What a run of `assay gate` found, as its JSON result says it: the fields
/// of the result schema that the agent plugin reads, and nothing else.
///
/// It is read from the result of the schema [schema] alone. A field it
/// does not read is let be, as a later release of the same schema may add
/// one; a field it reads that is missing or of another kind, and a result
/// of another schema, are refused with a [ResultFormatException].
final class GateResult {
  GateResult._(JsonFields fields)
    : verdict = fields.oneOf('verdict', Verdict.values, (it) => it.key),
      failedBecause = _reasonsOf(fields),
      summary = ResultSummary.read(fields.object('summary')),
      scope = fields.oneOf('scope', ResultScope.values, (it) => it.key),
      configurationErrors = [
        for (final error in fields.object('config').objects('errors'))
          ConfigurationError.read(error),
      ],
      packagesNotFetched = fields.object('config').flag('packagesNotFetched'),
      files = [
        for (final file in fields.objects('files')) ResultFile.read(file),
      ],
      compileErrors = [
        for (final error in fields.objects('compileErrors'))
          CompileError.read(error),
      ],
      violations = [
        for (final violation in fields.objects('violations'))
          ResultViolation.read(violation),
      ],
      configurationChanges = [
        for (final change in fields.objects('configurationChanges'))
          ConfigurationChange.read(change),
      ],
      change = switch (fields.objectOrNull('change')) {
        final change? => ResultChange.read(change),
        null => null,
      },
      newSuppressions = [
        for (final added in fields.objects('newSuppressions'))
          NewSuppression.read(added),
      ],
      newCoverageIgnores = [
        for (final added in fields.objects('newCoverageIgnores'))
          NewCoverageIgnore.read(added),
      ],
      baselineGrowth = [
        for (final entry in fields.object('baselineGrowth').objects('entries'))
          GrowthEntry.read(entry),
      ],
      growthRecords = [
        for (final record in fields.object('baselineGrowth').objects('records'))
          GrowthRecord.read(record),
      ],
      crossFilePass = fields.oneOf(
        'crossFilePass',
        CrossFilePass.values,
        (it) => it.key,
      ),
      notes = fields.texts('notes'),
      warnings = fields.texts('warnings'),
      reportPath = fields.object('report').text('path');

  /// Reads the result of the gate in [json], a JSON text.
  ///
  /// Throws a [ResultFormatException] where [json] is not JSON, is a result
  /// of another schema, or lacks a field the plugin reads.
  factory GateResult.parse(String json) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException catch (error) {
      throw ResultFormatException('The result is not JSON: ${error.message}.');
    }
    return GateResult.of(decoded);
  }

  /// Reads the result of the gate in [decoded], a decoded JSON value.
  ///
  /// Throws a [ResultFormatException] as [GateResult.parse] does.
  factory GateResult.of(Object? decoded) {
    final fields = JsonFields(decoded, '');
    final name = fields.value('schema');
    if (name != schema) {
      throw ResultFormatException(
        'The result is of the schema `$name`; the agent plugin reads '
        '`$schema`.',
      );
    }
    return GateResult._(fields);
  }

  /// The name and the version of the result schema that is read.
  static const schema = 'assay.result/3';

  /// Whether the gate passes.
  final Verdict verdict;

  /// The ways in which the gate fails; empty when it passes.
  final List<FailureReason> failedBecause;

  /// The counts of the result.
  final ResultSummary summary;

  /// What the gate judged: the changed files or the project.
  final ResultScope scope;

  /// Every configuration error.
  final List<ConfigurationError> configurationErrors;

  /// Whether the configuration is in error because the packages of the
  /// project are not fetched.
  final bool packagesNotFetched;

  /// The files of the result, each with its status and whether it is a
  /// changed file.
  final List<ResultFile> files;

  /// The compile errors of the files that are not judged.
  final List<CompileError> compileErrors;

  /// The violations of the result, the results of the cross-file and the
  /// project-file checks among them.
  final List<ResultViolation> violations;

  /// The changes the change made to the configuration.
  final List<ConfigurationChange> configurationChanges;

  /// The change under judgement; `null` where the gate does not name it.
  final ResultChange? change;

  /// The suppressions the change added.
  final List<NewSuppression> newSuppressions;

  /// The coverage-ignore comments the change added.
  final List<NewCoverageIgnore> newCoverageIgnores;

  /// The entries the change added to the baseline.
  final List<GrowthEntry> baselineGrowth;

  /// The growth records that [baselineGrowth] belongs to.
  final List<GrowthRecord> growthRecords;

  /// What became of the pass of the cross-file checks.
  final CrossFilePass crossFilePass;

  /// What the run says of itself, and what it warns of, for the person.
  final List<String> notes;
  final List<String> warnings;

  /// The path of the full report: relative to the project root, with
  /// forward slashes, or absolute where it is outside the project.
  final String reportPath;

  static List<FailureReason> _reasonsOf(JsonFields fields) => [
    for (final (index, key) in fields.texts('failedBecause').indexed)
      FailureReason.values.firstWhere(
        (reason) => reason.key == key,
        orElse: () => throw ResultFormatException(
          '`failedBecause[$index]` is `$key`, which is no way in which the '
          'gate fails.',
        ),
      ),
  ];
}
