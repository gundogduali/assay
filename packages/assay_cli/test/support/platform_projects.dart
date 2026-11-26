/// Small projects on disk with the platform files of an app, and runs of
/// one project-file check on them, for the tests of the checks of the
/// platform files.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import 'temporary_project.dart';

/// The path of the manifest of the main source set.
const mainManifest = 'android/app/src/main/AndroidManifest.xml';

/// An Android manifest whose application has the attributes [attributes],
/// such as `android:debuggable="true"`, and holds [components], the
/// elements written inside it.
String manifest({String attributes = '', String components = ''}) =>
    '<manifest xmlns:android="http://schemas.android.com/apk/res/android"\n'
    '    xmlns:tools="http://schemas.android.com/tools">\n'
    '    <application android:label="shop"$attributes>\n'
    '$components'
    '    </application>\n'
    '</manifest>\n';

/// The manifest of the main source set of an app that Flutter's template
/// makes: an exported main activity with the filter of the launcher, and
/// no attribute of clear text, debugging or backups.
const templateManifest = r'''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application
        android:label="shop"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:taskAffinity=""
            android:theme="@style/LaunchTheme">
            <!-- Specifies an Android theme to apply to this Activity as soon
                 as the Android process has started. -->
            <meta-data
              android:name="io.flutter.embedding.android.NormalTheme"
              android:resource="@style/NormalTheme"
              />
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
        <meta-data
            android:name="flutterEmbedding"
            android:value="2" />
    </application>
    <queries>
        <intent>
            <action android:name="android.intent.action.PROCESS_TEXT"/>
            <data android:mimeType="text/plain"/>
        </intent>
    </queries>
</manifest>
''';

/// A property list in the XML format, as an `Info.plist` is written, whose
/// dictionary holds [entries], the keys and values written inside it.
String infoPlist(String entries) =>
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" '
    '"http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
    '<plist version="1.0">\n'
    '<dict>\n'
    '\t<key>CFBundleName</key>\n'
    '\t<string>shop</string>\n'
    '$entries'
    '</dict>\n'
    '</plist>\n';

/// Runs the project-file check named [check] on a temporary project made
/// of [files], which adopts the core preset and sets [options] under
/// `assay: project_files:` of its options file.
Future<AssayResult> runProjectFileCheck(
  String check,
  Map<String, String> files, {
  String options = '',
}) async {
  final root = await temporaryProject({
    'analysis_options.yaml':
        'include: package:assay_lints/core.yaml\n'
        '${options.isEmpty ? '' : 'assay:\n  project_files:\n$options'}',
    'pubspec.yaml': 'name: shop\npublish_to: none\n',
    ...files,
  });
  final project = Project(root);
  addTearDown(project.dispose);
  return ProjectFileChecks(
    Engine(rules: ruleRegistry),
  ).run(project, project.readConfiguration(ruleRegistry), only: {check});
}

/// Each violation of [result] as `<file>:<range>`.
List<String> placedIn(AssayResult result) => [
  for (final violation in result.violations)
    '${violation.file}:${violation.range}',
];

/// The message of each violation of [result].
List<String> messagesOf(AssayResult result) => [
  for (final violation in result.violations) violation.message,
];
