import 'package:yaml/yaml.dart';

final _date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// The groups of [_date]: the year, the month and the day.
const _partsOfDate = [1, 2, 3];

/// The fields of one record of a YAML file: each is read once, a field that
/// is missing or of the wrong kind is a problem, and so is a field the
/// record does not have.
final class RecordFields {
  /// Creates the fields of the record [_map] of the file at [_path].
  /// [_record] says what the record is, and [where] which entry of a list
  /// it is; a problem goes to [_problem].
  RecordFields(
    this._map,
    this._path,
    this._record,
    this._problem, {
    String? where,
  }) : _where = where == null ? '' : '$where: ';

  final YamlMap _map;
  final String _path;

  /// What the record is, for the message about a field it does not have.
  final String _record;
  final void Function(String path, String message) _problem;

  /// Which entry of a list the record is, before each message.
  final String _where;
  final Set<String> _known = {};

  void _report(String message) => _problem(_path, '$_where$message');

  /// Marks [key] as a field the record may have and nothing reads.
  void allow(String key) => _known.add(key);

  /// The value of the required field [key], or `null` with a problem when
  /// the field is missing.
  Object? _value(String key) {
    _known.add(key);
    final value = _map[key];
    if (value == null) _report('`$key` is missing.');
    return value;
  }

  /// A required field of text that is not empty and, when [form] is given,
  /// has that form.
  String? text(String key, {RegExp? form}) {
    final value = _value(key);
    if (value == null) return null;
    if (value is! String) {
      _report('`$key` is to be text; put a number in quotes.');
      return null;
    }
    final text = value.trim();
    if (text.isEmpty) {
      _report('`$key` is empty.');
      return null;
    }
    if (form != null && !form.hasMatch(text)) {
      _report(
        '`$key` is `$text`, which does not have the form '
        '${form.pattern}.',
      );
      return null;
    }
    return text;
  }

  /// A required whole number from one up.
  int? integer(String key) {
    final value = _value(key);
    if (value == null) return null;
    if (value is int && value >= 1) return value;
    _report('`$key` is `$value`; it is to be a whole number from 1 up.');
    return null;
  }

  /// A required `true` or `false`.
  bool? boolean(String key) {
    final value = _value(key);
    if (value == null) return null;
    if (value is bool) return value;
    _report('`$key` is `$value`; it is to be `true` or `false`.');
    return null;
  }

  /// A required day, written as `yyyy-mm-dd`.
  String? date(String key) {
    final value = _value(key);
    if (value == null) return null;
    final match = value is String ? _date.firstMatch(value) : null;
    if (match != null) {
      final [year, month, day] = [
        for (final part in match.groups(_partsOfDate)) int.parse(part ?? ''),
      ];
      final date = DateTime.utc(year, month, day);
      if (date.year == year && date.month == month && date.day == day) {
        return match[0];
      }
    }
    _report('`$key` is `$value`; it is to be a day written as yyyy-mm-dd.');
    return null;
  }

  /// A required field that is one of the names of [values].
  T? oneOf<T extends Object>(String key, Map<String, T> values) {
    final value = _value(key);
    if (value == null) return null;
    final found = values[value];
    if (found == null) {
      _report(
        '`$key` is `$value`; it is to be one of '
        '${values.keys.join(', ')}.',
      );
    }
    return found;
  }

  /// A required list.
  YamlList? list(String key) {
    _known.add(key);
    final node = _map.nodes[key];
    if (node is YamlList) return node;
    _report(
      node == null
          ? '`$key` is missing; an empty list is written `$key: []`.'
          : '`$key` is to be a list.',
    );
    return null;
  }

  /// A required map.
  YamlMap? map(String key) {
    _known.add(key);
    final node = _map.nodes[key];
    if (node is YamlMap) return node;
    _report(node == null ? '`$key` is missing.' : '`$key` is to be a map.');
    return null;
  }

  /// Reports every field of the record that nothing read or allowed.
  void finish() {
    for (final key in _map.keys) {
      if (!_known.contains(key)) {
        _report('`$key` is not a field of $_record.');
      }
    }
  }
}
