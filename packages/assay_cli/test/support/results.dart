/// Results built by hand, for the tests of the reporters.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';

/// A result of `check` with the parts given, and nothing else.
AssayResult resultOf({
  ResultScope scope = ResultScope.project,
  String? preset,
  bool presetIsDevelopmentVariant = false,
  List<String> rulesOn = const [],
  List<String> rulesOff = const [],
  List<ResultConfigurationError> configurationErrors = const [],
  List<ResultFile> files = const [],
  List<CompileError> compileErrors = const [],
  List<ResultViolation> violations = const [],
  List<ResultViolation> hiddenViolations = const [],
  List<ResultSuppression> suppressions = const [],
  ResultBaseline? baseline,
}) => AssayResult(
  command: 'check',
  scope: scope,
  configuration: ResultConfiguration(
    optionsFile: 'analysis_options.yaml',
    preset: preset,
    presetIsDevelopmentVariant: presetIsDevelopmentVariant,
    rulesOn: rulesOn,
    rulesOff: rulesOff,
    errors: configurationErrors,
  ),
  files: files,
  compileErrors: compileErrors,
  violations: violations,
  hiddenViolations: hiddenViolations,
  suppressions: suppressions,
  baseline: baseline,
);

/// A result of `check` against a baseline: a blocking violation the
/// baseline does not hold, in `lib/new.dart`, and a blocking and an advisory
/// one that it holds, in `lib/old.dart`. The baseline has four entries left
/// after the run removed one, and two growth records.
AssayResult resultAgainstBaseline() {
  ResultViolation violation(
    String file,
    int line,
    String rule,
    Tier tier,
    String message,
    String howToFix,
  ) => ResultViolation(
    rule: rule,
    source: ViolationSource.assay,
    tier: tier,
    file: file,
    range: rangeAt(line, 9, 16),
    message: message,
    howToFix: howToFix,
    fingerprint: Fingerprint(
      rule: rule,
      file: file,
      lineDigest: 'the line $line',
      ordinal: 0,
    ),
  );
  final added = violation(
    'lib/new.dart',
    12,
    'avoid_dynamic',
    Tier.blocking,
    'The type is dynamic.',
    'Name the type.',
  );
  final knownBlocking = violation(
    'lib/old.dart',
    12,
    'avoid_dynamic',
    Tier.blocking,
    'The type is dynamic.',
    'Name the type.',
  );
  final knownAdvisory = violation(
    'lib/old.dart',
    40,
    'max_function_length',
    Tier.advisory,
    'The function is 72 lines long; the limit is 60.',
    'Split the function.',
  );
  return resultOf(
    preset: 'core',
    rulesOn: const ['avoid_dynamic', 'max_function_length'],
    files: const [
      ResultFile(path: 'lib/new.dart', status: FileStatus.judged),
      ResultFile(path: 'lib/old.dart', status: FileStatus.judged),
    ],
    violations: [added, knownBlocking, knownAdvisory],
    baseline: ResultBaseline(
      file: 'assay_baseline.json',
      size: 4,
      removedNow: 1,
      growth: [
        BaselineGrowthRecord(
          seq: 1,
          at: DateTime.utc(2026, 11, 20, 12),
          added: 4,
        ),
        BaselineGrowthRecord(
          seq: 2,
          at: DateTime.utc(2026, 11, 22, 9, 30),
          added: 1,
        ),
      ],
      known: [knownBlocking.fingerprint, knownAdvisory.fingerprint],
    ),
  );
}

/// A range on one line.
ViolationRange rangeAt(int line, int startColumn, int endColumn) =>
    ViolationRange(
      startLine: line,
      startColumn: startColumn,
      endLine: line,
      endColumn: endColumn,
    );

/// A result that has at least one of everything a result can hold: a judged
/// file and one that is not judged, a compile error, a blocking and an
/// advisory violation, a violation that a suppression hides, a suppression
/// for one location and one for a file, a rule that is switched off and a
/// configuration error.
///
/// The engine builds no such result, because it judges nothing when the
/// configuration is in error. A reporter writes it all the same.
AssayResult resultWithEverything() => resultOf(
  scope: ResultScope.paths,
  preset: 'core',
  rulesOff: ['avoid_late'],
  configurationErrors: const [
    ResultConfigurationError(
      file: 'analysis_options.yaml',
      key: 'assay.rules.avoid_dynamic.max',
      message: 'The rule `avoid_dynamic` has no rule parameter named `max`.',
    ),
    ResultConfigurationError(
      file: 'options/shared.yaml',
      key: null,
      message: 'The options file is not a map.',
    ),
  ],
  files: const [
    ResultFile(path: 'lib/a.dart', status: FileStatus.judged),
    ResultFile(path: 'lib/broken.dart', status: FileStatus.notJudged),
  ],
  compileErrors: [
    CompileError(
      file: 'lib/broken.dart',
      range: rangeAt(3, 15, 22),
      code: 'invalid_assignment',
      message: "A value of type 'String' can't be assigned.",
    ),
  ],
  violations: [
    ResultViolation(
      rule: 'avoid_dynamic',
      source: ViolationSource.assay,
      tier: Tier.blocking,
      file: 'lib/a.dart',
      range: rangeAt(12, 9, 16),
      message: 'The type is dynamic.',
      howToFix: 'Name the type.',
      fingerprint: Fingerprint(
        rule: 'avoid_dynamic',
        file: 'lib/a.dart',
        lineDigest:
            '5c4698b230872a53fd6349084df7788ae56925394985a383c958413040a6a2de',
        ordinal: 0,
      ),
    ),
    ResultViolation(
      rule: 'max_file_length',
      source: ViolationSource.assay,
      tier: Tier.advisory,
      file: 'lib/a.dart',
      range: rangeAt(1, 1, 1),
      message: 'The file is too long.',
      howToFix: 'Split the file.',
      fingerprint: Fingerprint(
        rule: 'max_file_length',
        file: 'lib/a.dart',
        lineDigest:
            'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
        ordinal: 0,
      ),
    ),
  ],
  hiddenViolations: [
    ResultViolation(
      rule: 'avoid_dynamic',
      source: ViolationSource.assay,
      tier: Tier.blocking,
      file: 'lib/a.dart',
      range: rangeAt(30, 3, 10),
      message: 'The type is dynamic.',
      howToFix: 'Name the type.',
      fingerprint: Fingerprint(
        rule: 'avoid_dynamic',
        file: 'lib/a.dart',
        lineDigest:
            '5aaeb31f1575329ef44c25ff5857af1f632c47aa128f940561fabcd80a78c1e0',
        ordinal: 0,
      ),
    ),
  ],
  suppressions: const [
    ResultSuppression(
      file: 'lib/a.dart',
      suppression: Suppression(
        line: 2,
        column: 1,
        scope: SuppressionScope.file,
        appliesToLine: null,
        codes: ['assay/avoid_late', 'unused_import'],
        isJustified: true,
      ),
    ),
    ResultSuppression(
      file: 'lib/a.dart',
      suppression: Suppression(
        line: 29,
        column: 3,
        scope: SuppressionScope.line,
        appliesToLine: 30,
        codes: ['assay/avoid_dynamic'],
        isJustified: false,
      ),
    ),
  ],
);
