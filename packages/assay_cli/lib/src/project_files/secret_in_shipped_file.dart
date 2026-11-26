import 'dart:convert';
import 'dart:typed_data';

import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/project_files/project_file_analysis.dart';
import 'package:assay_cli/src/project_files/project_file_facts.dart';
import 'package:assay_cli/src/project_files/shipped_documents.dart';
import 'package:assay_cli/src/project_files/shipped_files.dart';
import 'package:assay_cli/src/project_files/shipped_secrets.dart';
import 'package:yaml/yaml.dart';

/// `secret_in_shipped_file`: a secret in a file that goes out with the
/// app, the pubspec or a declared asset, dot files of a declared directory
/// among them (see [ShippedFiles]).
///
/// It reports a credential of a shape that is secret by itself in any text
/// file; a secret-like value under a credential name in the lines of a
/// `.env`, `.properties` or `.ini` file and in the values of a JSON or
/// YAML file, the pubspec among them; the password in the address of a
/// URL; and a key store shipped as an asset (`.jks`, `.keystore`, `.p12`,
/// `.pfx`) or a `.pem` or `.key` file that holds a private key, as a whole.
/// A key that is public by design, such as the API key of a Firebase app,
/// is never reported, and neither is a label of a translation, which looks
/// like no secret.
///
/// It reads no image and no font, by their extensions; a file with a NUL
/// byte in its first 8 KB, or that is no UTF-8 text, is binary, and it
/// says nothing of one. A JSON or YAML file is read as a document only
/// where its text could hold what only its values show (see
/// [documentNeedsWalk]), so that an animation of a few megabytes is read
/// by its text alone. A text file larger than 1 MB, and a JSON or YAML
/// file that cannot be read as a document where it is read as one, are
/// not judged, and it says so. A message names the kind of a secret and
/// the name it is bound to, never the secret.
final class SecretInShippedFile implements ProjectFileAnalysis {
  /// Creates the check.
  const SecretInShippedFile();

  /// How to fix a result of the check in a declared asset.
  static const howToFixInAsset =
      'Keep it out of the assets: get it from your backend at run time, or '
      'pass it with --dart-define-from-file from a file kept out of version '
      'control; a key that is public by design can stay, kept in the '
      'baseline.';

  /// How to fix a result of the check in the pubspec.
  static const howToFixInPubspec =
      'Keep it out of pubspec.yaml: give it to the tool that reads it from '
      'outside version control, as dart pub token add does for a package '
      'repository.';

  /// How to fix a key store or a file of a private key shipped as an
  /// asset.
  static const howToFixOfKeys =
      'Take the file out of the assets and out of version control; if the '
      'app needs a key at run time, get it from your backend.';

  /// The size of the largest text file the check judges: 1 MB.
  static const int largest = ShippedFiles.largestRead;

  /// How much of the start of a file tells a text from binary data.
  static const int _start = 8 * 1024;

  /// The most characters that a character cut at the end of the start of a
  /// file is read as.
  static const _cutCharacter = 3;

  @override
  ProjectFileCheck get check => ProjectFileCheck.secretInShippedFile;

  @override
  List<ProjectFileFinding> findingsIn(
    ProjectFileFacts facts,
    RuleParameters parameters,
  ) {
    final shipped = ShippedFiles.read(facts.project);
    if (shipped.whyNotKnown case final why?) {
      facts.judgedNoFile(
        check,
        path: ShippedFiles.pubspec,
        why:
            '`${ShippedFiles.pubspec}` $why, so it is not known which files '
            'the app ships: no check judged them, and the baseline keeps the '
            'entries of ${check.key}.',
      );
      return const [];
    }
    return [
      for (final file in shipped.files)
        if (facts.judgesAlone(file.path, listedBy: ShippedFiles.pubspec))
          ..._findingsIn(facts, file),
    ];
  }

  /// What the check finds in [file], read through [facts].
  static List<ProjectFileFinding> _findingsIn(
    ProjectFileFacts facts,
    ShippedFile file,
  ) {
    final path = file.path;
    final format = ShippedFormat.of(path);
    if (format == ShippedFormat.media) return const [];
    if (format == ShippedFormat.keyStore) {
      return [
        if (facts.startOf(path, _start) != null)
          _ofKeys(path, 'This is a key store', 'the keys in it'),
      ];
    }
    final text = _textOf(facts, file);
    if (text == null) return const [];
    if (format == ShippedFormat.keyFile && _holdsPrivateKey(text)) {
      return [_ofKeys(path, 'This is a private key', 'it')];
    }
    final secrets = _secretsIn(text, format, facts: facts, path: path);
    final lines = LineInfo.fromContent(text);
    return [
      for (final secret in secrets)
        ProjectFileFinding(
          path: path,
          range: _rangeOf(secret, lines),
          message: _messageOf(secret, inPubspec: format == .pubspec),
          howToFix: format == .pubspec ? howToFixInPubspec : howToFixInAsset,
          place: secret.place,
        ),
    ];
  }

