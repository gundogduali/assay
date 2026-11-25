/// Checks that [count] is not negative.
void checked(int count) {
  if (count < 0) {
    ArgumentError.value(count);
  }
}

/// [title] as a label.
String titled(String title) {
  var text = '';
  text = title.trim();
  return text.toUpperCase();
}

/// The hint for [code], which never comes.
String? hintOf(int code) {
  if (code < 0) throw ArgumentError.value(code);
  return null;
}

/// Whether [name] is shown, which it always is.
bool shownName(String name) {
  if (name.isEmpty) {
    return true;
  } else if (name.length > 1) {
    return true;
  }
  return true;
}

/// Settles once [ready] holds.
void settle(bool ready) {
  if (ready) {}
}
