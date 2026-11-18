#!/usr/bin/env bash
# Shared symlink and backup helpers for setup scripts.

# Produces a timestamp string used to make backup filenames unique.
timestamp() {
	date '+%Y%m%d-%H%M%S'
}

# Moves a file to a timestamped backup location and prints the backup path.
# Backup paths are routed by prefix so each agent's backups stay separate.
# Only one backup is kept per source path; older ones are removed first so
# setup runs don't leave a growing pile of stale backups behind.
#
# @param  {string}  path
#     The file or symlink to back up.
backup_path() {
	# The file or symlink to back up.
	local path="$1"
	# The folder that holds backups for this kind of path.
	local backup_dir

	backup_dir=$(backup_dir_for_path "$path")

	# The original filename, used to find older backups of the same path.
	local backup_base
	backup_base="$(basename "$path")"
	mkdir -p "$backup_dir"

	# An older backup of the same path, to remove.
	local old
	while IFS= read -r old; do
		trash "$old"
	done < <(find "$backup_dir" -maxdepth 1 -name "${backup_base}.bak.*" 2>/dev/null)

	# The timestamped path the file or symlink moves to.
	local backup
	backup="$backup_dir/${backup_base}.bak.$(timestamp)"
	mv "$path" "$backup"
	printf '%s' "$backup"
}

