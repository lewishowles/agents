#!/usr/bin/env bash

set -euo pipefail

# The directory containing this setup test script.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
# The repository root used by the setup command and its fixtures.
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
# The temporary root for isolated setup runs.
TEST_ROOT=$(mktemp -d)
# System commands available to setup tests without the caller's agent commands.
SETUP_TEST_SYSTEM_PATH="/usr/bin:/bin:/usr/sbin:/sbin"
# The real checkout. Skill cases point REPO_DIR at their own copy, which links back here.
SOURCE_REPO_DIR="$REPO_DIR"
# Temporary canonical skill group, set by each case that creates a skill.
ADDED_SKILL_GROUP=""
# Temporary canonical skill name.
ADDED_SKILL_NAME="setup-test-skill-$(basename "$TEST_ROOT")"
# Temporary canonical skill directory, set by each case that creates a skill.
ADDED_SKILL_DIR=""

# shellcheck source=SCRIPTDIR/lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"

# Stops any cases still running, then removes the temporary test folder.
cleanup_setup_test() {
	# A case process still running because the suite is exiting early.
	local child_pid

	# Each case runs in its own process group, so stopping the group also
	# stops the setup run it started, which could otherwise recreate files in
	# the test folder after cleanup removes it.
	for child_pid in $(jobs -pr); do
		kill -TERM -- "-$child_pid" 2>/dev/null || true
	done
	wait 2>/dev/null || true
	cleanup
}

trap cleanup_setup_test EXIT
# Turns Ctrl-C and termination into a normal exit, so the EXIT trap stops any
# cases still running.
trap 'exit 130' INT
trap 'exit 143' TERM

# Points the current case at its own repository copy, so the skill fixtures it
# creates never appear in the real skills folder. Sets REPO_DIR,
# ADDED_SKILL_GROUP and ADDED_SKILL_DIR for the rest of the case.
#
# @param  {string}  case_name
#     Name used for the case's temporary repository directory.
create_test_repo_copy() {
	# The case name that keeps this copy separate from other cases.
	local case_name="$1"
	# The temporary repository used by this case.
	local copy_dir="$TEST_ROOT/repo-$case_name"
	# A checkout entry or canonical skill collection to link into the copy.
	local entry

	mkdir -p "$copy_dir/skills"
	for entry in "$SOURCE_REPO_DIR"/*; do
		if [ "${entry##*/}" != skills ]; then
			ln -s "$entry" "$copy_dir/${entry##*/}"
		fi
	done
	for entry in "$SOURCE_REPO_DIR"/skills/*; do
		ln -s "$entry" "$copy_dir/skills/${entry##*/}"
	done

	REPO_DIR="$copy_dir"
	ADDED_SKILL_GROUP="$REPO_DIR/skills/setup-test-$(basename "$TEST_ROOT")-stack"
	ADDED_SKILL_DIR="$ADDED_SKILL_GROUP/$ADDED_SKILL_NAME"
}

# Creates command stubs so setup can run against an isolated home.
# without installing dependencies, synchronising output, or changing Git.
#
# @param  {string}  bin_dir
#     Directory that receives the test commands.
create_command_stubs() {
	# The directory that receives the stub commands.
	local bin_dir="$1"

	mkdir -p "$bin_dir"

cat > "$bin_dir/bash" <<'EOF'
#!/bin/sh
case "$1" in
	"$SETUP_SYNC"|"$SETUP_VALIDATE")
		printf '%s\n' "$1" >> "$SETUP_CALL_LOG"
		exit 0
		;;
esac
exec /bin/bash "$@"
EOF

	cat > "$bin_dir/cli-style" <<'EOF'
#!/bin/sh
if [ "$1" = "adapter-path" ]; then
	printf '%s\n' "$SETUP_TEST_ADAPTER"
	fi
EOF

	cat > "$bin_dir/cp" <<'EOF'
#!/bin/sh
if [ "$1" = "-R" ]; then
	mkdir -p "$3"
	exit 0
fi
exec /bin/cp "$@"
EOF

	cat > "$bin_dir/mv" <<'EOF'
#!/bin/sh
if [ "${SETUP_TEST_FAIL_BACKUP_MOVE:-0}" = "1" ]; then
	printf 'backup move failed\n' >&2
	exit 1
fi
exec /bin/mv "$@"
EOF

	cat > "$bin_dir/git" <<'EOF'
#!/bin/sh
if [ "$3" = config ] && [ "$4" = --get ]; then
	if [ -f "$HOME/git-hooks-path" ]; then
		cat "$HOME/git-hooks-path"
	fi
	exit 0
fi
if [ "$3" = config ] && [ "$4" = core.hooksPath ]; then
	printf '%s\n' "$5" > "$HOME/git-hooks-path"
fi
exit 0
EOF

	cat > "$bin_dir/friction" <<'EOF'
#!/bin/sh
exit 0
EOF

	cat > "$bin_dir/team-send" <<'EOF'
#!/bin/sh
exit 0
EOF

	cat > "$bin_dir/doc-paths" <<'EOF'
#!/bin/sh
exit 0
EOF

	cat > "$bin_dir/uv" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$SETUP_UV_LOG"
if [ "$1" != "tool" ] || [ "$2" != "install" ] || [ "$3" != "--from" ] || [ "$5" != "doc-paths" ]; then
	exit 1
fi

cat > "$(dirname "$0")/doc-paths" <<'COMMAND'
#!/bin/sh
exit 0
COMMAND
chmod +x "$(dirname "$0")/doc-paths"
EOF

	cat > "$bin_dir/hcom" <<'EOF'
#!/bin/sh
if [ "$1" != "config" ] || [ "$2" != "codex_args" ]; then
	exit 1
fi

if [ "$#" -eq 2 ]; then
	if [ -f "$HOME/hcom-fail-read" ]; then
		exit 1
	fi

	if [ -f "$HOME/hcom-codex-args" ]; then
		cat "$HOME/hcom-codex-args"
	fi
	exit 0
fi

if [ -f "$HOME/hcom-fail-write" ]; then
	exit 1
fi

printf '%s\n' "$3" > "$HOME/hcom-codex-args"
printf 'write\n' >> "$HOME/hcom-writes"
EOF

	cat > "$bin_dir/cli-style-adapter.sh" <<'EOF'
#!/bin/bash
# Stands in for the cli-style renderer and prints its input unchanged, trailing
# newlines included. Setup calls it once per output line, so it uses the read
# builtin rather than starting a cat process each time.
cli_style_render() {
	# The whole input, read up to end of file.
	local text

	# read reports failure when it reaches end of file, which is expected here.
	IFS= read -r -d '' text || :
	printf '%s' "$text"
}
EOF

	chmod +x "$bin_dir/bash" "$bin_dir/cli-style" "$bin_dir/cp" "$bin_dir/mv" "$bin_dir/git" "$bin_dir/friction" "$bin_dir/team-send" "$bin_dir/doc-paths" "$bin_dir/uv" "$bin_dir/hcom" "$bin_dir/cli-style-adapter.sh"
}

# Makes an isolated command path with the named agent commands available.
#
# @param  {string}  bin_dir
#     Directory that receives links to the test commands.
# @param  {string}  ...
#     Agent command names to add to the test path.
create_agent_command_stubs() {
	# The command path for this detection case.
	local bin_dir="$1"
	# A shared test command linked into the isolated path.
	local entry
	# An agent command that setup should find.
	local agent_command

	shift
	mkdir -p "$bin_dir"
	for entry in "$TEST_ROOT/bin/"*; do
		ln -s "$entry" "$bin_dir/${entry##*/}"
	done
	for agent_command in "$@"; do
		ln -s /usr/bin/true "$bin_dir/$agent_command"
	done
}

# Adds an fzf stand-in that checks multi-select and the saved initial ticks.
#
# @param  {string}  bin_dir
#     Directory that receives the picker command.
create_fzf_stub() {
	# The scratch command directory used by setup.
	local bin_dir="$1"

	cat > "$bin_dir/fzf" <<'EOF'
#!/bin/bash
# Checks the picker options and returns the test's selected skill names.
multi=false
query=""
while [ "$#" -gt 0 ]; do
	case "$1" in
		--multi) multi=true ;;
		--query) query="$2"; shift ;;
	esac
	shift
done
if [ "$multi" != true ]; then
	printf '%s\n' 'fzf was not opened with --multi' >&2
	exit 1
fi
if [[ "$query" != *"$SETUP_TEST_FZF_EXPECT_TICKED"* ]] || [[ "$query" == *"$SETUP_TEST_FZF_EXPECT_UNTICKED"* ]]; then
	printf 'Wrong initial ticks: %s\n' "$query" >&2
	exit 1
fi
input=$(cat)
if ! printf '%s\n' "$input" | grep -Fxq writing || ! printf '%s\n' "$input" | grep -Fxq mac-app; then
	printf '%s\n' 'fzf did not receive every skill name' >&2
	exit 1
fi
if [ "${SETUP_TEST_FZF_CANCEL:-}" = true ]; then
	exit 130
fi
cat "$SETUP_TEST_FZF_SELECTED"
EOF
	chmod +x "$bin_dir/fzf"
}

# Makes a command path with a package manager but no cli-style command. The
# package manager stand-in records its arguments and then links the cli-style
# stub, as a real global install would, unless SETUP_TEST_SKIP_CLI_STYLE_LINK is
# true, which stands in for an install whose global bin folder is not on PATH.
#
# @param  {string}  bin_dir
#     Directory that receives the test commands.
# @param  {string}  manager
#     The package manager to stand in for.
create_cli_style_install_stubs() {
	# The directory that receives the test commands.
	local bin_dir="$1"
	# The package manager to stand in for.
	local manager="$2"

	link_test_commands_without_cli_style "$bin_dir"

	cat > "$bin_dir/$manager" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" > "$HOME/cli-style-install-call"
if [ "${SETUP_TEST_SKIP_CLI_STYLE_LINK:-}" != true ]; then
	ln -s "$SETUP_TEST_CLI_STYLE_STUB" "$(dirname "$0")/cli-style"
fi
EOF
	chmod +x "$bin_dir/$manager"
}

