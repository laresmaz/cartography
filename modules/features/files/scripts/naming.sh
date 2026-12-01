# shellcheck shell=bash
# Helpers frn and frnphoto share; default.nix puts this file in front of each script.

# Stops with a message and an exit status, 1 unless given.
die() {
  echo "${0##*/}: $1" >&2
  exit "${2:-1}"
}

# The folder under root, created only with --new, so a typo never forks off a second folder (Legal/Luz vs Legal/LuzH).
destination() {
  local dir="$1/$2" new=$3
  if [[ ! -d $dir ]]; then
    [[ $new == 1 ]] || die "destination folder does not exist: $dir (pass --new to create it)"
    mkdir -p "$dir"
  fi
  echo "$dir"
}

# Lowercase letters, digits and hyphens; Spanish accents become their plain letter, since tr cannot lowercase them.
slugify() {
  printf '%s' "$1" |
    sed -e 's/á/a/g; s/é/e/g; s/í/i/g; s/ó/o/g; s/ú/u/g; s/ñ/n/g; s/ü/u/g' \
      -e 's/Á/a/g; s/É/e/g; s/Í/i/g; s/Ó/o/g; s/Ú/u/g; s/Ñ/n/g; s/Ü/u/g' |
    tr '[:upper:]' '[:lower:]' |
    sed -E 's/[[:space:]_]+/-/g; s/[^a-z0-9-]//g; s/-+/-/g; s/^-+//; s/-+$//'
}

# The file's extension in lowercase with its dot, or nothing; read from the name alone, so a dotted folder never counts.
extension() {
  local name=${1##*/}
  if [[ $name == *.* ]]; then
    printf '.%s' "${name##*.}" | tr '[:upper:]' '[:lower:]'
  fi
}

# Shows the move, asks once, and moves without ever overwriting.
confirm_move() {
  printf '\n  %s\n    -> %s\n\n' "${1##*/}" "$2"
  read -r -p "Proceed? [y/N] " answer || answer=""
  if [[ ! $answer =~ ^[Yy]$ ]]; then
    echo "Aborted."
    exit 0
  fi
  mv --no-clobber -- "$1" "$2"
  echo "Moved."
}
