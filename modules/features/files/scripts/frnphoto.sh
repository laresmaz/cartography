# frnphoto [--new] <dest-folder> <file> [--as <descriptor>]: files a photo or video under ~/Photos.
# Named after its capture time, YYYY-MM-DD_HHMMSS, plus an optional descriptor and a counter for bursts.

PHOTOS_ROOT="$HOME/Photos"
# File names that carry the capture time: WhatsApp exports (12-hour clock) and camera exports.
WHATSAPP='WhatsApp Image ([0-9]{4}-[0-9]{2}-[0-9]{2}) at ([0-9]{1,2})\.([0-9]{2})\.([0-9]{2}) (AM|PM)'
CAMERA='IMG([0-9]{4})([0-9]{2})([0-9]{2})([0-9]{2})([0-9]{2})([0-9]{2})'

main() {
  read_arguments "$@"
  [[ -f $file ]] || die "no such file: $file" 2
  dir=$(destination "$PHOTOS_ROOT" "$dest" "$new")
  stamp=$(capture_time "$file")
  slug=$(slugify "$descriptor")
  confirm_move "$file" "$(free_path "$dir" "$stamp${slug:+_$slug}" "$(extension "$file")")"
}

# Prints the help text.
usage() {
  cat <<'EOF'
Usage:
  frnphoto [--new] <dest-folder> <file> [--as <descriptor>]

  <dest-folder>  path relative to ~/Photos, e.g. Family
  <file>         the photo/video to file
  --as           optional short descriptor appended after the timestamp
  --new          create <dest-folder> if it doesn't already exist
EOF
}

# Sets new, descriptor, dest and file; the options may come anywhere.
read_arguments() {
  new=0 descriptor="" positional=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --new) new=1 ;;
      --as)
        descriptor=${2:-}
        shift
        ;;
      *) positional+=("$1") ;;
    esac
    shift
  done
  if [[ ${#positional[@]} -ne 2 ]]; then
    usage >&2
    exit 2
  fi
  dest=${positional[0]} file=${positional[1]}
}

# The capture time as YYYY-MM-DD_HHMMSS: EXIF first, then a WhatsApp or camera file name, then the file's last change.
capture_time() {
  local exif hour name=${1##*/}
  exif=$(exiftool -d '%Y-%m-%d_%H%M%S' -DateTimeOriginal -s3 "$1" 2>/dev/null || true)
  if [[ -n $exif && $exif != - ]]; then
    echo "frnphoto: timestamp source: EXIF DateTimeOriginal" >&2
    echo "$exif"
  elif [[ $name =~ $WHATSAPP ]]; then
    echo "frnphoto: timestamp source: filename timestamp (WhatsApp export)" >&2
    # Converted by hand, since `date -d` reads AM/PM according to the locale.
    hour=$((10#${BASH_REMATCH[2]} % 12))
    [[ ${BASH_REMATCH[5]} == AM ]] || hour=$((hour + 12))
    printf '%s_%02d%s%s\n' "${BASH_REMATCH[1]}" "$hour" "${BASH_REMATCH[3]}" "${BASH_REMATCH[4]}"
  elif [[ $name =~ $CAMERA ]]; then
    echo "frnphoto: timestamp source: filename timestamp (camera export)" >&2
    printf '%s-%s-%s_%s%s%s\n' "${BASH_REMATCH[@]:1:6}"
  else
    echo "frnphoto: timestamp source: file mtime (no EXIF or recognizable filename pattern)" >&2
    date -r "$1" +%Y-%m-%d_%H%M%S
  fi
}

# The first free path for the name, adding _1, _2 and so on for photos taken in the same second.
free_path() {
  local dir=$1 name=$2 ext=$3 path="$1/$2$3" n=1
  while [[ -e $path ]]; do
    path="$dir/${name}_$n$ext"
    n=$((n + 1))
  done
  echo "$path"
}

main "$@"
