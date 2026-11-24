import 'package:flutter/material.dart';

/// A badge that is laid out and built wrongly.
class Badge extends StatelessWidget {
  /// Creates the badge.
  const Badge({super.key, required this.faded});

  /// How far the badge is faded.
  final double faded;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Center(child: Expanded(child: Text('badge'))),
      SizedBox(width: MediaQuery.of(context).size.width),
      Opacity(opacity: faded, child: Image.network('https://example.com/b')),
      GestureDetector(child: Text('tap')),
      TextField(),
      Badge(faded: faded),
    ],
  );
}

/// A title that follows a controller.
class Follower extends StatefulWidget {
  /// Creates the title.
  const Follower({super.key, required this.controller});

  /// The controller whose text is followed.
  final TextEditingController controller;

  @override
  State<Follower> createState() => _FollowerState();
}

class _FollowerState extends State<Follower> {
  _FollowerState() {
    _title = widget.controller.text;
  }

  String _title = '';

  @override
  void initState() {
    widget.controller.addListener(_changed);
    super.initState();
  }

  void _changed() {}

  @override
  Widget build(BuildContext context) => Text(_title);
}
