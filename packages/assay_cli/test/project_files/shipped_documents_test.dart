/// The walk of the values of a JSON or YAML document that the check of the
/// shipped files reads: the nodes it visits, once each, and the names they
/// are bound to.
library;

import 'package:assay_cli/src/project_files/shipped_documents.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  group('the walk of a document', () {
    test('walks a collection that aliases reach again once, so that a '
        'small document of nested aliases takes no time', () {
      final document = loadYamlNode(_nestedAliases(levels: 7));

      final clock = Stopwatch()..start();
      final found = secretsInDocument(document, isPubspec: false);

      expect(clock.elapsed, lessThan(const Duration(seconds: 1)));
      expect(found.map((secret) => secret.boundTo), ['password']);
    });

    test('judges a value that an alias gives a credential name under that '
        'name, though its anchor gave it another', () {
      final document = loadYamlNode(
        'label: &shared "$_secret"\n'
        'password: *shared\n',
      );

      final found = secretsInDocument(document, isPubspec: false);

      expect(found.map((secret) => (secret.boundTo, secret.start)), [
        ('password', 'label: '.length),
      ]);
    });

    test('binds nothing to the names of the packages of a pubspec, and binds '
        'the keys of their map where an alias puts it elsewhere', () {
      final document = loadYamlNode(
        'dependencies: &packages\n'
        '  secret_token: "$_secret"\n'
        'settings:\n'
        '  shared: *packages\n',
      );

      final found = secretsInDocument(document, isPubspec: true);

      expect(found.map((secret) => secret.boundTo), ['secret_token']);
    });
  });
}

/// A secret value of no provider's shape.
const _secret = 'Q7vX2mLp9sKd4RtZwB';

/// A YAML document of a map with a secret, and [levels] lists of ten
/// aliases each of the one before: some 450 bytes for seven levels, whose
/// last list reaches the map ten million times.
String _nestedAliases({required int levels}) => [
  'l0: &l0 {password: "$_secret"}',
  for (var level = 1; level <= levels; level++)
    'l$level: &l$level [${List.filled(10, '*l${level - 1}').join(', ')}]',
  '',
].join('\n');
