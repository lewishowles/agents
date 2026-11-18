#!/usr/bin/env bash
# Reads setup options and the personal list of skills left out of installs.
# Before sourcing this file, set REPO_DIR and source setup-links.sh.
# shellcheck disable=SC2034

# The personal list of skill and group names that setup leaves out. Claude, Codex
# and any custom agent folder all read this one file.
skill_exclusions_file="$HOME/.agents/skill-exclusions"
# Saved names that match no skill or group, reported by setup or doctor.
unknown_skill_exclusions=()

# Reads the supported setup options into settings shared with setup.sh.
#
# @param  {string}  ...
#     Command-line options passed to setup.
parse_setup_options() {
	# The agents to set up, or both when no agent is specified.
	target="both"
	# Whether the Codex config builder adds the managed hooks. Setup always
	# installs them.
	setup_hooks=true
	# Whether the Codex config builder adds the managed permission profile.
	# Setup always installs it.
	setup_permissions=true
	# The Claude configuration folder, overridable for a second account.
	CLAUDE_DIR="$HOME/.claude"
	# The Codex configuration folder, overridable for a second account.
	CODEX_DIR="$HOME/.codex"
	# The local agent-tools checkout that provides missing commands.
	AGENT_TOOLS_DIR="$HOME/Dev/Repositories/Packages/agent-tools"
	# The skill names excluded from both agents.
	excluded_skills=()
	# The canonical skill folders, filled by collect_canonical_skills.
	skill_paths=()

	while [ "$#" -gt 0 ]; do
		case "$1" in
			--claude) target="claude" ;;
			--codex) target="codex" ;;
			--both) target="both" ;;
			--claude-dir|--codex-dir)
				if [ "$#" -lt 2 ]; then
					usage >&2
					exit 1
				fi
				if [ "$1" = --claude-dir ]; then
					CLAUDE_DIR="$2"
				else
					CODEX_DIR="$2"
				fi
				shift
				;;
			--help) usage; exit 0 ;;
			*) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; exit 1 ;;
		esac
		shift
	done
}

# Prints the supported setup options.
usage() {
	printf 'Usage: %s [--claude|--codex|--both] [--claude-dir <path>] [--codex-dir <path>]\n' "$(basename "$0")"
}

# Fills excluded_skills with the skills named in the personal list. A -stack group
# name stands for every skill in that group's folder. Unmatched names are
# collected for the caller to report. A missing file leaves nothing out.
load_skill_exclusions() {
	# A skill or group name read from the personal list.
	local skill_name
	# A canonical skill folder compared with the saved name.
	local skill_path
	# Whether the saved name matched a skill or group.
	local matched

	excluded_skills=()
	unknown_skill_exclusions=()

	if [ ! -f "$skill_exclusions_file" ]; then
		return 0
	fi

	while IFS= read -r skill_name || [ -n "$skill_name" ]; do
		case "$skill_name" in
			''|\#*) continue ;;
			# Dot entries, slashes and glob characters can match folders other
			# than one skill or group, so the name counts as unknown.
			.|..|*'/'*|*'*'*|*'?'*|*'['*)
				unknown_skill_exclusions+=("$skill_name")
				continue
				;;
		esac

		matched=false
		if [[ "$skill_name" == *-stack ]] && [ -d "$REPO_DIR/skills/$skill_name" ]; then
			matched=true
			for skill_path in "$REPO_DIR/skills/$skill_name"/*; do
				if [ -d "$skill_path" ]; then
					excluded_skills+=("${skill_path##*/}")
				fi
			done
		else
			for skill_path in "$REPO_DIR"/skills/*/"$skill_name"; do
				if [ -d "$skill_path" ]; then
					excluded_skills+=("$skill_name")
					matched=true
					break
				fi
			done
		fi

		if [ "$matched" = false ]; then
			unknown_skill_exclusions+=("$skill_name")
		fi
	done < "$skill_exclusions_file"
}

# Prints a warning for each saved name that matches no skill or group, and
# nothing when every name matched. Call it after load_skill_exclusions and after
# sourcing script-output.sh.
report_unknown_skill_exclusions() {
	# An unmatched saved skill or group name to report.
	local unknown_skill_name

	for unknown_skill_name in "${unknown_skill_exclusions[@]-}"; do
		[ -n "$unknown_skill_name" ] || continue
		cli_status warning "unknown skill or group: $unknown_skill_name" 'remove it from ~/.agents/skill-exclusions'
	done
}

# Returns success when the named skill is in the personal exclusion list.
#
# @param  {string}  skill_name
#     The skill folder name to check.
excluded_skill_exists() {
	# The skill name being checked.
	local skill_name="$1"
	# A skill name in the personal exclusion list.
	local excluded_skill

	if [ "${#excluded_skills[@]}" -eq 0 ]; then
		return 1
	fi

	for excluded_skill in "${excluded_skills[@]}"; do
		if [ "$excluded_skill" = "$skill_name" ]; then
			return 0
		fi
	done
	return 1
}

# Returns success when setup installs the canonical skill folder.
#
# @param  {string}  skill_path
#     The canonical skill folder.
skill_is_selected() {
	! excluded_skill_exists "${1##*/}"
}
