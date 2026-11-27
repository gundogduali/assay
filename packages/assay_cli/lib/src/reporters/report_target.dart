import 'package:assay_cli/src/reporters/console_page.dart';
import 'package:assay_cli/src/reporters/console_reporter.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/github_reporter.dart';
import 'package:assay_cli/src/reporters/gitlab_reporter.dart';
import 'package:assay_cli/src/reporters/html_reporter.dart';
import 'package:assay_cli/src/reporters/json_reporter.dart';
import 'package:assay_cli/src/reporters/markdown_reporter.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/reporters/sarif_reporter.dart';

/// The reporters a command can be asked for, by the name the `--reporter`
/// option takes. A reporter is added here.
///
/// A reporter is built for where its report goes: the page is the one of
/// that place, its style and its width, which only a reporter that writes
/// for a person uses.
final Map<String, Reporter Function(ConsolePage page)> reporters = {
  'console': (page) => ConsoleReporter(style: page.style, width: page.width),
  'json': (page) => const JsonReporter(),
  'sarif': (page) => const SarifReporter(),
  'gitlab': (page) => const GitlabReporter(),
  'github': (page) => const GithubReporter(),
  'markdown': (page) => const MarkdownReporter(),
  'html': (page) => HtmlReporter(),
};

/// The reporters that write the metric report only. A command that judges
/// does not take them.
const Set<String> metricReportReporters = {'html'};

/// The reporters a command that judges takes: all of them but those of
/// [metricReportReporters].
Set<String> get judgementReporters => {
  for (final name in reporters.keys)
    if (!metricReportReporters.contains(name)) name,
};

/// The reporter a command writes with when it is asked for none.
const defaultReporter = 'console';

/// The reporters whose report is one document of a format. What reads such
/// a report takes all it is given for that one document, so a stream holds
/// one of them at most: a Markdown document beside the console report
/// would be read as one document with it. The other reporters write
/// lines, for a person or for the log of a workflow, and lines stand
/// beside other lines.
const Set<String> documentReporters = {
  'json',
  'sarif',
  'gitlab',
  'markdown',
  'html',
};

/// One value of the `--reporter` option: a reporter, and the file its report
/// goes to.
final class ReportTarget {
  ReportTarget._(this.reporter, this.file);

  /// The target that [value] names, in the form `<name>[:<file>]`.
  ///
  /// Throws a [FormatException] when no reporter has the name, or when the
  /// file is named with an empty text. The exception names the reporters
  /// [offered], all of them unless given.
  factory ReportTarget.parse(String value, {Iterable<String>? offered}) {
    final separator = value.indexOf(':');
    final name = separator < 0 ? value : value.substring(0, separator);
    final file = separator < 0 ? null : value.substring(separator + 1);
    if (!reporters.containsKey(name)) {
      throw FormatException(
        'No reporter is named `$name`. The reporters are: '
        '${(offered ?? reporters.keys).join(', ')}.',
      );
    }
    if (file != null && file.isEmpty) {
      throw FormatException('`$value` names no file after the colon.');
    }
    return ReportTarget._(name, file);
  }

  /// The name of the reporter.
  final String reporter;

  /// The file the report goes to, or `null` for standard output.
  final String? file;

  /// Whether the report is one document of a format, such as a JSON value,
  /// and not lines that can stand beside others in one stream.
  bool get isOneDocument => documentReporters.contains(reporter);

  /// The reporter of this target. [page] is the page of standard output;
  /// a report that goes to a file is always in the plain form, as wide as
  /// a page that is no terminal.
  Reporter reporterFor({required ConsolePage page}) {
    final create = reporters[reporter];
    if (create == null) throw StateError('No reporter is named `$reporter`.');
    return create(file == null ? page : const ConsolePage(ConsoleStyle.plain));
  }
}
