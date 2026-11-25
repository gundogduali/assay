import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = DoubledSlashInUri();

  /// The files beside the source that its URIs name.
  const named = Placed(
    beside: {
      'lib/src/state.dart': 'int counter = 0;\n',
      'lib/src/io_state.dart': 'int counter = 1;\n',
    },
  );

  /// Asserts that the rule reports [source], placed as [placed] says,
  /// exactly at [texts], each the first appearance of its text.
  Future<void> expectReported(
    String source,
    List<String> texts, {
    Placed placed = named,
  }) async {
    expect(await violationsOf(rule, source, placed: placed), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('doubled_slash_in_uri declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'doubled_slash_in_uri');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Write a single slash');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('doubled_slash_in_uri reports', () {
    test('an import with a doubled slash, at the URI, with the message and '
        'the how-to-fix text of the rule', () async {
      const source = '''
import 'src//state.dart';

int read() => counter;
''';
      final violations = await violationsOf(rule, source, placed: named);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, "'src//state.dart'")),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an export, a configuration of an import, a part, and a run of '
        'three slashes', () async {
      await expectReported(
        '''
import 'src/state.dart'
    if (dart.library.io) 'src//io_state.dart';

export 'src///state.dart';

part 'parts//piece.dart';

int read() => counter;
''',
        ["'src//io_state.dart'", "'src///state.dart'", "'parts//piece.dart'"],
        placed: const Placed(
          beside: {
            'lib/src/state.dart': 'int counter = 0;\n',
            'lib/src/io_state.dart': 'int counter = 1;\n',
            'lib/parts/piece.dart': "part of '../source.dart';\n",
          },
        ),
      );
    });
  });

  test('doubled_slash_in_uri reports the URI of a part of', () async {
    const source = "part of 'sub//main.dart';\n";
    expect(
      await violationsOf(
        rule,
        source,
        placed: const Placed(
          path: 'lib/piece.dart',
          beside: {'lib/sub/main.dart': "part '../piece.dart';\n"},
        ),
      ),
      [isViolationOf(rule.name, rangeOfText(source, "'sub//main.dart'"))],
    );
  });

  group('doubled_slash_in_uri, beside the standard analysis of an SDK that '
      'reports the SDK lint simple_directive_paths where it is on,', () {
    test('declares that lint, which reports a relative URI with a doubled '
        'slash from Dart 3.12 on', () {
      expect(
        rule.reportedBySdk,
        const SdkDiagnostic.lint(
          'simple_directive_paths',
          since: SdkRelease(3, 12),
        ),
      );
    });

    test('leaves to that lint a relative URI of an import, an export, a '
        'configuration, and one written with an escape', () async {
      const source = r'''
import 'src/state.dart'
    if (dart.library.io) 'src//io_state.dart';
import 'src/\x2fstate.dart' as escaped;

export 'src///state.dart';

int read() => counter + escaped.counter;
''';

      expect(await violationsOf(rule, source, placed: named), hasLength(3));
      expect(await violationsBesideSdk(rule, source, placed: named), isEmpty);
    });

    test('reports a URI with a scheme and one with an absolute path, which '
        'the lint leaves out', () async {
      const scheme = '''
import 'file:///assay_memory_project/lib/src//state.dart';

int read() => counter;
''';
      const absolute = '''
import '/assay_memory_project/lib/src//state.dart';

int read() => counter;
''';

      expect(await violationsBesideSdk(rule, scheme, placed: named), [
        isViolationOf(
          rule.name,
          rangeOfText(
            scheme,
            "'file:///assay_memory_project/lib/src//state.dart'",
          ),
        ),
      ]);
      // A path is absolute in a URI of a file, which a library outside
      // lib/ has.
      expect(
        await violationsBesideSdk(
          rule,
          absolute,
          placed: Placed(path: 'bin/main.dart', beside: named.beside),
        ),
        [
          isViolationOf(
            rule.name,
            rangeOfText(
              absolute,
              "'/assay_memory_project/lib/src//state.dart'",
            ),
          ),
        ],
      );
    });
  });

  group('doubled_slash_in_uri is silent for', () {
    test('a URI with single slashes and one with a scheme', () async {
      await expectReported('''
import 'dart:async';
import 'src/state.dart';

int read() => counter + (Zone.current == Zone.root ? 0 : 1);
''', []);
    });
  });

  group("the fix of doubled_slash_in_uri in assay's engine", () {
    test('writes a single slash for each run of slashes', () async {
      expect(
        await fixedSource(rule, '''
import 'src//state.dart';
export "src///state.dart";

int read() => counter;
''', placed: named),
        '''
import 'src/state.dart';
export "src/state.dart";

int read() => counter;
''',
      );
    });

    test('is not offered for a URI written with an escape', () async {
      const source = r'''
import 'src/\x2fstate.dart';

int read() => counter;
''';
      expect(await violationsOf(rule, source, placed: named), hasLength(1));
      expect(await fixedSource(rule, source, placed: named), source);
    });
  });
}
