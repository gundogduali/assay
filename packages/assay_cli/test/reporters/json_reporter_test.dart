import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/json_values.dart';
import '../support/results.dart';

void main() {
  group('the JSON reporter', () {
    test('writes a result as indented JSON in schema version 3, every field '
        'in the order of the schema', () {
      final text = const JsonReporter().report(
        const ResultParts(
          files: [ResultFile(path: 'lib/a.dart', status: FileStatus.judged)],
        ).result,
      );

      expect(text, '''
{
  "schema": "assay.result/3",
  "tool": {
    "name": "assay",
    "version": "${_versionInPubspec()}"
  },
  "command": "check",
  "scope": "project",
  "verdict": "pass",
  "failedBecause": [],
  "config": {
    "optionsFile": "analysis_options.yaml",
    "preset": null,
    "packagesNotFetched": false,
    "rulesOff": [],
    "errors": []
  },
  "summary": {
    "filesJudged": 1,
    "filesNotJudged": 0,
    "blocking": 0,
    "advisory": 0,
    "newSuppressions": 0,
    "newCoverageIgnores": 0,
    "inBaseline": 0,
    "crossFile": 0,
    "projectFile": 0
  },
  "files": [
    {
      "path": "lib/a.dart",
      "changed": false,
      "status": "judged",
      "notJudgedBecause": []
    }
  ],
  "compileErrors": [],
  "violations": [],
  "suppressions": [],
  "configurationChanges": []
}
''');
    });

    final everything = _decoded(resultWithEverything());

    test('writes each violation with its rule, source, tier, file, range, '
        'message, how-to-fix text and fingerprint', () {
      expect(everything['violations'], [
        {
          'rule': 'avoid_dynamic',
          'source': 'assay',
          'tier': 'blocking',
          'file': 'lib/a.dart',
          'range': {
            'startLine': 12,
            'startColumn': 9,
            'endLine': 12,
            'endColumn': 16,
          },
          'message': 'The type is dynamic.',
          'howToFix': 'Name the type.',
          'fingerprint':
              'a867da1320d743da7afb3119a7bb6b31d4b040c8c79b2ddbb79d25cd9f781e26',
          'baseline': null,
          'inBaseline': false,
          'fixAvailable': false,
        },
        {
          'rule': 'max_file_length',
          'source': 'assay',
          'tier': 'advisory',
          'file': 'lib/a.dart',
          'range': {
            'startLine': 1,
            'startColumn': 1,
            'endLine': 1,
            'endColumn': 1,
          },
          'message': 'The file is too long.',
          'howToFix': 'Split the file.',
          'fingerprint':
              '79f79a7181d615b7f83df0fa9dd37b01354e6b2bd0379cf84fbaf319348cf435',
          'baseline': null,
          'inBaseline': false,
          'fixAvailable': false,
        },
      ]);
    });

    test('writes the related places of a violation after its range, each '
        'with its file and its range, in the order of the violation', () {
      final violations = jsonObjects(
        _decoded(resultWithRelatedPlaces())['violations'],
      );

      expect(violations.first.keys.take(6), [
        'rule',
        'source',
        'tier',
        'file',
        'range',
        'relatedLocations',
      ]);
      expect(violations.first['relatedLocations'], [
        {
          'file': 'lib/b.dart',
          'range': {
            'startLine': 20,
            'startColumn': 1,
            'endLine': 31,
            'endColumn': 4,
          },
        },
        {
          'file': 'lib/c.dart',
          'range': {
            'startLine': 3,
            'startColumn': 1,
            'endLine': 14,
            'endColumn': 4,
          },
        },
      ]);
      expect(
        [
          for (final place in jsonObjects(violations[1]['relatedLocations']))
            place['file'],
        ],
        ['lib/a.dart'],
      );
    });

    test('writes no related places of a violation that has none, so that it '
        'is written as it was before a violation could have any', () {
      final violations = jsonObjects(
        _decoded(resultWithRelatedPlaces())['violations'],
      );

      expect(violations.last, isNot(contains('relatedLocations')));
      for (final violation in jsonObjects(everything['violations'])) {
        expect(violation, isNot(contains('relatedLocations')));
      }
    });

    test('writes no violation that a suppression hides', () {
      expect(resultWithEverything().hiddenViolations, hasLength(1));
      expect(everything['violations'], hasLength(2));
      expect(_summaryOf(everything)['blocking'], 1);
    });

    test('writes the verdict and every way in which the result fails', () {
      expect(everything['verdict'], 'fail');
      expect(everything['failedBecause'], [
        'blocking_violation',
        'compile_error',
        'configuration_error',
      ]);
    });

    test('writes the command and the scope', () {
      expect(everything['command'], 'check');
      expect(everything['scope'], 'paths');
    });

    test('writes the configuration: the options file, the preset, the rules '
        'switched off and the configuration errors', () {
      expect(everything['config'], {
        'optionsFile': 'analysis_options.yaml',
        'preset': 'core',
        'packagesNotFetched': false,
        'rulesOff': ['avoid_late'],
        'errors': [
          {
            'file': 'analysis_options.yaml',
            'key': 'assay.rules.avoid_dynamic.max',
            'message':
                'The rule `avoid_dynamic` has no rule parameter named `max`.',
          },
          {
            'file': 'options/shared.yaml',
            'key': null,
            'message': 'The options file is not a map.',
          },
        ],
      });
    });

    test('writes the counts', () {
      expect(everything['summary'], {
        'filesJudged': 1,
        'filesNotJudged': 1,
        'blocking': 1,
        'advisory': 1,
        'newSuppressions': 0,
        'newCoverageIgnores': 0,
        'inBaseline': 0,
        'crossFile': 0,
        'projectFile': 0,
      });
    });

    test('writes the files with their status, and why one is not '
        'judged', () {
      expect(everything['files'], [
        {
          'path': 'lib/a.dart',
          'changed': false,
          'status': 'judged',
          'notJudgedBecause': <String>[],
        },
        {
          'path': 'lib/broken.dart',
          'changed': false,
          'status': 'not_judged',
          'notJudgedBecause': ['compile_error'],
        },
      ]);
    });

    test('writes the compile errors', () {
      expect(everything['compileErrors'], [
        {
          'file': 'lib/broken.dart',
          'range': {
            'startLine': 3,
            'startColumn': 15,
            'endLine': 3,
            'endColumn': 22,
          },
          'code': 'invalid_assignment',
          'message': "A value of type 'String' can't be assigned.",
        },
      ]);
    });

    test('writes the suppressions', () {
      expect(everything['suppressions'], [
        {
          'file': 'lib/a.dart',
          'line': 2,
          'scope': 'file',
          'codes': ['assay/avoid_late', 'unused_import'],
          'justified': true,
          'new': false,
        },
        {
          'file': 'lib/a.dart',
          'line': 29,
          'scope': 'line',
          'codes': ['assay/avoid_dynamic'],
          'justified': false,
          'new': false,
        },
      ]);
    });

    test('writes the fields that later commands fill with their empty value, '
        'and nothing of the metric report', () {
      expect(everything['configurationChanges'], isEmpty);
      expect(everything.keys, [
        'schema',
        'tool',
        'command',
        'scope',
        'verdict',
        'failedBecause',
        'config',
        'summary',
        'files',
        'compileErrors',
        'violations',
        'suppressions',
        'configurationChanges',
      ]);
    });

    test('writes for a result of project-files what its run says of itself, '
        'after the fields every result has, and counts its results apart '
        'from those of the cross-file checks', () {
      final written = _decoded(projectFilesResult());

      expect(written['command'], 'project-files');
      expect(written.keys.last, 'projectFileChecks');
      expect(written['projectFileChecks'], {
        'checks': [
          {'name': 'secret_in_shipped_file', 'status': 'ran'},
          {
            'name': 'cleartext_traffic_allowed',
            'status': 'failed',
            'failure':
                'The check failed with `Bad state: broke`. That is a defect '
                'of the check, not of the project.',
          },
          {'name': 'debuggable_app', 'status': 'ran'},
          {'name': 'app_backup_allowed', 'status': 'off'},
        ],
        'filesRead': 4,
        'milliseconds': 1250,
      });
      expect(_summaryOf(written)['crossFile'], 0);
      expect(_summaryOf(written)['projectFile'], 3);
      expect(_summaryOf(written)['advisory'], 3);
      expect(
        [
          for (final violation in jsonObjects(written['violations']))
            violation['source'],
        ],
        ['project_file', 'project_file', 'project_file'],
      );
      expect(written['verdict'], 'pass');
    });

    test('ends its text with a line break', () {
      expect(
        const JsonReporter().report(const ResultParts().result),
        endsWith('}\n'),
      );
    });
  });

  test('the version the tool names is the version of the package', () {
    expect(assayVersion, _versionInPubspec());
  });
}

Map<String, Object?> _decoded(AssayResult result) =>
    jsonDecode(const JsonReporter().report(result)) as Map<String, Object?>;

Map<String, Object?> _summaryOf(Map<String, Object?> result) =>
    jsonObject(result['summary']);

/// The version in the pubspec of `assay_cli`.
String _versionInPubspec() {
  final pubspec = File(
    p.join(packageRoot(), 'pubspec.yaml'),
  ).readAsStringSync();
  final version = RegExp(
    r'^version:\s*(\S+)\s*$',
    multiLine: true,
  ).firstMatch(pubspec)?.group(1);
  if (version == null) throw StateError('The pubspec names no version.');
  return version;
}
