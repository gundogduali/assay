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
/// by its filter. The permission of the application, which applies to each
/// component that has none of its own, protects them all.
///
/// An absent `android:exported` is the default of the platform and no
/// result: a component with no filter is not exported, and the build
/// refuses one with a filter and no value for apps of Android 12 and
/// later. A component that a marker of the build tools removes,
/// `tools:node="remove"`, is none.
final class ExportedComponentWithoutPermission implements ProjectFileAnalysis {
  /// Creates the check.
  const ExportedComponentWithoutPermission();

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
    if (_activities.contains(kind) &&
        component.childrenNamed('intent-filter').isNotEmpty) {
      return null;
    }
    return exported;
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
