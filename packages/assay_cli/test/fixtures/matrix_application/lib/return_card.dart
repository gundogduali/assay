import 'package:flutter/widgets.dart';

/// The card of a return, a copy of the card of an order.
class ReturnCard extends StatelessWidget {
  /// Creates the card of [items], numbered [number], at [total].
  const ReturnCard({
    super.key,
    required this.number,
    required this.items,
    required this.total,
  });

  /// The number.
  final int number;

  /// What is in it.
  final List<String> items;

  /// What it costs.
  final double total;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('Number $number'),
      if (items.isEmpty)
        const Text('Nothing in it')
      else
        Row(children: [for (final item in items) Expanded(child: Text(item))]),
      Text('${items.length} items for ${total.toStringAsFixed(2)}'),
    ],
  );
}
