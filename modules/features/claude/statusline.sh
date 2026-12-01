#!/usr/bin/env bash
# Claude Code's status line: persona, model, output style and context use, as rounded powerline segments.
# Reads the session JSON on stdin; default.nix sets the C_<name> Catppuccin colours in front of this file.

CAP_LEFT=$'\xee\x82\xb6'
CAP_RIGHT=$'\xee\x82\xb4'
ICON_MODEL=$'\xf3\xb0\x9a\xa9'

main() {
  IFS=$'\x1f' read -r model style pct agent < <(jq -r '[
    .model.display_name,
    (.output_style.name // "default"),
    (.context_window.used_percentage | if . == null then "" else floor end),
    (.agent.name // "")
  ] | map(tostring) | join("\u001f")')
  persona_segment "$agent"
  context_segment "$pct"
  render "$persona" "$C_red|$ICON_MODEL $model" "$C_peach|🎀 $style" "$context"
}

# Sets persona to the agent's colour and label, as colour|text.
persona_segment() {
  case "$1" in
    dev) persona="$C_mauve|👾 Dev" ;;
    secretary) persona="$C_pink|💌 Secretary" ;;
    "") persona="$C_lavender|🐾 Claude" ;;
    *) persona="$C_lavender|✨ ${1^}" ;;
  esac
}

# Sets context to an eight-cell bar, the percentage and a mood, coloured green to red as the window fills.
context_segment() {
  local pct=$1 colour mood filled bar=""
  if [ -z "$pct" ]; then
    context="$C_teal|▱▱▱▱▱▱▱▱ new (｡•ᴗ•｡)"
    return
  fi
  if ((pct < 45)); then
    colour=$C_green mood='(｡•ᴗ•｡)'
  elif ((pct < 70)); then
    colour=$C_yellow mood='(・_・;)'
  else
    colour=$C_red mood='(×﹏×)'
  fi
  filled=$(((pct * 8 + 50) / 100))
  ((filled > 8)) && filled=8
  for ((i = 0; i < 8; i++)); do
    if ((i < filled)); then bar+="▰"; else bar+="▱"; fi
  done
  context="$colour|$bar $pct% $mood"
}

# Prints the colour|text segments joined by rounded caps, each cap in the colour of the segment before it.
render() {
  local crust out="" prev="" bg
  crust=$(rgb "$C_crust")
  for segment in "$@"; do
    bg=$(rgb "${segment%%|*}")
    if [ -z "$prev" ]; then
      out+=$'\e[22m\e[38;2;'"${bg}m${CAP_LEFT}"
    else
      out+=$'\e[22m\e[38;2;'"${prev};48;2;${bg}m${CAP_RIGHT}"
    fi
    out+=$'\e[22m\e[38;2;'"${crust};48;2;${bg}m ${segment#*|} "
    prev=$bg
  done
  out+=$'\e[0m\e[22m\e[38;2;'"${prev}m${CAP_RIGHT}"$'\e[0m'
  printf '%s\n' "$out"
}

# Turns #rrggbb into the r;g;b form terminal colour codes take.
rgb() {
  local h=${1#\#}
  printf '%d;%d;%d' "0x${h:0:2}" "0x${h:2:2}" "0x${h:4:2}"
}

main "$@"
