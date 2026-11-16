#!/usr/bin/env bash
# Blocks Playwright, Cypress and any agent-run command registered as manual-only,
# and tells the person the exact command to run in their own terminal instead.
#
# Browser runners are recognised by name, so they stay blocked even when agent-run
# is missing or cannot read its registry. Ordinary tools such as git and rg never
# trigger a registry lookup, which keeps the hook fast for everyday commands.

set -euo pipefail

command -v jq >/dev/null 2>&1 || exit 0

# Hook payload from Claude Code.
input="$(cat)"
# Tool about to run.
tool_name="$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)" || exit 0
[[ "$tool_name" == "Bash" ]] || exit 0

# Full shell command the agent wants to run.
command_str="$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null)" || exit 0
[[ -n "$command_str" ]] || exit 0

# The session's working directory, where agent-run looks up the repository's registered commands.
working_directory="$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)" || exit 0
if [[ -z "$working_directory" ]]; then
	working_directory="$(pwd)"
fi

# The separate commands in a chained command line, such as `make && npx playwright test`.
declare -a COMMAND_SEGMENTS=()

# The words of one command, starting at the program name after any variable assignments
# and env, command or exec prefixes.
declare -a COMMAND_WORDS=()

# Each command that might be registered, stored as its word count followed by its words,
# so every one converts to JSON in a single jq call.
declare -a REGISTRY_FIELDS=()

# Splits a command line into separate commands at newlines, &&, ||, ;, | and &,
# ignoring separators inside quotes or after a backslash. A separator counts even
# when it touches a word, as in `cd app; cypress run`, but the & in a redirection
# such as 2>&1 does not. Sets COMMAND_SEGMENTS.
#
# @param  {string}  command
#     The full shell command line from the tool call.
split_command_segments() {
	# Shell command to split into executable segments.
	local command="$1"
	# Text collected for the current segment.
	local current_segment=""
	# Current character being inspected.
	local character=""
	# Active single- or double-quote delimiter, if any.
	local quote=""
	# Whether the previous character escaped the current one.
	local escaped=false
	# Current character position in the command.
	local index=0
	# Number of characters in the command.
	local command_length="${#command}"

	COMMAND_SEGMENTS=()

	while (( index < command_length )); do
		character="${command:index:1}"
		if [[ "$escaped" == true ]]; then
			escaped=false
		elif [[ "$character" == "\\" && "$quote" != "'" ]]; then
			escaped=true
		elif [[ -n "$quote" ]]; then
			if [[ "$character" == "$quote" ]]; then
				quote=""
			fi
		elif [[ "$character" == "'" || "$character" == '"' ]]; then
			quote="$character"
		elif [[ "$character" == "&" || "$character" == "|" || "$character" == ";" || "$character" == $'\n' ]]; then
			# An ampersand after > or <, or before >, belongs to a redirection.
			if [[ "$character" == "&" && ( "${current_segment: -1}" == ">" || "${current_segment: -1}" == "<" || "${command:index+1:1}" == ">" ) ]]; then
				current_segment+="$character"
				index=$((index + 1))
				continue
			fi
			COMMAND_SEGMENTS+=("$current_segment")
			current_segment=""
			if [[ ( "$character" == "&" || "$character" == "|" ) && "${command:index+1:1}" == "$character" ]]; then
				index=$((index + 1))
			fi
			index=$((index + 1))
			continue
		fi
		current_segment+="$character"
		index=$((index + 1))
	done

	COMMAND_SEGMENTS+=("$current_segment")
}

