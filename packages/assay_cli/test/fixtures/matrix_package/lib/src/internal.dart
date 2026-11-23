/// [parts] with [separator] between them.
String joined(List<String> parts, {String? separator}) =>
    parts.join(separator ?? '');

/// A label that nothing uses. The library exports neither of the two.
String unusedLabel() => 'unused';
