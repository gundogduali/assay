import 'package:test/test.dart';

import 'support/dependency_check.dart';
import 'support/workspace.dart';

void main() {
  group('the dependency check', () {
    const graph = {
      'analyzer': ['meta', 'yaml'],
      'analysis_server_plugin': ['analyzer', 'analyzer_plugin'],
      'analyzer_plugin': ['analyzer', 'dart_style'],
      'dart_style': ['analyzer', 'args'],
      'yaml': ['source_span'],
      'args': <String>[],
      'cli_helper': ['args', 'path'],
    };

    test('allows the analyzer packages', () {
      expect(
        disallowedDependencies(['analyzer', 'analysis_server_plugin'], graph),
        isEmpty,
      );
    });

    test('allows a package the analyzer brings in, directly or further '
        'down', () {
      expect(disallowedDependencies(['meta', 'source_span'], graph), isEmpty);
    });

    test('fails on a package nothing of the analyzer brings in', () {
      expect(disallowedDependencies(['analyzer', 'path'], graph), ['path']);
    });

    test('fails on a package that only the plugin packages bring in', () {
      expect(disallowedDependencies(['dart_style', 'args'], graph), [
        'dart_style',
        'args',
      ]);
    });

    test('fails on a package that only another dependency brings in', () {
      expect(disallowedDependencies(['cli_helper', 'meta'], graph), [
        'cli_helper',
      ]);
    });
  });

  group('assay', () {
    final pubspec = readPubspec(workspacePackages()['assay'] ?? '');
    final dependencies = pubspecSection(pubspec, 'dependencies');

    test('depends on nothing beyond the analyzer packages and what the '
        'analyzer brings in', () {
      expect(dependencies.keys, containsAll(analyzerPackages));
      expect(
        disallowedDependencies(dependencies.keys, resolvedDependencyGraph()),
        isEmpty,
      );
    });

    test('supports Dart 3.11 and the agreed range of analyzer packages', () {
      expect(pubspecSection(pubspec, 'environment')['sdk'], '^3.11.0');
      // The lowest pair that resolves: analyzer 14.2.0 is retracted, and
      // analysis_server_plugin 0.3.21 allows no other analyzer.
      expect(dependencies['analysis_server_plugin'], '^0.3.22');
      expect(dependencies['analyzer'], '>=14.3.0 <15.0.0');
    });
  });
}
