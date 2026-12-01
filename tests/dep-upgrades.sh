#!/usr/bin/env bash
# Checks dependency upgrade tasks against stand-in ncu and progress commands.

set -euo pipefail

# The folder containing this test.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
# The checkout under test.
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
# Scratch project and command stubs for this test.
TEST_ROOT=$(mktemp -d)
# shellcheck source=SCRIPTDIR/lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"
# The PATH for the command, with stand-in commands found first.
TEST_PATH="$TEST_ROOT/bin:$PATH"

trap cleanup EXIT

# Runs the command from one scratch project with stand-in commands on PATH.
#
# @param  {string}  project_dir
#     The project directory to inspect.
run_dep_upgrades() {
	# The project directory to inspect.
	local project_dir="$1"
	shift
	(cd "$project_dir" && PATH="$TEST_PATH" python3 "$REPO_DIR/scripts/dep-upgrades.py" "$@")
}

mkdir -p "$TEST_ROOT/bin" "$TEST_ROOT/project"

# A stand-in ncu that prints the list in NCU_OUTPUT, or fails when NCU_FAILURE exists.
cat > "$TEST_ROOT/bin/ncu" <<'SH'
#!/usr/bin/env bash
# Prints a supplied upgrade list and a warning on every invocation.
printf 'ncu %s\n' "$*" >> "$NCU_LOG"
printf 'npm-check-updates update check failed\n' >&2
if [[ "$1" != --jsonUpgraded ]]; then
	exit 2
fi
if [[ -f "$NCU_FAILURE" ]]; then
	exit 1
fi
cat "$NCU_OUTPUT"
SH
chmod +x "$TEST_ROOT/bin/ncu"

# A stand-in progress command with a small persistent task and chunk list.
cat > "$TEST_ROOT/bin/progress" <<'PY'
#!/usr/bin/env python3
"""Record progress calls and return a small queue for the shell test."""

import json
import os
import sys
from pathlib import Path

arguments = sys.argv[1:]
Path(os.environ["PROGRESS_LOG"]).open("a", encoding="utf-8").write(" ".join(arguments) + "\n")
state_path = Path(os.environ["PROGRESS_STATE"])
state = json.loads(state_path.read_text(encoding="utf-8"))

if os.environ.get("PROGRESS_ERROR"):
	response = {"ok": False, "error": {"code": os.environ["PROGRESS_ERROR"], "message": "test error"}}
	print(json.dumps(response))
	sys.exit(1)

def option(name):
	"""Read the value after one command option."""
	return arguments[arguments.index(name) + 1]

if arguments[:1] == ["next"]:
	data = {"task": state.get("next")}
elif arguments[:3] == ["task", "list", "--all"]:
	data = {"items": state["tasks"]}
elif arguments[:2] == ["task", "add"]:
	task = {"id": f"task-{len(state['tasks']) + 1}", "slug": option("--slug"), "title": option("--title"), "status": "ready"}
	state["tasks"].append(task)
	data = task
elif arguments[:2] == ["task", "move"]:
	if os.environ.get("PROGRESS_FAIL_MOVE"):
		print(json.dumps({"ok": False, "error": {"code": "move-failed", "message": "test move failure"}}))
		sys.exit(1)
	state["moves"].append(arguments[2:-1])
	data = {"id": arguments[2]}
elif arguments[:2] == ["chunk", "list"]:
	data = {"items": state["chunks"]}
elif arguments[:2] == ["chunk", "add"]:
	chunk = {"title": option("--title"), "description": option("--description"), "status": "ready"}
	state["chunks"].append(chunk)
	data = {"id": f"chunk-{len(state['chunks'])}"}
else:
	raise SystemExit(f"unexpected progress call: {arguments}")

state_path.write_text(json.dumps(state), encoding="utf-8")
print(json.dumps({"ok": True, "data": data}))
PY
chmod +x "$TEST_ROOT/bin/progress"

PROGRESS_STATE="$TEST_ROOT/progress.json"
PROGRESS_LOG="$TEST_ROOT/progress.log"
export PROGRESS_STATE PROGRESS_LOG
printf '{"tasks": [], "chunks": [], "moves": [], "next": null}\n' > "$PROGRESS_STATE"

