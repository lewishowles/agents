#!/usr/bin/env bash
# Covers the hook that blocks direct browser runner and registered command calls.

set -euo pipefail
unset CDPATH

# The folder containing this test and its shared helpers.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
# The repository containing the guard under test.
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
# The temporary folder used as the hook's working directory.
TEST_ROOT=$(mktemp -d)
# The folder holding the fake agent-run placed first on PATH.
STUB_BIN="$TEST_ROOT/bin"
# The log of calls to the fake agent-run, so tests can check that it was skipped.
AGENT_RUN_CALLS="$TEST_ROOT/agent-run-calls.txt"
# The PATH the test started with, which hook runs get by default after the fake agent-run folder.
ORIGINAL_PATH="$PATH"
# The guard launcher used for most fixture calls.
GUARD="$REPO_DIR/src/hooks/shared/guard-manual-commands.sh"

# shellcheck source=SCRIPTDIR/lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"

trap cleanup EXIT

mkdir -p "$STUB_BIN" "$TEST_ROOT/other project" "$TEST_ROOT/packages/my package" "$TEST_ROOT/packages/a/b"
git -C "$TEST_ROOT" init --quiet
git -C "$TEST_ROOT/other project" init --quiet
ln -s "packages/my package" "$TEST_ROOT/package-link"
: > "$AGENT_RUN_CALLS"

cat > "$STUB_BIN/agent-run" <<'EOF'
#!/usr/bin/env bash
# Returns the registry response selected by the test and records each lookup.

set -euo pipefail

printf '%s|agent-run %s\n' "$PWD" "$*" >> "$AGENT_RUN_CALLS"

case "${AGENT_RUN_MODE:-empty}" in
	manual)
		printf '%s\n' '{"ok":true,"data":{"commands":[{"name":"test","working_directory":".","capability":"none","manual":true,"timeout_seconds":30,"argv":["npm","test"]}]}}'
		;;
	project)
		if [[ "$PWD" == */"other project" ]]; then
			printf '%s\n' '{"ok":true,"data":{"commands":[{"name":"other-test","manual":false,"argv":["npm","test"]}]}}'
		else
			printf '%s\n' '{"ok":true,"data":{"commands":[]}}'
		fi
		;;
	non_manual)
		cat <<'JSON'
{"ok":true,"data":{"commands":[
	{"name":"validate","manual":false,"capability":"none","argv":["bash","scripts/validate.sh"]},
	{"name":"validate-quick","manual":false,"capability":"none","argv":["bash","scripts/validate.sh","--quick"]},
	{"name":"test","manual":false,"capability":"none","argv":["npm","test"]},
	{"name":"quoted-test","manual":false,"capability":"none","argv":["npm","run","named test"]},
	{"name":"lint","manual":false,"capability":"file-list","argv":["npm","run","lint"]},
	{"name":"python-lint","manual":false,"argv":["ruff","check","registered"]},
	{"name":"package-test","manual":false,"capability":"none","working_directory":"packages/my package","argv":["bun","test"]},
	{"name":"manual-test","manual":true,"argv":["npm","run","manual"]}
]}}
JSON
		;;
	failing)
		printf '%s\n' '{"ok":false,"error":{"code":"environment","message":"registry unavailable"}}'
		;;
	malformed)
		printf '%s\n' 'not json'
		;;
	*)
		printf '%s\n' '{"ok":true,"data":{"commands":[]}}'
		;;
esac
EOF
chmod +x "$STUB_BIN/agent-run"

# The exit status of the last hook run.
TEST_STATUS=0

# Runs the manual-command guard with one tool payload, a Bash call unless the caller
# names another tool.
#
# @param  {string}  command
#     Shell command presented to the hook.
# @param  {string}  output_file
#     File that receives the hook's standard error.
# @param  {string}  path_value
#     PATH used while the hook checks for agent-run.
# @param  {string}  tool_name
#     Tool named in the payload. Defaults to Bash.
# @param  {string}  launcher
#     Launcher path, including a symlink when testing the installed layout.
run_guard() {
	# The shell command presented to the hook.
	local command="$1"
	# The file receiving the hook's standard error.
	local output_file="$2"
	# The PATH used by the hook for this call.
	local path_value="${3:-$STUB_BIN:$ORIGINAL_PATH}"
	# The tool named in the payload.
	local tool_name="${4:-Bash}"
	# The entry point used for this fixture.
	local launcher="${5:-$GUARD}"

	set +e
	jq -n --arg command "$command" --arg cwd "$TEST_ROOT" --arg tool_name "$tool_name" \
			'{tool_name: $tool_name, cwd: $cwd, tool_input: {command: $command}}' \
		| PATH="$path_value" AGENT_RUN_CALLS="$AGENT_RUN_CALLS" AGENT_RUN_MODE="${AGENT_RUN_MODE:-empty}" \
			bash "$launcher" 2> "$output_file"
	TEST_STATUS=$?
	set -e
}

