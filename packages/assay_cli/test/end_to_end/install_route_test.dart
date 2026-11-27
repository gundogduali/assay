/// The install route of the command-line program, once, as a person takes
/// it: the program is activated from its path into a pub cache, and then
/// reached as the bare command `assay` and through `dart pub global run`.
///
/// The pub cache is a throwaway one in a temporary directory; the pub cache
/// of the machine is not touched. The activation fetches the packages the
/// program depends on from the package repository, so the test needs the
/// network.
///
/// It is slow: each call of an activated program compiles it, the first
/// one from nothing.
@Tags(['slow', 'end_to_end'])
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/activated_program.dart';
import '../support/fixture_copy.dart';

const _fixture = 'clean_project';

void main() {
  group('the program, activated from its path in the workspace into a '
      'throwaway pub cache,', () {
    late ActivatedProgram program;

    /// The copy of the fixture the program runs in. Other tests read the
    /// fixture itself, and can run beside these: the packages are resolved
    /// in the copy, and the fixture is left as it is.
    late String root;

    /// What `config` prints for the fixture, run inside the test's own
    /// process.
    late String config;

    setUpAll(() async {
      program = await activateProgram();
      root = await copyOfFixture(_fixture);
      final out = StringBuffer();
      await runAssay(
        ['config'],
        CommandEnvironment(
          workingDirectory: root,
          out: out,
          err: StringBuffer(),
        ),
      );
      config = '$out';
    });

    test('is installed as the command `assay` in the directory of '
        'activated programs of that pub cache, which is in a temporary '
        'directory', () {
      expect(program.command.existsSync(), isTrue);
      expect(
        p.isWithin(
          Directory.systemTemp.resolveSymbolicLinksSync(),
          program.pubCache,
        ),
        isTrue,
      );
      expect(
        File(
          p.join(
            program.pubCache,
            'global_packages',
            'assay_cli',
            'pubspec.lock',
          ),
        ).readAsStringSync(),
        allOf(contains('source: path'), contains('assay_cli')),
      );
    });

    test('runs `assay config` on a fixture project as the bare command, '
        'found on the PATH', () async {
      final run = await program.run(['config'], workingDirectory: root);

      expect(run.exitCode, 0, reason: run.err);
      expect(config, startsWith('+- assay config ---'));
      expect(config, contains('\n| Preset    core '));
      expect(run.out, config);
    });

    test('runs the same through `dart pub global run assay_cli:assay '
        'config`', () async {
      final run = await program.runThroughPub([
        'config',
      ], workingDirectory: root);

      expect(run.exitCode, 0, reason: run.err);
      expect(run.out, config);
    });
  });
}
