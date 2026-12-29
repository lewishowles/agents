#!/usr/bin/env bash
# Covers the role filter and byte-for-byte delivery of the human-facing rules.

set -euo pipefail

# The folder containing this test and its shared assertions.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# The source folder for the hook and its canonical rules.
HOOK_DIRECTORY="$SCRIPT_DIR/../src/hooks/shared"
# The hook Claude and Codex run.
HOOK="$HOOK_DIRECTORY/human-facing-rules.sh"
# The rules the hook must print without changes.
RULES="$HOOK_DIRECTORY/human-facing-rules.md"
# The isolated folder for captured output and links.
TEST_ROOT="$(mktemp -d)"
# The most recent hook output, including its trailing newline.
OUTPUT="$TEST_ROOT/output"

# shellcheck source=SCRIPTDIR/lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"
trap cleanup EXIT

# Checks which roles receive the rules and how the hook finds its companion file.
main() {
	# The current role from the fixtures below.
	local role
	# The path used to test delivery through a relative link to an absolute link.
	local linked_hook="$TEST_ROOT/human-facing-rules.sh"
	# The size of the payload that the session-start hook delivers.
	local rule_bytes
	rule_bytes="$(wc -c < "$RULES")"
	# Both tools were tested delivering 8,800 bytes without shortening the text.
	(( rule_bytes <= 8800 )) || fail "Human-facing rules exceed 8,800 bytes"

	for role in implementer reviewer scout; do
		AGENT_TEAM_ROLE="$role" bash "$HOOK" < /dev/null > "$OUTPUT" || fail "Hook failed for role '$role'"
		assert_empty "$OUTPUT"
	done

	for role in orchestrator unknown "" Implementer; do
		AGENT_TEAM_ROLE="$role" bash "$HOOK" < /dev/null > "$OUTPUT" || fail "Hook failed for role '$role'"
		cmp -s "$RULES" "$OUTPUT" || fail "Expected the complete rules for role '$role'"
	done

	env -u AGENT_TEAM_ROLE bash "$HOOK" < /dev/null > "$OUTPUT" || fail "Hook failed with no role"
	cmp -s "$RULES" "$OUTPUT" || fail "Expected the complete rules with no role"

	ln -s "$HOOK" "$TEST_ROOT/target"
	ln -s target "$linked_hook"
	AGENT_TEAM_ROLE=orchestrator bash "$linked_hook" < /dev/null > "$OUTPUT" || fail "Hook failed through a symlink"
	cmp -s "$RULES" "$OUTPUT" || fail "Expected the complete rules through a symlink"

	printf '✓ human-facing rules tests passed\n'
}

main "$@"
