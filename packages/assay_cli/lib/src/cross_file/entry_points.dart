import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/cross_file/file_facts.dart';

/// The entry points of a project, for the cross-file checks: the Dart
/// files from which everything else that is used is reached.
///
/// A file is an entry point when one of these holds:
///
/// - it declares a top-level function `main`, wherever it is: a program
///   in `bin/`, a script in `tool/`, a test in `test/`, `integration_test/`
///   or `test_driver/`, an example, a benchmark, the program of a web app
///   in `web/`, a build hook, and the program of a Flutter app;
/// - it is `lib/main.dart`, or a file `lib/main_*.dart`, of its package,
///   with or without a `main`: the program of a Flutter app and of each of
///   its flavours, which the Flutter tool and the platform runners start,
///   and the library an analyzer plugin is loaded from;
/// - it is named `flutter_test_config.dart`, which the Flutter test runner
///   loads by itself for the tests beside and below it;
/// - a declaration of it carries `@pragma('vm:entry-point')`, which keeps
///   it for the Dart VM to call from outside Dart;
/// - it is a public library of a package with a public API (see
///   `ProjectPackages`): every Dart file in `lib/` outside `lib/src/` of a
///   publishable package, or of a project that is one member of a pub
///   workspace whose root is above it;
/// - it is not judged: it does not compile, or could not be read. What it
///   imports is still followed as far as the analyzer could read it, and a
///   file that only such a file reaches is not reported because of a
///   compile error elsewhere.
///
/// A file that an entry point reaches through an import, an export or a
/// part, directly or through other files, is reached. A library reaches
/// its parts, and a part reaches the library its `part of` names by its
/// path.
bool isEntryPoint(FileFacts file, ProjectFacts project) {
  if (!file.isJudged ||
      file.declaresMain ||
      file.holdsEntryPointAnnotation ||
      project.packages.isPublicLibrary(file.path)) {
    return true;
  }
  final inPackage = project.packages.pathInPackage(file.path);
  return _programOfAnApp.hasMatch(inPackage) ||
      _testConfiguration.hasMatch(inPackage);
}

/// `lib/main.dart` and `lib/main_<flavour>.dart`.
final _programOfAnApp = RegExp(r'^lib/main(_[^/]*)?\.dart$');

/// `flutter_test_config.dart`, in any directory.
final _testConfiguration = RegExp(r'(^|/)flutter_test_config\.dart$');

/// The absolute paths of the files of [project] that an entry point
/// reaches, the entry points among them.
Set<String> reachedFiles(ProjectFacts project) {
  final reached = <String>{};
  final waiting = [
    for (final file in project.files)
      if (isEntryPoint(file, project)) file.path,
  ];
  while (waiting.isNotEmpty) {
    final path = waiting.removeLast();
    if (!reached.add(path)) continue;
    final facts = project.byPath[path];
    if (facts != null) waiting.addAll(facts.reaches);
  }
  return reached;
}
