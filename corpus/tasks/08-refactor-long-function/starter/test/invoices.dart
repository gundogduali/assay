import 'package:invoice_text/invoice_text.dart';

/// Printed on DateTime(2026, 3, 9) in the tests.
final privateCustomer = Invoice(
  number: 'R-2026-0412',
  issuedOn: DateTime(2026, 3, 2),
  customer: const Customer(
    name: 'Jule Brandt',
    kind: CustomerKind.private,
    addressLines: ['Lindenweg 4', '  ', '24103 Northport'],
  ),
  items: const [
    LineItem(
      description: 'Brake pads, pair',
      kind: ItemKind.part,
      quantity: 2,
      unitPriceCents: 1290,
    ),
    LineItem(
      description: 'Fit brake pads and adjust',
      kind: ItemKind.labour,
      quantity: 1,
      unitPriceCents: 1600,
      note: 'Rear brake cable is worn.',
    ),
  ],
);

/// Printed on DateTime(2026, 3, 9, 16, 45) in the tests.
final businessCustomer = Invoice(
  number: 'R-2026-0388',
  issuedOn: DateTime(2026, 1, 20),
  customer: const Customer(
    name: 'Harbour Couriers Ltd',
    kind: CustomerKind.business,
    addressLines: ['Quay 7', '24103 Northport'],
    taxNumber: '27/431/00912',
    loyaltyYears: 6,
  ),
  items: const [
    LineItem(
      description: 'Puncture-proof tyre 28 inch, reinforced',
      kind: ItemKind.part,
      quantity: 12,
      unitPriceCents: 3495,
    ),
    LineItem(
      description: 'Inner tube',
      kind: ItemKind.part,
      quantity: 6,
      unitPriceCents: 695,
    ),
    LineItem(
      description: 'Fleet service',
      kind: ItemKind.labour,
      quantity: 18,
      unitPriceCents: 1600,
    ),
    LineItem(
      description: 'Cargo bike rental',
      kind: ItemKind.rental,
      quantity: 8,
      unitPriceCents: 2900,
      note: 'Returned with a full battery.',
    ),
  ],
  depositCents: 20000,
);

/// Printed on DateTime(2026, 3, 21) in the tests.
final club = Invoice(
  number: 'R-2026-0420',
  issuedOn: DateTime(2026, 2, 27),
  customer: const Customer(
    name: 'RV Northport 1904',
    kind: CustomerKind.club,
    addressLines: ['c/o T. Aksoy', 'Ringstrasse 31', '24103 Northport'],
  ),
  items: const [
    LineItem(
      description: 'Chain 11-speed',
      kind: ItemKind.part,
      quantity: 10,
      unitPriceCents: 2450,
    ),
    LineItem(
      description: 'Wheel truing',
      kind: ItemKind.labour,
      quantity: 6,
      unitPriceCents: 1600,
    ),
    LineItem(
      description: 'Trailer rental',
      kind: ItemKind.rental,
      quantity: 3,
      unitPriceCents: 1500,
    ),
  ],
);

/// Printed on DateTime(2026, 3, 5) in the tests.
final paidInAdvance = Invoice(
  number: 'R-2026-0431',
  issuedOn: DateTime(2026, 3, 5),
  customer: const Customer(
    name: 'Milan Petersen',
    kind: CustomerKind.private,
    addressLines: [],
    loyaltyYears: 5,
  ),
  items: const [
    LineItem(
      description: 'Bell',
      kind: ItemKind.part,
      quantity: 1,
      unitPriceCents: 899,
    ),
  ],
  depositCents: 5000,
);

/// Printed on DateTime(2026, 2, 2) in the tests.
final businessWithoutTaxNumber = Invoice(
  number: 'R-2026-0007',
  issuedOn: DateTime(2026, 1, 2),
  customer: const Customer(
    name: 'Bakery Sonnenschein',
    kind: CustomerKind.business,
    addressLines: ['Market 1'],
    taxNumber: '',
  ),
  items: const [
    LineItem(
      description: 'Safety check',
      kind: ItemKind.labour,
      quantity: 1,
      unitPriceCents: 1600,
    ),
  ],
);
