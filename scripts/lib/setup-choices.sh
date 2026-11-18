#!/usr/bin/env bash
# Saves changes to the personal list of skills left out of installs.
# Before sourcing this file, set REPO_DIR and source setup-selection.sh.
# shellcheck disable=SC2154

# Updates the personal file with this run's --exclude, --include or --include-all
# choices, keeping comments and blank lines. Reports names already excluded or
# not excluded. Leaves the file alone when no choice option was given, and stops
# without saving when a folder sits where the file should be.
save_skill_choices() {
	# The temporary file written beside the personal file.
	local output_file
	# A requested inclusion checked against the saved file.
	local name
	# The result of writing through a saved-file symlink.
	local write_status=0

	if [ "$include_all_skills" = false ] && [ -z "${requested_exclusions[*]-}" ] && [ -z "${requested_inclusions[*]-}" ]; then
		return 0
	fi
	if [ -d "$skill_exclusions_file" ]; then
		printf 'Skill choices path is a directory: %s\nMove it aside, then run setup again.\n' "$skill_exclusions_file" >&2
		return 1
	fi

	for name in "${requested_inclusions[@]-}"; do
		[ -n "$name" ] || continue
		if ! saved_choice_exists "$name" && ! group_has_saved_skills "$name"; then
			cli_status info "Not excluded: $name"
		fi
	done

	mkdir -p "${skill_exclusions_file%/*}"
	output_file=$(mktemp "${skill_exclusions_file}.XXXXXX")
	if ! write_skill_choices "$output_file"; then
		trash "$output_file"
		return 1
	fi
	if [ -L "$skill_exclusions_file" ]; then
		cat "$output_file" > "$skill_exclusions_file" || write_status=$?
		trash "$output_file"
		return "$write_status"
	elif ! mv "$output_file" "$skill_exclusions_file"; then
		trash "$output_file"
		return 1
	fi
}

# Returns success when an included group has saved single-skill exclusions.
#
# @param  {string}  group_name
#     The group requested for inclusion.
group_has_saved_skills() {
	# A saved skill or group name.
	local line
	[[ "$1" == *-stack ]] && [ -f "$skill_exclusions_file" ] || return 1
	while IFS= read -r line || [ -n "$line" ]; do
		group_contains_skill "$1" "$line" && return 0
	done < "$skill_exclusions_file"
	return 1
}

# Writes the saved lines that remain and adds newly excluded names.
#
# @param  {string}  output_file
#     The temporary choices file to fill.
write_skill_choices() {
	# The temporary choices file to fill.
	local output_file="$1"
	# A saved line being copied or removed.
	local line

	if [ -f "$skill_exclusions_file" ]; then
		while IFS= read -r line || [ -n "$line" ]; do
			case "$line" in
				''|\#*)
					printf '%s\n' "$line" >> "$output_file" || return 1
					continue
			esac
			[ "$include_all_skills" = true ] && continue
			if requested_choice_exists "$line" "${requested_inclusions[@]-}"; then
				continue
			fi
			included_group_contains_skill "$line" && continue
			printf '%s\n' "$line" >> "$output_file" || return 1
		done < "$skill_exclusions_file"
	fi

	if [ "$include_all_skills" = false ]; then
		append_new_skill_exclusions "$output_file" || return 1
	fi
}

# Returns success when an included group contains the saved skill name.
#
# @param  {string}  skill_name
#     The saved skill name to check.
included_group_contains_skill() {
	# A group requested for inclusion.
	local name
	for name in "${requested_inclusions[@]-}"; do
		if group_contains_skill "$name" "$1"; then
			return 0
		fi
	done
	return 1
}

# Adds requested exclusions unless a saved name or group already covers them.
#
# @param  {string}  output_file
#     The temporary choices file to extend.
append_new_skill_exclusions() {
	# The temporary choices file to extend.
	local output_file="$1"
	# A requested exclusion name.
	local name
	for name in "${requested_exclusions[@]-}"; do
		[ -n "$name" ] || continue
		if choice_file_contains "$output_file" "$name" || skill_excluded_by_group "$output_file" "$name"; then
			cli_status info "Already excluded: $name"
			continue
		fi
		printf '%s\n' "$name" >> "$output_file" || return 1
	done
}

# Returns success when a saved group excludes the named skill.
#
# @param  {string}  file_path
#     The choices file to read.
# @param  {string}  skill_name
#     The skill to check.
skill_excluded_by_group() {
	# A saved group name.
	local line
	while IFS= read -r line || [ -n "$line" ]; do
		if group_contains_skill "$line" "$2"; then
			return 0
		fi
	done < "$1"
	return 1
}
