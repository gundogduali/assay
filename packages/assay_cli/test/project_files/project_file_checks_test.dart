/// The run of the project-file checks, with checks injected in place of the
/// ones that exist: what becomes of each check, where a result may be
/// placed, and what a result carries.
library;

import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/json_schema.dart';
import '../support/temporary_project.dart';

void main() {
  group('the run of the project-file checks', () {
    test('places each result at its file and line, with the source '
        'project_file, the advisory tier, the class of its check and a '
        'fingerprint, in the order of the files', () async {
      final result = await _run(_project, const [
        _Marks(ProjectFileCheck.debuggableApp, _manifest, 'debuggable'),
        _Marks(ProjectFileCheck.secretInShippedFile, 'assets/.env', 'SECRET'),
      ]);

      expect(result.command, 'project-files');
      expect(result.scope, ResultScope.project);
      expect(
        [
          for (final violation in result.violations)
            '${violation.source.key} ${violation.tier.name} ${violation.rule} '
                '${violation.file}:${violation.range}',
        ],
        [
          'project_file advisory debuggable_app '
              'android/app/src/main/AndroidManifest.xml:3:22-3:32',
          'project_file advisory secret_in_shipped_file assets/.env:1:1-1:7',
        ],
      );
      expect(result.violations.map((violation) => violation.security), [
        ProjectFileCheck.debuggableApp.security,
        ProjectFileCheck.secretInShippedFile.security,
      ]);
      expect(result.violations.first.message, 'Found `debuggable`.');
      expect(result.violations.first.howToFix, 'Take it out.');
      expect(
        result.violations.first.fingerprint,
        Fingerprint(
          rule: 'debuggable_app',
          file: _manifest,
          lineDigest: lineDigestOf('debuggable'),
          ordinal: 0,
        ),
      );
      expect(result.verdict, Verdict.pass);
      expect(result.failedBecause, isEmpty);
    });

    test('writes the class of each check into its SARIF descriptor', () async {
      final result = await _run(_project, const [
        _Marks(ProjectFileCheck.debuggableApp, _manifest, 'debuggable'),
      ]);

      final sarif = const SarifReporter().report(result);
      expect(sarif, contains('"external/cwe/cwe-489"'));
      expect(sarif, contains('"external/owasp-mobile-2024/m8"'));
      expect(sarif, contains('"security-severity": "6.5"'));
      expect(sarif, contains('"source": "project_file"'));
    });

    test('gives a result of a whole file the empty text in its fingerprint, '
        'and one at a line its place and the text of its range, which other '
        'text on its line does not change', () async {
      final before = await _run(_project, const [
        _WholeFile(ProjectFileCheck.secretInShippedFile, 'assets/release.jks'),
        _Marks(ProjectFileCheck.debuggableApp, _manifest, 'debuggable'),
      ]);
      final edited = await _run(
        {
          ..._project,
          _manifest: _manifestText.replaceFirst(
            '<application ',
            '<application  ',
          ),
          'assets/release.jks': 'other bytes',
        },
        const [
          _WholeFile(
            ProjectFileCheck.secretInShippedFile,
            'assets/release.jks',
          ),
          _Marks(ProjectFileCheck.debuggableApp, _manifest, 'debuggable'),
        ],
      );
      final reworded = await _run(
        {..._project, _manifest: _manifestText.replaceFirst('true', '"yes"')},
        const [_Marks(ProjectFileCheck.debuggableApp, _manifest, 'debuggable')],
      );
      final elsewhere = await _run(_project, const [
        _Marks(
          ProjectFileCheck.debuggableApp,
          _manifest,
          'debuggable',
          place: 'manifest/application',
        ),
      ]);

      final [atLine, wholeFile] = before.violations;
      expect(wholeFile.range, ProjectFileFinding.wholeFile);
      expect(
        wholeFile.fingerprint,
        Fingerprint(
          rule: 'secret_in_shipped_file',
          file: 'assets/release.jks',
          lineDigest: lineDigestOf(''),
          ordinal: 0,
        ),
      );
      expect(edited.violations.map((violation) => violation.fingerprint), [
        atLine.fingerprint,
        wholeFile.fingerprint,
      ]);
      expect(reworded.violations.single.fingerprint, atLine.fingerprint);
      expect(
        elsewhere.violations.single.fingerprint,
        Fingerprint(
          rule: 'debuggable_app',
          file: _manifest,
          lineDigest: lineDigestOf('manifest/application debuggable'),
          ordinal: 0,
        ),
      );
    });

    test('places no result in a path that assay.exclude or analyzer.exclude '
        "covers, nor in one that the check's own exclude covers, and lists "
        'the files read in no excluded path', () async {
      final result = await _run(
        {
          ..._project,
          'analysis_options.yaml':
              'include: ${developmentVariantAddress('strict')}\n'
              '\n'
              'analyzer:\n'
              '  exclude: ["build/**"]\n'
              'assay:\n'
              '  exclude: ["assets/generated/**"]\n'
              '  project_files:\n'
              '    secret_in_shipped_file: {exclude: ["assets/fixtures/**"]}\n',
          'build/.env': 'SECRET=1\n',
          'assets/generated/.env': 'SECRET=2\n',
          'assets/fixtures/.env': 'SECRET=3\n',
        },
        const [
          _Marks(ProjectFileCheck.secretInShippedFile, 'assets/.env', 'SECRET'),
          _Marks(ProjectFileCheck.secretInShippedFile, 'build/.env', 'SECRET'),
          _Marks(
            ProjectFileCheck.secretInShippedFile,
            'assets/generated/.env',
            'SECRET',
          ),
          _Marks(
            ProjectFileCheck.secretInShippedFile,
            'assets/fixtures/.env',
            'SECRET',
          ),
          _Marks(ProjectFileCheck.debuggableApp, 'assets/fixtures/.env', 'S'),
        ],
      );

      expect(
        [
          for (final violation in result.violations)
            '${violation.rule} ${violation.file}',
        ],
        [
          'secret_in_shipped_file assets/.env',
          'debuggable_app assets/fixtures/.env',
        ],
      );
      expect(
        [for (final file in result.files) file.path],
        ['assets/.env', 'assets/fixtures/.env'],
      );
      expect(result.projectFiles?.filesRead, 4);
    });

    test('runs no check that the configuration switches off, named or not, '
        'and says that it is off', () async {
      final debuggable = _Counted(ProjectFileCheck.debuggableApp);
      final backup = _Counted(ProjectFileCheck.appBackupAllowed);
      final project = {
        ..._project,
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  project_files:\n'
            '    debuggable_app: false\n',
      };

      final all = await _run(project, [debuggable, backup]);
      final named = await _run(
        project,
        [debuggable, backup],
        only: const {'debuggable_app'},
      );

      expect(debuggable.runs, 0);
      expect(backup.runs, 1);
      expect(_statusesOf(all), [
        'debuggable_app off',
        'app_backup_allowed ran',
      ]);
      expect(_statusesOf(named), ['debuggable_app off']);
      expect(all.projectFiles?.namesWith(CrossFileCheckStatus.off), [
        'debuggable_app',
      ]);
    });

    test('hands a check the values of its keys in effect', () async {
      final cleartext = _Counted(ProjectFileCheck.cleartextTrafficAllowed);

      await _run(
        {
          ..._project,
          'analysis_options.yaml':
              'include: ${developmentVariantAddress('strict')}\n'
              '\n'
              'assay:\n'
              '  project_files:\n'
              '    cleartext_traffic_allowed:\n'
              '      allowed_hosts: [printer.lan]\n',
        },
        [cleartext],
      );

      expect(cleartext.allowedHosts, ['printer.lan']);
    });

    test('reports a check that throws as failed, with what it threw, and '
        'runs the other checks all the same', () async {
      final result = await _run(_project, const [
        _Throws(),
        _Marks(ProjectFileCheck.debuggableApp, _manifest, 'debuggable'),
      ]);

      final [failed, ran] =
          result.projectFiles?.checks ?? const <CrossFileCheckOutcome>[];
      expect(failed.name, 'cleartext_traffic_allowed');
      expect(failed.status, CrossFileCheckStatus.failed);
      expect(
        failed.failure,
        'The check failed with `Bad state: The check broke.`. That is a '
        'defect of the check, not of the project.',
      );
      expect(ran.status, CrossFileCheckStatus.ran);
      expect(
        [for (final violation in result.violations) violation.rule],
        ['debuggable_app'],
      );
      expect(result.verdict, Verdict.pass);
    });

    test('keeps a file that a check could not judge out of the files, and '
        'says why, once for all the checks that read it', () async {
      final result = await _run(_project, const [
        _NotChecked(ProjectFileCheck.debuggableApp),
        _NotChecked(ProjectFileCheck.appBackupAllowed),
        _Marks(ProjectFileCheck.secretInShippedFile, 'assets/.env', 'SECRET'),
      ]);

      expect([for (final file in result.files) file.path], ['assets/.env']);
      expect(result.projectFiles?.notChecked, {_manifest});
      expect(result.projectFiles?.whyNotChecked, [
        '`$_manifest` is not well-formed, so no check judged it.',
      ]);
      expect(result.projectFiles?.filesRead, 2);
    });

    test('runs nothing under a configuration in error, and fails with '
        'it', () async {
      final debuggable = _Counted(ProjectFileCheck.debuggableApp);

      final result = await _run(
        {
          ..._project,
          'analysis_options.yaml':
              'include: ${developmentVariantAddress('strict')}\n'
              '\n'
              'assay:\n'
              '  project_files:\n'
              '    debuggable: false\n',
        },
        [debuggable],
      );

      expect(debuggable.runs, 0);
      expect(result.failedBecause, [FailureReason.configurationError]);
      expect(result.files, isEmpty);
      expect(result.violations, isEmpty);
      expect(result.projectFiles?.checks, isEmpty);
    });

    test('writes a result that matches the result schema, with what the run '
        'says of itself', () async {
      final result = await _run(_project, const [
        _Marks(ProjectFileCheck.debuggableApp, _manifest, 'debuggable'),
        _Throws(),
      ]);

      final written = jsonDecode(const JsonReporter().report(result));
      expect(mismatches(written, readResultSchema()), isEmpty);
    });
  });
}

