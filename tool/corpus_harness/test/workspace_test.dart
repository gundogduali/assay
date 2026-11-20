import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'support/fixture_corpus.dart';

Map<Object?, Object?> _pubspecOf(String package) {
  final Object? pubspec = loadYaml(
    File(p.join(package, 'pubspec.yaml')).readAsStringSync(),
  );
  return pubspec is Map<Object?, Object?> ? pubspec : const {};
}

void main() {
  test('the corpus harness is never published', () {
    expect(_pubspecOf(packageRoot())['publish_to'], 'none');
  });

  test('neither package of assay depends on the corpus harness, or keeps '
      'the corpus inside it', () {
    final packages = Directory(p.join(repositoryRoot(), 'packages'))
        .listSync()
        .whereType<Directory>()
        .where(
          (package) => File(p.join(package.path, 'pubspec.yaml')).existsSync(),
        )
        .toList();
    expect(packages, hasLength(2));

    for (final package in packages) {
      final pubspec = _pubspecOf(package.path);
      for (final section in const [
        'dependencies',
        'dev_dependencies',
        'dependency_overrides',
      ]) {
        final entries = pubspec[section];
        final names = entries is Map<Object?, Object?>
            ? entries.keys
            : const <Object?>[];
        expect(names, isNot(contains('corpus_harness')), reason: package.path);
      }
      expect(
        Directory(p.join(package.path, 'corpus')).existsSync(),
        isFalse,
        reason: package.path,
      );
    }
  });
}
