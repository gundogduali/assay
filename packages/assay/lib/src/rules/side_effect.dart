/// What a build must not do, with what a violation says of it.
enum SideEffect {
  /// A controller is created.
  controllerCreated(
    message:
        'This creates a controller each time the widget is built: the one '
        'before it is lost with what it held, and is never released.',
    howToFix:
        "Create it once, as a field of a State or in its 'initState', and "
        "release it in 'dispose'.",
  ),

  /// A future is started.
  futureStarted(
    message:
        'This starts a future each time the widget is built, so its work '
        'starts again at every rebuild.',
    howToFix:
        "Start it once, in 'initState' or in a callback, keep the future in "
        'a field and read the field here.',
  ),

  /// A stream is made anew for a builder of streams.
  streamMade(
    message:
        'This makes a new stream each time the widget is built, so the '
        "'StreamBuilder' drops its subscription and listens anew at every "
        'rebuild, and loses what it showed.',
    howToFix:
        "Make the stream once, in 'initState' or in a field of a State, and "
        'pass the field here.',
  ),

  /// `setState` is called.
  setStateCalled(
    message:
        "This 'setState' call runs while the widget is being built, where "
        'it throws.',
    howToFix:
        'Call it from a callback, such as the handler of a button; while '
        'building, use the new value directly.',
  );

  const SideEffect({required this.message, required this.howToFix});

  /// What is wrong at a violation of this kind.
  final String message;

  /// One line that says how to fix a violation of this kind.
  final String howToFix;
}
