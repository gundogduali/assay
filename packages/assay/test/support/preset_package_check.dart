/// The check that keeps `assay_lints` a package of preset files and nothing
/// else.
library;

/// The preset files `assay_lints` ships, by their paths in the package.
const presetFiles = {
  'lib/core.yaml',
  'lib/recommended.yaml',
  'lib/strict.yaml',
};

/// The files every package carries, by their paths in the package: those
/// at its root, and the example that pub.dev shows under its tab Example.
const filesOfEveryPackage = {
  'pubspec.yaml',
  'README.md',
  'CHANGELOG.md',
  'LICENSE',
  'example/README.md',
};

/// The sections of a pubspec that name a package the pubspec's own package
/// depends on, in whatever way.
const dependencySections = {
  'dependencies',
  'dev_dependencies',
  'dependency_overrides',
};

/// What keeps a package from being what `assay_lints` has to be, each as one
/// sentence; none when nothing does.
///
/// [pubspec] is the pubspec of the package, and [files] the files it would
/// publish, each by its path in the package with forward slashes.
///
/// The package declares no dependency of any kind, a development dependency
/// included: a project that adopts a preset then takes nothing into its own
/// dependency resolution. It holds the preset files and the files every
/// package carries, and no other file, so no Dart code either.
List<String> presetPackageProblems({
  required Map<Object?, Object?> pubspec,
  required Iterable<String> files,
}) => [
  for (final section in dependencySections)
    if (pubspec.containsKey(section)) 'The pubspec has the section `$section`.',
  for (final preset in presetFiles)
    if (!files.contains(preset)) 'The preset file `$preset` is missing.',
  for (final file in files)
    if (file.endsWith('.dart'))
      'The file `$file` is Dart code.'
    else if (!presetFiles.contains(file) && !filesOfEveryPackage.contains(file))
      'The file `$file` is neither a preset file nor a file every package '
          'carries.',
];
