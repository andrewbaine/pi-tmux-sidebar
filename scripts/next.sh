#!/usr/bin/env bash
# Jump to the next pi pane that needs attention:
# waiting for input first, then unread finished/errored panes, oldest first.
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/lib.sh"

best="" best_rank=9 best_since=0
while IFS="$US" read -r pane sess widx wname visible path pid state since unread rest; do
	[ -z "$pane" ] && continue
	pi_is_stale "$pid" && continue
	rank=9
	if [ "$state" = waiting ]; then rank=0
	elif [ "$unread" = 1 ]; then rank=1; fi
	[ $rank -eq 9 ] && continue
	[ "$visible" = 1 ] && continue
	if [ $rank -lt $best_rank ] || { [ $rank -eq $best_rank ] && [ "${since:-0}" -lt "$best_since" ]; }; then
		best=$pane best_rank=$rank best_since=${since:-0}
	fi
done < <(pi_collect)

if [ -n "$best" ]; then
	pi_jump "$best"
else
	tmux display-message "pi: nothing needs attention"
fi
