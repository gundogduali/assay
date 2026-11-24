import 'dart:convert';

import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:meta/meta.dart';

/// The baseline of a project: the record of the violations the project
/// already had, as its baseline file holds it.
///
/// It is a value. Reading the text of a baseline file gives one
/// ([Baseline.parse]), and [toText] gives the text of the file again, the
/// same text for the same content. What shrinks it and what grows it gives
/// another baseline: [without] and [adding].
@immutable
final class Baseline {
  /// Creates a baseline of [growth] and [entries], in whatever order they
  /// are given. Of two entries with one fingerprint the first is kept.
  Baseline({
    Iterable<BaselineGrowthRecord> growth = const [],
    Iterable<BaselineEntry> entries = const [],
  }) : growth = List.unmodifiable(_bySeq(growth)),
       entries = List.unmodifiable(_sorted(entries));

  /// Reads [text], the text of a baseline file.
  ///
  /// Throws a [BaselineException] when [text] is not a baseline of the
  /// schema version this program reads: when it is not JSON, when it is of
  /// another schema version, when a part is missing or of another type, and
  /// when the fingerprint of an entry is not the one of its four parts. A
  /// text that cannot be read is never taken for an empty baseline.
  factory Baseline.parse(String text) => _read(text);

  /// The name of the baseline file, which is at the project root.
  static const fileName = 'assay_baseline.json';

  /// The name and the version of the form a baseline file is written in.
  static const schema = 'assay.baseline/1';

  /// A baseline with nothing in it.
  static final Baseline empty = Baseline();

  /// The growth records, in the order of their sequence numbers.
  final List<BaselineGrowthRecord> growth;

  /// The entries, each fingerprint once, sorted by file, rule, line digest
  /// and ordinal.
  final List<BaselineEntry> entries;

  /// How many entries the baseline holds.
  int get size => entries.length;

  /// The fingerprints of the entries.
  Set<Fingerprint> get fingerprints => {
    for (final entry in entries) entry.fingerprint,
  };

  /// The growth record with the highest sequence number, or `null` for a
  /// baseline that has none.
  BaselineGrowthRecord? get lastGrowthRecord =>
      growth.isEmpty ? null : growth.last;

  /// This baseline without [removed]. Its growth records stay: they say
  /// what was added once, not what is left of it.
  Baseline without(Iterable<BaselineEntry> removed) {
    final gone = {for (final entry in removed) entry.fingerprint};
    return Baseline(
      growth: growth,
      entries: entries.where((entry) => !gone.contains(entry.fingerprint)),
    );
  }

  /// This baseline with an entry for each of [violations] that it does not
  /// hold yet, and with one more growth record: the next sequence number,
  /// the time [at] and the number of entries added. Each added entry is
  /// stamped with that sequence number.
  ///
  /// When nothing is added, this baseline is returned as it is, with no
  /// growth record more.
  Baseline adding(Iterable<Fingerprint> violations, {required DateTime at}) {
    final held = fingerprints;
    final added = {
      for (final violation in violations)
        if (!held.contains(violation)) violation,
    };
    if (added.isEmpty) return this;
    final seq = _nextSeq;
    return Baseline(
      growth: [
        ...growth,
        BaselineGrowthRecord(seq: seq, at: at, added: added.length),
      ],
      entries: [
        ...entries,
        for (final fingerprint in added)
          BaselineEntry(fingerprint: fingerprint, addedIn: seq),
      ],
    );
  }

  /// The text of the baseline file: one JSON document with one growth
  /// record and one entry to a line, so that a change is a small diff. It
  /// ends with a line break.
  String toText() {
    String list(String name, Iterable<String> lines) => lines.isEmpty
        ? '  "$name": []'
        : '  "$name": [\n${[for (final line in lines) '    $line'].join(',\n')}\n  ]';
    return [
      '{',
      '  "schema": ${jsonEncode(schema)},',
      '${list('growth', growth.map(_growthLine))},',
      list('entries', entries.map(_entryLine)),
      '}',
      '',
    ].join('\n');
  }

