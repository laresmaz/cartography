# frn [--new] <dest-folder> <date> <descriptor> <file>, or frn <file> to be asked for each.
# Files a document under ~/Documents as YYYY-MM-DD_descriptor.ext.

DOCS_ROOT="$HOME/Documents"

main() {
  new=0
  if [[ ${1:-} == --new ]]; then
    new=1
    shift
  fi
  read_arguments "$@"
  dir=$(destination "$DOCS_ROOT" "$dest" "$new")
  date=$(parse_date "$date_in")
  slug=$(slugify "$descriptor")
  [[ -n $slug ]] || die "descriptor produced an empty name after slugifying: '$descriptor'" 2
  target="$dir/${date}_$slug$(extension "$file")"
  # Documents get a new descriptor rather than a counter, so two different papers never pass as one.
  [[ ! -e $target ]] || die "already exists, pick another descriptor: $target"
  confirm_move "$file" "$target"
}

# Prints the help text.
usage() {
  cat <<'EOF'
Usage:
  frn [--new] <dest-folder> <date> <descriptor> <file>
  frn <file>                       (interactive: prompts for dest/date/descriptor)

  <dest-folder>  path relative to ~/Documents, e.g. Legal/Sam
  <date>         YYYY-MM-DD, "today", or "auto" (use the file's mtime)
  <descriptor>   free text; gets lowercased and slugified
  --new          create <dest-folder> if it doesn't already exist
EOF
}

# Sets dest, date_in, descriptor and file from the four arguments, or asks for the first three.
read_arguments() {
  case $# in
    4) dest=$1 date_in=$2 descriptor=$3 file=$4 ;;
    1) file=$1 ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
  [[ -f $file ]] || die "no such file: $file" 2
  if [[ $# -eq 1 ]]; then
    read -r -p "Destination folder (under ~/Documents): " dest
    read -r -p "Date (YYYY-MM-DD, 'today', or 'auto'): " date_in
    read -r -p "Descriptor: " descriptor
  fi
}

# The date as YYYY-MM-DD, from a date, "today", or "auto" for the file's last change.
parse_date() {
  case "$1" in
    today) date +%F ;;
    auto)
      date -r "$file" +%F
      echo "frn: using the file's mtime as the date" >&2
      ;;
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) echo "$1" ;;
    *) die "invalid date '$1' (expected YYYY-MM-DD, 'today', or 'auto')" 2 ;;
  esac
}

main "$@"
