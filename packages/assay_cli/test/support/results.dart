/// Results built by hand, for the tests of the reporters.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';

import 'violations.dart';

/// The parts of a result of `check` built by hand: what is not given is
/// empty, and the configuration adopts no preset.
final class ResultParts {
  /// Creates the parts of a result.
  const ResultParts({
    this.scope = ResultScope.project,
    this.preset,
    this.presetIsDevelopmentVariant = false,
    this.rulesOn = const [],
    this.rulesOff = const [],
    this.configurationErrors = const [],
    this.files = const [],
    this.compileErrors = const [],
    this.violations = const [],
    this.hiddenViolations = const [],
    this.suppressions = const [],
    this.baseline,
  });

  /// What the judgement covers.
  final ResultScope scope;

  /// The name of the adopted preset.
  final String? preset;

  /// Whether the adopted preset is a development variant.
  final bool presetIsDevelopmentVariant;

  /// The names of the rules that are on, and of those switched off.
  final List<String> rulesOn;
  final List<String> rulesOff;

  /// The configuration errors.
  final List<ResultConfigurationError> configurationErrors;

  /// The files, the compile errors, the violations, those a suppression
  /// hides, and the suppressions.
  final List<ResultFile> files;
  final List<CompileError> compileErrors;
  final List<ResultViolation> violations;
  final List<ResultViolation> hiddenViolations;
  final List<ResultSuppression> suppressions;

  /// What the baseline says of the result.
  final ResultBaseline? baseline;