/// The path of the Android manifest of the app's main source set.
const _manifest = 'android/app/src/main/AndroidManifest.xml';

/// A manifest whose application is debuggable, on its third line.
const _manifestText =
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '<application android:debuggable="true">\n'
    '</application>\n'
    '</manifest>\n';

/// An application with a manifest, a dot file among its assets and a key
/// store.
const Map<String, String> _project = {
  'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
  'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
  _manifest: _manifestText,
  'assets/.env': 'SECRET=1\n',
  'assets/release.jks': 'key store bytes',
};

/// Runs [analyses] on a temporary project made of [files], the checks
/// named [only] or all of them.
Future<AssayResult> _run(
  Map<String, String> files,
  List<ProjectFileAnalysis> analyses, {
  Set<String> only = const {},
}) async {
  final root = await temporaryProject(files);
  final project = Project(root);
  addTearDown(project.dispose);
  return ProjectFileChecks(
    Engine(rules: ruleRegistry),
    analyses: analyses,
  ).run(project, project.readConfiguration(ruleRegistry), only: only);
}

/// The checks of [result], each as `<name> <status>`.
List<String> _statusesOf(AssayResult result) => [
  for (final check
      in result.projectFiles?.checks ?? const <CrossFileCheckOutcome>[])
    '${check.name} ${check.status.key}',
];

