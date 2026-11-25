/// The new lines of the changed files of a change under judgement: each
/// judged file against its before-state, as git gives it and as a list of
/// changes gives it. Each repository is a throwaway one in a temporary
/// directory outside the project.
library;

import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/gate/change_since.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/gate/changed_files_origin.dart';
import 'package:assay_cli/src/gate/new_lines_of_change.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/listed_change.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _edited =
    'int one = 1;\n'
    'int two = 2;\n'
    'int three = 3;\n';

/// The files of the project when the change starts.
const Map<String, String> _files = {
  ...publishablePackage,
  'analysis_options.yaml':
      '${adoptsCore}assay:\n  exclude:\n    - lib/excluded/**\n',
  'lib/edited.dart': _edited,
  'lib/untouched.dart': 'int same = 1;\n',
  'lib/recreated.dart': 'int again = 1;\n',
  'lib/excluded/edited.dart': _edited,
  'test/edited_test.dart': 'void main() {}\n',
};

/// The edits of the change, the same in each project: what each file the
/// change touched holds afterwards.
const Map<String, String> _edits = {
  // A line inserted after the first, and the last one changed.
  'lib/edited.dart':
      'int one = 1;\n'
      'int inserted = 0;\n'
      'int two = 2;\n'
      'int three = 33;\n',
  'lib/added.dart': 'int added = 1;\nint more = 2;\n',
  'lib/excluded/edited.dart': 'int excluded = 0;\n$_edited',
  'test/edited_test.dart': 'void main() {\n  print(1);\n}\n',
  'README.md': 'A project.\n',
};

/// What the new lines of the change in the project at [root] are, with the
/// changed files from [origin], for the files [where] keeps.
Map<String, NewLines> _newLinesIn(
  String root,
  ChangedFilesOrigin Function(Project project, Configuration configuration)
  origin, {
  bool Function(String file)? where,
}) {
  final project = Project(root);
  addTearDown(project.dispose);
  final configuration = project.readConfiguration(ruleRegistry);
  final change = ChangeUnderJudgement.of(
    project,
    configuration,
    origin(project, configuration),
  );
  return change.newLinesIn(project, where: where ?? (_) => true);
}

/// Makes the edits of the change in the project at [root], and tells each
/// file it touched to [touch].
void _editIn(String root, {void Function(String file)? touch}) {
  for (final MapEntry(key: file, value: text) in _edits.entries) {
    writeFile(root, file, text);
    touch?.call(file);
  }
}

/// The change since the commit [commit] of the repository of the project.
ChangedFilesOrigin Function(Project, Configuration) _sinceCommit(
  String commit,
) =>
    (project, configuration) => SinceCommit(
      commit,
      named: 'base',
    ).originIn(project, git: hermeticGit, configuration: configuration);

/// The change since the mark of the project that its list of changes
/// names, as the list stands now.
ChangedFilesOrigin _sinceListedChanges(
  Project project,
  Configuration configuration,
) => SinceListedChanges.read(
  project,
  mark: listedChangeMark,
  changes: listedChangeList,
  git: hermeticGit,
).originIn(project, git: hermeticGit, configuration: configuration);

/// The new lines of the edits of the change, which every source of the
/// changed files gives alike.
final Map<String, NewLines> _newLinesOfTheEdits = {
  'lib/added.dart': const AllLinesNew(),
  'lib/edited.dart': SomeLinesNew(const {2, 4}),
  'test/edited_test.dart': SomeLinesNew(const {1, 2, 3}),
};

void main() {
  group('the new lines of a change', () {
    test('are those of each judged changed file against what git holds of '
        'it at the commit the change is since', () async {
      final repository = ThrowawayRepository.at(await temporaryProject(_files));
      final base = repository.commit();
      _editIn(repository.root);

      expect(
        _newLinesIn(repository.root, _sinceCommit(base)),
        _newLinesOfTheEdits,
      );
    });

    test('are the same where a list of changes says what changed in a '
        'project in no repository', () async {
      final root = await temporaryProject(_files);
      await startChange(root);
      _editIn(root, touch: (file) => touched(root, file));
      changeOptions(root);

      expect(_newLinesIn(root, _sinceListedChanges), _newLinesOfTheEdits);
    });

    test('are every line of a file listed as deleted and created again, '
        'whose before-state is not known', () async {
      final root = await temporaryProject(_files);
      await startChange(root);
      deleteFile(root, 'lib/recreated.dart');
      touched(root, 'lib/recreated.dart');
      changeOptions(root);
      writeFile(root, 'lib/recreated.dart', 'int again = 1;\n');

      expect(_newLinesIn(root, _sinceListedChanges), {
        'lib/recreated.dart': const AllLinesNew(),
      });
    });

    test('are none of a file the change only renamed, and only those it '
        'edited of one it renamed and edited: its before-state is that of '
        'the file it was renamed from', () async {
      final repository = ThrowawayRepository.at(await temporaryProject(_files));
      final base = repository.commit();
      Directory(p.join(repository.root, 'lib', 'src')).createSync();
      repository
        ..git(['mv', 'lib/untouched.dart', 'lib/src/renamed.dart'])
        ..git(['mv', 'lib/edited.dart', 'lib/src/edited.dart'])
        ..write(
          'lib/src/edited.dart',
          _edited.replaceFirst('\n', '\nint inserted = 0;\n'),
        );

      expect(_newLinesIn(repository.root, _sinceCommit(base)), {
        'lib/src/edited.dart': SomeLinesNew(const [2]),
        'lib/src/renamed.dart': SomeLinesNew(const []),
      });
    });

    test('are every line of a file moved without git, which git does not '
        'track and gives as a file the change added', () async {
      final repository = ThrowawayRepository.at(await temporaryProject(_files));
      final base = repository.commit();
      File(
        p.join(repository.root, 'lib', 'untouched.dart'),
      ).renameSync(p.join(repository.root, 'lib', 'moved.dart'));

      expect(_newLinesIn(repository.root, _sinceCommit(base)), {
        'lib/moved.dart': const AllLinesNew(),
      });
    });

    test('are only those of the files that the given test keeps', () async {
      final repository = ThrowawayRepository.at(await temporaryProject(_files));
      final base = repository.commit();
      _editIn(repository.root);

      final found = _newLinesIn(
        repository.root,
        _sinceCommit(base),
        where: (file) => p.posix.isWithin('lib', file),
      );

      expect(found.keys, ['lib/added.dart', 'lib/edited.dart']);
    });

    test('are none where the change changed no judged file', () async {
      final repository = ThrowawayRepository.at(await temporaryProject(_files));
      final base = repository.commit();
      File(p.join(repository.root, 'README.md')).writeAsStringSync('Text.\n');

      expect(_newLinesIn(repository.root, _sinceCommit(base)), isEmpty);
    });
  });
}
