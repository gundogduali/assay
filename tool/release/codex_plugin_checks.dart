/// The release checks on what the agent plugin holds for Codex beside what
/// it holds for Claude Code: Codex's manifest of the plugin, its hooks file
/// for Codex and Codex's marketplace file at the repository root agree with
/// each other and with Claude Code's manifest; and no file of the plugin is
/// a symbolic link.
///
/// Codex reads the manifest of a plugin from `.codex-plugin/plugin.json`
/// before Claude Code's, and a marketplace from
/// `.agents/plugins/marketplace.json` before Claude Code's, so that each
/// agent finds its own in the one plugin directory, which carries one
/// version for both. Codex refuses a whole hooks file that has a field it
/// does not know at its top. It trusts the hooks of an installed plugin by
/// a digest of every file of the plugin, which a symbolic link anywhere in
/// it fails, and then runs none of them.
///
/// Each check takes what it judges as plain values and returns what is
/// wrong, each as one sentence; nothing when all is right.
library;

import 'dart:convert';

import 'plugin_checks.dart';

/// Codex's manifest of the plugin, relative to [pluginDirectory].
const codexManifestFile = '.codex-plugin/plugin.json';

/// The hooks file of the plugin for Codex, relative to [pluginDirectory].
const codexHooksFile = 'hooks/codex.json';

/// Codex's marketplace file, relative to the repository root.
const codexMarketplaceFile = '.agents/plugins/marketplace.json';

/// What Codex shows the person while the hook at turn end runs, which
/// takes as long as the gate.
const codexTurnEndStatus = 'assay: judging the change';

/// The hooks the plugin has for Codex, by the event of Codex: the matcher
/// of the tools it is run after, where it has one, which Codex compares
/// whole with the name of the tool; the event its launcher hands the
/// plugin's program; and what Codex shows the person while it runs, where
/// it shows anything.
const Map<String, ({String? matcher, String event, String? status})>
codexHookEvents = {
  'SessionStart': (matcher: null, event: 'session-start', status: null),
  'PostToolUse': (matcher: 'apply_patch', event: 'after-edit', status: null),
  'Stop': (matcher: null, event: 'turn-end', status: codexTurnEndStatus),
};

/// The command of the hook for the program's [event] on macOS and Linux:
/// Codex writes the plugin's root in place of `${PLUGIN_ROOT}` and runs the
/// text with the person's shell, which runs the POSIX launcher.
String codexHookCommand(String event) =>
    r'exec sh "${PLUGIN_ROOT}/scripts/run.sh" codex '
    '$event';

/// The command of the hook for the program's [event] on Windows, which
/// Codex runs in place of [codexHookCommand] with cmd.exe, after it wrote
/// the plugin's root in place of `${PLUGIN_ROOT}`: Windows PowerShell runs
/// the PowerShell launcher, and ends with its exit code.
String codexHookCommandWindows(String event) =>
    'powershell -NoProfile -ExecutionPolicy Bypass -File '
    r'"${PLUGIN_ROOT}\scripts\run.ps1" codex '
    '$event';

/// The fields Codex reads at the top of a hooks file: any other makes it
/// refuse the whole file.
const _hooksFileFields = {'description', 'hooks'};

/// What is wrong with Codex's manifest, its hooks file and its marketplace
/// file, each as its JSON content, null where it is missing or no JSON,
/// where [version] is the version of Claude Code's manifest: the names
/// agree, the manifest is at [version] and names the hooks file, the
/// marketplace lists the plugin from its directory, and each hook of
/// [codexHookEvents] is there once, with the commands [codexHookCommand]
/// and [codexHookCommandWindows] give, and with nothing Codex refuses.
List<String> codexManifestProblems({
  required Object? manifest,
  required Object? hooks,
  required Object? marketplace,
  required Object? version,
}) => [
  if (manifest is! Map<String, Object?>)
    '$pluginDirectory/$codexManifestFile is missing or no JSON object.'
  else
    ..._manifestProblems(manifest, version),
  if (marketplace is! Map<String, Object?>)
    '$codexMarketplaceFile is missing or no JSON object.'
  else
    ..._marketplaceProblems(marketplace),
  if (hooks is! Map<String, Object?>)
    '$pluginDirectory/$codexHooksFile is missing or no JSON object.'
  else
    ..._hooksProblems(hooks),
];

