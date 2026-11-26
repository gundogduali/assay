/// `app_backup_allowed` on small projects on disk: a backup written as
/// allowed with no rule of what it holds, and the rules, the default and
/// the values it leaves alone.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/platform_projects.dart';

void main() {
  group('app_backup_allowed', () {
    test(
      'says nothing of the manifest of the template, which writes no '
      'attribute of backups and leaves the default of the platform',
      () async {
        final result = await _run({mainManifest: templateManifest});

        expect(result.violations, isEmpty);
      },
    );

    test('reports android:allowBackup written true with no rule of what the '
        'backup holds, at the attribute', () async {
      final result = await _run({
        mainManifest: manifest(attributes: ' android:allowBackup="true"'),
      });

      expect(placedIn(result), ['$mainManifest:3:39-3:65']);
      expect(
        result.violations.single.message,
        'android:allowBackup is true with no rule of what the backup holds: '
        'the backups of the device and its transfers to a new one copy every '
        'file of the app, the tokens it keeps among them.',
      );
      expect(result.violations.single.howToFix, AppBackupAllowed.howToFix);
    });

    test('says nothing where the manifests name the rules of the backup, the '
        'rules of Android 12 and later, those of Auto Backup or a backup '
        'agent, in the main manifest or in the release one', () async {
      for (final rules in [
        ' android:dataExtractionRules="@xml/data_extraction_rules"',
        ' android:fullBackupContent="@xml/backup_rules"',
        ' android:backupAgent=".ShopBackupAgent"',
      ]) {
        final inMain = await _run({
          mainManifest: manifest(
            attributes: ' android:allowBackup="true"$rules',
          ),
        });
        final inRelease = await _run({
          mainManifest: manifest(attributes: ' android:allowBackup="true"'),
          'android/app/src/release/AndroidManifest.xml': manifest(
            attributes: rules,
          ),
        });

        expect(inMain.violations, isEmpty, reason: rules);
        expect(inRelease.violations, isEmpty, reason: rules);
      }
    });

    test('says nothing of a backup written as not allowed', () async {
      final result = await _run({
        mainManifest: manifest(attributes: ' android:allowBackup="false"'),
      });

      expect(result.violations, isEmpty);
    });
  });
}

Future<AssayResult> _run(Map<String, String> files) =>
    runProjectFileCheck('app_backup_allowed', files);
