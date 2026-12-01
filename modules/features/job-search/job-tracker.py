# job-tracker: the job-search agent's only way to read and write the tracker spreadsheet.
"""job-tracker <xlsx> list | add field=value... | set <row> field=value...

Reads and writes the job-search tracker ("Solicitudes" sheet) without losing
rows, hyperlinks, data validation or formatting. Every write is refused in test
mode or while the file is open, backed up first, verified, then swapped in.
"""
import datetime
import json
import os
import shutil
import sys
from collections import namedtuple

import openpyxl
from openpyxl.worksheet.cell_range import MultiCellRange

SHEET = "Solicitudes"
OPTIONS = "Dropdown options"
LINK_TEXT = "Ver oferta"

Args = namedtuple("Args", "path command rest")
Tracker = namedtuple("Tracker", "workbook sheet names")


# Lists the rows, or applies one add or set behind every guard: test mode, open file, backup, verification.
def main():
    args = parse_args(sys.argv[1:])
    if args.command == "list":
        print_rows(open_tracker(args.path))
        return

    # Refuse before opening, so a refused write never touches the file.
    refuse_if_test_mode()
    refuse_if_file_is_open(args.path)

    tracker = open_tracker(args.path)
    rows_before = snapshot_rows(tracker)
    # Every field is validated here, in memory; a refusal leaves no backup behind.
    row = apply_change(tracker, args)
    backup = back_up(args.path)
    save_safely(tracker, args.path, rows_before, row, backup)


# Splits the command line into the tracker's path, the command and its field arguments.
def parse_args(argv):
    if len(argv) < 2 or argv[1] not in ("list", "add", "set"):
        die(__doc__.splitlines()[0])
    return Args(os.path.abspath(argv[0]), argv[1], argv[2:])


# Loads the workbook and its sheet, with the column names from the header row.
def open_tracker(path):
    workbook = openpyxl.load_workbook(path)
    sheet = workbook[SHEET]
    return Tracker(workbook, sheet, [c.value for c in sheet[1]])


# Prints every row as JSON, keyed by column name plus its row number (fila).
def print_rows(tracker):
    rows = []
    for r in range(2, last_row(tracker.sheet) + 1):
        row = {"fila": r}
        for name, cell in zip(tracker.names, tracker.sheet[r]):
            row[name] = cell_as_json(cell)
        rows.append(row)
    print(json.dumps(rows, ensure_ascii=False, indent=1))


# Stops under JOB_TEST=1, which claude-job --test sets.
def refuse_if_test_mode():
    if os.environ.get("JOB_TEST") == "1":
        die("modo TEST: no escribo en el tracker")


# Stops while LibreOffice or Excel has the file open, as their lock file shows.
def refuse_if_file_is_open(path):
    # LibreOffice and Excel save their own copy on close, overwriting our write.
    folder, name = os.path.split(path)
    for lock in (f".~lock.{name}#", f"~${name}"):
        if os.path.exists(os.path.join(folder, lock)):
            die(f"el archivo está abierto ({lock}); ciérralo y dime")


# Every row's values and link targets, to compare before and after a save.
def snapshot_rows(tracker):
    return [
        [(c.value, c.hyperlink.target if c.hyperlink else None) for c in row]
        for row in tracker.sheet.iter_rows(min_row=2, max_row=last_row(tracker.sheet))
    ]


# Writes the add or set into the workbook in memory and returns the row it changed.
def apply_change(tracker, args):
    if args.command == "add":
        row, fields = plan_add(tracker, args.rest)
    else:
        row, fields = plan_set(tracker, args.rest)
    for name, value in fields.items():
        write_cell(tracker, row, name, value)
    extend_dropdown(tracker, row)
    return row


# Copies the tracker into backups/ with a timestamp, and returns the copy's path.
def back_up(path):
    folder, name = os.path.split(path)
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    os.makedirs(os.path.join(folder, "backups"), exist_ok=True)
    backup = os.path.join(folder, "backups", f"{stamp}_{name}")
    shutil.copy2(path, backup)
    return backup


