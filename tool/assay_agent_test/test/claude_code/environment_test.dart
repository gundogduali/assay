/// The agent adapter of Claude Code, in memory: what Claude Code hands the
/// hooks besides their inputs, the project root and the plugin's setting
/// `assay_command`, and what it can be answered with at turn end.
library;

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

const _adapter = ClaudeCodeAdapter();

void main() {
  group('the project root under Claude Code', () {
    test('is the directory that CLAUDE_PROJECT_DIR names', () {
      expect(
        _adapter.projectRootIn({
          'CLAUDE_PROJECT_DIR': '/work/project',
        }, current: '/work/project/lib'),
        '/work/project',
      );
    });

    test('is the directory the hook runs in where CLAUDE_PROJECT_DIR is not '
        'set, or set to nothing', () {
      for (final environment in [
        <String, String>{},
        {'CLAUDE_PROJECT_DIR': ''},
      ]) {
        expect(
          _adapter.projectRootIn(environment, current: '/work/project'),
          '/work/project',
          reason: '$environment',
        );
      }
    });
  });

  test("the setting that names the program assay is the plugin's setting "
      '`assay_command`, which Claude Code hands the hooks in '
      'CLAUDE_PLUGIN_OPTION_ASSAY_COMMAND', () {
    final AssaySetting(:variable, :named, :place) = _adapter.assaySetting;

    expect(variable, 'CLAUDE_PLUGIN_OPTION_ASSAY_COMMAND');
    expect(named, 'the setting `assay_command` of the agent plugin');
    expect(place, 'the settings of the agent plugin');
  });

  test('Claude Code is handed the news of a gate that passes, and bounds '
      'the blocks in a row itself', () {
    final AgentCapabilities(:handsNewsToAgent, :blocksWithoutStateInARow) =
        _adapter.capabilities;

    expect(handsNewsToAgent, isTrue);
    expect(blocksWithoutStateInARow, isNull);
  });
}
