/// The command-line host of assay: its own engine, the result it builds, the
/// reporters, the baseline and the commands, with the two merges by which
/// `init` sets a project up; and for the gate the second engine, the
/// decision with its message, the per-session store with the moment a
/// session was first observed, the changed files from git, the session
/// ledger with the command that records in it and the changed files it
/// gives, the new suppressions of a change, and the run that ties them
/// together; the fixes that `fix` finds, applies and writes; the
/// cross-file checks with the one pass over the project they share; and
/// the asset checks with the asset inventory they share.
library;

export 'src/agent_adapters/agent_adapter.dart';
export 'src/agent_adapters/agents.dart';
export 'src/agent_adapters/claude_code_adapter.dart';
export 'src/assets/asset_analysis.dart';
export 'src/assets/asset_checks.dart';
export 'src/assets/asset_inventory.dart';
export 'src/assets/asset_references.dart';
export 'src/assets/dart_strings.dart';
export 'src/assets/declared_asset.dart';
export 'src/assets/missing_asset_variants.dart';
export 'src/assets/oversized_assets.dart';
export 'src/assets/package_files.dart';
export 'src/assets/unused_assets.dart';
export 'src/baseline/baseline.dart';
export 'src/baseline/baseline_file.dart';
export 'src/baseline/baseline_matching.dart';
export 'src/baseline/baseline_run.dart';
export 'src/changes/changed_files_source.dart';
export 'src/changes/configuration_changes.dart';
export 'src/changes/git_changed_files.dart';
export 'src/changes/git_differences.dart';
export 'src/changes/git_program.dart';
export 'src/changes/ledger_changed_files.dart';
export 'src/changes/new_suppressions.dart';
export 'src/changes/placed_suppression.dart';
export 'src/changes/standing_ignores.dart';
export 'src/command_runner.dart';
export 'src/commands/end_requests.dart';
export 'src/commands/environment.dart';
export 'src/commands/exit_codes.dart';
export 'src/commands/program_output.dart';
export 'src/commands/version_agreement.dart';
export 'src/cross_file/cross_file_analysis.dart';
export 'src/cross_file/cross_file_checks.dart';
export 'src/cross_file/cross_file_pass.dart';
export 'src/cross_file/entry_points.dart';
export 'src/cross_file/file_facts.dart';
export 'src/cross_file/packages.dart';
export 'src/cross_file/unused_files.dart';
export 'src/engine/engine.dart';
export 'src/failure_text.dart';
export 'src/fingerprint/fingerprint.dart';
export 'src/fix/fix_hunks.dart';
export 'src/fix/fix_plan.dart';
export 'src/fix/fix_writing.dart';
export 'src/fix/fixed_text.dart';
export 'src/gate/blocked_state.dart';
export 'src/gate/both_engines.dart';
export 'src/gate/delivered_record.dart';
export 'src/gate/gate.dart';
export 'src/gate/gate_decision.dart';
export 'src/gate/gate_input.dart';
export 'src/gate/gate_reports.dart';
export 'src/gate/gate_run.dart';
export 'src/gate/person_notice.dart';
export 'src/gate/told_record.dart';
export 'src/init/claude_code_hooks.dart';
export 'src/init/preset_adoption.dart';
export 'src/ledger/file_touch.dart';
export 'src/ledger/ledger_record.dart';
export 'src/ledger/session_ledger.dart';
export 'src/mark/baseline_mark.dart';
export 'src/mark/configuration_mark.dart';
export 'src/mark/cross_file_mark.dart';
export 'src/mark/ignored_files.dart';
export 'src/mark/mark_entries.dart';
export 'src/mark/mark_file.dart';
export 'src/mark/project_mark.dart';
export 'src/mark/session_base.dart';
export 'src/metrics/metric_collection.dart';
export 'src/printable.dart';
export 'src/project/project.dart';
export 'src/reporters/console_reporter.dart';
export 'src/reporters/console_style.dart';
export 'src/reporters/github_reporter.dart';
export 'src/reporters/gitlab_reporter.dart';
export 'src/reporters/html_reporter.dart';
export 'src/reporters/json_reporter.dart';
export 'src/reporters/report_target.dart';
export 'src/reporters/reporter.dart';
export 'src/reporters/sarif_reporter.dart';
export 'src/result/asset_report.dart';
export 'src/result/checks_run.dart';
export 'src/result/cross_file_report.dart';
export 'src/result/gate_details.dart';
export 'src/result/gate_run_facts.dart';
export 'src/result/metric_report.dart';
export 'src/result/metric_values.dart';
export 'src/result/result.dart';
export 'src/result/result_baseline.dart';
export 'src/result/result_configuration.dart';
export 'src/result/result_file.dart';
export 'src/result/result_violation.dart';
export 'src/result/verdict.dart';
export 'src/second_engine/process_tree.dart';
export 'src/second_engine/program_runner.dart';
export 'src/second_engine/second_engine.dart';
export 'src/second_engine/second_engine_outcome.dart';
export 'src/session/hook_log.dart';
export 'src/session/housekeeping.dart';
export 'src/session/session_observation.dart';
export 'src/session/session_store.dart';
export 'src/version.dart';
