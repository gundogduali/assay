/// The command-line program as a person gets it: activated once, into a pub
/// cache, and then called as the bare command `assay`.
///
/// The pub cache is a throwaway one in a temporary directory. The pub cache
/// of the machine is never written to: every call here names the throwaway
/// one through the environment variable `PUB_CACHE`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'fixtures.dart';

/// What one run of the activated program gave: its exit code, what the
/// program itself wrote on standard output and on standard error, and in
/// `pub` the lines that the Dart tool wrote on standard output before it
/// started the program.
///
/// A program that is activated from a path is started through
/// `dart pub global run` at every call, and that command resolves the
/// packages of the program first and says so on standard output. A program
/// activated from the package repository is started from a snapshot, with
/// no such lines. So what the program wrote is `out`, and what a person
/// who activated from a path sees on standard output is `pub` and then
/// `out`.
typedef ActivatedRun = ({int exitCode, String out, String err, String pub});

/// How long one call of the Dart tool or of the activated program may take
/// before it is stopped: the first call compiles the program.
const _limit = Duration(minutes: 4);

/// How long the command of a hook may take.
const _hookLimit = Duration(minutes: 7);

/// How a program of a test is started: in which directory, with which
/// variables added to its environment, with what on standard input, and
/// how long it may take.
final class _Start {
  const _Start(
    this.workingDirectory, {
    this.variables = const {},
    this.input = '',
    this.limit = _limit,
  });

  final String workingDirectory;
  final Map<String, String> variables;
  final String input;
  final Duration limit;
}

/// Activates the program of this workspace into a throwaway pub cache, as
/// `dart pub global activate --source path` does, and returns it. The pub
/// cache and everything else this creates is deleted when the tests of the
/// group, or the test, that asked for it are over.
///
/// It is called once for the tests that share the program, in a
/// `setUpAll`: it fetches the packages the program depends on from the
/// package repository into the throwaway pub cache, which takes a few
/// seconds and needs the network.
///
/// What is activated is a copy of the workspace in a temporary directory,
/// which holds its packages as this checkout has them, and not the
/// checkout itself. Activation from a path resolves the packages of the
/// workspace it is given against the pub cache it is given, and writes the
/// package configuration of that workspace anew: of the checkout itself it
/// would leave a package configuration that points into the throwaway pub
/// cache, for every test that runs beside this one and after it.
Future<ActivatedProgram> activateProgram() async {
  final temporary = Directory(
    Directory.systemTemp
        .createTempSync('assay_activated_')
        .resolveSymbolicLinksSync(),
  );
  addTearDown(() => temporary.deleteSync(recursive: true));
  final workspace = p.join(temporary.path, 'workspace');
  final pubCache = p.join(temporary.path, 'pub_cache');
  Directory(pubCache).createSync();
  _copyWorkspaceTo(workspace);

  final program = ActivatedProgram._(pubCache);
  final activation = await program._start(Platform.resolvedExecutable, [
    'pub',
    'global',
    'activate',
    '--source',
    'path',
    p.join(workspace, 'packages', 'assay_cli'),
  ], _Start(temporary.path));
  if (activation.exitCode != 0) {
    fail(
      'The program could not be activated from its path (exit code '
      '${activation.exitCode}):\n${activation.out}\n${activation.err}',
    );
  }
  return program;
}

/// Copies what the packages of this workspace are made of to [target]: the
/// pubspec and the lockfile of the workspace, and of each of its packages
/// the pubspec, the libraries and the programs. The versions the lockfile
/// names are the ones the copy resolves to.
void _copyWorkspaceTo(String target) {
  final root = workspaceRoot();
  final pubspec = File(p.join(root, 'pubspec.yaml')).readAsStringSync();
  final members = switch (loadYaml(pubspec)) {
    {'workspace': final List<Object?> members} => members.cast<String>(),
    _ => throw StateError('The workspace names no packages.'),
  };
  void copy(String path) {
    final from = p.join(root, path);
    final to = p.join(target, path);
    if (FileSystemEntity.isDirectorySync(from)) {
      for (final entity in Directory(from).listSync(recursive: true)) {
        if (entity is File) copy(p.relative(entity.path, from: root));
      }
    } else if (FileSystemEntity.isFileSync(from)) {
      File(to).parent.createSync(recursive: true);
      File(from).copySync(to);
    }
  }

  ['pubspec.yaml', 'pubspec.lock'].forEach(copy);
  for (final package in {...members, ..._takenByPath(root, members)}) {
    for (final part in ['pubspec.yaml', 'lib', 'bin']) {
      copy(p.joinAll([...p.posix.split(package), part]));
    }
  }
}

/// The packages in the workspace at [root] that one of its [members] takes
/// by path, each by its path relative to [root] with forward slashes: the
/// program of the agent plugin, which is in no workspace and which the
/// package of its tests takes.
Iterable<String> _takenByPath(String root, List<String> members) => [
  for (final member in members)
    for (final path in _pathsTakenIn(
      p.joinAll([root, ...p.posix.split(member)]),
    ))
      if (p.isWithin(root, path))
        p.posix.joinAll(p.split(p.relative(path, from: root))),
];

