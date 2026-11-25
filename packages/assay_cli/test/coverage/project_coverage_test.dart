/// The coverage of a project by a coverage report: every Dart file under
/// `lib/` that assay judges, listed in the report or not. Each project is a
/// temporary one on disk, and each report a file the test writes, with the
/// absolute paths in it built from the temporary root at run time and the
/// modification times set by the test.
library;

import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/lcov_report.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

/// A file of five coverable lines: 1, 2, 3, 5 and 6.
const _five =
    'int f(int x) {\n'
    '  print(x);\n'
    '  return x + 1;\n'
    '}\n'
    'int g() {\n'
    '  return f(1);\n'
    '}\n';

/// The files of the project when the report is written.
const Map<String, String> _files = {
  ...publishablePackage,
  'lib/listed.dart': _five,
  'lib/src/unlisted.dart': _five,
  'lib/generated.g.dart': _five,
  'bin/main.dart': _five,
  'test/listed_test.dart': 'void main() {}\n',
};

/// A record of [file], named as the report names it, that counts
/// [hits] by line.
String _record(String file, Map<int, int> hits) => [
  'SF:$file',
  for (final MapEntry(key: line, value: count) in hits.entries)
    'DA:$line,$count',
  'end_of_record',
  '',
].join('\n');

/// The hits of `lib/listed.dart` the report counts: four of its five lines
/// ran.
const Map<int, int> _listedHits = {1: 1, 2: 1, 3: 0, 5: 2, 6: 2};

/// When the files of the project were last modified, and when the report
/// was written after them.
final _written = DateTime(2026, 11, 25, 10);
final _reported = DateTime(2026, 11, 25, 11);

/// Writes the report [text] at `coverage/lcov.info` in the project at
/// [root], and sets every file of the project to [_written] and the report
/// to [_reported].
void _report(String root, String text) {
  writeFile(root, 'coverage/lcov.info', text);
  for (final file in Directory(root).listSync(recursive: true)) {
    if (file is File) file.setLastModifiedSync(_written);
  }
  File(p.join(root, 'coverage', 'lcov.info')).setLastModifiedSync(_reported);
}

/// The coverage of the project at [root] by its report, of [paths] where
/// any are given, relative to the root.
ProjectCoverage _coverageOf(String root, {List<String> paths = const []}) {
  final project = Project(root);
  addTearDown(project.dispose);
  return ProjectCoverage.of(
    project,
    project.readConfiguration(ruleRegistry),
    reportPath: 'coverage/lcov.info',
    paths: [for (final path in paths) project.absolutePath(path)],
  );
}

/// Each file of [coverage] as `<path> <covered>/<coverable> -<ignored>`,
/// with the marks `unlisted` and `stale` where they apply.
List<String> _linesOf(ProjectCoverage coverage) => [
  for (final file in coverage.files)
    [
      file.path,
      '${file.covered.length}/${file.coverable.length}',
      '-${file.ignored.length}',
      if (!file.inReport) 'unlisted',
      if (file.stale) 'stale',
    ].join(' '),
];

/// The message of the exception that reading the report of the project at
/// [root] throws.
String _whyNot(String root) {
  try {
    _coverageOf(root);
  } on CoverageReportException catch (exception) {
    return exception.message;
  }
  fail('The report was read.');
}

