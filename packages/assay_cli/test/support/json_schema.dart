/// A check of a JSON document against a description written as a JSON
/// Schema, for the small part of that vocabulary that assay's own
/// descriptions use: the description of its result schema, and the
/// description of what its SARIF reporter writes.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'fixtures.dart';
import 'json_values.dart';

/// The description of result schema version 3 that `assay_cli` ships.
Map<String, Object?> readResultSchema() =>
    jsonDecode(
          File(
            p.join(
              packageRoot(),
              'lib',
              'schema',
              'assay_result_3.schema.json',
            ),
          ).readAsStringSync(),
        )
        as Map<String, Object?>;

/// The description of version 1 of the snapshot record that `assay_cli`
/// ships.
Map<String, Object?> readSnapshotSchema() =>
    jsonDecode(
          File(
            p.join(
              packageRoot(),
              'lib',
              'schema',
              'assay_snapshot_1.schema.json',
            ),
          ).readAsStringSync(),
        )
        as Map<String, Object?>;

/// Every way in which [document] does not match [schema], each as one line
/// that starts with the place in the document. Empty when it matches.
///
/// Throws an [UnsupportedError] when [schema] uses a keyword this check does
/// not know, so that no part of a description goes unchecked.
List<String> mismatches(Object? document, Map<String, Object?> schema) =>
    (_Check(schema)..check(document, schema, r'$')).found;

/// The fields that [schema] describes, each by its place and with what the
/// description says of it.
///
/// A place is written like `violations[].range.startLine`. What is said of a
/// field is its type, or its allowed values joined by ` | `, or `=` and its
/// one value; then ` >= ` and its minimum, ` <= ` and its maximum, and ` ~ `
/// and its pattern, where it has one. `optional ` stands in front when a document may leave the
/// field out.
Map<String, String> describedFields(Map<String, Object?> schema) {
  final fields = <String, String>{};
  _describe(schema, schema, '', fields);
  return fields;
}

/// The keywords the check does not apply by themselves: those that say
/// nothing of a document, and `then` and `else`, which `if` applies.
const _notApplied = {
  r'$schema',
  'title',
  'description',
  r'$defs',
  'then',
  'else',
};

/// The check of one document against a description: what does not match is
/// kept in [found], each mismatch as one line that starts with its place.
final class _Check {
  _Check(this._root);

  /// The whole description, which a reference is resolved in.
  final Map<String, Object?> _root;

  /// Every mismatch found so far.
  final List<String> found = [];

  /// Checks [value], which stands at [place] in the document, against
  /// [schema], the description or a part of it.
  void check(Object? value, Map<String, Object?> schema, String place) {
    for (final MapEntry(key: keyword, value: argument) in schema.entries) {
      switch (keyword) {
        case _ when _notApplied.contains(keyword):
          break;
        case r'$ref':
          check(value, _resolve(argument, _root), place);
        case 'required':
          _required(value, argument, place);
        case 'properties':
          _properties(value, argument, place);
        case 'items':
          _items(value, argument, place);
        case 'additionalProperties':
          _noOtherProperties(value, argument, schema['properties'], place);
        case 'if':
          _conditional(value, argument, schema, place);
        default:
          if (_mismatchOf(keyword, argument, value) case final mismatch?) {
            found.add('$place: $mismatch');
          }
      }
    }
  }

  /// Checks [value] against what the `then` of [schema] says where it
  /// matches [condition], its `if`, and against what its `else` says where
  /// it does not, as the three keywords say: a mismatch of [condition] is
  /// no mismatch of the document.
  void _conditional(
    Object? value,
    Object? condition,
    Map<String, Object?> schema,
    String place,
  ) {
    final matches = (_Check(
      _root,
    )..check(value, jsonObject(condition), place)).found.isEmpty;
    if (schema[matches ? 'then' : 'else'] case final Object applies) {
      check(value, jsonObject(applies), place);
    }
  }

  void _required(Object? value, Object? names, String place) {
    if (value is! Map) return;
    found.addAll([
      for (final name in jsonList(names))
        if (!value.containsKey(name)) '$place: has no `$name`',
    ]);
  }

  void _properties(Object? value, Object? properties, String place) {
    if (value is! Map) return;
    for (final MapEntry(key: name, value: property) in jsonObject(
      properties,
    ).entries) {
      if (!value.containsKey(name)) continue;
      check(value[name], jsonObject(property), '$place.$name');
    }
  }

  void _items(Object? value, Object? item, String place) {
    if (value is! List) return;
    for (final (index, one) in value.indexed) {
      check(one, jsonObject(item), '$place[$index]');
    }
  }

  void _noOtherProperties(
    Object? value,
    Object? allowsOthers,
    Object? properties,
    String place,
  ) {
    if (allowsOthers != false) {
      throw UnsupportedError(
        'The check does not know `additionalProperties: $allowsOthers`.',
      );
    }
    if (value is! Map) return;
    final described = properties as Map<String, Object?>? ?? const {};
    found.addAll([
      for (final name in value.keys)
        if (!described.containsKey(name))
          '$place: has the field `$name`, which is not described',
    ]);
  }

  /// In which way [value] does not match what [keyword] says of it with
  /// [argument], or `null` when it matches.
  static String? _mismatchOf(String keyword, Object? argument, Object? value) {
    final known =
        _keywords[keyword] ??
        (throw UnsupportedError(
          'The check does not know the keyword `$keyword`.',
        ));
    return known.mismatches(value, argument) ? known.said(argument) : null;
  }

