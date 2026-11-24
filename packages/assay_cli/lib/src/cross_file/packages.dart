import 'package:assay_cli/src/project/project.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// What the pubspec of a package says of it, as the cross-file checks read
/// it (see [ProjectPackages.readPubspec]).
typedef PubspecReading = ({
  bool notPublished,
  bool inWorkspace,
  String? name,
  String? whyNotKnown,
});

/// One package of a project, as the cross-file checks see it: its root,
/// and whether it has a public API to protect.
@immutable
final class DartPackage {
  /// Creates the package whose root is the absolute [root].
  const DartPackage({
    required this.root,
    required this.isPublishable,
    this.isMemberOfAnOuterWorkspace = false,
    this.name,
    this.whyTypeIsNotKnown,
  });

  /// The absolute path of the directory that holds the package's pubspec.
  final String root;

  /// The name the package's pubspec gives it, or `null` where it gives
  /// none or cannot be read.
  final String? name;

  /// Whether the package can be published, and so has a public API that
  /// others use and the project cannot see: a package whose pubspec says
  /// `publish_to: none` cannot, and every other one can, one with no
  /// `publish_to` line among them. Of a package whose type is not known
  /// (see [whyTypeIsNotKnown]) it says that it can.
  final bool isPublishable;

  /// Why it is not known whether the package can be published, or `null`
  /// where it is known: its pubspec cannot be read as a YAML map that
  /// names the package, as a pubspec being edited may for a moment be. No
  /// cross-file check judges the Dart files of such a package, since what
  /// is its public API decides what they report.
  final String? whyTypeIsNotKnown;

  /// Whether it is known whether the package can be published.
  bool get isTypeKnown => whyTypeIsNotKnown == null;

  /// Whether the package is the project itself and a member of a pub
  /// workspace whose root is above the project (its pubspec says
  /// `resolution: workspace`): the other members of the workspace can use
  /// what it exports, and the project does not hold them.
  final bool isMemberOfAnOuterWorkspace;

  /// Whether code that the project does not hold can use what the package
  /// exports: a publishable package, and a member of an outer workspace.
  bool get hasPublicApi => isPublishable || isMemberOfAnOuterWorkspace;
}

/// The policy of the cross-file checks by the type of package, in one
/// place: which package each Dart file of a project is in, and what of a
/// package is its public API.
///
/// A package marked `publish_to: none` has no public API to protect. In a
/// publishable package the public libraries, every Dart file in `lib/`
/// outside `lib/src/`, are its API, and what they export is left out of
/// the results. A package with no `publish_to` line counts as publishable,
/// so dead code in an unmarked internal package can be missed. A project
/// that is one member of a pub workspace whose root is above it has a
/// public API too, as a publishable package has: the other members use it
/// from outside the project. A package whose pubspec cannot be read as a
/// YAML map that names it is of no known type, and no cross-file check
/// judges its Dart files: what they report would depend on the type.
final class ProjectPackages {
  /// Creates the packages of the project at hand.
  ProjectPackages(this.project);

  /// The project.
  final Project project;

  /// The package of each directory asked about, or `null` for a directory
  /// in no package.
  final Map<String, DartPackage?> _byDirectory = {};

  /// The package the file at the absolute [path] is in: the one whose root
  /// is the nearest directory above the file, inside the project, that
  /// holds a `pubspec.yaml`. `null` for a file in no package.
  DartPackage? packageOf(String path) =>
      _packageOfDirectory(project.pathContext.dirname(path));

  /// The path of the file at the absolute [path] relative to the root of
  /// its package, with forward slashes; relative to the project root for a
  /// file in no package.
  String pathInPackage(String path) {
    final root = packageOf(path)?.root ?? project.root;
    final context = project.pathContext;
    return p.posix.joinAll(context.split(context.relative(path, from: root)));
  }

