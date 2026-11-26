import 'package:assay/assay.dart';
import 'package:assay_cli/src/project_files/project_file_analysis.dart';
import 'package:assay_cli/src/project_files/project_file_facts.dart';
import 'package:assay_cli/src/project_files/release_manifests.dart';

/// `app_backup_allowed`: an Android app whose manifests let the backups of
/// the device copy its data with no rule of what they hold,
/// `android:allowBackup="true"` on the application of a manifest that a
/// release build is made of (see [ReleaseManifests]), where neither of them
/// names the rules of the backup: `android:dataExtractionRules`, which
/// Android 12 and later read, `android:fullBackupContent`, which Auto
/// Backup reads before them, or `android:backupAgent`, a backup agent that
/// writes the backup itself.
///
/// An absent `allowBackup` is the default of the platform and no result:
/// Flutter's template writes none, and a result there would be one of
/// every app. Only what the project writes is judged.
final class AppBackupAllowed implements ProjectFileAnalysis {
  /// Creates the check.
  const AppBackupAllowed();

  /// How to fix a result of the check.
  static const howToFix =
      'Name what may leave the device with android:dataExtractionRules, and '
      'with android:fullBackupContent for Android 11 and lower, leaving the '
      'secrets out; or set android:allowBackup to false.';

  /// What a result of the check says.
  static const message =
      'android:allowBackup is true with no rule of what the backup holds: '
      'the backups of the device and its transfers to a new one copy every '
      'file of the app, the tokens it keeps among them.';

  /// The attributes of the application that name what the backup holds.
  static const _rules = [
    'dataExtractionRules',
    'fullBackupContent',
    'backupAgent',
  ];

  @override
  ProjectFileCheck get check => ProjectFileCheck.appBackupAllowed;

  @override
  List<ProjectFileFinding> findingsIn(
    ProjectFileFacts facts,
    RuleParameters parameters,
  ) {
    final manifests = ReleaseManifests.readFrom(facts);
    if (_rules.any((rules) => manifests.attributeOf(rules) != null)) {
      return const [];
    }
    return [
      for (final (manifest, attribute) in manifests.writtenTrue('allowBackup'))
        manifest.findingAt(
          attribute.start,
          attribute.end,
          message: message,
          howToFix: howToFix,
        ),
    ];
  }
}
