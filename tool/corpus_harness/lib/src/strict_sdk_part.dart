import 'dart:io';
import 'dart:isolate';

import 'package:assay/assay.dart';
import 'package:meta/meta.dart';

/// What the strict preset says to the standard analysis: the SDK lints it
/// switches on or off, the severities it gives and the strict language
/// modes.
///
/// The standard analysis command judges every corpus sample under it, and
/// the SDK lints it raises to a warning, the blocking SDK lints, are
/// measured beside assay's rules. Its plugin entry is no part of it: the
/// command runs without assay's plugin, whose rules assay's own engine
/// measures.
@immutable
final class StrictSdkPart {
  const StrictSdkPart._({required this.blockingLints, required this.options});

  /// The SDK part of the preset whose content is [text], read as the options
  /// file at [address].
  factory StrictSdkPart.of(String text, {required Uri address}) {
    final configuration = readConfiguration(
      optionsFile: address,
      text: text,
      readIncluded: (_) => null,
      rules: ruleRegistry,
    );
    final lints = {
      for (final MapEntry(:key, :value) in configuration.sdkLints.entries)
        key: value.value,
    };
    final severities = {
      for (final MapEntry(:key, :value) in configuration.analyzerErrors.entries)
        key: value.value,
    };
    return StrictSdkPart._(
      blockingLints: List.unmodifiable([
        for (final MapEntry(key: code, value: severity) in severities.entries)
          if (severity == _blocking && (lints[code] ?? false)) code,
      ]),
      options: _optionsText(
        modes: {
          for (final MapEntry(:key, :value)
              in configuration.languageModes.entries)
            key: value.value,
        },
        severities: severities,
        lints: lints,
      ),
    );
  }

  /// The SDK part of the strict preset that the package `assay_lints` of
  /// the workspace holds: the preset as a project adopts it.
  ///
  /// Throws a [StateError] when the harness runs without that package.
  factory StrictSdkPart.ofTheWorkspace() {
    final address = Preset.strict.address;
    final file = Isolate.resolvePackageUriSync(address);
    if (file == null) {
      throw StateError(
        'The harness runs without the package ${Preset.package}, which '
        'holds the strict preset.',
      );
    }
    return StrictSdkPart.of(
      File.fromUri(file).readAsStringSync(),
      address: address,
    );
  }

  /// The severity under which an SDK lint is blocking.
  static const _blocking = 'warning';

  /// The blocking SDK lints: those the preset switches on and raises to a
  /// warning, in the order it gives their severities.
  final List<String> blockingLints;

  /// The text of an options file that holds the SDK part of the preset and
  /// nothing else: no plugin, no include and no excluded path.
  final String options;
}

/// The options file of [modes], [severities] and [lints], each by its key.
String _optionsText({
  required Map<String, bool> modes,
  required Map<String, String> severities,
  required Map<String, bool> lints,
}) => [
  "# The SDK part of assay's strict preset, as the corpus harness judges a",
  '# corpus sample under it with the standard analysis command.',
  'analyzer:',
  '  language:',
  for (final MapEntry(:key, :value) in modes.entries) '    $key: $value',
  '  errors:',
  for (final MapEntry(:key, :value) in severities.entries) '    $key: $value',
  'linter:',
  '  rules:',
  for (final MapEntry(:key, :value) in lints.entries) '    $key: $value',
  '',
].join('\n');
