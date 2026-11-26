import 'package:assay/assay.dart';
import 'package:assay_cli/src/project_files/project_file_analysis.dart';
import 'package:assay_cli/src/project_files/project_file_facts.dart';
import 'package:assay_cli/src/project_files/release_manifests.dart';

/// `debuggable_app`: an Android app whose release build can be debugged,
/// `android:debuggable="true"` on the application of a manifest that a
/// release build is made of, the main one or the release one (see
/// [ReleaseManifests]).
///
/// The attribute is left out by Flutter's template: the build makes a
/// debug build debuggable and a release build not, and a value written in
/// the manifest is taken by both. The manifests of the `debug` and
/// `profile` source sets, which a release build does not hold, are not
/// read; a value that the release manifest sets otherwise, `false` or a
/// reference to a resource, wins over that of the main one and is no
/// result.
final class DebuggableApp implements ProjectFileAnalysis {
  /// Creates the check.
  const DebuggableApp();

  /// How to fix a result of the check.
  static const howToFix =
      'Remove android:debuggable from the manifest: the build makes a debug '
      'build debuggable, and a release build not.';

  /// What a result of the check says.
  static const message =
      'android:debuggable is true in a manifest of the release build: '
      'whoever has the app on a device can attach a debugger to it and read '
      'and change what it holds.';

  @override
  ProjectFileCheck get check => ProjectFileCheck.debuggableApp;

  @override
  List<ProjectFileFinding> findingsIn(
    ProjectFileFacts facts,
    RuleParameters parameters,
  ) => [
    for (final (manifest, attribute) in ReleaseManifests.readFrom(
      facts,
    ).writtenTrue('debuggable'))
      manifest.findingAt(
        attribute.start,
        attribute.end,
        message: message,
        howToFix: howToFix,
      ),
  ];
}