# Makes a command path holding every test command except cli-style, so setup
# has to find or install cli-style itself.
#
# @param  {string}  bin_dir
#     Directory that receives the test commands.
link_test_commands_without_cli_style() {
	# The directory that receives the test commands.
	local bin_dir="$1"
	# Each command from the main test path.
	local entry

	mkdir -p "$bin_dir"
	for entry in "$TEST_ROOT/bin/"*; do
		if [ "${entry##*/}" != cli-style ]; then
			ln -s "$entry" "$bin_dir/${entry##*/}"
		fi
	done
}

# Creates a Codex config that setup must back up before replacing it.
#
# @param  {string}  home_dir
#     Isolated home directory for the setup run.
create_existing_config() {
	# The isolated home where the existing Codex config is created.
	local home_dir="$1"

	mkdir -p "$home_dir/.codex"
	printf 'custom_setting = "keep"\n' > "$home_dir/.codex/config.toml"
}

# Creates the agent-tools package folders that setup installs missing commands
# from, inside an isolated home.
#
# @param  {string}  home_dir
#     Isolated home directory for one setup run.
create_agent_tools_checkout() {
	# The isolated home where the package checkout is created.
	local home_dir="$1"

	mkdir -p "$home_dir/Dev/Repositories/Packages/agent-tools/packages/"{friction,team-send,doc-paths}
}

# Runs the global setup in a temporary home with test-only command stubs.
#
# @param  {string}  home_dir
#     Isolated home directory for the setup run.
# @param  {string}  ...
#     Additional setup arguments.
run_setup() {
	# The isolated home passed to the Codex setup run.
	local home_dir="$1"
	shift
	run_setup_target "$home_dir" "--codex" "$@"
}

# Runs setup in an isolated home, with a selected target or without an explicit
# target, and returns its exit status.
#
# @param  {string}  home_dir
#     Isolated home directory for the setup run.
# @param  {string}  target
#     Setup target option, or an empty string to exercise automatic targeting.
# @param  {string}  ...
#     Additional setup arguments.
run_setup_target() {
	# Isolated home directory for the setup run.
	local home_dir="$1"
	# Setup target option, or empty for automatic targeting.
	local target="$2"
	# Directory containing test-only command stubs.
	local bin_dir="$TEST_ROOT/bin"
	# Whether backup moves should fail.
	local fail_backup_move="${SETUP_TEST_FAIL_BACKUP_MOVE:-0}"
	# Command path used by the setup process. It leaves out the caller's PATH so
	# a real claude or codex command cannot change which agents setup finds.
	local setup_path="${SETUP_TEST_PATH:-$bin_dir:$SETUP_TEST_SYSTEM_PATH}"
	shift 2
	mkdir -p "$home_dir"

	(
		# The isolated home used by the setup process.
		export HOME="$home_dir"
		# The command path that makes the setup process use test stubs. It changes
		# only inside this subshell, so the stubs never reach later tests.
		# shellcheck disable=SC2030
		export PATH="$setup_path"
		# The cli-style stub that points setup at the test adapter. A test can set
		# SETUP_TEST_CLI_STYLE_BIN to a missing path to run setup without it, or
		# to an empty value so setup looks for cli-style on PATH.
		export CLI_STYLE_BIN="${SETUP_TEST_CLI_STYLE_BIN-$bin_dir/cli-style}"
		# The repository sync script path that the bash stub logs instead of running.
		export SETUP_SYNC="$REPO_DIR/scripts/sync.sh"
		# The repository validation script path that the bash stub logs instead of running.
		export SETUP_VALIDATE="$REPO_DIR/scripts/validate.sh"
		# The file where the bash stub records skipped sync and validation runs.
		export SETUP_CALL_LOG="$home_dir/setup-calls.log"
		# The file recording calls to the uv stub.
		export SETUP_UV_LOG="$home_dir/uv-calls.log"
		# The adapter that prints setup output unchanged instead of styling it.
		export SETUP_TEST_ADAPTER="$bin_dir/cli-style-adapter.sh"
		# Whether the backup move stub must fail.
		export SETUP_TEST_FAIL_BACKUP_MOVE="$fail_backup_move"

		# An empty target expands to nothing so setup picks the target itself.
		bash "$REPO_DIR/scripts/setup.sh" ${target:+"$target"} "$@"
	)
}

# Prints one line per path in a test directory, with a checksum for each file
# and the target of each link, so two runs can be compared.
#
# @param  {string}  directory
#     The directory to inspect.
snapshot_test_directory() {
	# The directory whose paths and contents are listed.
	local directory="$1"
	# The current path within the directory.
	local file_path

	while IFS= read -r file_path; do
		if [ -L "$file_path" ]; then
			printf 'link %s %s\n' "$file_path" "$(readlink "$file_path")"
		elif [ -f "$file_path" ]; then
			printf 'file %s %s\n' "$file_path" "$(shasum < "$file_path")"
		else
			printf 'directory %s\n' "$file_path"
		fi
	done < <(find "$directory" -print | LC_ALL=C sort)
}

# Creates a temporary canonical skill that the EXIT trap removes.
create_added_skill() {
	mkdir -p "$ADDED_SKILL_DIR"
	printf -- '---\nname: %s\ndescription: Temporary setup test skill.\n---\n' "$ADDED_SKILL_NAME" > "$ADDED_SKILL_DIR/SKILL.md"
}

# Asserts that setup preserved the old configuration in a timestamped backup.
#
# @param  {string}  home_dir
#     Isolated home directory inspected after setup.
assert_timestamped_backup() {
	# The isolated home whose Codex config backup is checked.
	local home_dir="$1"
	# The timestamped backups of the original Codex config.
	local backups=("$home_dir/.codex/config.toml.bak."*)

	assert_file "${backups[0]}"
	assert_equals "$(cat "${backups[0]}")" 'custom_setting = "keep"'
}

test_help_hides_backup_bypass() {
	# The file capturing the setup help text.
	local output="$TEST_ROOT/help.txt"

	/bin/bash "$REPO_DIR/scripts/setup.sh" --help > "$output"

	assert_not_contains "$output" "--no-backup"
	assert_contains "$output" 'With no target option, setup finds Claude Code and Codex on PATH or in their config folders'
}

# A bare run installs Claude Code when only its command is available.
test_no_options_detects_claude_command() {
	# The isolated home for the Claude setup run.
	local home_dir="$TEST_ROOT/detect-claude"
	# The command path containing only the Claude command.
	local bin_dir="$TEST_ROOT/detect-claude-bin"
	# Setup output naming the detected agent.
	local output="$TEST_ROOT/detect-claude.txt"

	create_agent_command_stubs "$bin_dir" claude
	SETUP_TEST_PATH="$bin_dir:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$home_dir" "" > "$output"

	assert_contains "$output" 'Found Claude Code; setting up Claude Code.'
	assert_link "$home_dir/.claude/CLAUDE.md"
	assert_not_exists "$home_dir/.codex"
	assert_not_exists "$home_dir/.agents"
}

# A bare run installs Codex when only its command is available.
test_no_options_detects_codex_command() {
	# The isolated home for the Codex setup run.
	local home_dir="$TEST_ROOT/detect-codex"
	# The command path containing only the Codex command.
	local bin_dir="$TEST_ROOT/detect-codex-bin"
	# Setup output naming the detected agent.
	local output="$TEST_ROOT/detect-codex.txt"

	create_agent_command_stubs "$bin_dir" codex
	SETUP_TEST_PATH="$bin_dir:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$home_dir" "" > "$output"

	assert_contains "$output" 'Found Codex; setting up Codex.'
	assert_link "$home_dir/.agents/AGENTS.md"
	assert_not_exists "$home_dir/.claude"
}

# A bare run installs both agents when both commands are available.
test_no_options_detects_both_commands() {
	# The isolated home for the combined setup run.
	local home_dir="$TEST_ROOT/detect-both"
	# The command path containing both agent commands.
	local bin_dir="$TEST_ROOT/detect-both-bin"
	# Setup output naming both detected agents.
	local output="$TEST_ROOT/detect-both.txt"

	create_agent_command_stubs "$bin_dir" claude codex
	SETUP_TEST_PATH="$bin_dir:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$home_dir" "" > "$output"

	assert_contains "$output" 'Found Claude Code and Codex; setting up both.'
	assert_link "$home_dir/.claude/CLAUDE.md"
	assert_link "$home_dir/.agents/AGENTS.md"
}

# A bare run recognises an existing agent folder without its command on PATH.
test_no_options_detects_config_folder() {
	# The isolated home with a Codex configuration folder.
	local home_dir="$TEST_ROOT/detect-folder"
	# Setup output naming the agent found through its folder.
	local output="$TEST_ROOT/detect-folder.txt"

	mkdir -p "$home_dir/.codex"
	run_setup_target "$home_dir" "" > "$output"

	assert_contains "$output" 'Found Codex; setting up Codex.'
	assert_link "$home_dir/.agents/AGENTS.md"
	assert_not_exists "$home_dir/.claude"
}

# A bare run recognises a selected Claude account folder without its command.
test_no_options_detects_custom_claude_folder() {
	# The isolated home for a second Claude account.
	local home_dir="$TEST_ROOT/detect-custom-claude"
	# The existing Claude folder chosen on the command line.
	local claude_dir="$home_dir/second-claude-account"
	# Setup output naming the detected agent.
	local output="$TEST_ROOT/detect-custom-claude.txt"

	mkdir -p "$claude_dir"
	run_setup_target "$home_dir" "" --claude-dir "$claude_dir" > "$output"

	assert_contains "$output" 'Found Claude Code; setting up Claude Code.'
	assert_link "$claude_dir/CLAUDE.md"
	assert_not_exists "$home_dir/.claude"
	assert_not_exists "$home_dir/.codex"
}

