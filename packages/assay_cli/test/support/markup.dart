/// A check of our own that a page is well-formed markup, a reading of the
/// tables of the HTML metric report and of the trend page, and the places a
/// page names an address outside it, for their tests.
///
/// The workspace depends on no HTML parser. The check reads a page as the
/// HTML reporters write it: every element that is not void is closed, in
/// the order it was opened; every attribute value is in double quotes; a
/// `<` in text starts a tag and a `&` a character reference; and a script
/// or a style holds no text that would end it early.
library;

import 'dart:convert';

import 'json_values.dart';

/// The elements that have no end tag.
const _voidElements = {'meta', 'input', 'wbr', 'br', 'hr', 'img', 'link'};

/// The elements whose content is text that is not markup.
const _rawText = {'script', 'style'};

final _tag = RegExp(
  r'<(/?)([a-zA-Z][a-zA-Z0-9]*)((?:\s+[^\s=>/]+(?:="[^"<]*")?)*)\s*>',
);

final _reference = RegExp('&(?:[a-zA-Z]+|#[0-9]+|#x[0-9a-fA-F]+);');

/// What is wrong with [page] as markup; empty when it is well-formed.
List<String> markupProblems(String page) {
  final reader = _MarkupReader(page);
  if (!page.startsWith('<!DOCTYPE html>\n')) reader.problems.add('no doctype');
  reader.read(page.indexOf('\n') + 1);
  return reader.problems;
}

/// One reading of a page, from tag to tag.
final class _MarkupReader {
  _MarkupReader(this.page);

  final String page;
  final problems = <String>[];
  final _open = <String>[];

  void read(int from) {
    var at = from;
    while (at < page.length) {
      final next = page.indexOf('<', at);
      _checkText(page.substring(at, next < 0 ? page.length : next), problems);
      if (next < 0) break;
      at = _tagAt(next);
    }
    if (_open.isNotEmpty) problems.add('not closed: $_open');
  }

  /// Reads the tag at [start] and returns where the reading goes on.
  int _tagAt(int start) {
    final match = _tag.matchAsPrefix(page, start);
    if (match == null) {
      problems.add('a < that starts no tag at $start');
      return start + 1;
    }
    final name = (match[2] ?? '').toLowerCase();
    if (match[1] == '/') {
      if (_open.isEmpty || _open.removeLast() != name) {
        problems.add('</$name> closes no element open at $start');
      }
    } else if (_rawText.contains(name)) {
      return _rawTextEnd(name, match.end);
    } else if (!_voidElements.contains(name)) {
      _open.add(name);
    }
    return match.end;
  }

  /// Where the element [name] of raw text whose content starts at [start]
  /// ends; its content holds no `<!--`, which would make it end later.
  int _rawTextEnd(String name, int start) {
    final end = page.indexOf('</$name>', start);
    final content = page.substring(start, end < 0 ? page.length : end);
    if (end < 0 || content.contains('<!--')) {
      problems.add('the <$name> at $start does not end where it should');
    }
    return end < 0 ? page.length : end + '</$name>'.length;
  }
}

void _checkText(String text, List<String> problems) {
  final stray = text.replaceAll(_reference, '');
  if (stray.contains('&')) problems.add('a & that starts no reference');
  if (stray.contains('>')) problems.add('a > in text: ${_around(text)}');
}

String _around(String text) =>
    text.length > 60 ? '${text.substring(0, 60)}…' : text;

/// The text of [markup] as a reader sees it: without its tags, with its
/// character references read.
String textOf(String markup) => markup
    .replaceAll(RegExp('<[^>]*>'), '')
    .replaceAllMapped(_reference, (match) => _read(match[0] ?? ''));

String _read(String reference) {
  const named = {
    '&amp;': '&',
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&#39;': "'",
  };
  if (named[reference] case final character?) return character;
  final number = reference.substring(2, reference.length - 1);
  return String.fromCharCode(
    number.startsWith('x')
        ? int.parse(number.substring(1), radix: 16)
        : int.parse(number),
  );
}

/// The rows of the table [table] of [page], each the markup of its cells
/// by the index the row carries.
Map<int, List<String>> rowsOf(String page, String table) {
  final start = page.indexOf('<table data-table="$table">');
  if (start < 0) return const {};
  final body = page.substring(start, page.indexOf('</table>', start));
  return {
    for (final row in RegExp(r'<tr data-i="(\d+)">(.*?)</tr>').allMatches(body))
      int.parse(row[1] ?? ''): [
        for (final cell in RegExp(
          '<td[^>]*>(.*?)</td>',
        ).allMatches(row[2] ?? ''))
          cell[0] ?? '',
      ],
  };
}

/// The cells of [rows] as a reader sees them.
Map<int, List<String>> textsOf(Map<int, List<String>> rows) => {
  for (final MapEntry(:key, :value) in rows.entries)
    key: [for (final cell in value) textOf(cell)],
};

/// The text of the element with the id [id] in [page], up to its end tag,
/// that of a script.
String elementText(String page, String id) {
  final start = page.indexOf('>', page.indexOf('id="$id"')) + 1;
  return page.substring(start, page.indexOf('</script>', start));
}

/// The data of the page, as its script reads it.
Map<String, Object?> dataOf(String page) =>
    jsonObject(jsonDecode(elementText(page, 'assay-data')));

/// Every place in [page] that names an address outside it: a scheme of an
/// address, an attribute that loads or links to something other than an
/// anchor of the page, a style that loads a file.
List<String> outsideAddresses(String page) => [
  for (final pattern in [
    RegExp(r'\b(?:https?|ftp|file|wss?):\/\/', caseSensitive: false),
    RegExp(r'\b(?:data|javascript|blob):\S', caseSensitive: false),
    RegExp(r'\b(?:src|href|action|srcset|poster|xlink:href)\s*=\s*"(?!#)'),
    RegExp(r'url\s*\(', caseSensitive: false),
    RegExp('@import', caseSensitive: false),
    RegExp(r'//[a-z0-9-]+\.[a-z]', caseSensitive: false),
  ])
    ...pattern.allMatches(page).map((match) => match[0] ?? ''),
];
