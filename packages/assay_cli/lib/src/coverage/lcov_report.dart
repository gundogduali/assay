import 'package:meta/meta.dart';

/// A coverage report in the lcov format: the line coverage of each source
/// file it names, as `flutter test --coverage`, `dart test --coverage-path`
/// and the `format_coverage --lcov` of the `coverage` package write it.
///
/// Only line coverage is read. A record of a source file starts with its
/// `SF:` line, counts each line on a `DA:` line, the line number and the
/// hit count with an optional checksum after them, and ends with
/// `end_of_record`. Every other line is read past: the test name, the
/// function and branch records, the totals `LF` and `LH`, which assay
/// counts again from the `DA` lines, and any key a later version of the
/// format adds.
@immutable
final class LcovReport {
  const LcovReport._(this.records);

  /// Reads the report [text], line by line.
  ///
  /// The records of one source file, as the report names it, are merged
  /// into one, the hits of a line that more than one counts summed: a
  /// report merged from several runs can hold several.
  ///
  /// Throws a [CoverageReportException] at the first line that is not lcov,
  /// naming its number: a line that is neither a key and its value nor the
  /// end of a record, a `DA` line outside a record or without a line number
  /// and a count, a record that names no source file or starts before the
  /// one before it ended, an end where no record is, and a last record
  /// without an end, as a report cut short has.
  factory LcovReport.parse(String text) {
    final reader = _Reader();
    for (final (index, line) in text.split(_lineBreak).indexed) {
      reader.read(line, number: index + 1);
    }
    return LcovReport._(reader.finish());
  }

  /// The records of the report, one for each source file it names, in the
  /// order the report first names them.
  final List<LcovRecord> records;
}

/// The line coverage of one source file in a coverage report.
@immutable
final class LcovRecord {
  /// Creates the record of [sourceFile] that counts [hits].
  LcovRecord({required this.sourceFile, required Map<int, int> hits})
    : hits = Map.unmodifiable(hits);

  /// The source file as the report names it: a path, absolute or relative,
  /// as the program that wrote the report wrote it.
  final String sourceFile;

  /// The hit count of each line the report counts, by its number counted
  /// from one: the lines the Dart VM reports as coverable, each with the
  /// number of times it ran.
  final Map<int, int> hits;
}

/// A coverage report cannot be read or used.
@immutable
final class CoverageReportException implements Exception {
  /// Creates the exception that [message] describes.
  const CoverageReportException(this.message);

  /// What is wrong, in sentences or a clause that completes one.
  final String message;

  @override
  String toString() => message;
}

/// A line break of the three kinds a text can end its lines with.
final _lineBreak = RegExp('\r\n|\r|\n');

/// A line of the form `KEY:value`.
final _keyed = RegExp(r'^([A-Z]+):(.*)$');

/// The value of a `DA` line: the line number, the hit count and an optional
/// checksum.
final _lineRecord = RegExp(r'^(\d+),(\d+)(?:,.*)?$');

/// Reads a report line by line.
final class _Reader {
  /// The hits of each source file read so far, in the order first read.
  final _hits = <String, Map<int, int>>{};

  /// The source file of the record being read, the number of its `SF`
  /// line and the hits read of it; `null` between records.
  ({String file, int line, Map<int, int> hits})? _open;

  void read(String line, {required int number}) {
    if (line.trim().isEmpty) return;
    if (line == 'end_of_record') {
      if (_open == null) throw _notLcov(number, 'it ends no record');
      _open = null;
      return;
    }
    final keyed = _keyed.firstMatch(line);
    if (keyed == null) {
      throw _notLcov(
        number,
        'it is neither a key and its value nor the end '
        'of a record',
      );
    }
    final value = keyed[2] ?? '';
    switch (keyed[1]) {
      case 'SF':
        _start(value, number: number);
      case 'DA':
        _count(value, number: number);
    }
  }

  void _start(String file, {required int number}) {
    if (file.isEmpty) throw _notLcov(number, 'its record names no file');
    if (_open case (:final file, :final line, hits: _)) {
      throw _notLcov(
        number,
        'a record starts before the record of `$file` '
        'from line $line ended',
      );
    }
    _open = (file: file, line: number, hits: _hits.putIfAbsent(file, () => {}));
  }

  void _count(String value, {required int number}) {
    final open = _open;
    if (open == null) throw _notLcov(number, 'it counts a line in no record');
    final parts = _lineRecord.firstMatch(value);
    final line = int.tryParse(parts?[1] ?? '');
    final hits = int.tryParse(parts?[2] ?? '');
    if (line == null || hits == null || line < 1) {
      throw _notLcov(number, 'it gives no line number and hit count');
    }
    open.hits[line] = (open.hits[line] ?? 0) + hits;
  }

  List<LcovRecord> finish() {
    if (_open case (:final file, :final line, hits: _)) {
      throw CoverageReportException(
        'the record of `$file` that starts at its line $line has no end, '
        'as a report cut short has none',
      );
    }
    return [
      for (final MapEntry(key: file, value: hits) in _hits.entries)
        LcovRecord(sourceFile: file, hits: hits),
    ];
  }

  static CoverageReportException _notLcov(int number, String why) =>
      CoverageReportException('its line $number is not lcov: $why');
}
