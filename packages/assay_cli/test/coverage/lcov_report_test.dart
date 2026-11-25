/// How a coverage report in the lcov format is read: the line coverage of
/// each source file it names, from its text in memory.
library;

import 'package:assay_cli/src/coverage/lcov_report.dart';
import 'package:test/test.dart';

/// The text of a report of [lines], each ended by a line feed.
String _report(List<String> lines) => lines.map((line) => '$line\n').join();

/// The records of the report [text], each as its source file and the hit
/// count of each line it counts.
Map<String, Map<int, int>> _read(String text) => {
  for (final record in LcovReport.parse(text).records)
    record.sourceFile: record.hits,
};

/// The message of the exception that reading [text] throws.
String _whyNot(String text) {
  try {
    LcovReport.parse(text);
  } on CoverageReportException catch (exception) {
    return exception.message;
  }
  fail('The report was read.');
}

void main() {
  group('a report', () {
    test('gives the hit count of each line of each source file', () {
      final text = _report([
        'SF:lib/a.dart',
        'DA:1,2',
        'DA:3,0',
        'end_of_record',
        'SF:lib/b.dart',
        'DA:2,1',
        'end_of_record',
      ]);
      expect(_read(text), {
        'lib/a.dart': {1: 2, 3: 0},
        'lib/b.dart': {2: 1},
      });
    });

    test('reads a line with a checksum after its count', () {
      final text = _report(['SF:lib/a.dart', 'DA:4,7,f3a1c9', 'end_of_record']);
      expect(_read(text), {
        'lib/a.dart': {4: 7},
      });
    });

    test('reads past the test name, the function and branch records and '
        'the totals, and counts lines from its line records alone', () {
      final text = _report([
        'TN:',
        'SF:/project/lib/a.dart',
        'FN:1,compute',
        'FNDA:1,compute',
        'FNF:1',
        'FNH:1',
        'DA:1,1',
        'DA:2,0',
        'LF:9',
        'LH:9',
        'BRDA:2,0,0,1',
        'BRF:1',
        'BRH:1',
        'end_of_record',
      ]);
      expect(_read(text), {
        '/project/lib/a.dart': {1: 1, 2: 0},
      });
    });

    test('reads past a key it does not know, as later versions of the '
        'format add keys', () {
      final text = _report([
        'VER:2.0',
        'SF:lib/a.dart',
        'FNL:0,1,3',
        'FNA:0,1,compute',
        'DA:1,1',
        'end_of_record',
      ]);
      expect(_read(text), {
        'lib/a.dart': {1: 1},
      });
    });

    test('merges the records of one source file, summing the hits of a '
        'line both count', () {
      final text = _report([
        'SF:lib/a.dart',
        'DA:1,1',
        'DA:2,0',
        'end_of_record',
        'SF:lib/b.dart',
        'DA:1,0',
        'end_of_record',
        'SF:lib/a.dart',
        'DA:2,3',
        'DA:5,0',
        'end_of_record',
      ]);
      final records = LcovReport.parse(text).records;
      expect(
        [for (final record in records) record.sourceFile],
        ['lib/a.dart', 'lib/b.dart'],
      );
      expect(records.first.hits, {1: 1, 2: 3, 5: 0});
    });

    test('sums the hits of a line that one record counts twice', () {
      final text = _report([
        'SF:lib/a.dart',
        'DA:1,1',
        'DA:1,2',
        'end_of_record',
      ]);
      expect(_read(text), {
        'lib/a.dart': {1: 3},
      });
    });

    test('is read whatever its lines end with, and with empty lines', () {
      const text =
          'SF:lib/a.dart\r\nDA:1,1\r\n\r\nend_of_record\r\n'
          'SF:lib/b.dart\rDA:2,0\rend_of_record';
      expect(_read(text), {
        'lib/a.dart': {1: 1},
        'lib/b.dart': {2: 0},
      });
    });

    test('keeps a source file named with spaces as it is named', () {
      final text = _report([
        r'SF:C:\My Project\lib\a b.dart',
        'DA:1,1',
        'end_of_record',
      ]);
      expect(_read(text).keys, [r'C:\My Project\lib\a b.dart']);
    });

    test('of no record is read as one', () {
      expect(LcovReport.parse('').records, isEmpty);
      expect(LcovReport.parse('TN:\n').records, isEmpty);
    });
  });

  group('a report that is not lcov is refused at its line', () {
    test('a line that is neither a key and its value nor the end of a '
        'record', () {
      final text = _report(['SF:lib/a.dart', 'DA:1,1', 'hello', 'end']);
      expect(_whyNot(text), allOf(contains('line 3'), contains('lcov')));
    });

    test('a line record outside a record', () {
      expect(_whyNot(_report(['DA:1,1'])), contains('line 1'));
      final text = _report(['SF:lib/a.dart', 'end_of_record', 'DA:1,1']);
      expect(_whyNot(text), contains('line 3'));
    });

    test('a line record without a line number and a count', () {
      for (final line in ['DA:', 'DA:1', 'DA:a,1', 'DA:1,b', 'DA:0,1']) {
        final text = _report(['SF:lib/a.dart', line, 'end_of_record']);
        expect(_whyNot(text), contains('line 2'), reason: line);
      }
    });

    test('a line record with a negative count', () {
      final text = _report(['SF:lib/a.dart', 'DA:1,-1', 'end_of_record']);
      expect(_whyNot(text), contains('line 2'));
    });

    test('a record that names no source file', () {
      expect(_whyNot(_report(['SF:', 'end_of_record'])), contains('line 1'));
    });

    test('a record that starts before the one before it ended', () {
      final text = _report([
        'SF:lib/a.dart',
        'DA:1,1',
        'SF:lib/b.dart',
        'end_of_record',
      ]);
      expect(_whyNot(text), contains('line 3'));
    });

    test('an end of a record where no record is', () {
      final text = _report(['SF:lib/a.dart', 'end_of_record', 'end_of_record']);
      expect(_whyNot(text), contains('line 3'));
    });

    test('a last record that has no end, as a report cut short has', () {
      final text = _report([
        'SF:lib/a.dart',
        'DA:1,1',
        'end_of_record',
        'SF:lib/b.dart',
        'DA:1,1',
      ]);
      expect(_whyNot(text), allOf(contains('line 4'), contains('end')));
    });
  });
}
