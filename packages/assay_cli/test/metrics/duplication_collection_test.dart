/// The collection of the duplicated code for the metric report: which files
/// the detection reads where the paths asked for leave some out, and how it
/// reads those. Each project is a temporary one on disk, resolved for real.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/metrics/duplication_collection.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/copied_code.dart';

/// The project at [root], disposed of when the test is over.
Project _projectAt(String root) {
  final project = Project(root);
  addTearDown(project.dispose);
  return project;
}

/// The collection of [project] for the files at the absolute paths
/// [asked].
DuplicationCollection _collectionOf(Project project, List<String> asked) =>
    DuplicationCollection.under(
      project,
      project.readConfiguration(ruleRegistry),
      asked: asked,
    ) ??
    fail('duplicated_code is on');

void main() {
  group('the collection of the duplicated code', () {
    test('reads no file and detects nothing where no file asked for is one '
        'the detection reads', () async {
      final root = await projectWithCopies({
        'lib/screens/home.dart': summaryLibrary('homeSummary'),
        'lib/screens/detail.dart': summaryLibrary('detailSummary'),
        'test/home_test.dart': 'void main() {}\n',
      });
      final collection = _collectionOf(_projectAt(root), [
        p.join(root, 'test', 'home_test.dart'),
      ]);

      final report = collection.report();

      expect(report.files, isEmpty);
      expect(report.blocks, 0);
      expect(collection.filesRead, 0);
    });

    test('reads every file of the detection where a file measured is one of '
        'them', () async {
      final root = await projectWithCopies({
        'lib/screens/home.dart': summaryLibrary('homeSummary'),
        'lib/screens/detail.dart': summaryLibrary('detailSummary'),
      });
      final project = _projectAt(root);
      final home = p.join(root, 'lib', 'screens', 'home.dart');
      final collection = _collectionOf(project, [home])
        ..addMeasured(
          ResolvedUnit.of(await project.resolve(home)),
          file: 'lib/screens/home.dart',
        );

      final report = collection.report();

      expect(report.files.keys, ['lib/screens/home.dart']);
      expect(report.blocks, 1);
      expect(collection.filesRead, 3);
    });

    test('reads a file not asked for in its own language version, which '
        'takes a final parameter the newest one refuses', () async {
      final root = await projectWithCopies({
        'lib/screens/home.dart': summaryLibrary('homeSummary'),
        'lib/screens/doubled.dart':
            '${summaryLibrary('doubledSummary')}'
            'int doubled(final int value) => value * 2;\n',
      });
      final project = _projectAt(root);

      final result = await MetricCollection(Engine(rules: ruleRegistry))
          .collect(
            project,
            project.readConfiguration(ruleRegistry),
            paths: [p.join(root, 'lib', 'screens', 'home.dart')],
          );

      final home = result.metrics?.duplication?.files['lib/screens/home.dart'];
      expect(home?.duplicatedLines, hasLength(29));
      expect(
        home?.regions.single.places.single.path,
        endsWith('lib/screens/doubled.dart'),
      );
    });
  });
}
