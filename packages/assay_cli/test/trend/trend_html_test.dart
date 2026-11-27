/// The trend page in HTML, of records written by hand: that it needs
/// nothing beside itself, its head, its cards, its tables of the events and
/// of every point, the text of the records it shows, and its style.
library;

import 'dart:convert';

import 'package:assay_cli/src/reporters/console_page.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/html_style.dart';
import 'package:assay_cli/src/snapshot/snapshot_file.dart';
import 'package:assay_cli/src/trend/snapshots_passed_by.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_console.dart';
import 'package:assay_cli/src/trend/trend_series.dart';
import 'package:assay_cli/src/trend/trend_style.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/markup.dart';
import '../support/snapshots.dart';
import '../support/trend_pages.dart';

/// The console form of the trend of three commits, in the plain form.
final String _console = const TrendConsole(
  ConsolePage(ConsoleStyle.plain),
).report(threeCommits);

void main() {
  group('The trend page', () {
    final page = pageOf(threeCommits);

    test('is one page of well-formed markup that names no outside address, '
        'holds no script and lets only its own style sheet apply, by its '
        'hash', () {
      expect(markupProblems(page), isEmpty);
      expect(page, startsWith('<!DOCTYPE html>\n<html lang="en">\n'));
      expect(page, endsWith('</html>\n'));
      expect(outsideAddresses(page), isEmpty);
      expect(page, isNot(contains('<script')));
      expect(page, isNot(contains(' style="')));
      expect(countIn(page, '<style>'), 1);
      expect(
        between(page, '<style>', '</style>'),
        '<style>$trendStyle</style>',
      );
      final hash = base64.encode(sha256.convert(utf8.encode(trendStyle)).bytes);
      expect(
        page,
        contains(
          '<meta http-equiv="Content-Security-Policy" content="'
          "default-src 'none'; style-src 'sha256-$hash'; base-uri 'none'; "
          "form-action 'none'\">",
        ),
      );
    });

    test('heads the trend: the package, the branches, the points with their '
        'days, the snapshots, the files passed by, and the versions and the '
        'configuration of the last point', () {
      final head = textOf(between(page, '<header>', '</header>'));

      expect(page, contains('<title>assay trend: gift_list</title>'));
      expect(head, contains('package gift_list'));
      expect(head, contains('on main'));
      expect(head, contains('3 points from 2026-11-02 to 2026-11-26'));
      expect(head, contains('6 snapshots'));
      expect(head, contains('1 file skipped'));
      expect(
        head,
        contains(
          'At the last point: assay 0.1.0, assay_lints 0.1.0, preset '
          'strict, 147 rules on',
        ),
      );
    });

    test('says in the head what the reading passed by: the records of '
        'another package and of a newer version, counted, and each that '
        'this version does not read, its text written so that it starts no '
        'markup', () {
      final passedBy = pageOf(
        Trend.of(
          snapshotsOf([gateRecord('1a2b3c4', 2)]),
          passedBy: SnapshotsPassedBy(
            otherPackages: const {'gift</b>list': 2},
            refused: const [
              SnapshotFileException(
                'Line 2 of the file `<b>x.jsonl` holds no snapshot that this '
                'version of assay reads: it is not JSON.',
              ),
              SnapshotFileException(
                'The file `y.json` holds no snapshot that this version of '
                'assay reads: it is of `assay.snapshot/2`.',
                newerSchema: 'assay.snapshot/2',
              ),
            ],
          ),
        ),
      );

      expect(markupProblems(passedBy), isEmpty);
      expect(passedBy, isNot(contains('<b>x.jsonl')));
      final head = textOf(between(passedBy, '<header>', '</header>'));
      expect(head, contains('4 passed by'));
      expect(
        head,
        contains(
          'Passed by: 2 snapshots of the package gift</b>list and 1 snapshot '
          'of a newer version (assay.snapshot/2), which a later version of '
          'assay reads.',
        ),
      );
      expect(
        head,
        contains(
          'Passed by: Line 2 of the file `<b>x.jsonl` holds no snapshot that '
          'this version of assay reads: it is not JSON.',
        ),
      );
      expect(head, isNot(contains('The file `y.json`')));
    });

    test('gives the latest value of each series with how it moved since the '
        'first point, as the console form gives them', () {
      final lines = rowsOfBox(
        _console,
        'From the first point to the last',
      ).skip(2);
      final row = RegExp(r'^(.+?)  +(\S+)  +(\S+)(?:  (.+))?$');

      expect(lines, hasLength(TrendSeries.all.length));
      for (final line in lines) {
        final match = row.firstMatch(line);
        expect(match, isNotNull, reason: line);
        final [label, before, after, change] = [
          for (var group = 1; group <= 4; group++) match?.group(group),
        ];
        final card = cardIn(page, label ?? '');
        expect(card, contains('$label\n$after'), reason: line);
        expect(card, contains('$before at 2026-11-02 1a2b3c4'), reason: line);
        expect(card, contains('at 2026-11-26 9f8e7d6'), reason: line);
        if (change != null) expect(card, contains(change), reason: line);
      }
    });

    test('says on the card of a series of one point, and of one no point '
        'holds, what there is', () {
      final one = pageOfRecords([gateRecord('1a2b3c4', 2)]);

      expect(cardIn(one, 'Line coverage'), contains('the only point'));
      expect(
        cardIn(one, 'Mean cognitive complexity'),
        contains('–\nno point holds it'),
      );
    });

    test('sets every point in a table with the numbers of the console '
        'form, and a dash where a point holds no value', () {
      final consoleRows = [
        for (final row in rowsOfBox(_console, 'Points'))
          if (row.startsWith('2026-11-')) row.split(RegExp(' +')),
      ];
      final rows = textsOf(rowsOf(page, 'points'));

      expect(rows.keys, [0, 1, 2]);
      expect([
        for (final cells in rows.values)
          [
            for (final column in [0, 1, 2, 3, 4, 5, 7, 8]) cells[column],
          ],
      ], consoleRows);
      expect(rows[2], [
        '2026-11-26',
        '9f8e7d6',
        'fail',
        '14',
        '43',
        '55',
        '15',
        '74.2%',
        '2.6%',
        '1',
        '3',
        '0',
        '0',
        '0',
        '0',
        '2.0',
      ]);
      final headings = textOf(
        between(page, '<table data-table="points">', '</thead>'),
      );
      for (final series in TrendSeries.all) {
        expect(headings, contains(series.label));
      }
      final gaps = textsOf(
        rowsOf(pageOfRecords([metricsRecord('1a2b3c4', 2)]), 'points'),
      );
      expect(gaps[0]?.sublist(2, 9), List.filled(7, '–'));
    });

    test('names the branch of each point where they were taken on more than '
        'one', () {
      final rows = textsOf(
        rowsOf(
          pageOfRecords([
            gateRecord('1a2b3c4', 2),
            gateRecord('4c3b2a1', 3, {
              'commit': {'branch': 'release'},
            }),
          ]),
          'points',
        ),
      );

      expect(
        [for (final cells in rows.values) cells.sublist(0, 4)],
        [
          ['2026-11-02', '1a2b3c4', 'main', 'pass'],
          ['2026-11-03', '4c3b2a1', 'release', 'pass'],
        ],
      );
    });

    test('lists every event with the day and the commit of its point', () {
      final rows = textsOf(rowsOf(page, 'events'));

      expect(textOf(between(page, '<h2>Events', '</h2>')), 'Events (6)');
      expect(rows, hasLength(6));
      expect(rows[0], [
        '2026-11-15',
        '4c3b2a1',
        'The preset changed: recommended → strict.',
      ]);
      expect(rows[5], [
        '2026-11-26',
        '9f8e7d6',
        'The condition on coverage overall (at least 75%) failed; it passed '
            'at 4c3b2a1.',
      ]);
      expect(
        pageOfRecords([gateRecord('1a2b3c4', 2), gateRecord('4c3b2a1', 3)]),
        contains('<p class="empty">No events</p>'),
      );
      expect(
        pageOfRecords([gateRecord('1a2b3c4', 2)]),
        contains('<p class="empty">One point: nothing to compare.</p>'),
      );
    });

    test('writes every text of the records so that none of it starts '
        'markup, and each character a terminal acts on as it is seen', () {
      final hostile = pageOfRecords([
        gateRecord('<svg onload=x>', 2, {
          'package': 'gift</title><script>alert(1)</script>',
          'commit': {'branch': 'main"><img src=x>\x1B[2J'},
          'configuration': {'preset': '</style><b>strict'},
          'versions': {'assay': '0.1.0<!--', 'assayLints': '&amp;'},
        }),
        gateRecord('4c3b2a1', 3),
      ]);

      expect(markupProblems(hostile), isEmpty);
      expect(outsideAddresses(hostile), isEmpty);
      for (final markup in [
        '<script',
        '<img',
        '</style><b>',
        '<svg on',
        '<!--',
      ]) {
        expect(hostile, isNot(contains(markup)));
      }
      expect(hostile, isNot(contains('\x1B')));
      final head = textOf(between(hostile, '<header>', '</header>'));
      expect(head, contains('gift</title><script>alert(1)</script>'));
      expect(head, contains(r'main"><img src=x>\x1B[2J'));
      expect(
        textOf(between(hostile, '<table data-table="events">', '</table>')),
        contains('The preset changed: </style><b>strict → strict.'),
      );
      expect(textsOf(rowsOf(hostile, 'points'))[0]?[1], '<svg on');
    });

    test('follows the light or dark setting of the system with the colours '
        'of the metric page, and fits a phone-width window', () {
      expect(trendStyle, startsWith(htmlColourTokens));
      expect(htmlStyle, startsWith(htmlColourTokens));
      expect(htmlColourTokens, contains('@media (prefers-color-scheme: dark)'));
      expect(trendStyle, contains('@media (max-width: 600px)'));
      expect(trendStyle, contains('figure.chart svg {'));
      expect(
        page,
        contains('<meta name="viewport" content="width=device-width'),
      );
      expect(page, contains('<meta name="color-scheme" content="light dark">'));
    });
  });
}
