/// `debuggable_app` on small projects on disk: the manifests of a release
/// build it reads, the one whose attribute a release build takes, and the
/// manifests and values it leaves alone.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/platform_projects.dart';

void main() {
  group('debuggable_app', () {
    test('says nothing of the manifest of the template, which leaves the '
        'attribute to the build', () async {
      final result = await _run({mainManifest: templateManifest});

      expect(result.violations, isEmpty);
      expect(result.files.map((file) => file.path), [mainManifest]);
    });

    test('reports android:debuggable written true in the main manifest, at '
        'the attribute, with what it lets anyone do', () async {
      final result = await _run({
        mainManifest: manifest(attributes: ' android:debuggable="true"'),
      });

      expect(placedIn(result), ['$mainManifest:3:39-3:64']);
      expect(
        result.violations.single.message,
        'android:debuggable is true in a manifest of the release build: '
        'whoever has the app on a device can attach a debugger to it and '
        'read and change what it holds.',
      );
      expect(result.violations.single.howToFix, DebuggableApp.howToFix);
    });

    test('reads no manifest of the debug and profile source sets, which a '
        'release build does not hold', () async {
      final result = await _run({
        mainManifest: templateManifest,
        'android/app/src/debug/AndroidManifest.xml': manifest(
          attributes: ' android:debuggable="true"',
        ),
        'android/app/src/profile/AndroidManifest.xml': manifest(
          attributes: ' android:debuggable="true"',
        ),
      });

      expect(result.violations, isEmpty);
      expect(result.projectFiles?.filesRead, 1);
    });

    test('reports the attribute in the manifest of the release build type, '
        'and none of the main one where the release one sets it false, as '
        'a release build takes it', () async {
      final debuggable = manifest(attributes: ' android:debuggable="true"');
      final inRelease = await _run({
        mainManifest: templateManifest,
        _releaseManifest: debuggable,
      });
      final overridden = await _run({
        mainManifest: debuggable,
        _releaseManifest: manifest(
          attributes:
              ' android:debuggable="false" '
              'tools:replace="android:debuggable"',
        ),
      });

      expect(placedIn(inRelease), ['$_releaseManifest:3:39-3:64']);
      expect(overridden.violations, isEmpty);
    });

    test('says nothing of false, of a reference to a resource, and of the '
        'attribute outside the namespace of Android', () async {
      for (final attributes in [
        ' android:debuggable="false"',
        ' android:debuggable="@bool/debuggable"',
        ' debuggable="true"',
      ]) {
        final result = await _run({
          mainManifest: manifest(attributes: attributes),
        });

        expect(result.violations, isEmpty, reason: attributes);
      }
    });

    test('does not judge a manifest that is no well-formed XML, and names it '
        'with where it is not', () async {
      final result = await _run({
        mainManifest:
            '<manifest xmlns:android="http://schemas.android.com/apk/res/'
            'android">\n'
            '  <application android:debuggable="true">\n'
            '</manifest>\n',
      });

      expect(result.violations, isEmpty);
      expect(result.files, isEmpty);
      expect(result.projectFiles?.whyNotChecked, [
        '`$mainManifest` is not well-formed XML, so no check judged it: '
            '</manifest> where </application> is expected, at line 3.',
      ]);
    });

    test('comes after secret_in_shipped_file among the checks', () {
      expect(projectFileAnalyses[1], isA<CleartextTrafficAllowed>());
      expect(projectFileAnalyses[2], isA<DebuggableApp>());
    });
  });
}

const _releaseManifest = 'android/app/src/release/AndroidManifest.xml';

Future<AssayResult> _run(Map<String, String> files) =>
    runProjectFileCheck('debuggable_app', files);
