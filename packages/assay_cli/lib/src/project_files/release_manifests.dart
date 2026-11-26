import 'package:assay_cli/src/project_files/platform_files.dart';
import 'package:assay_cli/src/project_files/project_file_facts.dart';
import 'package:assay_cli/src/project_files/xml_elements.dart';

/// An attribute of a manifest, with the manifest it is written in.
typedef ManifestAttribute = (PlatformDocument, XmlAttribute);

/// An element of a manifest, with the manifest it is written in.
typedef ManifestElement = (PlatformDocument, XmlElement);

/// The Android manifests that a release build of the app is made of, as
/// the project-file checks read them: that of the main source set and that
/// of the release build type, which a release build merges into it.
///
/// An attribute of the application that both write is the release one's in
/// a release build, the manifest merger letting the manifest of the build
/// type win where `tools:replace` asks it to, and failing the build else.
/// The manifests of the `debug` and `profile` source sets are not read: a
/// release build does not hold them.
final class ReleaseManifests {
  /// The manifests of the release build that are there and can be read,
  /// through [facts], which are told of one that cannot be judged.
  ReleaseManifests.readFrom(ProjectFileFacts facts)
    : manifests = PlatformFiles.releaseManifestsIn(facts);

  /// The manifests, the main one first.
  final List<PlatformDocument> manifests;

  /// The attribute [localName], in the namespace of Android, of the
  /// application as a release build has it: of the last manifest that
  /// writes it, or `null` where none does.
  ManifestAttribute? attributeOf(String localName) {
    for (final manifest in manifests.reversed) {
      final attribute = _applicationOf(
        manifest,
      )?.attribute(localName, namespace: androidNamespace);
      if (attribute != null) return (manifest, attribute);
    }
    return null;
  }

  /// Each place where the attribute [localName], in the namespace of
  /// Android, of the application is written true and no later manifest
  /// writes it otherwise, in the order of the manifests.
  List<ManifestAttribute> writtenTrue(String localName) {
    final found = <ManifestAttribute>[];
    for (final manifest in manifests) {
      final attribute = _applicationOf(
        manifest,
      )?.attribute(localName, namespace: androidNamespace);
      if (attribute == null) continue;
      if (attribute.isTrue) {
        found.add((manifest, attribute));
      } else {
        found.clear();
      }
    }
    return found;
  }

  /// The components that each manifest declares in its application, in
  /// their order: its activities, activity aliases, services, broadcast
  /// receivers and content providers. One that a marker of the build tools
  /// removes from the merged manifest, `tools:node="remove"` or
  /// `"removeAll"`, is none.
  Iterable<ManifestElement> get components sync* {
    for (final manifest in manifests) {
      for (final element
          in _applicationOf(manifest)?.children ?? const <XmlElement>[]) {
        if (element.namespace == null &&
            _components.contains(element.localName) &&
            !_isRemoved(element)) {
          yield (manifest, element);
        }
      }
    }
  }

  /// The names of the elements that declare a component.
  static const _components = {
    'activity',
    'activity-alias',
    'service',
    'receiver',
    'provider',
  };

  static bool _isRemoved(XmlElement element) => switch (element
      .attribute('node', namespace: toolsNamespace)
      ?.value
      .trim()) {
    'remove' || 'removeAll' => true,
    _ => false,
  };

  /// The `<application>` of [manifest], or `null` where its root is no
  /// `<manifest>` or it declares none.
  static XmlElement? _applicationOf(PlatformDocument manifest) {
    final root = manifest.root;
    if (root.localName != 'manifest' || root.namespace != null) return null;
    return root.childrenNamed('application').firstOrNull;
  }
}
