import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/measurement.dart';
import 'package:corpus_harness/src/strict_sdk_part.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// How the blocking SDK lints are judged in a corpus sample: by the standard
/// analysis command, run by [engine], under the SDK part [sdkPart] of the
/// strict preset.
///
/// The sample is never written. The command reads the options file of the
/// directory it analyses, so it runs on a copy of the sample's package in a
/// temporary directory, whose one options file is the SDK part of the
/// preset: what the sample's own options files say is left aside, as it is
/// for assay's rules.
@immutable
final class SdkLintJudging {
  /// Creates the judging of [sdkPart]'s blocking SDK lints by [engine].
  const SdkLintJudging({required this.sdkPart, required this.engine});

  /// The SDK part of the strict preset, which names the blocking SDK lints.
  final StrictSdkPart sdkPart;

  /// The second engine, which runs the standard analysis command.
  final SecondEngine engine;

  /// [judged], a sample of the corpus at the directory [corpusRoot] that
  /// assay's engine judged, with the reports of the blocking SDK lints
  /// added after those of the rules.
  ///
  /// The command reports on the files that assay's engine judged and on no
  /// other, so that the two judge the same files: what the sample excludes
  /// from analysis and what does not compile is left out by both.
  ///
  /// Throws a [SecondEngineFailure] when the command could not be run or
  /// its report could not be read.
  Future<JudgedSample> judge(
    JudgedSample judged, {
    required String corpusRoot,
  }) async {
    final package = p.joinAll([
      p.normalize(p.absolute(corpusRoot)),
      ...p.posix.split(judged.sample.directory),
      CorpusLayout.package,
    ]);
    return JudgedSample(
      sample: judged.sample,
      reports: [...judged.reports, ...await _reportsIn(package, judged)],
      notJudged: judged.notJudged,
      judgedFiles: judged.judgedFiles,
    );
  }

  /// The reports of the blocking SDK lints in the files of [judged], whose
  /// package is at the directory [package].
  Future<List<Report>> _reportsIn(String package, JudgedSample judged) async {
    if (judged.judgedFiles.isEmpty) return const [];
    final work = await Directory.systemTemp.createTemp('corpus_harness_');
    try {
      final copy = p.join(work.path, CorpusLayout.package);
      await _copy(package, copy);
      await File(
        p.join(copy, Project.optionsFileName),
      ).writeAsString(sdkPart.options);
      if (_packageConfigOfCopy(package) case final config?) {
        final file = File(p.join(copy, _packageConfig));
        await file.parent.create(recursive: true);
        await file.writeAsString(config);
      }
      return await _blockingIn(Project(copy), judged.judgedFiles);
    } finally {
      await work.delete(recursive: true);
    }
  }

  /// The reports of the blocking SDK lints in [files] of [project], as the
  /// standard analysis command reports them.
  Future<List<Report>> _blockingIn(Project project, List<String> files) async {
    try {
      final outcome = await engine.judge(project, files: files);
      final blocking = sdkPart.blockingLints.toSet();
      return switch (outcome) {
        SecondEngineFailure() && final failure => throw failure,
        SecondEngineResult(:final violations) => [
          for (final violation in violations)
            if (blocking.contains(violation.rule))
              Report.of(
                violation,
                text: reportedLine(
                  File(project.absolutePath(violation.file)).readAsStringSync(),
                  violation.range.startLine,
                ),
              ),
        ],
      };
    } finally {
      await project.dispose();
    }
  }
}

/// The package configuration below a package root.
final String _packageConfig = p.join('.dart_tool', 'package_config.json');

/// Copies the directory [from] to the directory [to], the package root
/// when [atRoot] says so: every file but the options files, and every
/// directory but those that assay leaves out of a project.
Future<void> _copy(String from, String to, {bool atRoot = true}) async {
  await for (final entity in Directory(from).list(followLinks: false)) {
    final name = p.basename(entity.path);
    final into = p.join(to, name);
    if (entity is Directory && !_leftOut(name, atRoot: atRoot)) {
      await _copy(entity.path, into, atRoot: false);
    } else if (entity is File && name != Project.optionsFileName) {
      await Directory(to).create(recursive: true);
      await entity.copy(into);
    }
  }
}

/// Whether a directory named [name] holds nothing of the project, as assay
/// sees a project: a directory of tools anywhere, and one whose name starts
/// with a dot directly under the root, [atRoot].
bool _leftOut(String name, {required bool atRoot}) =>
    Project.directoriesOfTools.contains(name) ||
    (atRoot && name.startsWith('.'));

/// The package configuration of the package at [package] for its copy, or
/// `null` when its dependencies were not fetched.
///
/// The package itself is where the copy is, so its address relative to the
/// configuration stays. Every other package that the configuration
/// addresses relative to itself, such as a package by path or one that a
/// tool generated below `.dart_tool`, is addressed where it is for
/// [package].
String? _packageConfigOfCopy(String package) {
  final file = File(p.join(package, _packageConfig));
  if (!file.existsSync()) return null;
  final Object? config = jsonDecode(file.readAsStringSync());
  final base = Uri.directory(p.dirname(file.path));
  final own = '${Uri.directory(package)}';
  if (config case {'packages': final List<Object?> packages}) {
    return jsonEncode({
      if (config case final Map<String, Object?> whole) ...whole,
      'packages': [
        for (final entry in packages)
          if (entry case {
            'rootUri': final String rootUri,
          } when '${base.resolve(rootUri)}' != own)
            {
              if (entry case final Map<String, Object?> whole) ...whole,
              'rootUri': '${base.resolve(rootUri)}',
            }
          else
            entry,
      ],
    });
  }
  return null;
}
