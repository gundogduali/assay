import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/import_check.dart';
import 'support/workspace.dart';

void main() {
  group('the public-API check', () {
    test("fails on an import of the analyzer's internal libraries", () {
      const source = '''
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/src/dart/ast/ast.dart';
import 'package:analysis_server_plugin/src/registry.dart' as registry;
''';

      expect(internalImports(source, ownPackage: 'assay'), [
        'package:analyzer/src/dart/ast/ast.dart',
        'package:analysis_server_plugin/src/registry.dart',
      ]);
    });

    test('fails on an export, a part and a conditional import alike', () {
      const source = '''
import 'plain.dart'
    if (dart.library.io) 'package:analyzer/src/generated/engine.dart';
export 'package:analyzer/src/lint/linter.dart' show Linter;
part 'package:analyzer_plugin/src/utilities/part.dart';
''';

      expect(internalImports(source, ownPackage: 'assay'), [
        'package:analyzer/src/generated/engine.dart',
        'package:analyzer/src/lint/linter.dart',
        'package:analyzer_plugin/src/utilities/part.dart',
      ]);
    });

    test('fails on any library of a package that is internal as a whole', () {
      const source = '''
import 'package:_fe_analyzer_shared/src/scanner/token.dart';
''';

      expect(internalImports(source, ownPackage: 'assay'), [
        'package:_fe_analyzer_shared/src/scanner/token.dart',
      ]);
    });

    test("allows public libraries, the SDK and the package's own "
        'internal libraries', () {
      const source = '''
import 'dart:io';

import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/file_system/overlay_file_system.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'src/rules/avoid_non_null_assertion.dart';
''';

      expect(internalImports(source, ownPackage: 'assay'), isEmpty);
    });
  });

  test("no package of the workspace imports another package's internal "
      'libraries', () {
    final packages = workspacePackages();
    expect(packages.keys, containsAll(['assay', 'assay_cli']));

    final offences = <String>[];
    var filesRead = 0;
    for (final MapEntry(key: package, value: root) in packages.entries) {
      for (final file in _dartFilesOf(root)) {
        filesRead++;
        final imports = internalImports(
          file.readAsStringSync(),
          ownPackage: package,
        );
        offences.addAll([
          for (final address in imports)
            '${p.relative(file.path, from: root)} of $package: $address',
        ]);
      }
    }

    expect(filesRead, greaterThan(0));
    expect(offences, isEmpty);
  });
}

/// The Dart files a package is made of: its libraries, programs and tests.
Iterable<File> _dartFilesOf(String packageRoot) sync* {
  for (final part in const ['lib', 'bin', 'test']) {
    final directory = Directory(p.join(packageRoot, part));
    if (!directory.existsSync()) continue;
    yield* directory
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => p.extension(file.path) == '.dart');
  }
}
