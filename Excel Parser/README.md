# Excel Parser (AutoHotkey v2)

Opens an Excel file, takes two columns and searches them with a regular expression or a
keyword list. Then it saves two new Excel files: one with the rows that match and one with
the rows that don't.

## Use

1. Run `ExcelParser.ahk` and pick the file (`.xlsx`, `.xlsm`, `.xlsb`, `.xls` or `.csv`).
   Microsoft Excel must be installed. The file is opened read-only and is never changed.
2. Pick the **Sheet**, **Column 1** and **Column 2**, and whether to **Search in** column 1,
   column 2, either column or both columns.
3. Describe what to look for. You can fill in the patterns, the keywords or both. A row
   matches when **any** pattern matches **or** the keywords match. Leave a box empty to not
   use it.
   - **Patterns** (regular expressions): type one pattern per line. Picking a **Preset** adds its pattern as a new line, so you can
     combine several presets and your own patterns (and edit them if you like).
   - **Keywords**: one per line or comma-separated. Choose **Match any keyword** or
     **Match all keywords** (all of them in the same cell), and whether to match **whole words only**. Keywords are plain
     text, so `C++` or `(note)` need no escaping.
4. The preview updates as you type and shows the counts. **Show** filters it to matching or
   non-matching rows.
5. **Save matching / non-matching files...** asks for the name of the matching file
   (`<name>_matching.xlsx`) and saves the other one next to it (`<name>_not_matching.xlsx`).

Each output file is a copy of the whole sheet, every column included, with the other rows
taken out. The header row (and anything above it) is kept in both files, as are the
formatting and column widths. Formulas are saved as their values.

`Row` in the preview is the real Excel row number. **Copy matching row numbers** copies
them one per line.

## Presets

| Preset | Matches |
|---|---|
| Timestamps (valid times only) | `9:30`, `12:45`, `0930`, but not `25:99` or `2599` |
| Timestamps (any digits) | `x:xx`, `xx:xx` and `xxxx` with any digits |
| Times with a colon only | `9:30`, `12:45` |
| 4-digit times only | `0930`, `1745` |
| Times with AM/PM | `9:30 am`, `12:05PM` |
| MAC address: colon-separated | `00:1A:2B:3C:4D:5E` |
| MAC address: hyphen-separated | `00-1A-2B-3C-4D-5E` |
| MAC address: Cisco dot-separated | `001A.2B3C.4D5E` |
| MAC address: unseparated | `001A2B3C4D5E` |
| MAC address: all formats above | any of the four |
| Any number | any run of digits |
| Blank cell | empty cells (spaces only count as empty) |

The timestamp presets skip digits that are part of a longer number (`12345`), but a 4-digit
number that is a valid time, such as the year in `2024-01-05`, does match.

The MAC presets find an address anywhere in a cell, such as `MAC: 00:1A:2B:3C:4D:5E`.
They skip longer hex strings, IPv6 addresses, and addresses with too many or too few
groups. To accept only cells that hold nothing but the address, put `^` at the start of the
pattern and `$` at the end. Add your own
presets to the `Presets` list at the top of the script.

Cells are searched as Excel displays them: a cell formatted as a time is searched as
`12:30`, not as the number Excel stores behind it.

## Settings (top of the script)

| Setting | Default | Meaning |
|---|---|---|
| `Column1Default`, `Column2Default` | `""` | Columns picked when a file opens: header name or column letter. `""` = first / second column |
| `SheetName` | `""` | Sheet to open first. `""` = the sheet that was active when saved |
| `HeaderRow` | `1` | Row holding the column names (also editable in the window). `0` = no header |
| `MaxPreviewRows` | `5000` | Most rows shown in the preview. Counts and saved files always use every row |
| `Presets` | see above | The patterns in the Preset list |

## Notes

- Regular expressions use AutoHotkey's (PCRE) syntax. Matching ignores case unless
  **Case-sensitive** is ticked. A pattern may start with its own options, such as `m)`.
- Rows where both columns are empty count as not matching.
- Password-protected files and sheets are not supported.
