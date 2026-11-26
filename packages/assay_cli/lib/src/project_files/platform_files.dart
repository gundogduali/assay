import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/project_files/project_file_analysis.dart';
import 'package:assay_cli/src/project_files/project_file_facts.dart';
import 'package:assay_cli/src/project_files/property_list.dart';
import 'package:assay_cli/src/project_files/xml_elements.dart';
import 'package:assay_cli/src/project_files/xml_reader.dart';

/// One platform file of the app read as XML: its path relative to the
/// project root, its root element, and its lines, of which the place of a
/// result in it is made.
final class PlatformDocument {
  PlatformDocument._(this.path, String text, this.root)
    : _lines = LineInfo.fromContent(text);

  /// The path of the file relative to the project root, with forward
  /// slashes.
  final String path;

  /// The root element of the file.
  final XmlElement root;

  final LineInfo _lines;

  /// A result of a check in the file, from [start] up to [end] of its text,
  /// that says [message] and [howToFix], placed at the path of the element
  /// that [start] is in (see [elementPathAt]).
  ProjectFileFinding findingAt(
    int start,
    int end, {
    required String message,
    required String howToFix,
  }) {
    final first = _lines.getLocation(start);
    final last = _lines.getLocation(end);
    return ProjectFileFinding(
      path: path,
      range: ViolationRange(
        startLine: first.lineNumber,
        startColumn: first.columnNumber,
        endLine: last.lineNumber,
        endColumn: last.columnNumber,
      ),
      message: message,
      howToFix: howToFix,
      place: elementPathAt(start),
    );
  }

  /// The path from the root of the element that the offset [at] of the
  /// text is in, its start tag or what it holds: the local name of each
  /// element, with the value of its `android:name` in brackets where it has
  /// one, as `manifest/application/service[.Sync]`. It names the element of
  /// an attribute whatever else its start tag holds.
  String elementPathAt(int at) {
    final names = <String>[];
    for (XmlElement? element = root; element != null;) {
      final name = element.attribute('name', namespace: androidNamespace);
      names.add(
        name == null
            ? element.localName
            : '${element.localName}[${name.value}]',
      );
      element = element.children
          .where((child) => child.start <= at && at < child.end)
          .firstOrNull;
    }
    return names.join('/');
  }
}

/// The platform files of the app at the project root that the project-file
/// checks read, and how they read them.
///
/// They read the Android app module at `android/app`: the manifest of the
/// main source set and that of the release build type, and the network
/// security configuration a manifest names, never the manifests of the
/// `debug` and `profile` source sets, which a release build does not hold;
/// and the `Info.plist` of the iOS and the macOS app, `ios/Runner/` and
/// `macos/Runner/`. A file that is there and cannot be judged, one that is
/// no UTF-8 text, no well-formed XML, a binary property list or no property
/// list of a dictionary, is not checked, and the facts of the run are told
/// so and why, once for every check that reads it.
abstract final class PlatformFiles {
  /// The manifest of the main source set.
  static const mainManifest = 'android/app/src/main/AndroidManifest.xml';

  /// The manifest of the release build type, which a release build merges
  /// into the main one, its attributes of the application winning.
  static const releaseManifest = 'android/app/src/release/AndroidManifest.xml';

  /// The manifests that a release build is made of: the main one and the
  /// release one.
  static const List<String> releaseManifests = [mainManifest, releaseManifest];

  /// The `Info.plist` files of the iOS and the macOS app.
  static const infoPlists = [
    'ios/Runner/Info.plist',
    'macos/Runner/Info.plist',
  ];

  /// The manifests that a release build is made of and that are there and
  /// can be read, through [facts]: the main one first, the release one
  /// after it.
  static List<PlatformDocument> releaseManifestsIn(ProjectFileFacts facts) => [
    for (final path in releaseManifests) ?xmlIn(facts, path),
  ];

  /// The network security configuration that [reference], the value of
  /// `android:networkSecurityConfig`, names as a release build has it, read
  /// through [facts]: `@xml/<name>` is `res/xml/<name>.xml` of the release
  /// build type where it has one, which a release build takes over that of
  /// the main source set, and else of the main source set. A reference of
  /// another form, and a file that is not there, give `null`.
  static PlatformDocument? networkSecurityConfigurationIn(
    ProjectFileFacts facts,
    String reference,
  ) {
    final name = _xmlResource.firstMatch(reference.trim())?[1];
    if (name == null) return null;
    for (final sourceSet in const ['release', 'main']) {
      final path = 'android/app/src/$sourceSet/res/xml/$name.xml';
      if (facts.bytesOf(path) != null) return xmlIn(facts, path);
    }
    return null;
  }

  /// A reference to a resource of XML, with its name.
  static final _xmlResource = RegExp(r'^@xml/([A-Za-z0-9_.]+)$');

  /// The `Info.plist` files of the apps that are there and can be read,
  /// through [facts], each with the dictionary it holds.
  static List<(PlatformDocument, PlistDictionary)> infoPlistsIn(
    ProjectFileFacts facts,
  ) => [for (final path in infoPlists) ?_propertyListIn(facts, path)];

  /// The file at [path] read as XML through [facts], or `null` where there
  /// is none, and where it cannot be judged, which [facts] are told.
  static PlatformDocument? xmlIn(ProjectFileFacts facts, String path) {
    final text = _textIn(facts, path);
    if (text == null) return null;
    try {
      return PlatformDocument._(path, text, readXml(text));
    } on XmlFormatException catch (error) {
      facts.notChecked(
        path,
        why: _because(path, 'is not well-formed XML', error, text),
      );
      return null;
    }
  }

  static String? _textIn(ProjectFileFacts facts, String path) {
    final bytes = facts.bytesOf(path);
    if (bytes == null) return null;
    final text = facts.textOf(path);
    if (text == null) {
      facts.notChecked(
        path,
        why: '`$path` is no UTF-8 text, so no check judged it.',
      );
    }
    return text;
  }

  static (PlatformDocument, PlistDictionary)? _propertyListIn(
    ProjectFileFacts facts,
    String path,
  ) {
    final bytes = facts.bytesOf(path);
    if (bytes == null) return null;
    if (String.fromCharCodes(bytes.take(_binaryStart.length)) == _binaryStart) {
      facts.notChecked(
        path,
        why: '`$path` is a binary property list, so no check judged it.',
      );
      return null;
    }
    final document = xmlIn(facts, path);
    if (document == null) return null;
    try {
      return switch (readPropertyList(document.root)) {
        final PlistDictionary dictionary => (document, dictionary),
        final other => throw XmlFormatException(
          'Its value is no dictionary',
          other.element.start,
        ),
      };
    } on XmlFormatException catch (error) {
      final text = facts.textOf(path) ?? '';
      facts.notChecked(
        path,
        why: _because(path, 'is no property list', error, text),
      );
      return null;
    }
  }

  /// How a property list in the binary format starts.
  static const _binaryStart = 'bplist';

  /// Why the file at [path], whose text is [text], is not checked: it
  /// [what], as [error] shows.
  static String _because(
    String path,
    String what,
    XmlFormatException error,
    String text,
  ) {
    final line = LineInfo.fromContent(text).getLocation(error.offset);
    return '`$path` $what, so no check judged it: ${error.message}, at line '
        '${line.lineNumber}.';
  }
}
