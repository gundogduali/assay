/// The readme of the agent plugin says what the plugin is: the names it is
/// installed by in Claude Code and in Codex, the setting of each agent, the
/// hooks and where it keeps its state.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import 'support/activated_assay.dart';
import 'support/codex_wiring.dart';
import 'support/files.dart';
import 'support/plugin_runs.dart';

Map<String, Object?> _json(String root, String file) =>
    jsonDecode(File(pathIn(root, file)).readAsStringSync())
        as Map<String, Object?>;

/// The source that [readme] adds as a marketplace with [command], in the
/// first line that starts with it.
String? _marketplaceSource(String readme, String command) => RegExp(
  '^${RegExp.escape(command)} (\\S+)\$',
  multiLine: true,
).firstMatch(readme)?.group(1);

void main() {
  final readme = File(pathIn(pluginRoot(), 'README.md')).readAsStringSync();

  test('installs the plugin by the names of its manifest and of the '
      'marketplace', () {
    final manifest = _json(pluginRoot(), '.claude-plugin/plugin.json');
    final marketplace = _json(
      workspaceRoot(),
      '.claude-plugin/marketplace.json',
    );

    expect(readme, startsWith('# ${manifest['name']}\n'));
    expect(
      readme,
      contains('/plugin install ${manifest['name']}@${marketplace['name']}\n'),
    );
  });

  test('installs the plugin in Codex by the names of its manifest for Codex '
      'and of the marketplace of Codex, from the same repository', () {
    final manifest = _json(pluginRoot(), '.codex-plugin/plugin.json');
    final marketplace = _json(
      workspaceRoot(),
      '.agents/plugins/marketplace.json',
    );

    expect(
      readme,
      contains('codex plugin add ${manifest['name']}@${marketplace['name']}\n'),
    );
    expect(
      _marketplaceSource(readme, 'codex plugin marketplace add'),
      allOf(isNotNull, _marketplaceSource(readme, '/plugin marketplace add')),
    );
  });

  test('names the setting of each agent, that of the manifest for Claude '
      'Code and the variable of Codex, how assay is found and the result '
      'schema it reads', () {
    final manifest = _json(pluginRoot(), '.claude-plugin/plugin.json');
    final settings = manifest['userConfig'] as Map<String, Object?>? ?? {};

    for (final setting in settings.keys) {
      expect(readme, contains('`$setting`'));
    }
    expect(readme, contains('`${const CodexAdapter().assaySetting.variable}`'));
    expect(readme, contains('assay version --json'));
    expect(readme, contains('`${GateResult.schema}`'));
  });

  test('names the tools after which each agent runs the hook after an '
      'edit', () {
    final claudeCode = wiredHooks()[ClaudeCodeHook.afterEdit]?.matcher;
    final codex = codexWiredHooks(
      codexPluginRoot(),
    )[CodexHook.afterEdit]?.matcher;

    expect([claudeCode, codex], everyElement(isNotNull));
    for (final tool in [...?claudeCode?.split('|'), ?codex]) {
      expect(readme, contains('`$tool`'), reason: tool);
    }
  });

  test('names the hooks it has, where it keeps its state and how long', () {
    expect(wiredHooks(), hasLength(3));
    expect(codexWiredHooks(codexPluginRoot()), hasLength(3));
    for (final place in [
      SessionStore.directory,
      MarkFiles.directory,
      SessionReports.directory,
      HookLog.path,
    ]) {
      final last = place.split('/').last;
      expect(readme, contains('`$last'), reason: place);
    }
    expect(readme, contains('`.dart_tool/assay_agent/`'));
    expect(readme, contains('${sessionRetention.inDays} days'));
    for (final hook in ['At session start', 'After each edit', 'At turn end']) {
      expect(readme, contains('**$hook**'));
    }
  });

  test('says to run by hand, where the gate could not run, the gate the '
      'plugin runs: on the change since the mark of the session', () {
    final troubleshooting = readme.substring(
      readme.indexOf('## Troubleshooting'),
    );
    final couldNotRun = troubleshooting.substring(
      troubleshooting.indexOf('**The gate could not run.**'),
      troubleshooting.indexOf('**An update does not arrive.**'),
    );

    expect(
      couldNotRun.replaceAll(RegExp(r'\s+'), ' '),
      allOf(
        contains('`assay gate --scope changed --since <mark>`'),
        contains('`${MarkFiles.directory}/`'),
      ),
    );
  });
}
