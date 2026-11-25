import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

void main() {
  const blocking = _ReportNamedFunctions(Tier.blocking);
  const advisory = _ReportNamedFunctions(Tier.advisory);

  group('the plugin adapter', () {
    test('reports a blocking rule at warning severity and an advisory rule at '
        'info severity', () async {
      const source = 'void target() {}\n';

      await inAnalyzerHost(blocking, (host) async {
        final violations = host.violationsAmong(
          await host.diagnosticsOf(source),
        );
        expect(violations.map((violation) => violation.severity), [
          Severity.warning,
        ]);
      });
      await inAnalyzerHost(advisory, (host) async {
        final violations = host.violationsAmong(
          await host.diagnosticsOf(source),
        );
        expect(violations.map((violation) => violation.severity), [
          Severity.info,
        ]);
      });
    });

    test('reports under the name of the rule', () async {
      await inAnalyzerHost(advisory, (host) async {
        final diagnostics = await host.diagnosticsOf('void target() {}\n');

        expect(
          diagnostics.map(
            (diagnostic) => diagnostic.diagnosticCode.lowerCaseName,
          ),
          ['report_named_functions'],
        );
      });
    });

    test('gives the message of each violation, and its how-to-fix text as '
        'the correction text', () async {
      await inAnalyzerHost(advisory, (host) async {
        final diagnostics = await host.diagnosticsOf('''
void target() {}

void other() {}

void target2() {}
''');

        expect(diagnostics.map((diagnostic) => diagnostic.message), [
          'The function target has a reported name.',
          'The function target2 has a reported name.',
        ]);
        expect(diagnostics.map((diagnostic) => diagnostic.correctionMessage), [
          'Rename target, for example to {0} or {1}.',
          'Rename target2, for example to {0} or {1}.',
        ]);
      });
    });

    test('reports a range over several lines as the rule gave it', () async {
      await inAnalyzerHost(advisory, (host) async {
        await host.assertViolations(
          '''
int untouched() => 0;

  void target() {
    untouched();
  }
''',
          const [
            ViolationRange(
              startLine: 3,
              startColumn: 3,
              endLine: 5,
              endColumn: 4,
            ),
          ],
        );
      });
    });

    test('judges each compilation unit of a library once, a part '
        'included', () async {
      await inAnalyzerHost(advisory, (host) async {
        final part = host.newFile('${host.testPackageLibPath}/part.dart', '''
part of 'test.dart';

void target2() {}
''');
        final library = await host.diagnosticsOf('''
part 'part.dart';

void target() {}
''');
        final inPart = (await host.resolveFile(part.path)).diagnostics;

        expect(library.map((diagnostic) => diagnostic.message), [
          'The function target has a reported name.',
        ]);
        expect(library.single.offset, 19);
        expect(inPart.map((diagnostic) => diagnostic.message), [
          'The function target2 has a reported name.',
        ]);
        expect(inPart.single.offset, 22);
      });
    });
  });

  group('the plugin adapter takes from its provider', () {
    test('the default rule parameters, when the provider is not set', () async {
      await inAnalyzerHost(advisory, (host) async {
        final diagnostics = await host.diagnosticsOf('''
void target() {}

void other() {}
''');

        expect(diagnostics.map((diagnostic) => diagnostic.offset), [0]);
      });
    });

    test('the rule parameters a test sets', () async {
      await inAnalyzerHost(
        advisory,
        parameters: const SetRuleParameters(
          values: {
            'prefixes': ['other'],
          },
        ),
        (host) async {
          final diagnostics = await host.diagnosticsOf('''
void target() {}

void other() {}
''');

          expect(diagnostics.map((diagnostic) => diagnostic.offset), [18]);
        },
      );
    });

    test('that the rule is switched off, and then reports nothing', () async {
      await inAnalyzerHost(
        advisory,
        parameters: const SetRuleParameters(values: {'enabled': false}),
        (host) async {
          expect(await host.diagnosticsOf('void target() {}\n'), isEmpty);
        },
      );
    });

    test('that a file is in an excluded path, and then reports nothing '
        'there', () async {
      await inAnalyzerHost(
        advisory,
        parameters: SetRuleParameters(
          isExcluded: (path) => path.endsWith('excluded.dart'),
        ),
        (host) async {
          final excluded = '${host.testPackageLibPath}/excluded.dart';
          final judged = '${host.testPackageLibPath}/judged.dart';
          host
            ..newFile(excluded, 'void target() {}\n')
            ..newFile(judged, 'void target() {}\n');

          expect((await host.resolveFile(excluded)).diagnostics, isEmpty);
          expect((await host.resolveFile(judged)).diagnostics, hasLength(1));
        },
      );
    });
  });

  group('the plugin adapter, for a rule that another rule takes over,', () {
    const source = '''
void target() {}

void target2() {}
''';

    test('leaves out the violation at the place a violation of that rule '
        'takes over, where the provider says it judges the file, and keeps '
        'the one at another place', () async {
      await inAnalyzerHostTakenOverBy(const [_TakesOverTarget()], advisory, (
        host,
      ) async {
        expect(
          host
              .violationsAmong(await host.diagnosticsOf(source))
              .map((diagnostic) => diagnostic.message),
          ['The function target2 has a reported name.'],
        );
      });
    });

    test('reports every violation where the rule map does not switch that '
        'rule on', () async {
      await inAnalyzerHostTakenOverBy(
        const [_TakesOverTarget()],
        advisory,
        parameters: const SetRuleParameters(
          rulesOn: {'report_named_functions'},
        ),
        (host) async {
          expect(
            host.violationsAmong(await host.diagnosticsOf(source)),
            hasLength(2),
          );
        },
      );
    });

    test('reports every violation where that rule throws, and whoever '
        'listens is told of it', () async {
      await inAnalyzerHostTakenOverBy(
        const [_TakesOverTarget(throwsHere: true)],
        advisory,
        (host) async {
          expect(
            host.violationsAmong(await host.diagnosticsOf(source)),
            hasLength(2),
          );
          expect(host.failures, isNotEmpty);
          expect(host.failures.map((failure) => failure.rule.name).toSet(), {
            'takes_over_target',
          });
        },
      );
    });
  });

  group('the plugin adapter, for a rule that leaves its places to a '
      'diagnostic of the SDK,', () {
    const source = '''
void target() {}

void targetKept() {}
''';
    const reportsTheLint = SetRuleParameters(sdkReports: {'some_lint'});

    test('leaves out the violations where the provider says the analysis '
        'reports that diagnostic, but one of a form the diagnostic leaves '
        'out', () async {
      await inAnalyzerHost(const _LeavesToSdk(), parameters: reportsTheLint, (
        host,
      ) async {
        expect(
          host
              .violationsAmong(await host.diagnosticsOf(source))
              .map((diagnostic) => diagnostic.message),
          ['A function is named target.'],
        );
        expect(
          host.violationsAmong(host.result.diagnostics).single.offset,
          source.indexOf('void targetKept'),
        );
      });
    });

    test('reports every violation where the provider says the analysis '
        'does not report that diagnostic', () async {
      await inAnalyzerHost(const _LeavesToSdk(), (host) async {
        expect(
          host.violationsAmong(await host.diagnosticsOf(source)),
          hasLength(2),
        );
      });
    });

    test('takes over what it takes over all the same, so that a place it '
        'leaves to that diagnostic carries no violation of the rule it '
        'takes over either', () async {
      await inAnalyzerHostTakenOverBy(
        const [
          _LeavesToSdk(takesOver: {'report_named_functions'}),
        ],
        advisory,
        parameters: reportsTheLint,
        (host) async {
          expect(
            host.violationsAmong(await host.diagnosticsOf(source)),
            isEmpty,
          );
        },
      );
    });
  });

  group('in a file that does not compile', () {
    // assay's engine does not judge such a file. The analyzer host shows a
    // plugin rule no diagnostic of its compilation unit, so the adapter
    // cannot know, and the two hosts differ here.
    test("the plugin adapter still reports, unlike assay's engine", () async {
      await inAnalyzerHost(advisory, (host) async {
        final diagnostics = await host.diagnosticsOf('''
void target() {
  int count = 'three';
}
''');

        expect(
          diagnostics.where(
            (diagnostic) => diagnostic.severity == Severity.error,
          ),
          hasLength(1),
        );
        expect(host.violationsAmong(diagnostics), hasLength(1));
      });
    });
  });

  group('a rule that throws for one file', () {
    // assay's engine reports such a file as not judged. The analyzer host
    // has no way to say that, so the rule is silent there; here the two
    // hosts differ.
    for (final (what, thrown) in <(String, Object)>[
      ('an exception', const FormatException('no such syntax')),
      ('an error, such as a stack overflow,', const StackOverflowError()),
    ]) {
      test('with $what reports nothing in that file, and what else the '
          'analyzer host has for the file still arrives', () async {
        await inAnalyzerHost(_ThrowsWhereAsked(thrown), (host) async {
          final diagnostics = await host.diagnosticsOf('''
void target() {
  int count = 'three';
}

void throwsHere() {}
''');

          expect(host.violationsAmong(diagnostics), isEmpty);
          expect(
            diagnostics.where(
              (diagnostic) => diagnostic.severity == Severity.error,
            ),
            hasLength(1),
          );
          // The analyzer may hand the adapter one file more than once.
          expect(host.failures, isNotEmpty);
          for (final failure in host.failures) {
            expect(failure.error, same(thrown));
            expect(failure.rule.name, 'throws_where_asked');
            expect(failure.path, host.testFile.path);
          }
        });
      });
    }

    test('still reports in every other file, and whoever listens is told '
        'of the file it failed in', () async {
      await inAnalyzerHost(const _ThrowsWhereAsked(FormatException('no')), (
        host,
      ) async {
        final failing = '${host.testPackageLibPath}/failing.dart';
        final judged = '${host.testPackageLibPath}/judged.dart';
        host
          ..newFile(failing, 'void target() {}\n\nvoid throwsHere() {}\n')
          ..newFile(judged, 'void target() {}\n');

        expect((await host.resolveFile(failing)).diagnostics, isEmpty);
        expect((await host.resolveFile(judged)).diagnostics, hasLength(1));
        expect({for (final failure in host.failures) failure.path}, {failing});
      });
    });
  });
}

