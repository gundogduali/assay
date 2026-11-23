import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

// The check of assay's own source is a script of the workspace and in no
// package, so what it shares with this test is reached by its path.
import '../../../../tool/own_source.dart';
import '../support/workspace.dart';

/// The directories of the workspace whose source assay judges, each in a
/// run of its own: the one list that the check, the leg and this test
/// share.
const List<String> _judged = packagesWithSource;

/// The result of a gate run as the check reads it, with [summary] over a
/// summary that fails nothing and [config] over a configuration that fails
/// nothing.
String _resultWith({
  Map<String, Object?> summary = const {},
  Map<String, Object?> config = const {},
}) => jsonEncode({
  'config': {'preset': 'strict', 'rulesOff': <String>[], ...config},
  'summary': {
    'blocking': 0,
    'advisory': 0,
    'inBaseline': 0,
    'filesJudged': 12,
    ...summary,
  },
});

/// Whether the directory at [path] holds a Dart file, in whatever
/// directory below it.
bool _holdsDartSource(String path) => Directory(path)
    .listSync(recursive: true, followLinks: false)
    .any((entry) => entry is File && entry.path.endsWith('.dart'));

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
  group("the packages whose source the check of assay's own source judges", () {
    test('are every member of the workspace that holds Dart source, and '
        'no other directory: a package that is added with source is '
        'judged, or this fails', () {
      final root = workspaceRoot();
      final withSource = [
        for (final member in workspacePackages().values)
          if (_holdsDartSource(member))
            p.posix.joinAll(p.split(p.relative(member, from: root))),
      ];

      expect(_judged, unorderedEquals(withSource));
    });
  });

  group("what fails the check of assay's own source in the result of a "
      'gate run', () {
    test('is nothing in a run that judged files under the strict preset '
        'and counted none of the three', () {
      expect(failuresCountedIn(_resultWith()), isEmpty);
    });

    test('is a run that judged no file at all, which passes with nothing '
        'found', () {
      expect(failuresCountedIn(_resultWith(summary: {'filesJudged': 0})), [
        'no file was judged',
      ]);
    });

    test('is a violation of either tier, one the baseline knows, a rule '
        'that is switched off and any preset but strict', () {
      expect(
        failuresCountedIn(
          _resultWith(
            summary: {'blocking': 1, 'advisory': 2, 'inBaseline': 3},
            config: {
              'preset': 'core',
              'rulesOff': ['avoid_dynamic'],
            },
          ),
        ),
        [
          'the preset is core, and not strict',
          'the options switch off avoid_dynamic',
          '1 blocking violations',
          '2 advisory violations',
          '3 violations the baseline knows',
        ],
      );
    });

    test('is a result in another form than the check reads', () {
      expect(failuresCountedIn('{"summary": {}}'), [
        'the result of the gate is not in the form the check reads',
      ]);
    });
  });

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
