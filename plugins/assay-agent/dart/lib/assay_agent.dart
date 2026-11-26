/// The core of the assay agent plugin: what it keeps for each session of
/// an AI coding agent in the project, under `.dart_tool/assay_agent/`, and
/// how it takes the mark of the project when it first observes a session;
/// how it reads the JSON result of `assay gate`, and the message to the
/// agent and the notices to the person that it composes from it; and the
/// turn end, which runs `assay gate` on the change of a session and says
/// whether the agent is held, what it is handed and what the person is
/// told; the agent adapters of Claude Code and of Codex, each of which
/// reads the inputs of its agent's hooks and gives the answers their form,
/// and the reader of the patches with which Codex edits files; and how the
/// program assay is found and checked.
library;

export 'src/agent/agent_adapter.dart';
export 'src/agent/agent_hooks.dart';
export 'src/assay_program/assay_location.dart';
export 'src/assay_program/assay_run.dart';
export 'src/assay_program/assay_version.dart';
export 'src/assay_program/command_line.dart';
export 'src/claude_code/claude_code_adapter.dart';
export 'src/codex/apply_patch.dart';
export 'src/codex/codex_adapter.dart';
export 'src/ledger/file_touch.dart';
export 'src/ledger/ledger_record.dart';
export 'src/ledger/session_ledger.dart';
export 'src/message/delivered_record.dart';
export 'src/message/gate_message.dart';
export 'src/message/person_notice.dart';
export 'src/printable.dart';
export 'src/result/gate_result.dart';
export 'src/result/json_fields.dart' show ResultFormatException;
export 'src/result/result_items.dart';
export 'src/result/result_kinds.dart';
export 'src/session/hook_log.dart';
export 'src/session/housekeeping.dart';
export 'src/session/observed_session.dart';
export 'src/session/project_marker.dart';
export 'src/session/session_observation.dart';
export 'src/session/session_reports.dart';
export 'src/session/session_store.dart'
    show SessionState, SessionStore, SessionStoreException;
export 'src/turn_end/assay_gate.dart';
export 'src/turn_end/blocked_state.dart';
export 'src/turn_end/gate_program.dart';
export 'src/turn_end/ledger_changes.dart';
export 'src/turn_end/told_record.dart';
export 'src/turn_end/turn_end.dart';
export 'src/turn_end/turn_end_answer.dart';
