import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/agent_adapters/claude_code_adapter.dart';

/// The agents assay has an agent adapter for: by the name the command line
/// knows an agent by, its adapter. It is the one list of them. Every
/// command that a hook of an agent starts takes its `--agent` from here,
/// and an agent is added here.
const agentAdapters = <String, AgentAdapter>{
  ClaudeCodeAdapter.name: ClaudeCodeAdapter(),
};
