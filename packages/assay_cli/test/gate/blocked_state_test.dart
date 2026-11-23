/// The state the agent of a session was last blocked in: the one digest of
/// the change under judgement and of what made the gate fail, and how the
/// per-session store keeps it.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/violations.dart';

/// A gate result at turn end that fails on [violations] in `lib/a.dart`:
/// on one blocking violation unless given.
AssayResult _failing({
  List<ResultViolation>? violations,
  List<ResultConfigurationError> configurationErrors = const [],
  GateBaseline? baseline,
}) => decideGate(
  InputParts(
    files: [judged('lib/a.dart')],
    changedFiles: const ['lib/a.dart'],
    violations: violations ?? [violationIn('lib/a.dart')],
    configurationErrors: configurationErrors,
    baseline: baseline,
  ).input,
).result;

/// The state of a block with [result], in a change of [changedFiles], each
/// with the digest of what it holds, that deleted [deletedFiles].
BlockedState _state({
  AssayResult? result,
  Map<String, String> changedFiles = const {'lib/a.dart': 'digest of a'},
  List<String> deletedFiles = const [],
}) => BlockedState.failing(
  result ?? _failing(),
  changedFiles: changedFiles,
  deletedFiles: deletedFiles,
);

/// A project root in a temporary directory, deleted when the test is over.
String _temporaryRoot() {
  final root = Directory.systemTemp.createTempSync('assay_blocked_state_');
  addTearDown(() => root.deleteSync(recursive: true));
  return root.resolveSymbolicLinksSync();
}