# A project covering each kind of range: kept, patch-only, alias and can't-compare.
cat > "$TEST_ROOT/project/package.json" <<'JSON'
{
  "packageManager": "pnpm@8.0.0",
  "dependencies": {
    "@lewishowles/cli-style": "^0.19.0",
    "vite": "^8.3.8000",
    "alias-pkg": "npm:lodash@^4.17.0",
    "scoped-alias": "npm:@scope/real@~1.2.0",
    "prerelease": "^1.2.3-beta.1",
    "prerelease-major": "^1.2.3-beta.1",
    "changed-alias": "npm:lodash@^4.17.0",
    "zero-patch": "^0.1.0",
    "file-pkg": "file:../local",
    "compound": ">=1.2 <2"
  },
  "devDependencies": {
    "typescript": "~6.0.0",
    "minor-only": "1.2",
    "major-only": "1"
  },
  "optionalDependencies": {
    "optional": "=2.1.0",
    "tagged": "latest"
  }
}
JSON

# The ranges ncu would propose for that project.
cat > "$TEST_ROOT/ncu.json" <<'JSON'
{
  "@lewishowles/cli-style": "^0.20.0",
  "vite": "^8.3.8001",
  "alias-pkg": "npm:lodash@^4.18.1",
  "scoped-alias": "npm:@scope/real@~2.0.0",
  "prerelease": "^1.2.4-rc.1",
  "prerelease-major": "^2.0.0-beta.3",
  "changed-alias": "npm:lodash-es@^4.18.0",
  "zero-patch": "^0.1.1",
  "file-pkg": "^1.0.0",
  "compound": "^2.0.0",
  "typescript": "~7.0.2",
  "minor-only": "1.3",
  "major-only": "2",
  "optional": "v2.2.0",
  "tagged": "^1.0.0",
  "unknown-pkg": "^1.0.0",
  "pnpm": "12.25.1"
}
JSON

# The upgrade list supplied to the stand-in ncu.
NCU_OUTPUT="$TEST_ROOT/ncu.json"
# A marker that makes the stand-in ncu fail.
NCU_FAILURE="$TEST_ROOT/ncu-failure"
NCU_LOG="$TEST_ROOT/ncu.log"
export NCU_OUTPUT NCU_FAILURE NCU_LOG
cp "$NCU_OUTPUT" "$TEST_ROOT/ncu-full.json"

# The command output from the scratch project.
output=$(run_dep_upgrades "$TEST_ROOT/project" --dry-run 2> "$TEST_ROOT/stderr")
today=$(date +%F)
cat > "$TEST_ROOT/expected" <<TEXT
changed-alias: skipped, can't compare (npm:lodash@^4.17.0 to npm:lodash-es@^4.18.0)
file-pkg: skipped, can't compare (file:../local to ^1.0.0)
compound: skipped, can't compare (>=1.2 <2 to ^2.0.0)
tagged: skipped, can't compare (latest to ^1.0.0)
unknown-pkg: skipped, can't compare (not in package.json)
Would create task: Adopt dependency upgrades (dependency-upgrades-$today)
Would add chunk: Upgrade @lewishowles/cli-style from 0.19.0 to 0.20.0
Would add chunk: Upgrade alias-pkg from 4.17.0 to 4.18.1
Would add chunk: Upgrade scoped-alias from 1.2.0 to 2.0.0
Would add chunk: Upgrade prerelease-major from 1.2.3-beta.1 to 2.0.0-beta.3
Would add chunk: Upgrade zero-patch from 0.1.0 to 0.1.1
Would add chunk: Upgrade typescript from 6.0.0 to 7.0.2
Would add chunk: Upgrade minor-only from 1.2 to 1.3
Would add chunk: Upgrade major-only from 1 to 2
Would add chunk: Upgrade optional from 2.1.0 to 2.2.0
TEXT
if [[ "$output" != "$(cat "$TEST_ROOT/expected")" ]]; then
	fail "Unexpected dry-run selection: $output"
fi
if grep -E -q 'task add|chunk add|task move' "$PROGRESS_LOG"; then
	fail 'Dry run wrote to progress.'
fi
if [[ -s "$TEST_ROOT/stderr" ]]; then
	fail 'Successful ncu warnings reached stderr.'
fi

# Empty upgrade output explains that there is nothing to queue.
printf '{}\n' > "$NCU_OUTPUT"
output=$(run_dep_upgrades "$TEST_ROOT/project" 2> "$TEST_ROOT/stderr")
if [[ "$output" != 'No dependency upgrades need a task.' || -s "$TEST_ROOT/stderr" ]]; then
	fail 'An empty upgrade list did not explain that there is nothing to do.'
