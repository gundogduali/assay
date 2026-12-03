import 'package:flutter/material.dart';

/// [prices] from the lowest to the highest.
List<double> ascending(List<double> prices) =>
    [...prices]..sort((a, b) => (a - b).toInt());

/// The page before [page] of [count], wrapping around at the first.
int pageBefore(int page, int count) => (page - 1).remainder(count);

/// The first of [values] above [limit].
int firstOver(List<int> values, int limit) =>
    values.firstWhere((value) => value > limit);

/// A field whose number is passed on as it is typed.
class AmountField extends StatelessWidget {
  /// Creates the field.
  const AmountField({super.key, required this.changed});

  /// What is given the number typed.
  final ValueChanged<int> changed;

  @override
  Widget build(BuildContext context) =>
      TextField(onChanged: (text) => changed(int.parse(text)));
}

/// The checks of numbers, for the application to name.
List<Object> get numberCode => [
  ascending,
  pageBefore,
  firstOver,
  AmountField.new,
];
