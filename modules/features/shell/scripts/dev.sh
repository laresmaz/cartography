# dev [repo] [profile]: Neovim here and, beside it, the repo's tmux session (focus, shared tangent, .dev daemons).
# dev down [repo] stops the daemons with Ctrl+C.

TODO_NOTE="$HOME/Notes/SecoundBrain/The Dump/TODO.md"
TANGENT=tangent
# .dev files approved to run, one `sha256sum` line each, so a changed or cloned .dev asks again.
TRUSTED="${XDG_STATE_HOME:-$HOME/.local/state}/dev/trusted"

main() {
  if [ "${1:-}" = down ]; then
    stop_daemons "${2:-}"
    return
  fi
  parse_args "$@"
  session=$(session_for "$root")
  check_ssh_keys
  start_spotify_app
  wait_for_restore
  tangent_window=$(ensure_tangent)
  ensure_session "$session" "$root" "$profile"
  link_tangent "$session" "$tangent_window"
  tmux select-window -t "=$session:focus"
  # A window class per session, so a second dev for the same repo reuses its tmux window instead of opening another.
  id=${session#default-}
  [ -n "$(addresses "dev.tmux.$id")" ] || open_tmux_beside "$session" "$root" "$id"
  cd "$root" || exit
  # Plain nvim opens LazyVim's dashboard; nvim . would fill the window with the explorer instead of its sidebar.
  exec nvim
}

# Sends Ctrl+C to each daemon pane of the repo's session, so servers and databases shut down cleanly.
stop_daemons() {
  session=$(session_for "$(find_repo "$1")")
  tmux has-session -t "=$session" 2>/dev/null || {
    echo "dev: no $session session to stop" >&2
    exit 1
  }
  panes=$(tmux list-panes -t "=$session:daemon" -F '#{pane_id}' 2>/dev/null) ||
    {
      echo "dev: $session has no daemon window (it was opened before dev made one)" >&2
      exit 1
    }
  for pane in $panes; do
    tmux send-keys -t "$pane" C-c
  done
}

# Sets root and profile: a single argument is a profile when this repo's .dev has it, otherwise a repo.
parse_args() {
  profile=""
  if [ "$#" -ge 2 ]; then
    root=$(find_repo "$1")
    profile=$2
  elif [ "$#" -eq 1 ] && here=$(find_repo "" 2>/dev/null) && [ -f "$here/.dev" ] && profiles "$here/.dev" | grep -qxF "$1"; then
    root=$here
    profile=$1
  else
    root=$(find_repo "${1:-}")
  fi
}

# The git root of the given repo (a zoxide name) or of the current folder.
find_repo() {
  dir=$PWD
  if [ -n "$1" ]; then
    dir=$(zoxide query "$1") || {
      echo "dev: no folder matches '$1'" >&2
      exit 1
    }
  fi
  git -C "$dir" rev-parse --show-toplevel 2>/dev/null || {
    echo "dev: $dir is not in a git repo" >&2
    exit 1
  }
}

# The profile names in a .dev, the [section] headers in order.
profiles() {
  sed -n 's/^\[\(.*\)\][[:space:]]*$/\1/p' "$1"
}

# The repo's tmux session name: default-<folder>, plus a short path hash when another folder already owns it.
session_for() {
  local root=$1 name base owner
  name=$(basename "$root")
  base="default-${name//[^A-Za-z0-9_-]/_}" # tmux would turn . and : into _ anyway; the window class needs the rest too
  owner=$(tmux show-options -qv -t "=$base:" @dev_root 2>/dev/null)
  if [ -n "$owner" ] && [ "$owner" != "$root" ]; then
    echo "$base-$(printf '%s' "$root" | sha256sum | cut -c1-6)"
  else
    echo "$base"
  fi
}

# Warns up front when Proton Pass's SSH agent can't sign, so git push doesn't fail mid-session.
check_ssh_keys() {
  local rc=0
  ssh-add -l >/dev/null 2>&1 || rc=$?
  # ssh-add exits 1 when the agent has no keys and 2 when there is no agent to ask.
  case "$rc" in
    1) echo "dev: the Proton Pass SSH agent has no keys; git push will fail until you run pass-cli login" >&2 ;;
    2) echo "dev: the Proton Pass SSH agent isn't running; it retries every 10 seconds, see journalctl --user -u proton-pass-ssh-agent" >&2 ;;
  esac
}

