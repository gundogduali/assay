/// The rules of an ignore file, `.gitignore` or `.pubignore`, which pub
/// reads in the format of git to decide which files a package publishes.
library;

/// One line of an ignore file that is a rule: a pattern, and whether it
/// ignores what it matches or takes it back in.
final class IgnoreRule {
  IgnoreRule._(this._pattern, {required this.takesBack, required this.dirOnly});

  final RegExp _pattern;

  /// Whether the line began with `!`: what it matches is not ignored.
  final bool takesBack;

  /// Whether the line ended with `/`: it matches directories only.
  final bool dirOnly;

  /// Whether the rule matches [path], relative to the directory of its
  /// ignore file with forward slashes; [isDirectory] says whether the path
  /// is a directory.
  bool matches(String path, {required bool isDirectory}) =>
      (isDirectory || !dirOnly) && _pattern.hasMatch(path);
}

/// The rules of the ignore file whose text is [text], in their order: blank
/// lines and comments left out, trailing spaces cut unless escaped.
///
/// The format is git's: a pattern without a slash but at its end matches a
/// name at any depth, one with a slash is read from the directory of the
/// file; `*` and `?` stay within one name, `**` stands for any number of
/// directories, `[…]` is a class of characters, `\` makes the next
/// character plain; `!` takes back, a trailing `/` matches directories.
/// With [ignoreCase] letters match in either case.
List<IgnoreRule> ignoreRulesOf(String text, {required bool ignoreCase}) => [
  for (final line in text.split('\n'))
    ?_ruleOf(line.replaceAll('\r', ''), ignoreCase: ignoreCase),
];

IgnoreRule? _ruleOf(String line, {required bool ignoreCase}) {
  var pattern = _withoutTrailingSpaces(line);
  if (pattern.isEmpty || pattern.startsWith('#')) return null;
  final takesBack = pattern.startsWith('!');
  if (takesBack) pattern = pattern.substring(1);
  final dirOnly = pattern.endsWith('/');
  if (dirOnly) pattern = pattern.substring(0, pattern.length - 1);
  if (pattern.isEmpty) return null;
  final anchored = pattern.contains('/');
  if (pattern.startsWith('/')) pattern = pattern.substring(1);
  return IgnoreRule._(
    RegExp(_regexOf(pattern, anchored: anchored), caseSensitive: !ignoreCase),
    takesBack: takesBack,
    dirOnly: dirOnly,
  );
}

String _withoutTrailingSpaces(String line) {
  var end = line.length;
  while (end > 0 && line[end - 1] == ' ') {
    if (end > 1 && line[end - 2] == r'\') break;
    end--;
  }
  return line.substring(0, end);
}

/// The regular expression of [pattern], whose segments are separated by
/// `/`: from the start of a path where it is [anchored], else after any
/// directory.
String _regexOf(String pattern, {required bool anchored}) {
  final segments = pattern.split('/');
  final regex = StringBuffer(anchored ? '^' : '^(?:.*/)?');
  for (final (index, segment) in segments.indexed) {
    final last = index == segments.length - 1;
    if (segment == '**') {
      regex.write(last ? '.*' : '(?:[^/]*/)*');
    } else {
      regex
        ..write(_regexOfName(segment))
        ..write(last ? '' : '/');
    }
  }
  return '$regex\$';
}

/// The regular expression of one segment of a pattern, which stays within
/// one name.
String _regexOfName(String segment) {
  final regex = StringBuffer();
  var index = 0;
  while (index < segment.length) {
    final character = segment[index];
    final (text, length) = switch (character) {
      '*' => ('[^/]*', 1),
      '?' => ('[^/]', 1),
      '[' => _classAt(segment, index),
      r'\' when index + 1 < segment.length => (
        RegExp.escape(segment[index + 1]),
        2,
      ),
      _ => (RegExp.escape(character), 1),
    };
    regex.write(text);
    index += length;
  }
  return '$regex';
}

/// The class of characters that starts with the `[` at [start] of
/// [segment], as a regular expression, with how many characters of the
/// segment it takes; a `[` that no `]` closes is a plain character.
(String, int) _classAt(String segment, int start) {
  var end = start + 1;
  if (end < segment.length && '!^'.contains(segment[end])) end++;
  if (end < segment.length && segment[end] == ']') end++;
  end = segment.indexOf(']', end);
  if (end < 0) return (RegExp.escape('['), 1);
  var inside = segment.substring(start + 1, end);
  final negated = inside.startsWith('!') || inside.startsWith('^');
  if (negated) inside = inside.substring(1);
  final escaped = inside.replaceAll(r'\', r'\\').replaceAll(']', r'\]');
  return ('[${negated ? '^' : ''}$escaped]', end - start + 1);
}
