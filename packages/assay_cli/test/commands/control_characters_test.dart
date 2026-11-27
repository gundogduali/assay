/// The commands on a project whose options file and whose file names carry
/// characters a terminal would act on: what the program writes to its two
/// standard streams shows them, and never passes them on.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/temporary_project.dart';

const _pubspec = 'name: temporary_project\nenvironment:\n  sdk: ^3.11.0\n';

/// An entry of the rule map whose name clears the screen, sets the title
/// of the terminal and rings its bell, as YAML writes it.
const _ruleEntry = r'"avoid_dynamix\e[2J\e]0;owned\a": false';

/// The name of that entry as it is seen.
const _ruleSeen = r'avoid_dynamix\x1B[2J\x1B]0;owned\x07';

final RegExp _acting = RegExp(r'[\x00-\x09\x0B-\x1F\x7F-\x9F]');

Future<String> _misconfigured() => temporaryProject({
  'pubspec.yaml': _pubspec,
  'analysis_options.yaml': '${adoptsCore}assay:\n  rules:\n    $_ruleEntry\n',
  'lib/a.dart': 'int a = 1;\n',
});

void main() {
  group('a rule name of the options file that carries escape sequences', () {
    test('is shown by check in the plain form, with no escape code at '
        'all', () async {
      final run = await runProgram(await _misconfigured(), [
        'check',
        '--color',
        'never',
      ]);

      expect(run.exitCode, 2);
      expect(rowsOfBox(run.out, 'x Configuration errors'), [
        'analysis_options.yaml: assay.rules.$_ruleSeen',
        '  assay has no rule named `$_ruleSeen`.',
      ]);
      expect(_acting.allMatches(run.out), isEmpty);
    });

    test('is shown by check in the form for a terminal, with no escape '
        'code but those of the colours of the form', () async {
      final run = await runProgram(await _misconfigured(), [
        'check',
        '--color',
        'always',
      ]);

      expect(
        rowsOfBox(run.out, '✗ Configuration errors').first,
        'analysis_options.yaml: assay.rules.$_ruleSeen',
      );
      expect(
        run.out,
        contains(
          ConsoleStyle.terminal.bold(ConsoleStyle.terminal.red('✗ FAIL')),
        ),
      );
      expect(
        _acting.allMatches(run.out.replaceAll(ConsoleStyle.ownCodes, '')),
        isEmpty,
      );
    });

    test('is shown by the GitHub reporter, and is an escape of the format '
        'in the JSON of a reporter that writes JSON', () async {
      final root = await _misconfigured();

      final github = await runProgram(root, ['check', '--reporter', 'github']);
      final json = await runProgram(root, ['check', '--reporter', 'json']);

      expect(github.out, contains('`$_ruleSeen`'));
      expect(_acting.allMatches(github.out), isEmpty);
      expect(_acting.allMatches(json.out), isEmpty);
      expect(
        jsonEncode(jsonDecode(json.out)),
        contains(r'avoid_dynamix\u001b[2J\u001b]0;owned\u0007'),
      );
    });

    test('is shown by config, as whatever any command writes for a person '
        'to read is', () async {
      final run = await runProgram(await _misconfigured(), ['config']);

      expect(run.out, contains(_ruleSeen));
      expect(_acting.allMatches(run.out), isEmpty);
    });
  });

  group('a path glob of the options file that carries a line feed and a '
      'colour code of the style', () {
    // As YAML writes them: a second line that reads like a line of the
    // summary, in a colour. The bracket of the colour code opens a set of
    // characters for a glob, which the next bracket closes.
    const assayGlob = r'"lib/a\nPreset    strict\e[32m]/**"';
    const analyzerGlob = r'"gen/b\n\e[31m]Rules/**"';
    const assaySeen = r'lib/a\nPreset    strict\x1B[32m]/**';
    const analyzerSeen = r'gen/b\n\x1B[31m]Rules/**';

    Future<String> project() => temporaryProject({
      'pubspec.yaml': _pubspec,
      'analysis_options.yaml':
          '${adoptsCore}analyzer:\n  exclude:\n    - $analyzerGlob\n'
          'assay:\n  exclude:\n    - $assayGlob\n',
      'lib/a.dart': 'int a = 1;\n',
    });

    for (final arguments in [
      ['config'],
      ['config', '--verbose'],
    ]) {
      test('is shown by `${arguments.join(' ')}` on the line of its list: '
          'it starts no line and colours nothing', () async {
        final run = await runProgram(await project(), [
          ...arguments,
          '--color',
          'always',
        ]);

        expect(run.out, contains(assaySeen));
        expect(run.out, contains(analyzerSeen));
        expect(run.out, isNot(contains('\nPreset    strict')));
        expect(run.out, isNot(contains('\x1B[32m]')));
        expect(run.out, isNot(contains('\x1B[31m]')));
      });
    }
  });

  test('the name of an options file that carries a line feed and a colour '
      'code of the style is shown by config wherever it names the '
      'file', () async {
    const name = 'more\n\x1B[31mRules.yaml';
    const seen = r'more\n\x1B[31mRules.yaml';
    final root = await temporaryProject({
      'pubspec.yaml': _pubspec,
      'analysis_options.yaml': 'include: "more\\n\\e[31mRules.yaml"\n',
    });
    File(p.join(root, name)).writeAsStringSync(
      '${adoptsCore}analyzer:\n  exclude:\n    - gen/**\n'
      'assay:\n  exclude:\n    - old/**\n'
      '  rules:\n    avoid_dynamic: false\n',
    );

    final run = await runProgram(root, [
      'config',
      '--verbose',
      '--color',
      'always',
    ]);

    expect(run.exitCode, 0);
    expect(
      run.out,
      stringContainsInOrder([
        'avoid_dynamic',
        'off in $seen',
        '($seen)',
        'old/**',
        '($seen)',
        'gen/**',
      ]),
    );
    expect(run.out, isNot(contains('\x1B[31mRules')));
    expect(run.out, isNot(contains('\nRules.yaml')));
  }, testOn: '!windows');

  test('a file name that carries an escape sequence is shown in the '
      'heading of its violations, and in what standard error says of a '
      'path that is not there', () async {
    const name = 'b\x1B[2Jc_x.dart';
    const seen = r'b\x1B[2Jc_x.dart';
    final root = await temporaryProject({
      'pubspec.yaml': _pubspec,
      'analysis_options.yaml': adoptsCore,
    });
    File(p.join(root, 'lib', name))
      ..parent.createSync()
      ..writeAsStringSync('dynamic x = 1;\n');

    final run = await runProgram(root, ['check']);
    final missing = await runProgram(root, ['check', 'lib/gone\x1B[2J.dart']);

    expect(run.exitCode, 1);
    expect(run.out, contains('| lib/$seen  1 violation '));
    expect(_acting.allMatches(run.out), isEmpty);
    expect(missing.exitCode, 2);
    expect(
      missing.err,
      startsWith(r'There is no file or directory at `lib/gone\x1B[2J.dart`.'),
    );
    expect(_acting.allMatches(missing.err), isEmpty);
  }, testOn: '!windows');

  group('what a command writes to a standard stream', () {
    test('is shown line by line, with the ends of its lines as they '
        'are', () {
      final written = StringBuffer();
      ProgramOutput(written)
        ..write('one\x1B[2J\n')
        ..writeln('two\x07')
        ..writeAll(['three', 'four\r'], '\n')
        ..writeCharCode(0x1B)
        ..writeln();

      expect(
        written.toString(),
        'one\\x1B[2J\ntwo\\x07\nthree\nfour\\r\\x1B\n',
      );
    });

    test('keeps the escape codes it is told to keep, the colours of the '
        "program's own, and shows every other", () {
      final written = StringBuffer();
      ProgramOutput(
        written,
        keeping: ConsoleStyle.ownCodes,
      ).write('\x1B[31mred\x1B[0m\x1B[5m\x1B[2J');

      expect(written.toString(), '\x1B[31mred\x1B[0m\\x1B[5m\\x1B[2J');
    });

    test('arrives whole when the output is told to take no more while a '
        'command waits for what it wrote: both wait for the same end, and '
        'what is written afterwards goes nowhere', () async {
      final directory = Directory.systemTemp.createTempSync('assay_output_');
      addTearDown(() => directory.deleteSync(recursive: true));
      final file = File(p.join(directory.path, 'out.txt'));
      final sink = file.openWrite();
      final output = ProgramOutput(sink)..writeAsItIs('x' * 500000);

      final delivered = output.delivered();
      final ended = output.end();
      output.writeln('too late');

      expect(await delivered, isTrue);
      await ended;
      expect(await output.delivered(), isFalse);
      await sink.close();
      expect(file.readAsStringSync(), 'x' * 500000);
    });

    test('is written as it is when it is a report or an answer in a '
        'format of its own', () {
      final written = StringBuffer();
      ProgramOutput(written).writeAsItIs('{"a":"\x7F"}\t\n');

      expect(written.toString(), '{"a":"\x7F"}\t\n');
    });
  });
}
