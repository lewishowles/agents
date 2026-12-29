#!/usr/bin/env bash
# Prints the human-facing rules for sessions that handle human handoffs.

set -euo pipefail

# Prints the rules beside the real script, including when setup runs it through a symlink.
main() {
	case "${AGENT_TEAM_ROLE:-}" in
	implementer|reviewer|scout) return 0 ;;
	esac

	# The script path or its current symlink target.
	local script_path="${BASH_SOURCE[0]}"
	# The directory used to resolve a relative symlink target.
	local script_directory
	while [[ -L "$script_path" ]]; do
		script_directory="$(cd -P "$(dirname "$script_path")" && pwd)"
		script_path="$(readlink "$script_path")"
		if [[ "$script_path" != /* ]]; then
			script_path="$script_directory/$script_path"
		fi
	done

	script_directory="$(cd -P "$(dirname "$script_path")" && pwd)"
	cat "$script_directory/human-facing-rules.md"
}

main "$@"
