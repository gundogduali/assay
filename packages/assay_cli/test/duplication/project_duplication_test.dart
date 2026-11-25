/// The duplication of a set of files: the duplicated lines and regions of
/// each, their sums, and the share shown for them. The texts are read in
/// memory.
library;

import 'package:assay_cli/src/duplication/clone_detection.dart';
import 'package:assay_cli/src/duplication/code_tokens.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:test/test.dart';

import '../support/duplication_texts.dart';

/// The thresholds of the detection by default but the floor of distinct
/// shapes: the statements of the texts of [statementsText] and
/// [repeatedText] that these tests copy are all of one shape, which the
/// floor leaves out.
const _settings = CloneSettings(minTokens: 100, minLines: 10, minShapes: 0);

/// The duplication of the files [texts], each text by its path.
ProjectDuplication _duplicationOf(Map<String, String> texts) {
  final words = TokenDictionary();
  return ProjectDuplication.of({
    for (final MapEntry(key: path, value: text) in texts.entries)
      path: tokensOf(text, words),
  }, _settings);
}

/// Each file of [duplication] as its path, its duplicated lines over its
/// code lines, and the number of its regions.
List<String> _linesOf(ProjectDuplication duplication) => [
  for (final MapEntry(key: path, value: file) in duplication.files.entries)
    '$path ${file.duplicatedLines.length}/${file.codeLines} '
        '${file.regions.length}',
];

void main() {
  group('the duplication of files', () {
    final texts = {
      'lib/b.dart': const CardText(name: 'b').text,
      'lib/c.dart': importsText(),
      'lib/a.dart': const CardText().text,
    };

    test('gives each file its code lines, duplicated lines and regions, in '
        'the order of the paths', () {
      final duplication = _duplicationOf(texts);

      expect(_linesOf(duplication), [
        'lib/a.dart 21/21 1',
        'lib/b.dart 21/21 1',
        'lib/c.dart 0/31 0',
      ]);
      expect(
        duplication.files['lib/a.dart']?.regions.single.places.single.path,
        'lib/b.dart',
      );
    });

    test('counts the duplicated lines of the regions of a file once each', () {
      final duplication = _duplicationOf({
        'lib/a.dart': statementsText(30),
        'lib/b.dart': statementsText(30, name: 'g'),
        'lib/c.dart': statementsText(15, from: 8, name: 'h'),
      });

      expect(_linesOf(duplication), [
        'lib/a.dart 32/32 1',
        'lib/b.dart 32/32 1',
        'lib/c.dart 15/17 1',
      ]);
      expect(duplication.blocks, hasLength(2));
    });

    test('sums the lines of all files', () {
      expect(
        _duplicationOf(texts).total,
        const DuplicationCount(codeLines: 73, duplicatedLines: 42),
      );
    });

    test('is the same whatever the order of the files', () {
      final reversed = Map.fromEntries(texts.entries.toList().reversed);

      expect(
        _linesOf(_duplicationOf(reversed)),
        _linesOf(_duplicationOf(texts)),
      );
      expect(_duplicationOf(reversed).total, _duplicationOf(texts).total);
    });

    test('keeps the thresholds it was found with', () {
      expect(_duplicationOf(texts).settings, _settings);
    });

    test('of no file is no code line and no share', () {
      final duplication = ProjectDuplication.of(const {}, _settings);

      expect(duplication.files, isEmpty);
      expect(duplication.total.percent, isNull);
    });
  });

  group('the duplication a report shows', () {
    final found = _duplicationOf({
      '/p/lib/a.dart': statementsText(30),
      '/p/lib/b.dart': statementsText(30, name: 'g'),
      '/p/lib/c.dart': statementsText(15, from: 8, name: 'h'),
    });

    test('holds the files it names, by the paths it names them by, each as '
        'it was found over all files, and sums their lines', () {
      final shown = ReportedDuplication.of(
        found,
        shownAs: (path) => path == '/p/lib/b.dart' ? null : path.substring(3),
      );

      expect(shown.files.keys, ['lib/a.dart', 'lib/c.dart']);
      expect(shown.files['lib/c.dart'], same(found.files['/p/lib/c.dart']));
      expect(
        shown.total,
        const DuplicationCount(codeLines: 49, duplicatedLines: 47),
      );
      expect(shown.regions, 2);
      expect(shown.settings, _settings);
    });

    test('counts a copy in a file it does not name, and the blocks with a '
        'copy in a file it names', () {
      final shown = ReportedDuplication.of(
        found,
        shownAs: (path) => path == '/p/lib/c.dart' ? 'lib/c.dart' : null,
      );

      expect(
        shown.total,
        const DuplicationCount(codeLines: 17, duplicatedLines: 15),
      );
      expect(shown.blocks, 1);
      expect(
        ReportedDuplication.of(found, shownAs: (path) => path).blocks,
        found.blocks.length,
      );
    });

    test('names its files in the order of the paths it names them by', () {
      final shown = ReportedDuplication.of(
        found,
        shownAs: (path) => switch (path) {
          '/p/lib/a.dart' => 'z.dart',
          '/p/lib/b.dart' => 'y.dart',
          _ => 'x.dart',
        },
      );

      expect(shown.files.keys, ['x.dart', 'y.dart', 'z.dart']);
    });

    test('of no file named is no code line, no share and no block', () {
      final shown = ReportedDuplication.of(found, shownAs: (_) => null);

      expect(shown.files, isEmpty);
      expect(shown.total.percent, isNull);
      expect(shown.blocks, 0);
      expect(shown.regions, 0);
    });
  });

  group('the share of duplicated lines', () {
    test('is rounded up to one decimal, so that a share above a ceiling '
        'never shows the ceiling met', () {
      expect(
        const DuplicationCount(codeLines: 2000, duplicatedLines: 101).percent,
        5.1,
      );
      expect(
        const DuplicationCount(codeLines: 2000, duplicatedLines: 1).percent,
        0.1,
      );
      expect(
        const DuplicationCount(codeLines: 3, duplicatedLines: 1).percent,
        33.4,
      );
      expect(
        const DuplicationCount(codeLines: 1000, duplicatedLines: 50).percent,
        5.0,
      );
    });

    test('is 0.0 with no duplicated line, 100.0 with every line '
        'duplicated, and none without code lines', () {
      expect(
        const DuplicationCount(codeLines: 10, duplicatedLines: 0).percent,
        0.0,
      );
      expect(
        const DuplicationCount(codeLines: 8, duplicatedLines: 8).percent,
        100.0,
      );
      expect(
        const DuplicationCount(codeLines: 0, duplicatedLines: 0).percent,
        isNull,
      );
    });

    test('is the share of the sum of counts', () {
      expect(
        DuplicationCount.sum(const [
          DuplicationCount(codeLines: 10, duplicatedLines: 1),
          DuplicationCount(codeLines: 30, duplicatedLines: 3),
        ]),
        const DuplicationCount(codeLines: 40, duplicatedLines: 4),
      );
    });
  });
}
