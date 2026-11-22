/// A check of a JSON document against a description written as a JSON
/// Schema, for the small part of that vocabulary that assay's own
/// descriptions use: the description of its result schema, and the
/// description of what its SARIF reporter writes.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'fixtures.dart';

/// The description of result schema version 1 that `assay_cli` ships.
Map<String, Object?> readResultSchema() =>
    jsonDecode(
          File(
            p.join(
              packageRoot(),
              'lib',
              'schema',
              'assay_result_1.schema.json',
            ),
          ).readAsStringSync(),
        )
        as Map<String, Object?>;

/// Every way in which [document] does not match [schema], each as one line
/// that starts with the place in the document. Empty when it matches.
///
/// Throws an [UnsupportedError] when [schema] uses a keyword this check does
/// not know, so that no part of a description goes unchecked.
List<String> mismatches(Object? document, Map<String, Object?> schema) {
  final found = <String>[];
  _check(document, schema, schema, r'$', found);
  return found;
}

/// The fields that [schema] describes, each by its place and with what the
/// description says of it.
///
/// A place is written like `violations[].range.startLine`. What is said of a
/// field is its type, or its allowed values joined by ` | `, or `=` and its
/// one value; then ` >= ` and its minimum, and ` ~ ` and its pattern, where
/// it has one. `optional ` stands in front when a document may leave the
/// field out.
Map<String, String> describedFields(Map<String, Object?> schema) {
  final fields = <String, String>{};
  _describe(schema, schema, '', fields);
  return fields;
}

const _annotations = {r'$schema', 'title', 'description', r'$defs'};

void _check(
  Object? value,
  Map<String, Object?> schema,
  Map<String, Object?> root,
  String place,
  List<String> found,
) {
  for (final MapEntry(key: keyword, value: argument) in schema.entries) {
    switch (keyword) {
      case _ when _annotations.contains(keyword):
        break;
      case r'$ref':
        _check(value, _resolve(argument, root), root, place, found);
      case 'type':
        final types = argument is List ? argument : [argument];
        if (!types.any((type) => _isOfType(value, type))) {
          found.add('$place: is not of type ${types.join(' or ')}');
        }
      case 'const':
        if (value != argument) {
          found.add('$place: is not ${jsonEncode(argument)}');
        }
      case 'enum':
        if (!(argument! as List).contains(value)) {
          found.add('$place: is none of ${jsonEncode(argument)}');
        }
      case 'required':
        if (value is Map) {
          for (final name in argument! as List) {
            if (!value.containsKey(name)) found.add('$place: has no `$name`');
          }
        }
      case 'properties':
        if (value is Map) {
          for (final MapEntry(key: name, value: property)
              in (argument! as Map<String, Object?>).entries) {
            if (!value.containsKey(name)) continue;
            _check(
              value[name],
              property! as Map<String, Object?>,
              root,
              '$place.$name',
              found,
            );
          }
        }
      case 'items':
        if (value is List) {
          for (final (index, item) in value.indexed) {
            _check(
              item,
              argument! as Map<String, Object?>,
              root,
              '$place[$index]',
              found,
            );
          }
        }
      case 'additionalProperties':
        if (argument != false) {
          throw UnsupportedError(
            'The check does not know `$keyword: $argument`.',
          );
        }
        if (value is Map) {
          final described =
              schema['properties'] as Map<String, Object?>? ?? const {};
          for (final name in value.keys) {
            if (described.containsKey(name)) continue;
            found.add('$place: has the field `$name`, which is not described');
          }
        }
      case 'minItems':
        if (value is List && value.length < (argument! as int)) {
          found.add('$place: has fewer than $argument elements');
        }
      case 'maxItems':
        if (value is List && value.length > (argument! as int)) {
          found.add('$place: has more than $argument elements');
        }
      case 'minimum':
        if (value is num && value < (argument! as num)) {
          found.add('$place: is less than $argument');
        }
      case 'format':
        if (value is String && !_isOfFormat(value, argument)) {
          found.add('$place: is not ${_formats[argument]}');
        }
      case 'pattern':
        if (value is String && !RegExp(argument! as String).hasMatch(value)) {
          found.add('$place: does not match $argument');
        }
      default:
        throw UnsupportedError(
          'The check does not know the keyword `$keyword`.',
        );
    }
  }
}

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
  'boolean' => value is bool,
  'null' => value == null,
  _ => throw UnsupportedError('The check does not know the type `$type`.'),
};

Map<String, Object?> _resolve(Object? reference, Map<String, Object?> root) {
  const prefix = r'#/$defs/';
  if (reference is! String || !reference.startsWith(prefix)) {
    throw UnsupportedError('The check does not follow `$reference`.');
  }
  final definitions = root[r'$defs']! as Map<String, Object?>;
  return definitions[reference.substring(prefix.length)]!
      as Map<String, Object?>;
}

void _describe(
  Map<String, Object?> schema,
  Map<String, Object?> root,
  String place,
  Map<String, String> fields,
) {
  final resolved = schema.containsKey(r'$ref')
      ? _resolve(schema[r'$ref'], root)
      : schema;
  final required = resolved['required'] as List? ?? const [];
  final properties =
      resolved['properties'] as Map<String, Object?>? ?? const {};
  for (final MapEntry(key: name, value: described) in properties.entries) {
    final field = place.isEmpty ? name : '$place.$name';
    var property = described! as Map<String, Object?>;
    if (property.containsKey(r'$ref')) {
      property = _resolve(property[r'$ref'], root);
    }
    fields[field] =
        '${required.contains(name) ? '' : 'optional '}${_said(property)}';
    _describe(property, root, field, fields);
    final items = property['items'];
    if (items is Map<String, Object?>) {
      final item = items.containsKey(r'$ref')
          ? _resolve(items[r'$ref'], root)
          : items;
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
    if (schema['pattern'] case final Object pattern) '~ $pattern',
  ].join(' ');
}