List<String> _manifestProblems(
  Map<String, Object?> manifest,
  Object? version,
) => [
  if (manifest['name'] != pluginName)
    "Codex's manifest names the plugin `${manifest['name']}`, and not "
        '`$pluginName`.',
  if (manifest['version'] != version)
    "Codex's manifest is at `${manifest['version']}`, and Claude Code's "
        'at $version: the plugin carries one version for both agents.',
  if (manifest['hooks'] != './$codexHooksFile')
    "Codex's manifest names the hooks `${manifest['hooks']}`, and not "
        '`./$codexHooksFile`.',
];

List<String> _marketplaceProblems(Map<String, Object?> marketplace) {
  final entries = [
    if (marketplace['plugins'] case final List<Object?> plugins)
      for (final entry in plugins.whereType<Map<String, Object?>>())
        if (entry['name'] == pluginName) entry,
  ];
  return [
    if (marketplace['name'] != marketplaceName)
      "Codex's marketplace is named `${marketplace['name']}`, and not "
          '`$marketplaceName`.',
    if (entries.length != 1)
      "Codex's marketplace lists the plugin $pluginName ${entries.length} "
          'times, and not once.',
    for (final entry in entries) ..._entryProblems(entry),
  ];
}

List<String> _entryProblems(Map<String, Object?> entry) => [
  if (!_isTheLocalSource(entry['source']))
    "Codex's marketplace takes the plugin from "
        '`${jsonEncode(entry['source'])}`, and not from the local path '
        '`./$pluginDirectory`.',
  if (entry case {'policy': {'installation': 'NOT_AVAILABLE'}})
    "Codex's marketplace lists the plugin as not available, so that Codex "
        'refuses to install it.',
];

/// Whether [source] is the plugin's directory as Codex reads a local
/// source: the path alone, or an object of the kind `local` with the path.
bool _isTheLocalSource(Object? source) => switch (source) {
  './$pluginDirectory' => true,
  {'source': 'local', 'path': './$pluginDirectory'} => true,
  _ => false,
};

List<String> _hooksProblems(Map<String, Object?> hooks) {
  final events = switch (hooks['hooks']) {
    final Map<String, Object?> events => events,
    _ => const <String, Object?>{},
  };
  return [
    for (final field in hooks.keys)
      if (!_hooksFileFields.contains(field))
        "Codex's hooks file has the field `$field`, for which Codex "
            'refuses the whole file.',
    for (final event in events.keys)
      if (!codexHookEvents.containsKey(event))
        "Codex's hooks file has a hook of `$event`, which the plugin does "
            'not answer.',
    ..._missingHookProblems(events),
  ];
}

/// What is wrong where [events], the hooks of the hooks file by their
/// event, lack one of [codexHookEvents] as it should be.
List<String> _missingHookProblems(Map<String, Object?> events) => [
  for (final MapEntry(key: event, value: hook) in codexHookEvents.entries)
    if (!_isTheHook(events[event], hook.matcher, _handlerOf(hook)))
      "Codex's hooks file does not hold the one hook of $event"
          '${hook.matcher == null ? '' : ' after ${hook.matcher}'}, with '
          'the command `${codexHookCommand(hook.event)}`, on Windows '
          '`${codexHookCommandWindows(hook.event)}`, '
          '${hook.status == null ? '' : 'the status `${hook.status}`, '}'
          'and nothing else.',
];

/// The command hook of [hook] as the hooks file holds it, field by field.
Map<String, String> _handlerOf(
  ({String? matcher, String event, String? status}) hook,
) => {
  'type': 'command',
  'command': codexHookCommand(hook.event),
  'commandWindows': codexHookCommandWindows(hook.event),
  'statusMessage': ?hook.status,
};

/// Whether [groups], the hooks of one event, are one group with [matcher]
/// where it is not null, of one hook that is [handler] and nothing else.
bool _isTheHook(Object? groups, String? matcher, Map<String, String> handler) {
  if (groups case [final Map<String, Object?> group]) {
    if (group['matcher'] != matcher) return false;
    if (group['hooks'] case [final Map<String, Object?> hook]) {
      return hook.length == handler.length &&
          handler.entries.every((field) => hook[field.key] == field.value);
    }
  }
  return false;
}

/// What is wrong where [links], files of the plugin by their paths in the
/// repository, are symbolic links: each is one.
List<String> pluginLinkProblems(Iterable<String> links) => [
  for (final link in links)
    '$link is a symbolic link, and Codex runs no hook of a plugin that '
        'holds one: it trusts the hooks of an installed plugin by a digest '
        'of all its files, which refuses a link.',
];
