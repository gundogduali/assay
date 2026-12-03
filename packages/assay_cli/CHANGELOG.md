## 0.2.0

- The box `Baseline growth` of `assay gate`, on the console and in the full report, gives the time of a growth record to the second, as the baseline file and the box `Growth records` write it, and no longer with milliseconds.
- Depends on `assay` 0.2.0, with twelve new rules, `discarded_new_value`, `json_number_cast_to_double`, `collection_as_map_key`, `truncating_comparator`, `mutating_cascade_assigned`, `remainder_for_wrapping`, `first_where_without_or_else`, `exposed_mutable_collection`, `typedef_for_primitive`, `same_type_positional_fields`, `parse_of_user_input` and `substring_of_display_text`, and with `private_field_never_assigned` reporting also a static field with a public name of a private declaration. `assay fix` applies the fixes of 51 rules.
- An example, under the tab Example on pub.dev.

## 0.1.0

- First release: the command-line program `assay`, with the commands `check`, `gate`, `mark`, `init`, `config`, `baseline`, `fix`, `metrics`, `trend`, `cross-file`, `assets`, `project-files` and `version`.
- The gate judges the whole project against the baseline, or with `--scope changed` the files a change touched, with assay's rules, the SDK lints and the compiler.
- The baseline records the violations a project already has, so that the gate fails only on new ones.
- Reporters: `console`, `json`, `sarif`, `gitlab`, `github` and `markdown`, and `html` for `metrics` and `trend`.
- `assay fix` applies the fixes of the 47 rules that have one; `assay metrics` lists the values of the seven metrics, the duplicated code and, given a coverage report, the line coverage.
- Five cross-file checks, three asset checks and five project-file checks, all advisory.
- Snapshots of a run of `gate` or `metrics`, and `assay trend`, which shows how they moved.
- `assay version --json` names the result schema `assay.result/3`, which the agent plugin for Claude Code and Codex reads when it runs the gate at the end of each turn.
