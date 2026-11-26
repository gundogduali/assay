/// The release checks on the agent plugin, `plugins/assay-agent`: its
/// manifest for Claude Code, its hooks file for Claude Code and Claude
/// Code's marketplace file at the repository root agree; the package of its
/// program has no dependencies and is never published; and its version
/// changes whenever anything of the plugin does. What it holds for Codex is
/// checked in `codex_plugin_checks.dart`.
///
/// Claude Code and Codex keep an installed plugin by its version and
/// refresh it only when the version changes, so a plugin whose files
/// changed under an unchanged version reaches nobody who has it installed. The plugin holds
/// the version it is at and the digest of its files at that version in
/// [versionDigestFile]; the check computes the digest anew and fails where
/// the two differ. `dart tool/plugin_version.dart --bump <version>` raises
/// the version and records the new digest.
///
/// Each check takes what it judges as plain values and returns what is
/// wrong, each as one sentence; nothing when all is right.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package_checks.dart';

/// The directory of the agent plugin in the repository.
const pluginDirectory = 'plugins/assay-agent';

/// The plugin's name, in its manifest and in the marketplace file.
const pluginName = 'assay-agent';

/// The name of the marketplace that lists the plugin.
const marketplaceName = 'assay';

/// The manifest of the plugin, relative to [pluginDirectory].
const manifestFile = '.claude-plugin/plugin.json';

/// The hooks file of the plugin, relative to [pluginDirectory].
const hooksFile = 'hooks/claude-code.json';

/// The marketplace file, relative to the repository root.
const marketplaceFile = '.claude-plugin/marketplace.json';

/// The package of the plugin's program, relative to [pluginDirectory].
const programPackage = 'dart';

/// The entry point of the plugin's program, relative to [pluginDirectory],
/// which holds the version the program prints.
const programEntry = 'dart/bin/assay_agent.dart';

/// The file that records the plugin's version and the digest of its files
/// at that version, relative to [pluginDirectory]. It is the one file of
/// the plugin that the digest leaves out.
const versionDigestFile = '.version-digest';

/// The setting of the plugin that names the command that runs assay.
const assayCommandSetting = 'assay_command';

/// The hooks the plugin has, by the event of Claude Code: the matcher of
/// the tools it is run after, where it has one, and the event its launcher
/// hands the plugin's program.
const Map<String, ({String? matcher, String event})> hookEvents = {
  'SessionStart': (matcher: null, event: 'session-start'),
  'PostToolUse': (matcher: 'Edit|Write', event: 'after-edit'),
  'Stop': (matcher: null, event: 'turn-end'),
};

/// The command of the hook for the program's [event]: read by sh and by
/// Git Bash, which run the POSIX launcher and never reach what follows it,
/// and by PowerShell, where the first command is not found and the
/// PowerShell launcher runs.
String hookCommand(String event) =>
    r'exec sh "${CLAUDE_PLUGIN_ROOT}/scripts/run.sh" claude-code '
    '$event; '
    'powershell -NoProfile -ExecutionPolicy Bypass -File '
    r'"${CLAUDE_PLUGIN_ROOT}/scripts/run.ps1" claude-code '
    '$event; '
    r'exit $LASTEXITCODE';

/// A version as the plugin carries it: a semantic version, such as
/// `0.1.0-dev.3`.
final versionPattern = RegExp(
  r'^\d+\.\d+\.\d+(?:-[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$',
);

/// The version the plugin's program prints, as its entry point declares it.
final _programVersion = RegExp(
  r"^const String agentVersion = '([^']*)';$",
  multiLine: true,
);

/// The JSON content of [text], or null where it is no JSON or missing.
Object? jsonOrNull(String? text) {
  if (text == null) return null;
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}

/// What is wrong with the manifest, the hooks file and the marketplace
/// file, each as its JSON content, null where it is missing or no JSON:
/// the names agree, the manifest names the hooks file and the setting
/// [assayCommandSetting], the marketplace lists the plugin from its
/// directory, and each hook of [hookEvents] is there once, with the command
/// [hookCommand] gives.
List<String> pluginManifestProblems({
  required Object? manifest,
  required Object? hooks,
  required Object? marketplace,
}) => [
  if (manifest is! Map<String, Object?>)
    '$pluginDirectory/$manifestFile is missing or no JSON object.'
  else
    ..._manifestProblems(manifest),
  if (marketplace is! Map<String, Object?>)
    '$marketplaceFile is missing or no JSON object.'
  else
    ..._marketplaceProblems(marketplace, manifest),
  if (hooks is! Map<String, Object?>)
    '$pluginDirectory/$hooksFile is missing or no JSON object.'
  else
    ..._hooksProblems(hooks),
];

