/// The agent adapter of Codex, in memory: what Codex hands the hooks
/// besides their inputs, the directory they run in and the environment of
/// the session, how the program assay is named there, and what Codex can
/// be answered with at turn end.
library;

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

const _adapter = CodexAdapter();

void main() {
  test('the project root under Codex is the directory the hook runs in, '
      'which is the one the session works in, also where '
      'CLAUDE_PROJECT_DIR is inherited from a session of Claude Code', () {
    for (final environment in [
      <String, String>{},
      {'CLAUDE_PROJECT_DIR': '/work/other'},
      {'PLUGIN_ROOT': '/plugins/assay-agent'},
    ]) {
      expect(
        _adapter.projectRootIn(environment, current: '/work/project'),
        '/work/project',
        reason: '$environment',
      );
    }
  });

  group('the program assay under Codex', () {
    test('is named by the environment variable ASSAY_COMMAND: the plugins '
        'of Codex have no settings', () {
      final AssaySetting(:variable, :named, :place) = _adapter.assaySetting;

      expect(variable, 'ASSAY_COMMAND');
      expect(named, 'the environment variable `ASSAY_COMMAND`');
      expect(place, 'the environment variable `ASSAY_COMMAND`');
    });

    test('is found by the command line in ASSAY_COMMAND, and not by the '
        'setting of Claude Code', () {
      final byCodex = findAssay(
        _adapter.assaySetting,
        environment: {'ASSAY_COMMAND': 'dart /opt/assay/assay.dill'},
        windows: false,
        isProgram: (_) => false,
      );
      final byClaudeCode = findAssay(
        _adapter.assaySetting,
        environment: {
          'CLAUDE_PLUGIN_OPTION_ASSAY_COMMAND': 'dart /opt/assay/assay.dill',
        },
        windows: false,
        isProgram: (_) => false,
      );

      expect(
        byCodex,
        isA<FoundAssay>()
            .having((it) => it.command, 'command', [
              'dart',
              '/opt/assay/assay.dill',
            ])
            .having(
              (it) => it.foundBy,
              'found by',
              'the environment variable `ASSAY_COMMAND`',
            ),
      );
      expect(
        byClaudeCode,
        isA<AssayNotFound>().having(
          (it) => it.reason,
          'reason',
          'The program assay is not on PATH and not in the directory of the '
              'programs of the pub cache, and the environment variable '
              '`ASSAY_COMMAND` is not set.',
        ),
      );
    });

    test('where it is missing, the person is told to set the command in '
        'ASSAY_COMMAND', () {
      expect(
        assayMissingNotice('assay is missing.', setting: _adapter.assaySetting),
        contains(
          'Next: install assay, or set the command that runs it in the '
          'environment variable `ASSAY_COMMAND`. ',
        ),
      );
      expect(
        assayUnusableNotice('assay is old.', setting: _adapter.assaySetting),
        contains(
          'or set the command that runs one in the environment variable '
          '`ASSAY_COMMAND`. ',
        ),
      );
    });
  });

  test('Codex is not handed the news of a gate that passes, and is released '
      'after eight blocks in a row with no state to compare: it continues a '
      'turn on every block, without a count', () {
    final AgentCapabilities(:handsNewsToAgent, :blocksWithoutStateInARow) =
        _adapter.capabilities;

    expect(handsNewsToAgent, isFalse);
    expect(blocksWithoutStateInARow, 8);
  });

  test('the name the launchers know Codex by', () {
    expect(CodexAdapter.name, 'codex');
  });
}
