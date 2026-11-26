/// The release checks of what the agent plugin holds for Codex, each with
/// its outcome: what `dart tool/release_checks.dart` runs and prints beside
/// the checks of the plugin for Claude Code.
library;

import 'codex_plugin_checks.dart';
import 'outcome.dart';
import 'plugin_checks.dart';
import 'release_checks.dart';
import 'repository.dart';

/// Codex's manifest, the hooks file for Codex and Codex's marketplace file
/// agree with each other and with Claude Code's manifest.
Outcome codexPluginManifests(Repository repository) => Outcome.of(
  'the agent plugin for Codex and its marketplace agree',
  codexManifestProblems(
    manifest: repository.jsonAt('$pluginDirectory/$codexManifestFile'),
    hooks: repository.jsonAt('$pluginDirectory/$codexHooksFile'),
    marketplace: repository.jsonAt(codexMarketplaceFile),
    version: pluginManifestVersion(repository),
  ),
  note:
      '$pluginName in the marketplace $marketplaceName at '
      '${pluginManifestVersion(repository)}, with the hooks '
      '${codexHookEvents.keys.join(', ')}',
);

/// No file of the agent plugin is a symbolic link, which would keep Codex
/// from running any of its hooks.
Outcome pluginLinks(Repository repository) => Outcome.of(
  'the agent plugin holds no symbolic link',
  pluginLinkProblems(symbolicLinksBelow(repository.root, pluginDirectory)),
  note: 'none below $pluginDirectory',
);
