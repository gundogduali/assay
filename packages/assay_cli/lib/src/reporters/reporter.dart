import 'package:assay_cli/src/result/result.dart';

/// One output format for a result: result in, text out.
abstract interface class Reporter {
  /// The text of [result] in this reporter's format.
  String report(AssayResult result);
}
