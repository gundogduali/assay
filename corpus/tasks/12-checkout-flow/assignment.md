# Checkout for the coffee roastery shop

A coffee roastery sells beans through its app. Browsing and the basket exist elsewhere; please build the checkout, starting from a basket that is handed to it.

## Steps

1. **Basket**: the items with quantity steppers and a remove action, a field for a discount code, and the subtotal. An empty basket cannot go on.
2. **Delivery address**: name, street, postcode, city, country (a fixed list of six countries), phone number (optional). Postcodes are checked per country as far as length and digits go. A switch "Billing address is different" reveals a second address form.
3. **Delivery method**: standard, express, or pick-up at the roastery. Prices depend on the country and on the weight of the basket; pick-up is free and only offered for the roastery's own country. Express is not offered for more than 10 kg.
4. **Payment**: card (number, name, expiry, security code) or invoice. The card number is checked with the usual checksum and grouped in fours while typing; the expiry must not be in the past. Invoice is offered only up to a total of 150.
5. **Review**: everything on one page, with an "Edit" link per section that jumps to that step and returns to the review afterwards. A checkbox for the terms must be ticked. "Place order" sends the order.
6. **Confirmation**: order number and summary. From here there is no way back into the finished checkout.

## Rules

- A step indicator shows where the user is. Steps already completed can be tapped; later ones cannot.
- "Back" never loses what was typed. Changing something that a later step depends on (the country, for example) makes that later step ask again.
- Totals are shown at every step: subtotal, discount, delivery, tax, total. Prices include tax; the tax part is shown. Money must add up exactly, to the cent.
- Discount codes: `FIRST10` takes 10% off the items, `FREESHIP` makes standard delivery free; anything else is rejected with a message. One code at a time.
- Placing the order can fail (payment declined, item sold out in the meantime, no connection). Each failure is explained, and the user can correct things and try again without retyping. The button cannot be pressed twice.

## Behind it

There is no backend. Define an `OrderService` interface for validating a discount code, quoting delivery prices and placing the order, with a fake implementation that waits a little and can be made to fail in each of the ways above. The checkout gets the service and the basket from outside.

## Tests

Unit tests for the money, the validation and the rules; widget tests for a complete order, for going back and editing from the review, and for each failure.

## Delivery

The directory you are in is empty. Create the application here as a Flutter package named `bean_checkout`: `pubspec.yaml`, `lib/` and `test/` are what we need. Leave the platform folders (`android/`, `ios/`, `web/` and so on) out; we generate them ourselves.

It targets the current stable Flutter (Dart 3.11 or later). It must compile, and `flutter test` must pass.
