/// The release checks on the three published packages: the one version
/// number, the version each preset pins the plugin to, the package of the
/// presets without dependencies, and what each package would publish.
///
/// Each check takes what it judges as plain values and returns what is
/// wrong, each as one sentence; nothing when all is right.
library;

/// The three packages of assay that are published, in the order in which
/// a release publishes them.
const publishedPackages = ['assay', 'assay_cli', 'assay_lints'];

/// The presets `assay_lints` ships, by name.
const presetNames = ['core', 'recommended', 'strict'];

/// The SDK constraint of `assay_lints`: the lowest SDK the plugin and the
/// program run on.
const lintsSdkConstraint = '^3.11.0';

/// The name of the program's command.
const commandName = 'assay';

/// The files every package publishes: those at its root, and the example
/// that pub.dev shows under the tab Example of the package and scores.
const filesOfEveryPackage = {
  'pubspec.yaml',
  'README.md',
  'CHANGELOG.md',
  'LICENSE',
  'example/README.md',
};

/// The sections of a pubspec that name a package it depends on.
const dependencySections = {
  'dependencies',
  'dev_dependencies',
  'dependency_overrides',
};

/// The directories below whose root each package publishes files, besides
/// [filesOfEveryPackage]: the code of the plugin and of the program.
const _publishedDirectories = {
  'assay': ['lib'],
  'assay_cli': ['bin', 'lib'],
  'assay_lints': <String>[],
};

/// What is wrong with the versions of the three packages, whose pubspecs
/// [pubspecs] holds by package name: they carry one version, `assay_cli`
/// depends on exactly that version of `assay`, and it installs the command
/// `assay`.
List<String> oneVersionProblems(Map<String, Map<Object?, Object?>> pubspecs) {
  final versions = {
    for (final package in publishedPackages)
      package: pubspecs[package]?['version'],
  };
  final version = versions['assay'];
  final program = pubspecs['assay_cli'] ?? const {};
  final dependency = _section(program, 'dependencies')['assay'];
  return [
    for (final MapEntry(key: package, value: own) in versions.entries)
      if (own is! String)
        '$package has no version.'
      else if (own != version)
        '$package is at $own, and assay at $version.',
    if (dependency != version)
      'assay_cli depends on assay at `$dependency`, and not at exactly '
          '$version.',
    if (!_installsTheCommand(program))
      'assay_cli does not install the command `$commandName`: its pubspec '
          'needs `executables: {$commandName: }`.',
  ];
}

bool _installsTheCommand(Map<Object?, Object?> pubspec) =>
    switch (pubspec['executables']) {
      final Map<Object?, Object?> executables =>
        executables.containsKey(commandName) &&
            (executables[commandName] ?? commandName) == commandName,
      _ => false,
    };

/// What is wrong with the version each preset of [presets], by name, names
/// the plugin at: it is exactly [version], the version of `assay_lints`,
/// and the plugin is not taken by path.
List<String> versionPinProblems({
  required Object? version,
  required Map<String, Object?> presets,
}) => [
  for (final name in presetNames)
    switch (_pluginEntryOf(presets[name])) {
      null => 'The preset $name has no plugins.assay entry.',
      final entry when entry.containsKey('path') =>
        'The preset $name loads the plugin by path.',
      final entry when entry['version'] != version =>
        'The preset $name pins the plugin to `${entry['version']}`, and '
            'assay_lints is at $version.',
      _ => null,
    },
].nonNulls.toList();

/// What is wrong with `assay_lints`, whose pubspec is [pubspec] and which
/// would publish [files]: it declares no dependency of any kind, its SDK
/// constraint is [lintsSdkConstraint], and it publishes the three preset
/// files and [filesOfEveryPackage], no more and no fewer.
List<String> lintsPackageProblems({
  required Map<Object?, Object?> pubspec,
  required List<String> files,
}) {
  final expected = {
    ...filesOfEveryPackage,
    for (final name in presetNames) 'lib/$name.yaml',
  };
  final sdk = _section(pubspec, 'environment')['sdk'];
  return [
    for (final section in dependencySections)
      if (pubspec.containsKey(section))
        'assay_lints has the section `$section`.',
    if (sdk != lintsSdkConstraint)
      'assay_lints asks for the SDK `$sdk`, and not `$lintsSdkConstraint`.',
    for (final file in files)
      if (!expected.contains(file)) 'assay_lints would publish `$file`.',
    for (final file in expected)
      if (!files.contains(file)) 'assay_lints would not publish `$file`.',
  ];
}

