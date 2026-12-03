## 0.2.0

- Twelve new rules, 159 in all, 51 of them with a fix:
  - `discarded_new_value`, blocking, from `recommended`: a call whose only effect is the new value it returns, such as `name.trim();` or a lazy `map` of a list, where that value is dropped, outside a `try` that catches and outside the test side.
  - `json_number_cast_to_double`, blocking, from `recommended`, with a fix: a cast of decoded JSON to `double`, which throws where the JSON holds a whole number, unless a test before it says the value is a `double`.
  - `collection_as_map_key`, advisory, from `recommended`: a map keyed by lists, sets or maps, such as `Map<List<int>, String>`, whose lookups never find a key built anew.
  - `truncating_comparator`, blocking, from `recommended`, with a fix: a comparator that returns the difference of two numbers cut to an `int`, such as `(a.price - b.price).toInt()`, which takes values less than 1 apart as equal.
  - `mutating_cascade_assigned`, advisory, from `recommended`, with a fix: a cascade that changes a collection the code already holds, such as `items..sort()`, whose value is taken as a new collection; a cascade on a parameter of the function literal whose result it is, as given to `fold`, is left alone.
  - `remainder_for_wrapping`, advisory, from `recommended`, with a fix: `remainder` of a subtraction or a negation, such as `(index - 1).remainder(count)`, which gives -1 where wrapping around wanted the last place; a remainder compared with 0 by `==` or `!=` is left alone.
  - `first_where_without_or_else`, advisory, from `strict`: `firstWhere`, `lastWhere` or `singleWhere` without `orElse`, which throws a `StateError` when no element matches, unless `any` of the same receiver with the same test is known true where it runs.
  - `exposed_mutable_collection`, advisory, from `strict`: a public getter of a public declaration typed as a `List`, a `Set` or a `Map` that gives back a private field, such as `List<Item> get items => _items;`, so that a caller can change the object's own collection.
  - `typedef_for_primitive`, advisory, from `strict`: a type alias of an `int`, a `double`, a `num`, a `String` or a `bool`, such as `typedef OrderId = int;`, which is no type of its own.
  - `same_type_positional_fields`, advisory, from `strict`: a record type in a public signature with two positional fields of the same type that is no type parameter, such as `(double, double)`, and a public alias of a function type with two positional parameters of the same type, whose values can be swapped unnoticed, each declaration once.
  - `parse_of_user_input`, advisory, from `recommended`: `int.parse`, `double.parse`, `num.parse` or `DateTime.parse` of text a person typed, which throws on text such as `12,5`, unless `tryParse` of the same text has been checked before.
  - `substring_of_display_text`, advisory, from `strict`: a `substring` or an index read with an integer literal for a bound, such as `title.substring(0, 20)` or `name[0]`, of a string that goes straight into the text of a `Text`, a `SelectableText` or a `TextSpan`, also through either branch of a conditional, which can cut an emoji in two.
- `private_field_never_assigned` also reports a static field with a public name that only its library can reach: a static field of a private class, mixin, enum or extension type, or of an extension without a name. Where a public type alias of the library names the declaration, the field is not reported.
- An example, under the tab Example on pub.dev.

## 0.1.0

- First release: the analyzer plugin of assay, which judges Dart and Flutter code in the editor and in `dart analyze`.
- 147 rules, each blocking or advisory. Ten of them look for security flaws, each with a security class.
- 47 rules have a fix, which the editor offers as a quick fix at the violation.
- Seven metrics: cyclomatic complexity, cognitive complexity, function length, nesting depth, parameter count, methods per class and file length. Six have a limit rule.
- Rules are tuned under the `assay:` key of `analysis_options.yaml`, and suppressed with `// ignore: assay/<rule>` under a comment that gives the reason.
- Every rule links to its page at https://assay-docs.vercel.app/rules/.
