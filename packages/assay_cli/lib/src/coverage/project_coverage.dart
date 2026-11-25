import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/coverage/coverable_lines.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/coverage/coverage_paths.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/lcov_report.dart';
import 'package:assay_cli/src/engine/opened_file.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:meta/meta.dart';

/// The line coverage of a project by a coverage report that the project's
/// own tests wrote: assay reads the report and runs no test.
///
/// What is measured is every Dart file under `lib/` that assay judges
/// under the configuration: a file in an excluded path, such as a generated
/// one, is not, and neither is a test, a file under `bin/` or one outside
/// the project, whatever the report says of them. A file the report does
/// not list, which no test loaded, is uncovered, with the coverable lines
/// assay counts itself (see [coverableLinesOf]); a file it lists has the
/// lines the report counts. The coverage-ignore comments of a file take
/// their lines out of both kinds, whether the program that wrote the
/// report honoured them or not.
@immutable
final class ProjectCoverage {
  /// Creates the coverage of [files] by the report [report], which lists
  /// [leftOut] files of the project that are not measured,
  /// [outsideProject] files that are not in the project, and the files
  /// [gone] of the project that are no longer there, of which those of
  /// [goneMeasured] would be measured.
  ProjectCoverage({
    required this.report,
    required List<FileCoverage> files,
    required this.leftOut,
    required this.outsideProject,
    List<String> gone = const [],
    List<String> goneMeasured = const [],
  }) : files = List.unmodifiable(files),
       gone = List.unmodifiable(gone),
       goneMeasured = List.unmodifiable(goneMeasured);

  /// The coverage of [project] under [configuration] by the report at
  /// [reportPath], a path absolute or relative to the project root.
  ///
  /// [paths] are absolute paths of files and directories inside the
  /// project. When there are any, only the files at and below them are
  /// measured.
  ///
  /// A record counts as one of a file of the project only where a file is
  /// at the path it names. One of a path in the project where no file is
  /// any longer, as of a file deleted or moved since the report was
  /// written, is [gone].
  ///
  /// Throws a [CoverageReportException] when there is no file at
  /// [reportPath] or it cannot be read, when it is not a report in the lcov
  /// format, and when it names no file of the project that is there: a
  /// report written on another machine names its files by the paths there,
  /// and one written with another base directory, such as `lib/`, names
  /// them from that directory.
  factory ProjectCoverage.of(
    Project project,
    Configuration configuration, {
    required String reportPath,
    List<String> paths = const [],
  }) {
    final read = _ReadReport.of(project, reportPath);
    final measured = [
      for (final path in filesAskedFor(project, configuration, paths: paths))
        if (_isMeasured(project.relativePath(path))) path,
    ];
    final all = paths.isEmpty
        ? measured
        : [
            for (final path in project.judgedFiles(configuration))
              if (_isMeasured(project.relativePath(path))) path,
          ];
    final known = {for (final path in all) project.relativePath(path)};
    return ProjectCoverage(
      report: reportPath,
      files: [
        for (final path in measured) _FileReading(project, path, read).coverage,
      ],
      leftOut: read.hits.keys.where((file) => !known.contains(file)).length,
      outsideProject: read.outsideProject,
      gone: read.gone,
      goneMeasured: _wouldBeMeasured(project, configuration, read.gone),
    );
  }

  /// Those of [files], files of [project] that are no longer there, that
  /// would be measured under [configuration]: under `lib/` and not in an
  /// excluded path.
  static List<String> _wouldBeMeasured(
    Project project,
    Configuration configuration,
    List<String> files,
  ) {
    final exclusions = project.exclusionsOf(configuration);
    return [
      for (final file in files)
        if (_isMeasured(file) &&
            !exclusions.excludesFile(project.absolutePath(file)))
          file,
    ];
  }

  /// Whether the file [file], by its path relative to the project root, is
  /// one the coverage is measured of, where assay judges it: a Dart file
  /// under `lib/`.
  static bool _isMeasured(String file) => file.startsWith('lib/');

  /// The report, by the path it was given by.
  final String report;

  /// The coverage of each file measured, in the order of their paths.
  final List<FileCoverage> files;

  /// The number of files of the project that the report lists and that are
  /// not measured: tests, files outside `lib/`, files in excluded paths.
  final int leftOut;

  /// The number of files the report lists that are not in the project.
  final int outsideProject;

  /// The files of the project that the report lists and that are no longer
  /// there, deleted or moved since it was written, by their paths relative
  /// to the project root, in the order of the paths. What the report says
  /// of them is of no file of the project now.
  final List<String> gone;

  /// The files of [gone] that would be measured, under `lib/` and not in an
  /// excluded path: what the report counts of the whole project is not what
  /// the project holds now.
  final List<String> goneMeasured;

  /// The number of files measured that the report does not list and that
  /// have a coverable line: those that count as not run. One without a
  /// coverable line, such as a file of exports alone, counts nothing.
  int get notInReport =>
      files.where((file) => !file.inReport && file.coverable.isNotEmpty).length;

