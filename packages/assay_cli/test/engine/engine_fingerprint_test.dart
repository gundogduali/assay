import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/memory_project.dart';
import '../support/test_rules.dart';

// The digests in this file were computed outside assay, with another
// implementation of SHA-256.
const _digestOfEmptyText =
    'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';

void main() {
  group('the engine, on a fixture project with violations,', () {
    late AssayResult result;

    setUpAll(() async {
      final project = Project(fixtureProject('violating_project'));
      try {
        result = await Engine(
          rules: ruleRegistry,
        ).judge(project, project.readConfiguration(ruleRegistry));
      } finally {
        await project.dispose();
      }
    });

    test('gives every violation it reports a fingerprint of the rule, the '
        'file, the line and the ordinal', () {
      final violation = result.violations.singleWhere(
        (violation) => violation.file == 'lib/violating.dart',
      );

      // The line is `  return text!.length;`.
      expect(violation.fingerprint.rule, 'avoid_non_null_assertion');
      expect(violation.fingerprint.file, 'lib/violating.dart');
      expect(
        violation.fingerprint.lineDigest,
        '5aaeb31f1575329ef44c25ff5857af1f632c47aa128f940561fabcd80a78c1e0',
      );
      expect(violation.fingerprint.ordinal, 0);
      expect(
        violation.fingerprint.published,
        'c2213049c32c7582e1d6c4db6b0abb2873f57c7b050b5dba52c6a8954faae04b',
      );
    });

    test('counts the violations on identical lines of one file in source '
        'order, the one that a suppression hides among them', () {
      // `lib/suppressed.dart` has the line of the violation three times: on
      // line 4, where a suppression hides the violation, and on lines 14
      // and 20. The hidden one is the first of the three, so the two that
      // are reported are the second and the third. Its two suppressions
      // without a justification, on lines 8 and 18, are violations of
      // another rule on lines of another text, so each is the first of its
      // own.
      expect(
        result.violations
            .where((violation) => violation.file == 'lib/suppressed.dart')
            .map(
              (violation) => (
                violation.range.startLine,
                violation.fingerprint.ordinal,
                violation.fingerprint.published,
              ),
            ),
        [
          (
            8,
            0,
            'a6cebd42dec632ed4533f32b66433f1d1e44140ebe63cbcd92c11c0e6d4b205b',
          ),
          (
            14,
            1,
            '73b9a786e4c3888914c0951999ace46189108c93abb9618cba6313c9b6f4b753',
          ),
          (
            18,
            0,
            '8a7f5d7a3763362a69163fc284613ee14f2ed2365f5a4c71d7256b597284ece9',
          ),
          (
            20,
            2,
            '93124960792189e365701cb56cbe47c89e349863f68fd8a9429fb5a5fcaff46c',
          ),
        ],
      );
      expect(
        result.hiddenViolations
            .where((violation) => violation.file == 'lib/suppressed.dart')
            .map(
              (violation) => (
                violation.range.startLine,
                violation.fingerprint.ordinal,
                violation.fingerprint.published,
              ),
            ),
        [
          (
            4,
            0,
            '2b8cfec8818a09227faff39602b283dd09d429ef5fcc6853a64bb0d030d98b2f',
          ),
          (
            8,
            0,
            'b3b5c42a8da2bc0135a2a65e1b9024cef28480af467edb5e41ac747fbfdd117c',
          ),
        ],
      );
    });

    test('gives every violation a fingerprint of its own, the reported '
        'ones and the ones that a suppression hides together', () {
      final all = [...result.violations, ...result.hiddenViolations];

      // Five that are reported and four that a suppression hides.
      expect(all, hasLength(9));
      expect(
        all.map((violation) => violation.fingerprint.published).toSet(),
        hasLength(9),
      );
    });

    test('names assay as the source of every violation', () {
      expect(
        [
          ...result.violations,
          ...result.hiddenViolations,
        ].map((violation) => violation.source).toSet(),
        {ViolationSource.assay},
      );
    });
  });

  group('the fingerprint the engine gives a violation', () {
    final rules = RuleRegistry(const [
      AvoidNonNullAssertion(),
      ReportEveryFile(),
    ]);

    Future<AssayResult> judge(
      String source, {
      String path = 'lib/source.dart',
      List<String> rulesOn = const ['avoid_non_null_assertion'],
    }) async {
      final project = memoryProject({
        'analysis_options.yaml': adoptsPreset,
        path: source,
      }, rulesOn: rulesOn);
      try {
        final result = await Engine(
          rules: rules,
        ).judge(project, project.readConfiguration(rules));
        expect(result.compileErrors, isEmpty);
        return result;
      } finally {
        await project.dispose();
      }
    }

    Future<List<ResultViolation>> violationsIn(
      String source, {
      String path = 'lib/source.dart',
      List<String> rulesOn = const ['avoid_non_null_assertion'],
    }) async => (await judge(source, path: path, rulesOn: rulesOn)).violations;

    const source = '''
int lengthOf(String? text) {
  return text!.length;
}
''';

    test('is unchanged by lines inserted above the violation', () async {
      final before = await violationsIn(source);
      final after = await violationsIn('''
/// The length of a text.
///
/// The text is never null here.

$source''');

      expect(before.single.range.startLine, 2);
      expect(after.single.range.startLine, 6);
      expect(after.single.fingerprint, before.single.fingerprint);
      expect(
        after.single.fingerprint.published,
        before.single.fingerprint.published,
      );
    });

    test('is unchanged by a whitespace-only change to its line', () async {
      final before = await violationsIn(source);
      final after = await violationsIn('''
int lengthOf(String? text) {
        return   text!.length;\r
}
''');

      expect(after.single.fingerprint, before.single.fingerprint);
    });

    test('changes with an edit to its line', () async {
      final before = await violationsIn(source);
      final after = await violationsIn('''
int lengthOf(String? text) {
  return text!.length + 1;
}
''');

      expect(after.single.fingerprint, isNot(before.single.fingerprint));
    });

    test('changes when the file is moved or renamed', () async {
      final before = await violationsIn(source);
      final moved = await violationsIn(source, path: 'lib/src/source.dart');
      final renamed = await violationsIn(source, path: 'lib/length.dart');

      expect(moved.single.fingerprint.file, 'lib/src/source.dart');
      expect(
        moved.single.fingerprint.published,
        isNot(before.single.fingerprint.published),
      );
      expect(
        renamed.single.fingerprint.published,
        isNot(before.single.fingerprint.published),
      );
    });

    test('differs through the ordinal for two violations of one rule on one '
        'line', () async {
      final violations = await violationsIn('''
int sumOf(int? a, int? b) {
  return a! + b!;
}
''');

      expect(
        violations.map(
          (violation) =>
              (violation.range.startColumn, violation.fingerprint.ordinal),
        ),
        [(11, 0), (16, 1)],
      );
      expect(
        violations[0].fingerprint.lineDigest,
        violations[1].fingerprint.lineDigest,
      );
      expect(
        violations[0].fingerprint.published,
        isNot(violations[1].fingerprint.published),
      );
    });

    const twoOnIdenticalLines = '''
int first(int? a) {
  // A comment that says nothing about a suppression.
  // Another comment, in the place of a suppression.
  return a!;
}

int second(int? a) {
  return a!;
}
''';

    const firstOfTwoSuppressed = '''
int first(int? a) {
  // The caller has already tested the value for null.
  // ignore: assay/avoid_non_null_assertion
  return a!;
}

int second(int? a) {
  return a!;
}
''';

    test('differs for two violations on identical lines of which a '
        'suppression hides one: the hidden one takes its place among '
        'them', () async {
      final result = await judge(firstOfTwoSuppressed);
      final hidden = result.hiddenViolations.single.fingerprint;
      final reported = result.violations.single.fingerprint;

      expect(hidden.lineDigest, reported.lineDigest);
      expect((hidden.ordinal, reported.ordinal), (0, 1));
      expect(hidden.published, isNot(reported.published));
    });

    test('is unchanged for a violation when a violation on an identical '
        'line elsewhere in the file becomes suppressed, or is suppressed no '
        'longer', () async {
      final unsuppressed = await judge(twoOnIdenticalLines);
      final suppressed = await judge(firstOfTwoSuppressed);

      expect(unsuppressed.hiddenViolations, isEmpty);
      expect(
        unsuppressed.violations.map((violation) => violation.range.startLine),
        [4, 8],
      );
      expect(
        suppressed.violations.single.fingerprint,
        unsuppressed.violations[1].fingerprint,
      );
      expect(
        suppressed.hiddenViolations.single.fingerprint,
        unsuppressed.violations[0].fingerprint,
      );
    });

    test('uses the empty text for a violation of the file as a whole, so '
        'that no edit to the file changes it', () async {
      final before = await violationsIn(source, rulesOn: ['report_every_file']);
      final after = await violationsIn(
        '// Another first line.\n$source',
        rulesOn: ['report_every_file'],
      );

      expect(before.single.fingerprint.lineDigest, _digestOfEmptyText);
      expect(before.single.fingerprint.ordinal, 0);
      expect(after.single.fingerprint, before.single.fingerprint);
    });
  });
}
