#!/usr/bin/env bash
# Toggle the pi sidebar in the current window.
#   toggle.sh          open if absent, focus if present but not focused, close if focused
#   toggle.sh focus    focus it, opening if needed
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/lib.sh"

mode=${1:-toggle}
win=$(tmux display-message -p '#{window_id}')
existing=$(tmux list-panes -t "$win" -F '#{pane_id} #{@pi_sidebar}' | awk '$2=="1"{print $1; exit}')
active=$(tmux display-message -p '#{pane_id}')

if [ -n "$existing" ]; then
	if [ "$mode" = focus ] || [ "$existing" != "$active" ]; then
		tmux select-pane -t "$existing"
	else
		tmux kill-pane -t "$existing"
	fi
	exit 0
fi

width=$(pi_opt @pi-sidebar-width 40)
pos=$(pi_opt @pi-sidebar-position left)
bash=$(pi_opt @pi-sidebar-bash "")
if [ -z "$bash" ]; then
	for b in /opt/homebrew/bin/bash /usr/local/bin/bash bash; do
		command -v "$b" >/dev/null 2>&1 && { bash=$b; break; }
	done
fi

flag=-hb
[ "$pos" = right ] && flag=-h
tmux split-window "$flag" -f -l "$width" -t "$win" -c "#{pane_current_path}" \
	"LANG=${LANG:-en_US.UTF-8} exec $bash '$DIR/sidebar.sh'"
