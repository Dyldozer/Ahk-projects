# Excel Row Editor (AutoHotkey v2)

Shows one row of an Excel file at a time in edit boxes, so you can fill in missing data and
save it back to the same file. Microsoft Excel must be installed.

The sheet needs these columns, in this order, starting in column A with the names in row 1:
account number, tech id, start time, stop time, MACs to add, MACs to remove, full comments.

## Use

1. Run `ExcelRowEditor.ahk` and pick the file (`.xlsx`, `.xlsm`, `.xlsb` or `.xls`). Close it
   in Excel first: a file that is in use can't be saved to.
2. To work on part of the sheet, type the **Begin row** and **End row** and click **Set range**
   (or press Enter in one of them). The numbers are Excel's own row numbers.
3. Fill in the boxes. Empty ones are yellow.
4. The lists under **MACs to add** and **MACs to remove** show every MAC address in the
   comments, with the text around it. Check one to put it in the box above, uncheck it to take
   it out. A MAC checked on one side is taken out of the other. The lists follow along when you
   edit the comments or type a MAC yourself.
5. The **Codes** list works the same way: check a code to put it in the box below the list,
   uncheck it to take it out. Type in the search box to show only the codes whose code or
   description contains every word you typed; checked codes stay in the box while you search.
   The codes are saved with the row in column I, one per line in a single cell.
6. **Refer to bury** (column J), **Refer to Maint** (column K) and **Not Done** (column M) write
   `Yes` when checked and empty the cell when unchecked. **Additional comments** go in column L.
7. **Save row** writes the row to the file. **Save & next** also goes to the next row.
   **Undo changes** puts back what was last saved. **Previous** and **Next** don't save by
   themselves; they ask when there are unsaved changes.

## Modern window

`ExcelRowEditorModern.ahk` is the same tool in a modern, dark or light window. It also highlights
in the full comments what the other boxes hold, so you can see where it came from:

- Every box has its own color, shown as a dot at its name. Click in a box to make its highlights
  stand out; the comments scroll to the first one.
- Values are found even when they are written differently: `15:26` as `3:26 pm`, a MAC address in
  any format, a long account number with spaces or dashes.
- A dashed line marks a MAC address that you have not added to either box.
- A highlight means that the same text or number is there. A short tech ID or code can also turn
  up in a place that has nothing to do with it.

The window is made with [AxAHK](https://github.com/owhs/AxAHK), which is not included here:

1. Download [this version of AxAHK](https://github.com/owhs/AxAHK/archive/e6daa257d331196ce9189e353934cf3c6ab2fbc3.zip)
   (the one this was made with) and unzip it.
2. Copy its `lib` folder into this folder, next to `ExcelRowEditorModern.ahk`.
3. Run `ExcelRowEditorModern.ahk`. Keep `ExcelRowEditor.ahk` in the same folder: the codes and
   settings at the top of it are used by both. `MissingColor` is not; the modern window has its own
   colors. Set `WindowTheme` at the top of the modern script to `"dark"` or `"light"` if it should
   not follow Windows.

To try the window without Excel, run `ExcelRowEditorDemo.ahk`: it opens it with made-up rows and
saves nothing to a file. It needs the `lib` folder and the two other scripts too.

## How values are saved

- If column I, J, K, L or M has no name in the header row, it gets one the first time something is
  saved in it. A name that is already there is kept.
- Only the boxes you changed are written. Changes are made in the original file, and there is
  no undo after saving, so keep a copy of an important file.
- MACs are found as `02:5E:10:AF:33:C8`, `02-5E-10-AF-33-C8`, `025E.10AF.33C8` and
  `025E10AF33C8`. Checked ones are written as `02:5E:10:AF:33:C8`, one per line. Any 12-digit
  number looks like the last format, so it is listed too.
- If a time column holds real Excel times, `9:30`, `930`, `1526`, `9:30a` and `4:15 pm` are all
  stored as Excel times. If it holds text, they are stored as you typed them.
- Account numbers and tech IDs are stored as numbers if the column already holds numbers,
  otherwise as text. Numbers over 15 digits are always text, because Excel would change the
  last digits.

`.csv` files are not supported: Excel would damage long account numbers when saving them.
Save the file as `.xlsx` first. Password-protected files are not supported either.

## Codes (top of the script)

`CodeMap` holds the codes and descriptions. Replace the placeholder entries with your own, as
`"description", "code"` pairs. Codes can't contain a comma or semicolon. Every description must
be different: of two that are the same, only the last one's code is kept.

## Settings (top of the script)

| Setting | Default | Meaning |
|---|---|---|
| `HeaderRow` | `1` | Row holding the column names. `0` = no header |
| `FirstColumn` | `1` | Column of the account number (1 = A); the other six follow it |
| `CodesColumn` | `9` | Column of the codes (9 = I) |
| `BuryColumn` | `10` | Column of **Refer to bury** (10 = J) |
| `MaintColumn` | `11` | Column of **Refer to Maint** (11 = K) |
| `ExtraColumn` | `12` | Column of the additional comments (12 = L) |
| `NotDoneColumn` | `13` | Column of **Not Done** (13 = M) |
| `CheckedText` | `"Yes"` | Written for a checked checkbox |
| `MissingColor` | `FFF4C2` | Background of an empty box |
| `MacSeparator` | `":"` | How checked MACs are written: `":"`, `"-"` or `""` |
| `RowsPerFileSave` | `1` | **Save & next** writes the file to disk after this many rows. Raise it (for example `10`) if saving a very large file is slow; rows not on disk yet are lost if the computer crashes |
