import 'package:assay/assay.dart';
import 'package:assay_cli/src/project_files/project_file_analysis.dart';
import 'package:assay_cli/src/project_files/project_file_facts.dart';
import 'package:assay_cli/src/project_files/release_manifests.dart';
import 'package:assay_cli/src/project_files/xml_elements.dart';

/// `exported_component_without_permission`: an Android component that any
/// app on the device can start, written `android:exported="true"` in a
/// manifest that a release build is made of (see [ReleaseManifests]), with
/// no permission that a caller needs.
///
/// It reports a service, a broadcast receiver and a content provider so
/// exported with no `android:permission`, and a provider also with no
/// `android:readPermission` or `android:writePermission`; and an activity
/// or an activity alias so exported with no permission and no
/// `<intent-filter>`. An activity with a filter is exported to work: the
/// launcher starts the main one by its filter, and a deep link reaches one
/// by its filter. So is a service or a receiver whose every filter names
/// only the actions by which the media controllers of other apps reach it
/// (see [mediaActions]): the system's media controls, a Bluetooth device,
/// a watch or a car bind to a media browser or a media session, and a
/// headset's buttons reach a receiver of media buttons, and none of them
/// holds a permission the app could ask for; Android's documentation has
/// the app decide in the session which callers it serves. The permission
/// of the application, which applies to each component that has none of
/// its own, protects them all.
///
/// A receiver of a broadcast that only the system sends, such as the end
/// of booting, needs no export: a receiver that is not exported still
/// receives what the system sends it.
///
/// An absent `android:exported` is the default of the platform and no
/// result: a component with no filter is not exported, and the build
/// refuses one with a filter and no value for apps of Android 12 and
/// later. A component that a marker of the build tools removes,
/// `tools:node="remove"`, is none.
final class ExportedComponentWithoutPermission implements ProjectFileAnalysis {
  /// Creates the check.
  const ExportedComponentWithoutPermission();

  /// The actions by which the media controllers of other apps reach a
  /// component, by its kind, as Android's documentation of media apps
  /// declares them: a media browser service of the platform, a media
  /// session service or media library service of Media3, and media
  /// buttons, which a service or a receiver can take.
  static const Map<String, Set<String>> mediaActions = {
    'service': {
      'android.media.browse.MediaBrowserService',
      'androidx.media3.session.MediaSessionService',
      'androidx.media3.session.MediaLibraryService',
      _mediaButton,
    },
    'receiver': {_mediaButton},
  };

  static const _mediaButton = 'android.intent.action.MEDIA_BUTTON';

  /// How to fix a result of the check.
  static const howToFix =
      'Set android:exported to false where no other app needs the '
      'component; else require a permission of its callers with '
      'android:permission, of the signature level for apps of your own.';

  @override
  ProjectFileCheck get check =>
      ProjectFileCheck.exportedComponentWithoutPermission;

  @override
  List<ProjectFileFinding> findingsIn(
    ProjectFileFacts facts,
    RuleParameters parameters,
  ) {
    final manifests = ReleaseManifests.readFrom(facts);
    final permission = manifests.attributeOf('permission');
    if (permission != null && permission.$2.value.trim().isNotEmpty) {
      return const [];
    }
    return [
      for (final (manifest, component) in manifests.components)
        if (_exportedUnprotected(component) case final exported?)
          manifest.findingAt(
            exported.start,
            exported.end,
            message: _messageOf(component),
            howToFix: howToFix,
          ),
    ];
  }

  /// The attribute that exports [component] where it is exported with no
  /// permission and, for an activity, no filter of intents; else `null`.
  static XmlAttribute? _exportedUnprotected(XmlElement component) {
    final exported = component.attribute(
      'exported',
      namespace: androidNamespace,
    );
    if (exported == null || !exported.isTrue) return null;
    final kind = component.localName;
    final permissions = kind == 'provider' ? _ofProviders : _ofComponents;
    if (permissions.any((name) => _names(component, name))) return null;
    final filters = component.childrenNamed('intent-filter').toList();
    if (_activities.contains(kind) && filters.isNotEmpty) return null;
    if (_reachedByMediaControllers(kind, filters)) return null;
    return exported;
  }

  /// Whether a component of [kind] whose filters of intents are [filters]
  /// is reached by the media controllers of other apps alone: it has a
  /// filter, and each names one action at least and only actions of
  /// [mediaActions].
  static bool _reachedByMediaControllers(
    String kind,
    List<XmlElement> filters,
  ) {
    final actions = mediaActions[kind];
    if (actions == null || filters.isEmpty) return false;
    return filters.every((filter) {
      final named = [
        for (final action in filter.childrenNamed('action'))
          action.attribute('name', namespace: androidNamespace)?.value.trim(),
      ];
      return named.isNotEmpty && named.every(actions.contains);
    });
  }

  /// Whether [component] names a permission in its attribute [name].
  static bool _names(XmlElement component, String name) =>
      component
          .attribute(name, namespace: androidNamespace)
          ?.value
          .trim()
          .isNotEmpty ??
      false;

  /// The attributes of a permission of a component.
  static const _ofComponents = ['permission'];

  /// The attributes of a permission of a content provider.
  static const _ofProviders = [
    'permission',
    'readPermission',
    'writePermission',
  ];

  /// What a result of [component] says: what it is, its name where it has
  /// one, and what any app can do with it.
  static String _messageOf(XmlElement component) {
    final kind = component.localName;
    final what = _kinds[kind] ?? kind;
    final name =
        component.attribute('name', namespace: androidNamespace)?.value ?? '';
    final named = name.trim().isEmpty ? 'This $what' : 'The $what $name';
    final unprotected = _activities.contains(kind)
        ? 'no permission and no filter of intents'
        : 'no permission';
    return '$named is exported with $unprotected: ${_doing[kind] ?? ''}';
  }

  /// The kinds of component that an app starts as the screens of another,
  /// by the filter of its intents.
  static const _activities = {'activity', 'activity-alias'};

  /// The words of each kind of component.
  static const _kinds = {
    'activity': 'activity',
    'activity-alias': 'activity alias',
    'service': 'service',
    'receiver': 'broadcast receiver',
    'provider': 'content provider',
  };

  /// What any app can do with each kind of component, exported with no
  /// permission and, for an activity, no filter of intents.
  static const _doing = {
    'activity': 'any app on the device can start it by its name.',
    'activity-alias': 'any app on the device can start it by its name.',
    'service': 'any app on the device can start it or bind to it.',
    'receiver': 'any app on the device can send it a broadcast.',
    'provider': 'any app on the device can read and change its data.',
  };
}
