#!/usr/bin/env bash
# Compact status-line summary, e.g.  π ⠹2 ?1 ✓1
# Used via #(.../status.sh) in status-right.
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/lib.sh"

working=0 waiting=0 done_=0 err=0
while IFS="$US" read -r pane sess widx wname visible path pid state since unread rest; do
	[ -z "$pane" ] && continue
	if pi_is_stale "$pid"; then pi_clear_pane "$pane"; continue; fi
	# A finished pane you are looking at counts as read.
	if [ "$unread" = 1 ] && [ "$visible" = 1 ]; then
		tmux set-option -pqu -t "$pane" @pi_unread
		unread=
	fi
	case "$state" in
	working) working=$((working + 1)) ;;
	waiting) waiting=$((waiting + 1)) ;;
	done) [ "$unread" = 1 ] && done_=$((done_ + 1)) ;;
	error | aborted) [ "$unread" = 1 ] && err=$((err + 1)) ;;
	esac
done < <(pi_collect)

total=$((working + waiting + done_ + err))
[ $total -eq 0 ] && exit 0

frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
spin=${frames[$(($(date +%s) % 10))]}

out="#[fg=colour245]π"
[ $working -gt 0 ] && out+=" #[fg=yellow]${spin}${working}"
[ $waiting -gt 0 ] && out+=" #[fg=magenta,bold]?${waiting}#[nobold]"
[ $done_ -gt 0 ] && out+=" #[fg=green]✓${done_}"
[ $err -gt 0 ] && out+=" #[fg=red]✗${err}"
printf '%s#[default] ' "$out"
