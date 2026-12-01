# solo-terminal: a terminal alone on a workspace sits small and centred, while other lone apps keep the normal layout.
# Follows Hyprland's events and gives big outer gaps to just the workspaces whose only tiled window is a terminal.

SOLO_GAPS="180 460" # top and bottom, left and right, in pixels
TERMINALS='^(com\.mitchellh\.ghostty|dev\..+)$' # Ghostty, including dev's windows, which get their own classes

main() {
  read_normal_gaps
  declare -gA small=()
  apply
  # Process substitution, not a pipe, so the loop runs in this shell and keeps track of the workspaces made small.
  while read -r event; do
    case "${event%%>>*}" in
      configreloaded)
        small=() # a reload drops the gaps set here, and may bring new normal ones
        read_normal_gaps
        apply
        ;;
      openwindow | closewindow | movewindow | movewindowv2 | changefloatingmode) apply ;;
    esac
  done < <(socat -U - "UNIX-CONNECT:$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock")
  # The event stream ended, not this script's choice: fail so systemd's Restart=on-failure brings it back.
  echo "solo-terminal: Hyprland's event socket closed" >&2
  exit 1
}

# The gaps a workspace gets back once it stops being small: Hyprland's own setting.
read_normal_gaps() {
  normal=$(hyprctl getoption general:gaps_out -j | jq -r .custom)
}

# Makes the workspaces whose only tiled window is a terminal small, and puts the normal gaps back on the others.
apply() {
  solo=$(solo_terminal_workspaces)
  for ws in $solo; do
    [ -n "${small[$ws]:-}" ] && continue
    set_gaps "$ws" "$SOLO_GAPS"
    small[$ws]=1
  done
  for ws in "${!small[@]}"; do
    grep -qx "$ws" <<<"$solo" && continue
    set_gaps "$ws" "$normal"
    unset "small[$ws]"
  done
}

# The ids of normal workspaces (special ones are negative) with exactly one tiled window, a terminal.
solo_terminal_workspaces() {
  hyprctl clients -j | jq -r --arg terminals "$TERMINALS" '
    map(select((.floating | not) and .workspace.id > 0))
    | group_by(.workspace.id)[]
    | select(length == 1 and (.[0].class | test($terminals)))
    | .[0].workspace.id'
}

# Gives one workspace its own outer gaps, through a workspace rule that wins over the general setting.
set_gaps() {
  hyprctl -q keyword workspace "$1, gapsout:$2"
}

main "$@"
