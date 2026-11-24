/// The asset check `oversized_assets` on small projects on disk, with
/// files the test writes at a given size: which declared images are larger
/// than the limit for their resolution.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

void main() {
  group('oversized_assets, under the default limits,', () {
    late Map<String, Object?> result;
    late Set<String> oversized;

    setUpAll(() async {
      result = await _assets(_application);
      oversized = _oversizedIn(result);
    });

    test('reports an image one byte over the limit, and none exactly at it '
        'or under it', () {
      expect(oversized, contains('assets/over.png'));
      expect(oversized, isNot(contains('assets/at.png')));
      expect(oversized, isNot(contains('assets/under.png')));
    });

    test('judges a file of each extension of the default list, compared '
        'without regard to case, and no other file however large', () {
      expect(
        oversized.where((file) => file.startsWith('assets/kinds/')),
        unorderedEquals([
          for (final kind in ['bmp', 'gif', 'jpeg', 'jpg', 'webp', 'wbmp'])
            'assets/kinds/image.$kind',
          'assets/kinds/LOUD.PNG',
        ]),
      );
    });

    test('judges each variant on its own, against the limit of its '
        'resolution, beside a base under its own', () {
      expect(oversized, contains('assets/icons/2.0x/icon.png'));
      expect(oversized, isNot(contains('assets/icons/3.0x/icon.png')));
      expect(oversized, isNot(contains('assets/icons/icon.png')));
    });

    test('gives a resolution the limits do not name the limit of the '
        'nearest lower one', () {
      expect(oversized, contains('assets/icons/1.5x/icon.png'));
      expect(oversized, contains('assets/icons/4.0x/icon.png'));
      expect(oversized, isNot(contains('assets/icons/4.0x/small.png')));
    });

    test('judges a variant without its base', () {
      expect(oversized, contains('assets/icons/3.0x/lonely.png'));
    });

    test('places no result in a path that assay.exclude covers, nor in one '
        "that the check's own exclude covers", () {
      expect(oversized, isNot(contains('assets/drafts/big.png')));
      expect(oversized, isNot(contains('assets/generated/big.png')));
    });

    test('reports nothing else', () {
      expect(oversized, hasLength(12));
    });

    test('gives each result the source assets, the advisory tier, the start '
        'of the file as its place, a message that names its size, its '
        'resolution and its limit in kilobytes, how to fix it and a '
        'fingerprint of the empty line', () {
      final fingerprint = fingerprintsOf([
        (rule: 'oversized_assets', file: 'assets/over.png', line: ''),
      ]).single;

      expect(_violationAt(result, 'assets/over.png'), {
        'rule': 'oversized_assets',
        'source': 'assets',
        'tier': 'advisory',
        'file': 'assets/over.png',
        'range': {
          'startLine': 1,
          'startColumn': 1,
          'endLine': 1,
          'endColumn': 1,
        },
        'message': 'The 1.0x image is 500.001 kB, over its limit of 500 kB.',
        'howToFix':
            'Compress the image or store it in a smaller format; if it must '
            'stay this large, raise max_kb for its resolution or add its path '
            "to the check's exclude.",
        'fingerprint': fingerprint.published,
        'baseline': null,
        'inBaseline': false,
        'fixAvailable': false,
      });
    });

    test('says of a limit taken from a lower resolution which one it is, and '
        'names the size of a variant', () {
      expect(
        _violationAt(result, 'assets/icons/1.5x/icon.png')['message'],
        'The 1.5x image is 500.001 kB, over its limit of 500 kB, the one of '
        '1.0x.',
      );
      expect(
        _violationAt(result, 'assets/icons/2.0x/icon.png')['message'],
        'The 2.0x image is 1000.001 kB, over its limit of 1000 kB.',
      );
    });

    test('lists among the files of the result the variant a result is '
        'placed at, after the base file of its asset', () {
      final files = [
        for (final file in jsonObjects(result['files'])) jsonText(file['path']),
      ];

      expect(files.where((file) => file.contains('/icon.png')), [
        'assets/icons/icon.png',
        'assets/icons/1.5x/icon.png',
        'assets/icons/2.0x/icon.png',
        'assets/icons/4.0x/icon.png',
      ]);
      expect(files, contains('assets/icons/3.0x/lonely.png'));
    });
  });

  group('oversized_assets', () {
    test('judges by the limits the project chooses, each in place of the '
        "default's for its resolution, and by the default's for the "
        'resolutions the project does not name', () async {
      final result = await _assets({
        ..._images({
          'assets/a.png': 100001,
          'assets/b.png': 100000,
          'assets/2.0x/b.png': 200000,
          'assets/3.0x/b.png': 1500001,
          'assets/3.0x/c.png': 1500000,
          'assets/4.0x/b.png': 1500001,
        }),
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  assets:\n'
            '    oversized_assets:\n'
            '      max_kb: {1.0x: 100, 2x: 200}\n',
      });

      expect(_oversizedIn(result), {
        'assets/a.png',
        'assets/3.0x/b.png',
        'assets/4.0x/b.png',
      });
      expect(
        _violationAt(result, 'assets/4.0x/b.png')['message'],
        'The 4.0x image is 1500.001 kB, over its limit of 1500 kB, the one '
        'of 3.0x.',
      );
    });

    test('judges the files of the extensions the project chooses, and no '
        'other', () async {
      final result = await _assets({
        ..._images({'assets/a.png': 600000, 'assets/b.SVG': 600000}),
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  assets:\n'
            '    oversized_assets: {image_extensions: [svg]}\n',
      });

      expect(_oversizedIn(result), {'assets/b.SVG'});
    });

    test('reports nothing when the configuration switches it off', () async {
      final result = await _assets({
        ..._images({'assets/a.png': 600000}),
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  assets:\n'
            '    oversized_assets: false\n',
      });

      expect(_oversizedIn(result), isEmpty);
      expect(jsonObject(result['assetChecks'])['checks'], [
        {'name': 'unused_assets', 'status': 'ran'},
        {'name': 'oversized_assets', 'status': 'off'},
        {'name': 'missing_asset_variants', 'status': 'ran'},
      ]);
    });

    test('reports in a publishable package too', () async {
      final result = await _assets({
        ..._images({'assets/a.png': 600000}),
        'pubspec.yaml':
            'name: temporary_project\nflutter:\n  assets:\n    - assets/\n',
      });

      expect(_oversizedIn(result), {'assets/a.png'});
    });

    test('keeps the fingerprint of a file whose size changes and stays over '
        'the limit', () async {
      final before = await _assets(_images({'assets/a.png': 600000}));
      final after = await _assets(_images({'assets/a.png': 700000}));

      expect(
        _violationAt(after, 'assets/a.png')['fingerprint'],
        _violationAt(before, 'assets/a.png')['fingerprint'],
      );
      expect(
        _violationAt(after, 'assets/a.png')['message'],
        isNot(_violationAt(before, 'assets/a.png')['message']),
      );
    });
  });
}

