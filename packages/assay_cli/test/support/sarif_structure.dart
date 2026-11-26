/// A check of how a document of the SARIF reporter is built: assay's own
/// description of the part of SARIF 2.1.0 that the reporter writes, and
/// what a description of single fields cannot say.
library;

import 'json_schema.dart';
import 'json_values.dart';

/// Every way in which [document] is not built as a document of the SARIF
/// reporter is, each as one line that starts with the place in the
/// document. Empty when it is built so.
///
/// The check knows the fields the reporter writes and no other, so that a
/// field the reporter starts to write is added here with what the format
/// asks of it:
///
/// - the document: the address of its schema, the version 2.1.0, one run;
/// - the run: the tool with its driver, one invocation, the kind of its
///   columns and its results;
/// - the driver: its name, its version and its rule descriptors, no two of
///   them for one rule;
/// - a rule descriptor: its id, the level of its default configuration,
///   its tier and its source as properties, and the address of its page
///   where it has one;
/// - the descriptor of a rule of security: its tags, texts among which
///   `security` is, and its security severity, a tenth from 0.1 to 10.0
///   written with one decimal as a text, both or neither;
/// - a result: its rule, its level, the text of its message, and one
///   physical location with the address of the file and a region counted
///   from one; where the result has one, a baseline state the format has;
/// - a result of an asset check: a location whose region is the first
///   line alone, with no column and no end, as the file has no line;
/// - a result of a rule: the place of a descriptor of that same rule, and
///   the fingerprint among its partial fingerprints;
/// - a related location of a result, where it has any: an id that no other
///   related location of the result has, a physical location as that of
///   the result, with a region of lines and columns, and a text;
/// - the invocation: whether the run succeeded, and one notification for
///   each configuration error exactly when it did not.
List<String> sarifMismatches(Object? document) {
  final found = mismatches(document, _structure);
  if (found.isNotEmpty) return found;

  final run = jsonObject(jsonList(jsonObject(document)['runs']).single);
  final driver = jsonObject(jsonObject(run['tool'])['driver']);
  final descriptors = jsonObjects(driver['rules']);
  final rules = [for (final rule in descriptors) rule['id']];
  final results = jsonList(run['results']).cast<Map<String, Object?>>();
  return [
    ..._descriptorsOfOneRule(rules),
    ..._securityMismatches(descriptors),
    ..._resultsWithoutTheirRule(results, rules),
    ..._regionMismatches(results, descriptors),
    ..._relatedLocationMismatches(results),
    ..._invocationMismatches(jsonObject(jsonList(run['invocations']).single)),
  ];
}

/// One line for each descriptor among [rules], the rules the descriptors
/// of a driver name, that names a rule another descriptor names before it.
List<String> _descriptorsOfOneRule(List<Object?> rules) {
  const driverPlace = r'$.runs[0].tool.driver';
  return [
    for (final (place, rule) in rules.indexed)
      if (rules.indexOf(rule) < place)
        '$driverPlace.rules[$place].id: names the rule `$rule`, which '
            'another descriptor names',
  ];
}

/// One line for each of [descriptors], the rule descriptors of a driver,
/// that has a security severity and not the tag `security`, or tags and no
/// security severity: code scanning ranks a rule by its severity only as a
/// rule of security, and assay tags no rule but its rules of security.
List<String> _securityMismatches(List<Map<String, Object?>> descriptors) {
  final found = <String>[];
  for (final (place, descriptor) in descriptors.indexed) {
    final properties = jsonObject(descriptor['properties']);
    final where = '\$.runs[0].tool.driver.rules[$place].properties';
    final tags = properties['tags'];
    final hasSeverity = properties.containsKey('security-severity');
    if (hasSeverity && !(tags is List && tags.contains('security'))) {
      found.add('$where: has a `security-severity` but not the tag `security`');
    } else if (!hasSeverity && properties.containsKey('tags')) {
      found.add('$where: has `tags` but no `security-severity`');
    }
  }
  return found;
}

/// The lines on each of [results], the results of a run, that is one of a
/// rule and does not give the place of a descriptor of that rule among
/// [rules], or has no fingerprint.
List<String> _resultsWithoutTheirRule(
  List<Map<String, Object?>> results,
  List<Object?> rules,
) {
  final found = <String>[];
  for (final (place, result) in results.indexed) {
    final ruleIndex = result['ruleIndex'] as int?;
    // A result without the place of a descriptor is that of a compile
    // error, which is no rule and has no fingerprint.
    if (ruleIndex == null) continue;
    final resultPlace = '\$.runs[0].results[$place]';
    if (ruleIndex >= rules.length || rules[ruleIndex] != result['ruleId']) {
      found.add(
        '$resultPlace.ruleIndex: is not the place of a descriptor of '
        '`${result['ruleId']}`',
      );
    }
    if (!result.containsKey('partialFingerprints')) {
      found.add('$resultPlace: has no `partialFingerprints`');
    }
  }
  return found;
}