List<String> _manifestProblems(Map<String, Object?> manifest) => [
  if (manifest['name'] != pluginName)
    'The manifest names the plugin `${manifest['name']}`, and not '
        '`$pluginName`.',
  if (manifest['version'] case final version
      when version is! String || !versionPattern.hasMatch(version))
    'The manifest has no version of the form 0.1.0-dev.1: `$version`.',
  if (manifest['hooks'] != './$hooksFile')
    'The manifest names the hooks `${manifest['hooks']}`, and not '
        '`./$hooksFile`.',
  if (!_hasTheSetting(manifest))
    'The manifest has no setting `$assayCommandSetting` of type string.',
];

bool _hasTheSetting(Map<String, Object?> manifest) => switch (manifest) {
  {'userConfig': {assayCommandSetting: {'type': 'string'}}} => true,
  _ => false,
};

List<String> _marketplaceProblems(
  Map<String, Object?> marketplace,
  Object? manifest,
) {
  final entries = [
    if (marketplace['plugins'] case final List<Object?> plugins)
      for (final entry in plugins.whereType<Map<String, Object?>>())
        if (entry['name'] == pluginName) entry,
  ];
  final version = manifest is Map<String, Object?> ? manifest['version'] : null;
  return [
    if (marketplace['name'] != marketplaceName)
      'The marketplace is named `${marketplace['name']}`, and not '
          '`$marketplaceName`.',
    if (entries.length != 1)
      'The marketplace lists the plugin $pluginName ${entries.length} '
          'times, and not once.',
    for (final entry in entries) ..._entryProblems(entry, version),
  ];
}

List<String> _entryProblems(Map<String, Object?> entry, Object? version) => [
  if (entry['source'] != './$pluginDirectory')
    'The marketplace takes the plugin from `${entry['source']}`, and '
        'not from `./$pluginDirectory`.',
  if (entry.containsKey('version') && entry['version'] != version)
    'The marketplace lists the plugin at `${entry['version']}`, and its '
        'manifest is at $version.',
];

List<String> _hooksProblems(Map<String, Object?> hooks) {
  final events = switch (hooks['hooks']) {
    final Map<String, Object?> events => events,
    _ => const <String, Object?>{},
  };
  return [
    for (final event in events.keys)
      if (!hookEvents.containsKey(event))
        'The hooks file has a hook of `$event`, which the plugin does not '
            'answer.',
    for (final MapEntry(key: event, value: hook) in hookEvents.entries)
      if (!_isTheHook(events[event], hook.matcher, hookCommand(hook.event)))
        'The hooks file does not hold the one hook of $event'
            '${hook.matcher == null ? '' : ' after ${hook.matcher}'} with '
            'the command `${hookCommand(hook.event)}`.',
  ];
}

/// Whether [groups], the hooks of one event, are one group of one command
/// hook, with [matcher] where it is not null, that runs [command].
bool _isTheHook(Object? groups, String? matcher, String command) {
  if (groups case [final Map<String, Object?> group]) {
    if (group['matcher'] != matcher) return false;
    if (group['hooks'] case [final Map<String, Object?> hook]) {
      return hook['type'] == 'command' && hook['command'] == command;
    }
  }
  return false;
}

/// What is wrong with the package of the plugin's program, whose pubspec
/// is [pubspec] and whose entry point is the text [entry], for the plugin
/// at [version] in a workspace of [workspaceMembers]: it has no dependency
/// of any kind, is never published, is in no workspace, and it and its
/// program carry the plugin's version.
List<String> pluginPackageProblems({
  required Map<Object?, Object?> pubspec,
  required String? entry,
  required Object? version,
  required List<String> workspaceMembers,
}) {
  final printed = _programVersion.firstMatch(entry ?? '')?.group(1);
  const package = '$pluginDirectory/$programPackage';
  return [
    for (final section in dependencySections)
      if (pubspec.containsKey(section))
        'The package of the plugin has the section `$section`.',
    if (pubspec['publish_to'] != 'none')
      'The package of the plugin does not carry `publish_to: none`.',
    if (pubspec.containsKey('resolution') || workspaceMembers.contains(package))
      'The package of the plugin is in the pub workspace.',
    if (pubspec['version'] != version)
      'The package of the plugin is at `${pubspec['version']}`, and its '
          'manifest at $version.',
    if (printed != version)
      'The program of the plugin prints the version `${printed ?? 'none'}`, and its '
          'manifest is at $version.',
  ];
}

