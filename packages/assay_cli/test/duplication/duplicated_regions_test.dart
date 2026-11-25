/// The duplicated regions of files: the runs of lines of one file that the
/// copies of duplicated blocks cover, each with the other places of its
/// code. The texts are read in memory.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/src/duplication/clone_detection.dart';
import 'package:assay_cli/src/duplication/duplicated_regions.dart';
import 'package:test/test.dart';

import '../support/duplication_texts.dart';

/// The thresholds of the detection by default but the floor of distinct
/// shapes: the statements of the texts of [statementsText] and
/// [repeatedText] that these tests copy are all of one shape, which the
/// floor leaves out.
const _settings = CloneSettings(minTokens: 100, minLines: 10, minShapes: 0);

/// The regions of the files [texts], each text by the name of its file:
/// for each file that has any, each region as `<lines> at <places>`.
Map<String, List<String>> _regionsIn(Map<String, String> texts) {
  final files = TokensOfTexts(texts);
  final regions = _regionsOf(files);
  return {
    for (final (index, name) in files.names.indexed)
      if (regions[index].isNotEmpty)
        name: [for (final region in regions[index]) _described(region)],
  };
}

List<List<DuplicatedRegion>> _regionsOf(TokensOfTexts files) =>
    duplicatedRegionsIn(
      files.tokens,
      duplicatedBlocksIn(files.tokens, _settings),
      paths: files.names,
    );

String _described(DuplicatedRegion region) {
  final places = [
    for (final place in region.places)
      '${place.path}:${place.firstLine}-${place.lastLine}',
  ];
  return '${region.firstLine}-${region.lastLine} at ${places.join(', ')}';
}

void main() {
  group('the regions of two copies', () {
    test('are one in each file, each naming the other copy', () {
      expect(
        _regionsIn({
          'a': const CardText().text,
          'b': const CardText(name: 'b').text,
        }),
        {
          'a': ['1-21 at b:1-21'],
          'b': ['1-21 at a:1-21'],
        },
      );
    });

    test('range from the first token of the copy to its last, and so does '
        'each place', () {
      final files = TokensOfTexts({
        'a': const CardText().text,
        'b': const CardText(name: 'b').text,
      });
      final [[region], _] = _regionsOf(files);

      expect(
        region.range,
        const ViolationRange(
          startLine: 1,
          startColumn: 19,
          endLine: 21,
          endColumn: 2,
        ),
      );
      expect(
        region.places.single.range,
        const ViolationRange(
          startLine: 1,
          startColumn: 9,
          endLine: 21,
          endColumn: 2,
        ),
      );
    });
  });

  group('copies that share a line', () {
    test('are one region, whose places are the other copies of both '
        'blocks and none of its own', () {
      expect(
        _regionsIn({
          'a': statementsText(30),
          'b': statementsText(30, renamed: 15),
        }),
        {
          'a': ['1-32 at b:1-17, b:17-32'],
          'b': ['1-32 at a:1-17, a:17-32'],
        },
      );
    });
  });

  group('a third copy of only the middle of a pair', () {
    test('leaves the regions of the pair as they were, which name it '
        'besides, and the middle inside the other copy of the pair not', () {
      final pair = {
        'a': statementsText(30),
        'b': statementsText(30, name: 'g'),
      };
      expect(_regionsIn(pair), {
        'a': ['1-32 at b:1-32'],
        'b': ['1-32 at a:1-32'],
      });
      expect(
        _regionsIn({...pair, 'c': statementsText(15, from: 8, name: 'h')}),
        {
          'a': ['1-32 at b:1-32, c:2-16'],
          'b': ['1-32 at a:1-32, c:2-16'],
          'c': ['2-16 at a:10-24, b:10-24'],
        },
      );
    });
  });

  group('copies in one file that share no line', () {
    test('are regions of their own, none naming itself', () {
      expect(_regionsIn({'a': repeatedText(times: 3, count: 15)}), {
        'a': [
          '2-16 at a:17-31, a:32-46',
          '17-31 at a:2-16, a:32-46',
          '32-46 at a:2-16, a:17-31',
        ],
      });
    });
  });

  group('the duplicated code lines of a region', () {
    test('are the lines of its range that a token lies on, and not its '
        'comment and blank lines', () {
      final files = TokensOfTexts({
        'a': const CardText().text,
        'b': reformattedCardText(),
      });
      final [[first], [second]] = _regionsOf(files);

      expect(first.codeLines, [for (var line = 1; line <= 21; line++) line]);
      expect(second.codeLines, [
        1,
        3,
        for (var line = 5; line <= 12; line++) line,
        for (var line = 14; line <= 22; line++) line,
      ]);
    });
  });

  group('files without a copy', () {
    test('have no region', () {
      expect(
        _regionsOf(
          TokensOfTexts({'a': const CardText().text, 'b': importsText()}),
        ),
        [isEmpty, isEmpty],
      );
    });
  });
}