# A bare run changes nothing when neither agent is installed.
test_no_options_requires_an_installed_agent() {
	# The isolated home without agent commands or folders.
	local home_dir="$TEST_ROOT/detect-neither"
	# Setup output explaining how to choose an agent.
	local output="$TEST_ROOT/detect-neither.txt"
	# The home state before setup starts.
	local before

	mkdir -p "$home_dir"
	before=$(snapshot_test_directory "$home_dir")
	if run_setup_target "$home_dir" "" > "$output" 2>&1; then
		fail 'Expected setup to stop when neither agent is installed'
	fi

	assert_contains "$output" 'Neither Claude Code nor Codex was found.'
	assert_contains "$output" 'To set up its configuration anyway, use --claude, --codex or --both.'
	assert_equals "$(snapshot_test_directory "$home_dir")" "$before"
}

# Explicit target options choose agents even when detection would choose others.
test_target_options_override_detection() {
	# The home for a Codex run with only Claude on PATH.
	local codex_home="$TEST_ROOT/override-codex"
	# The home for a Claude run with only Codex on PATH.
	local claude_home="$TEST_ROOT/override-claude"
	# The home for a combined run with neither command on PATH.
	local both_home="$TEST_ROOT/override-both"
	# The command path containing only the Claude command.
	local claude_bin="$TEST_ROOT/override-claude-bin"
	# The command path containing only the Codex command.
	local codex_bin="$TEST_ROOT/override-codex-bin"

	create_agent_command_stubs "$claude_bin" claude
	create_agent_command_stubs "$codex_bin" codex
	SETUP_TEST_PATH="$claude_bin:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$codex_home" --codex > /dev/null
	SETUP_TEST_PATH="$codex_bin:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$claude_home" --claude > /dev/null
	run_setup_target "$both_home" --both > /dev/null

	assert_link "$codex_home/.agents/AGENTS.md"
	assert_not_exists "$codex_home/.claude"
	assert_link "$claude_home/.claude/CLAUDE.md"
	assert_not_exists "$claude_home/.agents"
	assert_link "$both_home/.claude/CLAUDE.md"
	assert_link "$both_home/.agents/AGENTS.md"
}

test_public_backup_bypass_is_rejected() {
	# The isolated home for the rejected backup option.
	local home_dir="$TEST_ROOT/no-backup"
	# The output from the rejected backup option.
	local output="$TEST_ROOT/no-backup.txt"

	create_existing_config "$home_dir"
	if run_setup "$home_dir" --no-backup > "$output" 2>&1; then
		fail "Expected --no-backup to be rejected"
	fi

	assert_contains "$output" "Usage:"
	assert_equals "$(cat "$home_dir/.codex/config.toml")" 'custom_setting = "keep"'
}

# Setup rejects its former status option without changing the home.
test_status_option_is_rejected_without_changes() {
	# The isolated home for the rejected status option.
	local home_dir="$TEST_ROOT/rejected-status"
	# The output from the rejected setup run.
	local output="$TEST_ROOT/rejected-status.txt"
	# The home snapshot before setup starts.
	local before

	create_existing_config "$home_dir"
	before=$(snapshot_test_directory "$home_dir")
	if run_setup_target "$home_dir" "--both" --status > "$output" 2>&1; then
		fail 'Expected --status to be rejected'
	fi

	assert_contains "$output" 'Usage:'
	assert_equals "$(snapshot_test_directory "$home_dir")" "$before"
	assert_not_exists "$home_dir/setup-calls.log"
}

# Setup does not regenerate repository output during installation.
test_setup_does_not_regenerate_repository_output() {
	# The isolated home for the default setup run.
	local home_dir="$TEST_ROOT/default-setup"
	# The file recording any repository refresh calls.
	local calls="$home_dir/setup-calls.log"

	create_existing_config "$home_dir"
	run_setup "$home_dir" > /dev/null

	assert_not_contains "$calls" "$REPO_DIR/scripts/sync.sh"
	assert_not_contains "$calls" "$REPO_DIR/scripts/validate.sh"
}

# Checks that both targets leave an available doc-paths command untouched.
test_existing_doc_paths_is_preserved() {
	# Isolated home for the setup run.
	local home_dir="$TEST_ROOT/existing-doc-paths"

	run_setup_target "$home_dir" "--both" > /dev/null

	assert_not_exists "$home_dir/uv-calls.log"
}

# Missing uv leaves optional helpers out while setup finishes both agents.
test_setup_skips_helpers_without_uv() {
	# The isolated home for the setup run.
	local home_dir="$TEST_ROOT/preflight-no-uv"
	# The stub directory with no installed agent-tools commands.
	local bin_dir="$TEST_ROOT/preflight-no-uv-bin"
	# The setup output containing the skip message and final summary.
	local output="$TEST_ROOT/preflight-no-uv.txt"

	/bin/cp -R "$TEST_ROOT/bin" "$bin_dir"
	trash "$bin_dir/friction" "$bin_dir/team-send" "$bin_dir/doc-paths" "$bin_dir/uv"
	create_agent_tools_checkout "$home_dir"
	SETUP_TEST_PATH="$bin_dir:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$home_dir" "--both" > "$output" 2>&1

	assert_contains "$output" 'Skipped helper tools: agent mistake logging, team messages and Markdown link checks are unavailable.'
	assert_equals "$(grep -c 'Skipped helper tools' "$output")" '1'
	assert_contains "$output" '"label": "Optional helper tools"'
	assert_contains "$output" '"type": "skipped", "label": "friction", "detail": "not installed; install uv and the agent-tools repo, then run setup again"'
	assert_contains "$output" '"type": "skipped", "label": "team-send", "detail": "not installed; install uv and the agent-tools repo, then run setup again"'
	assert_contains "$output" '"type": "skipped", "label": "doc-paths", "detail": "not installed; install uv and the agent-tools repo, then run setup again"'
	assert_link "$home_dir/.claude/CLAUDE.md"
	assert_link "$home_dir/.agents/AGENTS.md"
	assert_not_exists "$home_dir/uv-calls.log"
	assert_not_exists "$home_dir/setup-calls.log"
	SETUP_TEST_PATH="$bin_dir:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$home_dir" "--both" > "$output" 2>&1
	assert_contains "$output" 'Nothing to change.'
	assert_contains "$output" 'Skipped helper tools: agent mistake logging, team messages and Markdown link checks are unavailable.'
}

# A missing source checkout leaves optional helpers out while setup finishes.
test_setup_skips_helpers_without_checkout() {
	# The isolated home for the setup run.
	local home_dir="$TEST_ROOT/preflight-no-checkout"
	# The stub directory with no installed agent-tools commands.
	local bin_dir="$TEST_ROOT/preflight-no-checkout-bin"
	# The setup output containing the skip message and final summary.
	local output="$TEST_ROOT/preflight-no-checkout.txt"

	/bin/cp -R "$TEST_ROOT/bin" "$bin_dir"
	trash "$bin_dir/friction" "$bin_dir/team-send" "$bin_dir/doc-paths"
	SETUP_TEST_PATH="$bin_dir:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$home_dir" "--both" > "$output" 2>&1

	assert_contains "$output" 'Skipped helper tools: agent mistake logging, team messages and Markdown link checks are unavailable.'
	assert_contains "$output" '"label": "Optional helper tools"'
	assert_contains "$output" '"type": "skipped", "label": "friction", "detail": "not installed; install uv and the agent-tools repo, then run setup again"'
	assert_contains "$output" '"type": "skipped", "label": "team-send", "detail": "not installed; install uv and the agent-tools repo, then run setup again"'
	assert_contains "$output" '"type": "skipped", "label": "doc-paths", "detail": "not installed; install uv and the agent-tools repo, then run setup again"'
	assert_link "$home_dir/.claude/CLAUDE.md"
	assert_link "$home_dir/.agents/AGENTS.md"
	assert_not_exists "$home_dir/uv-calls.log"
}

# Installed commands need neither uv nor the package checkout.
test_preflight_accepts_installed_commands_without_installer() {
	# The isolated home for a setup run with installed commands.
	local home_dir="$TEST_ROOT/preflight-installed"
	# The stub directory without uv.
	local bin_dir="$TEST_ROOT/preflight-installed-bin"

	/bin/cp -R "$TEST_ROOT/bin" "$bin_dir"
	trash "$bin_dir/uv"
	SETUP_TEST_PATH="$bin_dir:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$home_dir" "--both" > /dev/null

	assert_not_exists "$home_dir/uv-calls.log"
	assert_link "$home_dir/.agents/AGENTS.md"
}

# Codex setup does not require friction when its other commands are installed.
test_preflight_checks_only_codex_commands() {
	# The isolated home for Codex setup.
	local home_dir="$TEST_ROOT/preflight-codex"
	# The stub directory without friction.
	local bin_dir="$TEST_ROOT/preflight-codex-bin"

	/bin/cp -R "$TEST_ROOT/bin" "$bin_dir"
	trash "$bin_dir/friction" "$bin_dir/uv"
	SETUP_TEST_PATH="$bin_dir:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$home_dir" "--codex" > /dev/null

	assert_not_exists "$home_dir/uv-calls.log"
	assert_link "$home_dir/.agents/AGENTS.md"
}

# One missing Codex helper uses singular wording and leaves friction out.
test_codex_skips_one_helper_without_uv() {
	# The isolated home for this setup run.
	local home_dir="$TEST_ROOT/one-helper-no-uv"
	# The command folder with only team-send and uv missing.
	local bin_dir="$TEST_ROOT/one-helper-no-uv-bin"
	# The setup output checked for the singular message.
	local output="$TEST_ROOT/one-helper-no-uv.txt"

	/bin/cp -R "$TEST_ROOT/bin" "$bin_dir"
	trash "$bin_dir/team-send" "$bin_dir/uv"
	SETUP_TEST_PATH="$bin_dir:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$home_dir" "--codex" > "$output" 2>&1

	assert_contains "$output" 'Skipped helper tools: team messages is unavailable.'
	assert_contains "$output" '"type": "skipped", "label": "team-send", "detail": "not installed; install uv and the agent-tools repo, then run setup again"'
	assert_not_contains "$output" '"type": "skipped", "label": "friction"'
}

