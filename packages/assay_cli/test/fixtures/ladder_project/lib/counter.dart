import 'package:flutter/widgets.dart';

class Counter extends StatefulWidget {
  const Counter({super.key});

  @override
  State<Counter> createState() => _CounterState();
}

class _CounterState extends State<Counter> {
  int _count = 0;

  Future<void> _load() async {
    await Future<void>.delayed(Duration.zero);
    setState(() {
      _count += 1;
    });
  }

  @override
  Widget build(BuildContext context) =>
      GestureDetector(onTap: _load, child: Text('$_count'));
}
