/// `exported_component_without_permission` on small projects on disk: the
/// components that any app can start, and the permissions, filters,
/// defaults and markers it leaves alone.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/platform_projects.dart';

void main() {
  group('exported_component_without_permission', () {
    test('gives a result the fingerprint of its component and its '
        'attribute, which another attribute on its line does not change and '
        'another name of the component does', () async {
      final result = await _run({
        mainManifest: manifest(components: _service('.Sync')),
      });
      final edited = await _run({
        mainManifest: manifest(
          components: _service('.Sync', more: 'android:enabled="true" '),
        ),
      });
      final renamed = await _run({
        mainManifest: manifest(components: _service('.Upload')),
      });

      final fingerprint = result.violations.single.fingerprint;
      expect(edited.violations.single.fingerprint, fingerprint);
      expect(renamed.violations.single.fingerprint, isNot(fingerprint));
    });

    test('says nothing of the manifest of the template, whose main activity '
        'is exported with the filter of the launcher', () async {
      final result = await _run({mainManifest: templateManifest});

      expect(result.violations, isEmpty);
    });

    test('reports an exported service, broadcast receiver and content '
        'provider with no permission, at the attribute, each with what any '
        'app can do with it, a filter of intents among them', () async {
      final result = await _run({
        mainManifest: manifest(
          components:
              '        <service android:name=".Sync" '
              'android:exported="true"/>\n'
              '        <receiver android:name=".Boot" '
              'android:exported="true">\n'
              '            <intent-filter>\n'
              '                <action android:name="shop.SYNC"/>\n'
              '            </intent-filter>\n'
              '        </receiver>\n'
              '        <provider android:name=".Orders" '
              'android:authorities="shop.orders" android:exported="true"/>\n',
        ),
      });

      expect(placedIn(result), [
        '$mainManifest:4:39-4:62',
        '$mainManifest:5:40-5:63',
        '$mainManifest:10:76-10:99',
      ]);
      expect(messagesOf(result), [
        'The service .Sync is exported with no permission: any app on the '
            'device can start it or bind to it.',
        'The broadcast receiver .Boot is exported with no permission: any '
            'app on the device can send it a broadcast.',
        'The content provider .Orders is exported with no permission: any '
            'app on the device can read and change its data.',
      ]);
      expect(
        result.violations.first.howToFix,
        ExportedComponentWithoutPermission.howToFix,
      );
    });

    test('says nothing of a component that a permission protects: its own, '
        'one of reading or writing of a provider, or that of the '
        'application', () async {
      final own = await _run({
        mainManifest: manifest(
          components:
              '        <service android:name=".Sync" android:exported="true" '
              'android:permission="shop.permission.SYNC"/>\n'
              '        <provider android:name=".Orders" '
              'android:exported="true" '
              'android:readPermission="shop.permission.READ"/>\n',
        ),
      });
      final ofTheApplication = await _run({
        mainManifest: manifest(
          attributes: ' android:permission="shop.permission.ANY"',
          components:
              '        <receiver android:name=".Boot" '
              'android:exported="true"/>\n',
        ),
      });

      expect(own.violations, isEmpty);
      expect(ofTheApplication.violations, isEmpty);
    });

    test('reports an exported activity and activity alias with no filter of '
        'intents, which any app can start by its name, and nothing of one '
        'with a filter, which other apps start by it', () async {
      final result = await _run({
        mainManifest: manifest(
          components:
              '        <activity android:name=".Admin" '
              'android:exported="true"/>\n'
              '        <activity-alias android:name=".Shortcut" '
              'android:targetActivity=".Admin" android:exported="true"/>\n'
              '        <activity android:name=".Link" '
              'android:exported="true">\n'
              '            <intent-filter>\n'
              '                <action '
              'android:name="android.intent.action.VIEW"/>\n'
              '            </intent-filter>\n'
              '        </activity>\n',
        ),
      });

      expect(messagesOf(result), [
        'The activity .Admin is exported with no permission and no filter of '
            'intents: any app on the device can start it by its name.',
        'The activity alias .Shortcut is exported with no permission and no '
            'filter of intents: any app on the device can start it by its '
            'name.',
      ]);
    });

    test('says nothing of a service whose every filter names only the '
        'actions by which the media controllers of other apps reach it, nor '
        'of a receiver of media buttons alone: they are exported to work, '
        'and no permission of their callers exists', () async {
      final result = await _run({
        mainManifest: manifest(
          components:
              '${_component('service', '.Browser', ['android.media.browse.MediaBrowserService'])}'
              '${_component('service', '.Playback', ['androidx.media3.session.MediaSessionService', 'android.media.browse.MediaBrowserService'])}'
              '${_component('service', '.Library', ['androidx.media3.session.MediaLibraryService'])}'
              '${_component('service', '.Buttons', ['android.intent.action.MEDIA_BUTTON'])}'
              '${_component('receiver', '.MediaButtons', ['android.intent.action.MEDIA_BUTTON'])}',
        ),
      });

      expect(result.violations, isEmpty);
    });

    test('reports a media service whose filter adds an action of its own, a '
        'receiver of a broadcast that only the system sends, which reaches '
        'one that is not exported, a receiver with a media action of a '
        'service, and a filter with no action', () async {
      final result = await _run({
        mainManifest: manifest(
          components:
              '${_component('service', '.Playback', ['android.media.browse.MediaBrowserService', 'shop.PLAY'])}'
              '${_component('receiver', '.Boot', ['android.intent.action.BOOT_COMPLETED'])}'
              '${_component('receiver', '.Browser', ['android.media.browse.MediaBrowserService'])}'
              '${_component('service', '.Empty', [])}'
              '        <service android:name=".Two" android:exported="true">\n'
              '            <intent-filter>\n'
              '                <action '
              'android:name="android.media.browse.MediaBrowserService"/>\n'
              '            </intent-filter>\n'
              '            <intent-filter>\n'
              '                <action android:name="shop.SYNC"/>\n'
              '            </intent-filter>\n'
              '        </service>\n',
        ),
      });

      expect(messagesOf(result), [
        for (final (kind, name) in [
          ('service', '.Playback'),
          ('broadcast receiver', '.Boot'),
          ('broadcast receiver', '.Browser'),
          ('service', '.Empty'),
          ('service', '.Two'),
        ])
          startsWith('The $kind $name is exported with no permission'),
      ]);
    });

    test('says nothing of a component not exported, of one whose export is '
        'left to the default, nor of one that a marker of the build tools '
        'removes', () async {
      final result = await _run({
        mainManifest: manifest(
          components:
              '        <service android:name=".Sync" '
              'android:exported="false"/>\n'
              '        <service android:name=".Upload"/>\n'
              '        <receiver android:name="lib.Receiver" '
              'android:exported="true" tools:node="remove"/>\n',
        ),
      });

      expect(result.violations, isEmpty);
    });

    test('reads the components of the release manifest as well, and none of '
        'the debug one', () async {
      final exported = manifest(
        components:
            '        <service android:name=".Sync" '
            'android:exported="true"/>\n',
      );
      final result = await _run({
        mainManifest: templateManifest,
        'android/app/src/release/AndroidManifest.xml': exported,
        'android/app/src/debug/AndroidManifest.xml': exported,
      });

      expect(placedIn(result), [
        'android/app/src/release/AndroidManifest.xml:4:39-4:62',
      ]);
    });
  });
}

/// A service named [name], exported, with [more] attributes before the
/// export.
String _service(String name, {String more = ''}) =>
    '        <service android:name="$name" ${more}android:exported="true"/>\n';

Future<AssayResult> _run(Map<String, String> files) =>
    runProjectFileCheck('exported_component_without_permission', files);

/// A component of [kind] named [name], exported, with one filter of
/// intents that names [actions].
String _component(String kind, String name, List<String> actions) =>
    '        <$kind android:name="$name" android:exported="true">\n'
    '            <intent-filter>\n'
    '${[for (final action in actions) '                <action android:name="$action"/>\n'].join()}'
    '            </intent-filter>\n'
    '        </$kind>\n';
