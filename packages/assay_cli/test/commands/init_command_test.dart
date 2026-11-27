/// The command `init` on projects in temporary directories: what it writes
/// into the options file, what it prints, and what it leaves as it is. What
/// the merge gives for each form of a file is in `test/init/`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/temporary_project.dart';

/// The pubspec of a project that has `assay_lints` as its one development
/// dependency, and neither `assay` nor `assay_cli`.
const _pubspec = '''
name: temporary_project
environment:
  sdk: ^3.11.0
dev_dependencies:
  assay_lints: ^0.1.0
''';

const _options = 'analysis_options.yaml';

/// What `init` says last, below its boxes and wrapped as it prints it:
/// that the judgement of the changes of an AI agent is the agent plugin's.
const _agentPlugin =
    "To judge an AI agent's changes at the end of each turn, install the "
    'agent plugin of assay: it is\nseparate from this program.';

/// A project with a pubspec and [files], which has the `assay_lints`
/// package among its packages.
Future<String> _project([Map<String, String> files = const {}]) =>
    temporaryProject({'pubspec.yaml': _pubspec, ...files});

typedef _Run = ({int exitCode, String out, String err});

/// Runs `init` with [arguments] in the project at [root].
Future<_Run> _init(String root, [List<String> arguments = const []]) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay([
    'init',
    ...arguments,
  ], CommandEnvironment(workingDirectory: root, out: out, err: err));
  return (exitCode: exitCode, out: '$out', err: '$err');
}

String _read(String root, String file) =>
    File(p.joinAll([root, ...p.posix.split(file)])).readAsStringSync();

/// Every file of the project at [root] that is the project's own, with
/// what it holds.
Map<String, String> _filesOf(String root) =>
    filesBelow(root, isLeftOut: (path) => path.startsWith('.dart_tool/'));

