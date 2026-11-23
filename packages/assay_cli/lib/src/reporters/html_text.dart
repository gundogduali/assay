/// Text as the HTML metric report writes it: every name and path that comes
/// from a project, in the text of an element, in the value of an attribute
/// and in the data the page's script reads.
///
/// A name of a function or a path of a file can carry any character, `<`,
/// `&` and quotes among them, and the characters a terminal acts on. None
/// of them may start markup or end the block of data they stand in.
library;

import 'dart:convert';

import 'package:assay_cli/src/printable.dart';

/// The characters that markup gives a meaning to.
final RegExp _markup = RegExp('[&<>"\']');

const Map<String, String> _references = {
  '&': '&amp;',
  '<': '&lt;',
  '>': '&gt;',
  '"': '&quot;',
  "'": '&#39;',
};

/// [text] as the report writes it in the text of an element or in the value
/// of an attribute in quotes: each character that markup gives a meaning to
/// as its character reference, and each character that a terminal acts on
/// in the form [printable] gives it, which is seen.
String escaped(String text) => printable(
  text,
).replaceAllMapped(_markup, (match) => _references[match[0]] ?? '');

/// [path] as [escaped] writes it, with a place after each slash where a
/// line may break when the path does not fit.
String breakable(String path) => path.split('/').map(escaped).join('/<wbr>');

/// The characters of a JSON text that could end a block of data in a page,
/// or open a comment there: `</script` and `<!--` both start with `<`.
final RegExp _closing = RegExp('[<>&]');

/// [value] as a JSON text that stands in a `<script>` element of the type
/// `application/json`: `<`, `>` and `&` are written as the escapes of the
/// format, so that no text of a name can end the element or open a comment
/// in it, and so is every character a terminal acts on. Whatever reads the
/// text as JSON reads [value].
String jsonInScript(Object? value) => jsonWithEscapes(
  jsonEncode(value),
).replaceAllMapped(_closing, (match) => _unicodeEscape(match[0] ?? ''));

String _unicodeEscape(String character) =>
    '\\u${character.codeUnitAt(0).toRadixString(_hexadecimal).padLeft(_digitsOfAUnit, '0')}';

const _hexadecimal = 16;

const _digitsOfAUnit = 4;

/// [count] with its thousands set apart by commas, as `10,240`.
String grouped(int count) {
  final digits = '${count.abs()}';
  final groups = <String>[];
  for (var end = digits.length; end > 0; end -= _digitsOfAGroup) {
    final start = end > _digitsOfAGroup ? end - _digitsOfAGroup : 0;
    groups.insert(0, digits.substring(start, end));
  }
  return '${count < 0 ? '-' : ''}${groups.join(',')}';
}

const _digitsOfAGroup = 3;
