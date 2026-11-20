# Tidy up the invoice renderer

The package in this directory, `invoice_text`, renders the invoices of our bicycle workshop as plain text. All of it happens in one function, `renderInvoice` in `lib/src/render.dart`, which has grown with every special case of the last three years. Nobody likes to touch it any more, and next month we have to add a third tax rate and a second language.

Please restructure it so that it can be read and changed with confidence. Adding the tax rate and the language is not part of this work.

- The behaviour must not change. For every invoice and printing day, the text must be the same as before, character for character.
- `renderInvoice(invoice, printedOn: ...)` stays as the way in, with the same signature, and the model classes in `lib/src/invoice.dart` keep their public shape, because other programs of ours call them.
- The tests in `test/` pass today and must pass unchanged afterwards. If you think they leave behaviour unprotected that your changes could touch, add tests first.
- How you divide the work is up to you; what we want is that each piece can be understood by itself and that the repeated parts exist once.

`dart test` must pass when you are done.