/// A test rule that reports every top-level function named `target`, and
/// throws what the test gave it in a file that declares a function named
/// `throwsHere`.
final class _ThrowsWhereAsked extends Rule {
  const _ThrowsWhereAsked(this._thrown);

  final Object _thrown;

  @override
  Tier get tier => Tier.blocking;

  @override
  String get name => 'throws_where_asked';

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A function is named target.';

  @override
  String get howToFix => 'Rename the function.';

  @override
  RuleParameterSchema get parameterSchema => const RuleParameterSchema();

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final functions = unit.unit.declarations.whereType<FunctionDeclaration>();
    if (functions.any((function) => function.name.lexeme == 'throwsHere')) {
      // The rule fails as a rule with a defect does, with whatever it is.
      Error.throwWithStackTrace(_thrown, .current);
    }
    return [
      for (final function in functions)
        if (function.name.lexeme == 'target') violationAt(unit, function),
    ];
  }
}

/// A test rule that reports the top-level function named `target`, where
/// `report_named_functions` reports it as well, and takes that rule's
/// violation over; or throws for every file.
final class _TakesOverTarget extends Rule {
  const _TakesOverTarget({this.throwsHere = false});

  /// Whether the rule throws for every file.
  final bool throwsHere;

  @override
  Tier get tier => Tier.blocking;

