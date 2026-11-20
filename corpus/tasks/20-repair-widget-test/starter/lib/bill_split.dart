/// How a bill is shared.
class BillSplit {
  const BillSplit({
    required this.billCents,
    required this.tipCents,
    required this.people,
  });

  /// The split of a bill of [billCents] with a tip of [tipPercent] percent
  /// between [people] people. The tip is rounded to the nearest cent.
  factory BillSplit.of({
    required int billCents,
    required int tipPercent,
    required int people,
  }) {
    return BillSplit(
      billCents: billCents,
      tipCents: (billCents * tipPercent + 50) ~/ 100,
      people: people,
    );
  }

  final int billCents;
  final int tipCents;
  final int people;

  int get totalCents => billCents + tipCents;

  /// What each person pays: the total divided by the people, rounded up to
  /// the next cent so that the bill is always covered.
  int get perPersonCents => (totalCents + people - 1) ~/ people;

  /// What is left over when everybody has paid their share.
  int get leftOverCents => perPersonCents * people - totalCents;
}
