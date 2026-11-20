import 'package:assay_cli/src/reporters/console_reporter.dart';
import 'package:assay_cli/src/reporters/json_reporter.dart';
import 'package:assay_cli/src/reporters/reporter.dart';

/// The reporters a command can be asked for, by the name the `--reporter`
/// option takes. A reporter is added here.
///
/// A reporter is built for where its report goes: [onTerminal] says that it
/// goes to a terminal that shows colour.
final Map<String, Reporter Function({required bool onTerminal})> reporters = {
  'console': ({required onTerminal}) => ConsoleReporter(colour: onTerminal),
  'json': ({required onTerminal}) => const JsonReporter(),
};

/// The reporter a command writes with when it is asked for none.
const defaultReporter = 'console';

/// One value of the `--reporter` option: a reporter, and the file its report
/// goes to.
final class ReportTarget {
  ReportTarget._(this.reporter, this.file);

  /// The target that [value] names, in the form `<name>[:<file>]`.
  ///
  /// Throws a [FormatException] when no reporter has the name, or when the
  /// file is named with an empty text.
  factory ReportTarget.parse(String value) {
    final separator = value.indexOf(':');
    final name = separator < 0 ? value : value.substring(0, separator);
    final file = separator < 0 ? null : value.substring(separator + 1);
    if (!reporters.containsKey(name)) {
      throw FormatException(
        'No reporter is named `$name`. The reporters are: '
        '${reporters.keys.join(', ')}.',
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

  /// The reporter of this target. [outIsTerminal] says whether standard
  /// output is a terminal that shows colour; a report that goes to a file
  /// never carries colour.
  Reporter reporterFor({required bool outIsTerminal}) {
    final create = reporters[reporter];
    if (create == null) throw StateError('No reporter is named `$reporter`.');
    return create(onTerminal: file == null && outIsTerminal);
  }
}
