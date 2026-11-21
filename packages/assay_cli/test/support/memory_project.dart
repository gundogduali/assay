/// A project that exists in memory only, for the tests that need a project
/// no fixture on disk has.
library;

import 'dart:io';

import 'package:analyzer/file_system/overlay_file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;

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
/// The files are resolved for real by the analyzer library, against the Dart
/// SDK that runs the test. Nothing else on the machine takes part: the
/// project root is a directory that does not exist on disk.
Project memoryProject(
  Map<String, String> files, {
  Iterable<String> rulesOn = const [],
}) {
  final root = p.join(
    p.rootPrefix(Directory.current.absolute.path),
    'assay_memory_project',
  );
  final provider = OverlayResourceProvider(PhysicalResourceProvider.INSTANCE);
  final all = {
    'analysis_options.yaml': '',
    '.dart_tool/package_config.json': _packageConfig,
    presetPath: presetOf(rulesOn),
    ...files,
  };
  for (final MapEntry(key: path, value: content) in all.entries) {
    provider.setOverlay(
      p.normalize(p.join(root, p.joinAll(p.posix.split(path)))),
      content: content,
      modificationStamp: 0,
    );
  }
  return Project(root, resourceProvider: provider);
}

const _packageConfig = '''
{
  "configVersion": 2,
  "packages": [
    {
      "name": "memory_project",
      "rootUri": "../",
      "packageUri": "lib/",
      "languageVersion": "3.11"
    },
    {
      "name": "assay_lints",
      "rootUri": "../assay_lints/",
      "packageUri": "lib/",
      "languageVersion": "3.11"
    },
    {
      "name": "shared_options",
      "rootUri": "../shared_options/",
      "packageUri": "lib/",
      "languageVersion": "3.11"
    }
  ]
}
''';