# Prints the folder that holds a path's timestamped backups.
#
# @param  {string}  path
#     The path setup may replace.
backup_dir_for_path() {
	# The path whose location decides the backup folder.
	local path="$1"

	case "$path" in
		"$HOME"/.claude*/skills/*)   printf '%s' "$(dirname "$(dirname "$path")")/backups/skills" ;;
		"$HOME"/.claude*/hooks/*)    printf '%s' "$(dirname "$(dirname "$path")")/backups/hooks" ;;
		"$HOME/.agents/skills/"*)    printf '%s' "$HOME/.agents/backups/skills" ;;
		*)                           dirname "$path" ;;
	esac
}

# Prints a path with $HOME replaced by ~ for readable terminal output.
#
# @param  {string}  path
#     The absolute path to display.
display_path() {
	display_path_to_reply "$1"
	printf '%s' "$REPLY"
}

# Sets REPLY to a path with $HOME replaced by ~ for readable terminal output.
# Code that runs once per skill or link uses this instead of display_path,
# because capturing display_path's output starts a subshell on every call.
#
# @param  {string}  path
#     The absolute path to display.
display_path_to_reply() {
	# The absolute path to shorten for terminal output.
	local path="$1"

	# The ~ is printed as text on purpose, to shorten home paths in the output.
	# shellcheck disable=SC2088
	case "$path" in
		"$HOME"/*) REPLY="~/${path#"$HOME"/}" ;;
		*) REPLY="$path" ;;
	esac
}

# Ensures a directory exists as a real directory, not a symlink.
# Per-item symlinks inside the directory need the parent to be a real dir.
#
# @param  {string}  path
#     The directory path to ensure.
# @param  {string}  label
#     Human-readable name for output messages.
ensure_container_dir() {
	# The path that must be a real directory rather than a file or symlink.
	local path="$1"
	# The readable name used when reporting a replacement.
	local label="$2"

	if [ -L "$path" ] || { [ -e "$path" ] && [ ! -d "$path" ]; }; then
		# The backup path for the file or symlink being replaced.
		local backup
		backup=$(backup_path "$path")
		mkdir -p "$path"
		cli_group_status warning "replaced $label" "backup at $(display_path "$backup")"
	else
		mkdir -p "$path"
	fi
}

# Removes stale or repo-owned symlinks in a directory.
# Symlinks pointing elsewhere are left alone.
#
# @param  {string}  dir
#     Directory to scan.
# @param  {string}  repo_prefix
#     Only prune links whose target starts with this path.
# @param  {string}  label
#     Human-readable name used in output messages.
# @param  {string}  remove_all
#     Set to 1 to remove all repo-owned links, including valid links.
prune_stale_repo_links() {
	# The folder whose symlinks are checked for removal.
	local dir="$1"
	# The path prefix that identifies links pointing into this repository.
	local repo_prefix="$2"
	# The readable folder name used in removal messages.
	local label="$3"
	# Whether to remove working repository links as well as broken ones (1 to remove them).
	local remove_all="${4:-0}"

	[ -d "$dir" ] || return 0

	# The installed link being checked, and the path it points to.
	local link target
	for link in "$dir"/*; do
		[ -L "$link" ] || continue
		target=$(readlink "$link")
		if [[ "$target" == "$repo_prefix"* ]] && {
			[ "$remove_all" = "1" ] || [ ! -e "$link" ]
		}; then
			trash "$link"
			if [ "$remove_all" = "1" ]; then
				cli_group_status warning "removed repo-owned" "$label/$(basename "$link")"
			else
				cli_group_status warning "removed stale" "$label/$(basename "$link")"
			fi
		fi
	done
}

# Whether read_link_target keeps each target it reads for the rest of the run.
# Only the health check turns this on, because it never changes links; setup
# replaces links partway through a run, so it reads every target fresh. A
# script that turns it on must first declare the associative array
# remembered_link_targets.
remember_link_targets=false

# Remembers the target of every visible symlink in the folder that holds the
# given link, using one readlink call for the whole folder. If the output does
# not give exactly one line per link, because a target contains a newline or a
# link changed during the read, each link is read on its own instead.
#
# @param  {string}  link_path
#     A link in the folder whose targets should be remembered.
remember_folder_link_targets() {
	# The folder containing the requested link.
	local link_dir="${1%/*}"
	# The visible symlinks in that folder, in name order.
	local -a folder_links=()
	# Targets returned by one readlink call, in the same order.
	local -a folder_targets=()
	# A symlink being collected or read separately.
	local link
	# The complete output from readlink, including its final newline.
	local link_text
	# A target from a separate read.
	local target
	# An array position shared by the link and its target.
	local index

	for link in "$link_dir"/*; do
		[ -L "$link" ] || continue
		folder_links+=("$link")
	done

	[ "${#folder_links[@]}" -gt 0 ] || return 0

	if link_text=$(readlink "${folder_links[@]}" && printf '.'); then
		link_text="${link_text%.}"
		while [[ "$link_text" == *$'\n'* ]]; do
			folder_targets+=("${link_text%%$'\n'*}")
			link_text="${link_text#*$'\n'}"
		done

		if [ -z "$link_text" ] && [ "${#folder_targets[@]}" -eq "${#folder_links[@]}" ]; then
			for ((index = 0; index < ${#folder_links[@]}; index++)); do
				remembered_link_targets["${folder_links[$index]}"]="${folder_targets[$index]}"
			done
			return 0
		fi
	fi

	for link in "${folder_links[@]}"; do
		if target=$(readlink "$link"); then
			remembered_link_targets["$link"]="$target"
		fi
	done
}

# Reads the target of a symlink into the named variable. It sets the variable
# rather than printing, so a remembered target outlives the call. When
# remember_link_targets is on, a link already read in this run is not read
# again, and the first read in a folder remembers every link in that folder.
#
# Returns 1 and empties the variable when the link cannot be read.
#
# @param  {string}  link_path
#     The symlink to read.
# @param  {string}  result_var
#     The name of the caller's variable that receives the target. It must not
#     be link_path, result_var or link_text, which this function uses itself.
read_link_target() {
	# The symlink whose target is wanted.
	local link_path="$1"
	# The name of the caller's variable to set.
	local result_var="$2"
	# The target stored in the symlink.
	local link_text

	if [ "$remember_link_targets" = true ] && [ ! "${remembered_link_targets[$link_path]+present}" ]; then
		remember_folder_link_targets "$link_path"
	fi

	if [ "$remember_link_targets" = true ] && [ "${remembered_link_targets[$link_path]+present}" ]; then
		link_text="${remembered_link_targets[$link_path]}"
	else
		if ! link_text=$(readlink "$link_path"); then
			printf -v "$result_var" '%s' ''
			return 1
		fi

		if [ "$remember_link_targets" = true ]; then
			remembered_link_targets["$link_path"]="$link_text"
		fi
	fi

	printf -v "$result_var" '%s' "$link_text"
}

# Returns 0 only when the target is a symlink whose link text is the expected
# canonical source path. Comparing link text preserves a link to the same
# checkout through another path form instead of replacing it.
#
# @param  {string}  source
#     The canonical path that the target must name.
# @param  {string}  target
#     The installed skill path being checked.
is_repo_owned_link() {
	# Canonical path that a managed link must name.
	local source="$1"
	# Installed link path being checked.
	local target="$2"
	# Link text currently stored at the installed path.
	local current

	if [ ! -L "$target" ]; then
		return 1
	fi

	read_link_target "$target" current
	[ "$current" = "$source" ]
}

# Returns 0 when a symlink points into this checkout, including a broken link.
# Like the broken-link clean-up, it also accepts a sibling folder whose path
# starts with the checkout path.
# Setup treats such a link as one it made, so it may replace it.
#
# @param  {string}  target
#     The installed path being checked.
is_link_into_repo() {
	# The installed link path being checked.
	local target="$1"
	# The path stored in the link.
	local current

	[ -L "$target" ] || return 1
	read_link_target "$target" current
	[[ "$current" == "$REPO_DIR"* ]]
}

# Calls a function once for each link in one group of repository links, apart
# from skills, giving it the repository file, the installed path and the label
# to show. This is the only place those links are listed: the setup plan,
# the installer and the doctor all read them from here, and each caller decides
# which groups the chosen features need.
#
# @param  {string}  agent
#     The agent whose links are listed: claude, codex, or shared for the trash
#     wrapper.
# @param  {string}  group
#     The group to list: core, settings, hooks, rules, manifest or trash.
# @param  {string}  callback
#     The function to call with the source, target and label of each link.
managed_links() {
	# The agent and group whose links are listed.
	local agent="$1" group="$2"
	# The function called with each link.
	local callback="$3"
	# The generated file currently listed, and its installed filename.
	local source name
	# The directory receiving hook links.
	local target_dir

	case "$agent:$group" in
		claude:core)
			for name in CLAUDE.md .mcp.json statusline.sh; do
				"$callback" "$REPO_DIR/dist/claude/$name" "$CLAUDE_DIR/$name" "$name"
			done
			;;
		claude:settings)
			"$callback" "$REPO_DIR/dist/claude/settings.json" "$CLAUDE_DIR/settings.json" settings.json
			;;
		claude:hooks|codex:hooks)
			if [ "$agent" = claude ]; then
				target_dir="$CLAUDE_DIR/hooks"
			else
				target_dir="$CODEX_DIR/hooks"
			fi
			for source in "$REPO_DIR/dist/$agent/hooks/"*; do
				[ -f "$source" ] || continue
				name=${source##*/}
				"$callback" "$source" "$target_dir/$name" "hooks/$name"
			done
			;;
		claude:rules)
			for source in "$REPO_DIR/dist/claude/rules/"*.md; do
				[ -f "$source" ] || continue
				name=${source##*/}
				"$callback" "$source" "$CLAUDE_DIR/rules/$name" "rules/$name"
			done
			;;
		codex:core)
			"$callback" "$REPO_DIR/dist/codex/AGENTS.md" "$HOME/.agents/AGENTS.md" 'global AGENTS.md'
			"$callback" "$REPO_DIR/dist/codex/AGENTS.md" "$CODEX_DIR/AGENTS.md" AGENTS.md
			;;
		codex:manifest)
			"$callback" "$REPO_DIR/dist/codex/hooks.json" "$CODEX_DIR/hooks.json" hooks.json
			;;
		shared:trash)
			"$callback" "$REPO_DIR/src/bin/trash" "$HOME/.local/bin/trash" 'trash wrapper'
			;;
		*)
			return 1
			;;
	esac
}

