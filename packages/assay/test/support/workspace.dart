/// Where assay's workspace and its packages are on disk, for the checks that
/// read the workspace's own files.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// The directory that holds the workspace's resolution: the parent of the
/// `.dart_tool` directory the running test was resolved from.
String workspaceRoot() {
  final packageConfig = Isolate.packageConfigSync;
  if (packageConfig == null) {
    throw StateError('The test runs without a package configuration.');
  }
  return p.dirname(p.dirname(packageConfig.toFilePath()));
}

/// The root directory of each package of the workspace, by package name:
/// every member the workspace's root pubspec lists, the two published
/// packages and the tools beside them.
Map<String, String> workspacePackages() {
  final root = workspaceRoot();
  final members = readPubspec(root)['workspace'];
  if (members is! List<Object?>) {
    throw FormatException('No list of workspace members', root);
  }
  return {
    for (final member in members.whereType<String>())
      _nameOf(readPubspec(_memberRoot(root, member)), member): _memberRoot(
        root,
        member,
      ),
  };
}

String _memberRoot(String root, String member) =>
    p.joinAll([root, ...p.posix.split(member)]);

/// The pubspec of the package at [packageRoot], as a map.
Map<Object?, Object?> readPubspec(String packageRoot) {
  final file = File(p.join(packageRoot, 'pubspec.yaml'));
  final Object? pubspec = loadYaml(file.readAsStringSync());
  if (pubspec is! Map<Object?, Object?>) {
    throw FormatException('Not a map', file.path);
  }
  return pubspec;
}

/// The entries of the section [section] of [pubspec], such as its
/// `dependencies`: each name with the constraint written for it.
Map<String, Object?> pubspecSection(
  Map<Object?, Object?> pubspec,
  String section,
) {
  final entries = pubspec[section];
  if (entries is! Map<Object?, Object?>) return const {};
  return {
    for (final MapEntry(:key, :value) in entries.entries)
      if (key is String) key: value,
  };
}

/// The dependency graph pub resolved for the workspace: every package with
/// the packages it depends on, development dependencies left out.
Map<String, List<String>> resolvedDependencyGraph() {
  final file = File(
    p.join(workspaceRoot(), '.dart_tool', 'package_graph.json'),
  );
  final Object? graph = jsonDecode(file.readAsStringSync());
  if (graph case {'packages': final List<Object?> packages}) {
    return {
      for (final package in packages)
        if (package case {
          'name': final String name,
          'dependencies': final List<Object?> dependencies,
        })
          name: dependencies.whereType<String>().toList(),
    };
  }
  throw FormatException('No package list', file.path);
}

String _nameOf(Map<Object?, Object?> pubspec, String packageRoot) {
  final name = pubspec['name'];
  if (name is! String) throw FormatException('No package name', packageRoot);
  return name;
}
