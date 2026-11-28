/// A Dart file that declares itself generated code in its leading comment,
/// whatever its name, in assay's engine on a project on disk: like a file
/// that the default of `assay.exclude` covers by its name, it is not
/// judged and not counted, not measured, and no place of a result of a
/// cross-file check, where a use from it counts all the same. That holds
/// whatever the project's own `assay.exclude` says.
library;

import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/json_values.dart';
import '../support/temporary_project.dart';

/// The header of the generators of the build system.
const _header = '// GENERATED CODE - DO NOT MODIFY BY HAND\n';

/// Code with two blocking violations wherever it is judged under the core
/// preset: a suppression with no justification above it, and a variable of
/// the type `dynamic`.
const _violating = '''

// ignore_for_file: some_lint

dynamic value = 1;
''';

/// The files of a project with the violating code three times: in a file
/// that declares itself generated code and whose name the default excluded
/// paths do not cover, in a file that they cover by its name, and in a
/// file written by hand.
const Map<String, String> _files = {
  'lib/model.mapper.dart': '$_header$_violating',
  'lib/model.g.dart': _violating,
  'lib/model.dart': '// The model.\n$_violating',
};

/// The core preset, and [own] under `assay.exclude` where it is given.
String _options([String? own]) =>
    'include: package:assay_lints/core.yaml\n'
    '${own == null ? '' : 'assay:\n  exclude: $own\n'}';

void main() {
  group(
    'a file that declares itself generated code in its leading comment',
    () {
      test("is not judged by assay's engine, and not counted among the files "
          'judged or not judged, as a file the default excluded paths cover '
          'by its name', () async {
        final result = await _check({
          'analysis_options.yaml': _options(),
          ..._files,
        });

        expect(_violationsIn(result), {
          'avoid_dynamic lib/model.dart',
          'suppression_requires_justification lib/model.dart',
        });
        expect(_filesOf(result), ['lib/model.dart judged']);
        final summary = jsonObject(result['summary']);
        expect(summary, containsPair('filesJudged', 1));
        expect(summary, containsPair('filesNotJudged', 0));
        expect(summary, containsPair('blocking', 2));
      });

      test("is not judged where the project's own assay.exclude replaces the "
          'default, nor where that list is empty, while the file the default '
          'covers by its name is judged then', () async {
        for (final own in ['["lib/legacy/**"]', '[]']) {
          final result = await _check({
            'analysis_options.yaml': _options(own),
            ..._files,
          });

          expect(_violationsIn(result), {
            'avoid_dynamic lib/model.dart',
            'avoid_dynamic lib/model.g.dart',
            'suppression_requires_justification lib/model.dart',
            'suppression_requires_justification lib/model.g.dart',
          }, reason: own);
          expect(_filesOf(result), [
            'lib/model.dart judged',
            'lib/model.g.dart judged',
          ], reason: own);
        }
      });

      test('is not measured by the metric collection', () async {
        final project = Project(
          await temporaryProject({
            'analysis_options.yaml': _options(),
            ..._files,
          }),
        );
        addTearDown(project.dispose);

        final result = await MetricCollection(
          Engine(rules: ruleRegistry),
        ).collect(project, project.readConfiguration(ruleRegistry));

        expect(result.files.map((file) => file.path), ['lib/model.dart']);
        expect(result.metrics?.files.map((file) => file.path), [
          'lib/model.dart',
        ]);
      });

      test('is read by the cross-file checks, so that a use from it counts, '
          'and is no place of a result and no file of theirs', () async {
        final project = Project(
          await temporaryProject({
            'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
            'analysis_options.yaml': _options(),
            'lib/main.dart': '''
import 'model.dart';

void main() => print(Model.fromMap(const {}));
''',
            'lib/model.dart': '''
part 'model.mapper.dart';

class Model {
  const Model();

  static Model fromMap(Map<String, Object?> map) => decodeModel(map);
}

int onlyMapped() => 1;

int unusedInModel() => 1;
''',
            'lib/model.mapper.dart':
                '''
$_header
part of 'model.dart';

Model decodeModel(Map<String, Object?> map) {
  onlyMapped();
  return const Model();
}

int unusedInMapper() => 1;
''',
            'lib/stale.mapper.dart': '${_header}const stale = 1;\n',
            'lib/stale.g.dart': 'const builtStale = 1;\n',
            'lib/unused.dart': 'int unused() => 1;\n',
          }),
        );
        addTearDown(project.dispose);

        final result = await CrossFileChecks(Engine(rules: ruleRegistry)).run(
          project,
          project.readConfiguration(ruleRegistry),
          only: {'unused_code', 'unused_files'},
        );

        expect(
          {
            for (final violation in result.violations)
              '${violation.rule} ${violation.file} ${violation.message}',
          },
          {
            'unused_code lib/model.dart Nothing in the project refers to the '
                'function `unusedInModel`.',
            'unused_files lib/unused.dart ${UnusedFiles.message}',
          },
        );
        expect(result.files.map((file) => file.path), [
          'lib/main.dart',
          'lib/model.dart',
          'lib/unused.dart',
        ]);
      });
    },
  );
}

/// The JSON result of `check` in a project made of [files].
Future<Map<String, Object?>> _check(Map<String, String> files) async {
  final project = await temporaryProject(files);
  final out = StringBuffer();
  final err = StringBuffer();
  await runAssay([
    'check',
    '--reporter',
    'json',
  ], CommandEnvironment(workingDirectory: project, out: out, err: err));
  expect('$err', isEmpty);
  return jsonObject(jsonDecode('$out'));
}

/// The violations of [result], a result as the JSON reporter writes it, each
/// as `<rule> <file>`.
Set<String> _violationsIn(Map<String, Object?> result) => {
  for (final violation in jsonObjects(result['violations']))
    '${violation['rule']} ${violation['file']}',
};

/// The files of [result], a result as the JSON reporter writes it, each as
/// `<path> <status>`.
List<String> _filesOf(Map<String, Object?> result) => [
  for (final file in jsonObjects(result['files']))
    '${file['path']} ${file['status']}',
];
