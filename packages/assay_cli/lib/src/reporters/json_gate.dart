/// The fields of the result schema that only a result of the gate has, and
/// the parts the JSON reporter writes alike wherever they stand.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/reporters/json_coverage.dart';
import 'package:assay_cli/src/reporters/json_duplication.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/gate_run_facts.dart';
import 'package:assay_cli/src/result/result_baseline.dart';

/// The fields of [gate], what only the gate knows of a result: the full
/// report, the change it judged, the new suppressions, the new
/// coverage-ignore comments, what became of the gate conditions, the line
/// coverage where the gate was given a coverage report, the duplicated
/// code where it was asked to judge duplication, the growth of the
/// baseline in detail, what became of the cross-file pass, and what the
/// person is told of the run.
///
/// Each is what a caller needs to say what the gate found without reading
/// anything else: to compose its own message, and to tell one state of a
/// change from another.
Map<String, Object?> gateFieldsOf(GateDetails gate) {
  final run = gate.run;
  return {
    'report': {'path': gate.reportPath},
    'change': switch (run.change) {
      final change? => _change(change),
      null => null,
    },
    'newSuppressions': [
      for (final added in gate.newSuppressions) _newSuppression(added),
    ],
    'newCoverageIgnores': [
      for (final added in gate.newCoverageIgnores) _newCoverageIgnore(added),
    ],
    'conditions': [
      for (final condition in gate.conditions) _condition(condition),
    ],
    if (gate.coverage case final coverage?)
      'coverage': coverageJson(
        coverage.project,
        newLines: coverage.newLinesByFile,
      ),
    if (gate.duplication case final duplication?)
      'duplication': duplicationJson(
        duplication.project,
        newLines: duplication.newLinesByFile,
      ),
    'baselineGrowth': _baselineGrowth(gate),
    'crossFilePass': run.crossFilePass.key,
    'notes': run.notes,
    'warnings': run.warnings,
  };
}

/// The entries the change added to the baseline, with the growth records
/// they belong to.
Map<String, Object?> _baselineGrowth(GateDetails gate) => {
  'entries': [
    for (final entry in gate.baselineGrowth)
      {
        'fingerprint': entry.fingerprint.published,
        'rule': entry.rule,
        'file': entry.file,
        'addedIn': entry.addedIn,
      },
  ],
  'records': [
    for (final record in gate.growthRecords) growthRecordJson(record),
  ],
};

Map<String, Object?> _change(ChangeRecord change) => {
  'from': change.from,
  'files': [
    for (final MapEntry(key: path, value: digest) in change.files.entries)
      {'path': path, 'sha256': digest},
  ],
  'deleted': change.deleted,
  'separateRepositories': change.separateRepositories,
};

Map<String, Object?> _newSuppression(NewSuppression added) {
  final suppression = added.suppression;
  return {
    'file': added.file,
    'line': suppression.line,
    'column': suppression.column,
    'scope': suppressionScopeKey(suppression.scope),
    'codes': suppression.codes,
    'justified': suppression.isJustified,
    'identity': added.identity,
  };
}

Map<String, Object?> _newCoverageIgnore(NewCoverageIgnore added) => {
  'file': added.file,
  'line': added.ignore.line,
  'column': added.ignore.column,
  // The word after `coverage:ignore-` in the comment.
  'kind': added.ignore.kind.name,
  'identity': added.identity,
};

Map<String, Object?> _condition(ConditionOutcome condition) => {
  'metric': condition.metric,
  'on': condition.on.key,
  'least': condition.bound == ConditionBound.least ? condition.threshold : null,
  'most': condition.bound == ConditionBound.most ? condition.threshold : null,
  'value': condition.value,
  'status': condition.status.key,
  'why': condition.why,
};

/// The name of [scope] in the result schema.
String suppressionScopeKey(SuppressionScope scope) => switch (scope) {
  SuppressionScope.line => 'line',
  SuppressionScope.file => 'file',
};

/// [change], a configuration change, as the result schema writes it.
Map<String, Object?> configurationChangeJson(ConfigurationChange change) => {
  'key': change.key,
  'before': change.before,
  'after': change.after,
};

/// [record], a growth record of the baseline, as the result schema writes
/// it.
Map<String, Object?> growthRecordJson(BaselineGrowthRecord record) => {
  'seq': record.seq,
  'at': growthTimeText(record.at),
  'added': record.added,
};

/// [range] as the result schema writes a range.
Map<String, Object?> rangeJson(ViolationRange range) => {
  'startLine': range.startLine,
  'startColumn': range.startColumn,
  'endLine': range.endLine,
  'endColumn': range.endColumn,
};
