import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/configuration_marks.dart';
import '../support/fixtures.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

final _first = DateTime.utc(2026, 11, 22, 10);

const _preset = 'package:assay_lints/core.yaml';

/// Takes the mark of the project at [root] now, and returns its
/// configuration mark and its change base.
({ConfigurationMark configuration, ChangeBase? base}) _taken(String root) {
  final mark = ProjectMark.taken(
    root,
    MarkMeans(configurationMark: markOf(root), git: hermeticGit),
  );
  return (configuration: mark.configuration, base: mark.base);
}

/// What [_taken] gives of the configuration mark alone.
ConfigurationMark _markOf(String root) => _taken(root).configuration;

/// The address of the options file of the project at [root] at [path], a
/// path relative to the root with forward slashes: the root options file
/// unless given.
Uri _addressOf(String root, [String path = 'analysis_options.yaml']) =>
    p.toUri(p.joinAll([root, ...p.posix.split(path)]));

void main() {
  group('the configuration mark of a mark of the project', () {
    test('is the options files as they were when the mark was taken: the '
        'root options file, and every file the configuration '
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

      final mark = _markOf(root);

      expect(mark.before(_addressOf(root)), const BeforeText(options));
      expect(
        mark.before(_addressOf(root, 'shared/options.yaml')),
        const BeforeText(shared),
      );
      expect(
        mark.before(Uri.parse(_preset)),
        BeforeText(
          File(
            p.join(presetPackageRoot(), 'lib', 'core.yaml'),
          ).readAsStringSync(),
        ),
      );
    });

    test('says of a file that was not there that there was none: the root '
        'options file of a project without one, and a file that is '
        'included and missing', () async {
      final without = temporaryDirectory();
      final missing = await temporaryProject({
        'analysis_options.yaml': 'include: shared/options.yaml\n',
      });

      final none = _markOf(without);
      final dangling = _markOf(missing);

      expect(none.before(_addressOf(without)), const NoBeforeState());
      expect(
        dangling.before(_addressOf(missing, 'shared/options.yaml')),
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
        final mark = _markOf(root);

        expect(mark.before(_addressOf(root)), const UnreadableBeforeState());
        expect(
          mark.before(_addressOf(root, 'other.yaml')),
          const NoBeforeState(),
        );
      }
    });

    test('is taken in a repository as well, beside the change base', () async {
      final root = await temporaryProject({
        'analysis_options.yaml': adoptsCore,
      });
      final checkedOut = ThrowawayRepository.at(root).commit();

      final (:configuration, :base) = _taken(root);

      expect(
        configuration.before(_addressOf(root)),
        const BeforeText(adoptsCore),
      );
      expect(base, ChangeBase.commit(checkedOut));
    });

    test('cannot be read from an entry that is no configuration mark', () {
      for (final value in [
        'options',
        {
          'optionsFiles': {'file:///project/analysis_options.yaml': 1},
        },
      ]) {
        final root = temporaryDirectory();
        final file = MarkFile(p.join(root, 'mark.json'))
          ..write(
            ProjectMark.taken(
              root,
              MarkMeans(configurationMark: markOf(root), git: hermeticGit),
            ),
            takenAt: _first,
          );
        final json = jsonObject(jsonDecode(File(file.path).readAsStringSync()));
        File(file.path).writeAsStringSync(
          jsonEncode({
            ...json,
            'parts': {
              ...jsonObject(json['parts']),
              ConfigurationMark.entry: value,
            },
          }),
        );

        expect(
          file.read,
          throwsA(
            isA<MarkFileException>().having(
              (exception) => exception.message,
              'message',
              contains('is not a configuration mark'),
            ),
          ),
          reason: 'the entry $value',
        );
      }
    });
  });
}
