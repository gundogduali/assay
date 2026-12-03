## 0.2.0

- Eight new rules, 155 in all, 51 of them with a fix:
  - `discarded_new_value`, blocking, from `recommended`: a call whose only effect is the new value it returns, such as `name.trim();` or a lazy `map` of a list, where that value is dropped.
  - `json_number_cast_to_double`, blocking, from `recommended`, with a fix: a cast of decoded JSON to `double`, which throws where the JSON holds a whole number.
  - `collection_as_map_key`, blocking, from `recommended`: a map keyed by lists, sets or maps, or a set of them, whose lookups never find a key built anew.
  - `truncating_comparator`, blocking, from `recommended`, with a fix: a comparator that returns the difference of two numbers cut to an `int`, such as `(a.price - b.price).toInt()`, which takes values less than 1 apart as equal.
  - `mutating_cascade_assigned`, advisory, from `recommended`, with a fix: a cascade that changes a collection the code already holds, such as `items..sort()`, whose value is taken as a new collection.
  - `remainder_for_wrapping`, advisory, from `recommended`, with a fix: `remainder` of a subtraction or a negation, such as `(index - 1).remainder(count)`, which gives -1 where wrapping around wanted the last place.
  - `first_where_without_or_else`, advisory, from `strict`: `firstWhere`, `lastWhere` or `singleWhere` without `orElse`, which throws a `StateError` when no element matches.
  - `parse_of_user_input`, advisory, from `recommended`: `int.parse`, `double.parse`, `num.parse` or `DateTime.parse` of text a person typed, which throws on text such as `12,5`.
- `private_field_never_assigned` also reports a static field with a public name that only its library can reach: a static field of a private class, mixin, enum or extension type, or of an extension without a name. Where a public type alias of the library names the declaration, the field is not reported.
- An example, under the tab Example on pub.dev.

## 0.1.0

- First release: the analyzer plugin of assay, which judges Dart and Flutter code in the editor and in `dart analyze`.
- 147 rules, each blocking or advisory. Ten of them look for security flaws, each with a security class.
- 47 rules have a fix, which the editor offers as a quick fix at the violation.
- Seven metrics: cyclomatic complexity, cognitive complexity, function length, nesting depth, parameter count, methods per class and file length. Six have a limit rule.
- Rules are tuned under the `assay:` key of `analysis_options.yaml`, and suppressed with `// ignore: assay/<rule>` under a comment that gives the reason.
- Every rule links to its page at https://assay-docs.vercel.app/rules/.
