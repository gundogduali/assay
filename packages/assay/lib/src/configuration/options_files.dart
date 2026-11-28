import 'package:analyzer/file_system/file_system.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/configuration_reader.dart' as reader;
import 'package:assay/src/configuration/exclusions.dart';
import 'package:assay/src/configuration/generated_code.dart';
import 'package:assay/src/rule_registry.dart';
import 'package:path/path.dart' as p;

/// The options files of one project on a file system: its root options file,
/// and every file the `include:` chain of that file reaches.
///
/// Both hosts read the configuration through it, so that an `include:` names
/// the same file in each. A host says where the root options file is and how
/// a `package:` address is resolved for the project; the rest is the same.
final class OptionsFiles {
  /// Creates the options files of the project whose root options file is at
  /// the absolute path [rootOptionsFile], on the file system
  /// [resourceProvider].
  ///
  /// [packageFileOf] gives the path of the file at a `package:` address, or
  /// `null` when the project has no such package: the analyzer's own answer
  /// for the project.
  OptionsFiles({
    required this.rootOptionsFile,
    required ResourceProvider resourceProvider,
    required String? Function(Uri address) packageFileOf,
  }) : _provider = resourceProvider,
       _packageFileOf = packageFileOf;

  /// The name of the options file that configures a project.
  static const fileName = 'analysis_options.yaml';

  /// The absolute path of the project's root options file. The directory it
  /// is in is the project root.
  final String rootOptionsFile;

  final ResourceProvider _provider;
  final String? Function(Uri address) _packageFileOf;

  p.Context get _pathContext => _provider.pathContext;

  /// The configuration of the project, checked against [rules].
  ///
  /// The reader is given the root options file and every file its `include:`
  /// chain reaches. A project with no root options file is read as one with
  /// an empty file. A root options file that is there and cannot be read,
  /// because it is not text in UTF-8 or because a directory has its name,
  /// is a configuration error, and not a project that adopts no preset.
  Configuration readConfiguration(RuleRegistry rules) =>
      reader.readConfiguration(
        optionsFile: rootOptionsAddress,
        text: rootOptionsText,
        readIncluded: textOf,
        rules: rules,
      );

  /// The text of the root options file as the reader is given it: the
  /// empty text where there is no such file, and `null` where what is at
  /// its path cannot be read.
  String? get rootOptionsText {
    final text = _read(rootOptionsFile);
    if (text != null) return text;
    return _provider.getResource(rootOptionsFile).exists ? null : '';
  }

  /// The address of the project's root options file: the one the reader
  /// knows it by.
  Uri get rootOptionsAddress => _pathContext.toUri(rootOptionsFile);

  /// The text of the options file at [address], as the reader is given it:
  /// the root options file by its [rootOptionsAddress], or a file that an
  /// `include:` names. `null` when the address is of no file, when there is
  /// no such file and when it cannot be read.
  String? textOf(Uri address) {
    final path = pathOf(address);
    return path == null ? null : _read(path);
  }

  /// The name of the file that makes the directory it is in the root of a
  /// package.
  static const pubspecName = 'pubspec.yaml';

  /// The excluded paths of [configuration], a configuration of this project.
  /// The root of a package is a directory that holds a pubspec on this file
  /// system, and the start of a Dart file, which says whether it declares
  /// itself generated code, is read from this file system as well (see
  /// [leadingTextOfFile]).
  Exclusions exclusionsOf(Configuration configuration) => Exclusions(
    configuration,
    pathOf: pathOf,
    files: FileSystemAnswers(
      isPackageRoot: (directory) =>
          _provider.getFile(_pathContext.join(directory, pubspecName)).exists,
      leadingTextOf: (path) => leadingTextOfFile(_provider, path),
    ),
    pathContext: _pathContext,
  );

  /// The path of the file at [address], or `null` when the address is of no
  /// file: a `package:` address of a package the project does not have, or an
  /// address that is neither of a package nor of a file.
  String? pathOf(Uri address) => switch (address.scheme) {
    'file' => _pathContext.fromUri(address),
    'package' => _packageFileOf(address),
    _ => null,
  };

  /// The text of the file at [path], or `null` when there is no such file or
  /// it cannot be read.
  String? _read(String path) {
    final file = _provider.getFile(path);
    if (!file.exists) return null;
    try {
      return file.readAsStringSync();
    } on FileSystemException {
      return null;
    }
  }
}
