/// The asset check `missing_asset_variants` on small projects on disk, with
/// files of a few bytes the test writes: which declared images lack a
/// resolution variant they are asked to have, and which variants lack
/// their base file.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

void main() {
  group('missing_asset_variants, under the default variants,', () {
    late Map<String, Object?> result;
    late Map<String, String> messages;

    setUpAll(() async {
      result = await _assets(_application);
      messages = _messagesIn(result);
    });

    test('reports no image that has its base file and both variants asked '
        'for', () {
      expect(messages, isNot(contains('assets/icons/full.png')));
    });

    test('reports an image with its 2.0x variant only once, naming 3.0x', () {
      expect(
        messages['assets/icons/two.png'],
        'The image has no 3.0x variant.',
      );
    });

    test('reports an image with its base file alone once, naming both '
        'variants', () {
      expect(
        messages['assets/icons/alone.png'],
        'The image has no 2.0x and no 3.0x variant.',
      );
    });

    test('reports two variants without their base file in a directory '
        'entry once, at the lower one, naming the base file', () {
      expect(
        messages['assets/icons/2.0x/orphan.png'],
        'The base file `assets/icons/orphan.png` of the 2.0x and 3.0x '
        'variants does not exist.',
      );
      expect(messages, isNot(contains('assets/icons/3.0x/orphan.png')));
    });

    test('reports variants without their base file in a file entry once, at '
        'the lower one', () {
      expect(
        messages['assets/lonely/2.0x/badge.png'],
        'The base file `assets/lonely/badge.png` of the 2.0x and 3.0x '
        'variants does not exist.',
      );
    });

    test('reports a variant outside the set without its base file, and names '
        'the variants asked for that the image lacks too', () {
      expect(
        messages['assets/icons/1.5x/odd.png'],
        'The base file `assets/icons/odd.png` of the 1.5x variant does not '
        'exist, and the image has no 2.0x and no 3.0x variant.',
      );
    });

    test('neither asks for nor reports a variant outside the set beside the '
        'ones asked for', () {
      expect(messages, isNot(contains('assets/icons/extra.png')));
      expect(messages, isNot(contains('assets/icons/1.5x/extra.png')));
    });

    test('never asks a file that is no image for variants, a vector image '
        'among them', () {
      expect(messages, isNot(contains('assets/icons/vector.svg')));
      expect(messages, isNot(contains('assets/icons/data.json')));
    });

    test('asks no image for variants in a directory whose resolution '
        'directories hold none, beside a directory that uses them', () {
      expect(messages, isNot(contains('assets/plain/photo.png')));
      expect(messages, isNot(contains('assets/plain/banner.jpg')));
    });

    test('takes a directory whose name ends with a resolution, such as '
        'sprites_2x/, for a resolution directory', () {
      expect(
        messages['assets/game/ship.png'],
        'The image has no 3.0x variant.',
      );
      expect(
        messages['assets/game/rock.png'],
        'The image has no 2.0x and no 3.0x variant.',
      );
    });

    test('asks for variants an image of a file entry whose directory holds '
        'variants of other images, declared or not', () {
      expect(
        messages['assets/single/logo.png'],
        'The image has no 2.0x and no 3.0x variant.',
      );
    });

    test('places no result in a path that assay.exclude covers, nor in one '
        "that the check's own exclude covers", () {
      expect(
        messages.keys.where(
          (file) =>
              file.startsWith('assets/splash/') ||
              file.startsWith('assets/generated/'),
        ),
        isEmpty,
      );
    });

    test('reports nothing else', () {
      expect(messages, hasLength(8));
    });

    test('gives each result the source assets, the advisory tier, the start '
        'of the file as its place, how to fix it, the same for both kinds '
        'of result, and a fingerprint of the empty line', () {
      final fingerprint = fingerprintsOf([
        (
          rule: 'missing_asset_variants',
          file: 'assets/icons/two.png',
          line: '',
        ),
      ]).single;

      expect(_violationAt(result, 'assets/icons/two.png'), {
        'rule': 'missing_asset_variants',
        'source': 'assets',
        'tier': 'advisory',
        'file': 'assets/icons/two.png',
        'range': {
          'startLine': 1,
          'startColumn': 1,
          'endLine': 1,
          'endColumn': 1,
        },
        'message': 'The image has no 3.0x variant.',
        'howToFix':
            'Add the files the image lacks: each missing variant in its '
            'resolution directory, and the base file, the 1.0x image by whose '
            "path the image is loaded; or add the image's path to the check's "
            'exclude if it is meant for fewer resolutions.',
        'fingerprint': fingerprint.published,
        'baseline': null,
        'inBaseline': false,
        'fixAvailable': false,
      });
      expect(
        _violationAt(result, 'assets/icons/2.0x/orphan.png')['howToFix'],
        MissingAssetVariants.howToFix,
      );
    });

    test('lists among the files of the result the lowest variant of an '
        'image without its base file', () {
      final files = [
        for (final file in jsonObjects(result['files'])) jsonText(file['path']),
      ];

      expect(files, contains('assets/icons/2.0x/orphan.png'));
      expect(files, isNot(contains('assets/icons/3.0x/orphan.png')));
    });
  });

  group('missing_asset_variants', () {
    test('reports nothing in a project that uses no resolution variant, '
        'however many images it declares', () async {
      final result = await _assets(
        _declaring(
          ['assets/', 'assets/photos/', 'assets/icons/home.png'],
          {
            'assets/a.png': 'x',
            'assets/b.jpg': 'x',
            'assets/photos/c.webp': 'x',
            'assets/icons/home.png': 'x',
          },
        ),
      );

      expect(_messagesIn(result), isEmpty);
    });

    test('takes an empty resolution directory, or one that holds no image, '
        'for no use of variants', () async {
      final result = await _assets(
        _declaring(
          ['assets/'],
          {
            'assets/a.png': 'x',
            'assets/2.0x/.gitkeep': '',
            'assets/3.0x/notes.txt': 'x',
          },
        ),
      );

      expect(_messagesIn(result), isEmpty);
    });

    test(
      'asks for the variants the project chooses, and for no other',
      () async {
        final result = await _assets({
          ..._declaring(
            ['assets/'],
            {
              'assets/two.png': 'x',
              'assets/2.0x/two.png': 'x',
              'assets/alone.png': 'x',
              'assets/half.png': 'x',
              'assets/1.5x/half.png': 'x',
            },
          ),
          'analysis_options.yaml':
              'include: ${developmentVariantAddress('strict')}\n'
              '\n'
              'assay:\n'
              '  assets:\n'
              '    missing_asset_variants:\n'
              '      variants: [4x, 1.5x]\n',
        });

        expect(_messagesIn(result), {
          'assets/two.png': 'The image has no 1.5x and no 4.0x variant.',
          'assets/alone.png': 'The image has no 1.5x and no 4.0x variant.',
          'assets/half.png': 'The image has no 4.0x variant.',
        });
      },
    );

    test('asks for no variant under an empty list, and still reports '
        'variants without their base file', () async {
      final result = await _assets({
        ..._declaring(
          ['assets/'],
          {'assets/alone.png': 'x', 'assets/2.0x/orphan.png': 'x'},
        ),
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  assets:\n'
            '    missing_asset_variants: {variants: []}\n',
      });

      expect(_messagesIn(result).keys, ['assets/2.0x/orphan.png']);
    });

    test('takes the files of the extensions the project chooses for images, '
        'and no other', () async {
      final result = await _assets({
        ..._declaring(
          ['assets/'],
          {'assets/a.svg': 'x', 'assets/2.0x/b.svg': 'x', 'assets/c.png': 'x'},
        ),
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  assets:\n'
            '    missing_asset_variants: {image_extensions: [SVG]}\n',
      });

      expect(
        _messagesIn(result).keys,
        unorderedEquals(['assets/a.svg', 'assets/2.0x/b.svg']),
      );
    });

    test('reports nothing when the configuration switches it off', () async {
      final result = await _assets({
        ..._declaring(
          ['assets/'],
          {'assets/alone.png': 'x', 'assets/2.0x/orphan.png': 'x'},
        ),
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  assets:\n'
            '    missing_asset_variants: false\n',
      });

      expect(_messagesIn(result), isEmpty);
      expect(jsonObject(result['assetChecks'])['checks'], [
        {'name': 'missing_asset_variants', 'status': 'off'},
      ]);
    });

    test('reports in a publishable package too', () async {
      final result = await _assets({
        'pubspec.yaml':
            'name: temporary_project\nflutter:\n  assets:\n    - assets/\n',
        'assets/alone.png': 'x',
        'assets/2.0x/other.png': 'x',
      });

      expect(
        _messagesIn(result).keys,
        unorderedEquals(['assets/alone.png', 'assets/2.0x/other.png']),
      );
    });

    test('keeps the fingerprint of an image that gains one of the two '
        'variants it lacked: the same result with a shorter message', () async {
      final before = await _assets(
        _declaring(
          ['assets/'],
          {'assets/a.png': 'x', 'assets/1.5x/b.png': 'x', 'assets/b.png': 'x'},
        ),
      );
      final after = await _assets(
        _declaring(
          ['assets/'],
          {
            'assets/a.png': 'x',
            'assets/2.0x/a.png': 'x',
            'assets/1.5x/b.png': 'x',
            'assets/b.png': 'x',
          },
        ),
      );

      expect(
        _violationAt(after, 'assets/a.png')['fingerprint'],
        _violationAt(before, 'assets/a.png')['fingerprint'],
      );
      expect(
        _messagesIn(before)['assets/a.png'],
        'The image has no 2.0x and no 3.0x variant.',
      );
      expect(
        _messagesIn(after)['assets/a.png'],
        'The image has no 3.0x variant.',
      );
    });
  });
}