# Checks that global setup installs a missing doc-paths command once for both targets.
test_missing_doc_paths_is_installed() {
	# Isolated home for the setup run.
	local home_dir="$TEST_ROOT/install-doc-paths"
	# Isolated command directory without doc-paths.
	local bin_dir="$TEST_ROOT/install-bin"

	/bin/cp -R "$TEST_ROOT/bin" "$bin_dir"
	mv "$bin_dir/doc-paths" "$bin_dir/doc-paths-disabled"
	create_agent_tools_checkout "$home_dir"
	# The stub command path used for this isolated setup run.
	SETUP_TEST_PATH="$bin_dir:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$home_dir" "--both" > /dev/null

	assert_contains "$home_dir/uv-calls.log" "tool install --from $home_dir/Dev/Repositories/Packages/agent-tools/packages/doc-paths doc-paths"
	assert_equals "$(wc -l < "$home_dir/uv-calls.log" | tr -d ' ')" '1'
	assert_file "$bin_dir/doc-paths"
}

# Checks that Codex setup on its own installs a missing doc-paths command.
test_codex_installs_missing_doc_paths() {
	# Isolated home for the setup run.
	local home_dir="$TEST_ROOT/codex-install-doc-paths"
	# Isolated command directory without doc-paths.
	local bin_dir="$TEST_ROOT/codex-install-bin"

	/bin/cp -R "$TEST_ROOT/bin" "$bin_dir"
	mv "$bin_dir/doc-paths" "$bin_dir/doc-paths-disabled"
	create_agent_tools_checkout "$home_dir"
	# The stub command path used for this isolated setup run.
	SETUP_TEST_PATH="$bin_dir:$SETUP_TEST_SYSTEM_PATH" run_setup_target "$home_dir" "--codex" > /dev/null

	assert_equals "$(wc -l < "$home_dir/uv-calls.log" | tr -d ' ')" '1'
	assert_file "$bin_dir/doc-paths"
}

# Setup applies when standard input is not a terminal.
test_non_terminal_setup_applies() {
	# The isolated home and captured setup output.
	local home_dir="$TEST_ROOT/non-terminal-setup" output="$TEST_ROOT/non-terminal-setup.txt"

	run_setup_target "$home_dir" --codex < /dev/null > "$output"

	assert_not_contains "$output" 'Apply these changes?'
	assert_not_contains "$output" 'Codex settings:'
	assert_not_contains "$output" 'Links:'
	assert_link "$home_dir/.agents/AGENTS.md"
	assert_link "$home_dir/.codex/hooks.json"
	assert_link "$home_dir/.local/bin/trash"
}

# A second run with every feature installed leaves the home folder unchanged.
test_nothing_to_change_exits_cleanly() {
	# The isolated home and captured second-run output.
	local home_dir="$TEST_ROOT/no-change" output="$TEST_ROOT/no-change.txt"
	# The home state after the first setup run.
	local before
	run_setup_target "$home_dir" "" --both > /dev/null
	before=$(snapshot_test_directory "$home_dir")
	if ! run_setup_target "$home_dir" "" --both > "$output"; then
		cat "$output"
		fail 'A completed setup still has a planned change'
	fi
	assert_contains "$output" 'Nothing to change.'
	assert_equals "$(snapshot_test_directory "$home_dir")" "$before"
}

test_global_cli_style_install() {
	# The available package manager.
	local manager="$1"
	# The isolated home for the setup run.
	local home_dir="$TEST_ROOT/global-cli-style-$manager"
	# The command path with one package manager and no cli-style.
	local bin_dir="$TEST_ROOT/bin-cli-style-$manager"
	# The setup output.
	local output="$TEST_ROOT/global-cli-style-$manager.txt"
	# The command arguments expected for the chosen package manager.
	local expected_arguments='add -g @lewishowles/cli-style'

	if [ "$manager" = npm ]; then
		expected_arguments='install -g @lewishowles/cli-style'
	fi

	create_cli_style_install_stubs "$bin_dir" "$manager"
	SETUP_TEST_PATH="$bin_dir:/usr/bin:/bin" SETUP_TEST_CLI_STYLE_BIN='' \
		SETUP_TEST_CLI_STYLE_STUB="$TEST_ROOT/bin/cli-style" \
		run_setup_target "$home_dir" --claude > "$output" 2>&1

	assert_contains "$output" "Running: $manager $expected_arguments"
	assert_equals "$(cat "$home_dir/cli-style-install-call")" "$expected_arguments"
	assert_contains "$output" 'Done.'
}

# Checks the global cli-style install when Bun is the only package manager.
test_global_cli_style_install_with_bun() {
	test_global_cli_style_install bun
}

# Checks the global cli-style install when npm is the only package manager.
test_global_cli_style_install_with_npm() {
	test_global_cli_style_install npm
}

# Setup warns when a package manager completes but cli-style is not on PATH.
test_global_cli_style_install_not_on_path() {
	# The isolated home for the setup run.
	local home_dir="$TEST_ROOT/global-cli-style-not-on-path"
	# The command path with Bun but no cli-style.
	local bin_dir="$TEST_ROOT/bin-cli-style-not-on-path"
	# The setup output.
	local output="$TEST_ROOT/global-cli-style-not-on-path.txt"

	create_cli_style_install_stubs "$bin_dir" bun
	SETUP_TEST_PATH="$bin_dir:/usr/bin:/bin" SETUP_TEST_CLI_STYLE_BIN='' \
		SETUP_TEST_SKIP_CLI_STYLE_LINK=true \
		run_setup_target "$home_dir" --claude > "$output" 2>&1

	assert_contains "$output" 'warning: cli-style: still not found after install; check that the global bin folder is on PATH'
	assert_contains "$output" 'Done.'
}

# A working CLI_STYLE_BIN skips the global install even without cli-style on PATH.
test_global_cli_style_override_skips_install() {
	# The isolated home for setup with a working cli-style override.
	local home_dir="$TEST_ROOT/global-cli-style-override"
	# The command path with Bun but no cli-style.
	local bin_dir="$TEST_ROOT/bin-cli-style-override"
	# The setup output.
	local output="$TEST_ROOT/global-cli-style-override.txt"

	create_cli_style_install_stubs "$bin_dir" bun
	SETUP_TEST_PATH="$bin_dir:/usr/bin:/bin" \
		SETUP_TEST_CLI_STYLE_BIN="$TEST_ROOT/bin/cli-style" \
		run_setup_target "$home_dir" --claude > "$output" 2>&1

	assert_not_exists "$home_dir/cli-style-install-call"
	assert_contains "$output" 'Done.'
}

# Checks that setup stops with install guidance when no package manager exists.
test_missing_cli_style_and_package_manager() {
	# The isolated home for the setup run.
	local home_dir="$TEST_ROOT/no-cli-style-manager"
	# The command path without cli-style or a package manager.
	local bin_dir="$TEST_ROOT/bin-no-cli-style-manager"
	# The setup output.
	local output="$TEST_ROOT/no-cli-style-manager.txt"

	link_test_commands_without_cli_style "$bin_dir"

	if SETUP_TEST_PATH="$bin_dir:/usr/bin:/bin" SETUP_TEST_CLI_STYLE_BIN='' \
		run_setup_target "$home_dir" --claude > "$output" 2>&1; then
		fail 'setup succeeded without cli-style or a package manager'
	fi
	assert_contains "$output" 'bun add -g @lewishowles/cli-style (or npm install -g @lewishowles/cli-style)'
	assert_not_exists "$home_dir/.claude"
}

test_config_replacement_creates_timestamped_backup() {
	# The isolated home with a Codex config to back up.
	local home_dir="$TEST_ROOT/backup"

	create_existing_config "$home_dir"
	run_setup "$home_dir" > /dev/null

	assert_timestamped_backup "$home_dir"
	assert_contains "$home_dir/.codex/config.toml" 'approval_policy = "never"'
	assert_contains "$home_dir/.codex/config.toml" 'default_permissions = "project-edit"'
	assert_contains "$home_dir/.codex/config.toml" 'suppress_unstable_features_warning = true'
	assert_contains "$home_dir/.codex/config.toml" '[mcp_servers.codebase-memory-mcp]'
	assert_equals "$(grep -c '^default_tools_approval_mode = \"approve\"$' "$home_dir/.codex/config.toml")" "1"
	assert_contains "$home_dir/.codex/config.toml" '[features]'
	assert_contains "$home_dir/.codex/config.toml" 'hooks = true'
	assert_contains "$home_dir/.codex/config.toml" '[permissions.project-edit]'
	assert_contains "$home_dir/.codex/config.toml" 'extends = ":workspace"'
	assert_contains "$home_dir/.codex/config.toml" '[permissions.project-edit.workspace_roots]'
	assert_contains "$home_dir/.codex/config.toml" '"'"$home_dir"'/Dev/Repositories/Configuration/Agents" = true'
	assert_not_contains "$home_dir/.codex/config.toml" 'sandbox_mode'
	assert_not_contains "$home_dir/.codex/config.toml" '[sandbox_workspace_write]'
	assert_not_contains "$home_dir/.codex/config.toml" '[[hooks.'
	assert_link "$home_dir/.codex/hooks.json"
	assert_link "$home_dir/.codex/hooks/tool-call-checkpoint.sh"
	assert_link "$home_dir/.codex/hooks/guard-hcom-ack.sh"
}

# A hand-edited Codex config is backed up and rewritten once, then setup finds nothing to change.
test_user_config_is_rewritten_once() {
	# The isolated home and output from setup's second run.
	local home_dir="$TEST_ROOT/user-config-once" output="$TEST_ROOT/user-config-once.txt"
	# The timestamped backup of the original config.
	local backups

	mkdir -p "$home_dir/.codex"
	cat > "$home_dir/.codex/config.toml" <<'CONFIG'
custom_setting = "keep"


[tui]
alternate_screen = "never"

[profiles.work]
model = "keep"

[mcp_servers.mdn]
command = "old-mdn"
CONFIG
	run_setup "$home_dir" > /dev/null

	backups=("$home_dir/.codex/config.toml.bak."*)
	assert_file "${backups[0]}"
	assert_contains "${backups[0]}" 'command = "old-mdn"'
	assert_contains "$home_dir/.codex/config.toml" 'custom_setting = "keep"'
	assert_contains "$home_dir/.codex/config.toml" '[profiles.work]'
	assert_contains "$home_dir/.codex/config.toml" 'model = "keep"'
	assert_not_contains "$home_dir/.codex/config.toml" 'command = "old-mdn"'
	if ! run_setup "$home_dir" > "$output"; then
		cat "$output"
		fail 'The rewritten Codex config changed again on the second run'
	fi
	assert_contains "$output" 'Nothing to change.'
	assert_equals "$(printf '%s\n' "$home_dir/.codex/config.toml.bak."*)" "${backups[0]}"
}

