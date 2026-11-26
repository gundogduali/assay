import 'package:assay/assay.dart';
import 'package:assay_cli/src/project_files/shipped_secrets.dart';
import 'package:yaml/yaml.dart';

/// The secrets in the values of [document], a JSON or YAML document as
/// `package:yaml` reads it, each at the value as it is written, with its
/// quotes: a text of a credential shape, whose line ends JSON may escape,
/// under any key; and a secret-like text under a credential name, the key
/// it is bound to, such as `certificate_password` under `msix_config`.
///
/// Only a text counts: a number, a list or a map under a credential name
/// is none. The keys right under `dependencies`, `dev_dependencies` and
/// `dependency_overrides` of a pubspec, [isPubspec], are the names of
/// packages and bind nothing, though the address of a hosted package below
/// them is read.
List<ShippedSecret> secretsInDocument(
  YamlNode document, {
  required bool isPubspec,
}) {
  final found = (shapes: <ShippedSecret>[], bound: <ShippedSecret>[]);
  _Walk(found, isPubspec: isPubspec).of(document, name: null, depth: 0);
  return ShippedSecret.firstOf([found.shapes, found.bound]);
}

/// The secrets a walk of a document found: by their shape, and bound to a
/// name.
typedef _Found = ({List<ShippedSecret> shapes, List<ShippedSecret> bound});

/// A walk of the nodes of one document.
final class _Walk {
  _Walk(this._found, {required bool isPubspec}) : _isPubspec = isPubspec;

  final _Found _found;
  final bool _isPubspec;

  /// The sections of a pubspec whose keys are the names of packages.
  static const _dependencies = {
    'dependencies',
    'dev_dependencies',
    'dependency_overrides',
  };

  /// Walks [node], the value of the key [name], or of none, [depth] maps
  /// below the top of the document.
  void of(YamlNode node, {required String? name, required int depth}) {
    switch (node) {
      case YamlMap(:final nodes):
        for (final MapEntry(:key, :value) in nodes.entries) {
          final keyName = switch (key) {
            YamlScalar(value: final String text) => text,
            _ => null,
          };
          of(value, name: _bindingOf(keyName, name, depth), depth: depth + 1);
        }
      case YamlList(:final nodes):
        for (final item in nodes) {
          of(item, name: null, depth: depth + 1);
        }
      case YamlScalar(value: final String text, :final span):
        _judge(text, (start: span.start.offset, end: span.end.offset), name);
    }
  }

  /// The name that [key], a key of a map under the key [parent], binds its
  /// value to, [depth] maps below the top: none for the name of a package
  /// in a section of the dependencies of a pubspec.
  String? _bindingOf(String? key, String? parent, int depth) =>
      _isPubspec && depth == 1 && _dependencies.contains(parent) ? null : key;

  /// Keeps what [text], a value written [at] these offsets under the key
  /// [name], holds of a secret: a credential of its shape, else a secret
  /// bound to a credential name.
  void _judge(String text, ({int start, int end}) at, String? name) {
    if (credentialShapeIn(text) case final shape?) {
      _found.shapes.add(
        ShippedSecret(start: at.start, end: at.end, kind: shape.kind),
      );
      return;
    }
    if (name == null) return;
    if (credentialKindOf(name) case final kind?) {
      if (looksLikeSecretValue(text, name: name)) {
        _found.bound.add(
          ShippedSecret(
            start: at.start,
            end: at.end,
            kind: kind,
            boundTo: name,
          ),
        );
      }
    }
  }
}
