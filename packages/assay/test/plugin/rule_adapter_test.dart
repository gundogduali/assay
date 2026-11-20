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

  group('in a file that does not compile', () {
    // assay's engine does not judge such a file. The analyzer host shows a
    // plugin rule no diagnostic of its compilation unit, so the adapter
    // cannot know, and the two hosts differ here.
    test('the plugin adapter still reports, unlike assay\'s engine', () async {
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
