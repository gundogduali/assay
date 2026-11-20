# invoice_text

Renders the invoices of our bicycle workshop as plain text, 64 characters wide, for the receipt printer and for e-mails.

```dart
final text = renderInvoice(invoice, printedOn: DateTime(2026, 3, 9));
```

All amounts are whole cents. Prices of line items are net; tax is added per tax rate.
