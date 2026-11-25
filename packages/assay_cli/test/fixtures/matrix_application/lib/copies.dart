import 'src//members.dart';

/// A shape that is drawn.
class Shape {
  /// The shape at [width].
  String drawn({int width = 10}) => 'x' * width;
}

/// A shape that is drawn narrow.
class Narrow extends Shape {
  @override
  String drawn({int width = 4}) => '-' * width;
}

/// A tag with a count.
class Tag {
  /// Creates the tag [label] seen [count] times.
  const Tag({this.label = '', this.count = 0});

  /// The label.
  final String label;

  /// How often the tag was seen.
  final int count;

  /// This tag with [label].
  Tag copyWith({String? label}) => Tag(label: label ?? this.label);
}

/// The members of classes, for the application to name.
List<Object> get classMembers => [
  const Zero(1).inReach,
  const Stored(1).limit,
  Cache().hits,
  Words('').isEmpty,
  Narrow().drawn(),
  const Tag(count: 1).copyWith().count,
];