test_hook_file_is_replaced_with_managed_link() {
	# The isolated home with an old hooks file.
	local home_dir="$TEST_ROOT/legacy-hooks"
	# The timestamped backups of the old hooks file.
	local backups

	create_existing_config "$home_dir"
	printf '{"hooks": {}}\n' > "$home_dir/.codex/hooks.json"
	run_setup "$home_dir" > /dev/null

	backups=("$home_dir/.codex/hooks.json.bak."*)
	assert_file "${backups[0]}"
	assert_link "$home_dir/.codex/hooks.json"
	assert_equals "$(readlink "$home_dir/.codex/hooks.json")" "$REPO_DIR/dist/codex/hooks.json"
	assert_not_contains "$home_dir/.codex/config.toml" '[[hooks.'
}

# Checks that each setup mode installs one shared trash link and leaves it alone on a rerun.
test_trash_wrapper_links_once_for_each_mode() {
	# Setup mode being checked in an isolated home.
	local target
	# Isolated home for the current setup mode.
	local home_dir
	# Setup output, which should report the trash wrapper once.
	local output
	# Installed trash wrapper link.
	local link
	# Any backup made during a rerun.
	local backups

	for target in claude codex both; do
		home_dir="$TEST_ROOT/trash-$target"
		output="$TEST_ROOT/trash-$target.txt"
		link="$home_dir/.local/bin/trash"

		run_setup_target "$home_dir" "--$target" > "$output"

		assert_link "$link"
		assert_equals "$(readlink "$link")" "$REPO_DIR/src/bin/trash"
		assert_equals "$(grep -Fc '"label": "Trash wrapper"' "$output")" '1'

		run_setup_target "$home_dir" "--$target" > "$output"

		assert_link "$link"
		assert_equals "$(readlink "$link")" "$REPO_DIR/src/bin/trash"
		assert_contains "$output" 'Nothing to change.'
		backups=("$home_dir/.local/bin/trash.bak."*)
		assert_not_exists "${backups[0]}"
	done
}

# Checks that a pre-existing trash command is preserved when setup installs the wrapper.
test_trash_wrapper_backs_up_existing_file() {
	# Isolated home with a pre-existing trash command.
	local home_dir="$TEST_ROOT/trash-existing"
	# Target path for the shared wrapper.
	local link="$home_dir/.local/bin/trash"
	# Setup output naming the backup.
	local output="$TEST_ROOT/trash-existing.txt"
	# Timestamped backups of the pre-existing command.
	local backups

	mkdir -p "$(dirname "$link")"
	printf 'keep my trash command\n' > "$link"

	run_setup_target "$home_dir" "--both" > "$output"

	backups=("$home_dir/.local/bin/trash.bak."*)
	assert_file "${backups[0]}"
	assert_equals "$(cat "${backups[0]}")" 'keep my trash command'
	assert_link "$link"
	assert_equals "$(readlink "$link")" "$REPO_DIR/src/bin/trash"
	assert_contains "$output" "backup at ~/.local/bin/$(basename "${backups[0]}")"
}

# Checks that setup adds the trash wrapper inside a symlinked ~/.local/bin, such as one managed by dotfiles, instead of replacing the folder.
test_trash_wrapper_preserves_symlinked_bin_directory() {
	# Isolated home with a dotfiles bin directory.
	local home_dir="$TEST_ROOT/trash-symlinked-bin"
	# Existing directory that the bin symlink points to.
	local bin_dir="$home_dir/dotfiles-bin"
	# Symlink that setup must leave in place.
	local bin_link="$home_dir/.local/bin"
	# Any backup of the bin directory made by setup.
	local backups

	mkdir -p "$home_dir/.local" "$bin_dir"
	ln -s "$bin_dir" "$bin_link"

	run_setup_target "$home_dir" "--both" > /dev/null

	assert_dir_link "$bin_link"
	assert_equals "$(readlink "$bin_link")" "$bin_dir"
	backups=("$home_dir/.local/bin.bak."*)
	assert_not_exists "${backups[0]}"
	assert_link "$bin_dir/trash"
	assert_equals "$(readlink "$bin_dir/trash")" "$REPO_DIR/src/bin/trash"
}

# A broken repository link is removed before setup links its replacement, with
# no new backup for the stale link.
test_stale_repo_link_has_no_backup() {
	# The isolated home for the setup run.
	local home_dir="$TEST_ROOT/stale-link"
	# The managed hook path occupied by a broken repository link.
	local link="$home_dir/.codex/hooks/tool-call-checkpoint.sh"
	# Any backup of the broken link.
	local backups

	mkdir -p "$home_dir/.codex/hooks"
	ln -s "$REPO_DIR/dist/codex/hooks/missing-tool-call-checkpoint.sh" "$link"
	printf 'keep an older backup\n' > "$link.bak.20200101-000000"
	run_setup "$home_dir" > /dev/null

	assert_link "$link"
	assert_equals "$(readlink "$link")" "$REPO_DIR/dist/codex/hooks/tool-call-checkpoint.sh"
	backups=("$home_dir/.codex/hooks/tool-call-checkpoint.sh.bak."*)
	assert_equals "${backups[0]}" "$link.bak.20200101-000000"
	assert_equals "$(cat "${backups[0]}")" 'keep an older backup'
}

# Checks that setup removes a Claude hook link whose hook is no longer in
# dist/claude/hooks, and does not back that link up.
test_stale_claude_hook_link_is_removed() {
	# The isolated home for the setup run.
	local home_dir="$TEST_ROOT/stale-claude-hook"
	# The installed Claude hook path occupied by a broken repository link.
	local link="$home_dir/.claude/hooks/removed-hook.sh"

	mkdir -p "$home_dir/.claude/hooks"
	ln -s "$REPO_DIR/dist/claude/hooks/removed-hook.sh" "$link"
	run_setup "$home_dir" > /dev/null

	assert_not_exists "$link"
	if compgen -G "$home_dir/.claude/backups/hooks/removed-hook.sh.bak.*" > /dev/null; then
		fail "Expected no backup of the removed hook link"
	fi
}

# Setup keeps the workspace roots a user already has when it rewrites the Codex
# permission profile, and removes the .git/config write rule that older setups
# added, because that rule stops Codex running any command in a linked worktree.
test_permission_profile_keeps_roots_and_drops_git_config_rule() {
	# The isolated home with an older Codex permission profile.
	local home_dir="$TEST_ROOT/permission-profile"

	create_existing_config "$home_dir"
	{
		printf '\n[sandbox_workspace_write]\nnetwork_access = false\nexclude_slash_tmp = true\nwritable_roots = ["/tmp/keep"]\n'
		printf '\n[permissions.project-edit.workspace_roots]\n"/tmp/already-added" = true\n'
		printf '\n[permissions.project-edit.filesystem.":workspace_roots"]\n".git/config" = "write"\n".git/config.lock" = "write"\n'
	} >> "$home_dir/.codex/config.toml"
	run_setup "$home_dir" > /dev/null

	assert_contains "$home_dir/.codex/config.toml" '[permissions.project-edit.network]'
	assert_contains "$home_dir/.codex/config.toml" 'enabled = true'
	assert_contains "$home_dir/.codex/config.toml" '"/tmp/keep" = true'
	assert_contains "$home_dir/.codex/config.toml" '"/tmp/already-added" = true'
	assert_not_contains "$home_dir/.codex/config.toml" '[permissions.project-edit.filesystem.":workspace_roots"]'
	assert_not_contains "$home_dir/.codex/config.toml" '".git/config" = "write"'
	assert_not_contains "$home_dir/.codex/config.toml" '".git/config.lock" = "write"'
	assert_not_contains "$home_dir/.codex/config.toml" 'sandbox_mode'
	assert_not_contains "$home_dir/.codex/config.toml" '[sandbox_workspace_write]'
}

test_skills_are_installed_and_editable() {
	create_test_repo_copy test_skills_are_installed_and_editable

	# Isolated home directory for the setup run.
	local home_dir="$TEST_ROOT/skills-installed"
	# Temporary source marker name.
	local marker_name
	marker_name="setup-test-marker-$(basename "$TEST_ROOT")"
	# Marker path in the temporary canonical skill.
	local source_marker="$ADDED_SKILL_DIR/$marker_name"

	create_added_skill
	run_setup "$home_dir" > /dev/null

	assert_dir_link "$home_dir/.agents/skills/$ADDED_SKILL_NAME"
	printf 'visible through the installed link\n' > "$home_dir/.agents/skills/$ADDED_SKILL_NAME/$marker_name"
	assert_contains "$source_marker" 'visible through the installed link'
}

# Setup reads personal skill and group names and removes links added to the list.
test_personal_skill_exclusions() {
	# An isolated home for the setup run.
	local home_dir="$TEST_ROOT/personal-skill-exclusions"
	# Setup output that includes the warning for an unmatched saved name.
	local output="$TEST_ROOT/personal-skill-exclusions.txt"

	run_setup "$home_dir" > /dev/null

	assert_dir_link "$home_dir/.agents/skills/writing"
	assert_dir_link "$home_dir/.agents/skills/mac-app"
	printf '# Personal choices\n\nwriting\napple-stack\nunknown-setup-skill\n.\n..\n*\n?\n[writing\n../writing-stack\n' > "$home_dir/.agents/skill-exclusions"
	run_setup "$home_dir" > "$output" 2>&1
	assert_not_exists "$home_dir/.agents/skills/writing"
	assert_not_exists "$home_dir/.agents/skills/mac-app"
	assert_dir_link "$home_dir/.agents/skills/code-style"
	assert_contains "$output" '"label": "unknown skill or group: unknown-setup-skill", "detail": "remove it from ~/.agents/skill-exclusions"'
	assert_contains "$output" '"label": "unknown skill or group: .", "detail": "remove it from ~/.agents/skill-exclusions"'
	assert_contains "$output" '"label": "unknown skill or group: ..", "detail": "remove it from ~/.agents/skill-exclusions"'
	assert_contains "$output" '"label": "unknown skill or group: *", "detail": "remove it from ~/.agents/skill-exclusions"'
	assert_contains "$output" '"label": "unknown skill or group: ?", "detail": "remove it from ~/.agents/skill-exclusions"'
	assert_contains "$output" '"label": "unknown skill or group: [writing", "detail": "remove it from ~/.agents/skill-exclusions"'
	assert_contains "$output" '"label": "unknown skill or group: ../writing-stack", "detail": "remove it from ~/.agents/skill-exclusions"'
}