# Saves to a temporary file, checks no other row changed, then swaps it in for the tracker.
def save_safely(tracker, path, rows_before, changed_row, backup):
    # Verify the temp file before os.replace: the real file is only ever swapped
    # for one already proven to keep every old row, so a bad save changes nothing.
    folder, name = os.path.split(path)
    # openpyxl only loads files ending in .xlsx, so the temp file keeps that suffix.
    tmp = os.path.join(folder, f".tmp_{name}")
    tracker.workbook.save(tmp)
    rows_after = snapshot_rows(open_tracker(tmp))
    if rows_changed(rows_before, rows_after, changed_row):
        os.remove(tmp)
        die(f"la comprobación falló, no he cambiado nada (copia: {backup})")
    os.replace(tmp, path)
    print(f"ok (copia: {backup})")


# Stops with a message in Spanish, as the agent relays it to Samantha.
def die(msg):
    print(f"job-tracker: {msg}", file=sys.stderr)
    sys.exit(1)


# The last row holding any value.
def last_row(sheet):
    # max_row counts formatted empty rows (200 here), so look for the last row with data.
    for r in range(sheet.max_row, 1, -1):
        if any(c.value not in (None, "") for c in sheet[r]):
            return r
    return 1


# A cell as JSON: its link target, its date as YYYY-MM-DD, or its plain value.
def cell_as_json(cell):
    if cell.hyperlink:
        return cell.hyperlink.target
    if isinstance(cell.value, (datetime.date, datetime.datetime)):
        return cell.value.strftime("%Y-%m-%d")
    return cell.value


# The new row's number and fields; Empresa and Puesto are required, Estado defaults to Pendiente.
def plan_add(tracker, rest):
    fields = parse_fields(rest, tracker.names)
    fields.setdefault("Estado", "Pendiente")
    if not fields.get("Empresa") or not fields.get("Puesto"):
        die("add necesita Empresa= y Puesto=")
    return last_row(tracker.sheet) + 1, fields


# The existing row to change and its fields.
def plan_set(tracker, rest):
    if not rest or not rest[0].isdigit():
        die("set necesita el número de fila")
    row = int(rest[0])
    if not 2 <= row <= last_row(tracker.sheet):
        die(f"la fila {row} no existe (2–{last_row(tracker.sheet)})")
    fields = parse_fields(rest[1:], tracker.names)
    if not fields:
        die("set necesita al menos un campo=valor")
    return row, fields


# Writes one field, checking Estado against the dropdown, Fecha envío as a date and Oferta as a link.
def write_cell(tracker, row, name, value):
    cell = tracker.sheet.cell(row, tracker.names.index(name) + 1)
    if name == "Estado":
        allowed = [c.value for c in tracker.workbook[OPTIONS]["A"] if c.value]
        if value not in allowed:
            die(f"Estado {value!r} no está en {allowed}")
    if name == "Fecha envío" and value:
        # A real date, like the existing rows, so the sheet can sort and filter on it.
        try:
            value = datetime.datetime.strptime(value, "%Y-%m-%d")
        except ValueError:
            die(f"Fecha envío debe ser AAAA-MM-DD, no {value!r}")
        cell.number_format = "dd/mm/yyyy"
    if name == "Oferta" and value:
        cell.hyperlink = value
        value = LINK_TEXT
    cell.value = value or None


# Grows the Estado dropdown's range down to the given row.
def extend_dropdown(tracker, row):
    # The Estado dropdown covers a fixed range (C2:C22); a row added below it would
    # have no dropdown and accept any text, so grow the range to reach it.
    column = tracker.names.index("Estado") + 1
    letter = openpyxl.utils.get_column_letter(column)
    for dv in tracker.sheet.data_validations.dataValidation:
        for rng in dv.sqref.ranges:
            if rng.min_col == column and rng.max_row < row:
                dv.sqref = MultiCellRange(f"{letter}{rng.min_row}:{letter}{row}")
                return


# Whether any old row other than the changed one differs, or a row went missing.
def rows_changed(before, after, changed_row):
    # The row being added or set is meant to change; every other old row must not.
    return len(after) < len(before) or any(
        old != new
        for i, (old, new) in enumerate(zip(before, after))
        if i + 2 != changed_row
    )


# Turns field=value arguments into a dict, refusing unknown column names.
def parse_fields(args, names):
    fields = {}
    for arg in args:
        key, sep, value = arg.partition("=")
        if not sep or key not in names:
            die(f"campo no válido: {arg!r}; campos: {', '.join(names)}")
        fields[key] = value
    return fields


if __name__ == "__main__":
    main()
