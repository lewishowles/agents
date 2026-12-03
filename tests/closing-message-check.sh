#!/usr/bin/env bash
# Covers Stop-hook corrections for Orchestrator closing messages.

set -euo pipefail

# The folder containing this test and its shared helpers.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
# The repository containing the hook under test.
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
# A temporary folder for captured hook output.
TEST_ROOT=$(mktemp -d)

# shellcheck source=SCRIPTDIR/lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"

trap cleanup EXIT

# Runs the Stop hook with a final response and role.
#
# @param  {string}  reply
#     The final response text to check.
# @param  {string}  role
#     The HCOM tag for the responding agent.
# @param  {boolean}  active
#     Whether Claude is continuing after an earlier Stop hook.
# @param  {string}  team_role
#     The optional agent-team role, which takes precedence over the HCOM tag.
run_hook() {
	# The final response text to check.
	local reply="$1"
	# The responding agent's HCOM role tag.
	local role="$2"
	# Whether Claude is already continuing after a Stop hook.
	local active="$3"
	# The environment used to select the hook's role.
	local -a hook_env=(env -u AGENT_TEAM_ROLE "HCOM_TAG=$role")
	if (( $# >= 4 )); then
		hook_env=(env "AGENT_TEAM_ROLE=$4" "HCOM_TAG=$role")
	fi

	jq -n --arg reply "$reply" --argjson active "$active" \
		'{last_assistant_message: $reply, stop_hook_active: $active, transcript_path: "/missing/transcript.jsonl"}' \
		| "${hook_env[@]}" bash "$REPO_DIR/src/hooks/claude/check-closing-message/check-closing-message.sh" > "$TEST_ROOT/output.json"
}

# Asserts that the hook sends an invalid reply back for correction.
#
# @param  {string}  reply
#     The reply expected to be blocked.
# @param  {string}  reason
#     A phrase expected in the correction reason.
assert_blocked() {
	# The reply expected to be blocked.
	local reply="$1"
	# A phrase expected in the correction reason.
	local reason="$2"
	# The correction reason decoded from the hook output.
	local actual_reason

	run_hook "$reply" 'Agents-closing-message-layout-orchestrator' false

	assert_equals "$(jq -r '.decision' "$TEST_ROOT/output.json")" 'block'
	actual_reason="$(jq -r '.reason' "$TEST_ROOT/output.json")"
	[[ "$actual_reason" == *"$reason"* ]] || fail "Expected the correction reason to include: $reason"
}

# Asserts that the hook lets a reply finish without output.
#
# @param  {string}  reply
#     The reply expected to pass.
# @param  {string}  role
#     The HCOM role tag used for the check.
# @param  {boolean}  active
#     Whether Claude is already continuing after a Stop hook.
assert_allowed() {
	# The reply expected to pass.
	local reply="$1"
	# The responding agent's HCOM role tag.
	local role="$2"
	# Whether Claude is already continuing after a Stop hook.
	local active="$3"

	run_hook "$reply" "$role" "$active"

	assert_empty "$TEST_ROOT/output.json"
}

assert_blocked $'Result ready.\n> **Over to you:** Please commit the changes.' 'Commit message'
assert_blocked $'Result ready.\n**Please run**\n```sh\nagent-run run validate\n```\n**Summary**\nDone.' '"**Summary**"'
assert_blocked $'**Please run**\n> **Summary**\n> Details follow.' '"**Summary**"'
assert_blocked $'**Please run**\n**A "quoted" label**' '"**A "quoted" label**"'
assert_blocked $'**Commit message**\n\n```text\nfix(hooks): check closing replies\n```\n> **Over to you:** Please commit the changes.' 'Commit message'
assert_blocked $'**Please run**\n```sh\nagent-run run validate\n```\n> **Over to you**\n> **1.** Run the check.\n> **2.** Commit the changes.' 'Commit message'
assert_blocked $'**Please run**\n```sh\nagent-run run validate\n```\n> **Over to you:** Don\'t commit until the check passes, then commit the changes.' 'Commit message'
assert_allowed $'> **Over to you:** I won\'t commit anything; the changes are ready for you to review.' 'Agents-closing-message-layout-orchestrator' false
assert_blocked $'**Please run:**\n```sh\nagent-run run validate\n```' '"**Please run:**"'

assert_allowed $'Result ready.\n**Commit message**\n```text\nfix(hooks): check closing replies\n```\n> **Over to you:** Please commit the changes.' 'Agents-closing-message-layout-orchestrator' false
assert_allowed $'Here is the proposal.\n**What we will do**\nAdd the hook.' 'Agents-closing-message-layout-orchestrator' false
assert_allowed $'An ordinary reply with **bold** text.' 'Agents-closing-message-layout-orchestrator' false
assert_allowed $'**Please run**\n```sh\nagent-run run validate\n```\nCommit the changes after review.\n> **Over to you:** Send the result here.' 'Agents-closing-message-layout-orchestrator' false
assert_allowed $'**Please run**\n```sh\n**Example**\n```\n> **Over to you:** Send the result here.' 'Agents-closing-message-layout-orchestrator' false
assert_allowed $'**Please run**\n```sh\nagent-run run validate\n```\n**Commit message**\n```text\nfix(hooks): check closing replies\n```\n> **Over to you**\n> **1.** Run the check.\n>\n> **2.** Commit the changes.\n> → **Commit.** When it passes.' 'Agents-closing-message-layout-orchestrator' false
assert_allowed $'**Please run**\n```sh\nagent-run run validate\n```\n> **Over to you:** Nothing to commit yet; send the result here.' 'Agents-closing-message-layout-orchestrator' false
assert_allowed $'**Please run**\n**Summary**' 'Agents-closing-message-layout-implementer' false
assert_allowed $'**Please run**\n**Summary**' 'Agents-closing-message-layout-orchestrator' true
assert_allowed $'Here is what changed.\n**Please run** the focused test when you have time.\n**Note:** nothing else.' 'Agents-closing-message-layout-orchestrator' false
assert_allowed '' 'Agents-closing-message-layout-orchestrator' false

run_hook $'**Please run**\n**Summary**' 'Agents-closing-message-layout-implementer' false orchestrator
assert_equals "$(jq -r '.decision' "$TEST_ROOT/output.json")" 'block'
run_hook $'**Please run**\n**Summary**' 'Agents-closing-message-layout-orchestrator' false implementer
assert_empty "$TEST_ROOT/output.json"
run_hook $'**Please run**\n**Summary**' orchestrator false
assert_equals "$(jq -r '.decision' "$TEST_ROOT/output.json")" 'block'

printf '✓ closing-message check tests passed\n'
