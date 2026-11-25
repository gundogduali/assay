import 'package:flutter/widgets.dart';

class _Tally extends StatefulWidget {
  const _Tally();

  @override
  State<_Tally> createState() => _TallyState();
}

class _TallyState extends State<_Tally> {
  int _count = 0;

  void _add() {
    _count++;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('$_count'),
      SizedBox(height: 2),
      GestureDetector(onTap: _add, child: Text('add')),
    ],
  );
}

/// The parts of the layout, for the application to name.
List<Object> get layoutParts => [_Tally.new];