# Asserts that a command is blocked.
#
# @param  {string}  command
#     Shell command expected to be denied.
assert_blocked() {
	# The shell command expected to be denied.
	local command="$1"
	# The file holding the blocked command's error output.
	local output_file="$TEST_ROOT/blocked.txt"

	run_guard "$command" "$output_file"

	assert_equals "$TEST_STATUS" "2"
}

# Asserts that a command passes without hook output.
#
# @param  {string}  command
#     Shell command expected to be allowed.
assert_allowed() {
	# The shell command expected to be allowed.
	local command="$1"
	# The file checked for unexpected guard output.
	local output_file="$TEST_ROOT/allowed.txt"

	run_guard "$command" "$output_file"

	assert_equals "$TEST_STATUS" "0"
	assert_empty "$output_file"
}

AGENT_RUN_MODE=manual assert_blocked "npm test"
assert_contains "$TEST_ROOT/blocked.txt" "cd $TEST_ROOT && npm test"

AGENT_RUN_MODE=manual assert_blocked "FEATURE=1 npm test -- --run"
AGENT_RUN_MODE=manual assert_blocked "cd $TEST_ROOT && npm test"
AGENT_RUN_MODE=manual assert_blocked "git status --short && npm test"
AGENT_RUN_MODE=manual assert_blocked "env FEATURE=1 npm test"
AGENT_RUN_MODE=manual assert_blocked "command npm test"
AGENT_RUN_MODE=manual assert_blocked "exec npm test"
: > "$AGENT_RUN_CALLS"
AGENT_RUN_MODE=manual assert_blocked "npm test && npm other"
# Number of registry lookups for one chained command.
CALL_COUNT="$(wc -l < "$AGENT_RUN_CALLS" | tr -d '[:space:]')"
assert_equals "$CALL_COUNT" "1"
assert_contains "$AGENT_RUN_CALLS" "$TEST_ROOT|agent-run list --json"
AGENT_RUN_MODE=manual assert_allowed "npm other"

# Checks the full suggestion and confirms that the suggested command passes.
#
# @param  {string}  command
#     Direct registered command that should be blocked.
# @param  {string}  suggestion
#     The exact agent-run command the agent can use.
assert_suggestion() {
	# Direct registered command that should be blocked.
	local command="$1"
	# Expected replacement to run the check.
	local suggestion="$2"

	assert_blocked "$command"
	assert_equals "$(cat "$TEST_ROOT/blocked.txt")" "guard-manual-commands: blocked direct registered command. Use $suggestion"
	assert_allowed "$suggestion"
}

AGENT_RUN_MODE=non_manual assert_suggestion "npm test" "agent-run run test --json"
AGENT_RUN_MODE=non_manual assert_suggestion "bash scripts/validate.sh --quick" "agent-run run validate-quick --json"
AGENT_RUN_MODE=non_manual assert_blocked 'npm test && npm run lint'
assert_equals "$(cat "$TEST_ROOT/blocked.txt")" \
	'guard-manual-commands: blocked direct registered command. Use agent-run run test --json && npm run lint'
AGENT_RUN_MODE=non_manual assert_suggestion 'export CI=1 && npm test' \
	'export CI=1 && agent-run run test --json'
# shellcheck disable=SC2016
AGENT_RUN_MODE=non_manual assert_suggestion 'A=one B=$A npm test' \
	'A=one B=$A agent-run run test --json'
AGENT_RUN_MODE=non_manual assert_suggestion 'npm run generate && npm test' \
	'npm run generate && agent-run run test --json'
AGENT_RUN_MODE=non_manual assert_blocked "npm test && npm run manual"
assert_contains "$TEST_ROOT/blocked.txt" "blocked manual-only command. Run it yourself in a terminal"
AGENT_RUN_MODE=non_manual assert_suggestion 'npm run lint src/a.js "src/b file.js"' \
	'agent-run run lint --json --file src/a.js --file "src/b file.js"'