# Collects each canonical skill directory and rejects duplicate folder names.
# The caller must declare a local skill_paths array before calling this helper.
collect_canonical_skills() {
	# Canonical skill directory currently being collected.
	local skill
	# Skill name taken from the canonical directory basename.
	local slug
	# Previously collected skill directory used for duplicate checks.
	local other
	# Skill name taken from the previously collected directory.
	local other_slug

	skill_paths=()
	for skill in "$REPO_DIR"/skills/*/*; do
		if [ ! -d "$skill" ]; then
			continue
		fi

		slug=${skill##*/}
		if [ "${#skill_paths[@]}" -gt 0 ]; then
			for other in "${skill_paths[@]}"; do
				other_slug=${other##*/}
				if [ "$other_slug" = "$slug" ]; then
					cli_group_status failed "duplicate skill name" "$slug: $(display_path "$other") and $(display_path "$skill")"
					return 1
				fi
			done
		fi

		skill_paths+=("$skill")
	done

	return 0
}

# Creates a symlink from source to target, backing up any conflicting path.
#
# @param  {string}  source
#     The file or directory to link to.
# @param  {string}  target
#     The symlink path to create.
# @param  {string}  label
#     Human-readable name for output messages.
link_path() {
	# The repository file or folder the link should point to.
	local source="$1"
	# The installed path where the symlink should be.
	local target="$2"
	# The readable name used in link status messages.
	local label="$3"

	if is_repo_owned_link "$source" "$target"; then
		cli_group_status muted "$label" "already linked"
		return
	elif [ -L "$target" ]; then
		# The backup path for the symlink being replaced.
		local backup
		backup=$(backup_path "$target")
		ln -s "$source" "$target"
		cli_group_status warning "relinked $label" "backup at $(display_path "$backup")"
	elif [ -e "$target" ]; then
		# The backup path for the file or folder being replaced.
		local backup
		backup=$(backup_path "$target")
		ln -s "$source" "$target"
		cli_group_status warning "replaced $label" "backup at $(display_path "$backup")"
	else
		ln -s "$source" "$target"
		cli_group_status success "linked" "$label"
	fi
}

# Adds a directory creation or replacement to the setup plan.
#
# @param  {string}  path
#     The directory setup will ensure.
plan_container_dir() {
	# The directory setup will create, or replace when something else is there.
	local path="$1"

	if [ -L "$path" ] || { [ -e "$path" ] && [ ! -d "$path" ]; }; then
		plan_backup "$path"
		plan_change "Directories" "Replace $(display_path "$path") with a directory"
	elif [ ! -d "$path" ]; then
		plan_change "Directories" "Create $(display_path "$path")"
	fi
}

