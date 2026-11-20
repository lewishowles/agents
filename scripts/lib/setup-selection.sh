#!/usr/bin/env bash
# Reads setup options and the personal list of skills left out of installs.
# setup-choices.sh handles changes to that list.
# Before sourcing this file, set REPO_DIR and source setup-links.sh.
# shellcheck disable=SC2034

# The personal list of skill and group names that setup leaves out. Claude, Codex
# and any custom agent folder all read this one file.
skill_exclusions_file="$HOME/.agents/skill-exclusions"
# Saved names that match no skill or group, reported by setup or doctor.
unknown_skill_exclusions=()
# Skill names ticked in the interactive picker.
selected_skill_names=()

# Reads the supported setup options into settings shared with setup.sh.
#
# @param  {string}  ...
#     Command-line options passed to setup.
parse_setup_options() {
	# The agents to set up, or empty when setup must detect them.
	target=""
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
	# Names requested for exclusion in this run.
	requested_exclusions=()
	# Names requested for inclusion in this run.
	requested_inclusions=()
	# Whether this run clears every saved exclusion.
	include_all_skills=false
	# Whether this run opens the interactive skill picker.
	select_skills=false

	while [ "$#" -gt 0 ]; do
		case "$1" in
			--claude) target="claude" ;;
			--codex) target="codex" ;;
			--both) target="both" ;;
			--exclude|--include)
				if [ "$#" -lt 2 ] || [ -z "$2" ]; then
					printf 'Missing names for %s\n' "$1" >&2
					exit 1
				fi
				parse_skill_names "$2" "$1" || exit 1
				shift
				;;
			--include-all) include_all_skills=true ;;
			--select) select_skills=true ;;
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
	if [ "$select_skills" = true ] && { [ "$include_all_skills" = true ] || [ -n "${requested_exclusions[*]-}" ] || [ -n "${requested_inclusions[*]-}" ]; }; then
		printf '%s\n' '--select cannot be combined with --exclude, --include or --include-all' >&2
		exit 1
	fi
}

# Sets target to the installed agents and prints which ones setup will use.
# An agent counts as installed when its command is on PATH or its config folder
# exists, because an agent can be installed without its command on PATH.
# Returns 1 with a message when neither agent is found.
detect_setup_target() {
	# Whether Claude Code is installed.
	local has_claude=false
	# Whether Codex is installed.
	local has_codex=false

	if command -v claude >/dev/null 2>&1 || [ -d "$CLAUDE_DIR" ]; then
		has_claude=true
	fi
	if command -v codex >/dev/null 2>&1 || [ -d "$CODEX_DIR" ]; then
		has_codex=true
	fi

	if [ "$has_claude" = true ] && [ "$has_codex" = true ]; then
		target="both"
		printf '%s\n' 'Found Claude Code and Codex; setting up both.'
	elif [ "$has_claude" = true ]; then
		target="claude"
		printf '%s\n' 'Found Claude Code; setting up Claude Code.'
	elif [ "$has_codex" = true ]; then
		target="codex"
		printf '%s\n' 'Found Codex; setting up Codex.'
	else
		printf '%s\n' 'Neither Claude Code nor Codex was found. Install the agent you use, then run setup again. To set up its configuration anyway, use --claude, --codex or --both.' >&2
		return 1
	fi
}

