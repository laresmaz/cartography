# Tests for frn, frnphoto and namecheck, each in a fresh HOME; run by `nix build .#checks.x86_64-linux.file-scripts`.
# The scripts must be on PATH; the check in default.nix puts them there.

main() {
  for test in $(declare -F | awk '$3 ~ /^test_/ {print $3}'); do
    HOME=$(mktemp -d)
    export HOME
    mkdir -p "$HOME/Documents" "$HOME/Photos" "$HOME/Downloads" "$HOME/in"
    cd "$HOME/in" || exit 1
    "$test" || fail "$test"
    echo "ok $test"
  done
}

# Stops the run, naming the failed test.
fail() {
  echo "FAIL: $*" >&2
  exit 1
}

# frn

test_frn_files_a_document_under_a_slugged_name() {
  # Arrange
  mkdir "$HOME/Documents/Legal"
  touch Contract.PDF
  # Act
  echo y | frn Legal 2024-01-02 "Contrato ñoño  año_2" Contract.PDF >/dev/null
  # Assert
  [ -f "$HOME/Documents/Legal/2024-01-02_contrato-nono-ano-2.pdf" ] && [ ! -e Contract.PDF ]
}

test_frn_refuses_a_missing_folder_unless_new() {
  # Arrange
  touch a.txt
  # Act
  echo y | frn Nope 2024-01-02 thing a.txt >/dev/null 2>&1 && return 1
  echo y | frn --new Nope 2024-01-02 thing a.txt >/dev/null
  # Assert
  [ -f "$HOME/Documents/Nope/2024-01-02_thing.txt" ]
}

test_frn_refuses_a_name_already_taken() {
  # Arrange
  mkdir "$HOME/Documents/Legal"
  touch "$HOME/Documents/Legal/2024-01-02_thing.txt" a.txt
  # Act
  echo y | frn Legal 2024-01-02 thing a.txt >/dev/null 2>&1 && return 1
  # Assert
  [ -f a.txt ]
}

test_frn_rejects_a_malformed_date() {
  # Arrange
  mkdir "$HOME/Documents/Legal"
  touch a.txt
  # Act
  echo y | frn Legal 02-01-2024 thing a.txt >/dev/null 2>&1
  # Assert
  [ $? -eq 2 ] && [ -f a.txt ]
}

test_frn_takes_the_date_from_the_file_with_auto() {
  # Arrange
  mkdir "$HOME/Documents/Legal"
  touch -d 2020-05-06 a.txt
  # Act
  echo y | frn Legal auto thing a.txt >/dev/null 2>&1
  # Assert
  [ -f "$HOME/Documents/Legal/2020-05-06_thing.txt" ]
}

test_frn_leaves_the_file_when_not_confirmed() {
  # Arrange
  mkdir "$HOME/Documents/Legal"
  touch a.txt
  # Act
  echo n | frn Legal 2024-01-02 thing a.txt >/dev/null
  # Assert
  [ -f a.txt ] && [ -z "$(ls "$HOME/Documents/Legal")" ]
}

test_frn_keeps_capital_accented_letters() {
  # Arrange
  mkdir "$HOME/Documents/Legal"
  touch a.txt
  # Act
  echo y | frn Legal 2024-01-02 "Ñoño Árbol" a.txt >/dev/null
  # Assert
  [ -f "$HOME/Documents/Legal/2024-01-02_nono-arbol.txt" ]
}

test_frn_takes_the_extension_from_the_file_name_not_its_folder() {
  # Arrange
  mkdir "$HOME/Documents/Legal" my.docs
  touch my.docs/README
  # Act
  echo y | frn Legal 2024-01-02 thing my.docs/README >/dev/null
  # Assert
  [ -f "$HOME/Documents/Legal/2024-01-02_thing" ]
}

# frnphoto

test_frnphoto_reads_a_whatsapp_timestamp_in_12_hour_time() {
  # Arrange
  mkdir "$HOME/Photos/Family"
  touch "WhatsApp Image 2023-05-06 at 1.02.03 PM.jpeg" "WhatsApp Image 2023-05-06 at 12.04.05 AM.jpeg"
  # Act
  echo y | frnphoto Family "WhatsApp Image 2023-05-06 at 1.02.03 PM.jpeg" >/dev/null 2>&1
  echo y | frnphoto Family "WhatsApp Image 2023-05-06 at 12.04.05 AM.jpeg" >/dev/null 2>&1
  # Assert
  [ -f "$HOME/Photos/Family/2023-05-06_130203.jpeg" ] && [ -f "$HOME/Photos/Family/2023-05-06_000405.jpeg" ]
}

test_frnphoto_reads_a_camera_timestamp_and_appends_the_descriptor() {
  # Arrange
  mkdir "$HOME/Photos/Family"
  touch IMG20220912185519.JPG
  # Act
  echo y | frnphoto Family IMG20220912185519.JPG --as "Cumple ñaño" >/dev/null 2>&1
  # Assert
  [ -f "$HOME/Photos/Family/2022-09-12_185519_cumple-nano.jpg" ]
}

test_frnphoto_prefers_the_exif_capture_time() {
  # Arrange
  mkdir "$HOME/Photos/Family"
  magick -size 1x1 xc:white IMG20220912185519.jpg
  exiftool -q -overwrite_original -DateTimeOriginal="2021:03:04 05:06:07" IMG20220912185519.jpg
  # Act
  echo y | frnphoto Family IMG20220912185519.jpg >/dev/null 2>&1
  # Assert
  [ -f "$HOME/Photos/Family/2021-03-04_050607.jpg" ]
}

test_frnphoto_numbers_photos_taken_in_the_same_second() {
  # Arrange
  mkdir "$HOME/Photos/Family"
  touch -d "2020-01-02 03:04:05" a.png b.png
  # Act
  echo y | frnphoto Family a.png >/dev/null 2>&1
  echo y | frnphoto Family b.png >/dev/null 2>&1
  # Assert
  [ -f "$HOME/Photos/Family/2020-01-02_030405.png" ] && [ -f "$HOME/Photos/Family/2020-01-02_030405_1.png" ]
}

# namecheck

test_namecheck_passes_well_named_files() {
  # Arrange
  touch "$HOME/Documents/2024-01-02_contrato.pdf" "$HOME/Photos/2023-05-06_130203_1.jpg"
  # Act
  namecheck >/dev/null
  # Assert: the exit status above
}

test_namecheck_flags_a_misnamed_file() {
  # Arrange
  touch "$HOME/Documents/Contract Final.pdf"
  # Act
  output=$(namecheck)
  # Assert
  [ $? -eq 1 ] && grep -q "Contract Final.pdf" <<<"$output"
}

test_namecheck_flags_an_old_download() {
  # Arrange
  touch -d "10 days ago" "$HOME/Downloads/old.zip"
  touch "$HOME/Downloads/new.zip"
  # Act
  output=$(namecheck)
  # Assert
  [ $? -eq 1 ] && grep -q old.zip <<<"$output" && ! grep -q new.zip <<<"$output"
}

main "$@"