/// The absolute paths of the packages that the package at [directory]
/// takes by path, among its dependencies and its development
/// dependencies.
List<String> _pathsTakenIn(String directory) {
  final pubspec = loadYaml(
    File(p.join(directory, 'pubspec.yaml')).readAsStringSync(),
  );
  return [
    if (pubspec is YamlMap)
      for (final section in ['dependencies', 'dev_dependencies'])
        if (pubspec[section] case final YamlMap dependencies)
          for (final dependency in dependencies.values)
            if (dependency case {'path': final String path})
              p.normalize(p.join(directory, path)),
  ];
}

/// The program, activated into a pub cache of its own.
final class ActivatedProgram {
  ActivatedProgram._(this.pubCache);

  /// The throwaway pub cache the program is activated into.
  final String pubCache;

  /// The directory of activated programs of [pubCache], which holds the
  /// command `assay`.
  String get bin => p.join(pubCache, 'bin');

  /// The command `assay` as the activation installed it.
  File get command =>
      File(p.join(bin, Platform.isWindows ? 'assay.bat' : 'assay'));

  /// The environment in which the bare command `assay` is the activated
  /// program: with [pubCache] as the pub cache, and with a PATH that
  /// starts with [bin] and with the Dart SDK that runs the tests, and
  /// holds no other directory with a command of that name. It is added to
  /// the environment of the test, and is what a shell that runs a hook
  /// command needs as well.
  Map<String, String> get environment {
    final separator = Platform.isWindows ? ';' : ':';
    bool holdsAnother(String directory) => [
      'assay',
      'assay.bat',
    ].any((name) => File(p.join(directory, name)).existsSync());
    return {
      'PUB_CACHE': pubCache,
      'PATH': [
        bin,
        p.dirname(Platform.resolvedExecutable),
        ...?Platform.environment['PATH']
            ?.split(separator)
            .where((entry) => entry.isNotEmpty && !holdsAnother(entry)),
      ].join(separator),
    };
  }

  /// Runs the bare command `assay` with [arguments] in [workingDirectory],
  /// through a shell that finds it on the PATH, as a person's shell and
  /// the shell of a hook do. [input] is what it reads on standard input,
  /// and [variables] are added to its environment.
  Future<ActivatedRun> run(
    List<String> arguments, {
    required String workingDirectory,
    Map<String, String> variables = const {},
    String input = '',
  }) => Platform.isWindows
      ? _start('cmd', [
          '/c',
          'assay',
          ...arguments,
        ], _Start(workingDirectory, variables: variables, input: input))
      : _start('/bin/sh', [
          '-c',
          r'exec assay "$@"',
          'sh',
          ...arguments,
        ], _Start(workingDirectory, variables: variables, input: input));

  /// Runs the program with [arguments] in [workingDirectory] the other
  /// way a person can: `dart pub global run assay_cli:assay`, which needs
  /// no directory on the PATH but the one of the Dart SDK.
  Future<ActivatedRun> runThroughPub(
    List<String> arguments, {
    required String workingDirectory,
    String input = '',
  }) => _start(Platform.resolvedExecutable, [
    'pub',
    'global',
    'run',
    'assay_cli:assay',
    ...arguments,
  ], _Start(workingDirectory, input: input));

  /// Runs [command], the command line of a hook as the settings of an
  /// agent hold it, in [workingDirectory]: through a shell, as the agent
  /// starts it, in which the bare command `assay` is the activated
  /// program. [variables] are added to the environment of the shell, and
  /// [input] is the hook input, which the command reads on standard input.
  ///
  /// The command may take [_hookLimit], which is longer than the gate lets
  /// the standard analysis command run: a gate that waits for an analysis
  /// server that hangs ends by itself, as one that could not run, and says
  /// so in its answer.
  Future<ActivatedRun> runHook(
    String command, {
    required String workingDirectory,
    Map<String, String> variables = const {},
    String input = '',
  }) => _start(
    Platform.isWindows ? 'cmd' : '/bin/sh',
    [if (Platform.isWindows) '/c' else '-c', command],
    _Start(
      workingDirectory,
      variables: variables,
      input: input,
      limit: _hookLimit,
    ),
  );

  /// Starts [executable] with [arguments] as [start] says, and waits for it
  /// to end.
  Future<ActivatedRun> _start(
    String executable,
    List<String> arguments,
    _Start start,
  ) async {
    final limit = start.limit;
    final process = await Process.start(
      executable,
      arguments,
      workingDirectory: start.workingDirectory,
      environment: {...start.variables, ...environment},
    );
    final out = process.stdout.transform(utf8.decoder).join();
    final err = process.stderr.transform(utf8.decoder).join();
    process.stdin.write(start.input);
    await process.stdin.close().catchError((Object _) {});
    final exitCode = await process.exitCode.timeout(
      limit,
      onTimeout: () {
        // The program was started through a shell and the Dart tool, and
        // may have started an analysis server: all of them are ended.
        endProcessTree(process.pid);
        fail(
          '`$executable ${arguments.join(' ')}` did not end within '
          '${limit.inMinutes} minutes, and was stopped with every process '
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