/// The digest of the plugin's [files], each by its path relative to
/// [pluginDirectory] with forward slashes, with its content: SHA-256 over
/// each path and its content, in the order of the paths, each with its
/// length before it, so that no two sets of files run together.
String pluginDigest(Map<String, List<int>> files) {
  final entries = files.entries.toList()
    ..sort((one, other) => one.key.compareTo(other.key));
  final bytes = <int>[
    for (final MapEntry(key: path, value: content) in entries) ...[
      ...utf8.encode('${utf8.encode(path).length}:$path\n'),
      ...utf8.encode('${content.length}:'),
      ...content,
      ...utf8.encode('\n'),
    ],
  ];
  return sha256.convert(bytes).toString();
}

/// The text of [versionDigestFile] that records [version] and [digest].
String versionDigestText(String version, String digest) => '$version $digest\n';

/// The version and the digest [text] records, or null where it records
/// none.
({String version, String digest})? recordedVersion(String? text) {
  final match = RegExp(r'^(\S+) ([0-9a-f]{64})\n?$').firstMatch(text ?? '');
  return switch ((match?.group(1), match?.group(2))) {
    (final String version, final String digest) => (
      version: version,
      digest: digest,
    ),
    _ => null,
  };
}

/// What is wrong with the version of the plugin, at [version] by its
/// manifest, whose files have the digest [digest] now, where [recorded] is
/// the text of [versionDigestFile]: it records that version and that
/// digest.
List<String> pluginVersionProblems({
  required Object? version,
  required String digest,
  required String? recorded,
}) {
  const bump = 'dart tool/plugin_version.dart --bump <version>';
  final record = recordedVersion(recorded);
  if (record == null) {
    return [
      '$pluginDirectory/$versionDigestFile records no version and digest: '
          'run `$bump`.',
    ];
  }
  return [
    if (record.version != version)
      '$pluginDirectory/$versionDigestFile records the version '
          '${record.version}, and the manifest is at $version: run `$bump`.',
    if (record.version == version && record.digest != digest)
      'The files of the plugin changed since version $version was '
          'recorded, and an agent refreshes an installed plugin only when '
          'its version changes: raise the version and record the new digest '
          'with `$bump`.',
  ];
}

/// The launchers of the plugin, relative to [pluginDirectory]: what every
/// hook runs, read by sh, by Git Bash or by Windows PowerShell 5.1. Their
/// line endings matter, so the digest covers them as they are.
const launcherFiles = {'scripts/run.sh', 'scripts/run.ps1'};

/// Whether [path], a file of the repository whose text starts with
/// [firstLine], is a shell script: by its extension, or by a first line
/// that names a shell to run it.
bool isShellScript(String path, String firstLine) =>
    path.endsWith('.sh') ||
    RegExp(r'^#!.*\b(?:sh|bash|dash|zsh|ksh)\b').hasMatch(firstLine);

/// What is wrong with [scripts], the shell scripts of the repository and
/// the launchers of the plugin, each by its path with its bytes, where
/// [lineEndings] gives the line ending that git's attributes keep each at:
/// none holds a carriage return, which a shell reads as part of a command,
/// so that the script fails at its first line; git keeps each with line
/// feeds, also in a checkout on Windows; and the PowerShell launcher holds
/// ASCII only, as Windows PowerShell 5.1 reads a script without a byte
/// order mark in the code page of the system.
List<String> scriptProblems(
  Map<String, List<int>> scripts, {
  required Map<String, String?> lineEndings,
}) => [
  for (final MapEntry(key: path, value: bytes) in scripts.entries) ...[
    if (bytes.contains(_carriageReturn))
      '$path holds a carriage return, and a shell takes it as part of a '
          'command: write it with line feeds.',
    if (lineEndings[path] != 'lf')
      '`.gitattributes` does not keep $path with line feeds (eol=lf), so a '
          'checkout on Windows writes it with CRLF.',
    if (path.endsWith('.ps1') && bytes.any((byte) => byte > _lastAscii))
      '$path holds a character that is not ASCII, which Windows PowerShell '
          '5.1 reads in the code page of the system.',
  ],
];

const _carriageReturn = 0x0d;

const _lastAscii = 0x7f;
