import 'package:flutter/material.dart';

/// The number of an order.
typedef OrderId = int;

/// The place at [latitude] and [longitude], as a map takes it.
(double, double) placeAt(double latitude, double longitude) =>
    (latitude, longitude);

/// The orders kept on a shelf.
class Shelf {
  final List<OrderId> _orders = [];

  /// The orders on the shelf.
  List<OrderId> get orders => _orders;
}

/// The first letter of a name.
class Initial extends StatelessWidget {
  /// Creates the initial of [name].
  const Initial({super.key, required this.name});

  /// The name whose first letter is shown.
  final String name;

  @override
  Widget build(BuildContext context) => Text(name[0]);
}

/// The checks of the shapes of values, for the application to name.
List<Object> get shapeCode => [placeAt, Shelf().orders, Initial.new];
