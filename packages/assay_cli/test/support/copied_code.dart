/// Dart files that compile and copy one another, for the tests of the
/// cross-file check `duplicated_code` that run the real analyzer: a model
/// of an order, a function of 29 lines that sums one up, and a function
/// that copies the middle of it.
library;

import 'fixtures.dart';
import 'temporary_project.dart';

/// The model the copies use, at [orderModelFile].
const String orderModel = '''
/// An order of a shop.
class Order {
  /// Creates the order [id] of [lines].
  const Order(this.id, this.lines);

  /// The number of the order.
  final int id;

  /// What is ordered.
  final List<OrderLine> lines;
}

/// One line of an order.
class OrderLine {
  /// Creates the line of [quantity] times [name] at [price].
  const OrderLine(this.name, this.quantity, this.price);

  /// What is ordered.
  final String name;

  /// How many are ordered.
  final int quantity;

  /// The price of one.
  final int price;
}
''';

/// The file of the model, relative to the project root.
const String orderModelFile = 'lib/src/order.dart';

/// A library whose function [name] sums up an order, from line 4 to line
/// 32. Its copies of another name agree from the parenthesis after the
/// name on, at column 8 plus the length of the name, to the end of the
/// function: a block of 29 lines and more than 200 tokens.
String summaryLibrary(String name) =>
    "import 'package:temporary_project/src/order.dart';\n"
    '\n'
    '/// The summary of [order].\n'
    'String $name(Order order) {\n'
    '$summaryBody'
    '}\n';

/// A library whose function [name] runs [first], statements of its own,
/// before the body of the function of [summaryLibrary]: its copies of
/// another name agree from the parenthesis after the name on, and with a
/// [summaryLibrary] only from the first line of the body on.
String summaryLibraryAfter(String name, String first) =>
    "import 'package:temporary_project/src/order.dart';\n"
    '\n'
    '/// The summary of [order].\n'
    'String $name(Order order) {\n'
    '$first'
    '$summaryBody'
    '}\n';

/// Two statements that check an order before it is summed up, two lines.
const String orderChecks =
    "  assert(order.id >= 0, 'An order has a number.');\n"
    "  assert(order.lines.isNotEmpty, 'An order has a line.');\n";

/// The body of the function of [summaryLibrary], 27 lines. Its lines 4 to
/// 22, [tallyStatements], are what [tallyLibrary] copies: lines 8 to 26 of
/// the library.
const String summaryBody =
    '''
  final buffer = StringBuffer()
    ..write('Order ')
    ..write(order.id);
$tallyStatements
  buffer
    ..write(' total ')
    ..write(total)
    ..write('.');
  return buffer.toString();
''';

/// The statements that [tallyLibrary] copies from [summaryBody], 19 lines
/// of more than 100 tokens.
const String tallyStatements = r'''
  var total = 0;
  var count = 0;
  for (final line in order.lines) {
    total += line.quantity * line.price;
    count += line.quantity;
    if (line.quantity > 1) {
      buffer.write(' ${line.quantity} x ${line.name},');
    } else {
      buffer.write(' ${line.name},');
    }
  }
  if (total > 1000) {
    buffer.write(' free delivery,');
  } else if (total > 500) {
    buffer.write(' delivery at half price,');
  }
  if (count > 10) {
    buffer.write(' a gift for $count items,');
  }''';

/// A library whose function `tally` copies the middle of the function of
/// [summaryLibrary], its lines 8 to 26, as the whole of its body: lines 5
/// to 23 of the library.
const String tallyLibrary =
    "import 'package:temporary_project/src/order.dart';\n"
    '\n'
    '/// Writes the lines of [order] to [buffer].\n'
    'void tally(Order order, StringBuffer buffer) {\n'
    '$tallyStatements\n'
    '}\n';

/// A project of the package `temporary_project` that adopts the strict
/// preset by its development variant, with [orderModel] and [files], and
/// [options] after the include of its options file.
Future<String> projectWithCopies(
  Map<String, String> files, {
  String options = '',
}) => temporaryProject({
  ...publishablePackage,
  'analysis_options.yaml':
      'include: ${developmentVariantAddress('strict')}\n$options',
  orderModelFile: orderModel,
  ...files,
});