AGENT_RUN_MODE=non_manual assert_suggestion 'npm run lint --fix src/a.js' \
	'agent-run run --json -- npm run lint --fix src/a.js'
AGENT_RUN_MODE=non_manual assert_suggestion 'npm run "named test"' 'agent-run run quoted-test --json'
AGENT_RUN_MODE=non_manual assert_suggestion 'npm test --name "a quoted name"' \
	'agent-run run --json -- npm test --name "a quoted name"'
AGENT_RUN_MODE=non_manual assert_suggestion 'FEATURE="two words" npm test' \
	'FEATURE="two words" agent-run run test --json'
AGENT_RUN_MODE=non_manual assert_suggestion 'npm test 2>&1 | tail -20' \
	'agent-run run test --json 2>&1 | tail -20'
AGENT_RUN_MODE=non_manual assert_suggestion 'npm >out.txt test 2>&1' \
	'agent-run run test --json >out.txt  2>&1'
AGENT_RUN_MODE=non_manual assert_suggestion $'npm \\\n\ttest' 'agent-run run test --json'
AGENT_RUN_MODE=manual assert_blocked $'npx \\\n\tplaywright test'
AGENT_RUN_MODE=non_manual assert_allowed 'bun test'
AGENT_RUN_MODE=non_manual assert_allowed 'cd packages/a && npm test'
AGENT_RUN_MODE=manual assert_blocked 'cd packages/a && npm test'
AGENT_RUN_MODE=non_manual assert_suggestion 'cd "packages/my package" && bun test' \
	'cd "packages/my package" && agent-run run package-test --json'
AGENT_RUN_MODE=non_manual assert_suggestion 'cd "packages/my package" && bun test --bail' \
	"cd \"packages/my package\" && agent-run run --json --cwd 'packages/my package' -- bun test --bail"
AGENT_RUN_MODE=non_manual assert_suggestion 'cd package-link && bun test' \
	'cd package-link && agent-run run package-test --json'
AGENT_RUN_MODE=non_manual assert_suggestion 'cd package-link; bun test' \
	'cd package-link; agent-run run package-test --json'
CDPATH="$TEST_ROOT" AGENT_RUN_MODE=non_manual assert_allowed 'cd packages/a && npm test'
CDPATH="$TEST_ROOT" AGENT_RUN_MODE=non_manual assert_allowed 'cd package-link && bun test'
CDPATH="$TEST_ROOT" AGENT_RUN_MODE=non_manual assert_suggestion 'cd ./package-link && bun test' \
	'cd ./package-link && agent-run run package-test --json'
GIT_CEILING_DIRECTORIES="$TEST_ROOT" AGENT_RUN_MODE=non_manual assert_allowed 'cd "packages/my package" && bun test'

# A later directory change makes a registered replacement ambiguous.
AGENT_RUN_MODE=non_manual assert_allowed 'git status && cd "other project" && npm test'
AGENT_RUN_MODE=non_manual assert_allowed 'cd packages/a && cd b && npm test'
AGENT_RUN_MODE=non_manual assert_allowed 'cd . && cd packages/a && npm test'
AGENT_RUN_MODE=non_manual assert_allowed 'pushd "other project" && npm test'
AGENT_RUN_MODE=non_manual assert_allowed 'popd && npm test'
AGENT_RUN_MODE=manual assert_blocked 'git status && cd "other project" && npm test'

# Registered commands in heredoc text do not get a replacement suggestion.
AGENT_RUN_MODE=non_manual assert_allowed $'cat <<EOF\nnpm test\nEOF'
AGENT_RUN_MODE=non_manual assert_allowed $'cat <<\'EOF\'\nbash scripts/validate.sh\nEOF'
AGENT_RUN_MODE=non_manual assert_allowed $'cat <<"EOF"\nnpm test\nEOF'
AGENT_RUN_MODE=non_manual assert_allowed $'cat <<-EOF\n\tnpm test\n\tEOF'
AGENT_RUN_MODE=non_manual assert_suggestion $'cat <<\'EOF\'\nnpm test\nEOF\nbash scripts/validate.sh' \
	$'cat <<\'EOF\'\nnpm test\nEOF\nagent-run run validate --json'
