#!/usr/bin/env bash
# Gives foreground Bash calls a two-minute timeout when they have no timeout.
# Without a timeout, Claude's REPL can wait up to ten minutes for a stuck command.
# When the timeout expires, the command carries on in the background.

jq -c '
	.tool_input
	| select((has("timeout") or .run_in_background) | not)
	| {hookSpecificOutput: {hookEventName: "PreToolUse", updatedInput: (. + {timeout: 120000})}}
' 2>/dev/null || exit 0
