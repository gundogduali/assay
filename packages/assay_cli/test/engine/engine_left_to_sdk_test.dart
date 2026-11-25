import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/memory_project.dart';

/// One defect at one place is one violation beside the standard analysis
/// as well: where the SDK that runs it reports the defect of a rule itself,
/// assay's engine leaves the place to it; on an earlier SDK, and where the
/// configuration has the SDK's diagnostic off, the rule reports as it always
/// did. The test of the plugin adapter in the `assay` package states the
/// same for the analyzer host.
void main() {
  final rules = RuleRegistry(const [
    ReturnUnawaitedInTry(),
    NullGuardedSpread(),
    _NamedTarget(),
    _TakesOverAndLeavesToSdk(),
  ]);

  /// What the engine reports in [files] beside the standard analysis of
  /// the SDK release [sdk], under a preset that switches on the rules
  /// named [rulesOn], with [options] in the root options file beside it.
  Future<AssayResult> judge(
    Map<String, String> files, {
    required SdkRelease? sdk,
    Iterable<String> rulesOn = const [
      'return_unawaited_in_try',
      'null_guarded_spread',
    ],
    String options = '',
  }) async {
    final project = memoryProject({
      'analysis_options.yaml': '$adoptsPreset$options',
      ...files,
    }, rulesOn: rulesOn);
    try {
      final configuration = project.readConfiguration(rules);
      expect(configuration.errors, isEmpty);
      return await Engine(rules: rules, sdk: sdk).judge(project, configuration);
    } finally {
      await project.dispose();
    }
  }

  String place(ResultViolation violation) =>
      '${violation.rule} ${violation.file}:${violation.range.startLine}:'
      '${violation.range.startColumn}';

  const lintOn = '''
linter:
  rules:
    - use_null_aware_elements
''';

  group('in the engine, a rule that names a warning of the analyzer', () {
    const returned = {'lib/a.dart': _returnedInTry};
    const reported = ['return_unawaited_in_try lib/a.dart:5:12'];

    test('leaves its places to it from the release that reports it on, '
        'where a suppression of the rule then hides nothing', () async {
      final suppressed = {
        'lib/a.dart': _returnedInTry.replaceFirst(
          '    return load();',
          '    // The caller handles its failure.\n'
              '    // ignore: return_unawaited_in_try\n'
              '    return load();',
        ),
      };
      for (final (sdk, files) in [
        (const SdkRelease(3, 13), returned),
        (const SdkRelease(3, 14), suppressed),
      ]) {
        final result = await judge(files, sdk: sdk);

        expect(result.violations, isEmpty, reason: '$sdk');
        expect(result.hiddenViolations, isEmpty, reason: '$sdk');
      }
    });

    test('reports on an earlier release, on a pre-release of the one that '
        'reports it, beside no SDK, and where analyzer.errors ignores the '
        'warning', () async {
      final where = <(SdkRelease?, String)>[
        (const SdkRelease(3, 12), ''),
        (SdkRelease.parse('3.13.0-140.0.dev'), ''),
        (null, ''),
        (
          const SdkRelease(3, 14),
          'analyzer:\n'
              '  errors:\n'
              '    unawaited_return_in_try_block: ignore\n',
        ),
      ];
      for (final (sdk, options) in where) {
        final result = await judge(returned, sdk: sdk, options: options);

        expect(result.violations.map(place), reported, reason: '$sdk $options');
      }
    });
  });

  group('in the engine, a rule that names an SDK lint', () {
    const spreads = {'lib/a.dart': _spreads};

    test('leaves its places to the lint where the options switch it on and '
        'the SDK reports it, and reports a form the lint leaves out', () async {
      final result = await judge(
        spreads,
        sdk: const SdkRelease(3, 12),
        options: lintOn,
      );

      expect(result.violations.map(place), [
        'null_guarded_spread lib/a.dart:3:3',
      ]);
    });

    test('reports every place where the options leave the lint off, and on '
        'a release before the one that reports it', () async {
      const every = [
        'null_guarded_spread lib/a.dart:2:3',
        'null_guarded_spread lib/a.dart:3:3',
      ];

      expect(
        (await judge(
          spreads,
          sdk: const SdkRelease(3, 14),
        )).violations.map(place),
        every,
      );
      expect(
        (await judge(
          spreads,
          sdk: const SdkRelease(3, 11),
          options: lintOn,
        )).violations.map(place),
        every,
      );
    });
  });

  test('in the engine, a rule leaves its places to the SDK once it has taken '
      'over what it takes over, so that such a place carries no violation of '
      'the rule taken over either', () async {
    final result = await judge(
      {'lib/a.dart': 'void target() {}\n\nvoid other() {}\n'},
      sdk: const SdkRelease(3, 12),
      rulesOn: ['named_target', 'takes_over_and_leaves_to_sdk'],
      options: '''
linter:
  rules:
    - some_lint
''',
    );

    expect(result.violations.map(place), ['named_target lib/a.dart:3:1']);
  });
}

/// A future returned from the body of a `try` without `await`, at 5:12.
const _returnedInTry = '''
Future<int> load() async => 1;

Future<int> run() async {
  try {
    return load();
  } on Exception {
    return 0;
  }
}
''';

/// A spread the SDK lint reports, at 2:3, and one it leaves out, at 3:3.
const _spreads = '''
List<int> all(List<int>? extra) => [
  if (extra != null) ...extra,
  if (extra != null) ...extra!,
];
''';

/// Reports every function.
final class _NamedTarget extends Rule {
  const _NamedTarget();

  @override
  String get name => 'named_target';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A function.';

  @override
  String get howToFix => 'Remove it.';

  @override
  List<Violation> violationsIn(
    ResolvedUnit unit,
    RuleParameters parameters,
  ) => [
    for (final function in unit.unit.declarations) violationAt(unit, function),
  ];
}

/// Takes over the violation of `named_target` at a function named
/// `target`, and leaves its own violation there to the SDK lint
/// `some_lint`.
final class _TakesOverAndLeavesToSdk extends Rule {
  const _TakesOverAndLeavesToSdk();

  @override
  String get name => 'takes_over_and_leaves_to_sdk';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A function named target.';

  @override
  String get howToFix => 'Rename it.';

  @override
  Set<String> get takesOver => const {'named_target'};

  @override
  SdkDiagnostic get reportedBySdk =>
      const SdkDiagnostic.lint('some_lint', since: SdkRelease(3, 12));

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      [
        for (final function in unit.unit.declarations)
          if (function case FunctionDeclaration(
            :final name,
          ) when name.lexeme == 'target')
            violationAt(unit, function),
      ];
}
