import 'dart:convert';

/// A length in meters.
extension type Meters(int _value) {}

/// The state of an order.
enum Stage { open, paid, sent }

/// An order that was placed.
class Order {
  /// Creates the order in [stage], placed [at].
  Order(this.stage, this.at);

  /// The state of the order.
  final Stage stage;

  /// When the order was placed.
  final DateTime at;

  /// The order as JSON.
  Map<String, Object?> toJson() => {'stage': stage.name, 'at': at};
}

/// Whether [count] is a name.
bool isName(int count) => count is String;

/// The tags that [text] holds.
List<String> tagsOf(String text) => jsonDecode(text) as List<String>;

/// [length] in meters.
Meters inMeters(int length) => length as Meters;

/// The stage stored as [code].
Stage stageOf(int code) => Stage.values[code];

/// What [stage] is called.
String labelOfStage(Stage stage) => switch (stage) {
  Stage.open => 'open',
  Stage.paid => 'paid',
  _ => 'sent',
};

/// [value] as text.
String shown<T>(Object value) => '$value';

/// A shelf of things of the type [Stage].
class Shelf<Stage> {}