AGENT_RUN_MODE=non_manual assert_suggestion $'cat <<A <<B\nnpm test\nA\nnpm test\nB\nbash scripts/validate.sh' \
	$'cat <<A <<B\nnpm test\nA\nnpm test\nB\nagent-run run validate --json'
AGENT_RUN_MODE=non_manual assert_suggestion $'cat <<\'EOF\'\ncd elsewhere\nIt\'s plain text.\nEOF\nnpm test' \
	$'cat <<\'EOF\'\ncd elsewhere\nIt\'s plain text.\nEOF\nagent-run run test --json'
AGENT_RUN_MODE=non_manual assert_suggestion $'cat <<<EOF\nnpm test' $'cat <<<EOF\nagent-run run test --json'

# The guard checks heredoc text regardless of how the receiving program is invoked.
# The shell named on the header line, either directly or after a pipe.
for shell in bash sh zsh; do
	AGENT_RUN_MODE=empty assert_blocked "$shell <<'EOF'"$'\nnpx playwright test\nEOF'
	AGENT_RUN_MODE=manual assert_blocked "$shell <<'EOF'"$'\nnpm test\nEOF'
	AGENT_RUN_MODE=empty assert_blocked "cat <<'EOF' | $shell"$'\nnpx playwright test\nEOF'
	AGENT_RUN_MODE=manual assert_blocked "cat <<'EOF' | $shell"$'\nnpm test\nEOF'
done
AGENT_RUN_MODE=empty assert_blocked $'cat <<\'EOF\' |\nnpx playwright test\nEOF\nbash'
AGENT_RUN_MODE=manual assert_blocked $'cat <<\'EOF\' |\nnpm test\nEOF\nbash'
AGENT_RUN_MODE=empty assert_blocked $'timeout 600 bash <<\'EOF\'\nnpx playwright test\nEOF'
AGENT_RUN_MODE=manual assert_blocked $'timeout 600 bash <<\'EOF\'\nnpm test\nEOF'
AGENT_RUN_MODE=empty assert_blocked $'ksh <<\'EOF\'\nnpx playwright test\nEOF'
AGENT_RUN_MODE=manual assert_blocked $'ksh <<\'EOF\'\nnpm test\nEOF'
AGENT_RUN_MODE=empty assert_blocked $'cat <<\'EOF\'\nnpx playwright test\nEOF'
AGENT_RUN_MODE=manual assert_blocked $'cat <<\'EOF\'\nnpm test\nEOF'
AGENT_RUN_MODE=manual assert_allowed $'cat <<\'EOF\'\nA short note about testing.\nEOF'
AGENT_RUN_MODE=empty assert_blocked $'bash <<\'EOF\'\necho "a\nb"; npx playwright test; echo "c\nd"\nEOF'
# shellcheck disable=SC2016
AGENT_RUN_MODE=non_manual assert_suggestion 'echo $((1 << 2)); npm test' 'echo $((1 << 2)); agent-run run test --json'

# Parentheses isolate inner commands and keep incomplete outer arguments out of suggestions.
# shellcheck disable=SC2016
AGENT_RUN_MODE=non_manual assert_suggestion 'out=$(bash scripts/validate.sh)' 'out=$(agent-run run validate --json)'
AGENT_RUN_MODE=non_manual assert_suggestion 'cat <(npm test)' 'cat <(agent-run run test --json)'
# shellcheck disable=SC2016
AGENT_RUN_MODE=non_manual assert_allowed 'bash scripts/validate.sh $(git ls-files)'
AGENT_RUN_MODE=non_manual assert_allowed 'npm test <(git ls-files)'
# shellcheck disable=SC2016
AGENT_RUN_MODE=non_manual assert_allowed 'echo $(git status) npm test'
# shellcheck disable=SC2016
AGENT_RUN_MODE=manual assert_blocked 'npm test $(git ls-files)'
AGENT_RUN_MODE=manual assert_blocked 'npm test <(git ls-files)'
# shellcheck disable=SC2016
AGENT_RUN_MODE=empty assert_blocked 'npx playwright test $(git ls-files)'
AGENT_RUN_MODE=empty assert_blocked 'npx playwright test <(git ls-files)'

