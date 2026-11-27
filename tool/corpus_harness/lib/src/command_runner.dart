import 'dart:io';

import 'package:analyzer/file_system/file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:args/command_runner.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/corpus_reader.dart';
import 'package:corpus_harness/src/corpus_state.dart';
import 'package:corpus_harness/src/measure.dart';
import 'package:corpus_harness/src/measurement.dart';
import 'package:corpus_harness/src/measurement_table.dart';
import 'package:corpus_harness/src/sample_judge.dart';
import 'package:corpus_harness/src/sdk_lint_judge.dart';
import 'package:corpus_harness/src/strict_sdk_part.dart';
import 'package:path/path.dart' as p;

/// The exit codes of the corpus harness.
abstract final class HarnessExitCodes {
  /// The corpus is valid, and the measurement table is written when one was
  /// asked for.
  static const done = 0;

  /// The corpus is not valid. Nothing is measured.
  static const corpusNotValid = 1;

  /// The harness was used wrongly.
  static const usageError = 2;

  /// The harness could not run.
  static const couldNotRun = 3;
}

/// Runs the corpus harness with [arguments] in [environment] and returns
/// its exit code.
Future<int> runCorpusHarness(
  List<String> arguments,
  HarnessEnvironment environment,
) async {
  final err = environment.err;
  try {
    return await _Runner(_Harness(environment)).run(arguments) ??
        HarnessExitCodes.done;
  } on UsageException catch (exception) {
    err
      ..writeln(exception.message)
      ..writeln()
      ..writeln(exception.usage);
    return HarnessExitCodes.usageError;
  } on Object catch (error) {
    err.writeln('The corpus harness could not run: $error');
    return HarnessExitCodes.couldNotRun;
  }
}

/// What the corpus harness is run with: where it runs and where it writes,
/// the rules it measures, its clock, the file system the corpus is on and
/// how it runs the standard analysis command.
final class HarnessEnvironment {
  /// Creates the environment of one run of the harness in
  /// [workingDirectory], which writes to [out] and [err].
  ///
  /// Unless given, the [rules] are assay's rule registry, [today] is the
  /// clock of the machine, [resourceProvider] is the disk and
  /// [standardAnalysis] starts the standard analysis command as a new
  /// process of the operating system.
  HarnessEnvironment({
    required this.workingDirectory,
    required this.out,
    required this.err,
    RuleRegistry? rules,
    this.today = DateTime.now,
    ResourceProvider? resourceProvider,
    this.standardAnalysis,
  }) : rules = rules ?? ruleRegistry,
       resourceProvider = resourceProvider ?? PhysicalResourceProvider.INSTANCE;

  /// The directory the harness runs in: the repository root, which a corpus
  /// directory given as a relative path is relative to.
  final String workingDirectory;

  /// Standard output.
  final StringSink out;

  /// Standard error.
  final StringSink err;

  /// The rules the harness measures.
  final RuleRegistry rules;

  /// Gives the day of a measurement run.
  final DateTime Function() today;

  /// The file system the corpus is on.
  final ResourceProvider resourceProvider;

  /// What runs the standard analysis command, which judges the blocking SDK
  /// lints, or `null` for a new process of the operating system.
  final ProgramRunner? standardAnalysis;
}

/// The harness in its environment: what its commands ask of it.
final class _Harness {
  _Harness(HarnessEnvironment environment)
    : workingDirectory = environment.workingDirectory,
      out = environment.out,
      err = environment.err,
      rules = environment.rules,
      today = environment.today,
      provider = environment.resourceProvider,
      standardAnalysis = environment.standardAnalysis;

  final String workingDirectory;
  final StringSink out;
  final StringSink err;
  final RuleRegistry rules;
  final DateTime Function() today;
  final ResourceProvider provider;
  final ProgramRunner? standardAnalysis;

  /// The SDK part of the strict preset, which names the blocking SDK lints
  /// that are measured beside the rules.
  late final StrictSdkPart sdkPart = StrictSdkPart.ofTheWorkspace();

  /// What the measurement measures: every rule of [rules], each with its
  /// tier, and every blocking SDK lint, as a rule of the blocking tier.
  List<MeasuredRule> get measured => [
    for (final rule in rules.rules)
      MeasuredRule(name: rule.name, tier: rule.tier),
    for (final lint in sdkPart.blockingLints)
      MeasuredRule(
        name: lint,
        tier: Tier.blocking,
        source: ViolationSource.sdk,
      ),
  ];

  p.Context get _context => provider.pathContext;

  /// The absolute path of the corpus directory given as [corpus].
  String rootOf(String corpus) =>
      _context.normalize(_context.join(workingDirectory, corpus));

  /// The corpus directory given as [corpus], as a table names it.
  String nameOf(String corpus) =>
      p.posix.joinAll(_context.split(_context.normalize(corpus)));

  /// Reads the corpus at [root]. When it is not valid, writes every problem
  /// and returns `null`.
  Corpus? validCorpusAt(String root, String name) {
    if (!provider.getFolder(root).exists) {
      throw StateError('There is no directory $root.');
    }
    final reading = readCorpus(
      root,
      ruleNames: [for (final rule in rules.rules) rule.name],
      sdkLintNames: sdkPart.blockingLints,
      resourceProvider: provider,
    );
    if (reading.isValid) return reading.corpus;
    for (final problem in reading.problems) {
      err.writeln('$name/${problem.path}: ${problem.message}');
    }
    final count = reading.problems.length;
    err.writeln(
      'The corpus is not valid: $count ${count == 1 ? 'problem' : 'problems'}.',
    );
    return null;
  }
}