/// An application marked `publish_to: none` with images that have every
/// variant asked for, some, none, or no base file, in directories that use
/// resolution variants and in one that does not, and in excluded paths.
final Map<String, String> _application = {
  ..._declaring(
    [
      'assets/icons/',
      'assets/plain/',
      'assets/game/',
      'assets/lonely/badge.png',
      'assets/single/logo.png',
      'assets/splash/',
      'assets/generated/',
    ],
    {
      'assets/icons/full.png': 'x',
      'assets/icons/2.0x/full.png': 'x',
      'assets/icons/3.0x/full.png': 'x',
      'assets/icons/two.png': 'x',
      'assets/icons/2.0x/two.png': 'x',
      'assets/icons/alone.png': 'x',
      'assets/icons/extra.png': 'x',
      'assets/icons/1.5x/extra.png': 'x',
      'assets/icons/2.0x/extra.png': 'x',
      'assets/icons/3.0x/extra.png': 'x',
      'assets/icons/2.0x/orphan.png': 'x',
      'assets/icons/3.0x/orphan.png': 'x',
      'assets/icons/1.5x/odd.png': 'x',
      'assets/icons/vector.svg': 'x',
      'assets/icons/data.json': 'x',
      'assets/plain/photo.png': 'x',
      'assets/plain/banner.jpg': 'x',
      'assets/game/ship.png': 'x',
      'assets/game/sprites_2x/ship.png': 'x',
      'assets/game/rock.png': 'x',
      'assets/lonely/2.0x/badge.png': 'x',
      'assets/lonely/3.0x/badge.png': 'x',
      'assets/single/logo.png': 'x',
      'assets/single/2.0x/other.png': 'x',
      'assets/splash/screen.png': 'x',
      'assets/splash/2.0x/other.png': 'x',
      'assets/generated/icon.png': 'x',
      'assets/generated/2.0x/other.png': 'x',
    },
  ),
  'analysis_options.yaml':
      '''
include: ${developmentVariantAddress('strict')}

assay:
  exclude:
    - assets/generated/**
  assets:
    missing_asset_variants:
      exclude: ["assets/splash/**"]
''',
};

