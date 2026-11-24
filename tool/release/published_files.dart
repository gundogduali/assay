/// The files a package would publish, by pub's own rules, found without
/// running pub: `dart pub publish` asks the package repository about the
/// package even with `--dry-run`, and the packages of assay are not
/// published yet.
///
/// Where the rules come from. The page "Publishing packages" of dart.dev
/// (section "What files are published?"): every file below the package
/// root, but hidden files and directories, whose names begin with a dot,
/// and what a `.pubignore` or `.gitignore` file ignores, where a
/// `.pubignore` takes the place of the `.gitignore` of its own directory.
/// And the source of pub, `lib/src/package.dart` (`listFiles`): within a
/// git repository every ignore file from the root of the repository down
/// is read; the rules every package starts with are `.*`, `!.htaccess`,
/// `pubspec.lock`, `!pubspec.lock/` and `/pubspec_overrides.yaml`, read
/// from the package root before its own ignore file; and the rules match
/// without regard to case on macOS and Windows, where git does so by
/// default. The strings of those rules are in the pub of the Dart SDK 3.11.
/// A directory that is ignored is not looked into, as in git: nothing below
/// it can be taken back. A link to a directory is looked into as the
/// directory, and a link that leads nowhere stops the listing, as in pub.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import 'ignore_rules.dart';

/// The rules pub starts every package with, read from the package root.
const _rulesOfEveryPackage =
    '.*\n'
    '!.htaccess\n'
    'pubspec.lock\n'
    '!pubspec.lock/\n'
    '/pubspec_overrides.yaml\n';

/// Whether pub matches the rules without regard to case on this machine.
final bool pubIgnoresCase = Platform.isMacOS || Platform.isWindows;

/// The rules of the ignore files of one directory, with that directory, by
/// its path from the root of the repository with forward slashes.
typedef _RulesOfDirectory = ({String directory, List<IgnoreRule> rules});

/// The files the package at [packageRoot] would publish, each by its path
/// in the package with forward slashes, in sorted order.
///
/// The root of the git repository is the nearest directory at or above the
/// package that holds a `.git` entry; where there is none, the package root
/// is taken, and only the ignore files within the package are read.
List<String> publishedFiles(String packageRoot, {bool? ignoreCase}) {
  final package = p.normalize(p.absolute(packageRoot));
  final listing = _Listing(
    _repositoryRootOf(package),
    caseless: ignoreCase ?? pubIgnoresCase,
  );
  final inherited = [
    for (final directory in _directoriesBetween(listing.repository, package))
      ?listing.rulesOf(directory, every: false),
  ];
  final within = listing.pathOf(package);
  listing.collect(within, [
    ...inherited,
    ?listing.rulesOf(package, every: true),
  ]);
  return [
    for (final file in listing.found) p.posix.relative(file, from: within),
  ]..sort();
}

/// One listing of the files of a package in the git repository at
/// [repository], with what it found so far.
final class _Listing {
  _Listing(this.repository, {required this.caseless});

  final String repository;

  /// Whether the rules match without regard to case.
  final bool caseless;

  /// The files found, by their paths from the root of the repository with
  /// forward slashes.
  final found = <String>[];

  /// The path of [path], a directory on disk, from the root of the
  /// repository with forward slashes.
  String pathOf(String path) =>
      p.posix.joinAll(p.split(p.relative(path, from: repository)));

  /// Adds to [found] every file below [directory], by its path from the
  /// root of the repository, that [rules] leave in.
  ///
  /// Throws a [StateError] on a link that leads nowhere and is not
  /// ignored.
  void collect(String directory, List<_RulesOfDirectory> rules) {
    final entries =
        Directory(
            p.joinAll([repository, ...p.posix.split(directory)]),
          ).listSync(followLinks: false).toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final entry in entries) {
      final path = p.posix.normalize(
        p.posix.join(directory, p.basename(entry.path)),
      );
      final isDirectory = FileSystemEntity.isDirectorySync(entry.path);
      if (_isIgnored(path, rules, isDirectory: isDirectory)) continue;
      if (entry is Link && !isDirectory && !File(entry.path).existsSync()) {
        throw StateError(
          'The link $path leads nowhere, and pub does not publish a '
          'package that holds one.',
        );
      }
      if (isDirectory) {
        collect(path, [...rules, ?rulesOf(entry.path, every: false)]);
      } else {
        found.add(path);
      }
    }
  }

  /// The rules of the directory at [path] on disk: its `.pubignore`, or
  /// else its `.gitignore`, after the rules of every package where [every]
  /// says it is the package root; none where it has neither and is not.
  _RulesOfDirectory? rulesOf(String path, {required bool every}) {
    final file = [
      File(p.join(path, '.pubignore')),
      File(p.join(path, '.gitignore')),
    ].where((file) => file.existsSync()).firstOrNull;
    if (file == null && !every) return null;
    final text = [
      if (every) _rulesOfEveryPackage,
      if (file != null) file.readAsStringSync(),
    ].join('\n');
    return (
      directory: pathOf(path),
      rules: ignoreRulesOf(text, ignoreCase: caseless),
    );
  }
}

/// Whether [path], from the root of the repository, is ignored: the last
/// rule that matches it decides, the rules of a deeper directory after
/// those of the directories above it.
bool _isIgnored(
  String path,
  List<_RulesOfDirectory> rules, {
  required bool isDirectory,
}) {
  var ignored = false;
  for (final (:directory, rules: ofDirectory) in rules) {
    final within = directory == '.'
        ? path
        : p.posix.relative(path, from: directory);
    for (final rule in ofDirectory) {
      if (rule.matches(within, isDirectory: isDirectory)) {
        ignored = !rule.takesBack;
      }
    }
  }
  return ignored;
}

/// The nearest directory at or above [package] that holds a `.git` entry,
/// a directory or, in a worktree, a file; [package] itself where none does.
String _repositoryRootOf(String package) {
  for (var directory = package; ; directory = p.dirname(directory)) {
    if (FileSystemEntity.typeSync(p.join(directory, '.git')) !=
        FileSystemEntityType.notFound) {
      return directory;
    }
    if (p.dirname(directory) == directory) return package;
  }
}

/// The directories from [repository] down to the parent of [package], in
/// that order; none when the two are one.
List<String> _directoriesBetween(String repository, String package) => [
  for (
    var directory = p.dirname(package);
    p.isWithin(repository, package) &&
        (p.isWithin(repository, directory) || p.equals(repository, directory));
    directory = p.dirname(directory)
  )
    directory,
].reversed.toList();
