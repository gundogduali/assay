import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/configuration_marks.dart';
import '../support/fixtures.dart';
import '../support/gate_runs.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

final _first = DateTime.utc(2026, 11, 22, 10);
final _later = DateTime.utc(2026, 11, 22, 11, 30);

const _preset = 'package:assay_lints/core.yaml';

/// Records that the session `session-1` of the project at [root] is
/// observed at [at], and returns what the per-session store then keeps of
/// the configuration mark.
ConfigurationMark? _markAfterObserving(String root, DateTime at) {
  observeSession(
    projectRoot: root,
    session: 'session-1',
    by: SessionObserver.sessionStart,
    means: ObservationMeans(
      configurationMark: markOf(root),
      now: () => at,
      git: hermeticGit,
    ),
  );
  return ConfigurationMark.of(SessionStore(root).read('session-1'));
}

/// The address of the options file of the project at [root] at [path], a
/// path relative to the root with forward slashes: the root options file
/// unless given.
Uri _addressOf(String root, [String path = 'analysis_options.yaml']) =>
    p.toUri(p.joinAll([root, ...p.posix.split(path)]));

void main() {
  group('the configuration mark of a session', () {
    test('is the options files as they were when the session was first '
        'observed: the root options file, and every file the configuration '
        'was read from with it', () async {
      const options =
          '''
include:
  - $_preset
  - shared/options.yaml
assay:
  rules:
    avoid_dynamic: false
''';
      const shared = 'assay:\n  exclude: ["lib/legacy/**"]\n';
      final root = await temporaryProject({
        'analysis_options.yaml': options,
        'shared/options.yaml': shared,
      });

      final mark = _markAfterObserving(root, _first);

      expect(mark?.before(_addressOf(root)), const BeforeText(options));
      expect(
        mark?.before(_addressOf(root, 'shared/options.yaml')),
        const BeforeText(shared),
      );
      expect(
        mark?.before(Uri.parse(_preset)),
        BeforeText(
          File(
            p.join(presetPackageRoot(), 'lib', 'core.yaml'),
          ).readAsStringSync(),
        ),
      );
    });

    test('is taken once and never updated, whatever is written to the '
        'options files afterwards', () async {
      final root = await temporaryProject({
        'analysis_options.yaml': adoptsCore,
      });
      _markAfterObserving(root, _first);
      writeFile(
        root,
        'analysis_options.yaml',
        '${adoptsCore}assay:\n  rules:\n    avoid_dynamic: false\n',
      );

      final mark = _markAfterObserving(root, _later);

      expect(mark?.before(_addressOf(root)), const BeforeText(adoptsCore));
    });

    test('says of a file that was not there that there was none: the root '
        'options file of a project without one, and a file that is '
        'included and missing', () async {
      final without = temporaryDirectory();
      final missing = await temporaryProject({
        'analysis_options.yaml': 'include: shared/options.yaml\n',
      });

      final none = _markAfterObserving(without, _first);
      final dangling = _markAfterObserving(missing, _first);
      writeFile(without, 'analysis_options.yaml', adoptsCore);

      expect(none?.before(_addressOf(without)), const NoBeforeState());
      expect(
        _markAfterObserving(without, _later)?.before(_addressOf(without)),
        const NoBeforeState(),
      );
      expect(
        dangling?.before(_addressOf(missing, 'shared/options.yaml')),
        const NoBeforeState(),
      );
    });

    test('says of a root options file that could not be read that it '
        'could not, and not that there was none: one that is not text in '
        'UTF-8, and a directory of that name', () async {
      final notText = temporaryDirectory();
      File(
        p.join(notText, 'analysis_options.yaml'),
      ).writeAsBytesSync(const [0xff, 0xfe, 0x00, 0x80, 0xc3, 0x28]);
      final directory = temporaryDirectory();
      Directory(p.join(directory, 'analysis_options.yaml')).createSync();

      for (final root in [notText, directory]) {
        final mark = _markAfterObserving(root, _first);

        expect(mark?.before(_addressOf(root)), const UnreadableBeforeState());
        expect(
          mark?.before(_addressOf(root, 'other.yaml')),
          const NoBeforeState(),
        );
      }
    });

    test('is taken in a repository as well, beside the session base', () async {
      final root = await temporaryProject({
        'analysis_options.yaml': adoptsCore,
      });
      final checkedOut = ThrowawayRepository.at(root).commit();

      final mark = _markAfterObserving(root, _first);

      expect(mark?.before(_addressOf(root)), const BeforeText(adoptsCore));
      expect(
        SessionBase.of(SessionStore(root).read('session-1')),
        SessionBase.commit(checkedOut),
      );
    });

    test('is not there for a session that was never observed', () {
      final state = SessionStore(temporaryDirectory()).read('session-1');

      expect(ConfigurationMark.of(state), isNull);
    });

    test('cannot be read from an entry that is no configuration mark', () {
      final store = SessionStore(temporaryDirectory())
        ..update(
          'no-mark',
          (state) => state.withEntry(ConfigurationMark.entry, 'options'),
        )
        ..update(
          'no-text',
          (state) => state.withEntry(ConfigurationMark.entry, {
            'optionsFiles': {'file:///project/analysis_options.yaml': 1},
          }),
        );

      for (final session in ['no-mark', 'no-text']) {
        expect(
          () => ConfigurationMark.of(store.read(session)),
          throwsA(isA<SessionStoreException>()),
          reason: 'the session `$session`',
        );
      }
    });
  });
}