void main() {
  group('the coverage of a project', () {
    test('is the same by a report that names its files by absolute paths '
        'and by one that names them relative to the root', () async {
      final byAbsolute = await temporaryProject(_files);
      _report(
        byAbsolute,
        _record(p.join(byAbsolute, 'lib', 'listed.dart'), _listedHits),
      );
      final byRelative = await temporaryProject(_files);
      _report(byRelative, _record('lib/listed.dart', _listedHits));
      final expected = [
        'lib/listed.dart 4/5 -0',
        'lib/src/unlisted.dart 0/5 -0 unlisted',
      ];
      expect(_linesOf(_coverageOf(byAbsolute)), expected);
      expect(_linesOf(_coverageOf(byRelative)), expected);
    });

    test('reads a file named with backslashes, by a file address and by '
        'a package address', () async {
      final root = await temporaryProject({
        ..._files,
        'lib/src/third.dart': _five,
      });
      final address = p.toUri(p.join(root, 'lib', 'src', 'unlisted.dart'));
      _report(
        root,
        [
          _record(r'lib\listed.dart', {1: 1}),
          _record('$address', {1: 1}),
          _record('package:temporary_project/src/third.dart', {1: 1}),
        ].join(),
      );
      expect(_linesOf(_coverageOf(root)), [
        'lib/listed.dart 1/1 -0',
        'lib/src/third.dart 1/1 -0',
        'lib/src/unlisted.dart 1/1 -0',
      ]);
    });

    test('merges the records of one file, however the report names it, '
        'summing their hits', () async {
      final root = await temporaryProject(_files);
      _report(
        root,
        _record('lib/listed.dart', {1: 1, 2: 0, 3: 0}) +
            _record(p.join(root, 'lib', 'listed.dart'), {2: 0, 3: 4, 5: 0}),
      );
      final file = _coverageOf(root).files.first;
      expect(file.coverable, {1, 2, 3, 5});
      expect(file.covered, {1, 3});
    });

    test('counts a file the report does not list as uncovered, with the '
        'coverable lines assay counts itself', () async {
      final root = await temporaryProject(_files);
      _report(root, _record('lib/listed.dart', _listedHits));
      final unlisted = _coverageOf(root).files.last;
      expect(unlisted.path, 'lib/src/unlisted.dart');
      expect(unlisted.inReport, isFalse);
      expect(unlisted.coverable, {1, 2, 3, 5, 6});
      expect(unlisted.covered, isEmpty);
    });

    test('leaves out a listed file outside `lib/`, one in an excluded path '
        'and one outside the project, and counts them', () async {
      final root = await temporaryProject({
        ..._files,
        // A list of its own takes the place of the default one, which
        // leaves out generated files.
        'analysis_options.yaml':
            'assay:\n'
            '  exclude:\n'
            '    - lib/legacy/**\n'
            '    - "**/*.g.dart"\n',
        'lib/legacy/old.dart': _five,
      });
      final elsewhere = p.join(p.dirname(root), 'elsewhere', 'lib', 'a.dart');
      _report(
        root,
        [
          _record('lib/listed.dart', _listedHits),
          _record('lib/legacy/old.dart', {1: 1}),
          _record('lib/generated.g.dart', {1: 1}),
          _record('bin/main.dart', {1: 1}),
          _record('test/listed_test.dart', {1: 1}),
          _record(elsewhere, {1: 1}),
        ].join(),
      );
      final coverage = _coverageOf(root);
      expect(_linesOf(coverage), [
        'lib/listed.dart 4/5 -0',
        'lib/src/unlisted.dart 0/5 -0 unlisted',
      ]);
      expect(coverage.leftOut, 4);
      expect(coverage.outsideProject, 1);
      expect(coverage.notInReport, 1);
    });

    test('counts as not in the report only a file it does not list that '
        'has a coverable line', () async {
      final root = await temporaryProject({
        ..._files,
        'lib/exports.dart': "export 'listed.dart';\n",
      });
      _report(root, _record('lib/listed.dart', _listedHits));
      final coverage = _coverageOf(root);
      expect(_linesOf(coverage), [
        'lib/exports.dart 0/0 -0 unlisted',
        'lib/listed.dart 4/5 -0',
        'lib/src/unlisted.dart 0/5 -0 unlisted',
      ]);
      expect(coverage.notInReport, 1);
    });

    test('is of the files asked for alone, where any are', () async {
      final root = await temporaryProject(_files);
      _report(root, _record('lib/listed.dart', _listedHits));
      final coverage = _coverageOf(root, paths: ['lib/src']);
      expect(_linesOf(coverage), ['lib/src/unlisted.dart 0/5 -0 unlisted']);
      expect(coverage.leftOut, 0);
    });

    test(
      'sums the lines of its files, and gives their share rounded down',
      () async {
        final root = await temporaryProject(_files);
        _report(root, _record('lib/listed.dart', _listedHits));
        final total = _coverageOf(root).total;
        expect(total, const CoverageCount(coverable: 10, covered: 4));
        expect(total.percent, 40.0);
        // Rounded down to tenths, so that a share never shows a threshold
        // reached that it is short of.
        expect(const CoverageCount(coverable: 3, covered: 2).percent, 66.6);
        expect(
          const CoverageCount(coverable: 2000, covered: 1599).percent,
          79.9,
        );
        expect(
          const CoverageCount(coverable: 2000, covered: 1999).percent,
          99.9,
        );
        expect(const CoverageCount(coverable: 7, covered: 7).percent, 100.0);
        expect(const CoverageCount(coverable: 0, covered: 0).percent, isNull);
      },
    );
  });

  group('the coverage-ignore comments', () {
    /// [_five] with a comment for one line at its line 2, and a region
    /// from its line 5 to its line 6.
    const ignored =
        'int f(int x) {\n'
        '  print(x); // coverage:ignore-line\n'
        '  return x + 1;\n'
        '}\n'
        'int g() { // coverage:ignore-start\n'
        '  return f(1); // coverage:ignore-end\n'
        '}\n';

    test('take their lines out of a listed file and of an unlisted one, '
        'whether the report honoured them or not', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'lib/honoured.dart': ignored,
        'lib/not_honoured.dart': ignored,
        'lib/unlisted.dart': ignored,
      });
      _report(
        root,
        _record('lib/honoured.dart', {1: 1, 3: 1}) +
            _record('lib/not_honoured.dart', _listedHits),
      );
      expect(_linesOf(_coverageOf(root)), [
        'lib/honoured.dart 2/2 -3',
        'lib/not_honoured.dart 1/2 -3',
        'lib/unlisted.dart 0/2 -3 unlisted',
      ]);
    });

    test('for the whole file take out every line of it', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'lib/listed.dart': '// coverage:ignore-file\n$_five',
        'lib/unlisted.dart': '// coverage:ignore-file\n$_five',
      });
      _report(root, _record('lib/listed.dart', {2: 1, 3: 0}));
      expect(_linesOf(_coverageOf(root)), [
        'lib/listed.dart 0/0 -5',
        'lib/unlisted.dart 0/0 -5 unlisted',
      ]);
    });
  });

  group('a file is stale', () {
    test('when it was modified after the report was written, listed or '
        'not', () async {
      final root = await temporaryProject(_files);
      _report(root, _record('lib/listed.dart', _listedHits));
      final later = _reported.add(const Duration(minutes: 1));
      for (final file in ['lib/listed.dart', 'lib/src/unlisted.dart']) {
        File(p.join(root, file)).setLastModifiedSync(later);
      }
      expect(_linesOf(_coverageOf(root)), [
        'lib/listed.dart 4/5 -0 stale',
        'lib/src/unlisted.dart 0/5 -0 unlisted stale',
      ]);
    });

    test('when the report counts a line past its end', () async {
      final root = await temporaryProject(_files);
      _report(root, _record('lib/listed.dart', {..._listedHits, 9: 1}));
      expect(_coverageOf(root).files.first.stale, isTrue);
    });

    test('not when it was modified when the report was written', () async {
      final root = await temporaryProject(_files);
      _report(root, _record('lib/listed.dart', _listedHits));
      File(p.join(root, 'lib', 'listed.dart')).setLastModifiedSync(_reported);
      expect(_coverageOf(root).files.first.stale, isFalse);
    });
  });

  group('a record of a file of the project that is no longer there', () {
    test('is no file measured and none left out: it is named apart, and '
        'apart again where it would be measured, under lib/ and not '
        'excluded', () async {
      final root = await temporaryProject(_files);
      _report(
        root,
        [
          _record('lib/listed.dart', _listedHits),
          _record('lib/old.dart', {1: 1}),
          _record('lib/old.g.dart', {1: 1}),
          _record('test/old_test.dart', {1: 1}),
          _record('test/listed_test.dart', {1: 1}),
        ].join(),
      );
      final coverage = _coverageOf(root);
      expect(_linesOf(coverage), [
        'lib/listed.dart 4/5 -0',
        'lib/src/unlisted.dart 0/5 -0 unlisted',
      ]);
      expect(coverage.gone, [
        'lib/old.dart',
        'lib/old.g.dart',
        'test/old_test.dart',
      ]);
      expect(coverage.goneMeasured, ['lib/old.dart']);
      expect(coverage.leftOut, 1);
      expect(coverage.outsideProject, 0);
    });

    test('is the record of a file the change renamed, whose new path the '
        'report does not list', () async {
      final root = await temporaryProject(_files);
      _report(
        root,
        _record('lib/listed.dart', _listedHits) +
            _record('lib/src/unlisted.dart', {1: 1}),
      );
      final listed = File(p.join(root, 'lib', 'listed.dart'));
      final modified = listed.lastModifiedSync();
      listed.renameSync(p.join(root, 'lib', 'renamed.dart'));
      // A move keeps the time the file was last modified.
      File(p.join(root, 'lib', 'renamed.dart')).setLastModifiedSync(modified);
      final coverage = _coverageOf(root);
      expect(_linesOf(coverage), [
        'lib/renamed.dart 0/5 -0 unlisted',
        'lib/src/unlisted.dart 1/1 -0',
      ]);
      expect(coverage.goneMeasured, ['lib/listed.dart']);
    });
  });

  group('a report is refused', () {
    test('when there is no file at its path', () async {
      final root = await temporaryProject(_files);
      expect(
        _whyNot(root),
        allOf(contains('coverage/lcov.info'), contains('could not read')),
      );
    });

    test('when it is not lcov, at its first line that is not', () async {
      final root = await temporaryProject(_files);
      _report(root, 'SF:lib/listed.dart\nDA:1\nend_of_record\n');
      expect(
        _whyNot(root),
        allOf(contains('coverage/lcov.info'), contains('line 2')),
      );
    });

    test('when it holds no record', () async {
      final root = await temporaryProject(_files);
      _report(root, '');
      expect(_whyNot(root), contains('no record'));
    });

    test('when none of its records names a file that is there, as a report '
        'written with another base directory names its files from it, '
        'naming the first record', () async {
      final root = await temporaryProject(_files);
      _report(
        root,
        _record('listed.dart', _listedHits) +
            _record('src/unlisted.dart', {1: 1}),
      );
      expect(
        _whyNot(root),
        allOf(contains('no file of the project'), contains('`listed.dart`')),
      );
    });

    test('when none of its records names a file of the project, as a '
        'report written on another machine names none, naming the first '
        'record', () async {
      final root = await temporaryProject(_files);
      _report(
        root,
        _record('/home/runner/work/app/lib/listed.dart', _listedHits) +
            _record(r'C:\work\app\lib\other.dart', {1: 1}),
      );
      expect(
        _whyNot(root),
        allOf(
          contains('no file of the project'),
          contains('/home/runner/work/app/lib/listed.dart'),
        ),
      );
    });
  });
}
