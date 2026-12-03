#!/usr/bin/env bash
# Sends an Orchestrator's closing message back for correction before Claude stops.
# It catches a request to commit with no **Commit message** label and text block,
# and bold labels outside the fixed list in the Orchestrator closing template
# (teams/hcom/roles/orchestrator.md).

set -euo pipefail

# The label that must sit directly above the commit message's text block.
readonly COMMIT_LABEL='Commit message'
# The bold labels a closing message may use for things the human must act on, in
# template order. Over to you and numbered request labels are allowed separately.
readonly -a CLOSING_LABELS=('Please run' "$COMMIT_LABEL" 'Files to commit' 'Clean up' 'Resume with')

# Prints a block decision naming the fix when the reply breaks the closing layout,
# and prints nothing otherwise.
main() {
	# Only Orchestrators write closing messages.
	is_orchestrator || return 0
	command -v jq >/dev/null 2>&1 || return 0

	# The Stop event details Claude sends on standard input.
	local input
	input="$(cat)"
	# A reply that was already sent back once may finish, so the hook cannot loop.
	if printf '%s' "$input" | jq -e '.stop_hook_active == true' >/dev/null 2>&1; then
		return 0
	fi

	# The reply that just ended. It comes from the Stop event, not the transcript
	# file, because Claude may not have finished writing the transcript yet.
	local reply
	reply="$(last_reply "$input")" || return 0
	[[ -n "$reply" ]] || return 0

	# The correction Claude needs to make, if any.
	local reason
	reason="$(find_missing_commit_block "$reply")"
	if [[ -z "$reason" ]]; then
		reason="$(find_unsupported_label "$reply")"
	fi
	if [[ -n "$reason" ]]; then
		jq -n --arg reason "$reason" '{decision: "block", reason: $reason}'
	fi
}

# Returns success when this agent is an Orchestrator. AGENT_TEAM_ROLE, set by
# agent-team, decides when present; otherwise the HCOM tag does, matching
# src/hooks/shared/tool-call-checkpoint.sh.
is_orchestrator() {
	if [[ -n "${AGENT_TEAM_ROLE+set}" ]]; then
		[[ "$AGENT_TEAM_ROLE" == orchestrator ]]
		return
	fi

	case "${HCOM_TAG:-}" in
		orchestrator|*-orchestrator) return 0 ;;
		*) return 1 ;;
	esac
}

# Prints the reply that just ended, or nothing when the Stop event has none.
#
# @param  {string}  input
#     The JSON input supplied by Claude.
last_reply() {
	# The JSON input supplied by Claude.
	local input="$1"

	printf '%s' "$input" | jq -r '.last_assistant_message // empty' 2>/dev/null
}

# Prints the fix when the Over to you request asks for a commit but no
# **Commit message** label is followed directly by a text code block.
#
# @param  {string}  reply
#     The final response text to check.
find_missing_commit_block() {
	# The final response text to check.
	local reply="$1"
	# Whether the previous line was the **Commit message** label.
	local expect_text_block=false
	# Whether the reply has a correctly placed commit message block.
	local has_commit_block=false
	# Whether the current blockquote contains the Over to you request.
	local in_request=false
	# Whether that request mentions a commit.
	local requests_commit=false
	# Whether the current visible line is quoted.
	local quoted
	# One visible line from the response.
	local visible
	# The request line in lowercase with negated commit phrases removed.
	local lower_visible
	# Matches commit, commits, committed or committing as a whole word.
	local commit_pattern='(^|[^[:alpha:]])commit(s|ted|ting)?([^[:alpha:]]|$)'
	# Phrases that say not to commit, such as "nothing to commit", "don't commit" or "won't commit".
	# They are removed before looking for a commit request, so a later "then
	# commit" on the same line still counts.
	local negated_commit='(nothing to|(don|won|doesn)[^[:space:]]{0,3}t|not)[[:space:]]+commit'

	while IFS=$'\t' read -r quoted visible; do
		if [[ "$expect_text_block" == true && "$visible" == '```text' && "$quoted" == false ]]; then
			has_commit_block=true
		fi
		expect_text_block=false

		if [[ "$quoted" == false ]]; then
			in_request=false
		elif [[ "$visible" == '**Over to you**'* || "$visible" == '**Over to you:**'* ]]; then
			in_request=true
		fi
		if [[ "$in_request" == true ]]; then
			lower_visible="$(printf '%s' "$visible" | tr '[:upper:]' '[:lower:]' | sed -E "s/$negated_commit//g")"
			if [[ "$lower_visible" =~ $commit_pattern ]]; then
				requests_commit=true
			fi
		fi

		if [[ "$visible" == "**$COMMIT_LABEL**" && "$quoted" == false ]]; then
			expect_text_block=true
		fi
	done < <(visible_lines "$reply")

	if [[ "$requests_commit" == true && "$has_commit_block" == false ]]; then
		printf 'Add a **%s** line directly followed by a ```text code block before asking the human to commit.\n' "$COMMIT_LABEL"
	fi
}