/// What [package] would publish of [files] that it must not: anything
/// but [filesOfEveryPackage] and the files below its own directories of
/// code, and anywhere a test, a fixture, a development variant or a part
/// of the corpus, each named with what it is where that is known. That the
/// files every package carries are among them is [carriedFilesProblems]'s
/// part.
List<String> leakProblems(String package, List<String> files) {
  final directories = _publishedDirectories[package] ?? const [];
  return [
    for (final file in files)
      if (_kindOf(file).isNotEmpty ||
          (!filesOfEveryPackage.contains(file) &&
              !directories.any((directory) => file.startsWith('$directory/')) &&
              !(package == 'assay_lints' && _isPresetFile(file))))
        '$package would publish `$file`${_kindOf(file)}.',
  ];
}

/// Whether [file] is a YAML file, which an options file is, by its
/// extension: `.yaml` or `.yml`.
bool isYamlFile(String file) => file.endsWith('.yaml') || file.endsWith('.yml');

bool _isPresetFile(String file) =>
    presetNames.any((name) => file == 'lib/$name.yaml');

/// What [file] is, where it is one of the things a package never
/// publishes, as words to follow its path.
String _kindOf(String file) {
  final segments = file.split('/');
  if (segments.contains('fixtures')) return ', a fixture';
  if (segments.first == 'test' || segments.last.endsWith('_test.dart')) {
    return ', a test';
  }
  if (segments.contains('development_variants')) {
    return ', a development variant';
  }
  if (segments.contains('corpus')) return ', of the corpus';
  if (segments.contains('corpus_harness')) return ', of the corpus harness';
  return '';
}

/// The development variants among the files [package] would publish,
/// where [optionsOf] gives the content of a published options file by its
/// path and null for any other file: a file in a directory
/// `development_variants`, and an options file that loads the plugin by
/// path.
List<String> variantProblems(
  String package,
  List<String> files,
  Object? Function(String file) optionsOf,
) => [
  for (final file in files)
    if (file.split('/').contains('development_variants') ||
        (_pluginEntryOf(optionsOf(file))?.containsKey('path') ?? false))
      '$package would publish the development variant `$file`.',
];

/// The `plugins.assay` entry of the options file [options], where it is a
/// map.
Map<Object?, Object?>? _pluginEntryOf(Object? options) {
  if (options case {'plugins': {'assay': final Map<Object?, Object?> entry}}) {
    return entry;
  }
  return null;
}

Map<Object?, Object?> _section(Map<Object?, Object?> pubspec, String key) =>
    switch (pubspec[key]) {
      final Map<Object?, Object?> section => section,
      _ => const {},
    };

/// The texts of the readme and the changelog of a package, each null
/// where it is missing.
typedef CarriedTexts = ({String? readme, String? changelog});

/// What is wrong with the files every package carries, for [package] at
/// [version] that would publish [files]: each of [filesOfEveryPackage] is
/// among them, the first entry of the changelog of [texts] is the version,
/// and an activation of the program at a version that its readme shows is
/// at that version.
List<String> carriedFilesProblems(
  String package, {
  required Object? version,
  required List<String> files,
  required CarriedTexts texts,
}) {
  final first = RegExp(
    r'^## (\S+)',
    multiLine: true,
  ).firstMatch(texts.changelog ?? '')?.group(1);
  final activations = RegExp(
    r'activate assay_cli (\d\S*)',
  ).allMatches(texts.readme ?? '');
  return [
    for (final file in filesOfEveryPackage)
      if (!files.contains(file)) '$package would not publish `$file`.',
    if (texts.changelog != null && first != version)
      'The first entry of the changelog of $package is `${first ?? 'none'}`, and the '
          'package is at $version.',
    for (final activation in activations)
      if (activation.group(1) != version)
        'The readme of $package activates assay_cli '
            '${activation.group(1)}, and the package is at $version.',
  ];
}