# An assignment or executable path can start with a substitution.
# shellcheck disable=SC2016
AGENT_RUN_MODE=empty assert_blocked 'FOO=$(pwd) npx playwright test'
# shellcheck disable=SC2016
AGENT_RUN_MODE=empty assert_blocked '$(pwd)/node_modules/.bin/playwright test'
# shellcheck disable=SC2016
AGENT_RUN_MODE=non_manual assert_blocked 'FOO=$(pwd) npm run manual'
# shellcheck disable=SC2016
AGENT_RUN_MODE=non_manual assert_blocked 'env FOO=$(pwd) npm run manual'

AGENT_RUN_MODE=non_manual assert_allowed 'printf input | (npm test)'
AGENT_RUN_MODE=manual assert_blocked 'printf input | (npm test)'
: > "$AGENT_RUN_CALLS"
AGENT_RUN_MODE=project assert_allowed '(cd "other project") && npm test'
assert_equals "$(cat "$AGENT_RUN_CALLS")" "$TEST_ROOT|agent-run list --json"
AGENT_RUN_MODE=non_manual assert_allowed '(cd "packages/my package" && bun test)'

# Heredocs after a substitution still go to the outer command.
AGENT_RUN_MODE=non_manual assert_allowed $'cat $(ls) <<\'EOF\'\nbash scripts/validate.sh\nEOF'
AGENT_RUN_MODE=manual assert_blocked $'cat $(ls) <<\'EOF\'\nnpm test\nEOF'
AGENT_RUN_MODE=empty assert_blocked $'cat > $(mktemp) <<\'EOF\'\nnpx playwright test\nEOF'
AGENT_RUN_MODE=manual assert_blocked $'bash $(flags) <<\'EOF\'\nnpm test\nEOF'
AGENT_RUN_MODE=empty assert_blocked $'bash $(flags) <<\'EOF\'\nnpx playwright test\nEOF'

# A replacement would lose the command's standard input.
for command in 'npm test <input.txt' $'npm test <<EOF\ninput\nEOF' 'cat input.txt | npm test'; do
	AGENT_RUN_MODE=non_manual assert_allowed "$command"
	AGENT_RUN_MODE=manual assert_blocked "$command"
done

: > "$AGENT_RUN_CALLS"
AGENT_RUN_MODE=project assert_suggestion 'cd "other project" && npm test' \
	'cd "other project" && agent-run run other-test --json'
assert_equals "$(cat "$AGENT_RUN_CALLS")" "$TEST_ROOT/other project|agent-run list --json"

: > "$AGENT_RUN_CALLS"
# shellcheck disable=SC2016
AGENT_RUN_MODE=non_manual assert_allowed 'cd "$PROJECT" && npm test'
assert_equals "$(cat "$AGENT_RUN_CALLS")" "$TEST_ROOT|agent-run list --json"
# shellcheck disable=SC2016
AGENT_RUN_MODE=manual assert_blocked 'cd "$PROJECT" && npm test'
assert_contains "$TEST_ROOT/blocked.txt" "blocked manual-only command"
AGENT_RUN_MODE=empty assert_allowed "npm test"

# The guard lists registered commands and preserves the spelling of the one-off run.
AGENT_RUN_MODE=project assert_blocked 'cd "other project" && bunx eslint "my file.js" | tail -20'
assert_equals "$(cat "$TEST_ROOT/blocked.txt")" \
	'guard-manual-commands: blocked direct check tool. Registered commands: other-test. For a one-off run, use cd "other project" && agent-run run --json -- bunx eslint "my file.js" | tail -20'
AGENT_RUN_MODE=project assert_allowed 'cd "other project" && agent-run run --json -- bunx eslint "my file.js" | tail -20'
AGENT_RUN_MODE=non_manual assert_suggestion 'ruff check registered' 'agent-run run python-lint --json'
AGENT_RUN_MODE=non_manual assert_blocked 'ruff check .'
assert_contains "$TEST_ROOT/blocked.txt" 'Registered commands: validate, validate-quick, test, quoted-test, lint, python-lint, package-test.'
AGENT_RUN_MODE=manual assert_blocked 'ruff check .'
assert_contains "$TEST_ROOT/blocked.txt" 'No registered commands are available to agents. For a one-off run, use agent-run run --json -- ruff check .'
AGENT_RUN_MODE=non_manual assert_blocked 'ruff check . && npm run manual'
assert_contains "$TEST_ROOT/blocked.txt" 'blocked manual-only command'

