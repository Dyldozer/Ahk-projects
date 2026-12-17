# MacAddressFinder (AutoHotkey v2)

Opens an Excel file, searches a column (or every column) for MAC addresses and lists the
row number of each row that contains one. Text in front of or behind the address, such as
`/`, is fine.

| Row | Column | MAC address | Cell text |
|---|---|---|---|
| 2 | B | 00:1A:2B:3C:4D:5E | /00:1A:2B:3C:4D:5E/ |
| 4 | B | 001a.2b3c.4d5e | MAC 001a.2b3c.4d5e |

## Use

1. Run `MacAddressFinder.ahk` and pick the file (`.xlsx`, `.xlsm`, `.xlsb`, `.xls` or `.csv`).
   Microsoft Excel must be installed. The file is opened read-only and is never changed.
2. Pick the **Sheet** and **Column**. The list updates straight away.
3. The search stops at the last filled row of column A. Change or clear **Last row to search**
   to look further. The window says how many matches were found below that row.
4. Tick **Skip hidden rows** to leave out rows that are hidden or filtered out in Excel.
   Otherwise they are listed with `Yes` in the **Hidden** column.
5. **Copy row numbers** copies them one per line. **Save CSV...** saves the full list.

`Row` is the real Excel row number, so a header in row 1 means the data starts at row 2.

## Formats found (upper or lower case)

`00:1A:2B:3C:4D:5E`, `00-1A-2B-3C-4D-5E`, `001A.2B3C.4D5E`, `001A-2B3C-4D5E`,
`001A2B-3C4D5E`, `001A2B3C4D5E`

Incomplete addresses, longer hex strings, IPv6 addresses and GUIDs are skipped.

## Settings (top of the script)

| Setting | Default | Meaning |
|---|---|---|
| `SearchColumn` | `""` | Column to search first: header name or column letter. `""` = all columns |
| `SheetName` | `""` | Sheet to open first. `""` = the sheet that was active when saved |
| `HeaderRow` | `1` | Row holding the column names |
| `LastRowColumn` | `"A"` | Stop at the last filled row of this column (letter). `""` = search everything |
| `SkipHiddenRows` | `false` | Start with **Skip hidden rows** ticked |
| `AllowDigitsOnly` | `true` | Count 12 digits with no letters or separators as a MAC. Set to `false` if serial or phone numbers show up |

## Limits

- Excel may have already changed a MAC typed without separators: `001122334455` loses its
  leading zeros and `00112233E445` turns into a number. Those cannot be recognised.
- Password-protected files are not supported.
