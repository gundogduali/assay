import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';

/// Tells the libraries on the test side of a project from all others, as far
/// as resolved code shows it.
///
/// A library is on the test side when its file lies in a test directory, or
/// when it can see a test framework: it imports a library of one, directly
/// or through a library that exports it. The libraries of a test framework
/// itself are not on it, the libraries of the SDK are not, and neither is a
/// file of generated mocks, whose methods only record that they were called.
///
/// Where a file lies is read from the address of its library alone. A
/// library below the `lib` directory of a package has an address that names
/// the package, and lies in no test directory. Any other library has the
/// address of its file, and lies in one when a directory of that address is
/// named like one: also a directory above the package, which the address
/// does not tell from one inside it.
final class TestSide {
  /// Creates the test side as the file with the fragment [_file] sees it.
  TestSide(this._file);

  final LibraryFragment? _file;

  /// Whether each library that was asked about can see a test framework.
  final Map<LibraryElement, bool> _seesFramework = {};

  /// Whether [element] is a helper of the test side that the file cannot
  /// read: a function or a method that another file declares, in a library
  /// on the test side.
  bool declaresElsewhere(Element? element) {
    if (element is! TopLevelFunctionElement && element is! MethodElement) {
      return false;
    }
    final library = element?.library;
    return library != null &&
        element?.firstFragment.libraryFragment != _file &&
        holds(library);
  }

  /// Whether a call of [element] by its name can declare a test: whether it
  /// is a function or a variable at the top level of a library of a test
  /// framework or of the test side. A method, a parameter and a local
  /// function of that name are other things.
  bool declaresTestsWith(Element? element) {
    final isAtTopLevel =
        element is TopLevelFunctionElement ||
        (element is PropertyAccessorElement &&
            element.enclosingElement is LibraryElement);
    final library = element?.library;
    return isAtTopLevel &&
        library != null &&
        (isOfFramework(library) || holds(library));
  }

  /// Whether the library of [unit] is on the test side, as its own file
  /// sees it.
  static bool holdsLibraryOf(ResolvedUnit unit) =>
      TestSide(unit.unit.declaredFragment).holds(unit.libraryElement);

  /// Whether [library] is on the test side.
  bool holds(LibraryElement library) {
    final address = library.uri;
    if (address.isScheme(_sdkScheme) ||
        isOfFramework(library) ||
        address.path.endsWith(_generatedMocks)) {
      return false;
    }
    return _liesInTestDirectory(address) ||
        (_seesFramework[library] ??= _sees(library));
  }

  /// Whether [library] belongs to a test framework: a package that declares
  /// tests and assertions, or one that sets up and verifies mocks. Its
  /// functions count by their names alone.
  static bool isOfFramework(LibraryElement library) =>
      library.uri.isScheme(_packageScheme) &&
      _frameworks.contains(library.uri.pathSegments.firstOrNull);

  static bool _liesInTestDirectory(Uri address) =>
      !address.isScheme(_packageScheme) &&
      address.pathSegments.any(_testDirectories.contains);

  /// Whether [library] imports a library of a test framework, directly or
  /// through the exports of what it imports.
  static bool _sees(LibraryElement library) {
    final seen = <LibraryElement>{};
    final open = [
      for (final fragment in library.fragments) ...fragment.importedLibraries,
    ];
    while (open.isNotEmpty) {
      final next = open.removeLast();
      if (!seen.add(next)) continue;
      if (isOfFramework(next)) return true;
      open.addAll(next.exportedLibraries);
    }
    return false;
  }

  static const _sdkScheme = 'dart';
  static const _packageScheme = 'package';

  /// How the file of mocks is named that a mock generator writes beside a
  /// test.
  static const _generatedMocks = '.mocks.dart';

  /// The directories of a package that hold its tests.
  static const _testDirectories = {'test', 'integration_test', 'test_driver'};

  /// The packages that are a test framework.
  static const _frameworks = {
    'test',
    'test_api',
    'test_core',
    'matcher',
    'checks',
    'flutter_test',
    'integration_test',
    'flutter_driver',
    'mockito',
    'mocktail',
  };
}
