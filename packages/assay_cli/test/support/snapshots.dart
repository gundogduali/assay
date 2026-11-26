/// Records of snapshots written by hand, as the JSON objects a file holds,
/// for the tests of the trend.
///
/// A record of the gate and one of `metrics` stand for a project
/// `gift_list` under the strict preset on the branch `main`; a test lays
/// what it is about over them with [laidOver].
library;

import 'dart:convert';

import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_reading.dart';

/// The full name of the commit that [short] begins, padded with zeros.
String commitNamed(String short) => short.padRight(40, '0');

/// The moment [day] of November 2026 at [time], `HH:mm:ss`, as a record
/// writes a time.
String inNovember(int day, [String time = '10:00:00']) =>
    '2026-11-${'$day'.padLeft(2, '0')}T${time}Z';

/// [record] with [changes] laid over it: a map of [changes] is laid over
/// the map of the same name in [record] in the same way, any other value
/// takes the place of the one there, and a field whose value is
/// [removed] is taken out.
Map<String, Object?> laidOver(
  Map<String, Object?> record,
  Map<String, Object?> changes,
) => {
  for (final MapEntry(:key, :value) in record.entries)
    if (!changes.containsKey(key))
      key: value
    else if (changes[key] != removed)
      key: switch ((value, changes[key])) {
        (
          final Map<String, Object?> earlier,
          final Map<String, Object?> later,
        ) =>
          laidOver(earlier, later),
        (_, final later) => later,
      },
  for (final MapEntry(:key, :value) in changes.entries)
    if (!record.containsKey(key) && value != removed) key: value,
};

/// The value of a field of the changes given to [laidOver] that takes the
/// field out.
const Object removed = #removed;

/// The record of the gate run on [day] of November 2026 at 10:05 at the
/// commit [commit], made at 10:00 that day, with [changes] laid over it.
///
/// It passed under strict with 147 rules on and a condition on coverage
/// overall of at least 70% that passed, with 12 blocking violations the
/// baseline holds, 43 advisory ones of which 3 are new, 15 suppressions, a
/// baseline of 52 entries, 72.3% line coverage and 2.6% duplicated code.
Map<String, Object?> gateRecord(
  String commit,
  int day, [
  Map<String, Object?> changes = const {},
]) => laidOver({
  ..._placeFields(commit, day, command: 'gate'),
  'files': {'judged': 296, 'notJudged': 0},
  'gate': {
    'verdict': 'pass',
    'failedBecause': <Object?>[],
    'conditions': [
      {
        'metric': 'coverage',
        'on': 'overall',
        'bound': 'least',
        'threshold': 70,
        'value': 72.3,
        'status': 'passed',
      },
    ],
  },
  'violations': {
    'blocking': {'new': 0, 'known': 12},
    'advisory': {'new': 3, 'known': 40},
    'byRule': <Object?>[],
    'suppressions': 15,
  },
  'baseline': {'size': 52, 'growthRecords': 3, 'addedSincePreviousCommit': 0},
  'coverage': {'coverableLines': 1000, 'coveredLines': 723, 'percent': 72.3},
  'duplication': {'codeLines': 15900, 'duplicatedLines': 410, 'percent': 2.6},
}, changes);

/// The record of `metrics` run on [day] of November 2026 at 10:05 at the
/// commit [commit], made at 10:00 that day, with [changes] laid over it.
///
/// It measured 15,900 code lines under the limits of strict, with three
/// functions over the cognitive limit of 15 and one over the cyclomatic
/// limit of 10, a mean cognitive complexity of 2.0 over 1,200 functions,
/// and no line coverage or duplicated code.
Map<String, Object?> metricsRecord(
  String commit,
  int day, [
  Map<String, Object?> changes = const {},
]) => laidOver({
  ..._placeFields(commit, day, command: 'metrics'),
  'files': {'judged': 296, 'notJudged': 0},
  'metrics': {
    'codeLines': 15900,
    'byMetric': {
      'cyclomaticComplexity': _aggregate(10, sum: 3000, over: 1),
      'cognitiveComplexity': _aggregate(15, sum: 2400, over: 3),
      'functionLength': _aggregate(40, sum: 9000, over: 0),
      'nestingDepth': _aggregate(3, sum: 1500, over: 0),
      'parameterCount': _aggregate(4, sum: 1800, over: 0),
      'methodsPerClass': _aggregate(null, sum: 900, over: 0),
      'fileLength': _aggregate(400, sum: 20000, over: 0),
    },
  },
}, changes);

/// The aggregate of a metric of 1,200 values under [limit] that sum to
/// [sum], [over] of them over it.
Map<String, Object?> _aggregate(
  int? limit, {
  required int sum,
  required int over,
}) => {
  'limit': limit,
  'measured': 1200,
  'sum': sum,
  'highest': 31,
  'overLimit': over,
  'suppressed': 0,
  'takenOver': 0,
};

/// The fields of every record of [command] run at [commit] on [day].
Map<String, Object?> _placeFields(
  String commit,
  int day, {
  required String command,
}) => {
  'schema': Snapshot.schema,
  'command': command,
  'at': inNovember(day, '10:05:00'),
  'commit': {
    'id': commitNamed(commit),
    'committedAt': inNovember(day),
    'branch': 'main',
  },
  'versions': {'assay': '0.1.0', 'assayLints': '0.1.0'},
  'package': 'gift_list',
  'configuration': {
    'preset': 'strict',
    'rulesOn': 147,
    'rules': '9c0f1e2d3c4b5a69',
    'errors': 0,
  },
};

/// The snapshots that [records] hold, read as a file of them is read.
List<Snapshot> snapshotsOf(Iterable<Map<String, Object?>> records) => [
  for (final record in records) snapshotOfJson(jsonDecode(jsonEncode(record))),
];

/// [records] as the text of a file of the name `.jsonl`: a record a line.
String linesOf(Iterable<Map<String, Object?>> records) =>
    [for (final record in records) '${jsonEncode(record)}\n'].join();
