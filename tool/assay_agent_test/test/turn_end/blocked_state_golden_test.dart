/// The state of a block that the agent plugin makes from the JSON result of
/// the gate is the state the gate of `assay_cli` made for the same run.
///
/// Each state under `test/goldens/blocked_states/` is two files: the result
/// of `assay gate --scope changed --reporter json:<file>` without the
/// message it carried (`.result.json`), and the digest of the state the
/// turn-end hook of the same gate stored in its per-session store when it
/// blocked in that state (`.digest.txt`). They were written by the gate of
/// `assay_cli` before the turn end moved into the plugin, each in a
/// throwaway repository of its own, but `new_coverage_ignore`: its result
/// was written by the gate of `assay_cli` later, in the same way, and its
/// digest by the plugin, in the form of the others, for a state whose
/// change holds a new coverage-ignore comment, which blocks where the gate
/// passes.
///
/// Two results there have no digest, as they hold no state to compare:
/// `no_change`, which names no change, and `unread_file`, which names a
/// changed file whose content is not known. They were made by hand from
/// `blocking_violations`, with its change set to `null` and the digest of
/// its first changed file set to `null`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/files.dart';
import '../support/json_values.dart';

const _states = [
  'blocking_violations',
  'compile_error_and_deleted',
  'configuration_error',
  'unjustified_suppression',
  'new_coverage_ignore',
];

String _golden(String name) => File(
  pathIn(Directory.current.path, 'test/goldens/blocked_states/$name'),
).readAsStringSync();

void main() {
  group('the state of a block made from the JSON result of the gate', () {
    for (final state in _states) {
      test('has the digest the gate stored for the state $state', () {
        final result = GateResult.parse(_golden('$state.result.json'));

        expect(
          BlockedState.blocking(result)?.digest,
          _golden('$state.digest.txt').trim(),
        );
      });
    }

    test('differs where a changed file holds something else', () {
      final text = _golden('blocking_violations.result.json');
      final before = BlockedState.blocking(GateResult.parse(text));
      final edited = text.replaceFirst(
        RegExp('"sha256": "[0-9a-f]{64}"'),
        '"sha256": "${'f' * 64}"',
      );

      expect(
        BlockedState.blocking(GateResult.parse(edited))?.digest,
        isNot(before?.digest),
      );
    });

    test('is none where the result names no change, or a changed file '
        'whose content is not known', () {
      for (final state in ['no_change', 'unread_file']) {
        final result = GateResult.parse(_golden('$state.result.json'));

        expect(BlockedState.blocking(result), isNull, reason: state);
      }
    });

    test('is none where the content of a changed file is not known', () {
      final text = _golden('blocking_violations.result.json');
      final unknown = text.replaceFirst(
        RegExp('"sha256": "[0-9a-f]{64}"'),
        '"sha256": null',
      );

      expect(BlockedState.blocking(GateResult.parse(unknown)), isNull);
    });

    test('is the same where the result holds a whole-project result as '
        'well, of a project-file or a cross-file check, whatever its '
        'tier', () {
      final text = _golden('blocking_violations.result.json');
      final decoded = jsonObject(jsonDecode(text));
      final first = jsonObject(
        jsonList(decoded['violations'] ?? const <Object?>[]).first,
      );
      final withWholeProject = {
        ...decoded,
        'violations': [
          ...jsonList(decoded['violations'] ?? const <Object?>[]),
          for (final (source, file) in [
            ('project_file', 'android/app/src/main/AndroidManifest.xml'),
            ('cross_file', 'lib/elsewhere.dart'),
          ])
            {
              ...first,
              'rule': 'debuggable_app',
              'source': source,
              'tier': 'blocking',
              'file': file,
              'fingerprint': '${'a' * 63}${source.length}',
            },
        ],
      };

      expect(
        BlockedState.blocking(GateResult.of(withWholeProject))?.digest,
        BlockedState.blocking(GateResult.parse(text))?.digest,
      );
    });
  });
}