  /// The result of `check` with these parts, and nothing else.
  AssayResult get result => AssayResult(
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
}

/// A result of `check` against a baseline: a blocking violation the
/// baseline does not hold, in `lib/new.dart`, and a blocking and an advisory
/// one that it holds, in `lib/old.dart`. The baseline has four entries left
/// after the run removed one, and two growth records.
AssayResult resultAgainstBaseline() {
  final added = violationIn('lib/new.dart');
  final knownBlocking = violationIn('lib/old.dart');
  final knownAdvisory = violationIn(
    'lib/old.dart',
    line: 40,
    of: const Reported.advisory(),
  );
  return ResultParts(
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
  ).result;
}

/// A result of `check` with two results of the cross-file check
/// `duplicated_code`, each with the other copies of its code as its related
/// places: the one in `lib/a.dart` names two, in `lib/b.dart` and in
/// `lib/c.dart`, the one in `lib/b.dart` names one, in `lib/a.dart`. A
/// blocking violation in `lib/c.dart` comes after them, with none.
AssayResult resultWithRelatedPlaces() => ResultParts(
  files: const [
    ResultFile(path: 'lib/a.dart', status: FileStatus.judged),
    ResultFile(path: 'lib/b.dart', status: FileStatus.judged),
    ResultFile(path: 'lib/c.dart', status: FileStatus.judged),
  ],
  violations: [
    duplicatedIn(
      'lib/a.dart',
      copies: [placeIn('lib/b.dart', line: 20), placeIn('lib/c.dart')],
    ),
    duplicatedIn(
      'lib/b.dart',
      line: 20,
      copies: [placeIn('lib/a.dart', line: 5)],
    ),
    violationIn('lib/c.dart', line: 40),
  ],
).result;

/// The security class of a certificate check switched off, which
/// [resultWithSecurityClasses] gives its blocking rule of security.
const certificateCheckClass = SecurityClass([295], MobileRisk.m5, 8.1);

/// The security class of a weak random number for a secret, which
/// [resultWithSecurityClasses] gives its advisory rule of security.
const weakRandomClass = SecurityClass([338], MobileRisk.m10, 5.9);

/// A result of `check` with violations of two rules of security, the
/// blocking `certificate_check_switched_off` twice in `lib/a.dart` and the
/// advisory `weak_random_for_secret` once in `lib/b.dart`, and beside them
/// a violation of every other kind: of a rule of assay without a security
/// class, of an SDK lint, a result of a cross-file check and one of an
/// asset check. With [withoutClasses], the same result with no security
/// class at all.
AssayResult resultWithSecurityClasses({bool withoutClasses = false}) {
  SecurityClass? classOf(SecurityClass security) =>
      withoutClasses ? null : security;
  final certificateCheck = Reported(
    rule: 'certificate_check_switched_off',
    message: 'This callback accepts every certificate.',
    howToFix: 'Remove the callback.',
    security: classOf(certificateCheckClass),
  );
  return ResultParts(
    files: const [
      ResultFile(path: 'lib/a.dart', status: FileStatus.judged),
      ResultFile(path: 'lib/b.dart', status: FileStatus.judged),
    ],
    violations: [
      violationIn('lib/a.dart', of: certificateCheck),
      advisoryIn('lib/a.dart'),
      violationIn('lib/a.dart', line: 30, of: certificateCheck),
      violationIn(
        'lib/a.dart',
        line: 50,
        of: const Reported(
          rule: 'unawaited_futures',
          source: ViolationSource.sdk,
          message: 'Missing an await.',
          howToFix: '',
        ),
      ),
      violationIn(
        'lib/b.dart',
        of: Reported(
          rule: 'weak_random_for_secret',
          tier: Tier.advisory,
          message: 'Random() of dart:math is predictable.',
          howToFix: 'Use Random.secure().',
          security: classOf(weakRandomClass),
        ),
      ),
      crossFileIn('lib/b.dart'),
      assetResultAt('assets/logo.png'),
    ],
  ).result;
}

/// A result of `project-files` under the strict preset: a result of
/// `debuggable_app` at line 3 of the manifest, two of
/// `secret_in_shipped_file`, at line 2 of a dot file among the assets and
/// of a key store as a whole, the one check that ran, one that is off, one
/// that failed, and a property list the checks read and could not judge.
AssayResult projectFilesResult() {
  const manifest = 'android/app/src/main/AndroidManifest.xml';
  const secret = Reported.projectFile(
    rule: 'secret_in_shipped_file',
    message: 'This is a secret bound to `API_SECRET`, in a file the app ships.',
    howToFix: 'Keep it out of the app.',
    security: SecurityClass([798, 540], MobileRisk.m1, 7.8),
  );
  return AssayResult(
    command: 'project-files',
    scope: ResultScope.project,
    configuration: ResultConfiguration(
      optionsFile: 'analysis_options.yaml',
      preset: 'strict',
      presetIsDevelopmentVariant: false,
      rulesOn: const [],
      rulesOff: const [],
      errors: const [],
    ),
    files: const [
      ResultFile(path: manifest, status: FileStatus.judged),
      ResultFile(path: 'assets/.env', status: FileStatus.judged),
      ResultFile(path: 'assets/release.jks', status: FileStatus.judged),
    ],
    compileErrors: const [],
    violations: [
      violationIn(
        manifest,
        line: 3,
        column: 14,
        of: const Reported.projectFile(),
      ),
      violationIn('assets/.env', line: 2, column: 1, of: secret),
      violationIn('assets/release.jks', line: 1, column: 1, of: secret),
    ],
    hiddenViolations: const [],
    suppressions: const [],
    projectFiles: ProjectFileReport(
      checks: const [
        CrossFileCheckOutcome(
          'secret_in_shipped_file',
          CrossFileCheckStatus.ran,
        ),
        CrossFileCheckOutcome(
          'cleartext_traffic_allowed',
          CrossFileCheckStatus.failed,
          failure:
              'The check failed with `Bad state: broke`. That is a defect '
              'of the check, not of the project.',
        ),
        CrossFileCheckOutcome('debuggable_app', CrossFileCheckStatus.ran),
        CrossFileCheckOutcome('app_backup_allowed', CrossFileCheckStatus.off),
      ],
      filesRead: 4,
      took: const Duration(milliseconds: 1250),
      notChecked: const ['ios/Runner/Info.plist'],
      whyNotChecked: const [
        '`ios/Runner/Info.plist` is a binary property list, so no check '
            'judged it.',
      ],
    ),
  );
}

/// A result that has at least one of everything a result can hold: a judged
/// file and one that is not judged, a compile error, a blocking and an
/// advisory violation, a violation that a suppression hides, a suppression
/// for one location and one for a file, a rule that is switched off and a
/// configuration error.
///
/// The engine builds no such result, because it judges nothing when the
/// configuration is in error. A reporter writes it all the same.
AssayResult resultWithEverything() => ResultParts(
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
).result;

/// A region of `duplicated_code` in [file] from [first] to [last], whose
/// code is copied at [copies], each a file and its first and last lines.
ResultViolation duplicatedRegion(
  String file,
  int first,
  int last, {
  required List<({String file, int first, int last})> copies,
}) {
  ViolationRange lines(int first, int last) => ViolationRange(
    startLine: first,
    startColumn: 1,
    endLine: last,
    endColumn: 2,
  );
  const of = Reported.duplicatedCode();
  final region = lines(first, last);
  final related = [
    for (final (:file, :first, :last) in copies)
      RelatedPlace(file: file, range: lines(first, last)),
  ];
  final count = last - first + 1;
  return ResultViolation(
    rule: of.rule,
    source: of.source,
    tier: of.tier,
    file: file,
    range: region,
    message:
        'This block of $count lines is duplicated at '
        '${[for (final place in related) '${place.file}:${place.range.startLine}-${place.range.endLine}'].join(', ')}.',
    howToFix: of.howToFix,
    fingerprint: Fingerprint(
      rule: of.rule,
      file: file,
      lineDigest: 'the line $first',
      ordinal: 0,
    ),
    relatedPlaces: related,
  );
}

/// The result of `cross-file duplicated_code` that the grouped view was
/// drawn for: 13 regions in 11 files of 287, which make 6 groups, one of
/// three places with two in one file, and one of two places in one file.
/// A copy of the code of a region in another file can lie inside the
/// region of that file, as one region holds the code of two others.
AssayResult duplicationOfTheMockup() {
  const widgets = 'lib/product/ui/widgets/button';
  const detailMenu = '$widgets/item_detail_overflow_menu_button.dart';
  const menu = '$widgets/item_overflow_menu_button.dart';
  const itemContext =
      'lib/presentation/item_detail/view/item_detail_context.dart';
  const listContext =
      'lib/presentation/list_detail/view/list_detail_context.dart';
  const favorites = 'lib/presentation/favorites/view/favorites_view.dart';
  const lists = 'lib/presentation/lists/widgets/lists_success_widget.dart';
  const createBody =
      'lib/presentation/create_item/widgets/create_item_body.dart';
  const editBody = 'lib/presentation/edit_item/widgets/edit_item_body.dart';
  const mixin = 'lib/core/mixins/repository_mixin.dart';
  const createContext =
      'lib/presentation/create_item/view/create_item_context.dart';
  const editContext = 'lib/presentation/edit_item/view/edit_item_context.dart';
  final violations = [
    duplicatedRegion(
      detailMenu,
      56,
      149,
      copies: [
        (file: menu, first: 66, last: 101),
        (file: menu, first: 113, last: 171),
      ],
    ),
    duplicatedRegion(
      menu,
      66,
      101,
      copies: [(file: detailMenu, first: 56, last: 91)],
    ),
    duplicatedRegion(
      menu,
      113,
      171,
      copies: [(file: detailMenu, first: 91, last: 149)],
    ),
    duplicatedRegion(
      itemContext,
      60,
      98,
      copies: [(file: listContext, first: 71, last: 109)],
    ),
    duplicatedRegion(
      listContext,
      71,
      109,
      copies: [(file: itemContext, first: 60, last: 98)],
    ),
    duplicatedRegion(
      favorites,
      137,
      171,
      copies: [(file: lists, first: 28, last: 62)],
    ),
    duplicatedRegion(
      lists,
      28,
      62,
      copies: [(file: favorites, first: 137, last: 171)],
    ),
    duplicatedRegion(
      createBody,
      492,
      522,
      copies: [(file: editBody, first: 83, last: 113)],
    ),
    duplicatedRegion(
      editBody,
      83,
      113,
      copies: [(file: createBody, first: 492, last: 522)],
    ),
    duplicatedRegion(
      mixin,
      11,
      22,
      copies: [(file: mixin, first: 26, last: 37)],
    ),
    duplicatedRegion(
      mixin,
      26,
      37,
      copies: [(file: mixin, first: 11, last: 22)],
    ),
    duplicatedRegion(
      createContext,
      43,
      52,
      copies: [(file: editContext, first: 25, last: 34)],
    ),
    duplicatedRegion(
      editContext,
      25,
      34,
      copies: [(file: createContext, first: 43, last: 52)],
    ),
  ];
  final paths = {for (final violation in violations) violation.file};
  return AssayResult(
    command: 'cross-file',
    scope: ResultScope.project,
    configuration: ResultConfiguration(
      optionsFile: 'analysis_options.yaml',
      preset: 'strict',
      presetIsDevelopmentVariant: true,
      rulesOn: const [],
      rulesOff: const [],
      errors: const [],
    ),
    files: [
      for (final path in paths)
        ResultFile(path: path, status: FileStatus.judged),
      for (var index = paths.length; index < 287; index++)
        ResultFile(
          path: 'lib/other/file_$index.dart',
          status: FileStatus.judged,
        ),
    ],
    compileErrors: const [],
    violations: violations,
    hiddenViolations: const [],
    suppressions: const [],
    crossFile: CrossFileReport(
      checks: const [
        CrossFileCheckOutcome('duplicated_code', CrossFileCheckStatus.ran),
      ],
      filesRead: 298,
      took: const Duration(milliseconds: 10500),
    ),
  );
}
