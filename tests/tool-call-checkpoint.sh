#!/usr/bin/env bash
# Checks that the tool-call checkpoint hook counts rounds, picks each role's limit,
# and delivers its count and limit notes on Claude and Codex.

set -euo pipefail

# The directory containing this test and its shared helpers.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
# The repository containing the hook under test.
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
# A temporary folder for the hook's saved counts and output during this run.
TEST_ROOT=$(mktemp -d)
# The hook to run. Set TOOL_CALL_CHECKPOINT_HOOK to run a broken copy and confirm the test fails.
HOOK="${TOOL_CALL_CHECKPOINT_HOOK:-$REPO_DIR/src/hooks/shared/tool-call-checkpoint.sh}"

# shellcheck source=SCRIPTDIR/lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"
trap cleanup EXIT

# Sends one event to the hook and saves its output.
#
# @param  {string}  runtime
#     The Claude or Codex runtime.
# @param  {string}  event
#     The event to send.
# @param  {number}  batch_size
#     The number of tools in a Claude batch.
# @param  {string}  source
#     The session start source, when testing a cleared session.
run_hook() {
	# The runtime selects the hook's output format.
	local runtime="$1"
	# The event selects counting or note delivery.
	local event="$2"
	# The number of tool calls in one Claude batch, which should count as one round.
	local batch_size="$3"
	# A clear source resets the session's saved count.
	local source="${4:-}"

	# Environment passed to the hook. AGENT_TEAM_ROLE is added only when the
	# scenario sets it, because the hook treats the variable as present even when empty.
	local -a hook_env=("TMPDIR=$TEST_ROOT" "HCOM_TAG=$TAG" "AGENT_TOOL_CALL_LIMIT=$OVERRIDE" "HCOM_PLANNING_WORKFLOW=$PLANNING")

	if [[ "$TEAM_ROLE_SET" == true ]]; then
		hook_env+=("AGENT_TEAM_ROLE=$TEAM_ROLE")
	fi

	jq -n --arg session "$SESSION" --arg event "$event" --arg source "$source" --argjson size "$batch_size" \
		'{hook_event_name: $event, session_id: $session, source: $source, tool_name: "Bash", tool_calls: [range(0; $size) | {tool_name: "Bash"}]}' \
		| env -u AGENT_TEAM_ROLE "${hook_env[@]}" bash "$HOOK" "$runtime" > "$TEST_ROOT/output.json"
}

# Starts a scenario with fresh counter state.
#
# @param  {string}  name
#     A unique name for the scenario.
# @param  {string}  tag
#     The team role to check.
# @param  {string}  override
#     The explicit limit, or an empty value.
start_case() {
	# The scenario name, which keeps each scenario's saved count separate.
	local name="$1"
	# The team tag, whose role decides the limit.
	TAG="$2"
	# The AGENT_TOOL_CALL_LIMIT value, which beats the role limit when valid.
	OVERRIDE="$3"
	# The HCOM planning workflow is disabled unless this scenario enables it.
	PLANNING=""
	# The AGENT_TEAM_ROLE value, used only when TEAM_ROLE_SET is true.
	TEAM_ROLE=""
	# Whether the scenario runs as a role started by agent-team.
	TEAM_ROLE_SET=false
	# The session ID the hook saves this scenario's count under.
	SESSION="checkpoint-$name-$$"
}

# Reads the saved count and limit for this scenario.
#
# @param  {string}  runtime
#     The runtime whose state is read.
read_count() {
	# The runtime prefixes the saved state file.
	local runtime="$1"
	cat "$TEST_ROOT/agent-tool-call-checkpoints/$runtime-$SESSION"
}

# The first counted event selects the correct limit for every role and override.
# The table columns are name, team tag, override, and expected limit.
while IFS='|' read -r name tag override expected; do
	start_case "$name" "$tag" "$override"
	run_hook claude PostToolBatch 1
	assert_empty "$TEST_ROOT/output.json"
	assert_equals "$(read_count claude)" "1 $expected"
done <<'CASES'
default|Agents-reviewer||20
invalid|Agents-reviewer|invalid|20
zero|Agents-reviewer|0|20
override|Agents-reviewer|7|7
scout|Agents-scout||40
implementer|Agents-implementer||40
reviewer|Agents-reviewer||20
orchestrator|Agents-orchestrator||20
worker-override|Agents-implementer|7|7
CASES

# On Claude, parallel tool calls count as one round, a count note appears at round 5,
# and the limit note appears once at round 10 instead of a count note.
start_case claude-batch Agents-reviewer 10
run_hook claude PreToolUse 0
assert_empty "$TEST_ROOT/output.json"
run_hook claude PreToolUse 0
assert_empty "$TEST_ROOT/output.json"
run_hook claude PostToolBatch 2
assert_equals "$(read_count claude)" '1 10'
for _ in 2 3 4; do
	run_hook claude PostToolBatch 1
	assert_empty "$TEST_ROOT/output.json"
