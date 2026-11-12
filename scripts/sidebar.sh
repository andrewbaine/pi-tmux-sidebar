#!/usr/bin/env bash
# Interactive sidebar listing every pi pane on the tmux server.
#   j/k or ↓/↑  move     enter  jump to pane     r  mark all read     q  close
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/lib.sh"

SELF=${TMUX_PANE}
tmux set-option -pq -t "$SELF" @pi_sidebar 1
tmux select-pane -t "$SELF" -T "pi"

E=$'\033'
RESET="${E}[0m" DIM="${E}[2m" BOLD="${E}[1m" REV="${E}[7m"
C_YEL="${E}[33m" C_GRN="${E}[32m" C_RED="${E}[31m" C_MAG="${E}[35m" C_GRY="${E}[90m" C_CYN="${E}[36m"
frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)

sel=0
tick=0
panes=()

cleanup() { printf '%s' "${E}[?25h${E}[?1049l"; exit 0; }
trap cleanup EXIT INT TERM
trap 'render' WINCH
printf '%s' "${E}[?1049h${E}[?25l"

# Truncate to width (character aware with a UTF-8 locale).
fit() { local s=$1 w=$2; [ ${#s} -gt "$w" ] && s="${s:0:$((w - 1))}…"; printf '%s' "$s"; }

render() {
	local cols lines buf="" last_sess="" icon color label detail
	read -r lines cols < <(stty size 2>/dev/null)
	cols=${cols:-40} lines=${lines:-40}
	panes=()
	local rows=() n=0

	while IFS="$US" read -r pane sess widx wname visible path pid state since unread tool prompt name model ctx wait; do
		[ -z "$pane" ] && continue
		if pi_is_stale "$pid"; then pi_clear_pane "$pane"; continue; fi
		panes+=("$pane")
		case "$state" in
		working) icon=${frames[$((tick % 10))]} color=$C_YEL ;;
		waiting) icon="?" color=$C_MAG ;;
		done) icon="✓" color=$C_GRN ;;
		error) icon="✗" color=$C_RED ;;
		aborted) icon="■" color=$C_RED ;;
		*) icon="○" color=$C_GRY ;;
		esac
		[ "$unread" = 1 ] && [ "$state" != working ] && icon="●"

		if [ "$sess" != "$last_sess" ]; then
			rows+=("H${US}${sess}")
			last_sess=$sess
		fi
		label=${name:-$(basename "$path")}
		if [ "$state" = waiting ]; then detail="waiting: ${wait}"
		elif [ "$state" = working ] && [ -n "$tool" ]; then detail=$tool
		else detail=$prompt; fi
		rows+=("P${US}${n}${US}${icon}${US}${color}${US}${label}${US}${widx}:${wname}${US}$(pi_ago "$since")${US}${ctx}${US}${detail}${US}${unread}${US}${visible}")
		n=$((n + 1))
	done < <(pi_collect)

	[ $sel -ge $n ] && sel=$((n - 1))
	[ $sel -lt 0 ] && sel=0

	buf+="${BOLD} π agents${RESET}${C_GRY}  ${n} pane(s)${RESET}${E}[K"$'\n'
	buf+="${E}[K"$'\n'
	if [ $n -eq 0 ]; then
		buf+="${DIM} no pi sessions running${RESET}${E}[K"$'\n'
	fi

	local r kind idx ic col lab win ago cx det unr vis meta w
	for r in "${rows[@]}"; do
		IFS="$US" read -r kind idx ic col lab win ago cx det unr vis <<<"$r"
		if [ "$kind" = H ]; then
			buf+="${C_CYN}${BOLD} $(fit "$idx" $((cols - 2)))${RESET}${E}[K"$'\n'
			continue
		fi
		meta="${ago}"
		[ -n "$cx" ] && meta="${cx}% ${meta}"
		w=$((cols - 5 - ${#meta}))
		[ $w -lt 4 ] && w=4
		local pre="" post=""
		if [ "$idx" = "$sel" ]; then pre=$REV; post=$RESET; fi
		local labtxt; labtxt=$(fit "$lab" "$w")
		local pad=$((cols - 5 - ${#labtxt} - ${#meta}))
		[ $pad -lt 1 ] && pad=1
		local b=""; [ "$unr" = 1 ] && b=$BOLD
		buf+="${pre}  ${col}${ic}${RESET}${pre} ${b}${labtxt}${RESET}${pre}$(printf '%*s' $pad '')${C_GRY}${meta}${RESET}${pre} ${post}${E}[K"$'\n'
		[ -n "$det" ] && buf+="    ${DIM}$(fit "$det" $((cols - 5)))${RESET}${E}[K"$'\n'
	done

	buf+="${E}[J"
	printf '%s' "${E}[H${buf}"
	# Footer on the last line.
	printf '%s' "${E}[${lines};1H${C_GRY}$(fit " j/k preview ⏎ focus r read q quit" "$cols")${RESET}${E}[K"
}

# Show the selected agent's window right away; focus stays in the sidebar.
preview() {
	local n=${#panes[@]}
	[ $n -eq 0 ] && return
	[ $sel -ge $n ] && sel=$((n - 1))
	[ $sel -lt 0 ] && sel=0
	render # move the highlight before switching, so both land in the same frame
	pi_preview "${panes[$sel]}" "$SELF"
}

move() {
	sel=$((sel + $1))
	preview
}

# Start with the selection on the agent in the current window, if there is one.
render
win=$(tmux display-message -p -t "$SELF" '#{window_id}')
for i in "${!panes[@]}"; do
	if [ "$(tmux display-message -p -t "${panes[$i]}" '#{window_id}')" = "$win" ]; then
		sel=$i
		break
	fi
done

while true; do
	render
	tick=$((tick + 1))
	key=""
	if ! IFS= read -rsn1 -t 1 key; then continue; fi # timeout: just refresh
	case "$key" in
	j) move 1 ;;
	k) move -1 ;;
	g) sel=0 && preview ;;
	G) sel=9999 && preview ;;
	"$E")
		IFS= read -rsn2 -t 1 rest
		case "$rest" in
		"[A") move -1 ;;
		"[B") move 1 ;;
		esac
		;;
	"") # Enter
		[ -n "${panes[$sel]}" ] && pi_jump "${panes[$sel]}" "$SELF"
		;;
	r)
		for p in "${panes[@]}"; do tmux set-option -pqu -t "$p" @pi_unread; done
		;;
	q) exit 0 ;;
	esac
done
