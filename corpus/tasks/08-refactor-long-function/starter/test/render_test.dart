import 'package:invoice_text/invoice_text.dart';
import 'package:test/test.dart';

import 'invoices.dart';

void main() {
  test('renders a private customer with a small job', () {
    expect(renderInvoice(privateCustomer, printedOn: DateTime(2026, 3, 9)), r'''
================================================================
                   KETTENBLATT CYCLE WORKSHOP
                     Millrace 12, Northport
================================================================

Invoice R-2026-0412                             Date: 02.03.2026

Jule Brandt
Lindenweg 4
24103 Northport

Item                               Qty       Price        Amount
----------------------------------------------------------------
Brake pads, pair                     2       12.90         25.80
Fit brake pads and adjust       0.25 h       16.00         16.00
  Rear brake cable is worn.
----------------------------------------------------------------
Small-job fee                                               4.50
Net                                                        46.30
Tax 19% on 46.30                                            8.80
Total                                                      55.10

Please pay 55.10 by 16.03.2026.
Cash, card or bank transfer. Please quote R-2026-0412.
================================================================
''');
  });

  test('renders a business customer with deposit, discounts and a rental', () {
    expect(
      renderInvoice(businessCustomer, printedOn: DateTime(2026, 3, 9, 16, 45)),
      r'''
================================================================
                   KETTENBLATT CYCLE WORKSHOP
                     Millrace 12, Northport
================================================================

Invoice R-2026-0388                             Date: 20.01.2026

Harbour Couriers Ltd
Quay 7
24103 Northport
Tax no. 27/431/00912

Item                               Qty       Price        Amount
----------------------------------------------------------------
Puncture-proof tyre 28 inc...       12       34.95        369.07
  incl. 12% discount (-50.33)
Inner tube                           6        6.95         38.78
  incl. 7% discount (-2.92)
Fleet service                   4.50 h       16.00        259.20
  incl. 10% discount (-28.80)
Cargo bike rental                  8 d       29.00        185.60
  incl. 20% discount (-46.40)
  Returned with a full battery.
----------------------------------------------------------------
Net                                                       852.65
Tax 7% on 185.60                                           12.99
Tax 19% on 667.05                                         126.74
Total                                                     992.38
Deposit received                                         -200.00
Amount due                                                792.38

You saved 128.45 on this invoice.

Please pay 792.38 by 19.02.2026.
Reminder: this invoice is 18 days overdue.
Bank transfer only. Please quote R-2026-0388.
================================================================
''',
    );
  });

  test('renders a club', () {
    expect(renderInvoice(club, printedOn: DateTime(2026, 3, 21)), r'''
================================================================
                   KETTENBLATT CYCLE WORKSHOP
                     Millrace 12, Northport
================================================================

Invoice R-2026-0420                             Date: 27.02.2026

RV Northport 1904
c/o T. Aksoy
Ringstrasse 31
24103 Northport

Item                               Qty       Price        Amount
----------------------------------------------------------------
Chain 11-speed                      10       24.50        208.25
  incl. 15% discount (-36.75)
Wheel truing                    1.50 h       16.00         86.40
  incl. 10% discount (-9.60)
Trailer rental                     3 d       15.00         40.50
  incl. 10% discount (-4.50)
----------------------------------------------------------------
Net                                                       335.15
Tax 7% on 40.50                                             2.84
Tax 19% on 294.65                                          55.98
Total                                                     393.97

You saved 50.85 on this invoice.

Please pay 393.97 by 20.03.2026.
Reminder: this invoice is 1 day overdue.
Cash, card or bank transfer. Please quote R-2026-0420.
================================================================
''');
  });

  test('renders a deposit larger than the total', () {
    expect(renderInvoice(paidInAdvance, printedOn: DateTime(2026, 3, 5)), r'''
================================================================
                   KETTENBLATT CYCLE WORKSHOP
                     Millrace 12, Northport
================================================================

Invoice R-2026-0431                             Date: 05.03.2026

Milan Petersen

Item                               Qty       Price        Amount
----------------------------------------------------------------
Bell                                 1        8.99          8.81
  incl. 2% discount (-0.18)
----------------------------------------------------------------
Net                                                         8.81
Tax 19% on 8.81                                             1.67
Total                                                      10.48
Deposit received                                          -10.48
Amount due                                                  0.00
Credit for your next visit                                 39.52

You saved 0.18 on this invoice.

Paid with thanks.
================================================================
''');
  });

  test('renders a business customer without a tax number', () {
    expect(
      renderInvoice(businessWithoutTaxNumber, printedOn: DateTime(2026, 2, 2)),
      r'''
================================================================
                   KETTENBLATT CYCLE WORKSHOP
                     Millrace 12, Northport
================================================================

Invoice R-2026-0007                             Date: 02.01.2026

Bakery Sonnenschein
Market 1
Tax no. missing - please send it to us

Item                               Qty       Price        Amount
----------------------------------------------------------------
Safety check                    0.25 h       16.00         16.00
----------------------------------------------------------------
Small-job fee                                               4.50
Net                                                        20.50
Tax 19% on 20.50                                            3.90
Total                                                      24.40

Please pay 24.40 by 01.02.2026.
Reminder: this invoice is 1 day overdue.
Bank transfer only. Please quote R-2026-0007.
================================================================
''',
    );
  });

  test('sends a second reminder after more than 30 days', () {
    final text = renderInvoice(club, printedOn: DateTime(2026, 5, 2));

    expect(text, contains('SECOND REMINDER: this invoice is 43 days overdue.'));
  });

  test('sends no reminder on the due date itself', () {
    final text = renderInvoice(club, printedOn: DateTime(2026, 3, 20, 23));

    expect(text, isNot(contains('eminder')));
  });
}
