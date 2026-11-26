import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/files.dart';

/// The setting of Claude Code, which names the program assay.
final AssaySetting _claudeCode = const ClaudeCodeAdapter().assaySetting;

/// The setting of another agent, which names the program assay in a
/// variable of its own.
const _other = AssaySetting(
  variable: 'OTHER_AGENT_ASSAY_COMMAND',
  named: 'the variable `OTHER_AGENT_ASSAY_COMMAND`',
  place: 'the variable `OTHER_AGENT_ASSAY_COMMAND`',
);

/// Finds assay by [setting], Claude Code's unless given, where [programs]
/// are the paths at which there is a program.
AssayLocation _find(
  Map<String, String> environment, {
  Set<String> programs = const {},
  bool windows = false,
  AssaySetting? setting,
}) => findAssay(
  setting ?? _claudeCode,
  environment: environment,
  windows: windows,
  isProgram: programs.contains,
);

/// The command of [location], which must be found.
List<String> _commandOf(AssayLocation location) => switch (location) {
  FoundAssay(:final command) => command,
  AssayNotFound(:final reason) => fail('Not found: $reason'),
};

void main() {
  group('the program assay is found', () {
    test('first by the setting `assay_command`, a whole command line split '
        'into its words, before PATH and the pub cache', () {
      final location = _find(
        {
          _claudeCode.variable: "dart '/my tools/assay.dill'",
          'PATH': '/usr/bin',
          'HOME': '/home/someone',
        },
        programs: {'/usr/bin/assay', '/home/someone/.pub-cache/bin/assay'},
      );

      expect(_commandOf(location), ['dart', '/my tools/assay.dill']);
      expect((location as FoundAssay).foundBy, contains('assay_command'));
    });

    test('then on PATH, in the order of its directories, by an absolute '
        'path', () {
      final location = _find(
        {'PATH': '/opt/a:/opt/b/:/opt/c', 'HOME': '/home/someone'},
        programs: {'/opt/b/assay', '/opt/c/assay'},
      );

      expect(_commandOf(location), ['/opt/b/assay']);
    });

    test('then in the pub cache that PUB_CACHE names, or else in '
        '~/.pub-cache', () {
      final named = _find(
        {'PATH': '/usr/bin', 'PUB_CACHE': '/caches/pub', 'HOME': '/h'},
        programs: {'/caches/pub/bin/assay', '/h/.pub-cache/bin/assay'},
      );
      final home = _find(
        {'PATH': '/usr/bin', 'HOME': '/h'},
        programs: {'/h/.pub-cache/bin/assay'},
      );

      expect(_commandOf(named), ['/caches/pub/bin/assay']);
      expect(_commandOf(home), ['/h/.pub-cache/bin/assay']);
    });

    test('on Windows as assay.exe, assay.bat or assay.cmd, on Path and in '
        r'%LOCALAPPDATA%\Pub\Cache\bin', () {
      final onPath = _find(
        {'Path': r'C:\tools;C:\other'},
        programs: {r'C:\other\assay.bat'},
        windows: true,
      );
      final inCache = _find(
        {
          'PATH': r'C:\tools',
          'LOCALAPPDATA': r'C:\Users\someone\AppData\Local',
        },
        programs: {r'C:\Users\someone\AppData\Local\Pub\Cache\bin\assay.bat'},
        windows: true,
      );

      expect(_commandOf(onPath), [r'C:\other\assay.bat']);
      expect(_commandOf(inCache), [
        r'C:\Users\someone\AppData\Local\Pub\Cache\bin\assay.bat',
      ]);
    });

    test('on PATH as a file that may be run, and not as one that may '
        'not', () {
      final directory = temporaryDirectory();
      final program = File(joinPath([directory, 'assay']))
        ..writeAsStringSync('#!/bin/sh\n');
      final notFound = findAssay(_claudeCode, environment: {'PATH': directory});
      Process.runSync('chmod', ['+x', program.path]);
      final found = findAssay(_claudeCode, environment: {'PATH': directory});

      expect(notFound, isA<AssayNotFound>());
      expect(_commandOf(found), [program.path]);
    }, testOn: '!windows');
  });

  group('the program assay is not found', () {
    test('where it is nowhere it is looked for, and the reason says where '
        'that is', () {
      final location = _find({'PATH': '/usr/bin', 'HOME': '/h'});

      expect(
        location,
        isA<AssayNotFound>().having(
          (it) => it.reason,
          'reason',
          allOf(
            contains('PATH'),
            contains('pub cache'),
            contains('assay_command'),
          ),
        ),
      );
    });

    test('where the setting cannot be read as a command line, and the '
        'reason names the setting', () {
      final location = _find(
        {_claudeCode.variable: "dart '/x", 'PATH': '/usr/bin'},
        programs: {'/usr/bin/assay'},
      );

      expect(
        location,
        isA<AssayNotFound>().having(
          (it) => it.reason,
          'reason',
          allOf(contains("`dart '/x`"), contains('is not closed')),
        ),
      );
    });

    test('a setting of white space alone is no setting', () {
      final location = _find(
        {_claudeCode.variable: '  ', 'PATH': '/usr/bin'},
        programs: {'/usr/bin/assay'},
      );

      expect(_commandOf(location), ['/usr/bin/assay']);
    });
  });

  group("the reasons name Claude Code's setting as they always did", () {
    test('where assay is nowhere', () {
      expect(
        _find({'PATH': '/usr/bin'}),
        isA<AssayNotFound>().having(
          (it) => it.reason,
          'reason',
          'The program assay is not on PATH and not in the directory of the '
              'programs of the pub cache, and the setting `assay_command` of '
              'the agent plugin is not set.',
        ),
      );
    });

    test('where the setting cannot be read', () {
      expect(
        _find({_claudeCode.variable: "dart '/x"}),
        isA<AssayNotFound>().having(
          (it) => it.reason,
          'reason',
          startsWith(
            "The setting `assay_command` of the agent plugin, `dart '/x`, "
            'cannot be read as a command line: ',
          ),
        ),
      );
    });
  });

  group("with another agent's setting", () {
    test('the program assay is found by its variable, before PATH', () {
      final location = _find(
        {_other.variable: '/tools/assay', 'PATH': '/usr/bin'},
        programs: {'/usr/bin/assay'},
        setting: _other,
      );

      expect(_commandOf(location), ['/tools/assay']);
      expect((location as FoundAssay).foundBy, _other.named);
    });

    test("it is not found by Claude Code's variable, and the reasons name "
        'the setting as the agent names it', () {
      final notFound = _find({
        _claudeCode.variable: '/tools/assay',
        'PATH': '/usr/bin',
      }, setting: _other);
      final unreadable = _find({_other.variable: "dart '/x"}, setting: _other);

      expect(
        notFound,
        isA<AssayNotFound>().having(
          (it) => it.reason,
          'reason',
          allOf(
            endsWith(
              'and the variable `OTHER_AGENT_ASSAY_COMMAND` is not set.',
            ),
            isNot(contains('assay_command')),
          ),
        ),
      );
      expect(
        unreadable,
        isA<AssayNotFound>().having(
          (it) => it.reason,
          'reason',
          startsWith(
            "The variable `OTHER_AGENT_ASSAY_COMMAND`, `dart '/x`, cannot be "
            'read as a command line: ',
          ),
        ),
      );
    });
  });
}