/// The lines on each of [results], the results of a run whose rule
/// descriptors are [descriptors], whose location has no region, or one of
/// another form than it must have: a result of an asset check is of its
/// file as a whole, and its region is the first line alone; every other
/// result has a region of lines and columns.
List<String> _regionMismatches(
  List<Map<String, Object?>> results,
  List<Map<String, Object?>> descriptors,
) {
  final found = <String>[];
  for (final (place, result) in results.indexed) {
    final ofAsset = _isOfAnAssetCheck(result, descriptors);
    for (final (at, location) in jsonObjects(result['locations']).indexed) {
      final physical = jsonObject(location['physicalLocation']);
      final region = physical['region'];
      final where =
          '\$.runs[0].results[$place].locations[$at].physicalLocation';
      if (region is! Map) {
        found.add('$where: has no `region`');
      } else if (ofAsset && (region.length != 1 || region['startLine'] != 1)) {
        found.add(
          '$where.region: is not the first line alone, and a result of an '
          'asset check is of the whole file',
        );
      } else if (!ofAsset && region.length != _textRegion.length) {
        found.add('$where.region: does not hold ${_textRegion.join(', ')}');
      }
    }
  }
  return found;
}

/// The lines on each related location of [results], the results of a
/// run, whose id another related location of its result has before it, or
/// whose region is not one of lines and columns: a related place is in
/// Dart source.
List<String> _relatedLocationMismatches(List<Map<String, Object?>> results) {
  final found = <String>[];
  for (final (place, result) in results.indexed) {
    final ids = <Object?>{};
    final related = result['relatedLocations'] ?? const <Object?>[];
    for (final (at, location) in jsonObjects(related).indexed) {
      final where = '\$.runs[0].results[$place].relatedLocations[$at]';
      final id = location['id'];
      if (!ids.add(id)) {
        found.add(
          '$where.id: is $id, the id of another related location of the '
          'result',
        );
      }
      final region = jsonObject(location['physicalLocation'])['region'];
      if (region is! Map) {
        found.add('$where.physicalLocation: has no `region`');
      } else if (region.length != _textRegion.length) {
        found.add(
          '$where.physicalLocation.region: does not hold '
          '${_textRegion.join(', ')}',
        );
      }
    }
  }
  return found;
}

/// What the region of a result in Dart source holds.
const _textRegion = ['startLine', 'startColumn', 'endLine', 'endColumn'];

/// Whether [result] is one of a rule whose descriptor among [descriptors]
/// says that it is an asset check.
bool _isOfAnAssetCheck(
  Map<String, Object?> result,
  List<Map<String, Object?>> descriptors,
) {
  final ruleIndex = result['ruleIndex'] as int?;
  if (ruleIndex == null || ruleIndex >= descriptors.length) return false;
  final properties = descriptors[ruleIndex]['properties'];
  return properties is Map && properties['source'] == 'assets';
}

/// One line when [invocation], the invocation of a run, succeeded and has
/// notifications of configuration errors, or did not and has none.
List<String> _invocationMismatches(Map<String, Object?> invocation) {
  final succeeded = jsonBool(invocation['executionSuccessful']);
  return [
    if (succeeded == invocation.containsKey('toolConfigurationNotifications'))
      r'$.runs[0].invocations[0]: '
          '${succeeded ? 'succeeded and has' : 'did not succeed and has no'} '
          '`toolConfigurationNotifications`',
  ];
}