void main() {
  group('init, in a project with no options file,', () {
    test('creates the file with the line that includes the recommended '
        'preset, says so, and exits with 0', () async {
      final root = await _project();

      final run = await _init(root);

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      expect(
        _read(root, _options),
        'include: package:assay_lints/recommended.yaml\n',
      );
      expect(titlesIn(run.out), ['assay init', 'Files', 'ok 1 file changed.']);
      expect(
        rowsOfBox(run.out, 'Files').first,
        'analysis_options.yaml  created',
      );
      expect(_saidOf(run.out), [
        '+ Its `include:` names `package:assay_lints/recommended.yaml`: '
            'the project adopts the preset recommended.',
      ]);
      expect(run.out, endsWith('+\n$_agentPlugin\n'));
    });

    test('creates nothing else, and changes nothing in the pubspec', () async {
      final root = await _project();

      await _init(root);

      expect(_filesOf(root).keys, unorderedEquals(['pubspec.yaml', _options]));
      expect(_read(root, 'pubspec.yaml'), _pubspec);
    });

    test('adopts the preset that --preset names: after `init --preset '
        'core`, in a project whose one development dependency is '
        'assay_lints, config shows core as the adopted preset and no '
        'configuration error', () async {
      final root = await _project();

      final run = await _init(root, ['--preset', 'core']);
      final config = await runProgram(root, ['config']);

      expect(run.exitCode, 0);
      expect(_read(root, _options), 'include: package:assay_lints/core.yaml\n');
      expect(config.exitCode, 0);
      expect(rowsOfBox(config.out, 'assay config'), contains('Preset    core'));
      expect(titlesIn(config.out).last, 'ok No configuration errors');
      expect(config.err, isEmpty);
    });

    test('adopts strict as well', () async {
      final root = await _project();

      await _init(root, ['--preset', 'strict']);

      expect(
        _read(root, _options),
        'include: package:assay_lints/strict.yaml\n',
      );
    });

    test('reports no change when it is run a second time, and changes no '
        'file', () async {
      final root = await _project();
      await _init(root);
      final before = _filesOf(root);

      final again = await _init(root);

      expect(again.exitCode, 0);
      expect(_filesOf(root), before);
      expect(titlesIn(again.out), [
        'assay init',
        'Files',
        'ok Nothing to change.',
      ]);
      expect(
        rowsOfBox(again.out, 'Files').first,
        'analysis_options.yaml  no change',
      );
      expect(_saidOf(again.out), [
        '= It includes `package:assay_lints/recommended.yaml` already.',
      ]);
      expect(again.out, endsWith('+\n$_agentPlugin\n'));
    });
  });

  group('init, in a project with an options file,', () {
    test('adds the preset to the files the options file includes already, '
        'and keeps its comments and the order of everything else', () async {
      final root = await _project({
        _options: '''
# What the team agreed on.
include: package:team_options/options.yaml

analyzer:
  exclude:
    - lib/generated/**  # written by a tool
''',
      });

      final run = await _init(root);

      expect(run.exitCode, 0);
      expect(_read(root, _options), '''
# What the team agreed on.
include:
  - package:team_options/options.yaml
  - package:assay_lints/recommended.yaml

analyzer:
  exclude:
    - lib/generated/**  # written by a tool
''');
      expect(
        rowsOfBox(run.out, 'Files').first,
        'analysis_options.yaml  changed',
      );
    });

    test('puts the preset in the place of another preset of assay, and '
        'says which one it replaced', () async {
      final root = await _project({
        _options: 'include: package:assay_lints/core.yaml\n',
      });

      final run = await _init(root, ['--preset', 'strict']);

      expect(run.exitCode, 0);
      expect(
        _read(root, _options),
        'include: package:assay_lints/strict.yaml\n',
      );
      expect(titlesIn(run.out), ['assay init', 'Files', 'ok 1 file changed.']);
      expect(
        rowsOfBox(run.out, 'Files').first,
        'analysis_options.yaml  changed',
      );
      expect(_saidOf(run.out), [
        '+ Its `include:` names `package:assay_lints/strict.yaml` in the '
            'place of `package:assay_lints/core.yaml`: the project adopts the '
            'preset strict, and no longer core.',
      ]);
      expect(run.out, endsWith('+\n$_agentPlugin\n'));
    });

    test('keeps the preset of assay the file includes when no preset is '
        'asked for', () async {
      final root = await _project({
        _options: 'include: package:assay_lints/strict.yaml\n',
      });

      final run = await _init(root);

      expect(run.exitCode, 0);
      expect(
        _read(root, _options),
        'include: package:assay_lints/strict.yaml\n',
      );
      expect(
        rowsOfBox(run.out, 'Files').first,
        'analysis_options.yaml  no change',
      );
      expect(_saidOf(run.out), [
        '= It includes `package:assay_lints/strict.yaml` already.',
      ]);
    });

    test('changes nothing in a file with a plugins.assay entry, explains '
        'that the entry would replace the rule list of the preset, and '
        'exits with 2', () async {
      const options = '''
plugins:
  assay:
    version: 0.1.0-dev
    diagnostics:
      avoid_dynamic: true
''';
      final root = await _project({_options: options});

      final run = await _init(root);

      expect(run.exitCode, 2);
      expect(_read(root, _options), options);
      expect(titlesIn(run.out), [
        'assay init',
        'Files',
        'x 1 file not changed, see above.',
      ]);
      expect(
        rowsOfBox(run.out, 'Files').first,
        'analysis_options.yaml  not changed',
      );
      expect(_saidOf(run.out), [
        'x Left as it is: it has a `plugins.assay` entry of its own, which '
            "would replace the preset's entry whole and with it the list of "
            'the rules that are on. Remove the entry; a rule is switched off '
            'or tuned under the `assay:` key.',
      ]);
      expect(run.out, endsWith('+\n$_agentPlugin\n'));
    });

    test('never writes a plugins.assay entry', () async {
      for (final preset in ['core', 'recommended', 'strict']) {
        final root = await _project({_options: 'analyzer:\n  exclude: []\n'});

        await _init(root, ['--preset', preset]);

        expect(_read(root, _options), isNot(contains('plugins')));
      }
    });

    test('changes nothing in a file that cannot be read as YAML, and says '
        'why', () async {
      const options = 'analyzer:\n  exclude: [lib/**\nlinter: {\n';
      final root = await _project({_options: options});

      final run = await _init(root);

      expect(run.exitCode, 2);
      expect(_read(root, _options), options);
      expect(
        _saidOf(run.out),
        contains(startsWith('x Left as it is: it cannot be read as YAML (')),
      );
    });
  });

  group('init, in a project that has no assay_lints among its packages,', () {
    test('writes the line all the same, says that the preset cannot be '
        'read until the package is added, prints the command that adds '
        'it, and neither runs it nor edits the pubspec', () async {
      const pubspec = 'name: temporary_project\n';
      final root = await _project({
        'pubspec.yaml': pubspec,
        '.dart_tool/package_config.json':
            '{"configVersion": 2, "packages": []}',
      });

      final run = await _init(root, ['--preset', 'core']);

      expect(run.exitCode, 0);
      expect(_read(root, _options), 'include: package:assay_lints/core.yaml\n');
      expect(_read(root, 'pubspec.yaml'), pubspec);
      expect(_filesOf(root).keys, unorderedEquals(['pubspec.yaml', _options]));
      expect(titlesIn(run.out), ['assay init', 'Files', 'ok 1 file changed.']);
      expect(
        rowsOfBox(run.out, 'Files').first,
        'analysis_options.yaml  created',
      );
      expect(_saidOf(run.out), [
        '+ Its `include:` names `package:assay_lints/core.yaml`: the '
            'project adopts the preset core.',
        '! The preset cannot be read until the project has the package '
            '`assay_lints`. Add it as a development dependency: `dart pub add '
            'dev:assay_lints`, or `flutter pub add dev:assay_lints` in a '
            'project that uses Flutter.',
      ]);
      expect(run.out, endsWith('+\n$_agentPlugin\n'));
    });

    test('says the same on a second run, which changes nothing', () async {
      final root = await _project({
        '.dart_tool/package_config.json':
            '{"configVersion": 2, "packages": []}',
      });
      await _init(root);

      final again = await _init(root);

      expect(again.exitCode, 0);
      expect(
        rowsOfBox(again.out, 'Files').first,
        'analysis_options.yaml  no change',
      );
      expect(
        _saidOf(again.out),
        contains(startsWith('! The preset cannot be read until')),
      );
    });
  });

  group('init is used wrongly, exits with 2 and writes no file,', () {
    Future<void> expectUsageError(
      List<String> arguments,
      String message, {
      Map<String, String> files = const {'pubspec.yaml': _pubspec},
    }) async {
      final root = await temporaryProject(files);
      final before = _filesOf(root);

      final run = await _init(root, arguments);

      expect(run.exitCode, 2, reason: '$arguments');
      expect(run.err, startsWith(message), reason: '$arguments');
      expect(run.out, isEmpty);
      expect(_filesOf(root), before);
    }

    test('with a preset that is none of the three', () async {
      await expectUsageError([
        '--preset',
        'loose',
      ], '"loose" is not an allowed value for option "--preset".');
    });

    test('with an argument', () async {
      await expectUsageError([
        'lib',
      ], '`init` takes no argument, and was given `lib`.');
    });

    test('in a directory that is no project root', () async {
      await expectUsageError(
        const [],
        'There is no `pubspec.yaml` in this directory. Run `assay init` '
        'from the root of the project.',
        files: const {},
      );
    });
  });

  group('init, in a file that starts with a byte order mark,', () {
    const mark = [0xEF, 0xBB, 0xBF];

    List<int> bytesOf(String root, String file) =>
        File(p.joinAll([root, ...p.posix.split(file)])).readAsBytesSync();

    Future<String> projectWith(Map<String, String> marked) async {
      final root = await _project();
      for (final MapEntry(key: file, value: text) in marked.entries) {
        File(p.joinAll([root, ...p.posix.split(file)]))
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync([...mark, ...utf8.encode(text)]);
      }
      return root;
    }

    test('keeps the mark in the options file, with every other byte that '
        'was not to change', () async {
      final root = await projectWith({_options: 'analyzer:\n  exclude: []\n'});

      final run = await _init(root);

      expect(run.exitCode, 0, reason: run.out);
      expect(bytesOf(root, _options), [
        ...mark,
        ...utf8.encode(
          'include: package:assay_lints/recommended.yaml\n'
          '\n'
          'analyzer:\n  exclude: []\n',
        ),
      ]);
    });

    test('keeps it in a file that holds nothing else, and changes nothing '
        'in a second run', () async {
      final root = await projectWith({_options: ''});

      await _init(root);
      final written = bytesOf(root, _options);
      final again = await _init(root);

      expect(written, [
        ...mark,
        ...utf8.encode('include: package:assay_lints/recommended.yaml\n'),
      ]);
      expect(titlesIn(again.out).last, 'ok Nothing to change.');
      expect(bytesOf(root, _options), written);
    });

    test('writes none into a file that had none', () async {
      final root = await _project({_options: 'analyzer:\n  exclude: []\n'});

      await _init(root);

      expect(bytesOf(root, _options).first, 'i'.codeUnitAt(0));
    });
  });

  group('init writes a file whole:', () {
    const before = 'analyzer:\n  exclude: []\n';
    const after = 'include: package:assay_lints/recommended.yaml\n\n$before';

    File fileOf(String root, String file) =>
        File(p.joinAll([root, ...p.posix.split(file)]));

    /// The permission bits of [file], as `chmod` names them.
    String modeOf(File file) => (file.statSync().mode & 0xFFF).toRadixString(8);

    List<String> keptBy(String root) {
      final kept = Directory(p.join(root, '.dart_tool', 'assay'));
      return [
        if (kept.existsSync())
          for (final entity in kept.listSync()) p.basename(entity.path),
      ];
    }

    test('the new text takes the place of the old one in one step, so '
        'the old text is never cut short: another name of the file it '
        'was in still holds it, and nothing of the write is left beside '
        'the file or under .dart_tool/assay', () async {
      final root = await _project({_options: before});
      final made = Process.runSync('ln', [
        fileOf(root, _options).path,
        p.join(root, 'analysis_options.yaml.kept'),
      ]);
      expect(made.exitCode, 0, reason: '${made.stderr}');

      final run = await _init(root);

      expect(run.exitCode, 0, reason: run.out);
      expect(_read(root, _options), after);
      expect(_read(root, 'analysis_options.yaml.kept'), before);
      expect(keptBy(root), isEmpty);
      expect(
        Directory(root)
            .listSync()
            .map((entity) => p.basename(entity.path))
            .where((name) => name.startsWith('analysis_options')),
        unorderedEquals([
          'analysis_options.yaml',
          'analysis_options.yaml.kept',
        ]),
      );
    }, testOn: '!windows');

    test('the file keeps the mode it had', () async {
      final root = await _project({_options: before});
      Process.runSync('chmod', ['664', fileOf(root, _options).path]);

      final run = await _init(root);

      expect(run.exitCode, 0, reason: run.out);
      expect(_read(root, _options), after);
      expect(modeOf(fileOf(root, _options)), '664');
    }, testOn: '!windows');

    test('a file that may not be written is left as it is, with the '
        'reason, though its directory would let it be replaced', () async {
      final root = await _project({_options: before});
      Process.runSync('chmod', ['444', fileOf(root, _options).path]);
      addTearDown(
        () => Process.runSync('chmod', ['644', fileOf(root, _options).path]),
      );

      final run = await _init(root);

      expect(run.exitCode, 2);
      expect(
        _saidOf(run.out),
        contains(startsWith('x Left as it is: it cannot be written: ')),
      );
      expect(_read(root, _options), before);
      expect(modeOf(fileOf(root, _options)), '444');
      expect(keptBy(root), isEmpty);
    }, testOn: '!windows');

    test(
      'a link stays a link, and the file it leads to is written',
      () async {
        final root = await _project({'shared/options.yaml': before});
        Link(
          fileOf(root, _options).path,
        ).createSync(p.join('shared', 'options.yaml'));

        final run = await _init(root);

        expect(run.exitCode, 0, reason: run.out);
        expect(
          FileSystemEntity.isLinkSync(fileOf(root, _options).path),
          isTrue,
        );
        expect(_read(root, 'shared/options.yaml'), after);
      },
      testOn: '!windows',
    );

    test(
      'where the new text cannot be kept under .dart_tool/assay first, '
      'the file is written where it is, as well as that can be done',
      () async {
        final root = await _project({_options: before});
        // A file stands where the directory would be.
        File(p.join(root, '.dart_tool', 'assay')).writeAsStringSync('');

        final run = await _init(root);

        expect(run.exitCode, 0, reason: run.out);
        expect(_read(root, _options), after);
      },
    );
  });

  test('init leaves a file that is not valid UTF-8 as it is, with the '
      'reason, and exits with 2', () async {
    final root = await _project();
    final options = File(p.join(root, _options))
      ..writeAsBytesSync([...'# caf'.codeUnits, 0xE9, 0x0A]);

    final run = await _init(root);

    expect(run.exitCode, 2);
    expect(
      _saidOf(run.out),
      contains(
        startsWith('x Left as it is: it cannot be read: it is not valid UTF-8'),
      ),
    );
    expect(options.readAsBytesSync(), [...'# caf'.codeUnits, 0xE9, 0x0A]);
  });

  for (final width in [60, 100, 120]) {
    for (final form in formsOnATerminal) {
      test('init makes every line of a box as wide as its frame on a '
          'terminal of $width columns, in the form ${form.name}', () async {
        final root = await _project({
          _options: 'plugins:\n  assay:\n    version: 0.1.0-dev\n',
        });
        final out = StringBuffer();
        await runAssay(
          ['init', '--color', form.colour],
          CommandEnvironment(
            workingDirectory: root,
            out: out,
            err: StringBuffer(),
            outIsTerminal: true,
            noColour: form.noColour,
            terminalColumns: width,
          ),
        );

        expectBoxesOfWidth('$out', width);
      });
    }
  }

  test('init writes ASCII characters only where standard output is no '
      'terminal, and marks a file and a line with colour on one', () async {
    final root = await _project({
      _options: 'plugins:\n  assay:\n    version: 0.1.0-dev\n',
    });

    final plain = await _init(root);
    final coloured = await _init(root, ['--color', 'always']);

    expect(nonAsciiIn(plain.out), isEmpty);
    expect(
      coloured.out,
      contains('\x1B[1manalysis_options.yaml\x1B[0m  \x1B[2mnot changed'),
    );
    expect(coloured.out, contains('\x1B[31m✗\x1B[0m  Left as it is: '));
    expect(
      coloured.out,
      contains('\x1B[31m╭─\x1B[0m \x1B[1m\x1B[31m✗ 1 file not changed'),
    );
  });
}

/// What the box of the files of [text] says of its file, below the
/// sub-heading of the file: each thing behind its mark, its lines joined,
/// wherever the box broke them.
List<String> _saidOf(String text) {
  final said = <String>[];
  for (final row in rowsOfBox(withoutColour(text), 'Files').skip(1)) {
    if (row.startsWith('   ')) {
      said.last = '${said.last} ${row.trim()}';
    } else if (row.isNotEmpty) {
      said.add('${row[0]} ${row.substring(3)}');
    }
  }
  return said;
}
