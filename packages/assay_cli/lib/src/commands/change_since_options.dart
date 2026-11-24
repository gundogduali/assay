import 'package:args/args.dart';
import 'package:assay_cli/src/changes/change_list.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/gate/change_since.dart';
import 'package:assay_cli/src/mark/mark_file.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The options of `gate --scope changed` that say what the change under
/// judgement is the change since, in place of a session of an agent:
/// `--since <mark file>` and `--base <commit>`, and `--changes <file>`,
/// the list of changes since the mark of a project that is in no
/// repository.
abstract final class ChangeSinceOptions {
  /// The option that names a mark file.
  static const since = 'since';

  /// The option that names a commit.
  static const base = 'base';

  /// The option that names a list of changes.
  static const changes = 'changes';

  /// Adds the options to [parser].
  static void addTo(ArgParser parser) => parser
    ..addOption(
      since,
      valueHelp: 'mark file',
      help:
          'With `--scope ${ResultScope.changed.key}`: judge the change since '
          'the mark that `assay mark` wrote to this file, by a path absolute '
          'or relative to the project root.',
    )
    ..addOption(
      base,
      valueHelp: 'commit',
      help:
          'With `--scope ${ResultScope.changed.key}`: judge the change since '
          'this commit, by any name git knows it by.',
    )
    ..addOption(
      changes,
      valueHelp: 'file',
      help:
          'With `--$since` and a mark taken in no git repository: the JSON '
          'list of the files changed and deleted since the mark, with '
          'what each changed file was before, by a path absolute or '
          'relative to the project root.',
    );

  /// The options of [arguments] that say what the change is the change
  /// since, as they would be written, or none.
  static List<String> givenIn(ArgResults arguments) => [
    for (final option in const [since, base, changes])
      if (arguments.wasParsed(option)) '--$option',
  ];

  /// What [arguments] say the change is the change since, in [project]
  /// with git run as [git], or `null` where they say nothing of it.
  ///
  /// It is a usage error, ended with [usage], to give both options, to
  /// give either with `--session` or another scope than the changed
  /// files, to name a file
  /// that holds no mark or a mark git cannot compare with, to name a
  /// commit git does not know, to give a list of changes without a mark,
  /// or with a mark taken in a repository, and to give one that cannot be
  /// read.
  static ChangeSince? of(
    ArgResults arguments,
    Project project, {
    required GitProgram git,
    required Never Function(String message) usage,
  }) {
    if (givenIn(arguments).isEmpty) return null;
    _checkWith(arguments, usage);
    try {
      return switch ((arguments.option(since), arguments.option(changes))) {
        (final mark?, final list?) => SinceListedChanges.read(
          project,
          mark: mark,
          changes: list,
          git: git,
        ),
        (final mark?, null) => SinceMark.read(
          project.absolutePath(mark),
          named: mark,
        ),
        _ => SinceCommit.resolved(
          project.root,
          arguments.option(base) ?? '',
          git: git,
        ),
      };
    } on MarkFileException catch (exception) {
      usage(exception.message);
    } on UnusableChangeSince catch (exception) {
      usage(exception.message);
    } on ChangeListException catch (exception) {
      usage(exception.message);
    }
  }

  /// Ends with [usage] where [arguments] give both options, or one of them
  /// with a session or with another scope than the changed files.
  static void _checkWith(
    ArgResults arguments,
    Never Function(String message) usage,
  ) {
    final given = givenIn(arguments)..remove('--$changes');
    _checkChanges(arguments, given, usage);
    if (given.length > 1) {
      usage(
        '`--$since` and `--$base` each say what the change is the change '
        'since; give one of them.',
      );
    }
    final scope = arguments.option('scope');
    if (scope != ResultScope.changed.key) {
      usage(
        '`${given.single}` says what the change under judgement is, and '
        'belongs to `--scope ${ResultScope.changed.key}`.',
      );
    }
    if (arguments.wasParsed('session')) {
      usage(
        '`${given.single}` says what the change is the change since, in '
        'place of a session, and was given `--session` as well.',
      );
    }
  }

  /// Ends with [usage] where [arguments] give a list of changes without a
  /// mark: [given] are the options of [arguments] that say what the change
  /// is the change since.
  static void _checkChanges(
    ArgResults arguments,
    List<String> given,
    Never Function(String message) usage,
  ) {
    if (!arguments.wasParsed(changes) || given.contains('--$since')) return;
    usage(
      '`--$changes` lists the changes since a mark of a project that is in '
      'no git repository, and belongs with `--$since`.',
    );
  }
}
