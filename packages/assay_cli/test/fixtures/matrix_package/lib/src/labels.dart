import 'internal.dart';

/// How long [text] is.
int lengthOf(String? text) => text!.length;

/// How long to wait before the attempt [attempt].
Duration timeoutFor(int attempt) => Duration(seconds: attempt * 30);

/// A label made of five parts.
String label(
  String first,
  String second,
  String third,
  String fourth,
  String fifth,
) => joined([first, second, third, fourth, fifth], separator: partSeparator);

/// The text that [label] puts between the parts.
String partSeparator = ' ';
