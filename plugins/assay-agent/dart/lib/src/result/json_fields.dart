/// A JSON result of assay that the agent plugin does not read.
///
/// It is thrown for a text that is not JSON, for a result of another
/// schema, and for a field the plugin reads that is missing or holds a value
/// of another kind. A field the plugin does not read is never a reason.
final class ResultFormatException implements Exception {
  /// Creates the exception, which says in [message] what is wrong.
  const ResultFormatException(this.message);

  /// What is wrong with the result, in one sentence.
  final String message;

  @override
  String toString() => message;
}

/// The fields of one JSON object of a result, read by their names, each in
/// the kind of value the plugin expects there.
///
/// Every read throws a [ResultFormatException] that names the field by its
/// place in the result where the field is missing or of another kind.
/// Fields that are not read are not looked at.
final class JsonFields {
  /// The fields of [value], an object found at [place] in the result; the
  /// result itself where [place] is empty.
  JsonFields(Object? value, this.place)
    : _fields = switch (value) {
        final Map<String, Object?> fields => fields,
        _ => throw ResultFormatException(
          place.isEmpty
              ? 'The result is not an object.'
              : '`$place` is not an object.',
        ),
      };

  /// Where the object stands in the result, such as `violations[2]`.
  final String place;

  final Map<String, Object?> _fields;

  /// The value of the field [name], which may be anything, `null` among
  /// it, but must be there.
  Object? value(String name) => _fields.containsKey(name)
      ? _fields[name]
      : throw ResultFormatException('`${_at(name)}` is missing.');

  /// The text of the field [name].
  String text(String name) => switch (value(name)) {
    final String text => text,
    _ => _wrong(name, 'a text'),
  };

  /// The text of the field [name], or `null` where it is `null`.
  String? textOrNull(String name) => switch (value(name)) {
    null => null,
    final String text => text,
    _ => _wrong(name, 'a text or null'),
  };

  /// The whole number of the field [name].
  int whole(String name) => switch (value(name)) {
    final int number => number,
    _ => _wrong(name, 'a whole number'),
  };

  /// The whole number of the field [name], or `null` where it is `null`.
  int? wholeOrNull(String name) => switch (value(name)) {
    null => null,
    final int number => number,
    _ => _wrong(name, 'a whole number or null'),
  };

  /// Whether the field [name] is `true`.
  bool flag(String name) => switch (value(name)) {
    final bool flag => flag,
    _ => _wrong(name, 'true or false'),
  };

  /// The field [name] as a flag where it is there, and `null` where it is
  /// not: a field that only some results have.
  bool? flagIfThere(String name) =>
      _fields.containsKey(name) ? flag(name) : null;

  /// The fields of the object in the field [name].
  JsonFields object(String name) => JsonFields(value(name), _at(name));

  /// The fields of the object in the field [name], or `null` where it is
  /// `null`.
  JsonFields? objectOrNull(String name) =>
      value(name) == null ? null : object(name);

  /// The fields of each object of the list in the field [name].
  List<JsonFields> objects(String name) => [
    for (final (index, item) in _list(name).indexed)
      JsonFields(item, '${_at(name)}[$index]'),
  ];

  /// The texts of the list in the field [name].
  List<String> texts(String name) => [
    for (final item in _list(name))
      if (item is String) item else _wrong(name, 'a list of texts'),
  ];

  /// The value of the field [name], which is the key of one of [values] as
  /// [keyOf] gives it.
  T oneOf<T>(String name, List<T> values, String Function(T value) keyOf) {
    final key = text(name);
    for (final value in values) {
      if (keyOf(value) == key) return value;
    }
    throw ResultFormatException(
      '`${_at(name)}` is `$key`, which is none of '
      '${values.map((value) => '`${keyOf(value)}`').join(', ')}.',
    );
  }

  List<Object?> _list(String name) => switch (value(name)) {
    final List<Object?> items => items,
    _ => _wrong(name, 'a list'),
  };

  String _at(String name) => place.isEmpty ? name : '$place.$name';

  Never _wrong(String name, String kind) =>
      throw ResultFormatException('`${_at(name)}` is not $kind.');
}
