/// The detection of duplicated blocks in the tokens of several Dart files:
/// which runs of normalised tokens are found at two or more places, and
/// which are not. The texts are read in memory.
library;

import 'package:assay_cli/src/duplication/clone_detection.dart';
import 'package:test/test.dart';

import '../support/duplication_texts.dart';

/// The thresholds of the detection by default.
const _settings = CloneSettings(minTokens: 100, minLines: 10);

/// The thresholds by default but the floor of distinct shapes, for the
/// tests of how blocks are found in the texts of [statementsText] and
/// [repeatedText]: their statements are all of one shape, which the floor
/// leaves out.
const _oneShape = CloneSettings(minTokens: 100, minLines: 10, minShapes: 0);

/// The blocks found in the files [texts], each text by the name of its
/// file, under [settings]: each block as the places of its copies, each
/// place as `<name>:<first line>-<last line>`.
List<List<String>> _blocksIn(
  Map<String, String> texts, {
  CloneSettings settings = _settings,
}) {
  final files = TokensOfTexts(texts);
  return [
    for (final block in duplicatedBlocksIn(files.tokens, settings))
      [for (final copy in block.copies) files.placeOf(copy)],
  ];
}

void main() {
  group('two copies of a widget build', () {
    test('that differ only in their texts and numbers are one block of two '
        'copies', () {
      expect(
        _blocksIn({
          'a': const CardText().text,
          'b': const CardText(
            name: 'accountCard',
            title: "'Grace'",
            size: '48',
          ).text,
        }),
        [
          ['a:1-21', 'b:1-21'],
        ],
      );
    });

    test('that differ only in comments, blank lines, indentation, line '
        'breaks and a trailing comma are one block', () {
      expect(
        _blocksIn({'a': const CardText().text, 'b': reformattedCardText()}),
        [
          ['a:1-21', 'b:1-22'],
        ],
      );
    });

    test('that differ in a widget, a named argument or a field are no '
        'block, as neither side of it reaches the thresholds alone', () {
      for (final other in [
        const CardText(name: 'other', row: 'Wrap').text,
        const CardText(name: 'other', alignment: 'mainAxisAlignment').text,
        const CardText(name: 'other', field: 'title').text,
      ]) {
        expect(_blocksIn({'a': const CardText().text, 'b': other}), isEmpty);
      }
    });

    test('in three files are one block of three copies', () {
      expect(
        _blocksIn({
          'a': const CardText().text,
          'b': const CardText(name: 'b').text,
          'c': const CardText(name: 'c').text,
        }),
        [
          ['a:1-21', 'b:1-21', 'c:1-21'],
        ],
      );
    });
  });

  group('two copies that differ in one name', () {
    test('are two blocks where each side of it reaches the thresholds '
        'alone', () {
      expect(
        _blocksIn({
          'a': statementsText(30),
          'b': statementsText(30, renamed: 15),
        }, settings: _oneShape),
        [
          ['a:1-17', 'b:1-17'],
          ['a:17-32', 'b:17-32'],
        ],
      );
    });
  });

  group('a copy of only the middle of two copies', () {
    test('is a block of its own with the middles of the two, beside the '
        'block of the two', () {
      expect(
        _blocksIn({
          'a': statementsText(30),
          'b': statementsText(30, name: 'g'),
          'c': statementsText(15, from: 8, name: 'h'),
        }, settings: _oneShape),
        [
          ['a:1-32', 'b:1-32'],
          ['a:10-24', 'b:10-24', 'c:2-16'],
        ],
      );
    });
  });

  group('code that repeats itself', () {
    test('at a shift of fewer tokens than the threshold is no block, so '
        'that no two copies overlap', () {
      expect(
        _blocksIn({'a': repeatedText(times: 6, count: 7)}, settings: _oneShape),
        isEmpty,
      );
    });

    test('three times in a row, each time longer than the threshold, is one '
        'block of three copies that do not overlap', () {
      expect(
        _blocksIn({
          'a': repeatedText(times: 3, count: 15),
        }, settings: _oneShape),
        [
          ['a:2-16', 'a:17-31', 'a:32-46'],
        ],
      );
    });
  });

  group('no block is found', () {
    test('in two files that hold the same 30 imports, for directives are '
        'no tokens', () {
      expect(_blocksIn({'a': importsText(), 'b': importsText()}), isEmpty);
    });

    test('in a long list of the same few widgets, in one file or in two, '
        'for it holds fewer distinct tokens than the floor', () {
      expect(_blocksIn({'a': spacedTextsList()}), isEmpty);
      expect(
        _blocksIn({'a': spacedTextsList(), 'b': spacedTextsList()}),
        isEmpty,
      );
      const noFloor = CloneSettings(
        minTokens: 100,
        minLines: 10,
        minDistinct: 0,
        minShapes: 0,
      );
      expect(
        _blocksIn({
          'a': spacedTextsList(),
          'b': spacedTextsList(),
        }, settings: noFloor),
        anyElement(equals(['a:1-52', 'b:1-52'])),
        reason: 'without the floor',
      );
    });

    test('in code that repeats one short pattern with other names, for it '
        'holds fewer distinct shapes than the floor: a run of calls, and two '
        'classes of the same fields with what copies a value field by '
        'field', () {
      final calls = {
        'a': statementsText(30),
        'b': statementsText(30, name: 'g'),
      };
      final values = {
        'a': valueClassText('UserModel'),
        'b': valueClassText('UserEntity'),
      };
      expect(_blocksIn(calls), isEmpty);
      expect(_blocksIn(values), isEmpty);
      expect(
        _blocksIn(calls, settings: _oneShape),
        isNotEmpty,
        reason: 'without the floor',
      );
      expect(
        _blocksIn(values, settings: _oneShape),
        hasLength(greaterThanOrEqualTo(4)),
        reason: 'without the floor',
      );
    });

    test('in sections of generated code, whose tokens are left out', () {
      expect(
        _blocksIn({
          'a': generatedSectionText(const CardText().text),
          'b': generatedSectionText(const CardText(name: 'other').text),
        }),
        isEmpty,
      );
      expect(
        _blocksIn({
          'a': generatedSectionText(const CardText().text),
          'b': const CardText(name: 'other').text,
        }),
        isEmpty,
      );
    });

    test('across a section of generated code, which parts the code before '
        'it from the code after it', () {
      final texts = {
        'a': cardWithGeneratedSection(const CardText().text),
        'b': const CardText(name: 'other').text,
      };

      expect(_blocksIn(texts), isEmpty);
      expect(
        _blocksIn(
          texts,
          settings: const CloneSettings(
            minTokens: 30,
            minLines: 5,
            minDistinct: 10,
            minShapes: 0,
          ),
        ),
        [
          ['a:1-10', 'b:1-10'],
          ['a:14-24', 'b:11-21'],
        ],
      );
    });

    test('where a copy spans fewer lines than the threshold, and the block '
        'keeps the copies that span enough', () {
      final compact = const CardText(name: 'compact').compact;
      expect(_blocksIn({'a': const CardText().text, 'b': compact}), isEmpty);
      expect(
        _blocksIn({
          'a': const CardText().text,
          'b': compact,
          'c': const CardText(name: 'c').text,
        }),
        [
          ['a:1-21', 'c:1-21'],
        ],
      );
    });

    test('in copies shorter than the threshold of tokens', () {
      expect(
        _blocksIn({
          'a': statementsText(13),
          'b': statementsText(13, name: 'g'),
        }, settings: _oneShape),
        isEmpty,
      );
    });
  });

  group('the blocks', () {
    test('are the same whatever the order of the files, sorted by file and '
        'place', () {
      final texts = {
        'a': statementsText(30),
        'b': statementsText(30, name: 'g'),
        'c': statementsText(15, from: 8, name: 'h'),
        'd': const CardText().text,
        'e': const CardText(name: 'e').text,
      };
      final reversed = Map.fromEntries(texts.entries.toList().reversed);

      expect(_blocksIn(reversed, settings: _oneShape), [
        ['e:1-21', 'd:1-21'],
        ['c:2-16', 'b:10-24', 'a:10-24'],
        ['b:1-32', 'a:1-32'],
      ]);
      expect(_blocksIn(texts, settings: _oneShape), [
        ['a:1-32', 'b:1-32'],
        ['a:10-24', 'b:10-24', 'c:2-16'],
        ['d:1-21', 'e:1-21'],
      ]);
    });

    test('give the tokens of each copy and the length of the run', () {
      final files = TokensOfTexts({
        'a': const CardText().text,
        'b': const CardText(name: 'other').text,
      });
      final [block] = duplicatedBlocksIn(files.tokens, _settings);

      expect(block.length, cardTokens - 2);
      expect(
        [
          for (final copy in block.copies)
            (copy.file, copy.firstToken, copy.lastToken),
        ],
        [(0, 2, cardTokens - 1), (1, 2, cardTokens - 1)],
      );
    });
  });
}