fi

# Successful ncu output must still be a JSON upgrade list.
printf 'not JSON\n' > "$TEST_ROOT/ncu-text"
NCU_OUTPUT="$TEST_ROOT/ncu-text"
if run_dep_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'Non-JSON ncu output succeeded.'
fi
if ! grep -F -q 'ncu returned an unexpected upgrade list.' "$TEST_ROOT/stderr"; then
	fail 'Non-JSON ncu output did not produce the expected error.'
fi
NCU_OUTPUT="$TEST_ROOT/ncu-full.json"

# A new task goes after the current next task, then a re-run skips covered chunks.
printf '{"tasks": [{"id": "next-task", "slug": "next-task", "title": "Next task", "status": "ready"}], "chunks": [], "moves": [], "next": {"id": "next-task"}}\n' > "$PROGRESS_STATE"
run_dep_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q 'task move task-2 --after next-task --json' "$PROGRESS_LOG"; then
	fail 'The upgrade task was not placed after the next task.'
fi
if ! grep -F -q -- '--file package.json' "$PROGRESS_LOG"; then
	fail 'The upgrade task did not name package.json.'
fi
if ! grep -F -q 'Load the dependency-upgrade skill.' "$PROGRESS_LOG"; then
	fail 'The chunk did not name the upgrade skill.'
fi
if ! grep -F -q 'Bump typescript from 6.0.0 to 7.0.2' "$PROGRESS_LOG"; then
	fail 'A regular package description included an alias name.'
fi
if ! grep -F -q 'Upgrade alias-pkg from 4.17.0 to 4.18.1' "$PROGRESS_LOG" || ! grep -F -q 'Bump alias-pkg (lodash) from 4.17.0 to 4.18.1' "$PROGRESS_LOG"; then
	fail 'An npm alias lost its versions or real package name.'
fi
if ! grep -F -q 'Upgrade scoped-alias from 1.2.0 to 2.0.0' "$PROGRESS_LOG" || ! grep -F -q 'Bump scoped-alias (@scope/real) from 1.2.0 to 2.0.0' "$PROGRESS_LOG"; then
	fail 'A scoped npm alias lost its versions or real package name.'
fi
run_dep_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q 'Every dependency upgrade is already covered.' "$TEST_ROOT/stdout"; then
	fail 'A re-run did not skip covered packages.'
fi

# A failed move names the created task and the command needed to place it.
printf '{"tasks": [{"id": "next-task", "slug": "next-task", "title": "Next task", "status": "ready"}], "chunks": [], "moves": [], "next": {"id": "next-task"}}\n' > "$PROGRESS_STATE"
PROGRESS_FAIL_MOVE=1
export PROGRESS_FAIL_MOVE
: > "$PROGRESS_LOG"
if run_dep_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A failed task move succeeded.'
fi
unset PROGRESS_FAIL_MOVE
if ! grep -F -q 'Created upgrade task task-2, but could not place it. Run progress task move task-2 --after next-task.' "$TEST_ROOT/stderr"; then
	fail 'A failed task move did not give the repair command.'
fi
if grep -F -q 'chunk add' "$PROGRESS_LOG"; then
	fail 'A failed task move added chunks before the task was placed.'
fi

# An open task keeps done chunks and adds only newly uncovered packages.
cat > "$PROGRESS_STATE" <<'JSON'
{"tasks": [{"id": "upgrade-task", "slug": "dependency-upgrades-2026-12-01", "title": "Adopt dependency upgrades", "status": "ready"}], "chunks": [{"title": "Upgrade @lewishowles/cli-style from 0.19.0 to 0.20.0", "description": "Already reviewed", "status": "done"}], "moves": [], "next": null}
JSON
printf '{"@lewishowles/cli-style": "^0.20.0", "typescript": "~7.0.2"}\n' > "$TEST_ROOT/ncu-partial.json"
NCU_OUTPUT="$TEST_ROOT/ncu-partial.json"
: > "$PROGRESS_LOG"
run_dep_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q '@lewishowles/cli-style: already covered by the upgrade task.' "$TEST_ROOT/stdout" || ! grep -F -q 'Adding chunk: Upgrade typescript from 6.0.0 to 7.0.2' "$TEST_ROOT/stdout"; then
	fail 'An open task did not distinguish covered and new packages.'
