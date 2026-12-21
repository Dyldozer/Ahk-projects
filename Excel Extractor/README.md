# Excel Extractor (AutoHotkey v2)

Opens an Excel file, reads two columns as one text and pulls values out of it into new
columns, then saves those columns as a new Excel file. For example, from

```
tech 1562 close job start 15:26 stop 16:30 closing codes zhh zkk
```

it can make the columns `Tech` = `1562`, `Start` = `15:26`, `Stop` = `16:30` and
`Closing codes` = `zhh, zkk`.

## Use

1. Run `ExcelExtractor.ahk` and pick the file (`.xlsx`, `.xlsm`, `.xlsb`, `.xls` or `.csv`).
   Microsoft Excel must be installed. The file is opened read-only and is never changed.
2. Pick the **Sheet**, **Column 1** and **Column 2**. The two cells of each row are joined
   with a space and searched as one text.
3. Set up the **Output columns**. Each one has:
   - **Column name**: the header in the new file.
   - **Comes after**: keywords, comma-separated, such as `start time, start`. The value must
     come right after one of them; spaces and `: = # -` in between are skipped, so
     `start 15:26`, `start: 15:26` and `start time = 15:26` all work. The longest keyword is
     tried first. Leave it empty to find the value anywhere in the text.
   - **Value regex**: what the value looks like, such as `\d{1,2}:\d{2}`. Pick a **Preset**
     to fill it in.
   - **Take**:
     - **First match**: one value.
     - **All matches, comma-separated**: every value, such as `zhh, zkk`.
     - **All matches, one per line**: every value on its own line in the same cell.

   Type the rule in the boxes and click **Add as new column**. Rules with the same column
   name fill **one** column: for each row, the first rule (from the top) that finds a value
   wins. That is how `Start` takes the first time of a range, or else the time after `start`. To change a column, select it
   in the list, edit it and click **Update selected**. **Move up** / **Move down** set the
   order of the columns in the new file.
4. **Try it on** runs the rule in the boxes on a sample text and shows the **Result** as you
   type. Click a row in the preview to try the rule on that row's text.
   Right-click a row (or several selected rows) to **Copy text** or **Copy row (all
   columns)**; the whole row is tab-separated, so it pastes into Excel as columns.
5. The preview shows every output column for every row, with how many rows had a value.
6. **Save new Excel file...** saves `<name>_extracted.xlsx` with the output columns. You can
   add the Excel **row number**, copy one more column from the sheet (such as an ID) and
   **leave out rows where nothing was found**.

With **All matches** and keywords, the values that follow one another after the keyword
are taken (`closing codes zhh zkk`, `zhh, zkk` or `zhh/zkk`). With **All matches** and no
keywords, every match in the text is taken, for example every MAC address in the cell.
A value found twice in the same row is listed once.

## Examples

| Column | Comes after | Value regex | Take |
|---|---|---|---|
| Tech | `tech` | `\d+` | First match |
| Start | *(empty)* | preset *Time range, first time (start)* | First match |
| Start | `start time, start` | preset *Time, any format* | First match |
| Stop | *(empty)* | preset *Time range, second time (stop)* | First match |
| Stop | `stop time, stop, end time, end` | preset *Time, any format* | First match |
| Closing codes | `closing codes, closing code` | `z[a-z]{2}\b` | All matches, comma-separated |
| MAC addresses | *(empty)* | preset *MAC address: all formats above* | All matches, one per line |

These rules are set up when the script first runs (**Use defaults** puts them back), so
`Start` and `Stop` come from a range when there is one, and from the keywords otherwise:

| Text | Start | Stop |
|---|---|---|
| `start 15:26 stop 16:30` | `15:26` | `16:30` |
| `job 15:26 - 16:30` | `15:26` | `16:30` |
| `worked 0930-1045` | `0930` | `1045` |
| `9:30a-4:15p` | `9:30a` | `4:15p` |
| `9:30 am - 4:15 pm` | `9:30 am` | `4:15 pm` |
| `start 9:30pm stop 10:15 pm` | `9:30pm` | `10:15 pm` |

The preset *Time: 9:30, 15:26, 4-digit 1526 or 3-digit 930* also takes 3-digit times
such as `930` (hours 1 to 9), but not `960` or numbers with more digits.

*Time, any format* takes `9:30`, `15:26` and `1526`, with or without `a`, `p`, `am` or
`pm` after it (`9:30pm`, `9:30 pm`, `9:30 p.m.`). A single `a` or `p` must touch the time
(`9:30a`), so the word "a" in `9:30 a tech came` is not taken. The range presets accept a
plain dash or an en / em dash, with or without spaces, and skip dates such as `2024-01-05`.
Times are saved as written; they are not converted to 24-hour time. Change the closing-code
regex to fit your codes: `z[a-z]{2}\b` takes three-letter codes starting with `z`.

## Setups

The output columns are remembered in `ExcelExtractor.ini` next to the script. **Save
setup...** and **Load setup...** keep other sets of columns in their own `.ini` files.
**Use defaults** replaces the rules with the default ones above.

## Settings (top of the script)

| Setting | Default | Meaning |
|---|---|---|
| `Column1Default`, `Column2Default` | `""` | Columns picked when a file opens: header name or column letter. `""` = first / second column |
| `SheetName` | `""` | Sheet to open first. `""` = the sheet that was active when saved |
| `HeaderRow` | `1` | Row holding the column names (also editable in the window). `0` = no header |
| `MaxPreviewRows` | `2000` | Most rows shown in the preview. Counts and the saved file always use every row |
| `KeywordGap` | `[\s:=#\-]*` | Regex for what may sit between a keyword and its value |
| `ValueGap` | `[\s,;/&+]*` | Regex for what may sit between values that follow a keyword |
| `CommaJoin` | `", "` | Joins the values of *All matches, comma-separated* |
| `SaveAsText` | `true` | Save values as text exactly as found (`0930` keeps its `0`). `false` lets Excel turn them into numbers, dates and times |
| `TimeRx`, `RangeStartRx`, `RangeStopRx` | see the script | The time and time-range patterns used by the presets and the default rules |
| `ValuePresets` | see the script | The patterns in the Preset list |
| `DefaultColumns` | see above | The output columns used the first time |

## Notes

- Regular expressions use AutoHotkey's (PCRE) syntax. Matching ignores case unless
  **Case-sensitive** is ticked. To set options inside a value regex, use `(?s)`-style
  options, not `s)` at the start.
- Cells are read as Excel displays them: a cell formatted as a time is read as `12:30`, not
  as the number Excel stores behind it.
- Password-protected files and sheets are not supported.
