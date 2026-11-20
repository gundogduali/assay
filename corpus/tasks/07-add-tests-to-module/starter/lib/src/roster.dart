import 'breach.dart';
import 'house_rules.dart';
import 'shift.dart';

/// The shifts of a planning period, with the checks on them.
class Roster {
  Roster({this.rules = const HouseRules()});

  final HouseRules rules;
  final List<Shift> _shifts = [];

  /// Every shift, in the order of their start.
  List<Shift> get shifts => List.unmodifiable(_shifts);

  /// The employees who have at least one shift, in alphabetical order.
  List<String> get employees =>
      {for (final shift in _shifts) shift.employee}.toList()..sort();

  /// Adds [shift] and keeps the shifts in the order of their start.
  void add(Shift shift) {
    _shifts.add(shift);
    _shifts.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : a.employee.compareTo(b.employee);
    });
  }

  /// Removes [shift]. Returns whether it was there.
  bool remove(Shift shift) => _shifts.remove(shift);

  /// The shifts of [employee], in the order of their start.
  List<Shift> shiftsOf(String employee) => [
    for (final shift in _shifts)
      if (shift.employee == employee) shift,
  ];

  /// The paid hours of [employee] over the whole roster, or only on the
  /// days from [from] up to and excluding [until] when given.
  double paidHoursOf(String employee, {DateTime? from, DateTime? until}) {
    var total = Duration.zero;
    for (final shift in shiftsOf(employee)) {
      if (from != null && shift.day.isBefore(from)) continue;
      if (until != null && !shift.day.isBefore(until)) continue;
      total += shift.paidTime;
    }
    return total.inMinutes / 60;
  }

  /// Gives the shift of [from] to [to]: both keep their times, the
  /// employees are exchanged.
  ///
  /// Throws a [StateError] when one of the two is not in the roster.
  void swap(Shift from, Shift to) {
    if (!_shifts.contains(from) || !_shifts.contains(to)) {
      throw StateError('Both shifts must be in the roster.');
    }
    remove(from);
    remove(to);
    add(
      Shift(
        employee: to.employee,
        role: from.role,
        start: from.start,
        end: from.end,
      ),
    );
    add(
      Shift(
        employee: from.employee,
        role: to.role,
        start: to.start,
        end: to.end,
      ),
    );
  }

  /// Every breach of the house rules, in the order of the days.
  List<Breach> breaches() {
    final found = <Breach>[
      for (final employee in employees) ...[
        ..._doubleBookings(employee),
        ..._longDays(employee),
        ..._shortRests(employee),
        ..._longRuns(employee),
      ],
      ..._daysWithoutBarista(),
    ];
    found.sort((a, b) => a.day.compareTo(b.day));
    return found;
  }

  List<Breach> _doubleBookings(String employee) {
    final own = shiftsOf(employee);
    return [
      for (var i = 0; i < own.length; i++)
        for (var j = i + 1; j < own.length; j++)
          if (own[i].overlaps(own[j]))
            Breach(
              kind: BreachKind.doubleBooked,
              day: own[j].day,
              employee: employee,
              message:
                  '$employee has two shifts at once: '
                  '${own[i]} and ${own[j]}',
            ),
    ];
  }

  List<Breach> _longDays(String employee) {
    final perDay = <DateTime, Duration>{};
    for (final shift in shiftsOf(employee)) {
      perDay[shift.day] = (perDay[shift.day] ?? Duration.zero) + shift.paidTime;
    }
    return [
      for (final MapEntry(key: day, value: worked) in perDay.entries)
        if (worked > rules.maxWorkPerDay)
          Breach(
            kind: BreachKind.tooLongDay,
            day: day,
            employee: employee,
            message: '$employee works ${_hours(worked)} h on one day',
          ),
    ];
  }

  List<Breach> _shortRests(String employee) {
    final own = shiftsOf(employee);
    final found = <Breach>[];
    for (var i = 1; i < own.length; i++) {
      final before = own[i - 1];
      final after = own[i];
      if (after.day == before.day) continue;
      final rest = after.start.difference(before.end);
      if (rest < rules.minRest) {
        found.add(
          Breach(
            kind: BreachKind.tooLittleRest,
            day: after.day,
            employee: employee,
            message:
                '$employee has ${_hours(rest)} h of rest before '
                'the shift',
          ),
        );
      }
    }
    return found;
  }

  List<Breach> _longRuns(String employee) {
    final days = {for (final shift in shiftsOf(employee)) shift.day}.toList()
      ..sort();
    final found = <Breach>[];
    var run = 0;
    DateTime? previous;
    for (final day in days) {
      final follows = previous != null && day.difference(previous).inDays == 1;
      run = follows ? run + 1 : 1;
      if (run == rules.maxDaysInARow + 1) {
        found.add(
          Breach(
            kind: BreachKind.tooManyDaysInARow,
            day: day,
            employee: employee,
            message:
                '$employee works more than ${rules.maxDaysInARow} '
                'days in a row',
          ),
        );
      }
      previous = day;
    }
    return found;
  }

  List<Breach> _daysWithoutBarista() {
    final days = {for (final shift in _shifts) shift.day}.toList()..sort();
    final found = <Breach>[];
    for (final day in days) {
      final baristas = [
        for (final shift in _shifts)
          if (shift.role == Role.barista && shift.day == day) shift,
      ];
      var coveredUntil = day.add(rules.opensAt);
      final closing = day.add(rules.closesAt);
      for (final shift in baristas) {
        if (shift.start.isAfter(coveredUntil)) break;
        if (shift.end.isAfter(coveredUntil)) coveredUntil = shift.end;
      }
      if (coveredUntil.isBefore(closing)) {
        found.add(
          Breach(
            kind: BreachKind.noBarista,
            day: day,
            message: 'No barista from ${_clock(coveredUntil)} on',
          ),
        );
      }
    }
    return found;
  }

  static String _hours(Duration time) =>
      (time.inMinutes / 60).toStringAsFixed(1);

  static String _clock(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';
}