# Lists every skill in fzf and stores the ticked names in selected_skill_names.
# A skill starts ticked when the saved choices do not leave it out, whatever is
# linked at the moment. When fzf is cancelled or fails, this returns fzf's exit
# status and leaves selected_skill_names as it was.
select_skill_choices() {
	# Temporary input and output for the picker.
	local picker_dir
	# The canonical skill being listed.
	local skill_path
	# The skill name returned by fzf.
	local skill_name
	# Exact-name query used to tick the current inclusions.
	local initial_query=""
	# Options that only apply when there are initial ticks.
	local -a initial_options=()
	# Exit status returned by fzf.
	local picker_status

	load_skill_exclusions
	collect_canonical_skills || return 1
	picker_dir=$(mktemp -d)
	for skill_path in "${skill_paths[@]}"; do
		skill_name="${skill_path##*/}"
		printf '%s\n' "$skill_name" >> "$picker_dir/skills"
		if skill_is_selected "$skill_path"; then
			initial_query="${initial_query:+$initial_query | }^${skill_name}\$"
		fi
	done

	if [ -n "$initial_query" ]; then
		initial_options=(--query "$initial_query" --bind 'load:select-all+clear-query')
	fi
	# With nothing ticked, Enter in fzf would return the highlighted row. Ending
	# through an empty command returns no rows, so unticking every skill works.
	if fzf --multi --extended --sync --no-sort --header 'Tab toggles a skill; Enter saves; Esc cancels' \
		--bind "enter:transform:bash -c 'if [ \"\$FZF_SELECT_COUNT\" -eq 0 ]; then echo \"become(true)\"; else echo accept; fi'" \
		"${initial_options[@]}" < "$picker_dir/skills" > "$picker_dir/selected"; then
		:
	else
		picker_status=$?
		trash "$picker_dir"
		return "$picker_status"
	fi

	selected_skill_names=()
	while IFS= read -r skill_name || [ -n "$skill_name" ]; do
		[ -n "$skill_name" ] && selected_skill_names+=("$skill_name")
	done < "$picker_dir/selected"
	trash "$picker_dir"
}

# Prints the supported setup options.
usage() {
	printf 'Usage: %s [--claude|--codex|--both] [--claude-dir <path>] [--codex-dir <path>] [--exclude <names>] [--include <names>] [--include-all] [--select]\n' "$(basename "$0")"
	printf '%s\n' 'With no target option, setup finds Claude Code and Codex on PATH or in their config folders and sets up those found.'
	printf '%s\n' 'If neither is found, choose with --claude, --codex or --both.'
	printf 'Example: %s --exclude writing,apple-stack\n' "$(basename "$0")"
}

# Appends comma-separated names to the option's list, rejecting empty items.
#
# @param  {string}  names
#     The comma-separated skill or group names.
# @param  {string}  option
#     The setup option that receives the names.
parse_skill_names() {
	# The names left to split.
	local remaining="$1,"
	# The setup option that receives the names.
	local option="$2"
	# The next name in the list.
	local name
	# Parsed names to add after every item is checked.
	local -a names=()

	while [[ "$remaining" == *,* ]]; do
		name="${remaining%%,*}"
		name="${name#"${name%%[![:space:]]*}"}"
		name="${name%"${name##*[![:space:]]}"}"
		if [ -z "$name" ]; then
			printf 'Empty skill or group name in %s\n' "$option" >&2
			return 1
		fi
		names+=("$name")
		remaining="${remaining#*,}"
	done
	if [ "$option" = --exclude ]; then
		requested_exclusions+=("${names[@]}")
	else
		requested_inclusions+=("${names[@]}")
	fi
}

# Validates requested names before setup writes the personal file or links.
validate_skill_choices() {
	# A requested skill or group name.
	local name

	if [ "$include_all_skills" = true ] && { [ -n "${requested_exclusions[*]-}" ] || [ -n "${requested_inclusions[*]-}" ]; }; then
		printf '%s\n' '--include-all cannot be combined with --include or --exclude' >&2
		return 1
	fi

	for name in "${requested_exclusions[@]-}" "${requested_inclusions[@]-}"; do
		[ -n "$name" ] || continue
		if ! is_known_skill_choice "$name"; then
			printf 'Unknown skill or group: %s\n' "$name" >&2
			return 1
		fi
	done
	validate_distinct_skill_choices || return 1
	validate_included_skill_groups
}

# Returns success when a name identifies one canonical skill or group.
#
# @param  {string}  name
#     The requested skill or group name.
is_known_skill_choice() {
	# A canonical skill folder compared with the requested name.
	local skill_path
	case "$1" in
		# Dot entries, slashes and glob characters can match folders other than
		# one skill or group, so they never count as known.
		''|.|..|*'/'*|*'*'*|*'?'*|*'['*) return 1 ;;
		*-stack) [ -d "$REPO_DIR/skills/$1" ]; return ;;
	esac
	for skill_path in "$REPO_DIR"/skills/*/"$1"; do
		[ -d "$skill_path" ] && return 0
	done
	return 1
}

# Rejects a name requested under both inclusion and exclusion.
validate_distinct_skill_choices() {
	# A name requested for exclusion.
	local name
	# A name requested for inclusion.
	local other

	for name in "${requested_exclusions[@]-}"; do
		[ -n "$name" ] || continue
		for other in "${requested_inclusions[@]-}"; do
			if [ "$name" = "$other" ]; then
				printf 'Cannot include and exclude the same name: %s\n' "$name" >&2
				return 1
			fi
		done
	done
}

# Rejects an included skill whose group remains excluded.
validate_included_skill_groups() {
	# An included skill name.
	local name
	# The canonical skill folder for that name.
	local skill_path
	# The group containing the included skill.
	local group_name

	for name in "${requested_inclusions[@]-}"; do
		[ -n "$name" ] || continue
		[[ "$name" == *-stack ]] && continue
		for skill_path in "$REPO_DIR"/skills/*/"$name"; do
			[ -d "$skill_path" ] || continue
			group_name="${skill_path%/*}"
			group_name="${group_name##*/}"
			if group_stays_excluded "$group_name"; then
				printf "Cannot include %s while %s is excluded. Include %s instead, then exclude any of its other skills you don't want.\n" "$name" "$group_name" "$group_name" >&2
				return 1
			fi
		done
	done
}

