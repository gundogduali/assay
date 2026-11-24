/// The program assay as a person gets it: activated once, into a pub cache,
/// and then called as the bare command `assay`, which the agent plugin
/// finds on PATH or in the directory of the programs of the pub cache.
///
/// The pub cache is a throwaway one in a temporary directory. The pub cache
/// of the machine is never written to: every call here names the throwaway
/// one through the environment variable `PUB_CACHE`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'files.dart';

/// What one run of the activated program gave: its exit code, what the
/// program itself wrote on standard output and on standard error, and in
/// `pub` the lines that the Dart tool wrote on standard output before it
/// started the program.
///
/// A program that is activated from a path is started through
/// `dart pub global run` at every call, and that command may resolve the
/// packages of the program first and say so on standard output.
typedef ActivatedRun = ({int exitCode, String out, String err, String pub});

/// How long one call of the Dart tool or of a program of the tests may
/// take before it is stopped: the first call compiles the program, and a
/// hook may wait for an analysis server, which the gate gives several
/// minutes before it ends by itself as one that could not run.
const _limit = Duration(minutes: 7);

/// The root of the workspace, two levels above this package.
String workspaceRoot() => Directory(
  pathIn(Directory.current.path, '../..'),
).resolveSymbolicLinksSync();

/// Activates the program `assay_cli` of this workspace into a throwaway pub
/// cache, as `dart pub global activate --source path` does, and returns
/// it. The pub cache and everything else this creates is deleted when the
/// tests of the group, or the test, that asked for it are over.
///
/// It is called once for the tests that share the program, in a
/// `setUpAll`: it fetches the packages the program depends on from the
/// package repository into the throwaway pub cache, which takes a few
/// seconds and needs the network.
///
/// What is activated is a copy of the workspace in a temporary directory,
/// which holds its packages as this checkout has them, and not the
/// checkout itself: activation from a path resolves the packages of the
/// workspace it is given against the pub cache it is given, and would
/// leave the checkout a package configuration that points into the
/// throwaway pub cache.
Future<ActivatedAssay> activateAssay() async {
  final temporary = Directory(
    Directory.systemTemp
        .createTempSync('assay_agent_activated_')
        .resolveSymbolicLinksSync(),
  );
  addTearDown(() => temporary.deleteSync(recursive: true));
  final workspace = pathIn(temporary.path, 'workspace');
  final pubCache = pathIn(temporary.path, 'pub_cache');
  Directory(pubCache).createSync();
  _copyWorkspaceTo(workspace);

  final program = ActivatedAssay._(pubCache);
  final activation = await program.start([
    Platform.resolvedExecutable,
    'pub',
    'global',
    'activate',
    '--source',
    'path',
    pathIn(workspace, 'packages/assay_cli'),
  ], workingDirectory: temporary.path);
  if (activation.exitCode != 0) {
    fail(
      'The program could not be activated from its path (exit code '
      '${activation.exitCode}):\n${activation.out}\n${activation.err}',
    );
  }
  return program;
}

/// The packages of the workspace, each by its path relative to the root
/// with forward slashes, as the workspace's pubspec lists them, and every
/// package outside the workspace that one of them takes by path: the
/// program of the agent plugin, which the package of its tests takes.
List<String> _packagesOf(String root) {
  final listed = RegExp(r'^  - (\S+)$');
  final members = [
    for (final line in File(pathIn(root, 'pubspec.yaml')).readAsLinesSync())
      ?listed.firstMatch(line)?[1],
  ];
  final byPath = RegExp(r'^\s+path: (\S+)$');
  final rootUri = Uri.directory(root);
  final taken = {
    for (final member in members)
      for (final line in File(
        pathIn(root, '$member/pubspec.yaml'),
      ).readAsLinesSync())
        if (byPath.firstMatch(line)?[1] case final path?)
          rootUri.resolve('$member/').resolve('$path/').path,
  };
  return <String>{
    ...members,
    for (final uri in taken)
      if (uri.startsWith(rootUri.path))
        uri.substring(rootUri.path.length, uri.length - 1),
  }.toList();
}

/// Copies what the packages of this workspace are made of to [target]: the
/// pubspec and the lockfile of the workspace, and of each of its packages
/// the pubspec, the libraries and the programs. The versions the lockfile
/// names are the ones the copy resolves to.
void _copyWorkspaceTo(String target) {
  final root = workspaceRoot();
  void copy(String path) {
    final from = pathIn(root, path);
    if (FileSystemEntity.isDirectorySync(from)) {
      for (final entity in Directory(from).listSync(recursive: true)) {
        if (entity is File) copy(relativeTo(root, entity.path));
      }
    } else if (FileSystemEntity.isFileSync(from)) {
      final to = File(pathIn(target, path));
      to.parent.createSync(recursive: true);
      File(from).copySync(to.path);
    }
  }

  ['pubspec.yaml', 'pubspec.lock'].forEach(copy);
  for (final package in _packagesOf(root)) {
    for (final part in ['pubspec.yaml', 'lib', 'bin']) {
      copy('$package/$part');
    }
  }
}

