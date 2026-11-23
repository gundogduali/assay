import 'dart:async';

/// A class of this package that is named like Flutter's widget.
abstract class Widget {
  /// Creates a widget.
  const Widget();
}

/// A class of this package that is named like Flutter's state.
abstract class State {
  /// Whether the state is still in use.
  bool mounted = true;

  /// Runs [change].
  void setState(void Function() change) => change();

  /// Builds what the state shows.
  Widget build();
}

/// A widget of this package with no content.
class Label extends Widget {
  /// Creates a label.
  const Label();
}

/// A state of this package that does what the rules for Flutter code report
/// in a state of Flutter: it calls `setState` after an await and in `build`,
/// keeps a subscription-like resource it never releases, and returns a
/// widget from a method.
class CounterState extends State {
  /// The controller that the state creates and never closes.
  final StreamController<int> controller = StreamController<int>();

  int _count = 0;

  /// How often the state has counted.
  int get count => _count;

  /// Waits, then counts.
  Future<void> load() async {
    await Future<void>.delayed(Duration.zero);
    setState(() {
      _count += 1;
    });
  }

  Widget _label() => const Label();

  @override
  Widget build() {
    setState(() {
      _count = 0;
    });
    return _label();
  }
}
