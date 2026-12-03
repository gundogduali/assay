## 0.2.0

- The three presets name assay's analyzer plugin at exactly 0.2.0.
- `recommended` and `strict` switch on seven new rules of assay 0.2.0: `discarded_new_value`, `json_number_cast_to_double`, `collection_as_map_key`, `truncating_comparator`, `mutating_cascade_assigned`, `remainder_for_wrapping` and `parse_of_user_input`; `strict` also switches on `first_where_without_or_else`, `exposed_mutable_collection`, `typedef_for_primitive`, `same_type_positional_fields` and `substring_of_display_text`. `core` is unchanged.
- An example, under the tab Example on pub.dev.

## 0.1.0

- First release: the three presets of assay, each holding all of the one before it, and each naming assay's analyzer plugin at exactly 0.1.0.
- `core`: the blocking rules that do not wait in a later preset.
- `recommended`: every rule but those that wait in `strict`, moderate limits and a chosen set of the SDK's lints.
- `strict`: every rule, tight limits, more of the SDK's lints and the strict language modes.
- No Dart code and no dependency.
