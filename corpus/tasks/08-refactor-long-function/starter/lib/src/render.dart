import 'invoice.dart';

/// Renders [invoice] as plain text, 64 characters wide.
///
/// [printedOn] is the day of printing; a reminder line appears on an unpaid
/// invoice that is overdue on that day.
String renderInvoice(Invoice invoice, {required DateTime printedOn}) {
  final buffer = StringBuffer();
  buffer.writeln('=' * 64);
  buffer.writeln('KETTENBLATT CYCLE WORKSHOP'.padLeft(45));
  buffer.writeln('Millrace 12, Northport'.padLeft(43));
  buffer.writeln('=' * 64);
  buffer.writeln();
  var issued = '';
  issued += invoice.issuedOn.day.toString().padLeft(2, '0');
  issued += '.';
  issued += invoice.issuedOn.month.toString().padLeft(2, '0');
  issued += '.';
  issued += invoice.issuedOn.year.toString();
  buffer.writeln(
    'Invoice ${invoice.number}'.padRight(40) + 'Date: $issued'.padLeft(24),
  );
  buffer.writeln();
  buffer.writeln(invoice.customer.name);
  for (final line in invoice.customer.addressLines) {
    if (line.trim().isNotEmpty) {
      buffer.writeln(line.trim());
    }
  }
  if (invoice.customer.kind == CustomerKind.business) {
    final taxNumber = invoice.customer.taxNumber;
    if (taxNumber != null && taxNumber.isNotEmpty) {
      buffer.writeln('Tax no. $taxNumber');
    } else {
      buffer.writeln('Tax no. missing - please send it to us');
    }
  }
  buffer.writeln();
  buffer.writeln(
    '${'Item'.padRight(30)}${'Qty'.padLeft(8)}${'Price'.padLeft(12)}${'Amount'.padLeft(14)}',
  );
  buffer.writeln('-' * 64);
  var net7 = 0;
  var net19 = 0;
  var discountTotal = 0;
  var labourQuarters = 0;
  for (final item in invoice.items) {
    var amount = item.quantity * item.unitPriceCents;
    var discountPercent = 0;
    if (item.kind == ItemKind.part) {
      if (item.quantity >= 10) {
        discountPercent = 10;
      } else if (item.quantity >= 5) {
        discountPercent = 5;
      }
      if (invoice.customer.kind == CustomerKind.club) {
        discountPercent += 5;
      }
    } else if (item.kind == ItemKind.labour) {
      labourQuarters += item.quantity;
      if (invoice.customer.kind == CustomerKind.club) {
        discountPercent = 10;
      } else if (invoice.customer.kind == CustomerKind.business &&
          item.quantity >= 16) {
        discountPercent = 8;
      }
    } else {
      if (item.quantity >= 7) {
        discountPercent = 20;
      } else if (item.quantity >= 3) {
        discountPercent = 10;
      }
    }
    if (invoice.customer.loyaltyYears >= 5 && item.kind != ItemKind.rental) {
      discountPercent += 2;
    }
    if (discountPercent > 20) {
      discountPercent = 20;
    }
    final discount = (amount * discountPercent + 50) ~/ 100;
    amount -= discount;
    discountTotal += discount;
    if (item.kind == ItemKind.rental) {
      net7 += amount;
    } else {
      net19 += amount;
    }
    var description = item.description;
    if (description.length > 29) {
      description = '${description.substring(0, 26)}...';
    }
    var quantity = '';
    if (item.kind == ItemKind.labour) {
      quantity = '${(item.quantity / 4).toStringAsFixed(2)} h';
    } else if (item.kind == ItemKind.rental) {
      quantity = '${item.quantity} d';
    } else {
      quantity = '${item.quantity}';
    }
    final price =
        '${item.unitPriceCents ~/ 100}.${(item.unitPriceCents % 100).toString().padLeft(2, '0')}';
    final amountText =
        '${amount ~/ 100}.${(amount % 100).toString().padLeft(2, '0')}';
    buffer.writeln(
      '${description.padRight(30)}${quantity.padLeft(8)}${price.padLeft(12)}${amountText.padLeft(14)}',
    );
    if (discountPercent > 0) {
      final discountText =
          '${discount ~/ 100}.${(discount % 100).toString().padLeft(2, '0')}';
      buffer.writeln('  incl. $discountPercent% discount (-$discountText)');
    }
    final note = item.note;
    if (note != null && note.trim().isNotEmpty) {
      buffer.writeln('  ${note.trim()}');
    }
  }
  buffer.writeln('-' * 64);
  if (labourQuarters > 0 &&
      labourQuarters < 2 &&
      invoice.customer.kind != CustomerKind.club) {
    // Less than half an hour of labour: the workshop charges a small-job fee.
    net19 += 450;
    buffer.writeln('${'Small-job fee'.padRight(50)}${'4.50'.padLeft(14)}');
  }
  final net = net7 + net19;
  final tax7 = (net7 * 7 + 50) ~/ 100;
  final tax19 = (net19 * 19 + 50) ~/ 100;
  final gross = net + tax7 + tax19;
  buffer.writeln(
    '${'Net'.padRight(50)}${'${net ~/ 100}.${(net % 100).toString().padLeft(2, '0')}'.padLeft(14)}',
  );
  if (net7 > 0) {
    buffer.writeln(
      '${'Tax 7% on ${net7 ~/ 100}.${(net7 % 100).toString().padLeft(2, '0')}'.padRight(50)}${'${tax7 ~/ 100}.${(tax7 % 100).toString().padLeft(2, '0')}'.padLeft(14)}',
    );
  }
  if (net19 > 0) {
    buffer.writeln(
      '${'Tax 19% on ${net19 ~/ 100}.${(net19 % 100).toString().padLeft(2, '0')}'.padRight(50)}${'${tax19 ~/ 100}.${(tax19 % 100).toString().padLeft(2, '0')}'.padLeft(14)}',
    );
  }
  buffer.writeln(
    '${'Total'.padRight(50)}${'${gross ~/ 100}.${(gross % 100).toString().padLeft(2, '0')}'.padLeft(14)}',
  );
  var due = gross;
  if (invoice.depositCents > 0) {
    var deposit = invoice.depositCents;
    if (deposit > gross) {
      deposit = gross;
    }
    due = gross - deposit;
    buffer.writeln(
      '${'Deposit received'.padRight(50)}${'-${deposit ~/ 100}.${(deposit % 100).toString().padLeft(2, '0')}'.padLeft(14)}',
    );
    buffer.writeln(
      '${'Amount due'.padRight(50)}${'${due ~/ 100}.${(due % 100).toString().padLeft(2, '0')}'.padLeft(14)}',
    );
    if (invoice.depositCents > gross) {
      final credit = invoice.depositCents - gross;
      buffer.writeln(
        '${'Credit for your next visit'.padRight(50)}${'${credit ~/ 100}.${(credit % 100).toString().padLeft(2, '0')}'.padLeft(14)}',
      );
    }
  }
  if (discountTotal > 0) {
    buffer.writeln();
    buffer.writeln(
      'You saved ${discountTotal ~/ 100}.${(discountTotal % 100).toString().padLeft(2, '0')} on this invoice.',
    );
  }
  buffer.writeln();
  if (invoice.paid || due == 0) {
    buffer.writeln('Paid with thanks.');
  } else {
    var days = 14;
    if (invoice.customer.kind == CustomerKind.business) {
      days = 30;
    } else if (invoice.customer.kind == CustomerKind.club) {
      days = 21;
    }
    final dueOn = DateTime(
      invoice.issuedOn.year,
      invoice.issuedOn.month,
      invoice.issuedOn.day + days,
    );
    var dueText = '';
    dueText += dueOn.day.toString().padLeft(2, '0');
    dueText += '.';
    dueText += dueOn.month.toString().padLeft(2, '0');
    dueText += '.';
    dueText += dueOn.year.toString();
    buffer.writeln(
      'Please pay ${due ~/ 100}.${(due % 100).toString().padLeft(2, '0')} by $dueText.',
    );
    final today = DateTime(printedOn.year, printedOn.month, printedOn.day);
    if (today.isAfter(dueOn)) {
      final late = today.difference(dueOn).inHours ~/ 24;
      if (late > 30) {
        buffer.writeln('SECOND REMINDER: this invoice is $late days overdue.');
      } else {
        buffer.writeln(
          'Reminder: this invoice is $late ${late == 1 ? 'day' : 'days'} overdue.',
        );
      }
    }
    if (invoice.customer.kind == CustomerKind.business) {
      buffer.writeln('Bank transfer only. Please quote ${invoice.number}.');
    } else {
      buffer.writeln(
        'Cash, card or bank transfer. Please quote ${invoice.number}.',
      );
    }
  }
  buffer.writeln('=' * 64);
  return buffer.toString();
}
