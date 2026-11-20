import 'package:fair_share/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String textOf(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data ?? '';

  Future<void> typeBill(WidgetTester tester, String amount) async {
    await tester.enterText(find.byType(TextField), amount);
    await tester.pump();
  }

  testWidgets('shows a hint until a bill is typed', (tester) async {
    await tester.pumpWidget(const FairShareApp());

    expect(find.text('Type the bill to see the shares.'), findsOneWidget);
    expect(find.byKey(const Key('total')), findsNothing);
  });

  testWidgets('splits the bill with 10% tip between two by default', (
    tester,
  ) async {
    await tester.pumpWidget(const FairShareApp());

    await typeBill(tester, '84.50');

    expect(textOf(tester, 'tip'), '8.45');
    expect(textOf(tester, 'total'), '92.95');
    expect(textOf(tester, 'per-person'), '46.48');
    expect(find.text('0.01 left over for the kitty'), findsOneWidget);
  });

  testWidgets('follows the chosen tip', (tester) async {
    await tester.pumpWidget(const FairShareApp());
    await typeBill(tester, '120');

    await tester.tap(find.text('20%'));
    await tester.pump();

    expect(textOf(tester, 'tip'), '24.00');
    expect(textOf(tester, 'total'), '144.00');
    expect(textOf(tester, 'per-person'), '72.00');
  });

  testWidgets('follows the number of people', (tester) async {
    await tester.pumpWidget(const FairShareApp());
    await typeBill(tester, '120');
    await tester.tap(find.text('20%'));
    await tester.pump();

    await tester.tap(find.byTooltip('One person more'));
    await tester.pump();

    expect(textOf(tester, 'people'), '3');
    expect(find.text('Each of 3 pays'), findsOneWidget);
    expect(textOf(tester, 'per-person'), '48.00');
  });

  testWidgets('marks a bill that is not an amount', (tester) async {
    await tester.pumpWidget(const FairShareApp());

    await typeBill(tester, 'twelve');

    expect(find.text('Enter an amount like 84.50'), findsOneWidget);
    expect(find.byKey(const Key('total')), findsNothing);
  });

  testWidgets('starts over', (tester) async {
    await tester.pumpWidget(const FairShareApp());
    await typeBill(tester, '120');
    await tester.tap(find.byTooltip('One person more'));
    await tester.pump();

    await tester.tap(find.byTooltip('Start over'));
    await tester.pump();

    expect(find.text('Type the bill to see the shares.'), findsOneWidget);
    expect(textOf(tester, 'people'), '2');
  });
}
