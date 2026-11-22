import 'dart:io';

import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/workspace.dart';

/// The directories of the workspace whose source assay judges, each in a
/// run of its own, and the root of the workspace, which the standard
/// analysis command judges.
const _judged = ['packages/assay', 'packages/assay_cli', 'tool/corpus_harness'];

/// What the options file at the root of the workspace excludes: the
/// fixture projects, whose files carry violations on purpose, and the
/// corpus, whose samples stay as their agents wrote them.
const _excluded = [
  'packages/assay/test/fixtures/**',
  'packages/assay_cli/test/fixtures/**',
  'tool/corpus_harness/test/fixtures/**',
  'corpus/samples/**',
  'corpus/tasks/*/starter/**',
];

const _optionsFile = 'analysis_options.yaml';

/// The lines of the options file in [directory] of the workspace that are
/// neither blank nor a comment.
List<String> _linesOf(String directory) => [
  for (final line in File(
    p.join(workspaceRoot(), directory, _optionsFile),
  ).readAsLinesSync())
    if (line.trim().isNotEmpty && !line.trimLeft().startsWith('#'))
      line.trimRight(),
];

/// The configuration of the project in [directory] of the workspace, read
/// from the files on disk as a host reads it.
Configuration _configurationOf(String directory) {
  final packages = workspacePackages();
  String? textAt(Uri address) {
    final path = switch (address.scheme) {
      'file' => address.toFilePath(),
      'package' => switch (packages[address.pathSegments.first]) {
        final root? => p.joinAll([
          root,
          'lib',
          ...address.pathSegments.skip(1),
        ]),
        null => null,
      },
      _ => null,
    };
    if (path == null) return null;
    final file = File(path);
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  final root = p.toUri(p.join(workspaceRoot(), directory, _optionsFile));
  return readConfiguration(
    optionsFile: root,
    text: textAt(root) ?? '',
    readIncluded: textAt,
    rules: ruleRegistry,
  );
}

void main() {
  group("the options of assay's own source", () {
    test(
      'include the development variant of the strict preset at the root '
      'of the workspace, state the excluded paths, and hold nothing else',
      () {
        expect(_linesOf('.'), [
          'include: development_variants/strict.yaml',
          'analyzer:',
          '  exclude:',
          for (final pattern in _excluded) '    - $pattern',
        ]);
      },
    );

    for (final directory in _judged) {
      test('are, in $directory, the one line that includes the options at '
          'the root of the workspace', () {
        expect(_linesOf(directory), ['include: ../../$_optionsFile']);
      });
    }

    for (final directory in ['.', ..._judged]) {
      test('are read in $directory as the strict preset in its development '
          'variant, with no configuration error and with nothing that '
          'overrides the preset', () {
        final configuration = _configurationOf(directory);
        final ofPreset = configuration.presetFiles;

        expect(configuration.errors, isEmpty);
        expect(configuration.preset?.preset, Preset.strict);
        expect(configuration.preset?.isDevelopmentVariant, isTrue);
        expect(ofPreset, contains(configuration.ruleMapFile));
        expect(configuration.rulesOff, isEmpty);
        expect(configuration.rulesOn, hasLength(ruleRegistry.rules.length));
        expect(configuration.exclude.isDefault, isTrue);
        expect(
          [
            for (final rule in configuration.rules) ...[
              rule.state.file,
              for (final value in rule.parameterValues.values) value.file,
            ],
            for (final lint in configuration.sdkLints.values) lint.file,
            for (final severity in configuration.analyzerErrors.values)
              severity.file,
            for (final mode in configuration.languageModes.values) mode.file,
          ].nonNulls.toSet().difference(ofPreset),
          isEmpty,
        );
        expect([
          for (final excluded in configuration.analyzerExclude)
            excluded.pattern,
        ], _excluded);
      });

      test('come without a baseline file in $directory', () {
        expect(
          File(
            p.join(workspaceRoot(), directory, 'assay_baseline.json'),
          ).existsSync(),
          isFalse,
        );
      });
    }
  });
}