for command in \
	'./node_modules/.bin/vitest run' \
	'npx -p jest jest --runInBand' \
	'pnpm exec eslint src' \
	'pnpm dlx prettier --check .' \
	'pnpm oxlint src' \
	'yarn oxfmt --check .' \
	'yarn exec tsc --noEmit' \
	'yarn run mypy src' \
	'uv run --with pytest pytest -q' \
	'uvx --from ruff ruff check .' \
	'python -m pytest' \
	'uv run python -m pytest' \
	'python3 -m mypy src' \
	'python3.12 -m ruff check .' \
	'npm exec --package eslint -- eslint src' \
	'bun x vitest run' \
	'bun run eslint src' \
	'yarn dlx prettier --check .' \
	'pnpm --filter web exec vitest run' \
	'pnpm -C app eslint src' \
	'uvx --python 3.12 ruff check .'; do
	AGENT_RUN_MODE=non_manual assert_blocked "$command"
	assert_contains "$TEST_ROOT/blocked.txt" 'blocked direct check tool'
	assert_contains "$TEST_ROOT/blocked.txt" "agent-run run --json -- $command"
done

AGENT_RUN_MODE=empty assert_allowed 'npx vitest run'
# shellcheck disable=SC2016
AGENT_RUN_MODE=non_manual assert_allowed 'cd "$PROJECT" && ruff check .'
AGENT_RUN_MODE=non_manual assert_allowed 'ruff --version'
AGENT_RUN_MODE=non_manual assert_allowed 'npx prettier --help'
AGENT_RUN_MODE=non_manual assert_allowed 'echo eslint'
AGENT_RUN_MODE=non_manual assert_allowed 'python -m http.server'
AGENT_RUN_MODE=non_manual assert_allowed 'python script.py'
AGENT_RUN_MODE=non_manual assert_allowed 'uv run --with pytest python script.py'
AGENT_RUN_MODE=non_manual assert_allowed 'yarn add jest'
for command in \
	'bun x cowsay hello' \
	'bun run build' \
	'yarn dlx create-vite app' \
	'pnpm --filter web exec cowsay hello' \
	'pnpm -C app build' \
	'uvx --python 3.12 cowsay hello'; do
	AGENT_RUN_MODE=non_manual assert_allowed "$command"
done

: > "$AGENT_RUN_CALLS"
for command in "git status --short" "rg -n pattern src" "ls -la"; do
	AGENT_RUN_MODE=manual assert_allowed "$command"
done
assert_empty "$AGENT_RUN_CALLS"

AGENT_RUN_MODE=empty assert_allowed "echo ready 2>&1"
assert_empty "$AGENT_RUN_CALLS"

# A separator inside a quoted cd folder name is part of that name, so nothing here runs Playwright.
AGENT_RUN_MODE=empty assert_allowed 'cd "a ; npx" playwright test'

# A separator that is quoted, escaped or part of a redirection does not start a new
# command, so the runner name here is only an argument to echo.
: > "$AGENT_RUN_CALLS"
for command in \
	"echo 'ready; cypress run'" \
	'echo "ready && cypress run"' \
	"echo ready\\;cypress run" \
	"echo ready\\|cypress run" \
	"echo ready\\&cypress run" \
	"echo ready 2>&1 cypress run" \
	"echo ready &> cypress run"; do
	AGENT_RUN_MODE=empty assert_allowed "$command"
done
assert_empty "$AGENT_RUN_CALLS"

# These wrapper forms do not launch a browser runner directly: npm run starts a
# project script, and the others are not ways those wrappers run a package. The hook
# lets them through.
for command in \
	"npm run playwright" \
	"npm playwright" \
	"uv playwright" \
	"pnpm foo playwright"; do
	AGENT_RUN_MODE=empty assert_allowed "$command"
done

# Calls from other tools, and an empty command, pass straight through without a
# registry lookup.
: > "$AGENT_RUN_CALLS"
AGENT_RUN_MODE=empty run_guard "npx cypress run" "$TEST_ROOT/non-bash.txt" "$STUB_BIN:$ORIGINAL_PATH" "Write"
assert_equals "$TEST_STATUS" "0"
assert_empty "$TEST_ROOT/non-bash.txt"
AGENT_RUN_MODE=empty assert_allowed ""
assert_empty "$AGENT_RUN_CALLS"

