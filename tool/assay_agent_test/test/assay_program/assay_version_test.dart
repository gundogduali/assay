@TestOn('!windows')
library;

import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/files.dart';

const _session = 'session-1';

/// A program in a temporary directory that stands for assay: it runs
/// [body], a shell script, with the arguments it is given.
String _program(String body) {
  final program = joinPath([temporaryDirectory(), 'assay']);
  File(program).writeAsStringSync('#!/bin/sh\n$body\n');
  Process.runSync('chmod', ['+x', program]);
  return program;
}

/// A program that answers `version --json` with [json].
String _saying(String json) => _program("echo '$json'");

void main() {
  group('the check of the program assay', () {
    test('runs `version --json` after the arguments it is given, and takes '
        'a program that writes the result schema the plugin reads', () async {
      final program = _program(
        r'echo "{\"version\":\"1.2.3\",\"args\":\"$*\",'
        r'\"resultSchemas\":[\"assay.result/3\"],\"markSchemas\":[]}"',
      );

      final check = await checkAssay([program, 'before']);

      expect(check, isA<UsableAssay>());
      expect((check as UsableAssay).version, '1.2.3');
      expect(check.command, [program, 'before']);
    });

    test('does not take a program that writes other result schemas, as an '
        'assay of the version before, and says which it writes and which '
        'the plugin reads', () async {
      final program = _saying(
        '{"version":"0.1.0-dev","resultSchemas":["assay.result/2"],'
        '"markSchemas":["assay-mark/2"]}',
      );

      final check = await checkAssay([program]);

      expect(
        check,
        isA<UnusableAssay>().having(
          (it) => it.reason,
          'reason',
          'assay 0.1.0-dev writes the result schemas `assay.result/2`, and '
              'the agent plugin reads `assay.result/3`.',
        ),
      );
    });

    test('does not take a program that does not say which schemas it '
        'writes: one that refuses `version --json`, as an older assay does, '
        'and one that writes something else', () async {
      final refuses = _program('echo "Could not find an option" >&2; exit 64');
      final other = _saying('assay 0.0.1');

      final refused = await checkAssay([refuses]);
      final otherwise = await checkAssay([other]);

      expect(
        refused,
        isA<UnusableAssay>().having(
          (it) => it.reason,
          'reason',
          allOf(
            contains('ended with exit code 64'),
            contains('assay.result/3'),
          ),
        ),
      );
      expect(
        otherwise,
        isA<UnusableAssay>().having(
          (it) => it.reason,
          'reason',
          contains('wrote no object that names the result schemas'),
        ),
      );
    });

    test('takes the object on the last line where lines come before it, as '
        'from `dart pub global run`, which starts an assay activated from '
        'a path and says first that it resolved the packages', () async {
      final program = _program(
        "echo 'Resolving dependencies...'\n"
        "echo 'No dependencies would change in `../workspace`.'\n"
        'echo \'{"version":"1.2.3","resultSchemas":["assay.result/3"],'
        '"markSchemas":[]}\'',
      );

      final check = await checkAssay([program]);

      expect(
        check,
        isA<UsableAssay>().having((it) => it.version, 'version', '1.2.3'),
      );
    });

    test('says that a program that cannot be started could not be', () async {
      final check = await checkAssay([
        joinPath([temporaryDirectory(), 'missing']),
      ]);

      expect(
        check,
        isA<AssayNotStartable>().having(
          (it) => it.reason,
          'reason',
          contains('could not be started'),
        ),
      );
    });
  });

  group('the check of the program assay in a session', () {
    test('is made once and kept in the per-session store, and made again '
        'for another command', () async {
      final root = temporaryDirectory();
      var checks = 0;
      Future<AssayCheck> check(List<String> command) async {
        checks++;
        return UsableAssay(command, version: '1.0.0');
      }

      final first = await checkAssayOnce(
        projectRoot: root,
        session: _session,
        command: ['assay'],
        check: check,
      );
      final second = await checkAssayOnce(
        projectRoot: root,
        session: _session,
        command: ['assay'],
        check: check,
      );
      await checkAssayOnce(
        projectRoot: root,
        session: _session,
        command: ['dart', 'assay.dill'],
        check: check,
      );

      expect(checks, 2);
      expect((first as UsableAssay).version, '1.0.0');
      expect((second as UsableAssay).version, '1.0.0');
      expect(SessionStore(root).read(_session)['assay'], {
        'command': ['dart', 'assay.dill'],
        'version': '1.0.0',
      });
    });

    test('keeps a program that cannot be used, and not one that could not '
        'be started', () async {
      final root = temporaryDirectory();
      final checks = <String>[];
      Future<AssayCheck> check(List<String> command) async {
        checks.add(command.single);
        return command.single == 'old'
            ? const UnusableAssay('too old')
            : const AssayNotStartable('gone');
      }

      for (final command in ['old', 'old', 'gone', 'gone']) {
        await checkAssayOnce(
          projectRoot: root,
          session: _session,
          command: [command],
          check: check,
        );
      }

      expect(checks, ['old', 'gone', 'gone']);
    });
  });
}
