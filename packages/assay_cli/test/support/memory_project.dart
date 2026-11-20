/// A project that exists in memory only, for the tests that need a project
/// no fixture on disk has.
library;

import 'dart:io';

import 'package:analyzer/file_system/overlay_file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;

/// The plugin entry that switches on the rules named [rules], as a project
/// writes it in its own options file when it adopts no preset.
String pluginEntry(Iterable<String> rules) => [
  'plugins:',
  '  assay:',
  '    path: assay',
  '    diagnostics:',
  for (final rule in rules) '      $rule: true',
  '',
].join('\n');

/// A project made of [files]: the text of each file by its path relative to
/// the project root, with forward slashes.
///
/// The files are resolved for real by the analyzer library, against the Dart
/// SDK that runs the test. Nothing else on the machine takes part: the
/// project root is a directory that does not exist on disk.
Project memoryProject(Map<String, String> files) {
  final root = p.join(
    p.rootPrefix(Directory.current.absolute.path),
    'assay_memory_project',
  );
  final provider = OverlayResourceProvider(PhysicalResourceProvider.INSTANCE);
  final all = {
    'analysis_options.yaml': '',
    '.dart_tool/package_config.json': _packageConfig,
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
      "name": "shared_options",
      "rootUri": "../shared_options/",
      "packageUri": "lib/",
      "languageVersion": "3.11"
    }
  ]
}
''';
