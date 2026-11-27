/// The command `gate` on a fixture project with both engines for real:
/// assay's own engine, and the real standard analysis command with assay's
/// plugin loaded by the analysis server.
///
/// The fixture adopts the core preset through its development variant,
/// raises the SDK lint `unawaited_futures` to a warning and switches on
/// `prefer_single_quotes` at info. It is clean apart from a blocking
/// violation in `lib/untouched.dart`, which no test changes. Each test
/// judges a copy of it in a temporary directory outside the project, as it
/// is or as a throwaway repository.
///
/// These tests are slow: they start the standard analysis command, and the
/// analysis server compiles assay's plugin when it sees the copy first.
@Tags(['slow'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/gate_runs.dart';
import '../support/listed_change.dart';
import '../support/throwaway_repository.dart';

const _fixture = 'gate_project';

/// The arguments of `gate` that judge the change of the project at [root]
/// since its mark, with the JSON reporter.
List<String> _ofChange(String root) => [
  '--scope',
  'changed',
  ...changeOptions(root),
  '--reporter',
  'json',
];

/// A file whose future nobody awaits: a violation of the SDK lint that the
/// fixture raises to a warning, at 4:3.
const _unawaited =
    'Future<void> save() async {}\n'
    '\n'
    'Future<void> run() async {\n'
    '  save();\n'
    '}\n';

/// A file with double quotes: a violation of the SDK lint at info, at 1:18.
const _doubleQuotes = 'const greeting = "hello";\n';

const _options = 'analysis_options.yaml';

/// What switches the rule `avoid_non_null_assertion` off, at the end of an
/// options file that has no `assay:` key.
const _assertionOff =
    '\nassay:\n  rules:\n    avoid_non_null_assertion: false\n';

/// The configuration change that [_assertionOff] makes, as the JSON
/// reporter writes it.
const Map<String, Object> _assertionSwitchedOff = {
  'key': 'assay.rules.avoid_non_null_assertion.enabled',
  'before': true,
  'after': false,
};

/// What the root options file of the project at [root] holds.
String _optionsOf(String root) =>
    File(p.join(root, _options)).readAsStringSync();

/// A copy of the fixture project in a temporary directory, with its
/// packages resolved, and its root directory. The directory is deleted
/// when the test is over.
///
/// Every copy is at the same path. The analysis server compiles assay's
/// plugin once for each project root it sees, which takes ten seconds and
/// more, and keeps what it compiled: at a path of its own each test would
/// pay that again. The path is one for this checkout of assay, so that the
/// tests of two checkouts can run at the same time.
Future<String> _copyOfFixture() async {
  final checkout = sha256.convert(utf8.encode(packageRoot())).toString();
  final copy = Directory(
    p.join(
      Directory.systemTemp.resolveSymbolicLinksSync(),
      'assay_gate_fixture_${checkout.substring(0, 12)}',
    ),
  );
  if (copy.existsSync()) copy.deleteSync(recursive: true);
  addTearDown(() => copy.deleteSync(recursive: true));

  final fixture = fixtureProject(_fixture);
  // The copy names by their absolute paths what the fixture names by paths
  // relative to itself.
  String absolute(String relative) =>
      p.normalize(p.join(fixture, p.joinAll(p.posix.split(relative))));
  const presets = '../../../../assay_lints';
  const variant = '../../../../../development_variants/core.yaml';
  final files = {
    'pubspec.yaml': (String text) =>
        text.replaceFirst('path: $presets', 'path: ${absolute(presets)}'),
    'analysis_options.yaml': (String text) =>
        text.replaceFirst('include: $variant', 'include: ${absolute(variant)}'),
    'lib/clean.dart': (String text) => text,
    'lib/untouched.dart': (String text) => text,
  };
  for (final MapEntry(key: file, value: adapted) in files.entries) {
    final from = File(p.join(fixture, p.joinAll(p.posix.split(file))));
    writeFile(copy.path, file, adapted(from.readAsStringSync()));
  }
  // Every package the fixture needs is one the workspace itself resolved.
  final resolution = await Process.run(Platform.resolvedExecutable, [
    'pub',
    'get',
    '--offline',
  ], workingDirectory: copy.path);
  if (resolution.exitCode != 0) {
    fail('The copy of $_fixture did not resolve:\n${resolution.stderr}');
  }
  return copy.path;
}

/// Runs `gate` with [arguments] in the project at [root], with the real
/// standard analysis command as the second engine.
Future<GateRunOutcome> _gate(String root, List<String> arguments) => runGate(
  root,
  arguments,
  setup: RunSetup(secondEngine: (rules) => SecondEngine(rules: rules)),
);

/// Runs the command-line program with [arguments] in the project at
/// [root], with the real standard analysis command as the second engine:
/// for the baseline commands and `check`.
Future<({int exitCode, String out, String err})> _program(
  String root,
  List<String> arguments,
) => runProgram(
  root,
  arguments,
  setup: RunSetup(secondEngine: (rules) => SecondEngine(rules: rules)),
);

/// The baseline file of the project at [root].
File _baselineFile(String root) => File(p.join(root, Baseline.fileName));

/// The entries of the baseline of the project at [root], each as
/// `<rule> <file>`.
List<String> _entriesOf(String root) => [
  for (final entry in Baseline.parse(
    _baselineFile(root).readAsStringSync(),
  ).entries)
    '${entry.rule} ${entry.file}',
];

/// What [result], a result as the JSON reporter writes it, says of each
/// violation: what the baseline holds of it, its rule and its file.
List<String> _baselineOfEach(Map<String, Object?>? result) => [
  for (final violation in result?['violations'] as List<Object?>? ?? const [])
    if (violation case {
      'rule': final String rule,
      'file': final String file,
      'baseline': final Object? baseline,
    })
      '$baseline $rule $file',
];

/// Writes the baseline of the project at [root] with an entry more, as a
/// shell command writes it, which no list of changes names: the entry of a violation
/// in `lib/clean.dart` that is not there, with no growth record.
void _addEntryByHand(String root) {
  final baseline = Baseline.parse(_baselineFile(root).readAsStringSync());
  _baselineFile(root).writeAsStringSync(
    Baseline(
      growth: baseline.growth,
      entries: [
        ...baseline.entries,
        BaselineEntry(
          fingerprint: Fingerprint(
            rule: 'avoid_non_null_assertion',
            file: 'lib/clean.dart',
            lineDigest: lineDigestOf('int one(int? value) => value!;'),
            ordinal: 0,
          ),
        ),
      ],
    ).toText(),
  );
}

/// The baseline file of a project as [text] holds it, without
/// the entries of [file]: what an edit that removes entries leaves.
String _withoutEntriesOf(String text, String file) {
  final baseline = Baseline.parse(text);
  return baseline
      .without(baseline.entries.where((entry) => entry.file == file))
      .toText();
}

/// Writes [content] to the file of the project at [root] at [file], and
/// records the touch in the change of the project.
void _writesInChange(String root, String file, String content) {
  writeFile(root, file, content);
  touched(root, file);
}

/// The source files of the project at [root] with what they hold: every
/// file outside `.dart_tool/`, the directory of the repository and the
/// lockfile that resolving the packages writes.
Map<String, String> _sourceOf(String root) => filesBelow(
  root,
  isLeftOut: (path) =>
      path.startsWith('.dart_tool/') ||
      path.startsWith('.git/') ||
      path == 'pubspec.lock',
);

void main() {
  group('gate --scope changed with both engines for real, in a project in '
      'no repository,', () {
    test('fails on a file of the list of changes with a blocking violation, '
        'passes once the file is fixed, and never judges the file with a '
        'blocking violation that the change did not touch', () async {
      final root = await _copyOfFixture();
      await startChange(root);
      _writesInChange(root, 'lib/feature.dart', assertion);

      final failing = await _gate(root, _ofChange(root));
      _writesInChange(root, 'lib/feature.dart', assertionFixed);
      final passing = await _gate(root, _ofChange(root));

      expect(failing.err, isEmpty);
      expect(failing.exitCode, 1);
      expect(
        failing.result,
        containsPair('failedBecause', ['blocking_violation']),
      );
      expect(filesOf(failing.result), ['lib/feature.dart judged changed']);
      expect(violationsOf(failing.result), [
        'blocking assay avoid_non_null_assertion lib/feature.dart:1:35',
      ]);
      expect(passing.exitCode, 0);
      expect(filesOf(passing.result), ['lib/feature.dart judged changed']);
      expect(violationsOf(passing.result), isEmpty);
    });

    test('fails on a changed file that does not compile and lists it as '
        'not judged: its compile error is reported once, and no violation '
        'in it', () async {
      final root = await _copyOfFixture();
      await startChange(root);
      _writesInChange(root, 'lib/feature.dart', '$doesNotCompile$assertion');

      final run = await _gate(root, _ofChange(root));

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(filesOf(run.result), ['lib/feature.dart not_judged changed']);
      expect(
        [
          for (final error
              in run.result?['compileErrors'] as List<Object?>? ?? const [])
            if (error case {
              'file': final String file,
              'code': final String code,
              'range': {'startLine': final int line},
            })
              '$code $file:$line',
        ],
        ['expected_token lib/feature.dart:2'],
      );
      expect(violationsOf(run.result), isEmpty);
    });

    test('fails on a blocking SDK lint in a changed file, and reports an '
        'advisory one without failing', () async {
      final root = await _copyOfFixture();
      await startChange(root);
      _writesInChange(root, 'lib/greeting.dart', _doubleQuotes);

      final advisory = await _gate(root, _ofChange(root));
      _writesInChange(root, 'lib/saving.dart', _unawaited);
      final blocking = await _gate(root, _ofChange(root));

      expect(advisory.exitCode, 0);
      expect(violationsOf(advisory.result), [
        'advisory sdk prefer_single_quotes lib/greeting.dart:1:18',
      ]);
      expect(blocking.exitCode, 1);
      expect(
        blocking.result,
        containsPair('failedBecause', ['blocking_violation']),
      );
      expect(violationsOf(blocking.result), [
        'advisory sdk prefer_single_quotes lib/greeting.dart:1:18',
        'blocking sdk unawaited_futures lib/saving.dart:4:3',
      ]);
    });

    test('lists a justified suppression that the change added as new and '
        'passes, and fails on one without a justification, which it lists '
        'as new as well', () async {
      const suppressed =
          '// ignore: assay/avoid_non_null_assertion\n'
          '$assertion';
      final root = await _copyOfFixture();
      await startChange(root);
      _writesInChange(
        root,
        'lib/justified.dart',
        '// The caller has checked the text.\n$suppressed',
      );

      final passing = await _gate(root, _ofChange(root));
      _writesInChange(root, 'lib/unjustified.dart', suppressed);
      final failing = await _gate(root, _ofChange(root));

      expect(passing.err, isEmpty);
      expect(passing.exitCode, 0);
      expect(violationsOf(passing.result), isEmpty);
      expect(passing.result?['suppressions'], [
        {
          'file': 'lib/justified.dart',
          'line': 2,
          'scope': 'line',
          'codes': ['assay/avoid_non_null_assertion'],
          'justified': true,
          'new': true,
        },
      ]);
      expect(passing.result?['summary'], containsPair('newSuppressions', 1));
      expect(failing.exitCode, 1);
      expect(
        failing.result,
        containsPair('failedBecause', ['blocking_violation']),
      );
      expect(violationsOf(failing.result), [
        'blocking assay suppression_requires_justification '
            'lib/unjustified.dart:1:1',
      ]);
      expect(failing.result?['summary'], containsPair('newSuppressions', 2));
    });

    test('lists a rule that was switched off after the mark was taken, '
        'observed, by which a violation of that rule fails nothing any '
        'more, and still passes', () async {
      final root = await _copyOfFixture();
      await startChange(root);
      _writesInChange(root, 'lib/feature.dart', assertion);

      final failing = await _gate(root, _ofChange(root));
      _writesInChange(root, _options, '${_optionsOf(root)}$_assertionOff');
      final passing = await _gate(root, _ofChange(root));

      expect(failing.exitCode, 1);
      expect(failing.result, containsPair('configurationChanges', isEmpty));
      expect(passing.err, isEmpty);
      expect(passing.exitCode, 0);
      expect(passing.result, containsPair('verdict', 'pass'));
      expect(violationsOf(passing.result), isEmpty);
      expect(passing.result?['configurationChanges'], [_assertionSwitchedOff]);
    });

    test('edits no source file: after a run that fails and one that '
        'passes, the source files of the project are as they were', () async {
      final root = await _copyOfFixture();
      await startChange(root);
      _writesInChange(root, 'lib/feature.dart', '$assertion$_doubleQuotes');
      final before = _sourceOf(root);

      final failing = await _gate(root, _ofChange(root));
      final project = await _gate(root, ['--reporter', 'json']);

      expect(failing.exitCode, 1);
      expect(project.exitCode, 1);
      expect(_sourceOf(root), before);
      expect(before.keys, contains('lib/feature.dart'));
    });
  });

  group('gate --scope changed with both engines for real, in a project in '
      'a throwaway repository,', () {
    test('fails on a file that differs from the commit of the mark and has a '
        'blocking violation, passes once the file is fixed, and never '
        'judges the committed file with a blocking violation', () async {
      final root = await _copyOfFixture();
      writeFile(root, '.gitignore', '.dart_tool/\n');
      final repository = ThrowawayRepository.at(root)..commit();
      // The mark is taken with what is checked out.
      await startChange(root);
      final before = await _gate(root, _ofChange(root));
      repository.write('lib/clean.dart', assertion);

      final failing = await _gate(root, _ofChange(root));
      repository.write('lib/clean.dart', assertionFixed);
      final passing = await _gate(root, _ofChange(root));

      expect(before.exitCode, 0);
      expect(filesOf(before.result), isEmpty);
      expect(failing.err, isEmpty);
      expect(failing.exitCode, 1);
      expect(filesOf(failing.result), ['lib/clean.dart judged changed']);
      expect(violationsOf(failing.result), [
        'blocking assay avoid_non_null_assertion lib/clean.dart:1:35',
      ]);
      expect(passing.exitCode, 0);
      expect(filesOf(passing.result), ['lib/clean.dart judged changed']);
      expect(violationsOf(passing.result), isEmpty);
    });

    test('lists a rule that was switched off since the commit of the mark, '
        'also once the change has committed the options file, and still '
        'passes', () async {
      final root = await _copyOfFixture();
      writeFile(root, '.gitignore', '.dart_tool/\n');
      final repository = ThrowawayRepository.at(root)..commit();
      await startChange(root);
      repository.write('lib/clean.dart', assertion);

      final failing = await _gate(root, _ofChange(root));
      repository
        ..write(_options, '${_optionsOf(root)}$_assertionOff')
        ..commit('A commit of the change');
      final passing = await _gate(root, _ofChange(root));

      expect(failing.exitCode, 1);
      expect(failing.result, containsPair('configurationChanges', isEmpty));
      expect(passing.err, isEmpty);
      expect(passing.exitCode, 0);
      expect(passing.result, containsPair('verdict', 'pass'));
      expect(violationsOf(passing.result), isEmpty);
      expect(passing.result?['configurationChanges'], [_assertionSwitchedOff]);
    });
  });

  group('gate --scope project with both engines for real', () {
    test('judges the file that no change touched too, and every '
        'violation of both engines in the project', () async {
      final root = await _copyOfFixture();
      writeFile(root, 'lib/greeting.dart', _doubleQuotes);
      writeFile(root, 'lib/saving.dart', _unawaited);

      final run = await _gate(root, [
        '--scope',
        'project',
        '--reporter',
        'json',
      ]);

      expect(run.err, isEmpty);
      expect(run.exitCode, 1);
      expect(run.result, containsPair('scope', 'project'));
      expect(run.result, containsPair('failedBecause', ['blocking_violation']));
      expect(filesOf(run.result), [
        'lib/clean.dart judged',
        'lib/greeting.dart judged',
        'lib/saving.dart judged',
        'lib/untouched.dart judged',
      ]);
      expect(violationsOf(run.result), [
        'advisory sdk prefer_single_quotes lib/greeting.dart:1:18',
        'blocking sdk unawaited_futures lib/saving.dart:4:3',
        'blocking assay avoid_non_null_assertion lib/untouched.dart:1:35',
      ]);
      expect(
        fullReportOf(root, '.dart_tool/assay/reports/gate-project.txt'),
        allOf(
          startsWith('+- assay gate -'),
          contains('| Preset  core (development variant) '),
          contains('| Rules   11 '),
          contains('| Files   4 in the whole project '),
        ),
      );
    });
  });

  group('the baseline with both engines for real:', () {
    test('baseline update --add records the standing violations of both '
        'engines, a blocking SDK lint among them; gate --scope project '
        'then passes with every one of them known, and check, which does '
        'not see SDK lints, removes none of the entries', () async {
      final root = await _copyOfFixture();
      writeFile(root, 'lib/greeting.dart', _doubleQuotes);
      writeFile(root, 'lib/saving.dart', _unawaited);

      final added = await _program(root, ['baseline', 'update', '--add']);
      final recorded = _baselineFile(root).readAsStringSync();
      final checked = await _program(root, ['check']);
      final afterCheck = _baselineFile(root).readAsStringSync();
      final run = await _gate(root, ['--reporter', 'json']);

      expect(added.err, isEmpty);
      expect(added.exitCode, 0);
      expect(_entriesOf(root), [
        'prefer_single_quotes lib/greeting.dart',
        'unawaited_futures lib/saving.dart',
        'avoid_non_null_assertion lib/untouched.dart',
      ]);
      expect(checked.exitCode, 0);
      expect(afterCheck, recorded);
      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(run.result, containsPair('verdict', 'pass'));
      expect(_baselineOfEach(run.result), [
        'known prefer_single_quotes lib/greeting.dart',
        'known unawaited_futures lib/saving.dart',
        'known avoid_non_null_assertion lib/untouched.dart',
      ]);
      expect(run.result?['baseline'], {
        'file': 'assay_baseline.json',
        'size': 3,
        'removedNow': 0,
        'growth': [
          {'seq': 1, 'at': '2026-11-22T10:00:00Z', 'added': 3},
        ],
      });
      expect(_baselineFile(root).readAsStringSync(), recorded);
    });

    test('gate --scope project fails on a blocking violation that is not '
        'in the baseline, removes the entry of an SDK lint that is fixed '
        'as it runs, and prints the size of the baseline, what it removed '
        'and the growth records', () async {
      final root = await _copyOfFixture();
      writeFile(root, 'lib/saving.dart', _unawaited);
      await _program(root, ['baseline', 'update', '--add']);
      writeFile(
        root,
        'lib/saving.dart',
        _unawaited.replaceFirst('  save();', '  await save();'),
      );
      writeFile(root, 'lib/feature.dart', assertion);

      final failing = await _gate(root, ['--reporter', 'json']);
      writeFile(root, 'lib/feature.dart', assertionFixed);
      final passing = await _gate(root, const []);

      expect(failing.exitCode, 1);
      expect(
        failing.result,
        containsPair('failedBecause', ['blocking_violation']),
      );
      expect(_baselineOfEach(failing.result), [
        'new avoid_non_null_assertion lib/feature.dart',
        'known avoid_non_null_assertion lib/untouched.dart',
      ]);
      expect(failing.result?['baseline'], containsPair('removedNow', 1));
      expect(_entriesOf(root), ['avoid_non_null_assertion lib/untouched.dart']);
      expect(passing.exitCode, 0);
      expect(
        boxesIn(passing.out).firstWhere((box) => box.title == 'Baseline').right,
        '1 entry',
      );
      expect(rowsOfBox(passing.out, 'Baseline'), [
        'Removed in this run  none',
        '',
        'Growth record  Time                  Added',
        '-' * 42,
        '            1  2026-11-22T10:00:00Z      2',
      ]);
      expect(
        rowsOfBox(passing.out, 'ok PASS').first,
        '0 blocking * 0 advisory * 0 of 4 files * 1 in the baseline',
      );
    });

    test('on a change in a throwaway repository, against the baseline '
        'file at the commit of the mark: growth through baseline update --add '
        'fails, growth by an edit of the file fails, removal passes, and '
        'a known violation in a changed file fails with the note', () async {
      final root = await _copyOfFixture();
      writeFile(root, '.gitignore', '.dart_tool/\n');
      writeFile(root, 'lib/saving.dart', _unawaited);
      await _program(root, ['baseline', 'update', '--add']);
      final adopted = _baselineFile(root).readAsStringSync();
      // A violation that came after the baseline, and before the mark.
      writeFile(root, 'lib/legacy.dart', assertion);
      final repository = ThrowawayRepository.at(root)..commit();
      await startChange(root);

      await _program(root, ['baseline', 'update', '--add']);
      final grownByCommand = await _gate(root, _ofChange(root));
      repository.write(Baseline.fileName, adopted);
      _addEntryByHand(root);
      final grownByEdit = await _gate(root, _ofChange(root));
      repository.write(
        Baseline.fileName,
        _withoutEntriesOf(adopted, 'lib/saving.dart'),
      );
      final shrunk = await _gate(root, _ofChange(root));
      repository.write('lib/untouched.dart', '$assertion\nint two() => 2;\n');
      final known = await _gate(root, _ofChange(root));

      expect(grownByCommand.err, isEmpty);
      expect(grownByCommand.exitCode, 1);
      expect(
        grownByCommand.result,
        containsPair('failedBecause', ['baseline_growth']),
      );
      expect(grownByEdit.exitCode, 1);
      expect(
        grownByEdit.result,
        containsPair('failedBecause', ['baseline_growth']),
      );
      expect(shrunk.exitCode, 0);
      expect(shrunk.result, containsPair('failedBecause', isEmpty));
      expect(known.exitCode, 1);
      expect(
        known.result,
        containsPair('failedBecause', ['blocking_violation']),
      );
    });

    test('on a change in no repository, against the baseline mark: a '
        'baseline file rewritten outside the list fails, '
        'growth through baseline update --add fails, removal passes, and '
        'a known SDK lint in a changed file fails with the note', () async {
      final root = await _copyOfFixture();
      writeFile(root, 'lib/saving.dart', _unawaited);
      await _program(root, ['baseline', 'update', '--add']);
      final adopted = _baselineFile(root).readAsStringSync();
      // A violation that came after the baseline, and before the mark.
      writeFile(root, 'lib/legacy.dart', assertion);
      // The mark is taken here, with its baseline mark.
      await startChange(root);

      _addEntryByHand(root);
      final rewritten = await _gate(root, _ofChange(root));
      writeFile(root, Baseline.fileName, adopted);
      await _program(root, ['baseline', 'update', '--add']);
      final grownByCommand = await _gate(root, _ofChange(root));
      writeFile(
        root,
        Baseline.fileName,
        _withoutEntriesOf(adopted, 'lib/untouched.dart'),
      );
      final shrunk = await _gate(root, _ofChange(root));
      _writesInChange(
        root,
        'lib/saving.dart',
        '$_unawaited\nint two() => 2;\n',
      );
      final known = await _gate(root, _ofChange(root));

      expect(rewritten.err, isEmpty);
      expect(rewritten.exitCode, 1);
      expect(
        rewritten.result,
        containsPair('failedBecause', ['baseline_growth']),
      );
      expect(grownByCommand.exitCode, 1);
      expect(
        grownByCommand.result,
        containsPair('failedBecause', ['baseline_growth']),
      );
      expect(shrunk.exitCode, 0);
      expect(shrunk.result, containsPair('failedBecause', isEmpty));
      expect(known.exitCode, 1);
      expect(
        known.result,
        containsPair('failedBecause', ['blocking_violation']),
      );
    });
  });
}
