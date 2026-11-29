# CsvBlankValidator (AutoHotkey v2)

Checks every row of a CSV file and lists each blank column, using column 3 (the area)
to name the row. For each blank it looks for other rows with the same area and reports
whether a duplicate exists and whether the duplicate is also blank.

```
[Bluffington (ROW 2)]
Missing:
  Region - 1 duplicate, also blank

[Bluffington (ROW 3)]
Missing:
  Region - 1 duplicate, also blank
  Zip - 1 duplicate, it has a value

[NO AREA (ROW 7)]
Missing:
  Area - cannot check duplicates
```

## Use

1. Open `CsvBlankValidator.ahk` and paste your column headers into `ColumnNames` at the top.
   Any name left out falls back to the CSV's own header row, then `Column N`.
2. Edit `BlankValues` to add your own placeholder values that count as blank
   (starts with `N/A`, `NA`, `NULL`; empty and spaces-only cells always count).
3. Run the script and pick the CSV. Results show in a resizable window with a filter box (shows only the row blocks containing the text),
   **Copy shown** and **Save shown...** buttons.
4. Click **Export HTML...** to save a single self-contained `.html` report (opens in your browser)
   that you can email or share. It has summary cards, a search box and status filters
   (Duplicate also blank / No duplicate / Duplicate has value), and prints cleanly.
   The page layout lives in `ReportTemplate.html` (keep it next to the script); edit its
   styles freely, but keep the `{{TITLE}}` and `{{REPORT_DATA}}` placeholders.

## Settings (top of the script)

| Setting | Default | Meaning |
|---|---|---|
| `ColumnNames` | | Column names used in the output |
| `BlankValues` | `N/A`, `NA`, `NULL` | Extra values treated as blank (not case-sensitive) |
| `IgnoreColumns` | `[]` | Columns allowed to be blank, by number or name, e.g. `[7, "Notes"]` |
| `AreaColumn` | `3` | Column that identifies the row |
| `HasHeaderRow` | `true` | Skip the first line |
| `Delimiter` | `","` | Use `` "`t" `` for tab-separated files |
| `AreaCaseSense` | `false` | Whether area matching is case-sensitive |
| `MaxRow` | `0` | Last spreadsheet row to check (header = row 1); `0` = all rows. Duplicates are still found anywhere in the file |

Quoted fields (commas, `""` quotes and line breaks inside quotes) are handled.
`(ROW N)` is the line in the file, so you can find the row. `sample.csv` is a small test file.
