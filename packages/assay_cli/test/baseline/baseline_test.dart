import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/baselines.dart';

void main() {
  group('the text of a baseline', () {
    test('is one JSON document with the schema, the growth records and the '
        'entries, one record and one entry to a line', () {
      final baseline = Baseline(
        growth: [
          BaselineGrowthRecord(
            seq: 1,
            at: DateTime.utc(2026, 11, 20, 12),
            added: 2,
          ),
        ],
        entries: [
          BaselineEntry(
            fingerprint: Fingerprint(
              rule: 'avoid_dynamic',
              file: 'lib/a.dart',
              lineDigest: 'd1',
              ordinal: 0,
            ),
            addedIn: 1,
          ),
          BaselineEntry(
            fingerprint: Fingerprint(
              rule: 'avoid_dynamic',
              file: 'lib/a.dart',
              lineDigest: 'd1',
              ordinal: 1,
            ),
            addedIn: 1,
          ),
        ],
      );

      expect(baseline.toText(), '''
{
  "schema": "assay.baseline/1",
  "growth": [
    {"seq": 1, "at": "2026-11-20T12:00:00Z", "added": 2}
  ],
  "entries": [
    {"fingerprint": "${publishedOf('avoid_dynamic', 'lib/a.dart', 'd1', 0)}", "rule": "avoid_dynamic", "file": "lib/a.dart", "lineDigest": "d1", "ordinal": 0, "addedIn": 1},
    {"fingerprint": "${publishedOf('avoid_dynamic', 'lib/a.dart', 'd1', 1)}", "rule": "avoid_dynamic", "file": "lib/a.dart", "lineDigest": "d1", "ordinal": 1, "addedIn": 1}
  ]
}
''');
    });

    test('of a baseline with nothing in it has two empty lists', () {
      expect(Baseline.empty.toText(), '''
{
  "schema": "assay.baseline/1",
  "growth": [],
  "entries": []
}
''');
    });

    test('has the entries sorted by file, rule, digest and ordinal, '
        'whatever order they were given in', () {
      final sorted = [
        entryOf(file: 'lib/a.dart', rule: 'avoid_dynamic', digest: 'd1'),
        entryOf(
          file: 'lib/a.dart',
          rule: 'avoid_dynamic',
          digest: 'd1',
          ordinal: 1,
        ),
        entryOf(
          file: 'lib/a.dart',
          rule: 'avoid_dynamic',
          digest: 'd1',
          ordinal: 10,
        ),
        entryOf(file: 'lib/a.dart', rule: 'avoid_dynamic', digest: 'd2'),
        entryOf(file: 'lib/a.dart', rule: 'max_file_length', digest: 'd0'),
        entryOf(file: 'lib/b.dart', rule: 'avoid_dynamic', digest: 'd0'),
      ];

      final shuffled = Baseline(
        entries: [
          sorted[3],
          sorted[5],
          sorted[2],
          sorted[0],
          sorted[4],
          sorted[1],
        ],
      );

      expect(shuffled.entries, sorted);
      expect(shuffled.toText(), Baseline(entries: sorted).toText());
    });

    test('is the same for the same content, and holds no time outside the '
        'growth records', () {
      Baseline build() => Baseline(
        growth: [
          BaselineGrowthRecord(
            seq: 2,
            at: DateTime.utc(2026, 11, 22, 9, 30),
            added: 1,
          ),
          BaselineGrowthRecord(
            seq: 1,
            at: DateTime.utc(2026, 11, 20, 12),
            added: 1,
          ),
        ],
        entries: [
          entryOf(file: 'lib/b.dart', addedIn: 2),
          entryOf(file: 'lib/a.dart', addedIn: 1),
        ],
      );

      final text = build().toText();

      expect(build().toText(), text);
      expect(RegExp(r'\d{4}-\d{2}-\d{2}').allMatches(text).map((m) => m[0]), [
        '2026-11-20',
        '2026-11-22',
      ]);
    });

    test('writes the time of a growth record in UTC, to the second', () {
      final baseline = Baseline(
        growth: [
          BaselineGrowthRecord(
            seq: 1,
            at: DateTime.parse('2026-11-20T14:00:07.123456+02:00'),
            added: 0,
          ),
        ],
      );

      expect(baseline.toText(), contains('"at": "2026-11-20T12:00:07Z"'));
    });

    test('writes an entry without a stamp with no growth record', () {
      final baseline = Baseline(entries: [entryOf(file: 'lib/a.dart')]);

      expect(baseline.toText(), contains('"ordinal": 0, "addedIn": null}'));
    });
  });

  group('reading the text of a baseline', () {
    test('gives back what was written: the growth records, the entries and '
        'their fingerprints', () {
      final written = Baseline(
        growth: [
          BaselineGrowthRecord(
            seq: 1,
            at: DateTime.utc(2026, 11, 20, 12),
            added: 2,
          ),
          BaselineGrowthRecord(
            seq: 2,
            at: DateTime.utc(2026, 11, 22, 9, 30),
            added: 1,
          ),
        ],
        entries: [
          entryOf(file: 'lib/a.dart', addedIn: 1),
          entryOf(file: 'lib/a.dart', ordinal: 1, addedIn: 1),
          entryOf(file: 'lib/b.dart', rule: 'max_file_length', addedIn: 2),
        ],
      );

      final read = Baseline.parse(written.toText());

      expect(read.entries, written.entries);
      expect(read.size, 3);
      expect(read.fingerprints, {
        for (final entry in written.entries) entry.fingerprint,
      });
      expect(
        [
          for (final record in read.growth)
            (record.seq, record.at, record.added),
        ],
        [
          (1, DateTime.utc(2026, 11, 20, 12), 2),
          (2, DateTime.utc(2026, 11, 22, 9, 30), 1),
        ],
      );
      expect(read.lastGrowthRecord?.seq, 2);
      expect(read.toText(), written.toText());
    });

    test('takes the shape the spec gives, however it is laid out', () {
      final published = publishedOf('avoid_dynamic', 'lib/a.dart', 'd1', 0);

      final read = Baseline.parse('''
{"schema": "assay.baseline/1",
 "growth": [{"seq": 1, "at": "2026-11-20T12:00:00Z", "added": 132}],
 "entries": [{"fingerprint": "$published", "rule": "avoid_dynamic",
              "file": "lib/a.dart", "lineDigest": "d1", "ordinal": 0,
              "addedIn": 1}]}
''');

      expect(read.entries.single.rule, 'avoid_dynamic');
      expect(read.entries.single.file, 'lib/a.dart');
      expect(read.entries.single.fingerprint.lineDigest, 'd1');
      expect(read.entries.single.fingerprint.ordinal, 0);
      expect(read.entries.single.fingerprint.published, published);
      expect(read.entries.single.addedIn, 1);
      expect(read.growth.single.added, 132);
    });

    test('takes an entry without a stamp, as one written by hand can be', () {
      final published = publishedOf('avoid_dynamic', 'lib/a.dart', 'd1', 0);

      final read = Baseline.parse('''
{"schema": "assay.baseline/1", "growth": [],
 "entries": [{"fingerprint": "$published", "rule": "avoid_dynamic",
              "file": "lib/a.dart", "lineDigest": "d1", "ordinal": 0}]}
''');

      expect(read.entries.single.addedIn, isNull);
      expect(read.lastGrowthRecord, isNull);
    });

    test('keeps one entry of two with the same fingerprint', () {
      final entry = entryOf(file: 'lib/a.dart', addedIn: 1);
      final twice = Baseline(entries: [entry]).toText().replaceFirst(
        '"entries": [\n',
        '"entries": [\n${_lineOf(entry)},\n',
      );

      expect(Baseline.parse(twice).entries, [entry]);
    });

    final entryLine = _lineOf(entryOf(file: 'lib/a.dart', addedIn: 1));
    String withEntry(String entry) =>
        '{"schema": "assay.baseline/1", "growth": [], "entries": [$entry]}';
    final unreadable = {
      'that is empty': '',
      'that is not JSON': '{"schema": "assay.baseline/1", "growth": [',
      'that is no object': '[]',
      'without a schema': '{"growth": [], "entries": []}',
      'of another schema version':
          '{"schema": "assay.baseline/2", "growth": [], "entries": []}',
      'without the growth records':
          '{"schema": "assay.baseline/1", "entries": []}',
      'without the entries': '{"schema": "assay.baseline/1", "growth": []}',
      'whose entries are no list':
          '{"schema": "assay.baseline/1", "growth": [], "entries": {}}',
      'with a growth record without its time':
          '{"schema": "assay.baseline/1", '
          '"growth": [{"seq": 1, "added": 2}], "entries": []}',
      'with a growth record whose time is none':
          '{"schema": "assay.baseline/1", '
          '"growth": [{"seq": 1, "at": "yesterday", "added": 2}], '
          '"entries": []}',
      'with a growth record whose number is a text':
          '{"schema": "assay.baseline/1", '
          '"growth": [{"seq": "1", "at": "2026-11-20T12:00:00Z", '
          '"added": 2}], "entries": []}',
      'with an entry that is no object': withEntry('"lib/a.dart"'),
      'with an entry without its rule': withEntry(
        entryLine.replaceFirst('"rule": "avoid_dynamic", ', ''),
      ),
      'with an entry whose ordinal is negative': withEntry(
        entryLine.replaceFirst('"ordinal": 0', '"ordinal": -1'),
      ),
      'with an entry whose stamp is a text': withEntry(
        entryLine.replaceFirst('"addedIn": 1', '"addedIn": "1"'),
      ),
      'with an entry whose fingerprint is not the one of its parts': withEntry(
        entryLine.replaceFirst('"file": "lib/a.dart"', '"file": "lib/b.dart"'),
      ),
    };
    for (final MapEntry(key: what, value: text) in unreadable.entries) {
      test('fails clearly on a text $what, and never takes it for an empty '
          'baseline', () {
        expect(
          () => Baseline.parse(text),
          throwsA(
            isA<BaselineException>().having(
              (exception) => exception.message,
              'message',
              allOf(
                startsWith('The baseline file cannot be read: '),
                endsWith('.'),
              ),
            ),
          ),
        );
      });
    }

    test('names the schema version it reads when the file has another', () {
      expect(
        () => Baseline.parse(
          '{"schema": "assay.baseline/2", "growth": [], "entries": []}',
        ),
        throwsA(
          isA<BaselineException>().having(
            (exception) => exception.message,
            'message',
            'The baseline file cannot be read: it is written as '
                '`assay.baseline/2`, and this version of assay reads '
                '`assay.baseline/1`.',
          ),
        ),
      );
    });

    test('names the entry that is in error', () {
      expect(
        () => Baseline.parse(
          withEntry(
            '$entryLine, ${entryLine.replaceFirst('"ordinal": 0', '"ordinal": 1')}',
          ),
        ),
        throwsA(
          isA<BaselineException>().having(
            (exception) => exception.message,
            'message',
            contains('entry 2'),
          ),
        ),
      );
    });
  });

  group('a baseline', () {
    final first = entryOf(file: 'lib/a.dart', addedIn: 1);
    final second = entryOf(file: 'lib/b.dart', addedIn: 1);
    final baseline = Baseline(
      growth: [
        BaselineGrowthRecord(
          seq: 1,
          at: DateTime.utc(2026, 11, 20, 12),
          added: 2,
        ),
      ],
      entries: [first, second],
    );

    test('without some of its entries keeps the others and every growth '
        'record', () {
      final shrunk = baseline.without([first]);

      expect(shrunk.entries, [second]);
      expect(shrunk.growth.single.added, 2);
      expect(baseline.entries, [first, second]);
    });

    test('with violations added holds an entry for each, stamped with the '
        'next growth record, which says when and how many', () {
      final added = [
        fingerprintOf(file: 'lib/c.dart'),
        fingerprintOf(file: 'lib/c.dart', ordinal: 1),
      ];

      final grown = baseline.adding(added, at: DateTime.utc(2026, 11, 22, 9));

      expect(grown.size, 4);
      expect(
        [
          for (final record in grown.growth)
            (record.seq, record.at, record.added),
        ],
        [
          (1, DateTime.utc(2026, 11, 20, 12), 2),
          (2, DateTime.utc(2026, 11, 22, 9), 2),
        ],
      );
      expect(
        {for (final entry in grown.entries) entry.fingerprint: entry.addedIn},
        {first.fingerprint: 1, second.fingerprint: 1, added[0]: 2, added[1]: 2},
      );
    });

    test('with nothing added is as it was, with no new growth record', () {
      final same = baseline.adding(const [], at: DateTime.utc(2026, 11, 22));
      final known = baseline.adding([
        first.fingerprint,
      ], at: DateTime.utc(2026, 11, 22));

      expect(same.toText(), baseline.toText());
      expect(known.toText(), baseline.toText());
    });

    test('numbers a growth record after every number the file names, also '
        'one that only an entry names', () {
      final stamped = Baseline(
        entries: [entryOf(file: 'lib/a.dart', addedIn: 7)],
      );

      final grown = stamped.adding([
        fingerprintOf(file: 'lib/b.dart'),
      ], at: DateTime.utc(2026, 11, 22));

      expect(grown.growth.single.seq, 8);
    });

    test('that is new starts its growth records at 1', () {
      final grown = Baseline.empty.adding([
        fingerprintOf(file: 'lib/a.dart'),
      ], at: DateTime.utc(2026, 11, 22));

      expect(grown.growth.single.seq, 1);
      expect(grown.entries.single.addedIn, 1);
    });
  });

  test('the baseline file is assay_baseline.json at the project root', () {
    expect(Baseline.fileName, 'assay_baseline.json');
    expect(Baseline.schema, 'assay.baseline/1');
  });
}

/// The line of [entry] in the text of a baseline, without what ends it.
String _lineOf(BaselineEntry entry) => Baseline(entries: [entry])
    .toText()
    .split('\n')
    .singleWhere((line) => line.contains('"fingerprint"'))
    .trim();