# Setup saves requested choices and applies them to the selected agent.
test_skill_choice_options_apply() {
	# The isolated home for skill choice runs.
	local home_dir="$TEST_ROOT/skill-choice-options"
	# Output from a setup run with a repeated choice.
	local output="$TEST_ROOT/skill-choice-options.txt"
	# The personal choices file.
	local choices="$home_dir/.agents/skill-exclusions"

	run_setup "$home_dir" --exclude ' writing , apple-stack ' > /dev/null
	assert_contains "$choices" 'writing'
	assert_contains "$choices" 'apple-stack'
	assert_not_exists "$home_dir/.agents/skills/writing"
	assert_not_exists "$home_dir/.agents/skills/mac-app"

	run_setup "$home_dir" --exclude writing,mac-app > "$output"
	assert_contains "$output" '"label": "Already excluded: writing"'
	assert_contains "$output" '"label": "Already excluded: mac-app"'
	assert_not_contains "$choices" 'mac-app'

	printf '# Keep this comment\n\nwriting\napple-stack\nmac-app\n' > "$choices"
	run_setup "$home_dir" --include apple-stack > /dev/null
	assert_contains "$choices" '# Keep this comment'
	assert_contains "$choices" 'writing'
	assert_not_contains "$choices" 'apple-stack'
	assert_not_contains "$choices" 'mac-app'
	assert_dir_link "$home_dir/.agents/skills/mac-app"
	assert_not_exists "$home_dir/.agents/skills/writing"
	printf '# Keep this comment\n\nwriting\nmac-app\n' > "$choices"
	run_setup "$home_dir" --include apple-stack > "$output"
	assert_not_contains "$output" 'Not excluded: apple-stack'
	assert_not_contains "$choices" 'mac-app'
	run_setup "$home_dir" --include apple-stack > "$output"
	assert_contains "$output" '"label": "Not excluded: apple-stack"'

	run_setup "$home_dir" --include writing > /dev/null
	assert_dir_link "$home_dir/.agents/skills/writing"
	assert_not_contains "$choices" 'writing'
	run_setup "$home_dir" --include writing > "$output"
	assert_contains "$output" '"label": "Not excluded: writing"'
	run_setup "$home_dir" --exclude writing > /dev/null
	run_setup "$home_dir" --include-all > /dev/null
	assert_not_contains "$choices" 'writing'
	assert_contains "$choices" '# Keep this comment'
	assert_equals "$(cat -e "$choices")" '# Keep this comment$
$'
	assert_dir_link "$home_dir/.agents/skills/writing"
	printf '..\n' > "$choices"
	run_setup "$home_dir" --include apple-stack > "$output"
	assert_contains "$output" '"label": "Not excluded: apple-stack"'
}

# Setup writes through a personal choices symlink without replacing it.
test_skill_choices_keep_symlink() {
	# The isolated home for the setup run.
	local home_dir="$TEST_ROOT/symlinked-skill-choices"
	# The personal choices link.
	local choices="$home_dir/.agents/skill-exclusions"
	# The file behind the choices link.
	local saved_file="$home_dir/saved-skill-choices"

	mkdir -p "$home_dir/.agents"
	printf '# Keep this comment\n\nwriting\n' > "$saved_file"
	ln -s "$saved_file" "$choices"
	run_setup "$home_dir" --include writing > /dev/null

	assert_equals "$(readlink "$choices")" "$saved_file"
	assert_equals "$(cat -e "$saved_file")" '# Keep this comment$
$'
	assert_dir_link "$home_dir/.agents/skills/writing"
}

# Setup rejects a directory at the personal choices path before changing it.
test_skill_choices_reject_directory() {
	# The isolated home for the setup run.
	local home_dir="$TEST_ROOT/directory-skill-choices"
	# The personal choices path occupied by a directory.
	local choices="$home_dir/.agents/skill-exclusions"
	# Output from the rejected setup run.
	local output="$TEST_ROOT/directory-skill-choices.txt"
	# The directory contents before setup runs.
	local before

	mkdir -p "$choices"
	printf 'Keep this file\n' > "$choices/keep"
	before=$(snapshot_test_directory "$choices")
	if run_setup "$home_dir" --exclude writing > "$output" 2>&1; then
		fail 'Expected a directory at the skill choices path to be rejected'
	fi

	assert_contains "$output" "Skill choices path is a directory: $choices"
	assert_equals "$(snapshot_test_directory "$choices")" "$before"
	assert_not_exists "$home_dir/.agents/skills/writing"
}

# A Claude-only run updates Claude's links using the shared choices file.
test_claude_skill_choices_apply() {
	# The isolated home for the Claude setup run.
	local home_dir="$TEST_ROOT/claude-skill-choices"
	# The shared personal choices file.
	local choices="$home_dir/.agents/skill-exclusions"

	run_setup_target "$home_dir" --claude --exclude writing > /dev/null
	assert_contains "$choices" 'writing'
	assert_not_exists "$home_dir/.claude/skills/writing"
	run_setup_target "$home_dir" --claude --include writing > /dev/null
	assert_dir_link "$home_dir/.claude/skills/writing"
}

# Invalid requested choices leave the personal list and installed links alone.
test_invalid_skill_choices_change_nothing() {
	# The isolated home for rejected choices.
	local home_dir="$TEST_ROOT/invalid-skill-choices"
	# The personal choices file.
	local choices="$home_dir/.agents/skill-exclusions"
	# Output from a rejected setup run.
	local output="$TEST_ROOT/invalid-skill-choices.txt"
	# An option combination paired with its expected error.
	local case_entry
	# The rejected option combination from the current pair.
	local arguments
	# Parsed option words for the current rejected run.
	local -a choice_args=()
	# The saved list before each rejected run.
	local before
	# The error text expected for the current rejected run.
	local expected_error
	# Rejected command arguments and their expected messages.
	local -a cases=(
		'--exclude unknown-setup-skill|Unknown skill or group: unknown-setup-skill'
		'--exclude writing --include writing|Cannot include and exclude the same name: writing'
		'--include mac-app|Cannot include mac-app while apple-stack is excluded. Include apple-stack instead, then exclude any of its other skills you don'"'"'t want.'
		'--include-all --exclude writing|--include-all cannot be combined'
		'--include-all --include writing|--include-all cannot be combined'
		'--exclude writing,|Empty skill or group name in --exclude'
		'--exclude|Missing names for --exclude'
	)

	run_setup "$home_dir" --exclude apple-stack > /dev/null
	before=$(cat "$choices")
	for case_entry in "${cases[@]}"; do
		arguments="${case_entry%%|*}"
		expected_error="${case_entry#*|}"
		# Each case uses words only, with no shell metacharacters.
		read -r -a choice_args <<< "$arguments"
		if run_setup "$home_dir" "${choice_args[@]}" > "$output" 2>&1; then
			fail "Expected $arguments to be rejected"
		fi
		assert_contains "$output" "$expected_error"
		assert_equals "$(cat "$choices")" "$before"
		assert_not_exists "$home_dir/.agents/skills/mac-app"
	done
}

# The picker saves unticked names, shortens a whole group, and applies links.
test_select_saves_choices_and_group() {
	# Isolated home containing the saved choices.
	local home_dir="$TEST_ROOT/select-save"
	# The personal choices file.
	local choices="$home_dir/.agents/skill-exclusions"
	# The selected names returned by the fzf stand-in.
	local selected="$TEST_ROOT/select-save-selected"
	# The canonical skill being included in the result.
	local skill_path

	run_setup "$home_dir" --exclude writing,mac-app > /dev/null
	printf '# Keep this comment\n\nfuture-stack\nwriting\nmac-app\n' > "$choices"
	: > "$selected"
	for skill_path in "$REPO_DIR"/skills/*/*; do
		[ -d "$skill_path" ] || continue
		[[ "$skill_path" == */apple-stack/* ]] && continue
		[ "${skill_path##*/}" = writing ] && continue
		printf '%s\n' "${skill_path##*/}" >> "$selected"
	done

	SETUP_TEST_FZF_SELECTED="$selected" \
	SETUP_TEST_FZF_EXPECT_TICKED='^code-style$' \
	SETUP_TEST_FZF_EXPECT_UNTICKED='^writing$' \
		run_setup "$home_dir" --select > /dev/null

	assert_equals "$(cat -e "$choices")" '# Keep this comment$
$
future-stack$
apple-stack$
writing-stack$'
	assert_not_exists "$home_dir/.agents/skills/mac-app"
	assert_not_exists "$home_dir/.agents/skills/writing"
	assert_dir_link "$home_dir/.agents/skills/code-style"

	: > "$selected"
	for skill_path in "$REPO_DIR"/skills/*/*; do
		[ -d "$skill_path" ] || continue
		[ "${skill_path##*/}" = mac-app ] && continue
		printf '%s\n' "${skill_path##*/}" >> "$selected"
	done
	SETUP_TEST_FZF_SELECTED="$selected" \
	SETUP_TEST_FZF_EXPECT_TICKED='^code-style$' \
	SETUP_TEST_FZF_EXPECT_UNTICKED='^mac-app$' \
		run_setup "$home_dir" --select > /dev/null
	assert_equals "$(cat -e "$choices")" '# Keep this comment$
