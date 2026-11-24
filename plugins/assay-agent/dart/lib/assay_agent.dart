/// The core of the assay agent plugin: what it keeps for each session of
/// an AI coding agent in the project, under `.dart_tool/assay_agent/`, and
/// how it takes the mark of the project when it first observes a session.
library;

export 'src/ledger/file_touch.dart';
export 'src/ledger/ledger_record.dart';
export 'src/ledger/session_ledger.dart';
export 'src/session/hook_log.dart';
export 'src/session/housekeeping.dart';
export 'src/session/observed_session.dart';
export 'src/session/project_marker.dart';
export 'src/session/session_observation.dart';
export 'src/session/session_reports.dart';
export 'src/session/session_store.dart'
    show SessionState, SessionStore, SessionStoreException;
