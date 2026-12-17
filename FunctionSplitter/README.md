# AHK Function Splitter

An AutoHotkey v2 tool that takes two similar include files, for example the same `ApiDocs.ahk`
used by two different scripts, and splits them into one shared library plus one difference
file per source.

| Output | Contains |
| --- | --- |
| `ApiDocs.ahk` | Functions and classes that are the same in both files (whitespace ignored) |
| `ApiDocs-rep3.ahk` | Everything from file A that differs from, or is missing in, file B |
| `ApiDocs-rep4.ahk` | Everything from file B that differs from, or is missing in, file A |

## Running it

1. Install [AutoHotkey v2](https://www.autohotkey.com/).
2. Double-click `AhkFunctionSplitter.ahk`.
3. Pick **File A** and **File B**, or drag both files onto the window. You can also pass the
   two files on the command line.
4. Press **Compare**.
5. Check the list: every function and class is marked **Identical**, **Different**,
   **Only in A** or **Only in B**. Click a row to see both versions side by side.
6. A ticked box means the function goes into the library. Identical functions are ticked by
   default; untick any you want to keep in the difference files instead.
7. Set the **Base name** and the two **Tags**, then press **Export .ahk files**.
8. Press **Export HTML report** for a side-by-side report of every difference.

The base name and tags are filled in for you: if both files have the same name, the tags are
their folder names; if they are named like `ApiDocs-rep3.ahk` / `ApiDocs-rep4.ahk`, the base is
`ApiDocs` and the tags are `rep3` / `rep4`.

## Details

- The output folder defaults to a `Split` folder next to file A. The tool asks before
  overwriting anything and warns loudly if an output would overwrite one of the source files.
- Comparison ignores all whitespace. Tick **Ignore comments when comparing** to ignore comments too.
  When two functions match, the library gets file A's copy.
- Comment lines directly above a function (doc comments) travel with that function.
- Code outside functions (globals, `#Requires`, hotkeys...) is compared as one
  "(top-level code)" item.
- Each difference file starts with `#Include %A_LineFile%\..\ApiDocs.ahk` so including it also
  loads the library (untick the checkbox to leave this out).
- Classes are compared as a whole. Braces inside strings, comments and continuation
  sections are handled.
- Not detected: function definitions whose parameter list spans several lines (they stay in
  the top-level code).

## Command line

```
AutoHotkey64.exe AhkFunctionSplitter.ahk --cli FileA FileB OutDir Base TagA TagB [--ignore-comments] [--no-include] [--html ReportPath]
```
