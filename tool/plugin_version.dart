/// Raises the version of the agent plugin and records the digest of its
/// files at the new version:
///
///     dart tool/plugin_version.dart --bump 0.1.0-dev.2
///
/// Claude Code and Codex keep an installed plugin by its version and
/// refresh it only when the version changes, so every change of a file
/// under `plugins/assay-agent/` raises it; the release checks fail where
/// the files' digest differs from the one recorded. This script writes the
/// new version where the plugin carries it, in its manifest for Claude Code
/// and in its manifest for Codex, in the pubspec of its program and in the
/// program itself, and then the version and the digest of the plugin's
/// files into `plugins/assay-agent/.version-digest`.
/// Run it last, once everything else of the change is in place.
///
/// It refuses a version that is not a semantic version, and one that is not
/// greater than the version the plugin is at: a version that was released
/// once is never released again with other files.
library;

import 'dart:io';

import 'release/codex_plugin_checks.dart';
import 'release/plugin_checks.dart';
import 'release/plugin_versions.dart';
import 'release/release_checks.dart';
import 'release/repository.dart';

/// The exit code of a call the script does not know, or of a version it
/// refuses.
const _wrongUsage = 64;

void main(List<String> arguments) {
  final root = File.fromUri(Platform.script).parent.parent.path;
  final current = _currentVersion(root);
  final refusal = switch (arguments) {
    ['--bump', final version] => bumpRefusal(version, current: current),
    _ =>
      'Usage: dart tool/plugin_version.dart --bump <version>\n'
          'The plugin is at $current.',
  };
  if (refusal != null) {
    stderr.writeln(refusal);
    exitCode = _wrongUsage;
    return;
  }
  final version = arguments.last;
  for (final manifest in [manifestFile, codexManifestFile]) {
    _replace(root, '$pluginDirectory/$manifest', [
      (
        RegExp(r'^  "version": "[^"]*",$', multiLine: true),
        '  "version": "$version",',
      ),
    ]);
  }
  _replace(root, '$pluginDirectory/$programPackage/pubspec.yaml', [
    (RegExp(r'^version: .*$', multiLine: true), 'version: $version'),
  ]);
  _replace(root, '$pluginDirectory/$programEntry', [
    (
      RegExp(r"^const String agentVersion = '[^']*';$", multiLine: true),
      "const String agentVersion = '$version';",
    ),
  ]);
  final digest = pluginDigest(Repository(root).pluginFiles);
  File(
    fileAt(root, '$pluginDirectory/$versionDigestFile'),
  ).writeAsStringSync(versionDigestText(version, digest));
  stdout.writeln('The agent plugin is at $version, digest $digest.');
}

Object? _currentVersion(String root) =>
    switch (jsonOrNull(_read(root, '$pluginDirectory/$manifestFile'))) {
      {'version': final Object? version} => version,
      _ => null,
    };

String? _read(String root, String file) {
  final handle = File(fileAt(root, file));
  return handle.existsSync() ? handle.readAsStringSync() : null;
}

/// Replaces in [file] the one match of each pattern with its replacement;
/// throws a [StateError] where a pattern does not match exactly once.
void _replace(String root, String file, List<(RegExp, String)> replacements) {
  final handle = File(fileAt(root, file));
  var text = handle.readAsStringSync();
  for (final (pattern, replacement) in replacements) {
    final count = pattern.allMatches(text).length;
    if (count != 1) {
      throw StateError('$file holds `${pattern.pattern}` $count times.');
    }
    text = text.replaceFirst(pattern, replacement);
  }
  handle.writeAsStringSync(text);
}
