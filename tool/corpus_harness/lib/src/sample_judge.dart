import 'package:analyzer/file_system/file_system.dart';
import 'package:analyzer/file_system/overlay_file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/measurement.dart';
import 'package:path/path.dart' as p;

/// The configuration every corpus sample is judged under, whatever its own
/// options file says about rules: every rule of [rules] on, each with its
/// default rule parameters, and assay's default excluded paths.
///
/// It is read from no options file. No preset holds every rule of a rule
/// registry, and only a preset carries the rule map that an options file
/// can set; the measurement states its configuration itself. [optionsFile]
/// is the address of the root options file of the sample's package, which
/// the excluded paths are relative to.
///
/// One thing is taken from the sample: [analyzerExclude], what its own
/// options files exclude from analysis. A file the sample excludes, such as
/// generated code, is not judged and gives no report.
///
/// The cross-file checks, the asset checks and the project-file checks are
/// configured as by default, and none of them runs: a sample is judged by
/// assay's engine alone, which runs no check of the whole project, so the
/// corpus measures the rules and no result of the whole project, duplicated
/// code among them.
Configuration measurementConfiguration(
  RuleRegistry rules, {
  required Uri optionsFile,
  List<AnalyzerExcludePattern> analyzerExclude = const [],
}) => Configuration(
  optionsFile: optionsFile,
  preset: null,
  ruleMapFile: null,
  exclude: const ConfiguredValue(defaultExcludePatterns, null),
  analyzerExclude: analyzerExclude,
  rules: [
    for (final rule in rules.rules)
      RuleConfiguration(
        name: rule.name,
        state: const ConfiguredValue(RuleState.on, null),
        parameters: RuleParameters(rule.parameterSchema),
        parameterValues: {
          for (final parameter in rule.parameterSchema.parameters)
            parameter.name: ConfiguredValue(parameter.defaultValue, null),
        },
      ),
  ],
  crossFileChecks: [
    for (final check in CrossFileCheck.values)
      CrossFileCheckConfiguration.byDefault(check),
  ],
  assetChecks: [
    for (final check in AssetCheck.values)
      AssetCheckConfiguration.byDefault(check),
  ],
  projectFileChecks: [
    for (final check in ProjectFileCheck.values)
      ProjectFileCheckConfiguration.byDefault(check),
  ],
  errors: const [],
);

/// Judges the corpus sample [sample] of the corpus at the directory
/// [corpusRoot] with assay's engine and [rules], and returns its reports and
/// the files that are not judged.
///
/// The sample's package is judged where it is and nothing in it is written.
/// What the sample's own options files exclude from analysis is not judged.
/// Its files are resolved as the analyzer resolves them, so a package with
/// dependencies needs them fetched first.
Future<JudgedSample> judgeSample(
  CorpusSample sample, {
  required String corpusRoot,
  required RuleRegistry rules,
  ResourceProvider? resourceProvider,
}) async {
  final base = resourceProvider ?? PhysicalResourceProvider.INSTANCE;
  final context = base.pathContext;
  final root = context.joinAll([
    context.normalize(context.absolute(corpusRoot)),
    ...p.posix.split(sample.directory),
    CorpusLayout.package,
  ]);

  // The analyzer applies the nearest options file at or above a directory.
  // A package that has none would get the one of the repository the corpus
  // is in, which excludes the corpus from analysis. An empty options file,
  // held in memory, stands in for the one the package lacks.
  final provider = OverlayResourceProvider(base);
  final optionsFile = context.join(root, Project.optionsFileName);
  if (!base.getFile(optionsFile).exists) {
    provider.setOverlay(optionsFile, content: '', modificationStamp: 0);
  }

  final project = Project(root, resourceProvider: provider);
  try {
    // The sample's own options files are read for what they exclude from
    // analysis, and for nothing else: what they say about rules is left
    // aside, and so is every configuration error in them.
    final configuration = measurementConfiguration(
      rules,
      optionsFile: context.toUri(project.optionsFile),
      analyzerExclude: project.readConfiguration(rules).analyzerExclude,
    );
    // A rule is measured on what it finds itself, also where the SDK that
    // runs the measurement reports the same defect and the rule would leave
    // the place to it.
    final result = await Engine(
      rules: rules,
      sdk: null,
    ).judge(project, configuration, command: const JudgingCommand('measure'));

    return _judged(sample, result, project, provider);
  } finally {
    await project.dispose();
  }
}

/// What [result], the result of judging the package of [sample] as the
/// project [project], holds for the measurement: every violation as a
/// report, and every file that is not judged with its first compile error.
/// The text of a reported line is read from [provider].
JudgedSample _judged(
  CorpusSample sample,
  AssayResult result,
  Project project,
  ResourceProvider provider,
) {
  final firstErrors = <String, String>{};
  for (final error in result.compileErrors) {
    firstErrors.putIfAbsent(
      error.file,
      () => 'line ${error.range.startLine}: ${error.message}',
    );
  }
  return JudgedSample(
    sample: sample,
    reports: [
      for (final violation in result.violations)
        Report(
          rule: violation.rule,
          file: violation.file,
          line: violation.range.startLine,
          column: violation.range.startColumn,
          endLine: violation.range.endLine,
          text: _lineOf(
            provider,
            project.absolutePath(violation.file),
            violation.range.startLine,
          ),
          fingerprint: violation.fingerprint.published,
        ),
    ],
    notJudged: [
      for (final file in result.files)
        if (file.status == FileStatus.notJudged)
          NotJudgedFile(
            file: file.path,
            firstError: firstErrors[file.path] ?? 'It does not compile.',
          ),
    ],
  );
}

/// The text of the one-based [line] of the file at [path], with each run of
/// whitespace collapsed to one space.
String _lineOf(ResourceProvider provider, String path, int line) {
  final lines = provider.getFile(path).readAsStringSync().split('\n');
  return line < 1 || line > lines.length ? '' : normalisedLine(lines[line - 1]);
}
