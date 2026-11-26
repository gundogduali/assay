import 'package:assay/assay.dart';
import 'package:assay_cli/src/project_files/shipped_secrets.dart';
import 'package:yaml/yaml.dart';

/// Whether the JSON or YAML document of [text], as it is written, needs to
/// be walked (see [secretsInDocument]) for the secrets that reading [text]
/// does not find: a secret bound to a credential name, which needs one of
/// the words of such a name (see [mayHoldCredentialName]); and a text of a
/// credential shape that a value holds as the text does not write it, by
/// an escape, which a backslash starts, or after the colon of a quoted
/// key with no space, as YAML lets a value of a flow mapping follow it,
/// where the shape of a Telegram bot token takes no colon before it. Every
/// other text of a shape in a value is a text of the document as it is
/// written, between characters that no shape takes beside it.
bool documentNeedsWalk(String text) =>
    text.contains(r'\') ||
    _telegramTokenAfterColon.hasMatch(text) ||
    mayHoldCredentialName(text);

/// The start of a Telegram bot token right after a colon.
final _telegramTokenAfterColon = RegExp(':[0-9]{8,10}:AA');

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
///
/// A list or a map that aliases reach again is walked once, as what it
/// binds is the same wherever it is reached, but where its keys are the
/// names of packages once and bind once: a document of aliases of aliases
/// takes no longer than its text. A text is judged at each place it is
/// reached, under the name it has there.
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

  /// The lists and maps walked, by whether their keys were the names of
  /// packages: each is walked once in either way.
  final ({Set<YamlNode> binding, Set<YamlNode> naming}) _walked = (
    binding: Set.identity(),
    naming: Set.identity(),
  );

  /// The sections of a pubspec whose keys are the names of packages.
  static const _dependencies = {
    'dependencies',
    'dev_dependencies',
    'dependency_overrides',
  };

  /// Walks [node], the value of the key [name], or of none, [depth] maps
  /// below the top of the document, at [place]: the keys down to it,
  /// joined by `/`.
  void of(
    YamlNode node, {
    required String? name,
    required int depth,
    String place = '',
  }) {
    switch (node) {
      case YamlMap():
        _ofMap(node, name: name, depth: depth, place: place);
      case YamlList(:final nodes):
        if (!_firstWalkOf(node, namesPackages: false)) return;
        for (final item in nodes) {
          of(item, name: null, depth: depth + 1, place: place);
        }
      case YamlScalar(value: final String text, :final span):
        _judge(
          text,
          (start: span.start.offset, end: span.end.offset),
          name: name,
          place: place,
        );
    }
  }

  /// Walks [map], the value of the key [name], [depth] maps below the top
  /// of the document at [place], as [of] walks a node: each value under its
  /// key, which binds none where the keys of [map] are names of packages.
  void _ofMap(
    YamlMap map, {
    required String? name,
    required int depth,
    required String place,
  }) {
    final namesPackages = _namesPackages(name, depth);
    if (!_firstWalkOf(map, namesPackages: namesPackages)) return;
    for (final MapEntry(:key, :value) in map.nodes.entries) {
      final keyName = switch (key) {
        YamlScalar(value: final String text) => text,
        _ => null,
      };
      of(
        value,
        name: namesPackages ? null : keyName,
        depth: depth + 1,
        place: [if (place.isNotEmpty) place, keyName ?? ''].join('/'),
      );
    }
  }

  /// Whether the keys of a map under the key [parent], [depth] maps below
  /// the top, are the names of packages, which bind nothing: those of a
  /// section of the dependencies of a pubspec.
  bool _namesPackages(String? parent, int depth) =>
      _isPubspec && depth == 1 && _dependencies.contains(parent);

  /// Whether [node], a list or a map, is walked here for the first time
  /// with its keys as the names of packages, [namesPackages], or not; it
  /// is walked now.
  bool _firstWalkOf(YamlNode node, {required bool namesPackages}) =>
      (namesPackages ? _walked.naming : _walked.binding).add(node);

  /// Keeps what [text], a value written [at] these offsets under the key
  /// [name] at [place], holds of a secret: a credential of its shape, else
  /// a secret bound to a credential name.
  void _judge(
    String text,
    ({int start, int end}) at, {
    required String? name,
    required String place,
  }) {
    if (credentialShapeIn(text) case final shape?) {
      _found.shapes.add(
        ShippedSecret(
          start: at.start,
          end: at.end,
          kind: shape.kind,
          place: place,
        ),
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
            place: place,
          ),
        );
      }
    }
  }
}
