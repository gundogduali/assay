import 'dart:math' as math;

import 'package:assay_cli/src/trend/trend_series.dart';
import 'package:meta/meta.dart';

/// The box of a chart of the trend page and the scale of its values: where
/// a point and a value stand in it, and the values its ticks are at.
///
/// The points stand side by side in their order across the box, one alone
/// in its middle. The values run from a round number at or below the
/// lowest, never below zero, to one at or above the highest, in steps of
/// 1, 2 or 5 times a power of ten: at least 1 for a count, a tenth for a
/// share and a mean, as they are shown. Values that are all the same have
/// a step more below them, down to zero, and above them.
@immutable
final class TrendScale {
  const TrendScale._(this._form, this._low, this._step, this._steps);

  /// The scale of [numbers], the values a chart draws, which are of
  /// [form]: at least one.
  factory TrendScale.of(List<num> numbers, {required SeriesForm form}) {
    final lowest = numbers.reduce(math.min);
    final highest = numbers.reduce(math.max);
    final spread = highest - lowest;
    final step = _stepOf(
      (spread > 0 ? spread : math.max(highest.abs(), 1)) / _intervals,
      form,
    );
    // A series that never moves gets a step of room below it and above it,
    // so that its line stands inside the box and not on its edge.
    final room = spread > 0 ? 0 : 1;
    final low = math.max(0, (lowest / step + _slack).floor() - room) * step;
    final steps = math.max(((highest - low) / step - _slack).ceil() + room, 1);
    return TrendScale._(form, low, step, steps);
  }

  final SeriesForm _form;
  final double _low;
  final double _step;
  final int _steps;

  /// The width of the box, in the units of the chart.
  static const width = 320;

  /// The height of the box.
  static const height = 160;

  /// Where the values start, left of which their ticks are written.
  static const left = 44;

  /// Where the values end.
  static const right = 310;

  /// The line of the highest tick.
  static const top = 14;

  /// The line of the lowest tick.
  static const bottom = 132;

  /// The line the days are written on, under the box of the values.
  static const dateLine = 150;

  /// How far left of the box the value of a tick ends.
  static const tickGap = 6;

  /// How far below its line the value of a tick is written, to stand in
  /// the middle of it.
  static const tickShift = 3;

  /// Where the triangle of an event starts, above the box.
  static const markTop = 7;

  /// Half the width of the triangle of an event.
  static const markHalf = 4;

  /// How far a dash of a threshold at one point reaches to either side.
  static const dash = 6;

  /// The radius of a dot.
  static const dotRadius = 2.5;

  /// How many points a chart has at most for a dot to be drawn at each.
  static const dotsUpTo = 50;

  /// How far apart two days under a chart stand at least, so that they do
  /// not overlap.
  static const dateGap = 100;

  /// Where the point [index] of [count] stands across the box.
  static double xOf(int index, int count) => count == 1
      ? (left + right) / 2
      : left + index * (right - left) / (count - 1);

  /// Where [value] stands up the box.
  double yOf(num value) =>
      bottom - (value - _low) / (_step * _steps) * (bottom - top);

  /// The values of the ticks, from the lowest to the highest.
  List<double> get ticks => [
    for (var tick = 0; tick <= _steps; tick++) _low + tick * _step,
  ];

  /// [tick] as the scale writes it: with a tenth where its steps are
  /// smaller than 1, and a share with its percent sign.
  String tickText(double tick) {
    final number = tick.toStringAsFixed(_step < 1 ? 1 : 0);
    return _form == SeriesForm.share ? '$number%' : number;
  }

  /// The round step at or above [raw] for values of [form].
  static double _stepOf(double raw, SeriesForm form) {
    final magnitude = math
        .pow(_ten, (math.log(raw) / math.ln10).floor())
        .toDouble();
    final factor = _factors.firstWhere(
      (factor) => raw <= factor * magnitude,
      orElse: () => _ten,
    );
    final least = form == SeriesForm.count ? 1 : _tenth;
    return math.max<num>(factor * magnitude, least).toDouble();
  }

  /// How many steps the values span at least.
  static const _intervals = 4;

  /// The factors of a power of ten a step may be.
  static const _factors = [1, 2, 5];

  static const _ten = 10;

  static const _tenth = 0.1;

  /// What a count of steps may be off a whole one by an error of the
  /// arithmetic of doubles, above or below, and still be that one.
  static const _slack = 1e-9;
}
