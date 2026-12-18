#!/usr/bin/env bash
# Runs the guard from beside the installed launcher's symlink target.

main() {
	command -v python3 >/dev/null 2>&1 || return 0

	# The launcher location, followed through relative or absolute symlink targets.
	local launcher="$0"
	# The next symlink target.
	local target
	while [[ -L "$launcher" ]]; do
		target="$(readlink "$launcher")" || return 0
		case "$target" in
			/*) launcher="$target" ;;
			*) launcher="$(dirname "$launcher")/$target" ;;
		esac
	done

	# The Python guard distributed beside the launcher.
	local guard
	guard="$(dirname "$launcher")/guard-manual-commands.py"
	[[ -f "$guard" && -r "$guard" ]] || return 0

	python3 "$guard"
	# Python exits 2 when it cannot open the script. Count 2 as a refusal only while the script exists.
	local exit_code=$?
	if [[ "$exit_code" == 2 && -f "$guard" ]]; then
		return 2
	fi
	return 0
}

main "$@"