/// The program, activated into a pub cache of its own.
final class ActivatedAssay {
  ActivatedAssay._(this.pubCache);

  /// The throwaway pub cache the program is activated into.
  final String pubCache;

  /// The directory of activated programs of [pubCache], which holds the
  /// command `assay`.
  String get bin => pathIn(pubCache, 'bin');

  /// The command `assay` as the activation installed it.
  File get command => File(pathIn(bin, 'assay'));

  /// The environment in which `assay` is the activated program: with
  /// [pubCache] as the pub cache, and with a PATH that starts with [bin]
  /// where [onPath], then has the Dart SDK that runs the tests, and holds
  /// no other directory with a command of that name. Without [onPath] the
  /// program is in the pub cache alone, as for a person who did not put
  /// its directory on PATH.
  Map<String, String> environment({bool onPath = true}) {
    bool holdsAnother(String directory) =>
        File(pathIn(directory, 'assay')).existsSync();
    return {
      'PUB_CACHE': pubCache,
      'PATH': [
        if (onPath) bin,
        File(Platform.resolvedExecutable).parent.path,
        ...?Platform.environment['PATH']
            ?.split(':')
            .where((entry) => entry.isNotEmpty && !holdsAnother(entry)),
      ].join(':'),
    };
  }

  /// Runs the bare command `assay` with [arguments] in [workingDirectory],
  /// through a shell that finds it on the PATH, as a person's shell does,
  /// in [variables], the whole environment of the run; in the environment
  /// of the tests with [environment] added unless given.
  Future<ActivatedRun> run(
    List<String> arguments, {
    required String workingDirectory,
    Map<String, String>? variables,
  }) => start(
    ['/bin/sh', '-c', r'exec assay "$@"', 'sh', ...arguments],
    workingDirectory: workingDirectory,
    variables: variables,
  );

  /// Starts [command], a program and its arguments, in
  /// [workingDirectory], in [variables], the whole environment of the
  /// program, and with [input] on standard input, and waits for it to end.
  /// Without [variables] it is the environment of the tests with
  /// [environment] added. A program that does not end within the limit is
  /// ended with every process it started, and fails the test.
  Future<ActivatedRun> start(
    List<String> command, {
    required String workingDirectory,
    Map<String, String>? variables,
    String input = '',
  }) async {
    final [executable, ...arguments] = command;
    final process = await Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: variables ?? {...Platform.environment, ...environment()},
      includeParentEnvironment: false,
    );
    final out = process.stdout.transform(utf8.decoder).join();
    final err = process.stderr.transform(utf8.decoder).join();
    process.stdin.write(input);
    await process.stdin.close().catchError((Object _) {});
    final exitCode = await process.exitCode.timeout(
      _limit,
      onTimeout: () {
        _endTree(process.pid);
        fail(
          '`$executable ${arguments.join(' ')}` did not end within '
          '${_limit.inMinutes} minutes, and was stopped with every process '
          'it started.',
        );
      },
    );
    final written = await out;
    final pub = _linesOfPub.matchAsPrefix(written)?.group(0) ?? '';
    return (
      exitCode: exitCode,
      out: written.substring(pub.length),
      err: await err,
      pub: pub,
    );
  }

  /// What `dart pub global run` writes on standard output before it starts
  /// a program that was activated from a path: that it resolves the
  /// packages of the program, the packages that have a newer version, and
  /// what the resolution changed.
  static final _linesOfPub = RegExp(
    r'(?:Resolving dependencies(?: in `[^`\n]*`)?\.\.\.\r?\n'
    r'(?:Downloading packages\.\.\.\r?\n)?'
    r'(?:[ +>!<*-] .*\r?\n)*'
    r'(?:Got dependencies|No dependencies would change|Changed \d+ '
    r'dependenc(?:y|ies))(?: in `[^`\n]*`)?[.!]\r?\n'
    r'(?:\d+ packages? ha(?:s|ve) newer versions incompatible with '
    r'dependency constraints\.\r?\n'
    r'Try `dart pub outdated` for more information\.\r?\n)?'
    r'|Building package executable\.\.\.\r?\n'
    r'|Built [^\n]*\r?\n)*',
  );
}

/// Ends the process [pid] and every process it started, the children
/// first, as `pgrep -P` finds them.
void _endTree(int pid) {
  final children = Process.runSync('pgrep', ['-P', '$pid']);
  for (final child in LineSplitter.split('${children.stdout}')) {
    if (int.tryParse(child.trim()) case final id?) _endTree(id);
  }
  Process.killPid(pid, ProcessSignal.sigkill);
}