fi
if grep -E -q 'task add|task move|chunk add.*Upgrade @lewishowles/cli-style' "$PROGRESS_LOG" || [[ $(grep -c 'chunk add' "$PROGRESS_LOG") != 1 ]]; then
	fail 'An open task wrote more than the uncovered chunk.'
fi
NCU_OUTPUT="$TEST_ROOT/ncu-full.json"

# An empty queue gives the new task position one without a move.
printf '{"tasks": [], "chunks": [], "moves": [], "next": null}\n' > "$PROGRESS_STATE"
run_dep_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q -- '--position 1 --json' "$PROGRESS_LOG"; then
	fail 'An empty queue did not put the new task first.'
fi

# A completed upgrade task does not prevent a fresh task at position one.
printf '{"tasks": [{"id": "done-task", "slug": "dependency-upgrades-2026-12-01", "title": "Adopt dependency upgrades", "status": "done"}], "chunks": [], "moves": [], "next": null}\n' > "$PROGRESS_STATE"
: > "$PROGRESS_LOG"
run_dep_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q -- '--position 1 --json' "$PROGRESS_LOG" || grep -F -q 'task move' "$PROGRESS_LOG"; then
	fail 'A completed upgrade task prevented a new task at the top of the queue.'
fi

# A missing progress project is reported before ncu runs.
PROGRESS_ERROR=not-a-project
export PROGRESS_ERROR
: > "$PROGRESS_LOG"
: > "$NCU_LOG"
if run_dep_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A directory outside Git succeeded.'
fi
if ! grep -F -q 'not inside a Git project' "$TEST_ROOT/stderr"; then
	fail 'A directory outside Git did not explain the error.'
fi
if [[ -s "$NCU_LOG" ]] || grep -E -q 'task add|task move|chunk add' "$PROGRESS_LOG"; then
	fail 'A directory outside Git ran ncu or wrote progress records.'
fi
unset PROGRESS_ERROR

# Progress project errors stop before ncu or any progress writes.
PROGRESS_ERROR=uninitialised-project
export PROGRESS_ERROR
: > "$PROGRESS_LOG"
: > "$NCU_LOG"
if run_dep_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'An uninitialised progress project succeeded.'
fi
if ! grep -F -q 'not been initialised in progress. Run progress project init.' "$TEST_ROOT/stderr"; then
	fail 'An uninitialised progress project did not explain the error.'
fi
if [[ -s "$NCU_LOG" ]] || grep -E -q 'task add|task move|chunk add' "$PROGRESS_LOG"; then
	fail 'An uninitialised progress project ran ncu or wrote progress records.'
fi
unset PROGRESS_ERROR

# A missing ncu command explains how to install it without writing progress records.
mkdir -p "$TEST_ROOT/no-ncu"
ln -s "$(command -v python3)" "$TEST_ROOT/no-ncu/python3"
ln -s "$TEST_ROOT/bin/progress" "$TEST_ROOT/no-ncu/progress"
saved_test_path="$TEST_PATH"
TEST_PATH="$TEST_ROOT/no-ncu"
: > "$PROGRESS_LOG"
if run_dep_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A missing ncu command succeeded.'
fi
TEST_PATH="$saved_test_path"
if ! grep -F -q 'ncu was not found. Install it with npm install -g npm-check-updates.' "$TEST_ROOT/stderr"; then
	fail 'A missing ncu command did not explain how to install it.'
fi
if grep -E -q 'task add|task move|chunk add' "$PROGRESS_LOG"; then
	fail 'A missing ncu command wrote progress records.'
fi

# A failing ncu command should expose its warning and fail.
touch "$NCU_FAILURE"
if run_dep_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A failing ncu command succeeded.'
fi
if ! grep -F -q 'npm-check-updates update check failed' "$TEST_ROOT/stderr"; then
	fail 'A failing ncu command hid stderr.'
fi

# A project without a manifest should fail before running ncu.
mkdir -p "$TEST_ROOT/empty"
if run_dep_upgrades "$TEST_ROOT/empty" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A project without package.json succeeded.'
fi
if ! grep -F -q 'package.json was not found in the current directory.' "$TEST_ROOT/stderr"; then
	fail 'A missing package.json did not produce the expected error.'
fi

printf 'Dependency upgrade selection passed.\n'