: > "$AGENT_RUN_CALLS"
for command in \
	"playwright test" \
	"cypress run" \
	"npx playwright test" \
	"npx cypress run" \
	"pnpm exec playwright test" \
	"pnpm exec cypress run" \
	"pnpm dlx playwright test" \
	"pnpm dlx cypress run" \
	"yarn playwright test" \
	"yarn cypress run" \
	"bunx playwright test" \
	"bunx cypress run" \
	"uv run playwright test" \
	"uv run cypress run" \
	"npm exec playwright test" \
	"npm exec cypress run"; do
	AGENT_RUN_MODE=empty assert_blocked "$command"
done
AGENT_RUN_MODE=empty assert_blocked "git status --short && npx playwright test"
AGENT_RUN_MODE=empty assert_blocked "git status --short || npx playwright test"
AGENT_RUN_MODE=empty assert_blocked "echo ready | cypress run"
AGENT_RUN_MODE=empty assert_blocked "echo ready & cypress run"
AGENT_RUN_MODE=empty assert_blocked "cd $TEST_ROOT && npx cypress run"
AGENT_RUN_MODE=empty assert_blocked "env FEATURE=1 npx cypress run"
AGENT_RUN_MODE=empty assert_blocked "env -i npx cypress run"
AGENT_RUN_MODE=empty assert_blocked "command npx cypress run"
AGENT_RUN_MODE=empty assert_blocked "exec npx cypress run"
AGENT_RUN_MODE=empty assert_blocked "FEATURE=1 npx cypress run"
AGENT_RUN_MODE=empty assert_blocked "{ npx cypress run; }"
AGENT_RUN_MODE=empty assert_blocked "({ npx playwright test; })"
AGENT_RUN_MODE=empty assert_blocked "(( npx playwright test ))"
AGENT_RUN_MODE=empty assert_blocked $'git status --short\nnpx playwright test'
AGENT_RUN_MODE=empty assert_blocked "echo ready;cypress run"
AGENT_RUN_MODE=empty assert_blocked "./node_modules/.bin/playwright test"
AGENT_RUN_MODE=empty assert_blocked "(npx cypress run)"
AGENT_RUN_MODE=empty assert_blocked "pnpm playwright test"
AGENT_RUN_MODE=empty assert_blocked "pnpm cypress run"
AGENT_RUN_MODE=empty assert_blocked "yarn exec playwright test"
AGENT_RUN_MODE=empty assert_blocked "npx -p @playwright/test playwright test"
AGENT_RUN_MODE=empty assert_blocked "npx --package @cypress/cypress cypress run"
AGENT_RUN_MODE=empty assert_blocked "bunx --bun playwright test"
AGENT_RUN_MODE=empty assert_blocked "uv run --with some-package playwright test"
AGENT_RUN_MODE=empty assert_blocked 'npx playwright test&>out.txt'
AGENT_RUN_MODE=empty assert_blocked 'npx playwright test "unfinished'
# shellcheck disable=SC1003
AGENT_RUN_MODE=empty assert_blocked 'npx playwright test \'
assert_empty "$AGENT_RUN_CALLS"

AGENT_RUN_MODE=manual assert_blocked 'npm test "unfinished'
# shellcheck disable=SC1003
AGENT_RUN_MODE=manual assert_blocked 'npm test \'
AGENT_RUN_MODE=non_manual assert_allowed 'npm test "unfinished'
# shellcheck disable=SC1003
AGENT_RUN_MODE=non_manual assert_allowed 'npm test \'

: > "$AGENT_RUN_CALLS"
AGENT_RUN_MODE=empty assert_blocked "playwright test"
assert_empty "$AGENT_RUN_CALLS"

# The PATH with only jq and system tools, so the hook cannot find agent-run.
NO_AGENT_RUN_PATH="$(dirname "$(command -v jq)"):/usr/bin:/bin"
AGENT_RUN_MODE=empty run_guard "cypress run" "$TEST_ROOT/absent.txt" "$NO_AGENT_RUN_PATH"
assert_equals "$TEST_STATUS" "2"
assert_contains "$TEST_ROOT/absent.txt" "cd $TEST_ROOT && cypress run"
AGENT_RUN_MODE=non_manual run_guard "npm test" "$TEST_ROOT/absent.txt" "$NO_AGENT_RUN_PATH"
assert_equals "$TEST_STATUS" "0"
assert_empty "$TEST_ROOT/absent.txt"