final class _Runner extends CommandRunner<int> {
  _Runner(this._harness)
    : super(
        'dart run corpus_harness:corpus',
        'Validates the corpus and measures every rule of assay, and every '
            'blocking SDK lint, on it.',
      ) {
    addCommand(_ValidateCommand(_harness));
    addCommand(_MeasureCommand(_harness));
  }

  final _Harness _harness;

  @override
  void printUsage() => _harness.out.writeln(usage);
}

abstract base class _CorpusCommand extends Command<int> {
  _CorpusCommand(this.harness) {
    argParser.addOption(
      'corpus',
      help: 'The corpus directory.',
      valueHelp: 'directory',
      defaultsTo: 'corpus',
    );
  }

  final _Harness harness;

  String get corpus => argResults?.option('corpus') ?? 'corpus';

  @override
  void printUsage() => harness.out.writeln(usage);
}

final class _ValidateCommand extends _CorpusCommand {
  _ValidateCommand(super.harness);

  @override
  String get name => 'validate';

  @override
  String get description =>
      'Validates the corpus: its layout, the required fields of every '
      'record, and its references to tasks, files, lines and defect classes.';

  @override
  Future<int> run() async {
    final valid = harness.validCorpusAt(
      harness.rootOf(corpus),
      harness.nameOf(corpus),
    );
    if (valid == null) return HarnessExitCodes.corpusNotValid;
    harness.out.writeln(
      'The corpus is valid: ${valid.tasks.length} corpus tasks, '
      '${valid.samples.length} corpus samples.',
    );
    return HarnessExitCodes.done;
  }
}

final class _MeasureCommand extends _CorpusCommand {
  _MeasureCommand(super.harness);

  @override
  String get name => 'measure';

  @override
  String get description =>
      "Judges every corpus sample with assay's engine, and with the "
      'standard analysis command for the blocking SDK lints, and writes the '
      'measurement table: per rule its reports, false-positive rate, catch '
      'rate and ship gate, and every report that lacks an adjudication.';

  @override
  Future<int> run() async {
    final root = harness.rootOf(corpus);
    final name = harness.nameOf(corpus);
    final valid = harness.validCorpusAt(root, name);
    if (valid == null) {
      harness.err.writeln('Nothing is measured.');
      return HarnessExitCodes.corpusNotValid;
    }

    final measurement = await _measured(valid, root);
    final state = corpusStateOf(root, resourceProvider: harness.provider);
    final date = _day(harness.today());
    final table = renderMeasurementTable(
      measurement,
      MeasurementRun(
        assayVersion: assayVersion,
        dartVersion: Platform.version.split(' ').first,
        corpusState: state,
        corpusName: name,
        date: date,
        corpusTasks: valid.tasks.length,
      ),
    );
    final fileName = '$date-${state.substring(0, _stateInFileName)}.md';
    _write(table, root, fileName);

    harness.out
      ..write(table)
      ..writeln()
      ..writeln(
        'Written to $name/${CorpusLayout.measurements}/$fileName. '
        '${measurement.pending.length} reports lack an adjudication.',
      );
    return HarnessExitCodes.done;
  }

  /// Judges every sample of [corpus], the corpus at the directory [root],
  /// and measures every rule and every blocking SDK lint on them.
  ///
  /// The standard analysis command judges the files that assay's engine
  /// judged, with the Dart SDK that runs the harness.
  Future<CorpusMeasurement> _measured(Corpus corpus, String root) async {
    final sdkLints = SdkLintJudging(
      sdkPart: harness.sdkPart,
      engine: SecondEngine(rules: harness.rules, run: harness.standardAnalysis),
    );
    final judged = [
      for (final sample in corpus.samples)
        await sdkLints.judge(
          await judgeSample(
            sample,
            corpusRoot: root,
            rules: harness.rules,
            resourceProvider: harness.provider,
          ),
          corpusRoot: root,
        ),
    ];
    return measure(
      rules: harness.measured,
      defectClasses: corpus.defectClasses,
      samples: judged,
    );
  }

  /// Writes [table] to the file named [fileName] among the measurements of
  /// the corpus at the directory [root].
  void _write(String table, String root, String fileName) {
    final context = harness.provider.pathContext;
    final folder = context.join(root, CorpusLayout.measurements);
    harness.provider.getFolder(folder).create();
    harness.provider
        .getFile(context.join(folder, fileName))
        .writeAsStringSync(table);
  }

  /// How many characters of the corpus state the name of a measurement
  /// file carries: enough to tell the state by.
  static const _stateInFileName = 12;

  static const _digitsOfAYear = 4;

  static String _day(DateTime time) =>
      '${'${time.year}'.padLeft(_digitsOfAYear, '0')}-'
      '${'${time.month}'.padLeft(2, '0')}-'
      '${'${time.day}'.padLeft(2, '0')}';
}
