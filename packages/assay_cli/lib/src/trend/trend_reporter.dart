import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_console.dart';
import 'package:assay_cli/src/trend/trend_html.dart';

/// One form of a trend: trend in, text out.
///
/// A trend is no result of a judgement, so the reporters of a result do not
/// write it: it has reporters of its own, by the names the `--reporter`
/// option of `trend` takes.
abstract interface class TrendReporter {
  /// The text of [trend] in this reporter's form.
  String report(Trend trend);
}

/// The reporters of a trend, by the name the `--reporter` option of
/// `trend` takes. A reporter of a trend is added here.
///
/// A reporter is built for where its report goes: the style is the one of
/// that place, which only the console form uses. The page in HTML is one
/// document, as the metric page is, so standard output takes one at most.
final Map<String, TrendReporter Function(ConsoleStyle style)> trendReporters = {
  'console': TrendConsole.new,
  'html': (style) => const TrendHtml(),
};