done
run_hook claude PostToolBatch 1
assert_equals "$(jq -r '.hookSpecificOutput.additionalContext' "$TEST_ROOT/output.json")" 'Tool rounds so far: 5 of 10.'
for _ in 6 7 8 9; do
	run_hook claude PostToolBatch 1
	assert_empty "$TEST_ROOT/output.json"
done
run_hook claude PostToolBatch 1
assert_contains "$TEST_ROOT/output.json" 'limit of 10 reached'
assert_not_contains "$TEST_ROOT/output.json" 'Tool rounds so far:'
assert_contains "$TEST_ROOT/output.json" 'record what the human sends after the limit'
assert_contains "$TEST_ROOT/output.json" 'stop making tool calls'
assert_contains "$TEST_ROOT/output.json" 'HCOM Scout, Implementer, and Reviewer'
run_hook claude PostToolBatch 1
assert_empty "$TEST_ROOT/output.json"
assert_equals "$(read_count claude)" '10 10'

# On Codex, each model request is a round, and the next tool call gets the latest saved
# note once: a waiting count note updates to the current count, and the limit note replaces it.
start_case codex Agents-reviewer 15
run_hook codex PreToolUse 0
assert_empty "$TEST_ROOT/output.json"
for _ in 1 2 3 4 5 6; do
	run_hook codex PreModelRequest 0
	assert_empty "$TEST_ROOT/output.json"
done
assert_equals "$(read_count codex)" '6 15'
run_hook codex PreToolUse 0
assert_equals "$(jq -r '.hookSpecificOutput.additionalContext' "$TEST_ROOT/output.json")" 'Tool rounds so far: 6 of 15.'
run_hook codex PreToolUse 0
assert_empty "$TEST_ROOT/output.json"
for _ in 7 8 9 10 11 12 13 14 15; do
	run_hook codex PreModelRequest 0
	assert_empty "$TEST_ROOT/output.json"
done
run_hook codex PreToolUse 0
assert_contains "$TEST_ROOT/output.json" 'limit of 15 reached'
# A waiting count note is saved as the word "count", so a limit note added after it,
# instead of replacing it, would start with that word.
assert_equals "$(jq -r '.hookSpecificOutput.additionalContext | startswith("count")' "$TEST_ROOT/output.json")" 'false'
assert_contains "$TEST_ROOT/output.json" 'record what the human sends after the limit'
assert_contains "$TEST_ROOT/output.json" 'stop making tool calls'
run_hook codex PreToolUse 0
assert_empty "$TEST_ROOT/output.json"

# Every agent-team role counts without an HCOM tag and gets a count note at round 5.
while IFS='|' read -r role expected; do
	start_case "agent-team-$role" '' ''
	TEAM_ROLE="$role"
	TEAM_ROLE_SET=true
	for _ in 1 2 3 4; do
		run_hook claude PostToolBatch 1
		assert_empty "$TEST_ROOT/output.json"
	done
	run_hook claude PostToolBatch 1
	assert_equals "$(read_count claude)" "5 $expected"
	assert_equals "$(jq -r '.hookSpecificOutput.additionalContext' "$TEST_ROOT/output.json")" "Tool rounds so far: 5 of $expected."
done <<'CASES'
orchestrator|20
reviewer|20
scout|40
implementer|40
CASES

# The agent-team role decides the limit when the HCOM tag names another role.
start_case agent-team-precedence Agents-scout ''
TEAM_ROLE=reviewer
TEAM_ROLE_SET=true
run_hook claude PostToolBatch 1
assert_equals "$(read_count claude)" '1 20'

start_case agent-team-worker Agents-reviewer ''
TEAM_ROLE=implementer
TEAM_ROLE_SET=true
run_hook claude PostToolBatch 1
assert_equals "$(read_count claude)" '1 40'

# An empty or unknown agent-team role uses the default limit with no tag or a worker tag.
while IFS='|' read -r role tag; do
	start_case "agent-team-default-${role:-empty}-${tag:-no-tag}" "$tag" ''
	TEAM_ROLE="$role"
	TEAM_ROLE_SET=true
	run_hook claude PostToolBatch 1
	assert_equals "$(read_count claude)" '1 20'
done <<'CASES'
|
|Agents-scout
designer|
designer|Agents-scout
CASES

# An explicit limit still wins for an agent-team role.
start_case agent-team-override '' 7
TEAM_ROLE=scout
TEAM_ROLE_SET=true
run_hook claude PostToolBatch 1
assert_equals "$(read_count claude)" '1 7'

