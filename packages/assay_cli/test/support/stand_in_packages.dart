/// The stand-in packages: what a test resolves in place of a package that
/// cannot be among the packages of assay itself, such as Flutter.
///
/// A stand-in package holds declarations only: the small part of the
/// package's public interface that assay's rules look at, written for these
/// tests. Each is a directory under `test/fixtures/stand_in_packages`, named
/// like the package it stands for, with the libraries of the package below
/// its `lib` directory at the paths the package itself has them at, and a
/// pubspec, by which a fixture project on disk takes the package by path.
/// The tests of the analyzer host read the same directory, so that both
/// hosts resolve one source against the same declarations.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import 'fixtures.dart';

/// The files of every stand-in package: for the name of each package, the
/// text of each of its files by the path relative to the root of the
/// package, with forward slashes.
final Map<String, Map<String, String>> standInPackages = {
  for (final package in _packageDirectories())
    p.basename(package.path): {
      for (final file in _filesBelow(package))
        p.posix.joinAll(p.split(p.relative(file.path, from: package.path))):
            file.readAsStringSync(),
    },
};

List<Directory> _packageDirectories() =>
    Directory(
        p.join(packageRoot(), 'test', 'fixtures', 'stand_in_packages'),
      ).listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));

List<File> _filesBelow(Directory directory) =>
    directory.listSync(recursive: true).whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
