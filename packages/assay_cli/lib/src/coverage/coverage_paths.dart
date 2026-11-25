import 'dart:io';

import 'package:assay_cli/src/project/project.dart';
import 'package:path/path.dart' as p;

/// Where in a project the source files are that a coverage report names.
///
/// The programs that write a report name a file in one of two ways.
/// `flutter test --coverage` writes its path relative to the directory the
/// tests ran in, the package root, as `lib/src/a.dart` (with backslashes on
/// Windows). `dart test --coverage-path`, and the `coverage` package's
/// `test_with_coverage` and `format_coverage` without a base directory,
/// write it absolute. Both resolve the links on the way to a file first, so
/// that an absolute path names the project root behind its links, as
/// `/private/var/…` on macOS for a root under `/var/…`. Neither writes a
/// `file:` or a `package:` address, which are read all the same.
final class CoveragePaths {
  /// Creates the reading of the source files of a report for a project.
  CoveragePaths(this._project)
    : _roots = {_project.root, _project.rootBehindLinks};

  final Project _project;

  /// The paths the project root is known by: its own, and the one behind
  /// the links that lead to it.
  final Set<String> _roots;

  p.Context get _context => _project.pathContext;

  /// The file [sourceFile], as the report names it, by its path relative to
  /// the project root with forward slashes; `null` when it is not in the
  /// project.
  ///
  /// A relative path is read from the project root, with a backslash taken
  /// for a slash. An absolute path is in the project when it is below
  /// either path of the root, or when the path behind its own links is. A
  /// `package:` address is resolved as the analyzer resolves it for the
  /// project. A path of a Windows drive read where paths are not Windows'
  /// is in no project here.
  String? fileOf(String sourceFile) {
    final absolute = _absoluteOf(sourceFile);
    if (absolute == null) return null;
    final inProject =
        _belowRoot(absolute) ?? _belowRoot(_behindLinks(absolute));
    return inProject == null ? null : _project.relativePath(inProject);
  }

  String? _absoluteOf(String sourceFile) {
    if (sourceFile.startsWith('package:')) {
      return _project.pathOf(Uri.parse(sourceFile));
    }
    if (sourceFile.startsWith('file:')) {
      return _context.normalize(_context.fromUri(Uri.parse(sourceFile)));
    }
    final isWindows = _context.style == p.Style.windows;
    if (!isWindows && _windowsDrive.hasMatch(sourceFile)) return null;
    final path = isWindows ? sourceFile : sourceFile.replaceAll(r'\', '/');
    return _context.normalize(_context.join(_project.root, path));
  }

  /// [path] as a path below [Project.root] when it is the root or below one
  /// of the paths the root is known by; `null` otherwise.
  String? _belowRoot(String? path) {
    if (path == null) return null;
    for (final root in _roots) {
      if (path == root || _context.isWithin(root, path)) {
        return _context.join(
          _project.root,
          _context.relative(path, from: root),
        );
      }
    }
    return null;
  }

  /// The path of the file at [path] behind the links on its way; `null`
  /// when there is no such file.
  static String? _behindLinks(String path) {
    try {
      return File(path).resolveSymbolicLinksSync();
    } on FileSystemException {
      return null;
    }
  }
}

/// The start of a path of a Windows drive.
final _windowsDrive = RegExp(r'^[A-Za-z]:[\\/]');