# Returns success when this run leaves a group excluded.
#
# @param  {string}  group_name
#     The group containing an included skill.
group_stays_excluded() {
	requested_choice_exists "$1" "${requested_exclusions[@]-}" || { saved_choice_exists "$1" && ! requested_choice_exists "$1" "${requested_inclusions[@]-}"; }
}

# Returns success when a requested array contains the name.
#
# @param  {string}  name
#     The name to check.
# @param  {string}  ...
#     The requested names to search.
requested_choice_exists() {
	# The name to find.
	local name="$1"
	# A name already requested in this run.
	local candidate
	[ -n "$name" ] || return 1
	shift
	for candidate in "$@"; do
		[ "$candidate" = "$name" ] && return 0
	done
	return 1
}

# Returns success when the personal file contains an exact name.
#
# @param  {string}  name
#     The saved name to check.
saved_choice_exists() {
	[ -f "$skill_exclusions_file" ] || return 1
	choice_file_contains "$skill_exclusions_file" "$1"
}

# Returns success when a file contains an exact saved name.
#
# @param  {string}  file_path
#     The choices file to read.
# @param  {string}  name
#     The name to find.
choice_file_contains() {
	# A saved name in the file.
	local line
	while IFS= read -r line || [ -n "$line" ]; do
		[ "$line" = "$2" ] && return 0
	done < "$1"
	return 1
}

# Returns success when the group contains the named skill. Empty, dot, slash and
# glob names never match, so a stray saved line cannot point at the group folder
# itself or outside it.
#
# @param  {string}  group_name
#     The canonical skill group.
# @param  {string}  skill_name
#     The skill folder name.
group_contains_skill() {
	[[ "$1" == *-stack ]] && is_known_skill_choice "$2" && [ -d "$REPO_DIR/skills/$1/$2" ]
}

# Fills excluded_skills with the skills named in the personal list. A -stack group
# name stands for every skill in that group's folder. Unmatched names are
# collected for the caller to report. A missing file leaves nothing out.
load_skill_exclusions() {
	# A skill or group name read from the personal list.
	local skill_name
	# A canonical skill folder compared with the saved name.
	local skill_path

	excluded_skills=()
	unknown_skill_exclusions=()

	if [ ! -f "$skill_exclusions_file" ]; then
		return 0
	fi

	while IFS= read -r skill_name || [ -n "$skill_name" ]; do
		case "$skill_name" in
			''|\#*) continue ;;
		esac
		if ! is_known_skill_choice "$skill_name"; then
			unknown_skill_exclusions+=("$skill_name")
			continue
		fi

		if [[ "$skill_name" == *-stack ]] && [ -d "$REPO_DIR/skills/$skill_name" ]; then
			for skill_path in "$REPO_DIR/skills/$skill_name"/*; do
				if [ -d "$skill_path" ]; then
					excluded_skills+=("${skill_path##*/}")
				fi
			done
		else
			for skill_path in "$REPO_DIR"/skills/*/"$skill_name"; do
				if [ -d "$skill_path" ]; then
					excluded_skills+=("$skill_name")
					break
				fi
			done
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