/// A check that reports each place in the file at [path] where [marker]
/// stands, at the marker, with [place] as the place of each result.
final class _Marks implements ProjectFileAnalysis {
  const _Marks(this.check, this.path, this.marker, {this.place = ''});

  @override
  final ProjectFileCheck check;

  final String path;
  final String marker;
  final String place;

  @override
  List<ProjectFileFinding> findingsIn(
    ProjectFileFacts facts,
    RuleParameters parameters,
  ) => [
    for (final (index, line) in LineSplitter.split(
      facts.textOf(path) ?? '',
    ).indexed)
      if (line.indexOf(marker) case final column when column >= 0)
        ProjectFileFinding(
          path: path,
          range: ViolationRange(
            startLine: index + 1,
            startColumn: column + 1,
            endLine: index + 1,
            endColumn: column + 1 + marker.length,
          ),
          message: 'Found `$marker`.',
          howToFix: 'Take it out.',
          place: place,
        ),
  ];
}

/// A check that reports the file at [path] as a whole where it is there.
final class _WholeFile implements ProjectFileAnalysis {
  const _WholeFile(this.check, this.path);

  @override
  final ProjectFileCheck check;

  final String path;

  @override
  List<ProjectFileFinding> findingsIn(
    ProjectFileFacts facts,
    RuleParameters parameters,
  ) => [
    if (facts.bytesOf(path) != null)
      ProjectFileFinding.ofTheWholeFile(
        path: path,
        message: 'A key store is shipped.',
        howToFix: 'Keep it out of the assets.',
      ),
  ];
}

/// A check that reads the manifest and cannot judge it.
final class _NotChecked implements ProjectFileAnalysis {
  const _NotChecked(this.check);

  @override
  final ProjectFileCheck check;

  @override
  List<ProjectFileFinding> findingsIn(
    ProjectFileFacts facts,
    RuleParameters parameters,
  ) {
    if (facts.textOf(_manifest) != null) {
      facts.notChecked(
        _manifest,
        why: '`$_manifest` is not well-formed, so no check judged it.',
      );
    }
    return const [];
  }
}

/// A check that finds nothing and counts its runs, with the hosts it was
/// given.
final class _Counted implements ProjectFileAnalysis {
  _Counted(this.check);

  @override
  final ProjectFileCheck check;

  int runs = 0;
  List<String>? allowedHosts;

  @override
  List<ProjectFileFinding> findingsIn(
    ProjectFileFacts facts,
    RuleParameters parameters,
  ) {
    runs++;
    if (check.parameterSchema.find('allowed_hosts') != null) {
      allowedHosts = parameters.valueOf(ProjectFileCheck.allowedHosts);
    }
    return const [];
  }
}

/// A check that throws whatever the project holds.
final class _Throws implements ProjectFileAnalysis {
  const _Throws();

  @override
  ProjectFileCheck get check => ProjectFileCheck.cleartextTrafficAllowed;

  @override
  List<ProjectFileFinding> findingsIn(
    ProjectFileFacts facts,
    RuleParameters parameters,
  ) => throw StateError('The check broke.');
}
