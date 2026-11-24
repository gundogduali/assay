/// Raises the version of the agent plugin and records the digest of its
/// files at the new version:
///
///     dart tool/plugin_version.dart --bump 0.1.0-dev.2
///
/// Claude Code keeps an installed plugin by its version and refreshes it
/// only when the version changes, so every change of a file under
/// `plugins/assay-agent/` raises it; the release checks fail where the
/// files' digest differs from the one recorded. This script writes the new
/// version where the plugin carries it, in its manifest, in the pubspec of
/// its program and in the program itself, and then the version and the
/// digest of the plugin's files into `plugins/assay-agent/.version-digest`.
/// Run it last, once everything else of the change is in place.
///
/// It refuses a version that is not a semantic version and the version the
/// plugin is at already.
library;

import 'dart:io';

import 'release/plugin_checks.dart';
import 'release/release_checks.dart';
import 'release/repository.dart';

/// The exit code of a call the script does not know, or of a version it
/// refuses.
const _wrongUsage = 64;

void main(List<String> arguments) {
  final root = File.fromUri(Platform.script).parent.parent.path;
  final current = _currentVersion(root);
  final refusal = switch (arguments) {
    ['--bump', final version] when !versionPattern.hasMatch(version) =>
      '`$version` is not a semantic version, such as 0.1.0-dev.2.',
    ['--bump', final version] when version == current =>
      'The plugin is at $version already: raise it.',
    ['--bump', _] => null,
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
  _replace(root, '$pluginDirectory/$manifestFile', [
    (
      RegExp(r'^  "version": "[^"]*",$', multiLine: true),
      '  "version": "$version",',
    ),
  ]);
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
