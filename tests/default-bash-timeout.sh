#!/usr/bin/env bash
# Covers the default timeout for foreground Claude Bash calls.

set -euo pipefail

# The folder containing this test and its shared helpers.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
# The hook script used by Claude's Bash matcher.
HOOK="$SCRIPT_DIR/../src/hooks/claude/default-bash-timeout/default-bash-timeout.sh"

# shellcheck source=SCRIPTDIR/lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"

# Checks the default timeout and the three cases where Bash input stays as sent.
main() {
	# The exact update Claude should receive, including the original Bash fields.
	local expected='{"hookSpecificOutput":{"hookEventName":"PreToolUse","updatedInput":{"command":"pwd","description":"Show the current folder","run_in_background":false,"timeout":120000}}}'

	assert_reply '{"tool_name":"Bash","tool_input":{"command":"pwd","description":"Show the current folder","run_in_background":false}}' "$expected"
	assert_reply '{"tool_name":"Bash","tool_input":{"command":"pwd","timeout":30000}}' ''
	assert_reply '{"tool_name":"Bash","tool_input":{"command":"pwd","run_in_background":true}}' ''
	assert_reply '{malformed JSON' ''

	printf '✓ default Bash timeout tests passed\n'
}

# Checks that a hook call exits successfully and emits only the expected reply.
#
# @param  {string}  payload
#     The input sent on standard input.
# @param  {string}  expected
#     The expected JSON reply, or an empty string for no output.
assert_reply() {
	# The input Claude sends to the hook.
	local payload="$1"
	# The reply expected from the hook.
	local expected="$2"
	# The hook's output, including any unexpected error messages.
	local output
	output=$(printf '%s' "$payload" | bash "$HOOK" 2>&1) || fail "Hook failed for input: $payload"

	if [[ -n "$expected" ]]; then
		jq -es --argjson expected "$expected" '. == [$expected]' <<< "$output" >/dev/null \
			|| fail "Unexpected hook reply: $output"
	else
		assert_equals "$output" ''
	fi
}

main "$@"
