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
run_dependency_upgrades() {
	# The project directory to inspect.
	local project_dir="$1"
	shift
	(cd "$project_dir" && PATH="$TEST_PATH" python3 "$REPO_DIR/scripts/dependency-upgrades.py" "$@")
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
	data = {} if os.environ.get("PROGRESS_BAD_NEXT") else {"task": state.get("next")}
elif arguments[:3] == ["task", "list", "--all"]:
	data = {"items": state["tasks"] if not os.environ.get("PROGRESS_BAD_ITEMS") else None}
elif arguments[:2] == ["task", "add"]:
	if os.environ.get("PROGRESS_FAIL_ADD"):
		print(json.dumps({"ok": False, "error": {"code": "add-failed", "message": "test placement failure"}}))
		sys.exit(1)
	release_id = option("--release") if "--release" in arguments else None
	position = int(option("--position"))
	for current in state["tasks"]:
		if current["release_id"] == release_id and current["position"] >= position:
			current["position"] += 1
	# The new task, with an ID in the same form progress uses.
	task = {"id": f"tsk_created_{len(state['tasks']) + 1}", "slug": option("--slug"), "title": option("--title"), "status": "ready", "position": position, "release_id": release_id}
	state["tasks"].append(task)
	data = task
elif arguments[:2] == ["chunk", "list"]:
	data = {"items": [chunk for chunk in state["chunks"] if chunk["task_id"] == arguments[2]]}
elif arguments[:2] == ["chunk", "add"]:
	task_id = option("--task")
	if not any(task["id"] == task_id for task in state["tasks"]):
		print(json.dumps({"ok": False, "error": {"code": "wrong-task", "message": "chunk target does not exist"}}))
		sys.exit(1)
	if os.environ.get("PROGRESS_FAIL_CHUNK_TITLE") == option("--title") and not Path(os.environ["PROGRESS_FAIL_CHUNK_MARKER"]).exists():
		Path(os.environ["PROGRESS_FAIL_CHUNK_MARKER"]).touch()
		print(json.dumps({"ok": False, "error": {"code": "chunk-failed", "message": "test chunk failure"}}))
		sys.exit(1)
	chunk = {"task_id": task_id, "title": option("--title"), "description": option("--description"), "status": "ready"}
	state["chunks"].append(chunk)
	data = {"id": f"chunk-{len(state['chunks'])}"}
else:
	raise SystemExit(f"unexpected progress call: {arguments}")

state_path.write_text(json.dumps(state), encoding="utf-8")
print(json.dumps({"ok": True, "data": data}))
if os.environ.get("PROGRESS_NONZERO_OK"):
	sys.exit(9)
PY
chmod +x "$TEST_ROOT/bin/progress"

PROGRESS_STATE="$TEST_ROOT/progress.json"
PROGRESS_LOG="$TEST_ROOT/progress.log"
export PROGRESS_STATE PROGRESS_LOG
printf '{"tasks": [], "chunks": [], "next": null}\n' > "$PROGRESS_STATE"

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
cp "$TEST_ROOT/project/package.json" "$TEST_ROOT/package-original.json"

# The command output from the scratch project.
output=$(run_dependency_upgrades "$TEST_ROOT/project" --dry-run 2> "$TEST_ROOT/stderr")
today=$(date +%F)
cat > "$TEST_ROOT/expected" <<TEXT
changed-alias: skipped, can't compare (npm:lodash@^4.17.0 to npm:lodash-es@^4.18.0)
file-pkg: skipped, can't compare (file:../local to ^1.0.0)
compound: skipped, can't compare (>=1.2 <2 to ^2.0.0)
tagged: skipped, can't compare (latest to ^1.0.0)
unknown-pkg: skipped, can't compare (not in package.json)
Would create task: Adopt dependency upgrades (dependency-upgrades-$today)
Would place task first in the queue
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
output=$(run_dependency_upgrades "$TEST_ROOT/project" 2> "$TEST_ROOT/stderr")
if [[ "$output" != 'No dependency upgrades need a task.' || -s "$TEST_ROOT/stderr" ]]; then
	fail 'An empty upgrade list did not explain that there is nothing to do.'
fi
if grep -E -q 'task add|task move|chunk add' "$PROGRESS_LOG"; then
	fail 'An empty upgrade list wrote progress records.'
fi

# Successful ncu output must still be a JSON upgrade list.
printf 'not JSON\n' > "$TEST_ROOT/ncu-text"
NCU_OUTPUT="$TEST_ROOT/ncu-text"
if run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'Non-JSON ncu output succeeded.'
fi
if ! grep -F -q 'ncu returned an unexpected upgrade list.' "$TEST_ROOT/stderr"; then
	fail 'Non-JSON ncu output did not produce the expected error.'
fi
NCU_OUTPUT="$TEST_ROOT/ncu-full.json"

# A new task goes after the current next task, then a re-run skips covered chunks.
printf '{"tasks": [{"id": "next-task", "slug": "next-task", "title": "Next task", "status": "ready", "position": 1, "release_id": null}], "chunks": [], "next": {"id": "next-task"}}\n' > "$PROGRESS_STATE"
: > "$PROGRESS_LOG"
output=$(run_dependency_upgrades "$TEST_ROOT/project" --dry-run 2> "$TEST_ROOT/stderr")
if ! grep -F -q 'Would place task after: Next task' <<< "$output"; then
	fail 'A dry run did not show the next task it would follow.'
fi
if grep -E -q 'task add|task move|chunk add' "$PROGRESS_LOG"; then
	fail 'A dry run with a next task wrote progress records.'
fi
run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
# A new task's ID is printed after its title and before its chunks.
cat > "$TEST_ROOT/expected" <<TEXT
changed-alias: skipped, can't compare (npm:lodash@^4.17.0 to npm:lodash-es@^4.18.0)
file-pkg: skipped, can't compare (file:../local to ^1.0.0)
compound: skipped, can't compare (>=1.2 <2 to ^2.0.0)
tagged: skipped, can't compare (latest to ^1.0.0)
unknown-pkg: skipped, can't compare (not in package.json)
Creating task: Adopt dependency upgrades (dependency-upgrades-$today)
Created task ID: tsk_created_2
Added chunk: Upgrade @lewishowles/cli-style from 0.19.0 to 0.20.0
Added chunk: Upgrade alias-pkg from 4.17.0 to 4.18.1
Added chunk: Upgrade scoped-alias from 1.2.0 to 2.0.0
Added chunk: Upgrade prerelease-major from 1.2.3-beta.1 to 2.0.0-beta.3
Added chunk: Upgrade zero-patch from 0.1.0 to 0.1.1
Added chunk: Upgrade typescript from 6.0.0 to 7.0.2
Added chunk: Upgrade minor-only from 1.2 to 1.3
Added chunk: Upgrade major-only from 1 to 2
Added chunk: Upgrade optional from 2.1.0 to 2.2.0
TEXT
if ! cmp -s "$TEST_ROOT/stdout" "$TEST_ROOT/expected"; then
	fail 'Creating a task did not print its title, ID and chunks in order.'
fi
if ! grep -F -q -- '--position 2 --json' "$PROGRESS_LOG" || grep -F -q 'task move' "$PROGRESS_LOG"; then
	fail 'The upgrade task was not placed after the next task.'
fi
if ! grep -F -q -- '--file package.json' "$PROGRESS_LOG"; then
	fail 'The upgrade task did not name package.json.'
fi
if ! grep -F -q 'Load the dependency-upgrades skill.' "$PROGRESS_LOG"; then
	fail 'The chunk did not name the upgrade skill.'
fi
if ! grep -F -q 'assess every new or improved item for a place it could help' "$PROGRESS_LOG"; then
	fail 'The chunk did not ask about new opportunities.'
fi
if ! grep -F -q 'where every new or improved item could help or why it cannot' "$PROGRESS_LOG"; then
	fail 'The review question did not check the opportunity report.'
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
run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q 'Every dependency upgrade is already covered.' "$TEST_ROOT/stdout"; then
	fail 'A re-run did not skip covered packages.'
fi
if ! cmp -s "$TEST_ROOT/project/package.json" "$TEST_ROOT/package-original.json"; then
	fail 'The command changed package.json.'
fi

# A failed placement keeps the original error and a rerun can create the task.
printf '{"tasks": [{"id": "next-task", "slug": "next-task", "title": "Next task", "status": "ready", "position": 1, "release_id": null}], "chunks": [], "next": {"id": "next-task"}}\n' > "$PROGRESS_STATE"
PROGRESS_FAIL_ADD=1
export PROGRESS_FAIL_ADD
: > "$PROGRESS_LOG"
if run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A failed task placement succeeded.'
else
	exit_code=$?
fi
unset PROGRESS_FAIL_ADD
if [[ "$exit_code" != 1 ]] || ! grep -F -q 'test placement failure' "$TEST_ROOT/stderr" || ! grep -F -q 'Rerun this command to try again.' "$TEST_ROOT/stderr"; then
	fail 'A failed task placement did not give the original error and recovery command.'
fi
if grep -F -q 'chunk add' "$PROGRESS_LOG"; then
	fail 'A failed task placement added chunks.'
fi
run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q -- '--position 2 --json' "$PROGRESS_LOG"; then
	fail 'A rerun did not place the task after the next task.'
fi

# An open task keeps done chunks and adds only newly uncovered packages.
cat > "$PROGRESS_STATE" <<'JSON'
{"tasks": [{"id": "upgrade-task", "slug": "dependency-upgrades-2026-12-01", "title": "Adopt dependency upgrades", "status": "ready", "position": 1, "release_id": null}], "chunks": [{"task_id": "upgrade-task", "title": "Upgrade @lewishowles/cli-style from 0.19.0 to 0.20.0", "description": "Already reviewed", "status": "done"}], "next": null}
JSON
printf '{"@lewishowles/cli-style": "^0.20.0", "typescript": "~7.0.2"}\n' > "$TEST_ROOT/ncu-partial.json"
NCU_OUTPUT="$TEST_ROOT/ncu-partial.json"
: > "$PROGRESS_LOG"
output=$(run_dependency_upgrades "$TEST_ROOT/project" --dry-run 2> "$TEST_ROOT/stderr")
if ! grep -F -q '@lewishowles/cli-style: skipped because the open upgrade task already has a chunk for this package.' <<< "$output" || ! grep -F -q 'Would extend task: Adopt dependency upgrades' <<< "$output" || ! grep -F -q 'Would add chunk: Upgrade typescript from 6.0.0 to 7.0.2' <<< "$output"; then
	fail 'A dry run against an open upgrade task did not show skipped and new packages.'
fi
if grep -E -q 'task add|task move|chunk add' "$PROGRESS_LOG"; then
	fail 'A dry run against an open upgrade task wrote progress records.'
fi
run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q '@lewishowles/cli-style: skipped because the open upgrade task already has a chunk for this package.' "$TEST_ROOT/stdout" || ! grep -F -q 'Added chunk: Upgrade typescript from 6.0.0 to 7.0.2' "$TEST_ROOT/stdout"; then
	fail 'An open task did not distinguish covered and new packages.'
fi
if grep -E -q 'task add|task move|chunk add.*Upgrade @lewishowles/cli-style' "$PROGRESS_LOG" || [[ $(grep -c 'chunk add' "$PROGRESS_LOG") != 1 ]]; then
	fail 'An open task wrote more than the uncovered chunk.'
fi
NCU_OUTPUT="$TEST_ROOT/ncu-full.json"

# An empty queue gives the new task position one without a move.
printf '{"tasks": [], "chunks": [], "next": null}\n' > "$PROGRESS_STATE"
run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q -- '--position 1 --json' "$PROGRESS_LOG"; then
	fail 'An empty queue did not put the new task first.'
fi

# A completed upgrade task does not prevent a fresh task at position one.
cat > "$PROGRESS_STATE" <<JSON
{"tasks": [{"id": "done-task", "slug": "dependency-upgrades-$today", "title": "Adopt dependency upgrades", "status": "done", "position": 1, "release_id": null}], "chunks": [], "next": null}
JSON
: > "$PROGRESS_LOG"
run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q -- '--position 1 --json' "$PROGRESS_LOG" || grep -F -q 'task move' "$PROGRESS_LOG"; then
	fail 'A completed upgrade task prevented a new task at the top of the queue.'
fi
if ! grep -F -q -- "--slug dependency-upgrades-$today-2" "$PROGRESS_LOG"; then
	fail 'A completed upgrade task did not get a unique slug.'
fi

# A chunk failure reports only successful writes, and a rerun fills the gap.
printf '{"tasks": [], "chunks": [], "next": null}\n' > "$PROGRESS_STATE"
printf '{"@lewishowles/cli-style": "^0.20.0", "typescript": "~7.0.2"}\n' > "$TEST_ROOT/ncu-partial.json"
NCU_OUTPUT="$TEST_ROOT/ncu-partial.json"
PROGRESS_FAIL_CHUNK_TITLE='Upgrade typescript from 6.0.0 to 7.0.2'
PROGRESS_FAIL_CHUNK_MARKER="$TEST_ROOT/chunk-failed-once"
export PROGRESS_FAIL_CHUNK_TITLE PROGRESS_FAIL_CHUNK_MARKER
: > "$PROGRESS_LOG"
if run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A failed chunk write succeeded.'
else
	exit_code=$?
fi
if [[ "$exit_code" != 1 ]] || ! grep -F -q 'Added chunk: Upgrade @lewishowles/cli-style' "$TEST_ROOT/stdout" || grep -F -q 'Added chunk: Upgrade typescript' "$TEST_ROOT/stdout"; then
	fail 'A failed chunk write reported the wrong completed chunks.'
fi
if ! grep -F -q 'Could not add chunk for typescript: test chunk failure. Rerun this command to add the remaining uncovered packages.' "$TEST_ROOT/stderr"; then
	fail 'A failed chunk write did not name the package and recovery action.'
fi
run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q 'Added chunk: Upgrade typescript' "$TEST_ROOT/stdout" || grep -F -q 'Added chunk: Upgrade @lewishowles/cli-style' "$TEST_ROOT/stdout"; then
	fail 'A rerun did not add only the missing package.'
fi
if [[ $(grep -c 'chunk add.*Upgrade @lewishowles/cli-style' "$PROGRESS_LOG") != 1 ]]; then
	fail 'A rerun duplicated a chunk already written before the failure.'
fi
unset PROGRESS_FAIL_CHUNK_TITLE PROGRESS_FAIL_CHUNK_MARKER
NCU_OUTPUT="$TEST_ROOT/ncu-full.json"

# A task following a release task is inserted into that same release.
printf '{"tasks": [{"id": "release-task", "slug": "release-task", "title": "Release task", "status": "ready", "position": 2, "release_id": "release-one"}], "chunks": [], "next": {"id": "release-task"}}\n' > "$PROGRESS_STATE"
: > "$PROGRESS_LOG"
run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"
if ! grep -F -q -- '--release release-one --position 3 --json' "$PROGRESS_LOG"; then
	fail 'The upgrade task did not follow the next task in its release.'
fi

# Inconsistent progress replies fail plainly before any write.
PROGRESS_BAD_ITEMS=1
export PROGRESS_BAD_ITEMS
: > "$PROGRESS_LOG"
if run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A malformed task list succeeded.'
else
	exit_code=$?
fi
unset PROGRESS_BAD_ITEMS
if [[ "$exit_code" != 1 ]] || ! grep -F -q 'progress returned an unexpected response.' "$TEST_ROOT/stderr" || grep -F -q 'Traceback' "$TEST_ROOT/stderr"; then
	fail 'A malformed task list did not fail plainly with exit code one.'
fi
if grep -E -q 'task add|task move|chunk add' "$PROGRESS_LOG"; then
	fail 'A malformed task list wrote progress records.'
fi
PROGRESS_BAD_NEXT=1
export PROGRESS_BAD_NEXT
if run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A missing next-task field succeeded.'
else
	exit_code=$?
fi
unset PROGRESS_BAD_NEXT
if [[ "$exit_code" != 1 ]] || ! grep -F -q 'progress returned an unexpected response.' "$TEST_ROOT/stderr"; then
	fail 'A missing next-task field did not fail plainly with exit code one.'
fi
PROGRESS_NONZERO_OK=1
export PROGRESS_NONZERO_OK
if run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A non-zero progress exit succeeded despite ok: true.'
else
	exit_code=$?
fi
unset PROGRESS_NONZERO_OK
if [[ "$exit_code" != 1 ]] || ! grep -F -q 'progress returned an unexpected response.' "$TEST_ROOT/stderr"; then
	fail 'A non-zero progress exit did not fail plainly with exit code one.'
fi
if ! cmp -s "$TEST_ROOT/project/package.json" "$TEST_ROOT/package-original.json"; then
	fail 'The command changed package.json.'
fi

# A missing progress project is reported before ncu runs.
PROGRESS_ERROR=not-a-project
export PROGRESS_ERROR
: > "$PROGRESS_LOG"
: > "$NCU_LOG"
if run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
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
if run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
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
if run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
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
if run_dependency_upgrades "$TEST_ROOT/project" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A failing ncu command succeeded.'
fi
if ! grep -F -q 'npm-check-updates update check failed' "$TEST_ROOT/stderr"; then
	fail 'A failing ncu command hid stderr.'
fi

# A project without a manifest should fail before running ncu.
mkdir -p "$TEST_ROOT/empty"
if run_dependency_upgrades "$TEST_ROOT/empty" > "$TEST_ROOT/stdout" 2> "$TEST_ROOT/stderr"; then
	fail 'A project without package.json succeeded.'
fi
if ! grep -F -q 'package.json was not found in the current directory.' "$TEST_ROOT/stderr"; then
	fail 'A missing package.json did not produce the expected error.'
fi

printf 'Dependency upgrade selection passed.\n'
