/// Parses source text for the tests of the metric functions: source text
/// in, the syntax a metric is computed from out.
library;

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';

/// Source text of a test, parsed. Source with a syntax error is refused.
final class ParsedSource {
  /// Parses [source].
  ParsedSource(this.source) : _lineInfo = LineInfo.fromContent(source) {
    functions = functionsOf(parseString(content: source).unit);
  }

  /// The text that was parsed.
  final String source;

  final LineInfo _lineInfo;

  /// Every function of the source, in source order.
  late final List<FunctionSyntax> functions;

  /// Where the lines of the source start.
  LineInfo get lineInfo => _lineInfo;

  /// What each function of the source is named with, in source order: the
  /// text its name range covers.
  List<String> get names => [
    for (final function in functions) _nameOf(function),
  ];

  /// The one function of the source that is named with [name]: the text its
  /// name range covers, which for a closure is its parameter list.
  FunctionSyntax function(String name) =>
      functions.singleWhere((function) => _nameOf(function) == name);

  String _nameOf(FunctionSyntax function) =>
      source.substring(function.nameRange.offset, function.nameRange.end);
}
