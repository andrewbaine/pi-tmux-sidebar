#!/usr/bin/env bash
# Shared helpers. Kept bash-3.2 compatible (macOS /bin/bash).

US=$'\037' # field separator (unit separator; never appears in tmux output)

# Emit one line per pi pane:
# pane_id US session US win_idx US win_name US visible US path US pid US state US
# since US unread US tool US prompt US name US model US ctx US wait
pi_collect() {
	tmux list-panes -a -f '#{@pi_state}' -F "#{pane_id}${US}#{session_name}${US}#{window_index}${US}#{window_name}${US}#{&&:#{pane_active},#{&&:#{window_active},#{session_attached}}}${US}#{pane_current_path}${US}#{@pi_pid}${US}#{@pi_state}${US}#{@pi_since}${US}#{@pi_unread}${US}#{@pi_tool}${US}#{@pi_prompt}${US}#{@pi_name}${US}#{@pi_model}${US}#{@pi_ctx}${US}#{@pi_wait}" 2>/dev/null
}

# Returns 0 if a pi process recorded on a pane is gone (pi crashed / was killed).
pi_is_stale() {
	[ -n "$1" ] && ! kill -0 "$1" 2>/dev/null
}

# Clear the published state of a pane whose pi process died.
pi_clear_pane() {
	local k args=()
	for k in pid state unread since tool prompt name model ctx wait; do
		[ ${#args[@]} -gt 0 ] && args+=(";")
		args+=(set-option -pqu -t "$1" "@pi_$k")
	done
	tmux "${args[@]}" 2>/dev/null
}

pi_ago() {
	local s=$(($(date +%s) - ${1:-0}))
	[ -z "$1" ] && { printf ''; return; }
	if [ $s -lt 60 ]; then printf '%ds' "$s"
	elif [ $s -lt 3600 ]; then printf '%dm' $((s / 60))
	elif [ $s -lt 86400 ]; then printf '%dh' $((s / 3600))
	else printf '%dd' $((s / 86400)); fi
}

pi_opt() {
	local v
	v=$(tmux show-option -gqv "$1" 2>/dev/null)
	printf '%s' "${v:-$2}"
}

# The tmux client currently showing pane $1 (so switch-client targets the
# right terminal even after the sidebar has moved between sessions).
pi_client_for() {
	local sess
	sess=$(tmux display-message -p -t "$1" '#{session_name}' 2>/dev/null) || return 1
	tmux list-clients -t "$sess" -F '#{client_activity} #{client_name}' 2>/dev/null |
		sort -rn | awk 'NR==1{print $2}'
}

# Switch the client to pane $1, bringing sidebar pane $2 along.
#   $3 = "preview": keep focus in the sidebar
#   $3 = "focus":   move focus into pane $1 and mark it read
#
# Everything that changes the screen is sent as ONE tmux command list, so tmux
# redraws once with the final layout. Separate commands each trigger a redraw,
# which shows in-between frames (e.g. the old window with the sidebar gone).
pi_switch() {
	local pane=$1 sidebar=$2 mode=$3
	local info win cur_win other follow pos width client flag=-hb
	local cmd=()

	# All lookups in one tmux call (queries don't redraw; they just cost a fork).
	# Fields are joined with $US on a single line so empty (unset) options can't
	# shift the others.
	info=$(tmux display-message -p -t "$pane" "#{window_id}${US}#{@pi-sidebar-follow}${US}#{@pi-sidebar-position}${US}#{@pi-sidebar-width}" \; \
		display-message -p -t "${sidebar:-$pane}" '#{window_id}' \; \
		list-panes -t "$pane" -F '#{?@pi_sidebar,#{pane_id},}' 2>/dev/null) || return 1
	{
		IFS="$US" read -r win follow pos width
		read -r cur_win
		other=
		while [ -z "$other" ] && read -r other; do :; done
	} <<<"$info"
	follow=${follow:-on} pos=${pos:-left} width=${width:-40}
	[ "$pos" = right ] && flag=-h

	if [ -n "$sidebar" ]; then
		client=$(pi_client_for "$sidebar")
		if [ "$win" != "$cur_win" ] && [ "$follow" = on ]; then
			[ -n "$other" ] && [ "$other" != "$sidebar" ] && cmd+=(kill-pane -t "$other" \;)
			cmd+=(join-pane -d "$flag" -f -l "$width" -s "$sidebar" -t "$pane" \;)
		fi
	fi

	cmd+=(switch-client ${client:+-c "$client"} -t "$pane")
	if [ "$mode" = focus ] || [ -z "$sidebar" ]; then
		cmd+=(\; select-pane -t "$pane" \; set-option -pqu -t "$pane" @pi_unread)
	else
		cmd+=(\; select-pane -t "$sidebar")
	fi
	# switch-client may resize the window to this client; pin the sidebar width.
	[ -n "$sidebar" ] && cmd+=(\; resize-pane -t "$sidebar" -x "$width")

	tmux "${cmd[@]}"
}

# Show pane $1's window in the client, keeping focus in sidebar $2.
pi_preview() { pi_switch "$1" "$2" preview; }

# Jump the client to pane $1 and focus it (works from a sidebar or a popup).
pi_jump() { pi_switch "$1" "$2" focus; }
