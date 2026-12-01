# namecheck [--notify] [--stale-days N]: lists misnamed files in ~/Documents and ~/Photos, and old ones in ~/Downloads.
# Exits 1 when it finds any; the weekly timer passes --notify.

# frn and frnphoto's output: YYYY-MM-DD, then _HHMMSS for photos, a slug, a _N burst counter, and the extension.
NAME_PATTERN='^[0-9]{4}-[0-9]{2}-[0-9]{2}(_[0-9]{6})?(_[a-z0-9-]+)?(_[0-9]+)?\.[a-z0-9]+$'

main() {
  read_arguments "$@"
  mapfile -d '' misnamed < <(misnamed_files)
  mapfile -d '' stale < <(stale_downloads)
  report
}

# Prints the help text.
usage() {
  cat <<'EOF'
Usage: namecheck [--notify] [--stale-days N]

Checks ~/Documents and ~/Photos against the YYYY-MM-DD naming convention,
and flags files sitting unfiled in ~/Downloads for more than N days
(default 7). Exits non-zero if either check finds something.
EOF
}

# Sets notify and stale_days.
read_arguments() {
  notify=0 stale_days=7
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --notify) notify=1 ;;
      --stale-days)
        stale_days=${2:?--stale-days needs a number}
        shift
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        echo "namecheck: unknown argument: $1 (see --help)" >&2
        exit 2
        ;;
    esac
    shift
  done
}

# Files under ~/Documents and ~/Photos whose names break the convention, NUL-separated.
misnamed_files() {
  local roots=() path
  for root in "$HOME/Documents" "$HOME/Photos"; do
    [[ -d $root ]] && roots+=("$root")
  done
  [[ ${#roots[@]} -gt 0 ]] || return 0
  while IFS= read -r -d '' path; do
    [[ ${path##*/} =~ $NAME_PATTERN ]] || printf '%s\0' "$path"
  done < <(find "${roots[@]}" -type f -print0)
}

# Files left in ~/Downloads longer than stale_days, NUL-separated.
stale_downloads() {
  [[ -d $HOME/Downloads ]] || return 0
  find "$HOME/Downloads" -maxdepth 1 -type f -mtime "+$stale_days" -print0
}

# Lists what was found, notifies if asked, and exits 1 when anything was.
report() {
  if [[ ${#misnamed[@]} -eq 0 && ${#stale[@]} -eq 0 ]]; then
    echo "namecheck: all clear."
    exit 0
  fi
  if [[ ${#misnamed[@]} -gt 0 ]]; then
    echo "Naming convention violations (${#misnamed[@]}):"
    printf '  %s\n' "${misnamed[@]}"
  fi
  if [[ ${#stale[@]} -gt 0 ]]; then
    echo "Unfiled in Downloads for more than $stale_days days (${#stale[@]}):"
    printf '  %s\n' "${stale[@]}"
  fi
  if [[ $notify -eq 1 ]]; then
    # A timer firing with no graphical session has no notification bus; that is no reason to fail.
    notify-send namecheck "${#misnamed[@]} misnamed file(s), ${#stale[@]} stale Downloads file(s)" || true
  fi
  exit 1
}

main "$@"
