import 'dart:io';
import 'dart:isolate';

import 'package:assay/assay.dart';
import 'package:corpus_harness/corpus_harness.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The configuration that the options file [text] at [address] gives.
Configuration _read(String text, Uri address) => readConfiguration(
  optionsFile: address,
  text: text,
  readIncluded: (_) => null,
  rules: ruleRegistry,
);

/// Each entry of [map] as `<key>: <value in effect>`, in its order.
List<String> _valuesOf<T extends Object>(Map<String, ConfiguredValue<T>> map) =>
    [for (final MapEntry(:key, :value) in map.entries) '$key: ${value.value}'];

void main() {
  final part = StrictSdkPart.ofTheWorkspace();

  test('the blocking SDK lints are those that the strict preset switches on '
      'and raises to a warning', () {
    expect(part.blockingLints, [
      'empty_catches',
      'unawaited_futures',
      'discarded_futures',
      'avoid_dynamic_calls',
      'use_build_context_synchronously',
      'cancel_subscriptions',
    ]);
  });

  test('a sample is judged under the SDK lints, the severities and the '
      'language modes of the strict preset, and under nothing else of it: '
      'no plugin, no include and no excluded path', () {
    final address = Preset.strict.address;
    final presetFile = Isolate.resolvePackageUriSync(address);
    final preset = _read(
      File.fromUri(presetFile ?? address).readAsStringSync(),
      address,
    );
    final judgedUnder = _read(part.options, Uri.file('/options.yaml'));

    expect(loadYaml(part.options), {
      'analyzer': {'language': anything, 'errors': anything},
      'linter': {'rules': anything},
    });
    expect(_valuesOf(judgedUnder.sdkLints), _valuesOf(preset.sdkLints));
    expect(
      _valuesOf(judgedUnder.analyzerErrors),
      _valuesOf(preset.analyzerErrors),
    );
    expect(
      _valuesOf(judgedUnder.languageModes),
      _valuesOf(preset.languageModes),
    );
    expect(preset.sdkLints.values.where((on) => on.value), hasLength(199));
  });
}
