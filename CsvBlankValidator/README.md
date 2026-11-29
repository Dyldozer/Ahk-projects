# CsvBlankValidator (AutoHotkey v2)

Checks every row of a CSV file and lists each blank column, using column 3 (the area)
to name the row. For each blank it looks for other rows with the same area and reports
whether a duplicate exists and whether the duplicate is also blank.

```
Bluffington is missing Region - 1 duplicate, also blank  [line 2]
Bluffington is missing Zip - 1 duplicate, it has a value  [line 3]
Springfield is missing Region - 1 duplicate, it has a value  [line 5]
Shelbyville is missing Region - no duplicate  [line 6]
```

## Use

1. Open `CsvBlankValidator.ahk` and paste your column headers into `ColumnNames` at the top.
   Any name left out falls back to the CSV's own header row, then `Column N`.
2. Edit `BlankValues` to add your own placeholder values that count as blank
   (starts with `N/A`, `NA`, `NULL`; empty and spaces-only cells always count).
3. Run the script and pick the CSV. Results show in a resizable window with a filter box,
   **Copy shown** and **Save shown...** buttons.

## Settings (top of the script)

| Setting | Default | Meaning |
|---|---|---|
| `ColumnNames` | | Column names used in the output |
| `BlankValues` | `N/A`, `NA`, `NULL` | Extra values treated as blank (not case-sensitive) |
| `IgnoreColumns` | `[]` | Column numbers allowed to be blank |
| `AreaColumn` | `3` | Column that identifies the row |
| `HasHeaderRow` | `true` | Skip the first line |
| `Delimiter` | `","` | Use `` "`t" `` for tab-separated files |
| `AreaCaseSense` | `false` | Whether area matching is case-sensitive |

Quoted fields (commas, `""` quotes and line breaks inside quotes) are handled.
`[line N]` is the line in the file, so you can find the row. `sample.csv` is a small test file.
