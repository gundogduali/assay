import 'dart:convert';
import 'dart:io';

/// The first line of [text] that is not blank, trimmed; empty when there is
/// none. It is what is said of what a program wrote when it failed.
String firstLineOf(String text) => LineSplitter.split(text)
    .map((line) => line.trim())
    .firstWhere((line) => line.isNotEmpty, orElse: () => '');

/// What is said of [exception], a file that could not be written: what was
/// tried, and in brackets what the operating system said of it, where it
/// said anything.
String fileErrorText(FileSystemException exception) {
  final cause = exception.osError?.message ?? '';
  return '${exception.message}${cause.isEmpty ? '' : ' ($cause)'}';
}
