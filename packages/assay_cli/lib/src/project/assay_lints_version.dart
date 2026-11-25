import 'package:analyzer/file_system/file_system.dart';
import 'package:assay/assay.dart';
import 'package:yaml/yaml.dart';

/// The version in the pubspec of the `assay_lints` package whose preset
/// library is the file at [library], read through [provider]: the package
/// root is the directory above the package's library directory.
///
/// `null` when the pubspec cannot be read, is not YAML, or does not name
/// the package with a version.
String? assayLintsVersionAt(String library, ResourceProvider provider) {
  final paths = provider.pathContext;
  // The file is in the package's library directory, directly below the
  // package root.
  final packageRoot = paths.dirname(paths.dirname(library));
  final pubspec = provider.getFile(paths.join(packageRoot, 'pubspec.yaml'));
  try {
    return switch (loadYaml(pubspec.readAsStringSync())) {
      YamlMap(
        value: {'name': Preset.package, 'version': final String version},
      ) =>
        version,
      _ => null,
    };
  } on FileSystemException {
    // No pubspec to read a version from.
    return null;
  } on YamlException {
    // A pubspec that is not YAML states no version.
    return null;
  }
}
