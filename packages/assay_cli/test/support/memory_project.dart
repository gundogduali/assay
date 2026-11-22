/// A project that exists in memory only, for the tests that need a project
/// no fixture on disk has.
library;

import 'dart:convert';
import 'dart:io';

import 'package:analyzer/file_system/overlay_file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;

import 'stand_in_packages.dart';

/// The line by which the root options file of a memory project adopts the
/// preset that the project's own `assay_lints` package ships.
const adoptsPreset = 'include: package:assay_lints/core.yaml\n';

/// Where a memory project holds the preset file of its `assay_lints`
/// package: the file at the address `package:assay_lints/core.yaml`, by its
/// path relative to the project root.
const presetPath = 'assay_lints/lib/core.yaml';

/// The text of a preset file that switches on the rules named [rules].
String presetOf(Iterable<String> rules) => [
  'plugins:',
  '  assay:',
  '    version: 0.1.0',
  '    diagnostics:',
  for (final rule in rules) '      $rule: true',
  '',
].join('\n');

/// A project made of [files]: the text of each file by its path relative to
/// the project root, with forward slashes.
///
/// The project has an `assay_lints` package of its own among its packages,
/// whose `core` preset switches on the rules named [rulesOn]: a test judges
/// with rules that the preset of the real package does not hold. A project whose
/// root options file is [adoptsPreset] has exactly those rules on.
///
/// With [usesFlutter], the project uses Flutter: it has the stand-in
/// packages among its packages, `flutter` among them, each in memory at its
/// [standInPackageRoot]. Without it the project has no such package, as a
/// project that does not use Flutter has none.
///
/// The files are resolved for real by the analyzer library, against the Dart
/// SDK that runs the test. Nothing else on the machine takes part: the
/// project root is a directory that does not exist on disk.
Project memoryProject(
  Map<String, String> files, {
  Iterable<String> rulesOn = const [],
  bool usesFlutter = false,
}) {
  final root = p.join(_memoryRoot, 'assay_memory_project');
  final provider = OverlayResourceProvider(PhysicalResourceProvider.INSTANCE);
  final standIns = usesFlutter ? standInPackages : const <String, Never>{};
  final all = {
    'analysis_options.yaml': '',
    '.dart_tool/package_config.json': _packageConfig(standIns.keys),
    presetPath: presetOf(rulesOn),
    ...files,
  };
  for (final MapEntry(key: path, value: content) in all.entries) {
    _hold(provider, root, path, content);
  }
  for (final MapEntry(key: package, value: files) in standIns.entries) {
    for (final MapEntry(key: path, value: content) in files.entries) {
      _hold(provider, standInPackageRoot(package), path, content);
    }
  }
  return Project(root, resourceProvider: provider);
}

/// Where a memory project that uses Flutter holds the stand-in package named
/// [package]: a directory beside the project root, so that the files of the
/// package are no files of the project.
String standInPackageRoot(String package) =>
    p.join(_memoryRoot, 'assay_stand_in_packages', package);

/// The directory the memory project and its stand-in packages are in. It is
/// the root of the file system, where nothing of theirs exists on disk.
final String _memoryRoot = p.rootPrefix(Directory.current.absolute.path);

/// Holds [content] in memory as the file at [path], a path relative to
/// [root] with forward slashes.
void _hold(
  OverlayResourceProvider provider,
  String root,
  String path,
  String content,
) => provider.setOverlay(
  p.normalize(p.join(root, p.joinAll(p.posix.split(path)))),
  content: content,
  modificationStamp: 0,
);

/// The package configuration of a memory project that has the stand-in
/// packages named [standIns] among its packages.
String _packageConfig(Iterable<String> standIns) => jsonEncode({
  'configVersion': 2,
  'packages': [
    for (final (name, rootUri) in [
      ('memory_project', '../'),
      ('assay_lints', '../assay_lints/'),
      ('shared_options', '../shared_options/'),
      for (final package in standIns)
        (package, '${p.toUri(standInPackageRoot(package))}/'),
    ])
      {
        'name': name,
        'rootUri': rootUri,
        'packageUri': 'lib/',
        'languageVersion': '3.11',
      },
  ],
});
