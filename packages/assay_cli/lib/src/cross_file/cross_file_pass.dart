import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/file_facts.dart';
import 'package:assay_cli/src/cross_file/localization_sources.dart';
import 'package:assay_cli/src/cross_file/packages.dart';
import 'package:assay_cli/src/duplication/clone_detection.dart';
import 'package:assay_cli/src/duplication/code_tokens.dart';
import 'package:assay_cli/src/duplication/duplication_universe.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/engine/opened_file.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:meta/meta.dart';

/// What the cross-file pass collected of a whole project: the facts of
/// every Dart file of it, its packages, the files of its localization that
/// are not Dart files, and its duplicated code.
@immutable
final class ProjectFacts {
  /// Creates the facts of [files], whose packages are [packages] and the
  /// files of whose localization [localizationSources] reads; the
  /// duplicated code of the files with tokens is found under
  /// [duplicationSettings].
  ProjectFacts({
    required Iterable<FileFacts> files,
    required this.packages,
    required this.localizationSources,
    required this.duplicationSettings,
  }) : files = List.unmodifiable(files);

  /// The facts of every Dart file of the project, in the order of their
  /// relative paths: the files in excluded paths among them.
  final List<FileFacts> files;

  /// The packages the files are in.
  final ProjectPackages packages;

  /// The files of the project's localization that are not Dart files: the
  /// options of Flutter's localization generator and the translation files
  /// of easy_localization, read when a check asks for them.
  final LocalizationSources localizationSources;

  /// The thresholds of the check `duplicated_code` in the configuration.
  final CloneSettings duplicationSettings;

  /// The facts of each file, by its absolute path.
  late final Map<String, FileFacts> byPath = {
    for (final facts in files) facts.path: facts,
  };

  /// The duplicated code of the files whose tokens the pass read, each by
  /// its absolute path, found once when it is first asked for: no file
  /// where the pass read no tokens.
  late final ProjectDuplication duplication = ProjectDuplication.of({
    for (final file in files) file.path: ?file.tokens,
  }, duplicationSettings);
}

/// The one pass over the whole project that the cross-file checks share,
/// run by assay's engine in the command-line host only.
///
/// It reads every Dart file of the project, the files in an excluded path
/// and generated files among them, so that a use from generated code
/// counts as a use: the files of [Project.dartFiles], each resolved as the
/// engine resolves a file it judges. A file that does not compile is read
/// as far as the analyzer could make it out, and its compile errors say
/// why it is not judged. Where collecting the facts of a file throws, the
/// file is not judged either, and the reason names what was thrown; the
/// other files are read all the same.
final class CrossFilePass {
  /// Creates the pass.
  const CrossFilePass();

  /// Reads every Dart file of [project] under [configuration], which says
  /// which files are in an excluded path, for the checks [forChecks]: what
  /// only one check needs is collected only where that check is among
  /// them. Where `duplicated_code` is, the pass reads the tokens of the
  /// files that the detection of duplicated code reads, all with one
  /// dictionary, and else no token.
  Future<ProjectFacts> read(
    Project project,
    Configuration configuration, {
    Set<CrossFileCheck> forChecks = const {},
  }) async {
    final exclusions = project.exclusionsOf(configuration);
    final packages = ProjectPackages(project);
    final universe = forChecks.contains(CrossFileCheck.duplicatedCode)
        ? DuplicationUniverse(
            project,
            exclusions,
            packages,
            excludedForTheCheck: (path) => exclusions.excludesFileForCheck(
              CrossFileCheck.duplicatedCode,
              path,
            ),
          )
        : null;
    final words = TokenDictionary();
    return ProjectFacts(
      files: [
        for (final path in project.dartFiles())
          await _read(packages, path, (
            isExcluded: exclusions.excludesFile(path),
            words: (universe?.includes(path) ?? false) ? words : null,
          )),
      ],
      packages: packages,
      localizationSources: LocalizationSources(project),
      duplicationSettings: CloneSettings.under(configuration),
    );
  }

  static Future<FileFacts> _read(
    ProjectPackages packages,
    String path,
    FileReading reading,
  ) async {
    final isExcluded = reading.isExcluded;
    final project = packages.project;
    final file = project.relativePath(path);
    final (:resolved, :whyNot) = await readFile(project, path, file: file);
    if (resolved == null) {
      return FileFacts(
        path: path,
        file: file,
        isExcluded: isExcluded,
        whyNotJudged: whyNot,
      );
    }
    try {
      return FileFacts.of(
        resolved,
        packages,
        reading: reading,
        whyNotJudged: whyNot,
      );
    } on Object catch (error) {
      final thrown = firstLineOf('$error');
      return FileFacts(
        path: path,
        file: file,
        isExcluded: isExcluded,
        whyNotJudged: [
          CompileError.notJudged(
            file: file,
            code: CompileError.crossFilePassFailed,
            message:
                'assay could not read this file for the cross-file checks: '
                'the pass failed on it with '
                '`${thrown.isEmpty ? error.runtimeType : thrown}`. That is a '
                'defect of assay, not of the file.',
          ),
        ],
      );
    }
  }
}