  /// Whether the file at the absolute [path] is a public library of a
  /// package with a public API (see [DartPackage.hasPublicApi]): in its
  /// `lib/` directory and not in `lib/src/`.
  bool isPublicLibrary(String path) {
    if (packageOf(path)?.hasPublicApi != true) return false;
    final inPackage = pathInPackage(path);
    return inPackage.startsWith('lib/') && !inPackage.startsWith('lib/src/');
  }

  /// The absolute path of the file that [address], a `package:` address,
  /// names in a package of the project by the name its pubspec gives it:
  /// `package:<name>/<rest>` names `<rest>` in the package's `lib/`
  /// directory. `null` for any other address. The analyzer finds such a
  /// file through the package configuration of the importing file, which
  /// does not know a nested package whose packages were not fetched.
  String? pathOfPackageAddress(Uri address) {
    final segments = address.pathSegments;
    if (!address.isScheme('package') || segments.length < 2) return null;
    final root = _rootsByName[segments.first];
    if (root == null) return null;
    final context = project.pathContext;
    return context.normalize(
      context.joinAll([root, 'lib', ...segments.skip(1)]),
    );
  }

  /// The root of each package of the project that its pubspec names, by
  /// that name; found when first asked for.
  late final Map<String, String> _rootsByName = {
    for (final package in _packagesOfDartFiles)
      if (package case DartPackage(:final name?, :final root)) name: root,
  };

  /// Whether the file at the absolute [path] is in a package whose type is
  /// not known (see [DartPackage.whyTypeIsNotKnown]).
  bool isInPackageOfUnknownType(String path) =>
      packageOf(path)?.isTypeKnown == false;

  /// The packages that hold a Dart file of the project and whose type is
  /// not known, in the order of their roots.
  List<DartPackage> get ofUnknownType => [
    for (final package in _packagesOfDartFiles)
      if (!package.isTypeKnown) package,
  ]..sort((a, b) => a.root.compareTo(b.root));

  /// The packages that hold a Dart file of the project; found when first
  /// asked for.
  late final Set<DartPackage> _packagesOfDartFiles = {
    for (final path in project.dartFiles()) ?packageOf(path),
  };

  DartPackage? _packageOfDirectory(String directory) {
    if (_byDirectory.containsKey(directory)) return _byDirectory[directory];
    final context = project.pathContext;
    final pubspec = context.join(directory, 'pubspec.yaml');
    final DartPackage? package;
    if (project.exists(pubspec)) {
      final (:notPublished, :inWorkspace, :name, :whyNotKnown) = readPubspec(
        project.textOf(pubspec),
      );
      package = DartPackage(
        root: directory,
        isPublishable: !notPublished,
        isMemberOfAnOuterWorkspace: inWorkspace && directory == project.root,
        name: name,
        whyTypeIsNotKnown: whyNotKnown,
      );
    } else if (directory == project.root || !project.contains(directory)) {
      package = null;
    } else {
      package = _packageOfDirectory(context.dirname(directory));
    }
    return _byDirectory[directory] = package;
  }

  /// Whether [pubspec], the text of a pubspec, says `publish_to: none`,
  /// whether it says `resolution: workspace`, the name it gives, and why
  /// the type of its package is not known, `null` where it is. One that is
  /// not a YAML map that names the package says neither, and the type of
  /// its package is not known: one that cannot be read, which is read as
  /// empty, among them.
  @visibleForTesting
  static PubspecReading readPubspec(String pubspec) {
    final Object? yaml;
    try {
      yaml = loadYaml(pubspec);
    } on YamlException {
      return _unknown('is not valid YAML');
    }
    if (yaml is! YamlMap) return _unknown('holds no YAML map');
    final name = yaml['name'];
    if (name is! String) return _unknown('names no package');
    return (
      notPublished: yaml['publish_to'] == 'none',
      inWorkspace: yaml['resolution'] == 'workspace',
      name: name,
      whyNotKnown: null,
    );
  }

  static PubspecReading _unknown(String why) =>
      (notPublished: false, inWorkspace: false, name: null, whyNotKnown: why);
}
