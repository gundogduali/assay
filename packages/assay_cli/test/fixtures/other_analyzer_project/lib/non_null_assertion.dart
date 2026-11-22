import 'package:analyzer/dart/ast/ast.dart';

/// Where [node] starts: read with the analyzer package of the version this
/// project resolves, which is not the one the plugin of assay runs with.
int offsetOf(AstNode node) => node.offset;

/// The length of [text].
int lengthOf(String? text) => text!.length;
