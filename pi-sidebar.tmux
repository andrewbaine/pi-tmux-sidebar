#!/usr/bin/env bash
# TPM entry point:  set -g @plugin 'andrewbaine/pi-tmux-sidebar'
# Or manually:      run-shell /path/to/pi-tmux-sidebar/pi-sidebar.tmux
DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S="$DIR/scripts"

opt() {
	local v
	v=$(tmux show-option -gqv "$1")
	printf '%s' "${v:-$2}"
}

sidebar_key=$(opt @pi-sidebar-key e)
switcher_key=$(opt @pi-switcher-key E)
next_key=$(opt @pi-next-key N)

[ -n "$sidebar_key" ] && tmux bind-key "$sidebar_key" run-shell -b "bash '$S/toggle.sh'"
[ -n "$next_key" ] && tmux bind-key "$next_key" run-shell -b "bash '$S/next.sh'"
# Native tmux tree, filtered to panes running pi. Shows a live preview.
[ -n "$switcher_key" ] && tmux bind-key "$switcher_key" choose-tree -Z -f '#{@pi_state}' \
	-F '#{?pane_format,#{@pi_state}#{?@pi_unread, ●,} #{?@pi_name,#{@pi_name},#{b:pane_current_path}} #{@pi_tool},#{?window_format,#{window_name},}}' \
	"switch-client -t '%%' ; set-option -pqu -t '%%' @pi_unread"

# Clear "unread" when you focus a pane.
tmux set-hook -g 'pane-focus-in[42]' "set-option -pqu @pi_unread"

# Status-line summary.
if [ "$(opt @pi-status-right on)" = on ]; then
	cur=$(tmux show-option -gqv status-right)
	case "$cur" in
	*"$S/status.sh"*) ;;
	*) tmux set-option -g status-right "#(bash '$S/status.sh')$cur" ;;
	esac
	# Refresh often enough for the spinner without being wasteful.
	[ "$(tmux show-option -gqv status-interval)" -gt 2 ] 2>/dev/null && tmux set-option -g status-interval 2
fi