# Starts the official Spotify app hidden, for spotify_player to play through; Spotify refuses librespot its keys.
start_spotify_app() {
  # Nix renames the process (.spotify-wrapped), so look for its window instead.
  [ -n "$(addresses spotify)" ] || hyprctl -q dispatch exec "[workspace special:spotify silent] spotify"
}

# The addresses of open windows of one class, sorted for comm.
addresses() {
  hyprctl clients -j | jq -r --arg class "$1" '.[] | select(.class == $class) | .address' | sort
}

# Starts tmux if needed and waits out continuum's restore, which otherwise rebuilds tangent alongside dev.
wait_for_restore() {
  if ! tmux has-session 2>/dev/null; then
    # shortcut: without a resurrect save, this placeholder session "0" stays; resurrect removes it after a restore.
    tmux new-session -d
    sleep 1.5 # continuum starts the restore a second after tmux
  fi
  for _ in $(seq 150); do
    pgrep -f 'continuum_restore.sh|resurrect/scripts/restore.sh' >/dev/null || return 0
    sleep 0.1
  done
}

# Makes sure the shared tangent session runs spotify_player over the TODO note, and prints its window's id.
ensure_tangent() {
  if ! tmux has-session -t "=$TANGENT" 2>/dev/null; then
    top=$(tmux new-session -d -P -F '#{pane_id}' -s "$TANGENT" -n tangent -c "$HOME")
    bottom=$(tmux split-window -v -l 50% -P -F '#{pane_id}' -t "$top" -c "$(dirname "$TODO_NOTE")")
    keep_height "$bottom" 50%
    # Typed into the shells, so quitting a program keeps its window; tmux holds the keys until a new shell is ready.
    tmux send-keys -t "$top" spotify_player Enter
    tmux send-keys -t "$bottom" "nvim '$TODO_NOTE'" Enter
  else
    shape_tangent "=$TANGENT:tangent"
    start_if_missing "=$TANGENT:tangent" spotify_player first spotify_player
    start_if_missing "=$TANGENT:tangent" nvim last "nvim '$TODO_NOTE'"
  fi
  tmux display-message -p -t "=$TANGENT:tangent" '#{window_id}'
}

# Puts a pane back to the given share of its window's height whenever the window changes size.
keep_height() {
  # Windows start detached at 80x24 and lose their proportions on attach; dragging a divider is not a resize.
  tmux set-hook -w -t "$1" window-resized "resize-pane -t $1 -y $2"
}

# Brings tangent back to its two panes, spotify_player and the note half each, whatever shape a restore left it in.
shape_tangent() {
  local window=$1
  # With one pane, first and last would be the same and the note's command would be typed into spotify_player.
  if [ "$(tmux display -p -t "$window" '#{window_panes}')" -lt 2 ]; then
    tmux split-window -d -v -t "$window" -c "$(dirname "$TODO_NOTE")"
  fi
  # Only empty shells are closed, middle ones first, so nothing running is ever lost.
  while [ "$(tmux display -p -t "$window" '#{window_panes}')" -gt 2 ]; do
    panes=$(tmux list-panes -t "$window" -F '#{pane_id} #{pane_current_command}')
    idle=$(sed '$d' <<<"$panes" | grep -E ' (zsh|bash|sh)$' | cut -d' ' -f1) # the last pane is the note's
    extra=$(grep -vx "$(head -1 <<<"$panes" | cut -d' ' -f1)" <<<"$idle" | head -1)
    extra=${extra:-$(head -1 <<<"$idle")}
    [ -n "$extra" ] || {
      echo "dev: tangent has extra panes running programs; close them yourself" >&2
      break
    }
    tmux kill-pane -t "$extra"
  done
  bottom=$(tmux list-panes -t "$window" -F '#{pane_id}' | tail -1)
  tmux resize-pane -t "$bottom" -y 50%
  keep_height "$bottom" 50%
}

