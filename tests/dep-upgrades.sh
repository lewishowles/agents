#!/usr/bin/env bash
# Checks dependency upgrade selection against a stand-in ncu command.

set -euo pipefail

# The folder containing this test.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
# The checkout under test.
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
# Scratch project and command stubs for this test.
TEST_ROOT=$(mktemp -d)
# shellcheck source=SCRIPTDIR/lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"
# The PATH for the command, with the stand-in ncu found first.
TEST_PATH="$TEST_ROOT/bin:$PATH"

trap cleanup EXIT

# Runs the command from one scratch project with the stand-in ncu on PATH.
#
# @param  {string}  project_dir
#     The project directory to inspect.
run_dep_upgrades() {
	# The project directory to inspect.
	local project_dir="$1"
	(cd "$project_dir" && PATH="$TEST_PATH" python3 "$REPO_DIR/scripts/dep-upgrades.py")
}

mkdir -p "$TEST_ROOT/bin" "$TEST_ROOT/project"

# A stand-in ncu that prints the list in NCU_OUTPUT, or fails when NCU_FAILURE exists.
cat > "$TEST_ROOT/bin/ncu" <<'SH'
#!/usr/bin/env bash
# Prints a supplied upgrade list and a warning on every invocation.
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
export NCU_OUTPUT NCU_FAILURE

# The command output from the scratch project.
output=$(run_dep_upgrades "$TEST_ROOT/project" 2> "$TEST_ROOT/stderr")
# vite and prerelease are absent because only their patch number changes.
cat > "$TEST_ROOT/expected" <<'TEXT'
@lewishowles/cli-style: 0.19.0 to 0.20.0
alias-pkg (lodash): 4.17.0 to 4.18.1
scoped-alias (@scope/real): 1.2.0 to 2.0.0
prerelease-major: 1.2.3-beta.1 to 2.0.0-beta.3
changed-alias: skipped, can't compare (npm:lodash@^4.17.0 to npm:lodash-es@^4.18.0)
zero-patch: 0.1.0 to 0.1.1
file-pkg: skipped, can't compare (file:../local to ^1.0.0)
compound: skipped, can't compare (>=1.2 <2 to ^2.0.0)
typescript: 6.0.0 to 7.0.2
minor-only: 1.2 to 1.3
major-only: 1 to 2
optional: 2.1.0 to 2.2.0
tagged: skipped, can't compare (latest to ^1.0.0)
unknown-pkg: skipped, can't compare (not in package.json)
TEXT
if [[ "$output" != "$(cat "$TEST_ROOT/expected")" ]]; then
	fail "Unexpected upgrade selection: $output"
fi
if [[ -s "$TEST_ROOT/stderr" ]]; then
	fail 'Successful ncu warnings reached stderr.'
fi

# Empty upgrade output should not produce any report.
printf '{}\n' > "$NCU_OUTPUT"
output=$(run_dep_upgrades "$TEST_ROOT/project" 2> "$TEST_ROOT/stderr")
if [[ -n "$output" || -s "$TEST_ROOT/stderr" ]]; then
	fail 'An empty upgrade list produced output.'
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
NCU_OUTPUT="$TEST_ROOT/ncu.json"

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
