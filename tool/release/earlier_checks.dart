/// The checks of the repository that were built before the release checks
/// and that the release checks run again, together: most are tests of the
/// packages, one is the validation of the corpus, and two start an
/// analysis server and are left to the leg unless asked for.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'outcome.dart';

/// The tag of the tests that start the standard analysis command, and so an
/// analysis server.
const analysisServerTag = 'analysis_server';

/// One earlier check that a test file holds: the package and the file, and
/// the words every name of a test of it holds; empty words take every test
/// of the file.
typedef HeldByTests = ({
  String name,
  String package,
  String file,
  String words,
});

/// The earlier checks that tests hold.
const List<HeldByTests> earlierTests = [
  (
    name: "every preset's rule map equals the rule registry",
    package: 'packages/assay',
    file: 'test/presets/presets_test.dart',
    words: 'of the rule registry',
  ),
  (
    name: 'no rule of assay has the name of an SDK lint a preset names',
    package: 'packages/assay',
    file: 'test/presets/presets_test.dart',
    words: 'the name of an SDK lint that a preset names',
  ),
  (
    name: 'each development variant equals its preset (the pair test)',
    package: 'packages/assay',
    file: 'test/presets/presets_test.dart',
    words: 'the development variant of the',
  ),
  (
    name: 'assay has no command-line-only dependency',
    package: 'packages/assay',
    file: 'test/dependency_check_test.dart',
    words: '',
  ),
  (
    name: "no package imports the analyzer's internal libraries",
    package: 'packages/assay',
    file: 'test/public_api_check_test.dart',
    words: '',
  ),
  (
    name: 'the JSON result matches its schema version',
    package: 'packages/assay_cli',
    file: 'test/reporters/result_schema_test.dart',
    words: '',
  ),
  (
    name: 'the snapshot record matches its schema version',
    package: 'packages/assay_cli',
    file: 'test/snapshot/snapshot_schema_test.dart',
    words: '',
  ),
];

/// The earlier check that the names of assay's rules are none of the
/// names of lints and diagnostics that the SDK knows, which asks the
/// standard analysis command and so starts an analysis server.
const HeldByTests sdkNames = (
  name: _sdkNamesCheck,
  package: 'packages/assay',
  file: 'test/presets/presets_test.dart',
  words: 'analyzer diagnostic that this SDK knows',
);

/// The name of the earlier check of assay's own source.
const ownSourceCheck = "assay's own source passes strict";

/// Runs the earlier checks of the workspace at [root] and gives the
/// outcome of each: the tests of the two packages side by side with the
/// validation of the corpus, and then, [withAnalysisServer], the check of
/// assay's own source; without, that check and [sdkNames] are left to the
/// leg.
Future<List<Outcome>> earlierChecks(
  String root, {
  required bool withAnalysisServer,
}) async {
  final held = [...earlierTests, if (withAnalysisServer) sdkNames];
  final (tests, corpus) = await (
    Future.wait([
      for (final package in {for (final check in held) check.package})
        runEarlierTests(root, package, [
          for (final check in held)
            if (check.package == package) check,
        ], withAnalysisServer: withAnalysisServer),
    ]),
    validateCorpus(root),
  ).wait;
  final outcomes = {for (final outcome in tests) ...outcome};
  return [
    for (final check in held)
      if (outcomes[check] case final outcome?) _outcomeOf(check, outcome),
    Outcome.of('the corpus validator passes', corpus),
    if (withAnalysisServer)
      Outcome.of(ownSourceCheck, await judgeOwnSource(root))
    else
      ..._leftToTheLeg,
  ];
}

/// The outcomes of the two earlier checks that start an analysis server,
/// where they are left to the leg.
const _leftToTheLeg = [
  Outcome(ownSourceCheck, Verdict.left, [
    "by the leg, in its step 'judge assay's own source'",
  ]),
  Outcome(_sdkNamesCheck, Verdict.left, [
    'by the leg, in the tests of packages/assay',
  ]),
];

const _sdkNamesCheck =
    'no rule of assay has the name of an SDK lint or diagnostic';

Outcome _outcomeOf(HeldByTests check, TestOutcome outcome) => Outcome.of(
  check.name,
  outcome.failed,
  note: '${outcome.ran} ${outcome.ran == 1 ? 'test' : 'tests'}',
);

/// How the tests of one earlier check ended: how many of them ran and what
/// failed, each as one line.
typedef TestOutcome = ({int ran, List<String> failed});