# Types a command into the window's first or last pane once it sits at a prompt, unless the program already runs.
start_if_missing() {
  local window=$1 program=$2 which=$3 command=$4
  # A pane tmux-resurrect is still restoring is not at its prompt yet, so wait up to three seconds for it.
  for _ in $(seq 30); do
    panes=$(tmux list-panes -t "$window" -F '#{pane_id} #{pane_current_command}')
    grep -q " $program\$" <<<"$panes" && return
    if [ "$which" = first ]; then line=$(head -1 <<<"$panes"); else line=$(tail -1 <<<"$panes"); fi
    case "${line#* }" in
    zsh | bash | sh)
      tmux send-keys -t "${line%% *}" "$command" Enter
      return
      ;;
    esac
    sleep 0.1
  done
  echo "dev: could not start $program; its pane is busy with ${line#* }" >&2
}

# Makes sure the repo's session has focus (claude -c 70% over a shell) and the daemon window, restored or not.
ensure_session() {
  local session=$1 root=$2 profile=$3
  if ! tmux has-session -t "=$session" 2>/dev/null; then
    top=$(tmux new-session -d -P -F '#{pane_id}' -s "$session" -n focus -c "$root")
    tmux split-window -v -l 15% -t "$top" -c "$root"
    tmux select-pane -t "$top"
    keep_height "$top" 85%
    tmux send-keys -t "$top" "claude -c" Enter
  else
    # tmux-resurrect brings back windows and folders but not programs, so start what is missing.
    start_if_missing "=$session:focus" claude first "claude -c"
  fi
  # Which folder owns this name; restores drop it, and an unclaimed session counts as this repo's.
  tmux set-option -t "=$session:" @dev_root "$root"
  if ! tmux list-windows -t "=$session" -F '#{window_name}' | grep -qx daemon; then
    start_daemons "$session" "$root" "$profile"
  elif [ -n "$profile" ]; then
    switch_daemons "$session" "$root" "$profile"
  fi
}

# Adds the daemon window: a pane per command of the chosen .dev profile (at least two), stacked evenly.
start_daemons() {
  local session=$1 root=$2 profile=$3
  local file="$root/.dev" commands=() daemon_panes
  if [ -f "$file" ] && trusted "$file"; then
    mapfile -t commands < <(profile_commands "$file" "$profile")
  fi
  first=$(tmux new-window -d -P -F '#{pane_id}' -t "=$session:" -n daemon -c "$root")
  daemon_panes=("$first")
  while [ "${#daemon_panes[@]}" -lt "${#commands[@]}" ] || [ "${#daemon_panes[@]}" -lt 2 ]; do
    daemon_panes+=("$(tmux split-window -d -v -P -F '#{pane_id}' -t "${daemon_panes[-1]}" -c "$root")")
  done
  tmux select-layout -t "$first" even-vertical
  for i in "${!commands[@]}"; do
    tmux send-keys -t "${daemon_panes[$i]}" "${commands[$i]}" Enter
  done
}

# Whether this .dev may run: approved before as it is now, or approved here after showing what it would run.
trusted() {
  local file=$1
  hash=$(sha256sum "$file")
  grep -qxF "$hash" "$TRUSTED" 2>/dev/null && return 0
  echo "dev: $file is new or changed and would run:" >&2
  sed 's/^/  /' "$file" >&2
  read -r -p "Run these in the daemon panes from now on? [y/N] " answer || answer=""
  [ "$answer" = y ] || {
    echo "dev: not running them; the daemon panes start as plain shells" >&2
    return 1
  }
  mkdir -p "$(dirname "$TRUSTED")"
  echo "$hash" >>"$TRUSTED"
}