  /// The keywords that say something of a value by itself, each with
  /// whether a value does not match its argument, and with what is said of
  /// a value that does not.
  static final Map<String, _Keyword> _keywords = {
    'type': (
      mismatches: (value, type) => !_isOfOneType(value, type),
      said: (type) => 'is not of type ${_typesOf(type).join(' or ')}',
    ),
    'const': (
      mismatches: (value, one) => value != one,
      said: (one) => 'is not ${jsonEncode(one)}',
    ),
    'enum': (
      mismatches: (value, values) => !jsonList(values).contains(value),
      said: (values) => 'is none of ${jsonEncode(values)}',
    ),
    'minItems': (
      mismatches: (value, least) =>
          value is List && value.length < jsonInt(least),
      said: (least) => 'has fewer than $least elements',
    ),
    'maxItems': (
      mismatches: (value, most) =>
          value is List && value.length > jsonInt(most),
      said: (most) => 'has more than $most elements',
    ),
    'minimum': (
      mismatches: (value, least) => value is num && value < jsonNumber(least),
      said: (least) => 'is less than $least',
    ),
    'maximum': (
      mismatches: (value, most) => value is num && value > jsonNumber(most),
      said: (most) => 'is more than $most',
    ),
    'format': (
      mismatches: (value, format) =>
          value is String && !_isOfFormat(value, format),
      said: (format) => 'is not ${_formats[format]}',
    ),
    'pattern': (
      mismatches: (value, pattern) =>
          value is String && !RegExp(jsonText(pattern)).hasMatch(value),
      said: (pattern) => 'does not match $pattern',
    ),
  };

  static List<Object?> _typesOf(Object? type) =>
      type is List<Object?> ? type : [type];

  static bool _isOfOneType(Object? value, Object? type) =>
      _typesOf(type).any((one) => _isOfType(value, one));
}

/// What a keyword says of a value by itself: whether a value does not
/// match the argument of the keyword, and what is said of one that does
/// not.
typedef _Keyword = ({
  bool Function(Object? value, Object? argument) mismatches,
  String Function(Object? argument) said,
});

/// The formats of a text the check knows, each with what a text of it is.
const _formats = {
  'uri': 'an address',
  'uri-reference': 'an address or a relative one',
};

/// The characters an address is written with, a percent code among them.
final _addressCharacters = RegExp(
  r"^(?:[A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=]|%[0-9A-Fa-f]{2})*$",
);

final _scheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]*:');

bool _isOfFormat(String value, Object? format) => switch (format) {
  'uri' => _addressCharacters.hasMatch(value) && _scheme.hasMatch(value),
  'uri-reference' => _addressCharacters.hasMatch(value),
  _ => throw UnsupportedError('The check does not know the format `$format`.'),
};

bool _isOfType(Object? value, Object? type) => switch (type) {
  'object' => value is Map,
  'array' => value is List,
  'string' => value is String,
  'integer' => value is int,
  'number' => value is num,
  'boolean' => value is bool,
  'null' => value == null,
  _ => throw UnsupportedError('The check does not know the type `$type`.'),
};

Map<String, Object?> _resolve(Object? reference, Map<String, Object?> root) {
  const prefix = r'#/$defs/';
  if (reference is! String || !reference.startsWith(prefix)) {
    throw UnsupportedError('The check does not follow `$reference`.');
  }
  final definitions = jsonObject(root[r'$defs']);
  return jsonObject(definitions[reference.substring(prefix.length)]);
}

/// [schema] itself, or what it refers to in [root] where it is a
/// reference.
Map<String, Object?> _resolved(
  Map<String, Object?> schema,
  Map<String, Object?> root,
) => schema.containsKey(r'$ref') ? _resolve(schema[r'$ref'], root) : schema;

void _describe(
  Map<String, Object?> schema,
  Map<String, Object?> root,
  String place,
  Map<String, String> fields,
) {
  final resolved = _resolved(schema, root);
  final required = resolved['required'] as List? ?? const [];
  final properties =
      resolved['properties'] as Map<String, Object?>? ?? const {};
  for (final MapEntry(key: name, value: described) in properties.entries) {
    final field = place.isEmpty ? name : '$place.$name';
    final property = _resolved(jsonObject(described), root);
    fields[field] =
        '${required.contains(name) ? '' : 'optional '}${_said(property)}';
    _describe(property, root, field, fields);
    final items = property['items'];
    if (items is Map<String, Object?>) {
      final item = _resolved(items, root);
      if (item['type'] == 'object') {
        _describe(item, root, '$field[]', fields);
      } else {
        fields['$field[]'] = _said(item);
      }
    }
  }
}

String _said(Map<String, Object?> schema) {
  final String kind;
  if (schema.containsKey('const')) {
    kind = '=${jsonEncode(schema['const'])}';
  } else if (schema['enum'] case final List<Object?> values) {
    kind = values.map((value) => value ?? 'null').join(' | ');
  } else if (schema['type'] case final Object type) {
    kind = type is List ? type.join(' | ') : '$type';
  } else {
    kind = 'any';
  }
  return [
    kind,
    if (schema['minimum'] case final Object minimum) '>= $minimum',
    if (schema['maximum'] case final Object maximum) '<= $maximum',
    if (schema['pattern'] case final Object pattern) '~ $pattern',
  ].join(' ');
}
