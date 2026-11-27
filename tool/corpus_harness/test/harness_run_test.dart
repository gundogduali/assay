import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:corpus_harness/corpus_harness.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/fixture_corpus.dart';
import 'support/standard_analysis.dart';

/// One run of the harness in [work], a directory that holds a corpus as the
/// directory `corpus`. The standard analysis command is [standardAnalysis],
/// one that reports nothing unless given.
Future<({int exitCode, String out, String err})> run(
  String work,
  List<String> arguments, {
  ProgramRunner? standardAnalysis,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runCorpusHarness(
    arguments,
    HarnessEnvironment(
      workingDirectory: work,
      out: out,
      err: err,
      today: () => DateTime(2026, 3, 9),
      standardAnalysis: standardAnalysis ?? RecordedAnalysis(const []).call,
    ),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}

/// The measurement tables written so far in the corpus of [work], by file
/// name.
Map<String, String> tablesIn(String work) {
  final directory = Directory(p.join(work, 'corpus', 'measurements'));
  if (!directory.existsSync()) return const {};
  return {
    for (final file in directory.listSync().whereType<File>())
      p.basename(file.path): file.readAsStringSync(),
  };
}

/// The rules that the one sample of the harness test fixture has a defect
/// of. Two of them are the rules that the options file of a test tries to
/// switch off.
const rulesWithADefectInTheFixture = {
  'avoid_dynamic',
  'avoid_non_null_assertion',
  'avoid_swallowed_errors',
  'no_placeholder_implementation',
  'suppression_requires_justification',
};

/// The row of [rule] in [table], cell by cell.
List<String> rowOf(String table, String rule) => table
    .split('\n')
    .singleWhere((line) => line.startsWith('| `$rule` |'))
    .split('|')
    .map((cell) => cell.trim())
    .toList();

void main() {
  group('validate', () {
    test('accepts the harness test fixture', () async {
      final work = await copyOfFixtureCorpus();

      final result = await run(work, ['validate']);

      expect(result.exitCode, HarnessExitCodes.done);
      expect(result.out, contains('1 corpus tasks, 1 corpus samples'));
      expect(result.err, isEmpty);
    });

    test('names every problem by its file and fails', () async {
      final work = await copyOfFixtureCorpus();
      File(
        p.join(work, 'corpus', fixtureSample, 'provenance.yaml'),
      ).deleteSync();

      final result = await run(work, ['validate']);

      expect(result.exitCode, HarnessExitCodes.corpusNotValid);
      expect(
        result.err,
        contains('corpus/$fixtureSample/provenance.yaml: The file is missing.'),
      );
    });

    test('takes the corpus directory as an option', () async {
      final result = await run(repositoryRoot(), [
        'validate',
        '--corpus',
        p.relative(fixtureCorpus(), from: repositoryRoot()),
      ]);

      expect(result.exitCode, HarnessExitCodes.done);
    });
  });

  group('measure', () {
    test('writes one table with the assay version and the corpus state, '
        'named by the day and the corpus state', () async {
      final work = await copyOfFixtureCorpus();
      final state = corpusStateOf(p.join(work, 'corpus'));

      final result = await run(work, ['measure']);

      expect(result.exitCode, HarnessExitCodes.done);
      final tables = tablesIn(work);
      expect(tables.keys, ['2026-03-09-${state.substring(0, 12)}.md']);
      final table = tables.values.single;
      expect(table, contains('| assay version | $assayVersion |'));
      expect(table, contains('| Corpus state | `$state` |'));
      expect(result.out, contains(table));
    });

    test('has a row for every rule of the rule registry', () async {
      final work = await copyOfFixtureCorpus();

      await run(work, ['measure']);

      final table = tablesIn(work).values.single;
      for (final rule in ruleRegistry.rules) {
        expect(rowOf(table, rule.name)[2], rule.tier.name);
      }
    });

    test(
      'counts a report on a label as true, takes the adjudications by '
      'fingerprint and says which conditions of the ship gate fail',
      () async {
        final work = await copyOfFixtureCorpus();

        await run(work, ['measure']);

        // The fixture has two reports of this rule: one on a label, one
        // adjudicated as a false positive.
        final row = rowOf(
          tablesIn(work).values.single,
          'avoid_non_null_assertion',
        );
        expect(row.sublist(3, 8), ['2', '1', '0', '1', '0']);
        expect(row[8], '50.0% (1 of 2)');
        expect(row[9], '100.0% (1 of 1)');
        expect(
          row[10],
          'not met: fewer than 10 reports; false-positive rate above 5%',
        );
      },
    );

    test('lists every report that lacks an adjudication as an entry to '
        'fill in, and no longer once the entry is filled in', () async {
      final work = await copyOfFixtureCorpus();
      final adjudications = File(
        p.join(work, 'corpus', fixtureSample, 'adjudications.yaml'),
      );

      final first = await run(work, ['measure']);

      expect(first.out, contains('2 reports lack an adjudication.'));
      expect(first.out, contains('corpus/$fixtureSample/adjudications.yaml'));
      final entry = RegExp(
        r'  - fingerprint: [0-9a-f]{64}\n'
        r'    rule: avoid_dynamic\n'
        r'    file: lib/stock\.dart\n'
        r'    line: 15\n'
        r'    text: "void add\(String article, dynamic amount\) \{"\n'
        r'    verdict:\n'
        r'    note:\n'
        r'    adjudicated_by:\n'
        r'    adjudicated_on:\n',
      ).firstMatch(first.out)?[0];
      expect(entry, isNotNull);

      adjudications.writeAsStringSync(
        (entry ?? '')
            .replaceFirst('verdict:', 'verdict: real_defect')
            .replaceFirst('note:', 'note: The amount is always a number.')
            .replaceFirst('adjudicated_by:', 'adjudicated_by: a-test')
            .replaceFirst('adjudicated_on:', 'adjudicated_on: 2026-03-09'),
        mode: .append,
      );
      final second = await run(work, ['measure']);

      expect(second.out, contains('1 reports lack an adjudication.'));
      expect(second.out, isNot(contains('rule: avoid_dynamic')));
      final row = rowOf(second.out, 'avoid_dynamic');
      expect(row.sublist(3, 8), ['1', '0', '1', '0', '0']);
    });

    test('still finds an adjudication after the code above its report has '
        'moved', () async {
      final work = await copyOfFixtureCorpus();
      final source = File(
        p.join(work, 'corpus', fixtureSample, 'package', 'lib', 'stock.dart'),
      );
      final before = await run(work, ['measure']);

      source.writeAsStringSync(
        '// A line.\n// Another line.\n${source.readAsStringSync()}',
      );
      // The labels name lines, so they move with the code; the
      // adjudications are left as they are.
      final labels = File(p.join(work, 'corpus', fixtureSample, 'labels.yaml'));
      labels.writeAsStringSync(
        labels.readAsStringSync().replaceAllMapped(
          RegExp(r'(start_line|end_line): (\d+)'),
          (match) => '${match[1]}: ${int.parse(match[2] ?? '') + 2}',
        ),
      );
      final after = await run(work, ['measure']);

      for (final rule in ruleRegistry.rules) {
        expect(
          rowOf(after.out, rule.name),
          rowOf(before.out, rule.name),
          reason: rule.name,
        );
      }
    });

    test('measures nothing when the corpus is not valid', () async {
      final work = await copyOfFixtureCorpus();
      File(p.join(work, 'corpus', fixtureSample, 'labels.yaml')).deleteSync();

      final result = await run(work, ['measure']);

      expect(result.exitCode, HarnessExitCodes.corpusNotValid);
      expect(result.err, contains('labels.yaml: The file is missing.'));
      expect(tablesIn(work), isEmpty);
    });

    test('lists a file that does not compile as not judged', () async {
      final work = await copyOfFixtureCorpus();
      File(
        p.join(work, 'corpus', fixtureSample, 'package', 'lib', 'broken.dart'),
      ).writeAsStringSync('int broken() => "text";\n');

      final result = await run(work, ['measure']);

      expect(result.exitCode, HarnessExitCodes.done);
      expect(
        result.out,
        contains('- `corpus/$fixtureSample/package/lib/broken.dart`, line 1: '),
      );
    });
  });

  test('a sample package with no options file of its own is judged where '
      'it is, although the repository around it excludes it from '
      'analysis', () async {
    final corpus = readCorpus(
      fixtureCorpus(),
      ruleNames: [for (final rule in ruleRegistry.rules) rule.name],
      sdkLintNames: StrictSdkPart.ofTheWorkspace().blockingLints,
    ).corpus;

    final judged = await judgeSample(
      corpus.samples.single,
      corpusRoot: fixtureCorpus(),
      rules: ruleRegistry,
    );

    expect(judged.notJudged, isEmpty);
    expect({
      for (final report in judged.reports) report.rule,
    }, rulesWithADefectInTheFixture);
  });

  test('a sample is measured by its rules alone: no result of a cross-file '
      'check, though the configuration of the measurement has them on and '
      'two files of the sample copy one another', () async {
    final copies = {
      'lib/first.dart': _summaryLibrary('firstSummary'),
      'lib/second.dart': _summaryLibrary('secondSummary'),
    };
    final (:judged, :package) = await _judgedWith(copies);

    final project = Project(package);
    addTearDown(project.dispose);
    final crossFile = await CrossFileChecks(Engine(rules: ruleRegistry)).run(
      project,
      measurementConfiguration(
        ruleRegistry,
        optionsFile: Uri.file(project.optionsFile),
      ),
      only: const {'duplicated_code'},
    );

    final checks = {for (final check in CrossFileCheck.values) check.key};
    expect([
      for (final report in judged.reports) report.rule,
    ], everyElement(isNot(isIn(checks))));
    expect(
      [for (final violation in crossFile.violations) violation.file],
      ['lib/first.dart', 'lib/second.dart'],
      reason: 'the check finds the copies where it runs',
    );
  });

  group('a sample package with an options file of its own', () {
    Future<JudgedSample> judgeWith(Map<String, String> files) async =>
        (await _judgedWith(files)).judged;

    const generated = 'dynamic generated = 1;\n';
    const broken = 'int broken() => "text";\n';

    test('is not judged in what the sample excludes from analysis: no '
        'report comes from there and no file there is listed as not '
        'judged', () async {
      final judged = await judgeWith({
        'analysis_options.yaml': '''
include: shared.yaml
analyzer:
  exclude:
    - lib/generated/**
''',
        'shared.yaml': '''
analyzer:
  exclude:
    - "**/*.pb.dart"
''',
        'lib/generated/model.dart': generated,
        'lib/generated/broken.dart': broken,
        'lib/wire.pb.dart': generated,
        'lib/written.dart': generated,
      });

      expect(
        {for (final report in judged.reports) report.file},
        {'lib/stock.dart', 'lib/written.dart'},
      );
      expect(judged.notJudged, isEmpty);
    });

    test('is judged with every rule on and with the default rule '
        'parameters all the same: what the sample says about rules is '
        'left aside', () async {
      final withoutOptions = await judgeWith(const {});
      final judged = await judgeWith({
        'analysis_options.yaml': '''
plugins:
  assay:
    path: ../assay
    diagnostics:
      avoid_dynamic: false
assay:
  exclude: ["lib/**"]
  rules:
    avoid_non_null_assertion: {enabled: false}
    no_such_rule: {enabled: false}
''',
      });

      expect(withoutOptions.reports, isNotEmpty);
      expect(
        [for (final report in judged.reports) report.fingerprint],
        [for (final report in withoutOptions.reports) report.fingerprint],
      );
      expect({
        for (final report in judged.reports) report.rule,
      }, rulesWithADefectInTheFixture);
    });
  });

  group('the blocking SDK lints', () {
    test('are measured like the rules, from what the standard analysis '
        'command reports on a copy of the sample under strict, in the files '
        "assay's engine judged", () async {
      final work = await copyOfFixtureCorpus();
      final package = p.join(work, 'corpus', fixtureSample, 'package');
      final recorded = RecordedAnalysis(const [
        // On the label of lines 21 to 25, of a class the lint names.
        (code: 'empty_catches', severity: 'WARNING', file: _stock, line: 23),
        (
          code: 'discarded_futures',
          severity: 'WARNING',
          file: _stock,
          line: 12,
        ),
        // Neither is a blocking SDK lint.
        (code: 'annotate_overrides', severity: 'INFO', file: _stock, line: 5),
        (code: 'dead_code', severity: 'WARNING', file: _stock, line: 24),
      ]);

      final result = await run(work, [
        'measure',
      ], standardAnalysis: recorded.call);

      final table = tablesIn(work).values.single;
      final lint = rowOf(table, 'empty_catches');
      expect(lint.sublist(2, 8), ['blocking', '1', '1', '0', '0', '0']);
      expect(lint[9], '50.0% (1 of 2)');
      final discarded = rowOf(table, 'discarded_futures');
      expect(discarded.sublist(2, 8), ['blocking', '1', '0', '0', '0', '1']);
      expect(result.out, contains('    rule: discarded_futures\n'));
      expect(table, isNot(contains('annotate_overrides')));
      expect(table, isNot(contains('dead_code')));

      expect(recorded.files, [
        [_stock],
      ]);
      expect(recorded.options, [StrictSdkPart.ofTheWorkspace().options]);
      // The copy is gone once the run is over, and the sample is as it was.
      expect(recorded.directories.single, isNot(package));
      expect(Directory(recorded.directories.single).existsSync(), isFalse);
      expect(
        File(p.join(package, 'analysis_options.yaml')).existsSync(),
        isFalse,
      );
    });

    test('make the measurement fail, and write no table, when the standard '
        'analysis command cannot run', () async {
      final work = await copyOfFixtureCorpus();

      final result = await run(
        work,
        ['measure'],
        standardAnalysis: (_, _, {required workingDirectory}) async =>
            (exitCode: 64, stdout: '', stderr: 'Could not find an option.'),
      );

      expect(result.exitCode, HarnessExitCodes.couldNotRun);
      expect(
        result.err,
        contains('The standard analysis command gave no report'),
      );
      expect(tablesIn(work), isEmpty);
    });

    test('are judged by the real standard analysis command under strict, '
        "whatever the sample's own options file says, and not in a file "
        'that does not compile', () async {
      final work = await copyOfFixtureCorpus();
      final sample = p.join(work, 'corpus', fixtureSample);
      final files = {
        'lib/journal.dart': _journal,
        'lib/broken.dart':
            'Future<void> later() async {}\n'
            'int broken() {\n  later();\n  return "text";\n}\n',
        'analysis_options.yaml':
            'analyzer:\n  errors:\n    empty_catches: ignore\n'
            'linter:\n  rules:\n    discarded_futures: false\n',
      };
      for (final MapEntry(key: path, value: text) in files.entries) {
        File(
          p.joinAll([sample, 'package', ...path.split('/')]),
        ).writeAsStringSync(text);
      }
      File(
        p.join(sample, 'labels.yaml'),
      ).writeAsStringSync(_journalLabel, mode: .append);
      final out = StringBuffer();

      final exitCode = await runCorpusHarness(
        ['measure'],
        HarnessEnvironment(
          workingDirectory: work,
          out: out,
          err: out,
          today: () => DateTime(2026, 3, 9),
        ),
      );

      expect(exitCode, HarnessExitCodes.done, reason: '$out');
      final table = tablesIn(work).values.single;
      expect(rowOf(table, 'discarded_futures').sublist(3, 5), ['1', '1']);
      final emptyCatches = rowOf(table, 'empty_catches');
      expect(emptyCatches.sublist(3, 8), ['1', '0', '0', '0', '1']);
      for (final lint in const [
        'unawaited_futures',
        'avoid_dynamic_calls',
        'use_build_context_synchronously',
        'cancel_subscriptions',
      ]) {
        expect(rowOf(table, lint)[3], '0', reason: lint);
      }
      expect(
        table,
        contains('rule: empty_catches\n    file: lib/journal.dart'),
      );
      expect(table, contains('lib/broken.dart`, line 4: '));
    }, tags: 'slow');
  });

  test('is used wrongly with a command it does not have', () async {
    final result = await run(repositoryRoot(), ['publish']);

    expect(result.exitCode, HarnessExitCodes.usageError);
  });

  group('the corpus state', () {
    test('is the same for the same files in another place', () async {
      final one = await copyOfFixtureCorpus();
      final other = await copyOfFixtureCorpus();

      expect(
        corpusStateOf(p.join(one, 'corpus')),
        corpusStateOf(p.join(other, 'corpus')),
      );
    });

    test('changes with a label, and not with a measurement table or with '
        'what a tool leaves behind', () async {
      final work = await copyOfFixtureCorpus();
      final corpus = p.join(work, 'corpus');
      final before = corpusStateOf(corpus);

      await run(work, ['measure']);
      File(p.join(corpus, fixtureSample, 'package', '.dart_tool', 'x.json'))
        ..createSync(recursive: true)
        ..writeAsStringSync('{}');
      expect(corpusStateOf(corpus), before);

      File(
        p.join(corpus, fixtureSample, 'labels.yaml'),
      ).writeAsStringSync('complete: true\nlabels: []\n');
      expect(corpusStateOf(corpus), isNot(before));
    });
  });
}

/// Judges the one sample of a copy of the harness test fixture whose
/// package has [files] added, each by its path relative to the package:
/// what the measurement makes of it, and the root of its package.
Future<({JudgedSample judged, String package})> _judgedWith(
  Map<String, String> files,
) async {
  final work = await copyOfFixtureCorpus();
  final corpusRoot = p.join(work, 'corpus');
  final package = p.join(corpusRoot, fixtureSample, 'package');
  for (final MapEntry(key: path, value: text) in files.entries) {
    File(p.joinAll([package, ...path.split('/')]))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }
  final corpus = readCorpus(
    corpusRoot,
    ruleNames: [for (final rule in ruleRegistry.rules) rule.name],
    sdkLintNames: StrictSdkPart.ofTheWorkspace().blockingLints,
  ).corpus;
  final judged = await judgeSample(
    corpus.samples.single,
    corpusRoot: corpusRoot,
    rules: ruleRegistry,
  );
  return (judged: judged, package: package);
}

/// A library whose function [name] sums up a list of values, in 23 lines
/// of more than 100 tokens: two of another name are copies of each other
/// that the check of duplicated code reports.
String _summaryLibrary(String name) =>
    """
String $name(List<int> values) {
  final buffer = StringBuffer('Values:');
  var total = 0;
  var count = 0;
  for (final value in values) {
    total += value;
    count += 1;
    if (value > 10) {
      buffer.write(' big \$value,');
    } else {
      buffer.write(' small \$value,');
    }
  }
  if (total > 100) {
    buffer.write(' a large total,');
  } else if (total > 50) {
    buffer.write(' a medium total,');
  }
  if (count > 5) {
    buffer.write(' many values: \$count,');
  }
  return buffer.toString();
}
""";

/// The file of the harness test fixture that holds its defects.
const _stock = 'lib/stock.dart';

/// A library with an empty catch clause and a future that nothing waits
/// for, on lines 15 and 8.
const _journal = '''
/// A journal of the stock.
class Journal {
  /// Saves the journal.
  Future<void> save() async {}

  /// Saves the journal and forgets about it.
  void saveLater() {
    save();
  }

  /// Reads a number, or nothing.
  int? read(String text) {
    try {
      return int.parse(text);
    } catch (error) {}
    return null;
  }
}
''';

/// The label of the future of [_journal] that nothing waits for.
const _journalLabel = '''
  - file: lib/journal.dart
    start_line: 7
    end_line: 9
    class: unawaited_future
    note: The save can fail and nobody hears of it.
    labelled_by: a-test
    labelled_on: 2026-03-09
''';
