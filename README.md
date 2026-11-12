# pi-tmux-sidebar

See what every [pi](https://pi.dev) agent is doing across all your tmux sessions, in a sidebar, a status-line summary, and a filtered switcher. It's like [tmux-agent-status](https://github.com/samleeney/tmux-agent-status) / [tmux-agent-sidebar](https://github.com/hiroppy/tmux-agent-sidebar), but for pi.

```
 π agents  3 pane(s)

 api
  ⠙ api                              34% 1m
    bash: npm test
  ● auth refactor                        1h
    refactor the auth module
 infra
  ? terraform
    waiting: Allow rm -rf?
```

## How it works

```
pi ── extension ──► tmux pane options (@pi_state, @pi_tool, …) ──► sidebar / status line / switcher
```

The pi extension writes its state to **tmux user options on its own pane** (`$TMUX_PANE`), so you don't need a daemon, cache files, or polling of processes. When the pane closes, the state goes with it. If pi crashes, the tmux scripts see that `@pi_pid` is gone and clean up.

| `@pi_state` | Meaning |
|---|---|
| `idle` | pi is open and has not run yet |
| `working` | agent run in progress (`@pi_tool` shows the current tool) |
| `waiting` | blocked on an extension dialog (confirm/select/input) |
| `done` / `error` / `aborted` | the run settled (`@pi_unread=1` until you look at the pane) |

## Install

### 1. pi extension

```bash
pi install /path/to/pi-tmux-sidebar        # or: git:github.com/andrewbaine/pi-tmux-sidebar
```

Or symlink it: `ln -s /path/to/pi-tmux-sidebar/extension ~/.pi/agent/extensions/tmux-sidebar`.

The extension does nothing outside tmux or in non-interactive modes (`pi -p`).

### 2. tmux plugin

With TPM:

```tmux
set -g @plugin 'andrewbaine/pi-tmux-sidebar'
```

Manual:

```tmux
run-shell /path/to/pi-tmux-sidebar/pi-sidebar.tmux
```

On macOS, `brew install bash` is recommended. The scripts work on bash 3.2, but the sidebar uses the Homebrew bash if it finds one.

## Usage

| Key | Action |
|---|---|
| `prefix + e` | Open the sidebar; if it is open, focus it; if it is focused, close it |
| `prefix + E` | Open the tmux tree switcher, filtered to pi panes, with a live preview |
| `prefix + N` | Jump to the next pane that needs you (waiting first, then unread done/error) |

In the sidebar: `j`/`k` or arrows move the selection and show that agent's window right away (the sidebar comes along and keeps focus). `Enter` moves the cursor into the agent's pane, `r` marks all as read, `q` closes. To get back to the sidebar, press `prefix + e` again, or use tmux's normal pane navigation.

Status line: `π ⠹2 ?1 ✓1 ✗1` means 2 working, 1 waiting, 1 finished but unread, 1 errored but unread.

## Options

```tmux
set -g @pi-sidebar-key "e"          # "" to disable
set -g @pi-switcher-key "E"         # note: overrides tmux's default "spread panes evenly"
set -g @pi-next-key "N"
set -g @pi-sidebar-width "40"
set -g @pi-sidebar-position "left"  # left | right
set -g @pi-sidebar-bash ""          # path to bash; auto-detected
set -g @pi-sidebar-follow "on"      # sidebar moves with you when you jump to another window
set -g @pi-status-right "on"        # prepend the summary to status-right
```

If you set `@pi-status-right off`, you can put the summary anywhere with `#(bash /path/to/pi-tmux-sidebar/scripts/status.sh)`.

## Scripting

Every field is a plain tmux format, so you can use it in your own status line or scripts:

```bash
tmux list-panes -a -f '#{@pi_state}' -F '#{session_name}:#{window_index} #{@pi_state} #{@pi_tool}'
```

Fields: `@pi_pid @pi_state @pi_since @pi_unread @pi_tool @pi_prompt @pi_name @pi_model @pi_ctx @pi_wait`.