# The HCOM planning exemption remains for HCOM-only sessions.
start_case hcom-planning Agents-scout ''
PLANNING=1
run_hook claude PostToolBatch 1
assert_empty "$TEST_ROOT/output.json"
[[ ! -e "$TEST_ROOT/agent-tool-call-checkpoints/claude-$SESSION" ]]

# Agent-team roles continue counting during an HCOM planning workflow.
start_case agent-team-planning Agents-scout ''
TEAM_ROLE=reviewer
TEAM_ROLE_SET=true
PLANNING=1
run_hook claude PostToolBatch 1
assert_equals "$(read_count claude)" '1 20'

# A session without either team variable does not count.
start_case ordinary-session '' ''
run_hook claude PostToolBatch 1
assert_empty "$TEST_ROOT/output.json"
[[ ! -e "$TEST_ROOT/agent-tool-call-checkpoints/claude-$SESSION" ]]

# Clearing the session restarts the counter for an agent-team role.
start_case agent-team-clear '' ''
TEAM_ROLE=scout
TEAM_ROLE_SET=true
run_hook claude PostToolBatch 1
assert_equals "$(read_count claude)" '1 40'
run_hook claude SessionStart 0 clear
assert_equals "$(read_count claude)" '0 40'
run_hook claude PostToolBatch 1
assert_equals "$(read_count claude)" '1 40'

# Codex counts agent-team model requests and sends the saved count note.
start_case agent-team-codex '' ''
TEAM_ROLE=implementer
TEAM_ROLE_SET=true
for _ in 1 2 3 4 5; do
	run_hook codex PreModelRequest 0
done
assert_equals "$(read_count codex)" '5 40'
run_hook codex PreToolUse 0
assert_equals "$(jq -r '.hookSpecificOutput.additionalContext' "$TEST_ROOT/output.json")" 'Tool rounds so far: 5 of 40.'

# Codex saves the agent-team limit note until the next tool call and delivers it once.
start_case agent-team-codex-limit '' 1
TEAM_ROLE=reviewer
TEAM_ROLE_SET=true
run_hook codex PreModelRequest 0
assert_empty "$TEST_ROOT/output.json"
assert_equals "$(read_count codex)" '1 1'
assert_contains "$TEST_ROOT/agent-tool-call-checkpoints/codex-$SESSION.pending-note" 'early-stop report described in the team rules'
run_hook codex PreToolUse 0
assert_contains "$TEST_ROOT/output.json" 'early-stop report described in the team rules'
assert_not_contains "$TEST_ROOT/output.json" 'team-send'
run_hook codex PreToolUse 0
assert_empty "$TEST_ROOT/output.json"

# A cleared Codex session drops an agent-team limit note before it is delivered.
start_case agent-team-codex-clear '' 1
TEAM_ROLE=reviewer
TEAM_ROLE_SET=true
run_hook codex PreModelRequest 0
assert_empty "$TEST_ROOT/output.json"
assert_contains "$TEST_ROOT/agent-tool-call-checkpoints/codex-$SESSION.pending-note" 'early-stop report described in the team rules'
run_hook codex SessionStart 0 clear
assert_equals "$(read_count codex)" '0 1'
assert_empty "$TEST_ROOT/agent-tool-call-checkpoints/codex-$SESSION.pending-note"
run_hook codex PreToolUse 0
assert_empty "$TEST_ROOT/output.json"

# A session with both an HCOM tag and an agent-team role gets the agent-team note.
start_case agent-team-note Agents-reviewer 1
TEAM_ROLE=reviewer
TEAM_ROLE_SET=true
run_hook claude PostToolBatch 1
assert_contains "$TEST_ROOT/output.json" 'round limit of 1 reached'
assert_contains "$TEST_ROOT/output.json" 'Start no new work'
assert_not_contains "$TEST_ROOT/output.json" 'Any role may still'
assert_contains "$TEST_ROOT/output.json" 'After the limit, an Orchestrator may still use the rounds needed'
assert_contains "$TEST_ROOT/output.json" 'early-stop report described in the team rules'
assert_not_contains "$TEST_ROOT/output.json" 'Safe to reset'
assert_not_contains "$TEST_ROOT/output.json" 'HCOM'
assert_not_contains "$TEST_ROOT/output.json" 'team-send'

# The agent-team Orchestrator sees the post-limit recording exception.
start_case agent-team-orchestrator-note '' 1
TEAM_ROLE=orchestrator
TEAM_ROLE_SET=true
run_hook claude PostToolBatch 1
assert_contains "$TEST_ROOT/output.json" 'After the limit, an Orchestrator may still use the rounds needed'

# agent-team counts the role variable as set even when it is empty, so the
# hook does too.
start_case empty-agent-team-role Agents-reviewer 1
TEAM_ROLE_SET=true
run_hook claude PostToolBatch 1
assert_contains "$TEST_ROOT/output.json" 'early-stop report described in the team rules'

printf '✓ tool-call checkpoint tests passed\n'
