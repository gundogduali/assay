/// A project of the end-to-end matrix: a copy of a fixture project in a
/// temporary directory, set up by `assay init` as a person sets a project
/// up, and run with the real command-line program.
library;

import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'activated_program.dart';
import 'fixture_copy.dart';
import 'throwaway_repository.dart';

/// The root options file of a project.
const String optionsFile = Project.optionsFileName;

/// The program and the analysis servers of the tests of one file: the
/// program activated once into a throwaway pub cache, and one state
/// directory for every analysis server that those tests start.
final class MatrixPrograms {
  /// Creates the programs of the tests declared after it, in copies of the
  /// fixture project named [fixture]. It is created where the tests of a
  /// file are declared, in `main`: it activates the program before the
  /// first of those tests, and deletes what it made when they are over.
  MatrixPrograms({required this.fixture}) {
    setUpAll(() async {
      _program = await activateProgram();
      final state = Directory.systemTemp.createTempSync('assay_state_');
      addTearDown(() => state.deleteSync(recursive: true));
      _analyzerState = state.resolveSymbolicLinksSync();
    });
  }

  /// The fixture project the tests set up copies of.
  final String fixture;

  ActivatedProgram? _program;

  String? _analyzerState;

  /// The activated program.
  ActivatedProgram get program =>
      _program ?? fail('The program is activated before the first test.');

  /// The state directory of every analysis server that the tests start.
  String get analyzerState =>
      _analyzerState ??
      fail('The state directory is made before the first test.');

  /// A copy of the fixture set up by `assay init`, for one test.
  Future<MatrixProject> setUpProject({bool inRepository = false}) =>
      MatrixProject.setUp(
        program: program,
        fixture: fixture,
        analyzerState: analyzerState,
        inRepository: inRepository,
      );
}

/// A copy of a fixture project, in a temporary directory outside the
/// project of assay, that `assay init` set up.
final class MatrixProject {
  MatrixProject._({
    required this.program,
    required this.root,
    required this.repository,
    required String analyzerState,
  }) : _variables = {
         // The analysis server keeps what it compiled of a plugin in its
         // state directory. The program runs with a throwaway pub cache,
         // so the state is a throwaway one as well: nothing the server
         // keeps for this machine then names a package of a pub cache that
         // is gone when the tests are over.
         'ANALYZER_STATE_LOCATION_OVERRIDE': analyzerState,
         // Neither the configuration of git of the person who runs the
         // tests nor a repository above the temporary directories takes
         // part.
         for (final name in const [
           'GIT_CONFIG_GLOBAL',
           'GIT_CONFIG_NOSYSTEM',
           'GIT_CEILING_DIRECTORIES',
         ])
           name: ?hermeticEnvironment[name],
       };

  /// Copies the fixture project named [fixture] to a temporary directory
  /// and sets the copy up as a person sets a project up: with `assay
  /// init`, run as the bare command of [program], which adopts the
  /// recommended preset in the options file. With [inRepository] the
  /// directory is made a throwaway repository, and what it holds then is
  /// its first commit.
  ///
  /// `init` writes the address of the preset that the package
  /// `assay_lints` ships, which names the plugin by its version: the
  /// analysis server would fetch that version from the package repository.
  /// A project of these tests loads the plugin from the source of this
  /// checkout instead, so before anything is analysed the options file is
  /// given the include of the fixture again, which names the development
  /// variant of the same preset.
  ///
  /// The analysis server that the gate starts keeps its state in
  /// [analyzerState], a temporary directory.
  ///
  /// The directory is deleted when the test that asked for it is over.
  /// Every copy of one fixture for one [analyzerState] is at the same path,
  /// so that the analysis server compiles the plugin for it once.
  static Future<MatrixProject> setUp({
    required ActivatedProgram program,
    required String fixture,
    required String analyzerState,
    bool inRepository = false,
  }) async {
    final root = await copyOfFixture(
      fixture,
      name: '${fixture}_${p.basename(analyzerState)}',
    );
    final options = File(p.join(root, optionsFile));
    final ofTheFixture = options.readAsStringSync();
    options.deleteSync();
    final init = await program.run(['init'], workingDirectory: root);
    if (init.exitCode != 0) {
      fail(
        '`assay init` did not set the project up (exit code '
        '${init.exitCode}):\n${init.out}\n${init.err}',
      );
    }
    options.writeAsStringSync(ofTheFixture);

    ThrowawayRepository? repository;
    if (inRepository) {
      writeFile(root, '.gitignore', '.dart_tool/\n');
      repository = ThrowawayRepository.at(root)..commit();
    }
    return MatrixProject._(
      program: program,
      root: root,
      repository: repository,
      analyzerState: analyzerState,
    );
  }

  /// The activated program.
  final ActivatedProgram program;

  /// The root directory of the project.
  final String root;

  /// The repository the project is in, or `null` for a project in none.
  final ThrowawayRepository? repository;

  final Map<String, String> _variables;

  /// What the file at [path] holds, a path relative to the project root
  /// with forward slashes.
  String read(String path) =>
      File(p.joinAll([root, ...p.posix.split(path)])).readAsStringSync();

  /// Writes [content] to the file at [path].
  void write(String path, String content) => writeFile(root, path, content);

  /// Commits what the project holds, where it is in a repository.
  void checkIn() => repository?.commit();

  /// Runs `assay` with [arguments] from the project root, as a person
  /// does. A command that judges starts the real standard analysis
  /// command.
  Future<ActivatedRun> assay(List<String> arguments) {
    _refuseAShippedPreset();
    return program.run(
      arguments,
      workingDirectory: root,
      variables: _variables,
    );
  }

  /// Fails the test where the options file adopts a preset that the
  /// package `assay_lints` ships. An analysis server that reads such a
  /// preset fetches the plugin from the package repository, which no test
  /// may make it do.
  void _refuseAShippedPreset() {
    if (read(optionsFile).contains('package:${Preset.package}/')) {
      fail(
        'The options file of the project adopts a shipped preset, and the '
        'test was about to start an analysis server on it:\n'
        '${read(optionsFile)}',
      );
    }
  }
}