: > "$AGENT_RUN_CALLS"
AGENT_RUN_MODE=failing assert_allowed "npm test"
assert_contains "$AGENT_RUN_CALLS" "agent-run list --json"
: > "$AGENT_RUN_CALLS"
AGENT_RUN_MODE=malformed assert_allowed "npm test"
assert_contains "$AGENT_RUN_CALLS" "agent-run list --json"
: > "$AGENT_RUN_CALLS"
AGENT_RUN_MODE=failing assert_blocked "cypress run"
assert_empty "$AGENT_RUN_CALLS"

# The installed launcher's Python file lives beside the symlink target.
ln -s "$GUARD" "$TEST_ROOT/guard-link.sh"
AGENT_RUN_MODE=empty run_guard "cypress run" "$TEST_ROOT/symlink.txt" "" Bash "$TEST_ROOT/guard-link.sh"
assert_equals "$TEST_STATUS" "2"
assert_contains "$TEST_ROOT/symlink.txt" "blocked raw cypress command"

mkdir "$TEST_ROOT/launcher-only"
cp "$GUARD" "$TEST_ROOT/launcher-only/guard-manual-commands.sh"
ln -s "launcher-only/guard-manual-commands.sh" "$TEST_ROOT/missing-script-link.sh"
AGENT_RUN_MODE=empty run_guard "cypress run" "$TEST_ROOT/missing-script.txt" "" Bash "$TEST_ROOT/missing-script-link.sh"
assert_equals "$TEST_STATUS" "0"
assert_empty "$TEST_ROOT/missing-script.txt"

# Compare what the fixture receives from the original line and the hook's suggestion.
#
# @param  {string}  command
#     The trusted test command to run from the scratch Git repository.
assert_same_invocation() {
	# The original fixture command.
	local command="$1"
	# The guard's refusal and suggested replacement.
	local output_file="$TEST_ROOT/real-guard.txt"
	# The prefix before the replacement shell text.
	local refusal='guard-manual-commands: blocked direct registered command. Use '
	# The replacement to execute.
	local suggestion

	run_guard "$command" "$output_file" "$PATH"
	assert_equals "$TEST_STATUS" "2"
	suggestion="$(cat "$output_file")"
	[[ "$suggestion" == "$refusal"* ]] || fail "Missing replacement for $command"

	bash -c "$command"
	mv "$GUARD_TEST_RECORD" "$GUARD_TEST_RECORD.original"
	if ! bash -c "${suggestion#"$refusal"}" > "$output_file"; then
		cat "$output_file" >&2
		fail "Could not run the replacement for $command"
	fi
	cmp "$GUARD_TEST_RECORD.original" "$GUARD_TEST_RECORD" || fail "Replacement changed the invocation of $command"
}

# Run the replacements through the installed runner with a scratch database and logs.
if command -v agent-run > /dev/null; then
	(
		cd "$TEST_ROOT"
		# Keep all agent-run state with the test fixtures.
		export AGENT_RUN_DATABASE="$TEST_ROOT/agent-run.sqlite3"
		# Register commands under an ID stored in the scratch repository's Git config.
		agent-run init > /dev/null
		# Both the original and replacement commands write to this file.
		export GUARD_TEST_RECORD="$TEST_ROOT/invocation"
		unset GUARD_TEST_FEATURE
		cat > fixture.sh <<'EOF'
#!/usr/bin/env bash
# Record the working directory, environment and arguments without losing word boundaries.
printf '%s\0' "$(pwd -P)" "${GUARD_TEST_FEATURE-}" "$@" > "$GUARD_TEST_RECORD"
EOF
		touch "first file.txt" second.txt
		agent-run add fixture-exact --timeout 5 -- bash fixture.sh exact > /dev/null
		agent-run add fixture-files --timeout 5 --capability file-list -- bash fixture.sh files > /dev/null
		agent-run add fixture-subdir --timeout 5 --cwd packages/a -- bash ../../fixture.sh subdir > /dev/null

		assert_same_invocation 'bash fixture.sh exact'
		assert_same_invocation 'bash fixture.sh files "first file.txt" second.txt'
		assert_same_invocation 'bash fixture.sh exact --label "two words" ""'
		assert_same_invocation 'cd packages/a && bash ../../fixture.sh subdir --extra'
		assert_same_invocation 'GUARD_TEST_FEATURE="two words" bash fixture.sh exact'
	)
else
	printf 'Skipping replacement execution tests: agent-run is not installed.\n'
fi

printf '✓ manual-command guard tests passed\n'
