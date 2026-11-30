TOOL-CALL CHECKPOINT (round limit of {{TOOL_CALL_LIMIT}} reached): Stop starting new work.

Scout, Implementer, and Reviewer: finish or safely pause your current assignment. Report to whoever assigned it through your assigned reporting channel, including completed work, remaining work, and whether your context is safe to reset. Say `Safe to reset: yes` only when a replacement could start at the next action without re-reading.

Orchestrator: when a report arrives or you reach your own limit, save durable progress records and the task handoff before asking for a reset. When you ask for a reset, name the runtime's own context reset, such as `/clear`.

Any role waiting on a report it requested: end your turn and wait for delivery instead of polling or repeatedly checking status.
