/// What holds the parts of a mark of a project, each as an entry by its
/// name: the per-session store of a session, or the file of a project
/// mark. Each part reads itself from such entries and adds itself to
/// them, so that both hold a part in the same form.
///
/// [Holder] is the type of the entries with a part added.
abstract interface class MarkEntries<Holder> {
  /// The value of the entry named [entry] as JSON holds it, or `null` when
  /// there is no such entry.
  Object? operator [](String entry);

  /// These entries with [value] as the entry named [entry]. [value] is a
  /// JSON value: a text, a number, a truth value, `null`, or a list or a
  /// map of such.
  Holder withEntry(String entry, Object? value);

  /// The failure to throw where the entry named [entry] holds no [part],
  /// such as `a baseline mark`: it says where the entry is and what to do
  /// about it.
  Exception notA(String entry, String part);
}
