/// Throwaway git repositories for the tests of the git path of change
/// detection: each in a temporary directory outside the project, deleted
/// when the test is over.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The environment git runs in for these tests: the one of the test run
/// without anything that names a repository or a configuration of git, so
/// that neither the repository the tests are run from nor the configuration
/// of the person who runs them takes part. No directory above the temporary
/// directories is looked at for a repository.
final Map<String, String> hermeticEnvironment = {
  for (final MapEntry(:key, :value) in Platform.environment.entries)
    if (!key.toUpperCase().startsWith('GIT_')) key: value,
  'GIT_CONFIG_GLOBAL': Platform.isWindows ? 'NUL' : '/dev/null',
  'GIT_CONFIG_NOSYSTEM': '1',
  'GIT_CEILING_DIRECTORIES': Directory.systemTemp.resolveSymbolicLinksSync(),
};

/// How assay runs git in these tests.
final GitProgram hermeticGit = GitProgram(environment: hermeticEnvironment);

/// A git that writes the arguments of each call as a line to the file
/// [log] and then does what git does: for a test that counts what git is
/// asked.
GitProgram loggedGit(String log) {
  final script = p.join(temporaryDirectory(), 'git');
  File(script).writeAsStringSync(
    '#!/bin/sh\n'
    'echo "\$*" >> "$log"\n'
    'exec git "\$@"\n',
  );
  Process.runSync('chmod', ['+x', script]);
  return GitProgram(executable: script, environment: hermeticEnvironment);
}

/// A new temporary directory, by the path behind every link that leads to
/// it. It is deleted when the test is over.
String temporaryDirectory() {
  final directory = Directory.systemTemp.createTempSync('assay_changes_');
  addTearDown(() => directory.deleteSync(recursive: true));
  return directory.resolveSymbolicLinksSync();
}

/// Writes [content] to the file at [path], a path relative to [root] with
/// forward slashes, and creates the directories it is in.
void writeFile(String root, String path, String content) {
  File(p.joinAll([root, ...p.posix.split(path)]))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(content);
}

/// Deletes the file at [path], a path relative to [root] with forward
/// slashes.
void deleteFile(String root, String path) {
  File(p.joinAll([root, ...p.posix.split(path)])).deleteSync();
}

/// A throwaway git repository. Its identity is set inside it.
final class ThrowawayRepository {
  ThrowawayRepository._(this.root);

  /// Creates a repository with no commit in a new temporary directory.
  factory ThrowawayRepository.create() =>
      ThrowawayRepository.at(temporaryDirectory());

  /// Makes a repository with no commit of the directory [root], a temporary
  /// directory outside the project: what is in it is not committed yet.
  factory ThrowawayRepository.at(String root) {
    final repository = ThrowawayRepository._(root)
      ..git(['-c', 'init.defaultBranch=main', 'init', '--quiet'])
      ..git(['config', 'user.name', 'A test'])
      ..git(['config', 'user.email', 'test@example.invalid']);
    return repository;
  }

  /// The root directory of the repository.
  final String root;

  /// Runs git with [arguments] in the repository, or in its directory
  /// [directory], and returns what it wrote. A git that fails fails the
  /// test.
  String git(List<String> arguments, {String directory = '.'}) {
    final run = Process.runSync(
      'git',
      arguments,
      workingDirectory: p.join(root, directory),
      environment: hermeticEnvironment,
      includeParentEnvironment: false,
    );
    if (run.exitCode != 0) {
      fail('git ${arguments.join(' ')} failed: ${run.stderr}');
    }
    return (run.stdout as String).trim();
  }

  /// Writes [content] to the file at [path].
  void write(String path, String content) => writeFile(root, path, content);

  /// Deletes the file at [path].
  void delete(String path) => deleteFile(root, path);

  /// Commits everything in the working tree and returns the commit.
  String commit([String message = 'A commit']) {
    git(['add', '--all']);
    git(['commit', '--quiet', '--allow-empty', '--message', message]);
    return currentCommit;
  }

  /// The commit that is checked out.
  String get currentCommit => git(['rev-parse', 'HEAD']);
}