/// An application marked `publish_to: none` with images on each side of
/// the limits, of each kind, in each resolution, and in excluded paths.
final Map<String, String> _application = {
  ..._images({
    'assets/under.png': 499999,
    'assets/at.png': 500000,
    'assets/over.png': 500001,
    for (final kind in ['bmp', 'gif', 'jpeg', 'jpg', 'webp', 'wbmp'])
      'assets/kinds/image.$kind': 500001,
    'assets/kinds/LOUD.PNG': 500001,
    'assets/kinds/vector.svg': 500001,
    'assets/kinds/clip.mp4': 5000000,
    'assets/kinds/data.json': 2000000,
    'assets/icons/icon.png': 100,
    'assets/icons/1.5x/icon.png': 500001,
    'assets/icons/2.0x/icon.png': 1000001,
    'assets/icons/3.0x/icon.png': 1500000,
    'assets/icons/4.0x/icon.png': 1500001,
    'assets/icons/small.png': 100,
    'assets/icons/4.0x/small.png': 1500000,
    'assets/icons/3.0x/lonely.png': 1500001,
    'assets/drafts/big.png': 900000,
    'assets/generated/big.png': 900000,
  }),
  'pubspec.yaml': '''
name: temporary_project
publish_to: none
flutter:
  assets:
    - assets/
    - assets/kinds/
    - assets/icons/
    - assets/drafts/
    - assets/generated/
''',
  'analysis_options.yaml':
      '''
include: ${developmentVariantAddress('strict')}

assay:
  exclude:
    - assets/generated/**
  assets:
    oversized_assets:
      exclude: ["assets/drafts/**"]
''',
};

/// The files of a package marked `publish_to: none` that declares the
/// directory `assets/` and its resolution directories, each file of
/// [sizes] at its path, of that many bytes.
Map<String, String> _images(Map<String, int> sizes) => {
  'pubspec.yaml':
      'name: temporary_project\npublish_to: none\nflutter:\n  assets:\n'
      '    - assets/\n',
  for (final MapEntry(key: path, value: size) in sizes.entries)
    path: 'x' * size,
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
    '--reporter',
    'json',
  ], CommandEnvironment(workingDirectory: project, out: out, err: err));
  expect(exitCode, 0, reason: '$err');
  return jsonObject(jsonDecode('$out'));
}

/// The files that `oversized_assets` reports in [result].
Set<String> _oversizedIn(Map<String, Object?> result) => {
  for (final violation in jsonObjects(result['violations']))
    if (violation['rule'] == 'oversized_assets') jsonText(violation['file']),
};

/// The violation of `oversized_assets` at [file] in [result].
Map<String, Object?> _violationAt(Map<String, Object?> result, String file) =>
    jsonObjects(result['violations']).firstWhere(
      (violation) =>
          violation['rule'] == 'oversized_assets' && violation['file'] == file,
    );
