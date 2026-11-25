import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/new_suppressions.dart';
import 'package:assay_cli/src/changes/placed_suppression.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/coverage/new_coverage_ignores.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/gate_details.dart';

/// The comments a change added to its changed files: the new suppressions
/// and the new coverage-ignore comments.
typedef AddedComments = ({
  List<NewSuppression> suppressions,
  List<NewCoverageIgnore> coverageIgnores,
});

/// The comments a change under judgement added.
extension AddedCommentsOfChange on ChangeUnderJudgement {
  /// The comments the change in [project] added: the suppressions and the
  /// coverage-ignore comments in the changed files the gate judges that the
  /// before-state of their file does not hold, and those in the changed
  /// files it could not judge (see [newSuppressionsOf] and
  /// [newCoverageIgnoresOf]). Both are found in every such file, under
  /// `lib/` or not.
  ///
  /// They are read from the text of each file, so also from one that does
  /// not compile, and the text is read once for both. The before-state is
  /// asked only for a file that holds a suppression or a coverage-ignore
  /// comment now, since no other file can hold a new one, and of all of
  /// them at once for both kinds: through git, that is two runs of git for
  /// every hundred such files, and none for a change without one.
  ///
  /// Throws a `GitFailure` when git does not say what a file held.
  AddedComments addedCommentsIn(Project project) {
    final holding = [
      for (final file in [...judged, ...couldNotBeJudged])
        ?_Commented.of(file, project.textOf(project.absolutePath(file))),
    ];
    final before = beforeStatesOf([for (final file in holding) file.path]);
    return (
      suppressions: [
        for (final file in holding)
          ...newSuppressionsOf(
            file: file.path,
            now: file.suppressions,
            before: before[file.path] ?? const NoBeforeState(),
          ),
      ],
      coverageIgnores: [
        for (final file in holding)
          if (file.holdsCoverageIgnores)
            ...newCoverageIgnoresOf(
              file: file.path,
              now: file.text,
              before: before[file.path] ?? const NoBeforeState(),
            ),
      ],
    );
  }
}

/// A changed file that holds a suppression or a coverage-ignore comment
/// now.
final class _Commented {
  const _Commented(
    this.path,
    this.text, {
    required this.suppressions,
    required this.holdsCoverageIgnores,
  });

  /// The file [path] that holds [text], or `null` where the text holds
  /// neither a suppression nor a coverage-ignore comment.
  static _Commented? of(String path, String text) {
    final suppressions = placedSuppressionsOf(text);
    final holdsCoverageIgnores = coverageIgnoresOf(text).isNotEmpty;
    if (suppressions.isEmpty && !holdsCoverageIgnores) return null;
    return _Commented(
      path,
      text,
      suppressions: suppressions,
      holdsCoverageIgnores: holdsCoverageIgnores,
    );
  }

  /// The file, by its path relative to the project root.
  final String path;

  /// What the file holds now.
  final String text;

  /// The suppressions the file holds now, in source order.
  final List<PlacedSuppression> suppressions;

  /// Whether the file holds a coverage-ignore comment now.
  final bool holdsCoverageIgnores;
}