/// Runs the test files of [checks] in [package] of the workspace at [root],
/// in one run, and gives how the tests of each check ended. The tests
/// tagged [analysisServerTag] are left out unless [withAnalysisServer].
Future<Map<HeldByTests, TestOutcome>> runEarlierTests(
  String root,
  String package,
  List<HeldByTests> checks, {
  required bool withAnalysisServer,
}) async {
  final files = {for (final check in checks) check.file};
  final run = await Process.run(
    Platform.resolvedExecutable,
    [
      'test',
      '--reporter',
      'json',
      if (!withAnalysisServer) ...['--exclude-tags', analysisServerTag],
      ...files,
    ],
    workingDirectory: p.joinAll([root, ...p.posix.split(package)]),
  );
  final tests = testsOfJsonReport('${run.stdout}');
  return {
    for (final check in checks)
      check: outcomeOfTests(check, tests, '${run.stderr}'),
  };
}

/// How the tests of [check] among [tests] ended. A file that could not be
/// loaded fails every check it holds, and so does a check that no test
/// holds: a test that was renamed would else pass it unseen. [err] is what
/// the test runner wrote on standard error, shown in that case.
TestOutcome outcomeOfTests(HeldByTests check, List<RanTest> tests, String err) {
  final held = [
    for (final test in tests)
      if (_holds(check, test)) test,
  ];
  final ran = held.where((test) => !test.hidden).length;
  final failed = [
    for (final test in held)
      if (test.skipped)
        'skipped: ${test.name}'
      else if (!test.passed)
        '${test.hidden ? 'could not load' : 'failed'}: '
            '${test.name}',
  ];
  if (ran == 0 && failed.isEmpty) {
    failed.add('no test of ${check.file} holds it${_after(err)}');
  }
  return (ran: ran, failed: failed);
}

/// Whether [test] is one of the tests of [check]: the loading of its file,
/// or a test of the file whose name holds the words of the check.
bool _holds(HeldByTests check, RanTest test) =>
    test.file.endsWith(check.file) &&
    (test.hidden || test.name.contains(check.words));

String _after(String err) => err.isEmpty ? '' : ': $err';

/// One test that a run of the test runner reported: its file, its full
/// name, whether it passed, whether it was skipped, which the runner
/// reports as a success and which proves nothing, and whether it was
/// hidden, as the loading of a file is.
typedef RanTest = ({
  String file,
  String name,
  bool passed,
  bool skipped,
  bool hidden,
});

/// The tests in [report], what the test runner writes with
/// `--reporter json`: one event in JSON on each line.
List<RanTest> testsOfJsonReport(String report) {
  final suites = <int, String>{};
  final started = <int, ({int suite, String name})>{};
  final tests = <RanTest>[];
  for (final line in LineSplitter.split(report)) {
    final event = _eventOf(line);
    switch (event) {
      case {
        'type': 'suite',
        'suite': {'id': final int id, 'path': final String path},
      }:
        suites[id] = path;
      case {
        'type': 'testStart',
        'test': {
          'id': final int id,
          'name': final String name,
          'suiteID': final int suite,
        },
      }:
        started[id] = (suite: suite, name: name);
      case {
        'type': 'testDone',
        'testID': final int id,
        'result': final String result,
        'hidden': final bool hidden,
      }:
        if (started[id] case (:final suite, :final name)) {
          tests.add((
            file: suites[suite] ?? '',
            name: name,
            passed: result == 'success',
            skipped: event['skipped'] == true,
            hidden: hidden,
          ));
        }
    }
  }
  return tests;
}

/// The event in JSON on [line], or null where the line is no JSON: the
/// test runner writes what a test prints between the events.
Object? _eventOf(String line) {
  try {
    return jsonDecode(line);
  } on FormatException {
    return null;
  }
}

/// Validates the corpus of the workspace at [root] with its harness, and
/// gives what failed: nothing when the corpus is valid.
Future<List<String>> validateCorpus(String root) async {
  final run = await Process.run(Platform.resolvedExecutable, [
    'run',
    'corpus_harness:corpus',
    'validate',
  ], workingDirectory: root);
  if (run.exitCode == 0) return const [];
  return [
    'the validation of the corpus ended with ${run.exitCode}:',
    ...LineSplitter.split('${run.stdout}${run.stderr}').map((l) => '  $l'),
  ];
}

/// Judges assay's own source with its own strict preset, by the script of
/// the repository, and gives what failed: nothing when it passed.
Future<List<String>> judgeOwnSource(String root) async {
  final run = await Process.run(Platform.resolvedExecutable, [
    'tool/judge_own_source.dart',
  ], workingDirectory: root);
  if (run.exitCode == 0) return const [];
  // What the script found is printed after its last heading.
  final lines = LineSplitter.split('${run.stdout}').toList();
  final found = lines.lastIndexWhere((line) => line.startsWith('=== '));
  return [
    'tool/judge_own_source.dart ended with ${run.exitCode}:',
    for (final line in lines.skip(found + 1)) '  $line',
  ];
}