# The commands of one .dev profile, the first one when none is named; a .dev without sections is one profile.
profile_commands() {
  local file=$1 wanted=$2
  if [ -z "$(profiles "$file")" ]; then
    grep -v -e '^[[:space:]]*$' -e '^[[:space:]]*#' "$file"
    return
  fi
  wanted=${wanted:-$(profiles "$file" | head -1)}
  profiles "$file" | grep -qxF "$wanted" ||
    {
      echo "dev: $file has no [$wanted] profile; it has: $(profiles "$file" | tr '\n' ' ')" >&2
      return
    }
  awk -v wanted="$wanted" '
    /^\[.*\][[:space:]]*$/ { name = $0; sub(/^\[/, "", name); sub(/\][[:space:]]*$/, "", name); inside = (name == wanted); next }
    inside && !/^[[:space:]]*(#|$)/' "$file"
}

# Replaces the daemon window with another profile, but only while every daemon pane sits idle at a prompt.
switch_daemons() {
  local session=$1 root=$2 profile=$3
  # Busy means child processes: a ( ... ) wrapper still shows as zsh, so the pane's command name is not enough.
  for shell in $(tmux list-panes -t "=$session:daemon" -F '#{pane_pid}'); do
    if pgrep -P "$shell" >/dev/null; then
      echo "dev: daemons are still running; dev down first to switch to $profile" >&2
      return
    fi
  done
  tmux kill-window -t "=$session:daemon"
  start_daemons "$session" "$root" "$profile"
}

# Links the shared tangent window after focus, dropping any copy tmux-resurrect restored as a separate window.
link_tangent() {
  local session=$1 shared=$2
  tmux list-windows -t "=$session" -F '#{window_id} #{window_name}' | while read -r id window; do
    if [ "$window" = tangent ] && [ "$id" != "$shared" ]; then
      tmux kill-window -t "$id"
    fi
  done
  if ! tmux list-windows -t "=$session" -F '#{window_id}' | grep -qx "$shared"; then
    tmux link-window -a -s "$shared" -t "=$session:focus"
  fi
}

# Opens the tmux session in a Ghostty window to the right of this terminal and gives this one 70% of the width.
open_tmux_beside() {
  local session=$1 root=$2 id=$3
  here=$(hyprctl activewindow -j | jq -r .address)
  # Dwindle opens a new window on the side the mouse is on; this keeps the tmux window to the right.
  hyprctl -q dispatch layoutmsg preselect r
  # Hyprland's children lack the shell's TMUX_TMPDIR, so a bare tmux there would look for another server.
  socket=$(tmux display-message -p '#{socket_path}')
  open_window "dev.tmux.$id" "ghostty --class=dev.tmux.$id --working-directory='$root' -e tmux -S '$socket' attach -t '=$session'" >/dev/null
  hyprctl -q dispatch focuswindow "address:$here"
  # Hyprland 0.55 moved splitratio under layoutmsg and takes only a change: 1.0 (even) + 0.4 gives this terminal 70%.
  result=$(hyprctl dispatch layoutmsg splitratio 0.4)
  [ "$result" = ok ] || echo "dev: could not set the 70/30 split: $result" >&2
}

# Launches a window and prints its Hyprland address once it appears, waiting up to five seconds.
open_window() {
  local class=$1 command=$2
  # Its own window class keeps it out of Ghostty's single running instance.
  before=$(addresses "$class")
  hyprctl -q dispatch exec "$command"
  for _ in $(seq 50); do
    new=$(comm -13 <(echo "$before") <(addresses "$class") | head -1)
    [ -n "$new" ] && {
      echo "$new"
      return
    }
    sleep 0.1
  done
  echo "dev: no $class window appeared" >&2
  exit 1
}

main "$@"
