/// Patches of Codex's edit tool `apply_patch`, as the sessions of Codex of
/// the tests play them: each is applied to the files of a project as Codex
/// applies it, and written as the patch text Codex hands the hook after an
/// edit, with the summary its tool answers.
///
/// The text follows the grammar of the patch at the tag `codexTag` of
/// `codex_protocol.dart`: the hunks between `*** Begin Patch` and
/// `*** End Patch`, an added file as its lines after `+`, an update as
/// chunks, each after a `@@` line, of the lines that stay after a space,
/// those that go after `-` and those that come after `+`.
library;

import 'dart:io';

import 'package:test/test.dart';

import 'files.dart';

/// A patch of `apply_patch`: its hunks, in their order.
final class CodexPatch {
  /// Creates the patch of [hunks].
  CodexPatch(List<PlayedHunk> hunks) : hunks = List.unmodifiable(hunks);

  /// The hunks of the patch, each what it does to one file.
  final List<PlayedHunk> hunks;

  /// The text of the patch, as the agent writes it and Codex hands it to
  /// the hook after an edit.
  String get text => [
    '*** Begin Patch',
    for (final hunk in hunks) ...hunk._lines(),
    '*** End Patch',
  ].join('\n');

  /// What the tool answers once the patch applied: the files it added,
  /// changed and deleted, each by the path the patch names it by, a moved
  /// file by the path it had.
  String get summary => [
    'Success. Updated the following files:',
    for (final hunk in hunks.whereType<AddedFile>()) 'A ${hunk.path}',
    for (final hunk in hunks.whereType<UpdatedFile>()) 'M ${hunk.path}',
    for (final hunk in hunks.whereType<DeletedFile>()) 'D ${hunk.path}',
    '',
  ].join('\n');

  /// Applies the first [count] hunks of the patch, or all of them, to the
  /// files of the project at [root], one after the other as Codex does: a
  /// patch that fails on a hunk leaves the ones before it applied.
  void applyIn(String root, {int? count}) {
    for (final hunk in hunks.take(count ?? hunks.length)) {
      hunk._applyIn(root);
    }
  }
}

/// One hunk of a [CodexPatch]: what it does to the file it names by
/// [path], relative to the project root with forward slashes.
sealed class PlayedHunk {
  const PlayedHunk(this.path);

  /// The file the hunk names.
  final String path;

  List<String> _lines();

  void _applyIn(String root);
}

/// A hunk that adds the file at its path with [content], whose lines each
/// end with a line feed. Codex writes it over a file that is there.
final class AddedFile extends PlayedHunk {
  /// Creates the addition of [content] at [path].
  AddedFile(super.path, this.content) {
    if (!content.endsWith('\n')) {
      fail('An added file is whole lines: `$content`');
    }
  }

  /// What the added file holds.
  final String content;

  @override
  List<String> _lines() => [
    '*** Add File: $path',
    for (final line in _linesOf(content)) '+$line',
  ];

  @override
  void _applyIn(String root) => writeFile(root, path, content);
}

/// A hunk that removes the file at its path.
final class DeletedFile extends PlayedHunk {
  /// Creates the removal of the file at [path].
  const DeletedFile(super.path);

  @override
  List<String> _lines() => ['*** Delete File: $path'];

  @override
  void _applyIn(String root) => File(pathIn(root, path)).deleteSync();
}

/// A hunk that updates the file at its path by [chunks], in the order of
/// their places in the file, and moves it to [movedTo] where that is given.
final class UpdatedFile extends PlayedHunk {
  /// Creates the update of the file at [path].
  UpdatedFile(super.path, List<PatchChunk> chunks, {this.movedTo})
    : chunks = List.unmodifiable(chunks);

  /// The chunks of the update.
  final List<PatchChunk> chunks;

  /// The path the file is moved to, or `null` where it stays.
  final String? movedTo;

  @override
  List<String> _lines() => [
    '*** Update File: $path',
    if (movedTo case final movedTo?) '*** Move to: $movedTo',
    for (final chunk in chunks) ...chunk._lines(),
  ];

  @override
  void _applyIn(String root) {
    final file = File(pathIn(root, path));
    final updated = chunks.fold(
      file.readAsStringSync(),
      (text, chunk) => chunk._applyTo(text, path),
    );
    if (movedTo case final movedTo?) {
      writeFile(root, movedTo, updated);
      file.deleteSync();
    } else {
      file.writeAsStringSync(updated);
    }
  }
}

/// One chunk of an [UpdatedFile]: whole lines of the file, [before] as
/// they stood and [after] as they stand once it applied, each line ending
/// with a line feed. The lines both begin and end with are the lines that
/// stay around those that go and come.
final class PatchChunk {
  /// Creates the chunk that puts [after] where [before] stood.
  PatchChunk(this.before, this.after) {
    if (!before.endsWith('\n') || !after.endsWith('\n')) {
      fail('A chunk is whole lines: `$before`, `$after`');
    }
  }

  /// The chunk that replaces [replace], which [text], what a file holds,
  /// holds once, with [by]: the lines it stands in, with the line before
  /// them and the line after them where there are such, as lines that
  /// stay.
  factory PatchChunk.replacing(
    String text, {
    required String replace,
    required String by,
  }) {
    final place = text.indexOf(replace);
    if (place < 0 || text.indexOf(replace, place + 1) >= 0) {
      fail('The file does not hold `$replace` once:\n$text');
    }
    final start = _lineStart(text, _lineStart(text, place) - 1);
    final end = _lineEnd(text, _lineEnd(text, place + replace.length - 1));
    final before = text.substring(start, end);
    return PatchChunk(before, before.replaceFirst(replace, by, place - start));
  }

  /// The lines that stood.
  final String before;

  /// The lines that stand.
  final String after;

  List<String> _lines() {
    final before = _linesOf(this.before);
    final after = _linesOf(this.after);
    final leading = _alike(before, after);
    final trailing = _alike(
      before.skip(leading).toList().reversed.toList(),
      after.skip(leading).toList().reversed.toList(),
    );
    return [
      '@@',
      for (final line in before.take(leading)) ' $line',
      for (final line in before.sublist(leading, before.length - trailing))
        '-$line',
      for (final line in after.sublist(leading, after.length - trailing))
        '+$line',
      for (final line in before.sublist(before.length - trailing)) ' $line',
    ];
  }

  /// How many lines [one] and [other] begin with alike.
  static int _alike(List<String> one, List<String> other) {
    var alike = 0;
    while (alike < one.length &&
        alike < other.length &&
        one[alike] == other[alike]) {
      alike++;
    }
    return alike;
  }

  String _applyTo(String text, String path) {
    final place = text.indexOf(before);
    if (place < 0 || text.indexOf(before, place + 1) >= 0) {
      fail('$path does not hold the lines of the chunk once:\n$before');
    }
    return text.replaceRange(place, place + before.length, after);
  }
}

/// The lines of [text], whole lines that each end with a line feed,
/// without their line feeds.
List<String> _linesOf(String text) =>
    text.substring(0, text.length - 1).split('\n');

/// Where the line that holds the place [place] of [text] starts, a line
/// holding its line feed; the start of the text for a place before it.
int _lineStart(String text, int place) =>
    place <= 0 ? 0 : text.lastIndexOf('\n', place - 1) + 1;

/// Where the line that holds the place [place] of [text] ends, after its
/// line feed; the end of the text for a place at it or after it.
int _lineEnd(String text, int place) {
  if (place >= text.length) return text.length;
  final feed = text.indexOf('\n', place);
  return feed < 0 ? text.length : feed + 1;
}