/// The files of a package marked `publish_to: none` whose
/// `flutter: assets:` list holds [entries], with each file of [files] at
/// its path.
Map<String, String> _declaring(
  List<String> entries,
  Map<String, String> files,
) => {
  'pubspec.yaml':
      'name: temporary_project\npublish_to: none\nflutter:\n  assets:\n'
      '${[for (final entry in entries) '    - $entry\n'].join()}',
  ...files,
};

/// The JSON result of `assets` in a project made of [files]; with the
/// development variant of `strict` as its options unless they hold some.
Future<Map<String, Object?>> _assets(Map<String, String> files) async {
  final project = await temporaryProject({
    'analysis_options.yaml':
        'include: ${developmentVariantAddress('strict')}\n',
    ...files,
  });
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay([
    'assets',
    'missing_asset_variants',
    '--reporter',
    'json',
  ], CommandEnvironment(workingDirectory: project, out: out, err: err));
  expect(exitCode, 0, reason: '$err');
  return jsonObject(jsonDecode('$out'));
}

/// The message of each result of `missing_asset_variants` in [result], by
/// the file it is placed at.
Map<String, String> _messagesIn(Map<String, Object?> result) => {
  for (final violation in jsonObjects(result['violations']))
    if (violation['rule'] == 'missing_asset_variants')
      jsonText(violation['file']): jsonText(violation['message']),
};

/// The violation of `missing_asset_variants` at [file] in [result].
Map<String, Object?> _violationAt(Map<String, Object?> result, String file) =>
    jsonObjects(result['violations']).firstWhere(
      (violation) =>
          violation['rule'] == 'missing_asset_variants' &&
          violation['file'] == file,
    );