  @override
  String get name => 'takes_over_target';

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A function is named target.';

  @override
  String get howToFix => 'Rename the function.';

  @override
  Set<String> get takesOver => const {'report_named_functions'};

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (throwsHere) throw const FormatException('no such syntax');
    return [
      for (final function
          in unit.unit.declarations.whereType<FunctionDeclaration>())
        if (function.name.lexeme == 'target') violationAt(unit, function),
    ];
  }
}

/// A test rule that reports every top-level function whose name starts with
/// one of its `prefixes`. Its tier is the test's choice.
final class _ReportNamedFunctions extends Rule {
  const _ReportNamedFunctions(this.tier);

  static const _prefixes = StringListRuleParameter(
    name: 'prefixes',
    defaultValue: ['target'],
    description: 'The starts of the function names to report.',
  );

  @override
  final Tier tier;

  @override
  String get name => 'report_named_functions';

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A function has a reported name.';

  @override
  String get howToFix => 'Rename the function.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([_prefixes]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final prefixes = parameters.valueOf(_prefixes);
    return [
      for (final declaration
          in unit.unit.declarations.whereType<FunctionDeclaration>())
        if (prefixes.any(declaration.name.lexeme.startsWith))
          _violationAt(unit, declaration),
    ];
  }

  /// A violation whose texts name the function, to show that the texts of
  /// each violation reach the developer, braces included.
  Violation _violationAt(ResolvedUnit unit, FunctionDeclaration declaration) {
    final place = violationAt(unit, declaration);
    final function = declaration.name.lexeme;
    return Violation(
      rule: place.rule,
      file: place.file,
      range: place.range,
      message: 'The function $function has a reported name.',
      howToFix: 'Rename $function, for example to {0} or {1}.',
    );
  }
}

/// Reports every function whose name starts with `target`, and names a
/// diagnostic of the SDK that reports all of them but the one named
/// `targetKept`.
final class _LeavesToSdk extends Rule {
  const _LeavesToSdk({this.takesOver = const {}});

  @override
  final Set<String> takesOver;

  @override
  Tier get tier => Tier.blocking;

  @override
  String get name => 'leaves_to_sdk';

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A function is named target.';

  @override
  String get howToFix => 'Rename the function.';

  @override
  SdkDiagnostic get reportedBySdk =>
      const SdkDiagnostic.lint('some_lint', since: SdkRelease(3, 12));

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      [
        for (final function
            in unit.unit.declarations.whereType<FunctionDeclaration>())
          if (function.name.lexeme.startsWith('target'))
            violationAt(
              unit,
              function,
              isOutsideSdkDiagnostic: function.name.lexeme == 'targetKept',
            ),
      ];
}