  /// One more than every sequence number the baseline names: those of the
  /// growth records, and those the entries are stamped with.
  int get _nextSeq =>
      [
        0,
        for (final record in growth) record.seq,
        for (final entry in entries) ?entry.addedIn,
      ].reduce((highest, seq) => seq > highest ? seq : highest) +
      1;

  static String _growthLine(BaselineGrowthRecord record) =>
      '{"seq": ${record.seq}, '
      '"at": ${jsonEncode(growthTimeText(record.at))}, '
      '"added": ${record.added}}';

  static String _entryLine(BaselineEntry entry) =>
      '{"fingerprint": ${jsonEncode(entry.fingerprint.published)}, '
      '"rule": ${jsonEncode(entry.rule)}, '
      '"file": ${jsonEncode(entry.file)}, '
      '"lineDigest": ${jsonEncode(entry.fingerprint.lineDigest)}, '
      '"ordinal": ${entry.fingerprint.ordinal}, '
      '"addedIn": ${jsonEncode(entry.addedIn)}}';

  /// [records] in the order of their sequence numbers; two with the same
  /// number stay in the order given.
  static List<BaselineGrowthRecord> _bySeq(
    Iterable<BaselineGrowthRecord> records,
  ) {
    final indexed = records.indexed.toList()
      ..sort((a, b) {
        final bySeq = a.$2.seq.compareTo(b.$2.seq);
        return bySeq != 0 ? bySeq : a.$1.compareTo(b.$1);
      });
    return [for (final (_, record) in indexed) record];
  }

  /// [entries], each fingerprint once, by file, rule, line digest and
  /// ordinal.
  static List<BaselineEntry> _sorted(Iterable<BaselineEntry> entries) {
    final byFingerprint = <Fingerprint, BaselineEntry>{};
    for (final entry in entries) {
      byFingerprint.putIfAbsent(entry.fingerprint, () => entry);
    }
    return byFingerprint.values.toList()..sort((a, b) {
      final byFile = a.file.compareTo(b.file);
      if (byFile != 0) return byFile;
      final byRule = a.rule.compareTo(b.rule);
      if (byRule != 0) return byRule;
      final byDigest = a.fingerprint.lineDigest.compareTo(
        b.fingerprint.lineDigest,
      );
      return byDigest != 0
          ? byDigest
          : a.fingerprint.ordinal.compareTo(b.fingerprint.ordinal);
    });
  }
}

/// One entry of the baseline: the fingerprint of one violation the project
/// already had, and the growth record it was added in.
@immutable
final class BaselineEntry {
  /// Creates the entry of the violation with [fingerprint].
  const BaselineEntry({required this.fingerprint, this.addedIn});

  /// The fingerprint of the violation, in its four parts.
  final Fingerprint fingerprint;

  /// The sequence number of the growth record the entry is stamped with, or
  /// `null` for an entry without a stamp, as one written by hand can be.
  final int? addedIn;

  /// The name of the rule of the violation.
  String get rule => fingerprint.rule;

  /// The file of the violation, relative to the project root, with forward
  /// slashes.
  String get file => fingerprint.file;

  @override
  bool operator ==(Object other) =>
      other is BaselineEntry &&
      other.fingerprint == fingerprint &&
      other.addedIn == addedIn;

  @override
  int get hashCode => Object.hash(fingerprint, addedIn);

  @override
  String toString() => '$rule in $file (${fingerprint.published})';
}

/// The text of a baseline file is not a baseline this program reads.
@immutable
final class BaselineException implements Exception {
  /// Creates the exception that [message] describes.
  const BaselineException(this.message);

  /// What cannot be read and why, in one line.
  final String message;

  @override
  String toString() => message;
}

