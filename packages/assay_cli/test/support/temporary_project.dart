/// A project in a temporary directory on disk, for the tests of a command
/// that need a project no fixture has.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'fixtures.dart';

/// The pubspec of a temporary project that is a package which can be
/// published, as a package is unless its pubspec says otherwise.
///
/// The cross-file checks take the public libraries of such a package, its
/// files in `lib/` outside `lib/src/`, for its API, which code outside the
/// project uses: they report neither such a file nor what it declares. So
/// a project of a few files in `lib/` with this pubspec holds no result of
/// them. A test of the gate or of the baseline that is not about the
/// cross-file checks gives its project this pubspec; without one, a file
/// is in no package, and every file that no entry point reaches is
/// reported.
const Map<String, String> publishablePackage = {
  'pubspec.yaml': 'name: temporary_project\n',
};

/// Creates a project made of [files], the text of each file by its path
/// relative to the project root, with forward slashes, and returns its root
/// directory. The directory is deleted when the test is over.
///
/// The project has the `assay_lints` package of this workspace among its
/// packages, as a project that adopts a preset has it, so that the address
/// `package:assay_lints/core.yaml` is the preset file the package ships. It
/// has no `assay` package: a project does not depend on the rules and the
/// plugin.
Future<String> temporaryProject(Map<String, String> files) async {
  final root = await Directory.systemTemp.createTemp('assay_project_');
  addTearDown(() => root.delete(recursive: true));
  final all = {
    '.dart_tool/package_config.json': jsonEncode({
      'configVersion': 2,
      'packages': [
        {
          'name': 'assay_lints',
          'rootUri': '${p.toUri(presetPackageRoot())}',
          'packageUri': 'lib/',
          'languageVersion': '3.11',
        },
        {
          'name': 'temporary_project',
          'rootUri': '../',
          'packageUri': 'lib/',
          'languageVersion': '3.11',
        },
      ],
    }),
    ...files,
  };
  for (final MapEntry(key: path, value: content) in all.entries) {
    final file = File(p.join(root.path, p.joinAll(p.posix.split(path))));
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
  }
  // A temporary directory can be reached through a link; the analyzer names
  // files by the path behind it.
  return root.resolveSymbolicLinks();
}