# Adds the backup a replacement will save, and the older backups of the same
# path it will remove, to the setup plan.
#
# @param  {string}  path
#     The existing path that setup will replace.
plan_backup() {
	# The existing path setup will back up.
	local path="$1"
	# The folder that will hold the new backup.
	local backup_dir
	# An older backup of the same path, which backup_path removes.
	local old

	backup_dir=$(backup_dir_for_path "$path")

	if [ -d "$backup_dir" ]; then
		while IFS= read -r old; do
			plan_change "Backups" "Remove older backup $(display_path "$old")"
		done < <(find "$backup_dir" -maxdepth 1 -name "$(basename "$path").bak.*" 2>/dev/null)
	fi

	plan_change "Backups" "Save $(display_path "$path") in $(display_path "$backup_dir") with a timestamp"
}

# Adds a link to the setup plan unless the installed path already points at
# the repository source. Anything else at that path is listed for backup first,
# unless the stale-link cleanup will remove it before linking.
#
# @param  {string}  source
#     The repository file or folder to link.
# @param  {string}  target
#     The path setup will install.
plan_link_path() {
	# The repository file or folder the link should point at.
	local source="$1"
	# The installed path setup will link.
	local target="$2"
	# A link that stale-link cleanup has already listed for removal.
	local pruned_link
	# Whether stale-link cleanup removes the target before it is linked, so
	# there is nothing left to back up.
	local already_pruned=false
	# The installed path shown in the plan.
	local displayed_target
	# The repository path shown in the plan.
	local displayed_source

	if is_repo_owned_link "$source" "$target"; then
		return
	fi
	if [ -e "$target" ] || [ -L "$target" ]; then
		if [ "${#planned_pruned_links[@]}" -gt 0 ]; then
			for pruned_link in "${planned_pruned_links[@]}"; do
				if [ "$pruned_link" = "$target" ]; then
					already_pruned=true
					break
				fi
			done
		fi
		if [ "$already_pruned" = false ]; then
			plan_backup "$target"
		fi
	fi

	display_path_to_reply "$target"
	displayed_target="$REPLY"
	display_path_to_reply "$source"
	displayed_source="$REPLY"
	plan_change "Links" "Link $displayed_target to $displayed_source"
}

# Adds the repository links that setup will remove to the setup plan. By
# default only broken links are listed, matching prune_stale_repo_links. Each
# listed link is also added to planned_pruned_links, so plan_link_path does not
# list a backup for it.
#
# @param  {string}  dir
#     The installed link directory to check.
# @param  {string}  repo_prefix
#     The path that repository-owned link targets start with.
# @param  {string}  remove_all
#     Set to 1 to include working links as well as broken ones.
plan_prune_stale_repo_links() {
	# The installed link directory to check.
	local dir="$1"
	# The path that repository-owned link targets start with.
	local repo_prefix="$2"
	# Whether working repository links are removed as well as broken ones.
	local remove_all="${3:-0}"
	# The installed link currently being checked.
	local link
	# The path that link points at.
	local target

	[ -d "$dir" ] || return 0

	for link in "$dir"/*; do
		[ -L "$link" ] || continue
		read_link_target "$link" target
		if [[ "$target" == "$repo_prefix"* ]] && {
			[ "$remove_all" = 1 ] || [ ! -e "$link" ]
		}; then
			display_path_to_reply "$link"
			plan_change "Links" "Remove $REPLY"
			planned_pruned_links+=("$link")
		fi
	done
}

# Adds the skill links that setup will create, and the excluded skill links
# it will remove, to the setup plan. A selected skill whose path holds
# something setup did not create gets no plan entry, because setup leaves it
# alone and the skill status reports it.
#
# @param  {string}  target_dir
#     The installed skill directory.
plan_skill_links() {
	# The installed skill directory.
	local target_dir="$1"
	# The repository skill folder currently being checked.
	local skill
	# The skill's name, which is also its installed folder name.
	local slug
	# The installed path for the current skill.
	local skill_link

	for skill in "${skill_paths[@]}"; do
		slug=${skill##*/}
		skill_link="$target_dir/$slug"
		if ! skill_is_selected "$skill"; then
			if is_repo_owned_link "$skill" "$skill_link"; then
				display_path_to_reply "$skill_link"
				plan_change "Links" "Remove excluded skill $REPLY"
			fi
		else
			if { [ -e "$skill_link" ] || [ -L "$skill_link" ]; } &&
				! is_link_into_repo "$skill_link"; then
				continue
			fi
			plan_link_path "$skill" "$skill_link"
		fi
	done
}