/// The time [at] as a growth record carries it: in UTC, to the second, such
/// as `2026-11-20T12:00:00Z`.
String growthTimeText(DateTime at) {
  const digitsOfAYear = 4;
  final utc = at.toUtc();
  String two(int value) => '$value'.padLeft(2, '0');
  final year = '${utc.year}'.padLeft(digitsOfAYear, '0');
  return '$year-${two(utc.month)}-${two(utc.day)}'
      'T${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}Z';
}

/// A time with its zone, as a growth record carries it.
final _time = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})$',
);

Never _unreadable(String why) =>
    throw BaselineException('The baseline file cannot be read: $why.');

Baseline _read(String text) {
  final Object? content;
  try {
    content = jsonDecode(text);
  } on FormatException catch (exception) {
    _unreadable('it is not JSON (${exception.message})');
  }
  if (content is! Map<String, Object?>) {
    _unreadable('it is not a JSON object');
  }
  final written = content['schema'];
  if (written == null) _unreadable('it names no `schema`');
  if (written != Baseline.schema) {
    _unreadable(
      'it is written as `$written`, and this version of assay reads '
      '`${Baseline.schema}`',
    );
  }
  return Baseline(
    growth: [
      for (final (index, record) in _listOf(content, 'growth').indexed)
        _growthRecordOf(record, 'growth record ${index + 1}'),
    ],
    entries: [
      for (final (index, entry) in _listOf(content, 'entries').indexed)
        _entryOf(entry, 'entry ${index + 1}'),
    ],
  );
}

List<Object?> _listOf(Map<String, Object?> content, String name) =>
    switch (content[name]) {
      final List<Object?> list => list,
      null => _unreadable('it has no `$name`'),
      _ => _unreadable('its `$name` is not a list'),
    };

BaselineGrowthRecord _growthRecordOf(Object? record, String place) {
  if (record is! Map<String, Object?>) _unreadable('$place is not an object');
  final at = _textOf(record, 'at', place);
  if (!_time.hasMatch(at)) {
    _unreadable('the `at` of $place is not a time with its zone');
  }
  final time = DateTime.tryParse(at);
  if (time == null) _unreadable('the `at` of $place is not a time');
  return BaselineGrowthRecord(
    seq: _numberOf(record, 'seq', place, least: 1),
    at: time.toUtc(),
    added: _numberOf(record, 'added', place),
  );
}

BaselineEntry _entryOf(Object? entry, String place) {
  if (entry is! Map<String, Object?>) _unreadable('$place is not an object');
  final fingerprint = Fingerprint(
    rule: _textOf(entry, 'rule', place),
    file: _textOf(entry, 'file', place),
    lineDigest: _textOf(entry, 'lineDigest', place),
    ordinal: _numberOf(entry, 'ordinal', place),
  );
  // An entry is matched by its fingerprint, and what is printed of it is
  // its rule and its file: the two have to say the same.
  if (_textOf(entry, 'fingerprint', place) != fingerprint.published) {
    _unreadable(
      'the `fingerprint` of $place is not the one of its rule, its file, '
      'its line digest and its ordinal',
    );
  }
  return BaselineEntry(
    fingerprint: fingerprint,
    addedIn: entry['addedIn'] == null
        ? null
        : _numberOf(entry, 'addedIn', place, least: 1),
  );
}

String _textOf(Map<String, Object?> object, String name, String place) =>
    switch (object[name]) {
      final String text => text,
      null => _unreadable('$place has no `$name`'),
      _ => _unreadable('the `$name` of $place is not a text'),
    };

int _numberOf(
  Map<String, Object?> object,
  String name,
  String place, {
  int least = 0,
}) => switch (object[name]) {
  final int number when number >= least => number,
  final int _ => _unreadable('the `$name` of $place is less than $least'),
  null => _unreadable('$place has no `$name`'),
  _ => _unreadable('the `$name` of $place is not a whole number'),
};
