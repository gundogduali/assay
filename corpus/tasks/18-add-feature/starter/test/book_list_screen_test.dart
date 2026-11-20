import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_list/app.dart';
import 'package:reading_list/data/book_store.dart';

void main() {
  testWidgets('shows the books and how many are finished', (tester) async {
    await tester.pumpWidget(ReadingListApp(store: BookStore.withSamples()));

    expect(find.text('The Summer Book'), findsOneWidget);
    expect(find.text('0 of 3 finished'), findsOneWidget);

    await tester.tap(find.text('Stoner'));
    await tester.pump();

    expect(find.text('1 of 3 finished'), findsOneWidget);
  });

  testWidgets('adds a suggested book', (tester) async {
    await tester.pumpWidget(ReadingListApp(store: BookStore()));
    expect(find.text('No books yet. Suggest the first one.'), findsOneWidget);

    await tester.tap(find.byTooltip('Suggest a book'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to list'));
    await tester.pump();
    expect(find.text('Please fill this in'), findsNWidgets(3));

    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Emma');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Author'),
      'Jane Austen',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Suggested by'),
      'Paul',
    );
    await tester.tap(find.text('Add to list'));
    await tester.pumpAndSettle();

    expect(find.text('Emma'), findsOneWidget);
    expect(find.text('Jane Austen · suggested by Paul'), findsOneWidget);
  });

  testWidgets('removes a book by swiping and brings it back on undo', (
    tester,
  ) async {
    await tester.pumpWidget(ReadingListApp(store: BookStore.withSamples()));

    await tester.drag(find.text('Stoner'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Stoner'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Stoner'), findsOneWidget);
  });
}
