/// The cross-file check `unused_code` beside the warnings of the analyzer
/// that report a declaration nothing in its library uses, `unused_element`
/// and `unused_field`: on the declarations of the fixture project
/// `unused_code_sdk_project`, which results the check leaves to the SDK
/// that runs beside assay's engine, under which configuration and on which
/// release, judged with the real analyzer in this process.
///
/// That the analyzer of each SDK reports exactly the declarations left to
/// it is held by `unused_code_sdk_diagnostics_test.dart`, which runs the
/// standard analysis command.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

/// The declarations of the fixture that the analyzer reports itself where
/// nothing uses them, as `unused_code` names them.
const _left = {
  'class `_UnusedClass`',
  'mixin `_UnusedMixin`',
  'enum `_UnusedEnum`',
  'extension type `_UnusedId`',
  'type alias `_UnusedCallback`',
  'type alias `_OldStyleCallback`',
  'function `_unusedFunction`',
  'function `_countdown`',
  'function `_viaClosure`',
  'variable `_unusedVariable`',
  'getter `_unusedGetter`',
  'setter `_unusedSetter`',
  'constructor `Holder._unusedNamed`',
  'field `Holder._unusedField`',
  'field `Holder._unusedStatic`',
  'method `Holder._unusedMethod`',
  'method `Holder._unusedStaticMethod`',
  'getter `Holder._unusedMemberGetter`',
  'constructor `_Private.unusedNamed`',
  'method `_Private.unusedStatic`',
  'field `_Private.unusedStaticField`',
  'method `_PrivateExtension.unusedMember`',
  'method `extension on Holder.unusedOfUnnamed`',
  'enum value `Flag._unusedValue`',
  'enum value `_State.unusedValue`',
  'enum `_Described`',
  'constructor `Applied._notForwarded`',
  'function `_unusedInPart`',
};

/// Those of [_left] that `unused_field` reports; `unused_element` reports
/// the others.
const _leftToUnusedField = {
  'field `Holder._unusedField`',
  'field `Holder._unusedStatic`',
  'field `_Private.unusedStaticField`',
  'enum value `Flag._unusedValue`',
  'enum value `_State.unusedValue`',
};

/// The declarations of the fixture that `unused_code` reports and the
/// analyzer does not, at the same place: one it does not judge, one it
/// counts a use of, one it reports at another place.
const _kept = {
  'function `unusedPublicFunction`',
  'extension `_UnusedExtension`',
  'extension `_ExtensionWithMember`',
  'class `_Alias`',
  'constructor `Lone._only`',
  'method `_Worker.work`',
  'field `_Worker.value`',
  'function `_viaLocal`',
  'method `Recurring._viaLocalMember`',
  'enum `_SelfParsing`',
  'mixin `_SelfReturning`',
  'extension type `_SelfMaking`',
  'variable `_selfClearing`',
  'field `SelfReading._selfRead`',
  'getter `_Accessors._readFromSetter`',
  'constructor `_Aliased.throughAlias`',
  'constructor `Forwarded._throughMixin`',
};

/// The files of the fixture, as a temporary project holds them, with an
/// options file that adopts the development variant of `core` and adds
/// [options]: assay's own engine reads it, and no analysis server runs.
Future<String> _fixtureWith(String options) {
  final root = fixtureProject('unused_code_sdk_project');
  return temporaryProject({
    'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
    'analysis_options.yaml':
        'include: ${developmentVariantAddress('core')}\n$options',
    for (final file in Directory(p.join(root, 'lib')).listSync())
      if (file is File) 'lib/${p.basename(file.path)}': file.readAsStringSync(),
  });
}

/// What `unused_code` reports in the project at [root] through an engine
/// beside the release [sdk] of the SDK, each declaration as the kind and
/// the name that its message gives.
Future<Set<String>> _unusedBeside(String root, SdkRelease? sdk) async {
  final project = Project(root);
  try {
    final result = await CrossFileChecks(
      Engine(rules: ruleRegistry, sdk: sdk),
    ).run(project, project.readConfiguration(ruleRegistry));
    expect(result.configuration.errors, isEmpty);
    return {
      for (final violation in result.violations)
        if (violation.rule == 'unused_code') _named(violation.message),
    };
  } finally {
    await project.dispose();
  }
}

/// The kind and the name of the declaration a message of `unused_code`
/// names.
String _named(String message) => message
    .replaceFirst('Nothing in the project refers to the ', '')
    .replaceAll(RegExp(r'\.$'), '');

void main() {
  group('unused_code, beside the warnings of the analyzer that report a '
      'declaration nothing in its library uses,', () {
    late String plain;

    setUpAll(() async {
      plain = await _fixtureWith('');
    });

    test('finds every unused declaration of the fixture where it runs '
        'beside no SDK, as the check is measured', () async {
      expect(await _unusedBeside(plain, null), {..._left, ..._kept});
    });

    test('leaves to the SDK that runs each declaration that the analyzer '
        'reports where nothing uses it, at the same place, and reports '
        'every other itself', () async {
      expect(await _unusedBeside(plain, .running), _kept);
    });

    test('reports itself the declarations of unused_element where the '
        'configuration ignores that warning, and still leaves those of '
        'unused_field', () async {
      final ignoring = await _fixtureWith(
        'analyzer:\n  errors:\n    unused_element: ignore\n',
      );

      expect(await _unusedBeside(ignoring, .running), {
        ..._kept,
        ..._left.difference(_leftToUnusedField),
      });
    });

    test('reports itself the declarations of unused_field where the '
        'configuration ignores that warning, and leaves the others to '
        'unused_element, whose severity it may change', () async {
      final ignoring = await _fixtureWith(
        'analyzer:\n  errors:\n    unused_field: ignore\n'
        '    unused_element: info\n',
      );

      expect(await _unusedBeside(ignoring, .running), {
        ..._kept,
        ..._leftToUnusedField,
      });
    });

    test('leaves nothing on a release before the oldest that runs assay, '
        '3.11, nor on a pre-release of it', () async {
      final everything = {..._left, ..._kept};
      final preRelease = SdkRelease.parse('3.11.0-1.0.dev');

      expect(preRelease?.isPreRelease, isTrue);
      expect(await _unusedBeside(plain, const SdkRelease(3, 10)), everything);
      expect(await _unusedBeside(plain, preRelease), everything);
      expect(await _unusedBeside(plain, const SdkRelease(3, 11)), _kept);
    });

    test('counts in the result of the command only the results it keeps, '
        'and names each as before', () async {
      final out = StringBuffer();
      final err = StringBuffer();
      final exitCode = await runAssay([
        'cross-file',
        'unused_code',
        '--reporter',
        'json',
      ], CommandEnvironment(workingDirectory: plain, out: out, err: err));
      final result = jsonObject(jsonDecode('$out'));
      final violations = jsonObjects(result['violations']);

      expect(exitCode, 0, reason: '$err');
      expect({
        for (final violation in violations)
          _named(jsonText(violation['message'])),
      }, _kept);
      expect(jsonObject(result['summary'])['crossFile'], _kept.length);
    });
  });
}
