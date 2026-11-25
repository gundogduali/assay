import 'package:assay/assay.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/fix/fixed_text.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:meta/meta.dart';

/// A violation that has a fix which `assay fix` could not apply, and why.
typedef NotFixed = ({ResultViolation violation, String reason});

/// A violation to fix, with the fix of its rule and the rule parameters the
/// rule found it under.
typedef _FixOf = ({
  ResultViolation violation,
  RuleFix fix,
  RuleParameters parameters,
});

/// What `assay fix` does to one file: the text its fixes were written for,
/// the text they make of it, which fixes that holds and which it leaves for
/// the next run, and the violations whose fix gave nothing to apply.
@immutable
final class FileFixes {
  /// Creates what the fixes do to the file at [path].
  const FileFixes({
    required this.path,
    required this.file,
    required this.before,
    required this.fixed,
    this.notFixed = const [],
  });

  /// The absolute path of the file.
  final String path;

  /// The path of the file relative to the project root, with forward
  /// slashes.
  final String file;

  /// The text of the file that the fixes were written for: the one the
  /// engine judged.
  final String before;

  /// The text the fixes make of [before], with the fixes it holds and those
  /// left for the next run.
  final FixedText fixed;

  /// The violations of the file that have a fix and whose fix gave no edit
  /// to apply, each with the reason.
  final List<NotFixed> notFixed;

  /// The text of the file once the fixes are applied.
  String get after => fixed.text;

  /// Whether the fixes change the text of the file.
  bool get changes => fixed.applied.isNotEmpty;
}

/// What `assay fix` would do in a project: the judgement it is based on,
/// and, file by file in the order of the judgement, what the fixes do. A
/// file in which no violation has a fix is not among [files].
@immutable
final class FixPlan {
  /// Creates the plan made on the judgement [judged].
  const FixPlan({required this.judged, required this.files});

  /// The judgement of the project by assay's engine that the fixes are for.
  final AssayResult judged;

  /// What the fixes do, file by file.
  final List<FileFixes> files;
}

/// Finds, for a project, the fixes that `assay fix` applies.
///
/// It judges the project with assay's engine as `check` does, so the fixes
/// are for the violations `check` reports: none is for a violation that a
/// suppression hides, in a file that is excluded, in a file that does not
/// compile, or that its rule leaves to a diagnostic of the SDK, because the
/// engine reports no such violation. It then
/// writes, for each violation for which a fix is available, the edits of
/// that fix
/// through the analyzer's edit builder, and applies the edits of each file
/// to its text in memory, in one pass. Nothing is written.
final class Fixer {
  /// Creates the fixer that judges with [rules], beside the standard
  /// analysis of the SDK release [sdk]: the one that runs assay unless
  /// given.
  const Fixer({required this.rules, this.sdk = .running});

  /// The rules the project is judged with; the fixes are theirs.
  final RuleRegistry rules;

  /// The release of the SDK whose own diagnostics the rules leave their
  /// places to, as the engine is given it; `null` stands for no SDK.
  final SdkRelease? sdk;

  /// What the fixes do in [project], judged under [configuration].
  ///
  /// [paths] are absolute paths of files and directories in the project:
  /// when there are any, only the files at and below them are fixed. When
  /// [fixedRules] is given, only the fixes of the rules it names are
  /// applied.
  Future<FixPlan> plan(
    Project project,
    Configuration configuration, {
    List<String> paths = const [],
    Set<String>? fixedRules,
  }) async {
    final judged = await Engine(rules: rules, sdk: sdk).judge(
      project,
      configuration,
      paths: paths,
      command: const JudgingCommand('fix'),
    );
    final parametersOf = {
      for (final configured in configuration.rulesOn)
        configured.name: configured.parameters,
    };
    final byFile = <String, List<_FixOf>>{};
    for (final violation in judged.violations) {
      final fix = rules.find(violation.rule)?.fix;
      final parameters = parametersOf[violation.rule];
      if (fix == null || parameters == null || !violation.fixAvailable) {
        continue;
      }
      if (fixedRules != null && !fixedRules.contains(violation.rule)) continue;
      byFile.putIfAbsent(violation.file, () => []).add((
        violation: violation,
        fix: fix,
        parameters: parameters,
      ));
    }
    return FixPlan(
      judged: judged,
      files: [
        for (final MapEntry(key: file, value: fixes) in byFile.entries)
          await _fixesIn(project, file, fixes),
      ],
    );
  }

  /// What [fixes], the violations of [file] with the fix of each, do to
  /// the file.
  Future<FileFixes> _fixesIn(
    Project project,
    String file,
    List<_FixOf> fixes,
  ) async {
    final path = project.absolutePath(file);
    final resolved = await project.resolve(path);
    final unit = ResolvedUnit.of(resolved);
    final proposed = <ProposedFix>[];
    final notFixed = <NotFixed>[];
    for (final (:violation, :fix, :parameters) in fixes) {
      final List<FixEdit> edits;
      try {
        edits = await fixEditsAt(
          FixSite.at(unit, violation.range, parameters: parameters),
          fix,
          resolved.session,
        );
      } on Object catch (error) {
        notFixed.add((violation: violation, reason: _failed(error)));
        continue;
      }
      if (edits.isEmpty) {
        notFixed.add((violation: violation, reason: _noEdit));
      } else {
        proposed.add(
          ProposedFix(
            violation: violation,
            description: fix.description,
            edits: edits,
          ),
        );
      }
    }
    return FileFixes(
      path: path,
      file: file,
      before: unit.content,
      fixed: applyFixes(unit.content, proposed),
      notFixed: notFixed,
    );
  }

  static const _noEdit =
      'the fix found nothing it could change safely here; fix it by hand';

  static String _failed(Object error) {
    final thrown = firstLineOf('$error');
    return 'the fix failed with `${thrown.isEmpty ? error.runtimeType : thrown}`, '
        'a defect of the fix and not of the file; fix it by hand';
  }
}