# Sets COMMAND_WORDS to the words of one command, starting at its program name, with
# surrounding quotes and grouping brackets removed, so `(npx cypress run)` reads as
# `npx cypress run`.
#
# @param  {string}  command
#     One command from the command line, with no separators.
extract_command_words() {
	# Shell command to split into words.
	local command="$1"
	# Whitespace-delimited shell words from the command.
	local -a words=()
	# Current word being inspected.
	local word
	# Current position while removing command prefixes.
	local index=0
	# Position of the final command word while removing closing brackets.
	local last_index=0

	read -r -a words <<< "$command"
	while (( index < ${#words[@]} )); do
		word="${words[index]}"
		if [[ "$word" =~ ^[[:alpha:]_][[:alnum:]_]*= || "$word" == "command" || "$word" == "exec" ]]; then
			index=$((index + 1))
			continue
		fi
		if [[ "$word" == "env" ]]; then
			index=$((index + 1))
			while (( index < ${#words[@]} )); do
				word="${words[index]}"
				if [[ "$word" =~ ^[[:alpha:]_][[:alnum:]_]*= || "$word" == -* ]]; then
					index=$((index + 1))
					continue
				fi
				break
			done
			continue
		fi
		break
	done

	COMMAND_WORDS=("${words[@]:index}")

	for index in "${!COMMAND_WORDS[@]}"; do
		COMMAND_WORDS[index]="${COMMAND_WORDS[index]#\'}"
		COMMAND_WORDS[index]="${COMMAND_WORDS[index]%\'}"
		COMMAND_WORDS[index]="${COMMAND_WORDS[index]#\"}"
		COMMAND_WORDS[index]="${COMMAND_WORDS[index]%\"}"
	done

	while [[ "${COMMAND_WORDS[0]:-}" == \(* || "${COMMAND_WORDS[0]:-}" == \{* ]]; do
		COMMAND_WORDS[0]="${COMMAND_WORDS[0]:1}"
		if [[ -z "${COMMAND_WORDS[0]}" ]]; then
			COMMAND_WORDS=("${COMMAND_WORDS[@]:1}")
		fi
	done

	last_index=$(( ${#COMMAND_WORDS[@]} - 1 ))
	while (( last_index >= 0 )) && [[ "${COMMAND_WORDS[last_index]}" == *\) || "${COMMAND_WORDS[last_index]}" == *\} ]]; do
		COMMAND_WORDS[last_index]="${COMMAND_WORDS[last_index]%?}"
		if [[ -z "${COMMAND_WORDS[last_index]}" ]]; then
			COMMAND_WORDS=("${COMMAND_WORDS[@]:0:last_index}")
			last_index=$((last_index - 1))
		fi
	done
}

# Prints `playwright` or `cypress` when COMMAND_WORDS runs one, either directly, by
# path, or through npx, bunx, yarn, pnpm, uv run or npm exec.
# Returns 0 when it prints a browser runner, or 1 when there is none.
find_browser_runner() {
	# First executable word after shell prefixes.
	local first_word="${COMMAND_WORDS[0]:-}"
	# Basename used to match wrappers and direct runners.
	local first_command_name="${first_word##*/}"
	# Position of the runner after its package-manager wrapper.
	local runner_index=0
	# Wrapper subcommand or bare runner name.
	local wrapper_subcommand="${COMMAND_WORDS[1]:-}"
	# Browser runner name after wrapper options.
	local runner=""

	case "$first_command_name" in
		playwright|cypress) printf '%s' "$first_command_name"; return 0 ;;
		npx)
			runner_index=1
			while (( runner_index < ${#COMMAND_WORDS[@]} )); do
				case "${COMMAND_WORDS[runner_index]}" in
					-p|--package) runner_index=$((runner_index + 2)) ;;
					--) runner_index=$((runner_index + 1)); break ;;
					--package=*|-*) runner_index=$((runner_index + 1)) ;;
					*) break ;;
				esac
			done
			;;
		bunx) runner_index=1 ;;
		yarn|pnpm|uv|npm)
			# Only these wrapper forms start a browser runner. Others, such as
			# `npm run playwright`, run a package script and are left alone.
			case "$first_command_name:$wrapper_subcommand" in
				yarn:run|yarn:exec|pnpm:exec|pnpm:dlx|uv:run|npm:exec) runner_index=2 ;;
				yarn:*) runner_index=1 ;;
				pnpm:*)
					case "${wrapper_subcommand##*/}" in
						playwright|cypress) runner_index=1 ;;
						*) return 1 ;;
					esac
					;;
				*) return 1 ;;
			esac
			;;
		*) return 1 ;;
	esac

	while (( runner_index < ${#COMMAND_WORDS[@]} )) && [[ "${COMMAND_WORDS[runner_index]}" == -* ]]; do
		runner_index=$((runner_index + 1))
	done
	runner="${COMMAND_WORDS[runner_index]:-}"
	runner="${runner##*/}"

	[[ "$runner" == "playwright" || "$runner" == "cypress" ]] || return 1
	printf '%s' "$runner"
}

# Checks whether any command in REGISTRY_COMMANDS_JSON starts with the words of a
# registered command marked manual.
# Returns 0 for a manual match, or 1 when there is no match or agent-run is unavailable.
has_manual_registration() {
	# JSON response from agent-run.
	local list_json=""

	command -v agent-run >/dev/null 2>&1 || return 1

	list_json="$(cd "$working_directory" && agent-run list --json 2>/dev/null)" || return 1

	jq -e --argjson command_segments "$REGISTRY_COMMANDS_JSON" '
		.ok == true
		and (.data.commands | type == "array")
		and any(.data.commands[]?;
			. as $record
			| ($record.manual == true)
			and (($record.argv // null) | type == "array")
			and ((($record.argv // []) | length) > 0)
			and any($command_segments[];
				. as $command_words
				| (($command_words | length) >= ($record.argv | length))
				and (($command_words[0:($record.argv | length)]) == $record.argv)
			)
		)
	' <<< "$list_json" >/dev/null 2>&1 || return 1
}

# Refuses the tool call and tells the person the exact command to run themselves.
#
# @param  {string}  reason
#     What was found, shown in the message, such as `raw playwright command`.
block() {
	# Reason shown alongside the command to run manually.
	local reason="$1"

	printf 'guard-manual-commands: blocked %s. Run it yourself in a terminal: cd %q && %s\n' \
		"$reason" "$working_directory" "$command_str" >&2
	exit 2
}

split_command_segments "$command_str"

# Blocks the first browser runner and collects commands that are not everyday tools.
# command_segment holds one command from the line.
for command_segment in "${COMMAND_SEGMENTS[@]}"; do
	extract_command_words "$command_segment"
	[[ "${#COMMAND_WORDS[@]}" -gt 0 ]] || continue

	# The browser runner this command starts, if any.
	browser_runner=""
	if browser_runner="$(find_browser_runner)"; then
		block "raw $browser_runner command"
	fi

	# The program this command runs.
	first_word="${COMMAND_WORDS[0]}"
	# Skip everyday tools before looking up registered commands.
	case "${first_word##*/}" in
		""|:|true|false|cd|pwd|echo|printf|test|\[|command|env|export|unset|read|cat|head|tail|cut|sort|uniq|tr|sed|awk|grep|rg|find|ls|du|df|file|stat|git|mkdir|cp|mv|trash|chmod|touch|date|basename|dirname|sleep|which|type) continue ;;
	esac
	REGISTRY_FIELDS+=("${#COMMAND_WORDS[@]}" "${COMMAND_WORDS[@]}")
done

[[ "${#REGISTRY_FIELDS[@]}" -gt 0 ]] || exit 0

# The collected commands as a JSON list of word lists, the shape the registry check compares.
REGISTRY_COMMANDS_JSON="$(jq -cn --args '
	def groups:
		if length == 0 then []
		else (.[0] | tonumber) as $count
			| [.[1:($count + 1)]] + (.[($count + 1):] | groups)
		end;
	$ARGS.positional | groups
' -- "${REGISTRY_FIELDS[@]}")" || exit 0

if has_manual_registration; then
	block "manual-only command"
fi

exit 0
