/// Greets [name], or whoever is there.
String greet(String? name) => 'Hello, ${name ?? 'you'}.';

/// Says goodbye to [name].
String farewell(String name) => 'Goodbye, $name.';

/// The greeting that nothing uses any more.
String oldGreeting() => 'Hi.';