  /// The text of [file], or `null` for a file that is binary, larger than
  /// [largest], which [facts] are told, or that cannot be read.
  static String? _textOf(ProjectFileFacts facts, ShippedFile file) {
    final path = file.path;
    if (file.size > largest) {
      final start = facts.startOf(path, _start);
      if (start != null && _startsAsText(start)) {
        facts.notChecked(
          path,
          why: '`$path` is larger than 1 MB, so no check judged it.',
        );
      }
      return null;
    }
    final bytes = facts.bytesOf(path);
    if (bytes == null || _holdsNul(bytes)) return null;
    return facts.textOf(path);
  }

  /// Whether [bytes], those of a file or of its start, hold a NUL byte in
  /// their first 8 KB.
  static bool _holdsNul(Uint8List bytes) => bytes.take(_start).contains(0);

  /// Whether [start], the first 8 KB of a file, are a text: they hold no
  /// NUL byte and are UTF-8, but for a character that the end of the start
  /// cuts.
  static bool _startsAsText(Uint8List start) {
    if (_holdsNul(start)) return false;
    final text = utf8.decode(start, allowMalformed: true);
    final whole = text.length > _cutCharacter
        ? text.substring(0, text.length - _cutCharacter)
        : '';
    return !whole.contains(_replacement);
  }

  /// The character that a malformed sequence of UTF-8 is read as.
  static const _replacement = '�';

  /// Whether [text] holds a private key.
  static bool _holdsPrivateKey(String text) =>
      credentialsOfShapeIn(text).any((secret) => secret.kind == _privateKey);

  /// The kind of a private key, as the shapes of credentials name it.
  static const _privateKey = 'a private key';

  /// The secrets of [text], the text of the file at [path] in [format]; a
  /// JSON or YAML file that cannot be read as a document where it needs to
  /// be (see [documentNeedsWalk]) is not judged, and [facts] are told.
  static List<ShippedSecret> _secretsIn(
    String text,
    ShippedFormat format, {
    required ProjectFileFacts facts,
    required String path,
  }) {
    final bound = switch (format) {
      ShippedFormat.keyValueLines => boundInLines(text),
      ShippedFormat.json ||
      ShippedFormat.yaml ||
      ShippedFormat.pubspec => _inValuesOf(text, format),
      _ => const <ShippedSecret>[],
    };
    if (bound == null) {
      final language = format == .json ? 'JSON' : 'YAML';
      facts.notChecked(
        path,
        why: '`$path` is not valid $language, so no check judged it.',
      );
      return const [];
    }
    return ShippedSecret.firstOf([
      credentialsOfShapeIn(text),
      passwordsInAddressesIn(text),
      bound,
    ]);
  }

  /// The secrets in the values of [text], a JSON or YAML document in
  /// [format], that only a walk of the document finds: none where it needs
  /// no walk, which reads no document; `null` where it needs one and is no
  /// document.
  static List<ShippedSecret>? _inValuesOf(String text, ShippedFormat format) {
    if (!documentNeedsWalk(text)) return const [];
    final document = _documentOf(text);
    return document == null
        ? null
        : secretsInDocument(document, isPubspec: format == .pubspec);
  }

  static YamlNode? _documentOf(String text) {
    try {
      return loadYamlNode(text);
    } on YamlException {
      // A file that is not valid JSON or YAML is not judged.
      return null;
    }
  }

  static ViolationRange _rangeOf(ShippedSecret secret, LineInfo lines) {
    final start = lines.getLocation(secret.start);
    final end = lines.getLocation(secret.end);
    return ViolationRange(
      startLine: start.lineNumber,
      startColumn: start.columnNumber,
      endLine: end.lineNumber,
      endColumn: end.columnNumber,
    );
  }

  /// What a result of [secret] says, in the pubspec where [inPubspec] and
  /// else in a declared asset.
  static String _messageOf(ShippedSecret secret, {required bool inPubspec}) {
    final what = switch (secret) {
      ShippedSecret(inAddress: true) =>
        '${secret.kind} in the address of a URL',
      ShippedSecret(:final boundTo?) => "${secret.kind} bound to '$boundTo'",
      _ => secret.kind,
    };
    return inPubspec
        ? 'This is $what, written into pubspec.yaml: whoever can read the '
              'project has it.'
        : 'This is $what in a file the app ships: whoever has the app has '
              'it.';
  }

  /// A result of the file at [path] as a whole, which [what] says it is,
  /// and of which whoever has the app has [whose].
  static ProjectFileFinding _ofKeys(String path, String what, String whose) =>
      ProjectFileFinding.ofTheWholeFile(
        path: path,
        message: '$what, shipped as an asset: whoever has the app has $whose.',
        howToFix: howToFixOfKeys,
      );
}