$
future-stack$
mac-app$'
	assert_dir_link "$home_dir/.agents/skills/apple-frameworks"
	assert_dir_link "$home_dir/.agents/skills/iphone-app"
	assert_not_exists "$home_dir/.agents/skills/mac-app"

	: > "$selected"
	SETUP_TEST_FZF_SELECTED="$selected" \
	SETUP_TEST_FZF_EXPECT_TICKED='^code-style$' \
	SETUP_TEST_FZF_EXPECT_UNTICKED='^mac-app$' \
		run_setup "$home_dir" --select > /dev/null
	assert_contains "$choices" 'accessibility-stack'
	assert_not_exists "$home_dir/.agents/skills/code-style"
}

# Cancelling the picker leaves both the choices and installed links alone.
test_select_cancel_changes_nothing() {
	# The isolated home for the cancelled picker.
	local home_dir="$TEST_ROOT/select-cancel"
	# The saved choices path.
	local choices="$home_dir/.agents/skill-exclusions"
	# The home snapshot before opening the picker.
	local before
	# Setup output confirming the cancellation.
	local output="$TEST_ROOT/select-cancel.txt"

	run_setup "$home_dir" --exclude writing > /dev/null
	before=$(snapshot_test_directory "$home_dir")
	SETUP_TEST_FZF_CANCEL=true \
	SETUP_TEST_FZF_EXPECT_TICKED='^code-style$' \
	SETUP_TEST_FZF_EXPECT_UNTICKED='^writing$' \
		run_setup "$home_dir" --select > "$output"

	assert_equals "$(snapshot_test_directory "$home_dir")" "$before"
	assert_contains "$choices" writing
	assert_equals "$(cat "$output")" 'No changes made.'
}

# A missing fzf is detected even if the host machine has it installed.
test_select_without_fzf_changes_nothing() {
	# The isolated home for the unavailable picker.
	local home_dir="$TEST_ROOT/select-no-fzf"
	# Command folder containing no fzf and no host command paths.
	local bin_dir="$TEST_ROOT/select-no-fzf-bin"
	# The setup error line.
	local output="$TEST_ROOT/select-no-fzf.txt"
	# The home snapshot before setup.
	local before

	mkdir -p "$bin_dir" "$home_dir"
	ln -s "$TEST_ROOT/bin/bash" "$bin_dir/bash"
	ln -s /usr/bin/dirname "$bin_dir/dirname"
	before=$(snapshot_test_directory "$home_dir")
	if SETUP_TEST_PATH="$bin_dir" run_setup "$home_dir" --select > "$output" 2>&1; then
		fail 'Expected --select to stop without fzf'
	fi

	assert_equals "$(cat "$output")" 'fzf is required for --select; use --include or --exclude instead.'
	assert_equals "$(snapshot_test_directory "$home_dir")" "$before"
}

# Mixing the picker with direct choices fails before touching the home.
test_select_rejects_other_choice_options() {
	# The isolated home for rejected combinations.
	local home_dir="$TEST_ROOT/select-combinations"
	# Setup output for each rejected run.
	local output="$TEST_ROOT/select-combinations.txt"
	# The option checked alongside --select.
	local option
	# The home snapshot before setup.
	local before

	mkdir -p "$home_dir"
	before=$(snapshot_test_directory "$home_dir")
	for option in --exclude --include --include-all; do
		if [ "$option" = --include-all ]; then
			if run_setup "$home_dir" --select "$option" > "$output" 2>&1; then
				fail "Expected --select with $option to fail"
			fi
		else
			if run_setup "$home_dir" --select "$option" writing > "$output" 2>&1; then
				fail "Expected --select with $option to fail"
			fi
		fi
		assert_contains "$output" '--select cannot be combined with --exclude, --include or --include-all'
		assert_equals "$(snapshot_test_directory "$home_dir")" "$before"
	done
}

# Retired selection options fail before setup changes the home.
test_removed_skill_options_are_unknown() {
	# An isolated home for rejected option runs.
	local home_dir="$TEST_ROOT/removed-skill-options"
	# Output from the current rejected option.
	local output="$TEST_ROOT/removed-skill-options.txt"
	# The option currently being checked.
	local option
	# The home snapshot before the rejected runs.
	local before

	mkdir -p "$home_dir"
	before=$(snapshot_test_directory "$home_dir")
	for option in --preset --refresh --yes; do
		if run_setup_target "$home_dir" --both "$option" > "$output" 2>&1; then
			fail "Expected $option to be rejected"
		fi
		assert_contains "$output" "Unknown option: $option"
		assert_equals "$(snapshot_test_directory "$home_dir")" "$before"
	done
}

# Setup leaves a skill folder it did not create in place and says to move it aside.
test_unmanaged_skill_folder_is_skipped() {
	# Isolated home directory for the setup run.
	local home_dir="$TEST_ROOT/unmanaged-included"
	# Output from the setup run.
	local output="$TEST_ROOT/unmanaged-included.txt"
	# The skill folder that setup must leave alone.
	local skill_dir="$home_dir/.agents/skills/accessibility"

	mkdir -p "$skill_dir"
	printf 'keep this content\n' > "$skill_dir/keep.txt"
	run_setup "$home_dir" > "$output"

	assert_dir "$skill_dir"
	assert_file "$skill_dir/keep.txt"
	# Setup prints the path with a literal tilde, so the expected text must not expand it.
	# shellcheck disable=SC2088
	assert_contains "$output" '~/.agents/skills/accessibility: move it aside, then run setup again'
	if compgen -G "$home_dir/.agents/backups/skills/accessibility.bak.*" > /dev/null; then
		fail "Setup backed up an unmanaged skill folder"
	fi
}

# Setup leaves an unrelated skill link alone, including a broken one.
test_unmanaged_skill_link_is_skipped() {
	# The isolated home for the setup run.
	local home_dir="$TEST_ROOT/unmanaged-link"
	# Output from the setup run.
	local output="$TEST_ROOT/unmanaged-link.txt"
	# The selected skill destination occupied by another link.
	local skill_link="$home_dir/.agents/skills/accessibility"
	# The link target outside this checkout.
	local other_target="$home_dir/missing-skill"

	mkdir -p "$home_dir/.agents/skills"
	ln -s "$other_target" "$skill_link"
	run_setup "$home_dir" > "$output"

	if [ ! -L "$skill_link" ]; then
		fail "Setup removed an unmanaged skill link"
	fi
	assert_equals "$(readlink "$skill_link")" "$other_target"
	# Setup prints the path with a literal tilde, so the expected text must not expand it.
	# shellcheck disable=SC2088
	assert_contains "$output" '~/.agents/skills/accessibility: move it aside, then run setup again'
	if compgen -G "$home_dir/.agents/backups/skills/accessibility.bak.*" > /dev/null; then
		fail "Setup backed up an unmanaged skill link"
	fi
}

# Setup removes a broken link into this checkout before installing the skill.
test_broken_repo_skill_link_is_pruned() {
	# The isolated home for the setup run.
	local home_dir="$TEST_ROOT/broken-repo-skill"
	# The selected skill destination with a broken checkout link.
	local skill_link="$home_dir/.agents/skills/accessibility"

	mkdir -p "$home_dir/.agents/skills"
	ln -s "$REPO_DIR/skills/old-stack/missing-accessibility" "$skill_link"
	run_setup "$home_dir" > /dev/null

	assert_dir_link "$skill_link"
	assert_equals "$(readlink "$skill_link")" "$REPO_DIR/skills/accessibility-stack/accessibility"
	if compgen -G "$home_dir/.agents/backups/skills/accessibility.bak.*" > /dev/null; then
		fail "Setup backed up a broken checkout skill link"
	fi
}

test_skip_backup_environment_does_not_bypass_backup() {
	# The isolated home for the backup bypass check.
	local home_dir="$TEST_ROOT/skip-backup-environment"

	create_existing_config "$home_dir"
	# The legacy backup bypass setting that setup must ignore.
	SKIP_BACKUP=1 run_setup "$home_dir" > /dev/null

	assert_timestamped_backup "$home_dir"
}

# Checks that setup stops, reports the error and leaves the user's Codex config
# untouched when the config cannot be moved to its backup.
test_failed_backup_preserves_existing_config() {
	# The isolated home for the failed backup check.
	local home_dir="$TEST_ROOT/backup-failure"
	# The output from the setup run with a failed backup.
	local output="$TEST_ROOT/backup-failure.txt"

	create_existing_config "$home_dir"
	# Makes the mv stub fail the config backup move.
	if SETUP_TEST_FAIL_BACKUP_MOVE=1 run_setup "$home_dir" > "$output" 2>&1; then
		fail "Setup did not fail when the config backup move failed"
	fi

	assert_contains "$output" "backup move failed"
	assert_equals "$(cat "$home_dir/.codex/config.toml")" 'custom_setting = "keep"'
}

# Checks that setup keeps the user's HCOM options, adds the required folders that
# exist and are not listed yet, and changes nothing on a second run.
test_hcom_adds_missing_codex_folders() {
	# Isolated home with every required folder present.
	local home_dir="$TEST_ROOT/hcom-folders"
	# Setup status output.
	local output="$TEST_ROOT/hcom-folders.txt"
	# User options and an existing required folder, with uneven spacing that setup must keep.
	local existing_args="--model codex  --add-dir ~/Dev/Repositories/Configuration/zsh   --add-dir $REPO_DIR"
	# Original arguments followed by the missing required folders.
	local expected_args

	mkdir -p "$home_dir/.Trash" "$home_dir/Library/Caches/org.swift.swiftpm" "$home_dir/Library/org.swift.swiftpm"
	printf '%s\n' "$existing_args" > "$home_dir/hcom-codex-args"
	run_setup "$home_dir" > "$output"

	expected_args="$existing_args --add-dir $home_dir/.agents --add-dir $home_dir/.Trash --add-dir $home_dir/Library/Caches/org.swift.swiftpm --add-dir $home_dir/Library/org.swift.swiftpm"
	assert_equals "$(cat "$home_dir/hcom-codex-args")" "$expected_args"
	assert_equals "$(cat "$home_dir/hcom-writes")" 'write'
	assert_contains "$output" 'relaunch from a fresh terminal'

	run_setup "$home_dir" > "$output"

	assert_equals "$(cat "$home_dir/hcom-codex-args")" "$expected_args"
	assert_equals "$(cat "$home_dir/hcom-writes")" 'write'
	assert_not_contains "$output" 'relaunch from a fresh terminal'
}

