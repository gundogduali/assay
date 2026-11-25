/// The readme of the agent plugin says what the plugin is: the names it is
/// installed by, its setting, its hooks and where it keeps its state.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import 'support/activated_assay.dart';
import 'support/files.dart';
import 'support/plugin_runs.dart';

Map<String, Object?> _json(String root, String file) =>
    jsonDecode(File(pathIn(root, file)).readAsStringSync())
        as Map<String, Object?>;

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

  test('names the setting of the manifest, how assay is found and the '
      'result schema it reads', () {
    final manifest = _json(pluginRoot(), '.claude-plugin/plugin.json');
    final settings = manifest['userConfig'] as Map<String, Object?>? ?? {};

    for (final setting in settings.keys) {
      expect(readme, contains('`$setting`'));
    }
    expect(readme, contains('assay version --json'));
    expect(readme, contains('`${GateResult.schema}`'));
  });

  test('names the hooks it has, where it keeps its state and how long', () {
    expect(wiredHooks(), hasLength(3));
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
