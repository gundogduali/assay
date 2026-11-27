/// A result whose place is a file that is not Dart source, such as an
/// image or a JSON file, in every reporter that shows violations: the
/// result of an asset check, which is of the file as a whole and has no
/// line. Each format shows it by its own rule for a place without a line.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_inputs.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/results.dart';
import '../support/sarif_structure.dart';
import '../support/violations.dart';

/// A result with an advisory result of an asset check at an image and one
/// at a JSON file, beside an advisory violation of Dart source.
final AssayResult _result = ResultParts(
  files: [
    judged('assets/data.json'),
    judged('assets/logo.png'),
    judged('lib/a.dart'),
  ],
  violations: [
    assetResultAt('assets/data.json'),
    assetResultAt(
      'assets/logo.png',
      of: const Reported.asset(
        rule: 'oversized_assets',
        message: 'The 1.0x image is 612 kB, over its limit of 500 kB.',
        howToFix: 'Compress the image.',
      ),
    ),
    advisoryIn('lib/a.dart'),
  ],
).result;

void main() {
  group('a result of an asset check, whose file is not Dart source,', () {
    test('is a row without a line and a column, with a dash in their '
        'place, under its file in the console report for a terminal', () {
      const onTerminal = ConsoleReporter(
        style: ConsoleStyle.terminalWithoutColour,
      );

      final text = onTerminal.report(_result);

      expect(rowsOfBox(text, 'Violations'), [
        '   Line  Rule                 Tier',
        '   ───────────────────────────────────',
        'assets/data.json  1 violation',
        '!  —     unused_assets        advisory',
        '',
        'assets/logo.png  1 violation',
        '!  —     oversized_assets     advisory',
        '',
        'lib/a.dart  1 violation',
        '!  40:1  max_function_length  advisory',
      ]);
      expect(rowsOfBox(text, 'Rules').skip(2).take(3), [
        'unused_assets        advisory      1',
        '  No Dart source of the project names the asset.',
        '  → Delete the file.',
      ]);
      expect(rowsOfBox(text, '✓ PASS'), [
        '0 blocking · 3 advisory · 3 of 3 files',
      ]);
      expect(
        withoutColour(
          const ConsoleReporter(style: ConsoleStyle.terminal).report(_result),
        ),
        onTerminal.report(_result),
      );
    });

    test('is the same row in the plain form, for what is not a terminal, '
        'and its message stands below the name where the row carries '
        'it', () {
      final [first, second] = [
        for (final file in ['assets/a.png', 'assets/b.png'])
          assetResultAt(
            file,
            of: Reported.asset(
              rule: 'missing_asset_variants',
              message: 'The image $file has no 3.0x variant.',
            ),
          ),
      ];

      expect(
        rowsOfBox(
          const ConsoleReporter().report(_result),
          'Violations',
        ).skip(2),
        [
          'assets/data.json  1 violation',
          '!  -     unused_assets        advisory',
          '',
          'assets/logo.png  1 violation',
          '!  -     oversized_assets     advisory',
          '',
          'lib/a.dart  1 violation',
          '!  40:1  max_function_length  advisory',
        ],
      );
      expect(
        rowsOfBox(
          const ConsoleReporter().report(
            ResultParts(violations: [first, second]).result,
          ),
          'Violations',
        ).skip(2),
        [
          'assets/a.png  1 violation',
          '!  -     missing_asset_variants  advisory',
          '         The image assets/a.png has no 3.0x variant.',
          '',
          'assets/b.png  1 violation',
          '!  -     missing_asset_variants  advisory',
          '         The image assets/b.png has no 3.0x variant.',
        ],
      );
    });

    test('is written by the JSON reporter with the source assets and the '
        'empty range at the start of its file, which the result schema '
        'reads as the file as a whole', () {
      final written = jsonObject(
        jsonDecode(const JsonReporter().report(_result)),
      );

      expect(mismatches(written, readResultSchema()), isEmpty);
      expect(jsonObjects(written['violations']).first, {
        'rule': 'unused_assets',
        'source': 'assets',
        'tier': 'advisory',
        'file': 'assets/data.json',
        'range': {
          'startLine': 1,
          'startColumn': 1,
          'endLine': 1,
          'endColumn': 1,
        },
        'message': 'No Dart source of the project names the asset.',
        'howToFix': 'Delete the file.',
        'fingerprint': assetResultAt('assets/data.json').fingerprint.published,
        'baseline': null,
        'inBaseline': false,
        'fixAvailable': false,
      });
    });

    test('has a SARIF location with its file and a region of its first line '
        'alone, which GitHub code scanning takes, while a violation of Dart '
        'source keeps its region', () {
      final written = jsonObject(
        jsonDecode(const SarifReporter().report(_result)),
      );
      final run = jsonObject(jsonList(written['runs']).single);

      expect(sarifMismatches(written), isEmpty);
      expect(
        [
          for (final result in jsonObjects(run['results']))
            jsonList(result['locations']).single,
        ],
        [
          {
            'physicalLocation': {
              'artifactLocation': {
                'uri': 'assets/data.json',
                'uriBaseId': '%SRCROOT%',
              },
              'region': {'startLine': 1},
            },
          },
          {
            'physicalLocation': {
              'artifactLocation': {
                'uri': 'assets/logo.png',
                'uriBaseId': '%SRCROOT%',
              },
              'region': {'startLine': 1},
            },
          },
          {
            'physicalLocation': {
              'artifactLocation': {
                'uri': 'lib/a.dart',
                'uriBaseId': '%SRCROOT%',
              },
              'region': {
                'startLine': 40,
                'startColumn': 1,
                'endLine': 40,
                'endColumn': 8,
              },
            },
          },
        ],
      );
    });

    test('is refused by the check of the structure of a SARIF document when '
        'its region is more than its first line, or when it has none', () {
      final written = jsonObject(
        jsonDecode(const SarifReporter().report(_result)),
      );
      final run = jsonObject(jsonList(written['runs']).single);
      final location = jsonObject(
        jsonList(jsonObjects(run['results']).first['locations']).single,
      );
      jsonObject(location['physicalLocation'])['region'] = {
        'startLine': 1,
        'startColumn': 1,
        'endLine': 1,
        'endColumn': 1,
      };

      final withColumns = sarifMismatches(written);
      jsonObject(location['physicalLocation']).remove('region');
      final withNone = sarifMismatches(written);

      expect(withColumns, [
        r'$.runs[0].results[0].locations[0].physicalLocation.region: is not '
            'the first line alone, and a result of an asset check is of the '
            'whole file',
      ]);
      expect(withNone, [
        r'$.runs[0].results[0].locations[0].physicalLocation: has no '
            '`region`',
      ]);
    });

    test('is a workflow annotation of GitHub on its file with no line and '
        'no column, which the platform shows on the file', () {
      expect(const GithubReporter().report(_result), '''
::notice file=assets/data.json,title=unused_assets::No Dart source of the project names the asset.%0ADelete the file.
::notice file=assets/logo.png,title=oversized_assets::The 1.0x image is 612 kB, over its limit of 500 kB.%0ACompress the image.
::notice file=lib/a.dart,line=40,col=1,title=max_function_length::The function is 72 lines long; the limit is 60.%0ASplit the function.
ok PASS  0 blocking * 3 advisory * 3 of 3 files
''');
    });

    test('is an entry of the GitLab code quality report on line 1 of its '
        'file, since the format asks every entry for a line', () {
      final entries =
          (jsonDecode(const GitlabReporter().report(_result)) as List)
              .cast<Map<String, Object?>>();

      expect(
        [for (final entry in entries) entry['location']],
        [
          {
            'path': 'assets/data.json',
            'lines': {'begin': 1},
          },
          {
            'path': 'assets/logo.png',
            'lines': {'begin': 1},
          },
          {
            'path': 'lib/a.dart',
            'lines': {'begin': 40},
          },
        ],
      );
    });
  });
}