# Checks that a tilde path counts as an existing home folder grant.
test_hcom_recognises_tilde_folder() {
	# Isolated home with an existing tilde-form grant.
	local home_dir="$TEST_ROOT/hcom-tilde"
	# HCOM argument using a literal tilde.
	local existing_args='--add-dir ~/.Trash'

	mkdir -p "$home_dir/.Trash"
	printf '%s\n' "$existing_args" > "$home_dir/hcom-codex-args"
	run_setup "$home_dir" > /dev/null

	assert_equals "$(cat "$home_dir/hcom-codex-args")" "$existing_args --add-dir $REPO_DIR --add-dir $home_dir/.agents"
}

# Checks that setup does not add folders absent from the current home.
test_hcom_skips_missing_folders() {
	# Isolated home without the Trash or SwiftPM folders.
	local home_dir="$TEST_ROOT/hcom-missing"

	run_setup "$home_dir" > /dev/null

	assert_equals "$(cat "$home_dir/hcom-codex-args")" "--add-dir $REPO_DIR --add-dir $home_dir/.agents"
}

# Checks that Codex setup reports a missing HCOM command without changing its settings.
test_hcom_absence_skips_codex_folders() {
	# Isolated home for a setup run without HCOM.
	local home_dir="$TEST_ROOT/hcom-absent"
	# Test commands excluding the HCOM stand-in.
	local bin_dir="$TEST_ROOT/no-hcom-bin"
	# Setup status output.
	local output="$TEST_ROOT/hcom-absent.txt"
	# Stub linked into the HCOM-free command directory.
	local command_path

	mkdir -p "$bin_dir"
	for command_path in "$TEST_ROOT/bin/"*; do
		if [ "$(basename "$command_path")" = hcom ]; then
			continue
		fi

		ln -s "$command_path" "$bin_dir/$(basename "$command_path")"
	done

	# The stub command path used for this isolated setup run.
	SETUP_TEST_PATH="$bin_dir:/usr/bin:/bin" run_setup "$home_dir" > "$output"

	assert_contains "$output" '"label": "HCOM", "detail": "not installed"'
	assert_not_exists "$home_dir/hcom-codex-args"
}

# Checks that an HCOM read failure is reported while the rest of setup finishes.
test_hcom_read_failure_does_not_stop_setup() {
	# Isolated home with a failing HCOM read.
	local home_dir="$TEST_ROOT/hcom-read-failure"
	# Setup output containing the warning and completion row.
	local output="$TEST_ROOT/hcom-read-failure.txt"

	mkdir -p "$home_dir"
	: > "$home_dir/hcom-fail-read"
	run_setup "$home_dir" > "$output"

	assert_contains "$output" 'could not read Codex arguments'
	assert_contains "$output" '"label": "Done."'
	assert_not_exists "$home_dir/hcom-writes"
}

# Checks that an HCOM write failure is reported while the rest of setup finishes.
test_hcom_write_failure_does_not_stop_setup() {
	# Isolated home with a failing HCOM write.
	local home_dir="$TEST_ROOT/hcom-write-failure"
	# Setup output containing the warning and completion row.
	local output="$TEST_ROOT/hcom-write-failure.txt"

	mkdir -p "$home_dir"
	: > "$home_dir/hcom-fail-write"
	run_setup "$home_dir" > "$output"

	assert_contains "$output" 'could not update Codex arguments'
	assert_contains "$output" '"label": "Done."'
	assert_not_exists "$home_dir/hcom-codex-args"
}

# Runs the cases side by side, up to one per CPU core, then prints each result
# in call order. A failed case shows its exit status, or the signal that killed
# it when the status is above 128, followed by the last 20 lines of its log.
# Returns 1 if any case failed.
run_setup_cases() {
	# The cases, in the order that they start and their results are reported.
	# The slowest cases come first, so they are not still running alone after
	# every other case has finished.
	local -a cases=(
		test_trash_wrapper_links_once_for_each_mode
		test_nothing_to_change_exits_cleanly
		test_personal_skill_exclusions
		test_skill_choice_options_apply
		test_skill_choices_keep_symlink
		test_skill_choices_reject_directory
		test_claude_skill_choices_apply
		test_invalid_skill_choices_change_nothing
		test_select_saves_choices_and_group
		test_select_cancel_changes_nothing
		test_select_without_fzf_changes_nothing
		test_select_rejects_other_choice_options
		test_help_hides_backup_bypass
		test_no_options_detects_claude_command
		test_no_options_detects_codex_command
		test_no_options_detects_both_commands
		test_no_options_detects_config_folder
		test_no_options_detects_custom_claude_folder
		test_no_options_requires_an_installed_agent
		test_target_options_override_detection
		test_public_backup_bypass_is_rejected
		test_status_option_is_rejected_without_changes
		test_setup_does_not_regenerate_repository_output
		test_existing_doc_paths_is_preserved
		test_setup_skips_helpers_without_uv
		test_setup_skips_helpers_without_checkout
		test_preflight_accepts_installed_commands_without_installer
		test_preflight_checks_only_codex_commands
		test_codex_skips_one_helper_without_uv
		test_missing_doc_paths_is_installed
		test_codex_installs_missing_doc_paths
		test_non_terminal_setup_applies
		test_global_cli_style_install_with_bun
		test_global_cli_style_install_with_npm
		test_global_cli_style_install_not_on_path
		test_global_cli_style_override_skips_install
		test_missing_cli_style_and_package_manager
		test_config_replacement_creates_timestamped_backup
		test_user_config_is_rewritten_once
		test_hook_file_is_replaced_with_managed_link
		test_trash_wrapper_backs_up_existing_file
		test_trash_wrapper_preserves_symlinked_bin_directory
		test_stale_repo_link_has_no_backup
		test_stale_claude_hook_link_is_removed
		test_permission_profile_keeps_roots_and_drops_git_config_rule
		test_skills_are_installed_and_editable
		test_removed_skill_options_are_unknown
		test_unmanaged_skill_folder_is_skipped
		test_unmanaged_skill_link_is_skipped
		test_broken_repo_skill_link_is_pruned
		test_skip_backup_environment_does_not_bypass_backup
		test_failed_backup_preserves_existing_config
		test_hcom_adds_missing_codex_folders
		test_hcom_recognises_tilde_folder
		test_hcom_skips_missing_folders
		test_hcom_absence_skips_codex_folders
		test_hcom_read_failure_does_not_stop_setup
		test_hcom_write_failure_does_not_stop_setup
	)
	# The process ID and result for each case, indexed in call order.
	local -a case_pids=() case_status=()
	# The number of cases allowed to run at once.
	local max_running_cases
	# The next case to start and the case that has just finished.
	local index finished_index
	# The number of cases currently running.
	local running_cases=0
	# The signal number and name inferred from a status above 128.
	local signal_number signal_name
	# Whether any case failed.
	local failed=0

	max_running_cases=$(getconf _NPROCESSORS_ONLN 2>/dev/null || true)
	# Some sandboxes hide the CPU count. The limit only affects speed, so a
	# modest default keeps the suite runnable there.
	if ! [[ "$max_running_cases" =~ ^[1-9][0-9]*$ ]]; then
		max_running_cases=4
	fi
	if (( max_running_cases > ${#cases[@]} )); then
		max_running_cases=${#cases[@]}
	fi

	mkdir -p "$TEST_ROOT/case-logs"
	create_command_stubs "$TEST_ROOT/bin"
	create_fzf_stub "$TEST_ROOT/bin"
	# Each case writes its index to this pipe when it finishes, so the runner can
	# start the next case straight away. The macOS default Bash 3.2 has no wait -n.
	mkfifo "$TEST_ROOT/case-finished"
	exec 3<> "$TEST_ROOT/case-finished"
	# Start each case in its own process group so cleanup can stop everything
	# the case started.
	set -m
	index=0
	while (( index < ${#cases[@]} || running_cases > 0 )); do
		if (( index < ${#cases[@]} && running_cases < max_running_cases )); then
			# The case reads from /dev/null because, with process groups on, Bash no
			# longer gives background cases empty input, so a case that read the
			# terminal would stop and hang the suite.
			(
				# Report completion even when an assertion exits the case early. A case
				# must not set its own EXIT trap, because that would replace this one and
				# the runner would wait forever.
				trap 'printf "%s\n" "$index" >&3' EXIT
				"${cases[index]}"
			) < /dev/null > "$TEST_ROOT/case-logs/${cases[index]}.log" 2>&1 &
			case_pids[index]=$!
			running_cases=$((running_cases + 1))
			index=$((index + 1))
		else
			IFS= read -r finished_index <&3
			if wait "${case_pids[finished_index]}"; then
				case_status[finished_index]=0
			else
				case_status[finished_index]=$?
			fi
			running_cases=$((running_cases - 1))
		fi
	done
	exec 3>&-

	for index in "${!cases[@]}"; do
		if [ "${case_status[index]}" -eq 0 ]; then
			printf '✓ %s\n' "${cases[index]}"
		else
			if (( case_status[index] > 128 )); then
				signal_number=$((case_status[index] - 128))
				signal_name=$(kill -l "$signal_number" 2>/dev/null || true)
				printf '✗ %s (killed by signal %s [%s])\n' "${cases[index]}" "${signal_name:-$signal_number}" "$signal_number"
			else
				printf '✗ %s (exit status %s)\n' "${cases[index]}" "${case_status[index]}"
			fi
			tail -n 20 "$TEST_ROOT/case-logs/${cases[index]}.log"
			failed=1
		fi
	done

	if [ "$failed" -eq 0 ]; then
		printf '✓ setup backup tests passed\n'
	fi
	return "$failed"
}

run_setup_cases
