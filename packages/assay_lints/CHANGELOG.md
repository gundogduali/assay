## 0.2.0

- The three presets name assay's analyzer plugin at exactly 0.2.0.
- `recommended` and `strict` switch on the four new rules of assay 0.2.0: `discarded_new_value`, `json_number_cast_to_double`, `collection_as_map_key` and `mutating_cascade_assigned`. `core` is unchanged.
- An example, under the tab Example on pub.dev.

## 0.1.0

- First release: the three presets of assay, each holding all of the one before it, and each naming assay's analyzer plugin at exactly 0.1.0.
- `core`: the blocking rules that do not wait in a later preset.
- `recommended`: every rule but those that wait in `strict`, moderate limits and a chosen set of the SDK's lints.
- `strict`: every rule, tight limits, more of the SDK's lints and the strict language modes.
- No Dart code and no dependency.