  /// The coverable lines of every file measured, and how many of them ran.
  CoverageCount get total => CoverageCount.sum(files.map((file) => file.count));
}

/// A report read for a project: the hits of each file of the project it
/// lists, and when it was written.
final class _ReadReport {
  _ReadReport._({
    required this.hits,
    required this.writtenAt,
    required this.outsideProject,
    required this.gone,
  });

  factory _ReadReport.of(Project project, String named) {
    final path = project.absolutePath(named);
    final String text;
    final DateTime writtenAt;
    try {
      text = File(path).readAsStringSync();
      writtenAt = File(path).lastModifiedSync();
    } on FileSystemException catch (exception) {
      throw CoverageReportException(
        'assay could not read the coverage report at `$named`: '
        '${fileErrorText(exception)}.',
      );
    }
    final LcovReport report;
    try {
      report = LcovReport.parse(text);
    } on CoverageReportException catch (exception) {
      throw CoverageReportException(
        'The file `$named` is no coverage report in the lcov format: '
        '${exception.message}.',
      );
    }
    return _ReadReport._fromRecords(project, named, report, writtenAt);
  }

  factory _ReadReport._fromRecords(
    Project project,
    String named,
    LcovReport report,
    DateTime writtenAt,
  ) {
    final records = report.records;
    if (records.isEmpty) {
      throw CoverageReportException(
        'The coverage report `$named` holds no record of a source file.',
      );
    }
    final paths = CoveragePaths(project);
    final hits = <String, Map<int, int>>{};
    final gone = <String>{};
    var outside = 0;
    for (final record in records) {
      final file = paths.fileOf(record.sourceFile);
      if (file == null) {
        outside++;
      } else if (!File(project.absolutePath(file)).existsSync()) {
        gone.add(file);
      } else {
        final counted = hits.putIfAbsent(file, () => {});
        for (final MapEntry(key: line, value: count) in record.hits.entries) {
          counted[line] = (counted[line] ?? 0) + count;
        }
      }
    }
    if (hits.isEmpty) throw _namesNoFile(named, records.first.sourceFile);
    return _ReadReport._(
      hits: hits,
      writtenAt: writtenAt,
      outsideProject: outside,
      gone: gone.toList()..sort(),
    );
  }

  /// Why the report [named], whose first record is of [first], is refused
  /// where none of its records names a file of the project that is there.
  static CoverageReportException _namesNoFile(String named, String first) =>
      CoverageReportException(
        'The coverage report `$named` names no file of the project: its '
        'first record is of `$first`. A report written on another machine '
        'names the files by the paths there, and one written with another '
        'base directory than the project root names them from that '
        'directory; write it again here, from the project root.',
      );

  /// The hits of each line of each file of the project the report lists,
  /// by the file's path relative to the project root.
  final Map<String, Map<int, int>> hits;

  /// When the report was last modified.
  final DateTime writtenAt;

  /// The number of records of files outside the project.
  final int outsideProject;

  /// The files of the project the report lists that are no longer there,
  /// in the order of their paths.
  final List<String> gone;
}

/// The coverage of one file measured, by the report.
final class _FileReading {
  _FileReading(this._project, this._path, this._report)
    : _file = _project.relativePath(_path);

  final Project _project;
  final String _path;
  final String _file;
  final _ReadReport _report;

  FileCoverage get coverage {
    final text = _project.textOf(_path);
    final takenOut = linesTakenOut(coverageIgnoresOf(text));
    final hits = _report.hits[_file];
    // assay's own count is needed for a file the report does not list, and
    // for the lines the comments take out where the report has none.
    final own = hits == null || takenOut.isNotEmpty
        ? coverableLinesOf(text)
        : const <int>{};
    final counted = hits?.keys.toSet() ?? own;
    final coverable = counted.difference(takenOut);
    final lineCount = _lineCount(text);
    return FileCoverage(
      path: _file,
      coverable: coverable,
      covered: {
        for (final line in coverable)
          if ((hits?[line] ?? 0) > 0) line,
      },
      ignored: counted.union(own).intersection(takenOut),
      inReport: hits != null,
      stale: _isNewer || counted.any((line) => line > lineCount),
    );
  }

  /// Whether the file was modified after the report was written, or cannot
  /// be asked when it was.
  bool get _isNewer {
    try {
      return File(_path).lastModifiedSync().isAfter(_report.writtenAt);
    } on FileSystemException {
      return true;
    }
  }

  /// The number of lines of [text]: a line break at its end starts no
  /// line.
  static int _lineCount(String text) {
    final lines = text.split(_lineBreak);
    return lines.last.isEmpty ? lines.length - 1 : lines.length;
  }
}

/// A line break of the three kinds the analyzer counts lines by.
final _lineBreak = RegExp('\r\n|\r|\n');
