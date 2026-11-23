import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';
import '../support/json_values.dart';

/// The settings of a project that holds nothing but the three hooks, as
/// they were wired by hand and tried in sessions of Claude Code.
const _threeHooks = r'''
{
  "hooks": {
    "SessionStart": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay session start --agent claude-code"
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay ledger record --agent claude-code"
          }
        ]
      }
    ],
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay gate --agent claude-code"
          }
        ]
      }
    ]
  }
}
''';

HooksWired _wired(
  String? text, {
  Set<ClaudeCodeHook> wiredElsewhere = const {},
}) {
  final wiring = wireHooks(text, wiredElsewhere: wiredElsewhere);
  expect(
    wiring,
    isA<HooksWired>(),
    reason: wiring is HookWiringRefused ? wiring.reason : null,
  );
  return wiring as HooksWired;
}

String _refused(String text) {
  final wiring = wireHooks(text);
  expect(wiring, isA<HookWiringRefused>());
  return (wiring as HookWiringRefused).reason;
}

void main() {
  group('wiring the hooks in a project with no settings', () {
    test('gives the three hooks: at session start, after each of the two '
        'tools that write a file, and at turn end, each the bare command '
        'run from the project directory', () {
      final wired = _wired(null);

      expect(wired.text, _threeHooks.trimLeft());
      expect(wired.added, ClaudeCodeHook.values);
    });

    test('gives the same for a file that holds nothing, or an object with '
        'no entry', () {
      for (final text in ['', '\n', '{}', '{ }\n']) {
        expect(_wired(text).text, _threeHooks.trimLeft(), reason: '"$text"');
      }
    });
  });

  group('wiring the hooks in settings that hold other things', () {
    const settings = '''
{
  "permissions": {
    "allow": ["Bash(dart test:*)", "Read"],
    "deny": []
  },
  "env": {"TZ": "UTC"}
}
''';

    test('adds the hooks as the last entry, and leaves every character '
        'that was there where it was', () {
      final wired = _wired(settings);

      expect(wired.text, r'''
{
  "permissions": {
    "allow": ["Bash(dart test:*)", "Read"],
    "deny": []
  },
  "env": {"TZ": "UTC"},
  "hooks": {
    "SessionStart": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay session start --agent claude-code"
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay ledger record --agent claude-code"
          }
        ]
      }
    ],
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay gate --agent claude-code"
          }
        ]
      }
    ]
  }
}
''');
      expect(wired.added, ClaudeCodeHook.values);
    });

    test('keeps the hooks of others, in their order, and adds each of its '
        'own as the last group of its event', () {
      const withHooks = '''
{
    "hooks": {
        "Stop": [
            {"hooks": [{"type": "command", "command": "say done"}]}
        ],
        "PostToolUse": [
            {
                "matcher": "Edit|Write",
                "hooks": [{"type": "command", "command": "dart format ."}]
            },
            {"matcher": "Bash", "hooks": []}
        ],
        "PreToolUse": []
    },
    "model": "opus"
}
''';

      final wired = _wired(withHooks);

      expect(wired.text, r'''
{
    "hooks": {
        "Stop": [
            {"hooks": [{"type": "command", "command": "say done"}]},
            {
                "hooks": [
                    {
                        "type": "command",
                        "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay gate --agent claude-code"
                    }
                ]
            }
        ],
        "PostToolUse": [
            {
                "matcher": "Edit|Write",
                "hooks": [{"type": "command", "command": "dart format ."}]
            },
            {"matcher": "Bash", "hooks": []},
            {
                "matcher": "Edit|Write",
                "hooks": [
                    {
                        "type": "command",
                        "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay ledger record --agent claude-code"
                    }
                ]
            }
        ],
        "PreToolUse": [],
        "SessionStart": [
            {
                "hooks": [
                    {
                        "type": "command",
                        "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay session start --agent claude-code"
                    }
                ]
            }
        ]
    },
    "model": "opus"
}
''');
      expect(wired.added, ClaudeCodeHook.values);
    });

    test('writes into an empty hooks object and an empty list of an event', () {
      final wired = _wired('{\n  "hooks": {\n    "Stop": []\n  }\n}\n');

      expect(
        (jsonDecode(wired.text) as Map<String, Object?>)['hooks'],
        allOf(
          isA<Map<String, Object?>>().having(
            (hooks) => hooks.keys,
            'the events, in order',
            ['Stop', 'SessionStart', 'PostToolUse'],
          ),
          (jsonDecode(_threeHooks) as Map<String, Object?>)['hooks'],
        ),
      );
      expect(
        wired.text,
        startsWith('{\n  "hooks": {\n    "Stop": [\n      {\n'),
      );
    });

    test('writes into a text of one line on that one line', () {
      final wired = _wired('{"model":"opus","hooks":{"Stop":[]}}');

      expect(wired.text, isNot(contains('\n')));
      expect(wired.text, startsWith('{"model":"opus","hooks":{"Stop":[{'));
      expect(
        (jsonDecode(wired.text) as Map<String, Object?>)['hooks'],
        (jsonDecode(_threeHooks) as Map<String, Object?>)['hooks'],
      );
    });

    test('keeps the line breaks of a file that is written with carriage '
        'returns', () {
      final wired = _wired('{\r\n  "model": "opus"\r\n}\r\n');

      expect(wired.text, startsWith('{\r\n  "model": "opus",\r\n  "hooks": {'));
      expect(wired.text.replaceAll('\r\n', ''), isNot(contains('\n')));
    });
  });

  group('wiring the hooks where some are wired already', () {
    test('changes nothing when the three are there', () {
      expect(wireHooks(_threeHooks), isA<HooksAlreadyWired>());
    });

    test('adds a second time none of them: writing the settings it gave '
        'again changes nothing', () {
      for (final text in [null, '{"model": "opus"}\n']) {
        expect(wireHooks(_wired(text).text), isA<HooksAlreadyWired>());
      }
    });

    test('adds only the hook that is missing, and says which', () {
      final settings = jsonDecode(_threeHooks) as Map<String, Object?>;
      jsonObject(settings['hooks']).remove('SessionStart');

      final wired = _wired(
        const JsonEncoder.withIndent('  ').convert(settings),
      );

      expect(wired.added, [ClaudeCodeHook.sessionStart]);
      expect(
        (jsonDecode(wired.text) as Map<String, Object?>)['hooks'],
        isA<Map<String, Object?>>().having((hooks) => hooks.keys, 'events', [
          'PostToolUse',
          'Stop',
          'SessionStart',
        ]),
      );
    });

    test('takes a hook for wired whichever way its command names the '
        'program: through the Dart tool, or from a checkout of the '
        'source', () {
      String settingsWith(String program) => jsonEncode({
        'hooks': {
          for (final hook in ClaudeCodeHook.values)
            hook.event: [
              {
                'hooks': [
                  {
                    'type': 'command',
                    'command':
                        'cd "\$CLAUDE_PROJECT_DIR" && $program '
                        '${hook.arguments}',
                  },
                ],
              },
            ],
        },
      });

      for (final program in [
        'dart pub global run assay_cli:assay',
        '/opt/dart/bin/dart /src/assay/packages/assay_cli/bin/assay.dart',
        r'"$HOME/.pub-cache/bin/assay"',
      ]) {
        expect(
          wireHooks(settingsWith(program)),
          isA<HooksAlreadyWired>(),
          reason: program,
        );
      }
      expect(hooksWiredIn(settingsWith('assay')), ClaudeCodeHook.values);
    });

    test('does not take the hook of another program, or one of assay under '
        'another event, for one of its own', () {
      final settings = jsonEncode({
        'hooks': {
          'Stop': [
            {
              'hooks': [
                {'command': 'my-assay gate --agent claude-code'},
                {'command': 'assay gate --agent claude-code-next'},
                {'command': 'assay ledger record --agent claude-code'},
              ],
            },
          ],
        },
      });

      expect(hooksWiredIn(settings), isEmpty);
    });

    test('takes a hook for wired whose command gives the program an '
        'option before it names the agent', () {
      String stop(String command) => jsonEncode({
        'hooks': {
          'Stop': [
            {
              'hooks': [
                {'type': 'command', 'command': command},
              ],
            },
          ],
        },
      });

      for (final command in [
        r'cd "$CLAUDE_PROJECT_DIR" && assay gate --color never --agent '
            'claude-code',
        'assay gate --scope changed --agent claude-code',
        'assay gate --scope=changed --agent=claude-code',
        'assay gate --color never --agent claude-code 2>> /tmp/gate.log',
      ]) {
        expect(hooksWiredIn(stop(command)), {
          ClaudeCodeHook.turnEnd,
        }, reason: command);
      }
      for (final command in [
        // The agent is named to another command of the same line.
        'assay gate --scope changed; other --agent claude-code',
        'assay gate --scope changed && other --agent claude-code',
        'assay gate --scope changed | other --agent claude-code',
        'assay gate --color never --agent claude-code-next',
        'assay gate --color never',
      ]) {
        expect(hooksWiredIn(stop(command)), isEmpty, reason: command);
      }
    });

    test('takes the hook after each edit for wired only where it runs '
        'after both tools that write a file, as Claude Code reads the '
        'matcher of its group', () {
      Set<ClaudeCodeHook> wiredUnder(List<Object?> matchers) => hooksWiredIn(
        jsonEncode({
          'hooks': {
            'PostToolUse': [
              for (final matcher in matchers)
                {
                  if (matcher != #none) 'matcher': matcher,
                  'hooks': [
                    {
                      'type': 'command',
                      'command': 'assay ledger record --agent claude-code',
                    },
                  ],
                },
            ],
          },
        }),
      );

      for (final matchers in [
        ['Edit|Write'],
        ['Write|Edit|NotebookEdit'],
        ['Edit, Write'],
        ['*'],
        [''],
        [#none],
        // A matcher with any other character is a regular expression that
        // matches anywhere in the name of the tool.
        ['.*'],
        [r'^(Edit|Write)$'],
        ['Edit|Writ.'],
        // Each tool in a group of its own.
        ['Edit', 'Write'],
      ]) {
        expect(wiredUnder(matchers), {
          ClaudeCodeHook.afterEdit,
        }, reason: '$matchers');
      }
      for (final matchers in [
        ['Bash'],
        ['Edit'],
        ['Write', 'Bash'],
        ['edit|write'],
        ['EditWrite'],
        [r'^Edit$'],
        ['Edit|Write('],
        [3],
      ]) {
        expect(wiredUnder(matchers), isEmpty, reason: '$matchers');
      }
    });

    test('adds the hook after each edit beside one that runs after another '
        'tool only', () {
      final wired = _wired(
        jsonEncode({
          'hooks': {
            'PostToolUse': [
              {
                'matcher': 'Bash',
                'hooks': [
                  {
                    'type': 'command',
                    'command': 'assay ledger record --agent claude-code',
                  },
                ],
              },
            ],
          },
        }),
        wiredElsewhere: {ClaudeCodeHook.sessionStart, ClaudeCodeHook.turnEnd},
      );

      expect(wired.added, [ClaudeCodeHook.afterEdit]);
      expect(
        jsonObject(
          (jsonDecode(wired.text) as Map<String, Object?>)['hooks'],
        )['PostToolUse'],
        hasLength(2),
      );
    });

    test('takes the hook at session start for wired only where it runs '
        'for every way a session starts, as Claude Code reads the matcher '
        'of its group', () {
      Set<ClaudeCodeHook> wiredUnder(List<Object?> matchers) => hooksWiredIn(
        jsonEncode({
          'hooks': {
            'SessionStart': [
              for (final matcher in matchers)
                {
                  if (matcher != #none) 'matcher': matcher,
                  'hooks': [
                    {
                      'type': 'command',
                      'command': 'assay session start --agent claude-code',
                    },
                  ],
                },
            ],
          },
        }),
      );

      for (final matchers in [
        [#none],
        [''],
        ['*'],
        ['startup|resume|clear|compact|fork'],
        ['fork, compact, clear, resume, startup'],
        // A matcher with any other character is a regular expression that
        // matches anywhere in the name of the way.
        ['.*'],
        [r'^(startup|resume|clear|compact|fork)$'],
        // The ways in groups of their own.
        ['startup|clear|fork', 'resume|compact'],
        ['startup', #none],
      ]) {
        expect(wiredUnder(matchers), {
          ClaudeCodeHook.sessionStart,
        }, reason: '$matchers');
      }
      for (final matchers in [
        ['startup'],
        ['startup|resume'],
        ['startup|resume|clear|compact'],
        ['startup|clear|fork', 'resume'],
        ['Startup|Resume|Clear|Compact|Fork'],
        [r'^startup$'],
        ['startup|resume|clear|compact|fork('],
        [3],
      ]) {
        expect(wiredUnder(matchers), isEmpty, reason: '$matchers');
      }
    });

    test('adds the hook at session start beside one that runs only when a '
        'new session starts, and not when one is resumed, cleared or '
        'compacted', () {
      final wired = _wired(
        jsonEncode({
          'hooks': {
            'SessionStart': [
              {
                'matcher': 'startup',
                'hooks': [
                  {
                    'type': 'command',
                    'command': 'assay session start --agent claude-code',
                  },
                ],
              },
            ],
          },
        }),
        wiredElsewhere: {ClaudeCodeHook.afterEdit, ClaudeCodeHook.turnEnd},
      );

      expect(wired.added, [ClaudeCodeHook.sessionStart]);
      final groups = jsonObject(
        (jsonDecode(wired.text) as Map<String, Object?>)['hooks'],
      )['SessionStart'];
      expect(groups, [anything, isNot(contains('matcher'))]);
    });

    test('takes the hook at turn end for wired under any matcher: its '
        'event takes none, and Claude Code does not read one there', () {
      expect(
        hooksWiredIn(
          jsonEncode({
            'hooks': {
              'Stop': [
                {
                  'matcher': 'Bash',
                  'hooks': [
                    {
                      'type': 'command',
                      'command': 'assay gate --agent claude-code',
                    },
                  ],
                },
              ],
            },
          }),
        ),
        {ClaudeCodeHook.turnEnd},
      );
    });

    test('does not add a hook that the other settings file of the project '
        'wires', () {
      final wired = _wired(
        '{}',
        wiredElsewhere: {ClaudeCodeHook.sessionStart, ClaudeCodeHook.turnEnd},
      );

      expect(wired.added, [ClaudeCodeHook.afterEdit]);
      expect(hooksWiredIn(wired.text), {ClaudeCodeHook.afterEdit});
      expect(
        wireHooks(null, wiredElsewhere: ClaudeCodeHook.values.toSet()),
        isA<HooksAlreadyWired>(),
      );
    });
  });

  group('wiring the hooks refuses, and gives no text,', () {
    test('settings with a comment, which is no JSON, and says where', () {
      expect(
        _refused('{\n  // ours\n  "model": "opus"\n}\n'),
        allOf(
          startsWith('it cannot be read as JSON ('),
          contains(' at line 2, column 3). '),
          endsWith('JSON takes no comment and no comma after a last entry'),
        ),
      );
    });

    test('settings with a comma after the last entry', () {
      expect(
        _refused('{\n  "model": "opus",\n}\n'),
        startsWith('it cannot be read as JSON ('),
      );
    });

    test('settings that are no object', () {
      expect(_refused('[]'), 'its content is not a JSON object');
      expect(_refused('"hooks"'), 'its content is not a JSON object');
    });

    test('settings whose hooks are not in the form Claude Code reads', () {
      expect(
        _refused('{"hooks": []}'),
        'its `hooks` entry is not an object of events, the form Claude Code '
        'reads',
      );
      expect(
        _refused('{"hooks": {"Stop": {"hooks": []}}}'),
        'its `hooks.Stop` entry is not a list, the form Claude Code reads',
      );
    });
  });

  test('the other form of a hook command starts the same command of assay '
      'through the Dart tool', () {
    expect(
      ClaudeCodeHook.turnEnd.fallbackCommand,
      'dart pub global run assay_cli:assay gate --agent claude-code',
    );
  });
}