# Prints the fix when a closing message has a line starting with a bold label
# outside the fixed list. Replies with no closing label and no "Marked complete"
# line, such as chunk proposals, are left alone because they use their own labels.
#
# @param  {string}  reply
#     The final response text to check.
find_unsupported_label() {
	# The final response text to check.
	local reply="$1"
	# Whether the reply contains a closing-message marker.
	local is_closing=false
	# The first unsupported label, if any.
	local invalid_label=""
	# Whether the line is quoted; quoted labels follow the same rules.
	local quoted
	# One visible line from the response.
	local visible
	# A bold label captured at the start of a line.
	local label
	# Matches a bold label at the start of a visible line.
	local label_pattern='^\*\*([^*]+)\*\*'
	# The bold label without its optional trailing colon.
	local bare_label
	# The fixed labels as a comma-separated list for the correction reason.
	local allowed_labels

	while IFS=$'\t' read -r quoted visible; do
		if [[ "$visible" == 'Marked complete:'* || "$visible" == 'Nothing marked complete.'* ]]; then
			is_closing=true
		fi

		if [[ "$visible" =~ $label_pattern ]]; then
			label="${BASH_REMATCH[1]}"
			bare_label="${label%:}"
			# A fixed label marks a closing message only when it stands alone on its
			# line, as the template places it, not when it opens a sentence.
			if [[ "$visible" == "**$label**" ]] && is_fixed_label "$bare_label"; then
				is_closing=true
			fi
			if ! is_fixed_label "$label" && [[ "$label" != 'Over to you' && "$label" != 'Over to you:' && ! "$label" =~ ^[0-9]+\.$ && -z "$invalid_label" ]]; then
				invalid_label="$label"
			fi
		fi
	done < <(visible_lines "$reply")

	if [[ "$is_closing" == true && -n "$invalid_label" ]]; then
		allowed_labels="$(printf '%s, ' "${CLOSING_LABELS[@]}")"
		printf 'Remove the bold label "**%s**" from the closing message; use only %sOver to you and numbered request labels.\n' "$invalid_label" "$allowed_labels"
	fi
}

# Returns success when a label is one of the fixed closing labels.
#
# @param  {string}  label
#     The bold label without Markdown markers.
is_fixed_label() {
	# The bold label to look up.
	local label="$1"
	# One fixed closing label.
	local allowed_label

	for allowed_label in "${CLOSING_LABELS[@]}"; do
		[[ "$label" == "$allowed_label" ]] && return 0
	done
	return 1
}

# Prints each line outside fenced code as a quoted flag (true or false), a tab,
# and the text after any quote marker. Opening fence lines are printed too, so a
# caller can tell whether a code block follows a label directly.
#
# @param  {string}  reply
#     The final response text to scan.
visible_lines() {
	# The final response text to scan.
	local reply="$1"
	# One physical line from the response.
	local line
	# The line with leading whitespace and an optional quote marker removed.
	local visible
	# Whether the current line belongs to a blockquote.
	local quoted=false
	# The three-character marker for an open code fence.
	local fence=""

	while IFS= read -r line || [[ -n "$line" ]]; do
		visible="${line#"${line%%[![:space:]]*}"}"
		quoted=false
		if [[ "$visible" == '>'* ]]; then
			quoted=true
			visible="${visible#>}"
			visible="${visible# }"
		fi

		if [[ -n "$fence" ]]; then
			if [[ "$visible" == "$fence"* ]]; then
				fence=""
			fi
			continue
		fi
		if [[ "$visible" == '```'* || "$visible" == '~~~'* ]]; then
			fence="${visible:0:3}"
		fi
		printf '%s\t%s\n' "$quoted" "$visible"
	done <<< "$reply"
}

main "$@"
