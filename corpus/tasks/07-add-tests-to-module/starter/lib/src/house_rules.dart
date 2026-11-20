/// The limits a roster is checked against.
class HouseRules {
  const HouseRules({
    this.maxWorkPerDay = const Duration(hours: 10),
    this.minRest = const Duration(hours: 11),
    this.maxDaysInARow = 6,
    this.opensAt = const Duration(hours: 7),
    this.closesAt = const Duration(hours: 19),
  });

  /// The most paid time one employee may work on one calendar day.
  final Duration maxWorkPerDay;

  /// The shortest rest between the last shift of one day and the first
  /// shift of the next.
  final Duration minRest;

  /// The most calendar days in a row on which one employee may work.
  final int maxDaysInARow;

  /// When the café opens, as time since midnight.
  final Duration opensAt;

  /// When the café closes, as time since midnight.
  final Duration closesAt;
}