void main() {
  group('the state an agent is blocked in', () {
    test('is one digest, and the same one for the same failing result and '
        'the same change, in whatever order the files are given', () {
      final state = _state(
        changedFiles: {'lib/a.dart': 'digest of a', 'lib/b.dart': 'of b'},
        deletedFiles: ['lib/y.dart', 'lib/x.dart'],
      );
      final again = _state(
        changedFiles: {'lib/b.dart': 'of b', 'lib/a.dart': 'digest of a'},
        deletedFiles: ['lib/x.dart', 'lib/y.dart'],
      );

      expect(state.digest, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(again, state);
      expect(again.digest, state.digest);
      expect(again.hashCode, state.hashCode);
    });

    test('is another one when a changed file holds something else', () {
      expect(
        _state(changedFiles: {'lib/a.dart': 'another digest of a'}),
        isNot(_state()),
      );
    });

    test('is another one when the change holds a file more, a file less '
        'or a file under another path', () {
      const two = {'lib/a.dart': 'digest of a', 'lib/b.dart': 'of b'};

      expect(_state(changedFiles: two), isNot(_state()));
      expect(_state(changedFiles: const {}), isNot(_state()));
      expect(
        _state(changedFiles: {'lib/c.dart': 'digest of a'}),
        isNot(_state()),
      );
    });

    test('is another one when the change deleted another file', () {
      expect(_state(deletedFiles: ['lib/gone.dart']), isNot(_state()));
      expect(
        _state(deletedFiles: ['lib/gone.dart']),
        isNot(_state(deletedFiles: ['lib/other.dart'])),
      );
    });

    test('does not take one path for two, nor a deleted file for a '
        'changed one, whatever a path holds', () {
      expect(
        _state(changedFiles: {'lib/a.dart': 'x', 'lib/b.dart': 'y'}),
        isNot(_state(changedFiles: {'lib/a.dart': 'x","lib/b.dart":"y'})),
      );
      expect(
        _state(changedFiles: {'lib/a.dart': 'x', 'lib/b.dart': 'y'}),
        isNot(_state(changedFiles: {'lib/a.dart\nx\nlib/b.dart': 'y'})),
      );
      expect(
        _state(changedFiles: {'lib/a.dart': ''}),
        isNot(_state(changedFiles: const {}, deletedFiles: ['lib/a.dart'])),
      );
    });

    test('is another one when another blocking violation fails the gate: '
        'one more, or one with another fingerprint', () {
      final one = _failing();
      final moved = _failing(violations: [violationIn('lib/a.dart', line: 13)]);
      final two = _failing(
        violations: [
          violationIn('lib/a.dart'),
          violationIn('lib/a.dart', line: 30),
        ],
      );

      expect(_state(result: moved), isNot(_state(result: one)));
      expect(_state(result: two), isNot(_state(result: one)));
    });

    test('is another one when the gate fails in another way: on a file '
        'that does not compile, with each of its compile errors', () {
      AssayResult notCompiling(String message) => decideGate(
        InputParts(
          files: [notJudged('lib/a.dart')],
          changedFiles: const ['lib/a.dart'],
          compileErrors: [compileErrorIn('lib/a.dart', message: message)],
        ).input,
      ).result;

      expect(_state(result: notCompiling('Undefined name.')), isNot(_state()));
      expect(
        _state(result: notCompiling('Undefined name.')),
        isNot(_state(result: notCompiling('Another error.'))),
      );
    });

    test('is another one for each configuration error', () {
      final inError = _failing(configurationErrors: [configurationError]);
      final otherwise = _failing(
        configurationErrors: [
          const ResultConfigurationError(
            file: 'analysis_options.yaml',
            key: 'assay.rules.avoid_dynamic.max',
            message: 'Another message.',
          ),
        ],
      );

      expect(_state(result: inError), isNot(_state()));
      expect(_state(result: otherwise), isNot(_state(result: inError)));
    });

    test('is another one for the entries the change added to the '
        'baseline', () {
      final grown = _failing(baseline: baselineWith(added: 1));
      final grownMore = _failing(baseline: baselineWith(added: 2));

      expect(_state(result: grown), isNot(_state()));
      expect(_state(result: grownMore), isNot(_state(result: grown)));
    });

    test('is another one for another entry added to the baseline, also '
        'one of the same rule in the same file under the same growth '
        'record: the entries are told by their fingerprints', () {
      AssayResult grownBy(String lineDigest) => _failing(
        baseline: GateBaseline(
          growth: [
            BaselineGrowthEntry(
              fingerprint: Fingerprint(
                rule: 'avoid_dynamic',
                file: 'lib/grown.dart',
                lineDigest: lineDigest,
                ordinal: 0,
              ),
              addedIn: 2,
            ),
          ],
        ),
      );

      expect(_state(result: grownBy('d0')), _state(result: grownBy('d0')));
      expect(
        _state(result: grownBy('d1')),
        isNot(_state(result: grownBy('d0'))),
      );
    });

    test('is the same whatever does not fail the gate: an advisory '
        'violation is in a changed file, whose content is in the digest '
        'already', () {
      final withAdvisory = _failing(
        violations: [violationIn('lib/a.dart'), advisoryIn('lib/a.dart')],
      );

      expect(_state(result: withAdvisory), _state());
    });

    test('is the same whatever the whole-project pass found, which fails '
        'nothing: a result of a cross-file check, and a file the change did '
        'not touch that does not compile', () {
      final withWholeProject = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: const ['lib/a.dart'],
          violations: [violationIn('lib/a.dart')],
          wholeProject: WholeProjectResults(
            violations: [crossFileIn('lib/untouched.dart')],
            compileErrors: [compileErrorIn('lib/broken.dart')],
          ),
        ).input,
      ).result;

      expect(_state(result: withWholeProject), _state());
    });

    test('is not made of a result that is not one of the gate', () {
      final analysis = InputParts(files: [judged('lib/a.dart')]).input.analysis;

      expect(
        () => BlockedState.failing(
          analysis,
          changedFiles: const {},
          deletedFiles: const [],
        ),
        throwsArgumentError,
      );
    });
  });

  group('the state an agent was last blocked in, in the per-session '
      'store,', () {
    test('is none for a session that was never blocked', () {
      final store = SessionStore(_temporaryRoot());

      expect(BlockedState.of(store.read('session-1')), isNull);
    });

    test('comes back as it was stored, and the one stored last takes the '
        'place of the one before', () {
      final root = _temporaryRoot();
      final first = _state();
      final second = _state(changedFiles: {'lib/a.dart': 'edited'});

      SessionStore(root).update('session-1', first.storedIn);
      final afterTheFirst = BlockedState.of(
        SessionStore(root).read('session-1'),
      );
      SessionStore(root).update('session-1', second.storedIn);

      expect(afterTheFirst, first);
      expect(BlockedState.of(SessionStore(root).read('session-1')), second);
    });

    test('is none again once it is forgotten, and forgetting changes '
        'nothing of a session that holds none', () {
      final store = SessionStore(_temporaryRoot())
        ..update('session-1', _state().storedIn)
        ..update('session-1', BlockedState.forgottenIn);
      final neverBlocked = store.read('session-2');

      expect(BlockedState.of(store.read('session-1')), isNull);
      expect(BlockedState.forgottenIn(neverBlocked), same(neverBlocked));
    });

    test('is kept apart for each session', () {
      final store = SessionStore(_temporaryRoot())
        ..update('session-1', _state().storedIn);

      expect(BlockedState.of(store.read('session-2')), isNull);
    });

    test('leaves the other entries of the session as they are', () {
      final store = SessionStore(_temporaryRoot())
        ..update('session-1', DeliveredRecord(const ['one']).storedIn)
        ..update('session-1', _state().storedIn)
        ..update('session-1', BlockedState.forgottenIn);

      expect(
        DeliveredRecord.of(store.read('session-1')),
        DeliveredRecord(const ['one']),
      );
    });

    test('is none where the entry is no digest: no agent is released on '
        'an entry that cannot be read', () {
      final store = SessionStore(_temporaryRoot());

      for (final entry in [
        ['not', 'a digest'],
        'not a digest',
        _state().digest.toUpperCase(),
        '${_state().digest}0',
        true,
      ]) {
        store.update(
          'session-1',
          (state) => state.withEntry(BlockedState.entry, entry),
        );

        expect(BlockedState.of(store.read('session-1')), isNull);
      }
    });
  });
}