/// The part of SARIF 2.1.0 that the SARIF reporter writes, in assay's own
/// words: each field with what the format asks of it. A field that is not
/// described here is refused.
const _structure = <String, Object?>{
  'type': 'object',
  'required': [r'$schema', 'version', 'runs'],
  'additionalProperties': false,
  'properties': {
    r'$schema': {'type': 'string', 'format': 'uri'},
    'version': {'const': '2.1.0'},
    'runs': {
      'type': 'array',
      'minItems': 1,
      'maxItems': 1,
      'items': {r'$ref': r'#/$defs/run'},
    },
  },
  r'$defs': {
    'run': {
      'type': 'object',
      'required': ['tool', 'invocations', 'columnKind', 'results'],
      'additionalProperties': false,
      'properties': {
        'tool': {
          'type': 'object',
          'required': ['driver'],
          'additionalProperties': false,
          'properties': {
            'driver': {r'$ref': r'#/$defs/driver'},
          },
        },
        'invocations': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 1,
          'items': {r'$ref': r'#/$defs/invocation'},
        },
        'columnKind': {
          'enum': ['utf16CodeUnits', 'unicodeCodePoints'],
        },
        'results': {
          'type': 'array',
          'items': {r'$ref': r'#/$defs/result'},
        },
      },
    },
    'driver': {
      'type': 'object',
      'required': ['name', 'version', 'rules'],
      'additionalProperties': false,
      'properties': {
        'name': {'type': 'string', 'pattern': r'\S'},
        'version': {'type': 'string', 'pattern': r'\S'},
        'rules': {
          'type': 'array',
          'items': {r'$ref': r'#/$defs/descriptor'},
        },
      },
    },
    'descriptor': {
      'type': 'object',
      'required': ['id', 'defaultConfiguration', 'properties'],
      'additionalProperties': false,
      'properties': {
        'id': {'type': 'string'},
        'helpUri': {'type': 'string', 'format': 'uri'},
        'defaultConfiguration': {
          'type': 'object',
          'required': ['level'],
          'additionalProperties': false,
          'properties': {
            'level': {r'$ref': r'#/$defs/level'},
          },
        },
        'properties': {
          'type': 'object',
          'required': ['tier', 'source'],
          'additionalProperties': false,
          'properties': {
            'tier': {
              'enum': ['blocking', 'advisory'],
            },
            'source': {'type': 'string'},
            'tags': {
              'type': 'array',
              'minItems': 1,
              'items': {'type': 'string', 'pattern': r'\S'},
            },
            'security-severity': {
              'type': 'string',
              'pattern': r'^(?:10\.0|[1-9]\.[0-9]|0\.[1-9])$',
            },
          },
        },
      },
    },
    'result': {
      'type': 'object',
      'required': ['ruleId', 'level', 'message', 'locations'],
      'additionalProperties': false,
      'properties': {
        'ruleId': {'type': 'string'},
        'ruleIndex': {'type': 'integer', 'minimum': 0},
        'level': {r'$ref': r'#/$defs/level'},
        'message': {r'$ref': r'#/$defs/message'},
        'locations': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 1,
          'items': {r'$ref': r'#/$defs/location'},
        },
        'relatedLocations': {
          'type': 'array',
          'minItems': 1,
          'items': {r'$ref': r'#/$defs/relatedLocation'},
        },
        'partialFingerprints': {
          'type': 'object',
          'required': ['assayFingerprint/v1'],
          'additionalProperties': false,
          'properties': {
            'assayFingerprint/v1': {
              'type': 'string',
              'pattern': r'^[0-9a-f]{64}$',
            },
          },
        },
        'baselineState': {
          'enum': ['new', 'unchanged', 'updated', 'absent'],
        },
      },
    },
    'location': {
      'type': 'object',
      'required': ['physicalLocation'],
      'additionalProperties': false,
      'properties': {
        'physicalLocation': {r'$ref': r'#/$defs/physicalLocation'},
      },
    },
    'relatedLocation': {
      'type': 'object',
      'required': ['id', 'physicalLocation', 'message'],
      'additionalProperties': false,
      'properties': {
        'id': {'type': 'integer', 'minimum': 0},
        'physicalLocation': {r'$ref': r'#/$defs/physicalLocation'},
        'message': {r'$ref': r'#/$defs/message'},
      },
    },
    'physicalLocation': {
      'type': 'object',
      'required': ['artifactLocation'],
      'additionalProperties': false,
      'properties': {
        'artifactLocation': {
          'type': 'object',
          'required': ['uri', 'uriBaseId'],
          'additionalProperties': false,
          'properties': {
            'uri': {'type': 'string', 'format': 'uri-reference'},
            'uriBaseId': {'type': 'string'},
          },
        },
        'region': {
          'type': 'object',
          'required': ['startLine'],
          'additionalProperties': false,
          'properties': {
            'startLine': {'type': 'integer', 'minimum': 1},
            'startColumn': {'type': 'integer', 'minimum': 1},
            'endLine': {'type': 'integer', 'minimum': 1},
            'endColumn': {'type': 'integer', 'minimum': 1},
          },
        },
      },
    },
    'invocation': {
      'type': 'object',
      'required': ['executionSuccessful'],
      'additionalProperties': false,
      'properties': {
        'executionSuccessful': {'type': 'boolean'},
        'toolConfigurationNotifications': {
          'type': 'array',
          'minItems': 1,
          'items': {
            'type': 'object',
            'required': ['level', 'message'],
            'additionalProperties': false,
            'properties': {
              'level': {r'$ref': r'#/$defs/level'},
              'message': {r'$ref': r'#/$defs/message'},
            },
          },
        },
      },
    },
    'message': {
      'type': 'object',
      'required': ['text'],
      'additionalProperties': false,
      'properties': {
        'text': {'type': 'string', 'pattern': r'\S'},
      },
    },
    'level': {
      'enum': ['none', 'note', 'warning', 'error'],
    },
  },
};
