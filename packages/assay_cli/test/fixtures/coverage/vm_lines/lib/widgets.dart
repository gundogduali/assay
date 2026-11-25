abstract class Widget {
  const Widget({this.key});
  final String? key;
}

class Text extends Widget {
  const Text(this.data, {super.key, this.style});
  final String data;
  final String? style;
}

class Column extends Widget {
  const Column({super.key, this.children = const []});
  final List<Widget> children;
}

class Button extends Widget {
  const Button({required this.onPressed, required this.child});
  final void Function() onPressed;
  final Widget child;
}

class Theme {
  const Theme(this.textTheme);
  final TextTheme textTheme;
  static Theme of(Object context) => const Theme(TextTheme('body'));
}

class TextTheme {
  const TextTheme(this.bodyLarge);
  final String bodyLarge;
}

abstract class State<T> {
  late T widget;
  void setState(void Function() change) => change();
  Widget build(Object context);
}

class Counter extends Widget {
  const Counter({super.key, required this.title, required this.items});
  final String title;
  final List<String> items;
}

class CounterState extends State<Counter> {
  int _count = 0;
  bool _expanded = false;

  void _increment() {
    setState(() {
      _count++;
    });
  }

  @override
  Widget build(Object context) {
    final theme = Theme.of(context);
    return Column(
      key: widget.key,
      children: [
        // dart format off
        Text(
          '${widget.title}: $_count',
          style: theme.textTheme.bodyLarge,
        ),
        const Text('static'),
        if (_expanded)
          Text(widget.items.join(', ')),
        ...widget.items.map((item) => Text(item)),
        Button(
          onPressed: _increment,
          child: const Text('add'),
        ),
        Button(
          onPressed: () {
            setState(() => _expanded = !_expanded);
          },
          child: Text(
            _expanded ? 'less' : 'more',
          ),
        ),
        // dart format on
      ],
    );
  }
}

class Plain extends Widget {
  const Plain({required this.label});
  final String label;

  Widget build(Object context) {
    // dart format off
    return Column(
      children: [
        Text(label),
        Text(
          label,
        ),
      ],
    );
    // dart format on
  }
}
