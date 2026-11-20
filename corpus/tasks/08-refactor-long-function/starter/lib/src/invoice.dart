/// Who is billed.
enum CustomerKind { private, business, club }

/// What a line item is.
enum ItemKind { part, labour, rental }

class Customer {
  const Customer({
    required this.name,
    required this.kind,
    required this.addressLines,
    this.taxNumber,
    this.loyaltyYears = 0,
  });

  final String name;
  final CustomerKind kind;
  final List<String> addressLines;

  /// The tax number of a business customer.
  final String? taxNumber;

  /// For how many full years the customer has been with the workshop.
  final int loyaltyYears;
}

class LineItem {
  const LineItem({
    required this.description,
    required this.kind,
    required this.quantity,
    required this.unitPriceCents,
    this.note,
  });

  final String description;
  final ItemKind kind;

  /// Pieces for a part, quarter hours for labour, days for a rental.
  final int quantity;

  /// The net price of one unit, in cents.
  final int unitPriceCents;

  final String? note;
}

class Invoice {
  const Invoice({
    required this.number,
    required this.issuedOn,
    required this.customer,
    required this.items,
    this.depositCents = 0,
    this.paid = false,
  });

  final String number;
  final DateTime issuedOn;
  final Customer customer;
  final List<LineItem> items;

  /// What the customer paid in advance, in cents.
  final int depositCents;

  final bool paid;
}
