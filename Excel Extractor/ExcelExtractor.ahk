#Requires AutoHotkey v2.0
#SingleInstance Force
#Include "%A_ScriptDir%\TicketParser.ahk"

; =============================================================================
;  Excel Extractor
;  Opens an Excel file, joins the text of two columns and pulls values out of
;  it into new columns. For example, from
;      tech 1562 close job start 15:26 stop 16:30 closing codes zhh zkk
;  a "Start" column can pull out 15:26 and a "Stop" column 16:30.
;  Each output column has its own rule: the keywords the value comes after
;  (or none, to find it anywhere) and a regular expression for the value.
;  The start time, stop time and tech id have their own reader for free-typed
;  text, TicketParser.ahk, which must be in the same folder.
;  Saves the output columns as a new Excel file.
;  Needs Microsoft Excel installed. The source workbook is opened read-only
;  and is never changed.
; =============================================================================

; ---------------------------- SETTINGS ---------------------------------------

; Columns picked when a file opens: a header name ("Notes") or a column
; letter ("F"). "" = the first / second column. You can change them in the window.
Column1Default := ""
Column2Default := ""

SheetName      := ""     ; Sheet to open first. "" = the sheet that was active when saved
HeaderRow      := 1      ; Row holding the column names. 0 = no header row.
MaxPreviewRows := 2000   ; Most rows shown in the preview list (counts and saves use every row)

; What may sit between a keyword and its value, as a regex. The default skips
; spaces and : = # - so "start 15:26", "start: 15:26" and "start=15:26" all work.
KeywordGap := "[\s:=#\-]*"
; What may sit between the values after one keyword when a column takes all
; matches, as a regex: "codes zhh zkk", "codes zhh, zkk" and "codes zhh/zkk" all work.
ValueGap   := "[\s,;/&+]*"
CommaJoin  := ", "       ; Joins the values of "All matches, comma-separated"
; true = values are saved as text exactly as found (15:26 stays "15:26", 0930
; keeps its 0). false = Excel turns what looks like numbers, dates and times
; into numbers, dates and times.
SaveAsText := true
SetupFile  := A_ScriptDir "\ExcelExtractor.ini"   ; the output columns are remembered here

; A time: 9:30, 15:26 or 4-digit 1526, with or without a / p / am / pm after it
; (9:30a, 9:30pm, 9:30 pm, 9:30 p.m.). A single a or p must touch the time, so
; the "a" in "9:30 a tech came" is not taken.
TimeRx := "(?<![\d:])(?:(?:[01]?\d|2[0-3]):[0-5]\d|(?:[01]\d|2[0-3])[0-5]\d)(?!\d)"
    . "(?:\s?[ap]\.?m\.?(?!\w)|[ap](?!\w))?"
; Two times with a dash between them: 15:26 - 16:30, 15:26-16:30, 0930-1045,
; 9:30a-4:15p. The first time is the start, the second the stop.
RangeDash := "\s*[-\x{2013}\x{2014}]\s*"          ; - or an en / em dash
RangeEnd  := "(?![-/.]?\d)"                          ; not part of a date or longer number
RangeStartRx := TimeRx "(?=" RangeDash TimeRx RangeEnd ")"
RangeStopRx  := TimeRx RangeDash "\K" TimeRx RangeEnd

; Ready-made value patterns for the "Preset" list. Add your own.
; {start}, {stop}, {tech} and {check} are not regexes: they are read by
; TicketParser.ahk and need no keywords.
ValuePresets := [
    {name: "Ticket start time, however it is typed"
   , pattern: "{start}"},
    {name: "Ticket stop time, however it is typed"
   , pattern: "{stop}"},
    {name: "Ticket tech id, however it is typed"
   , pattern: "{tech}"},
    {name: "Ticket check: what is missing or was guessed"
   , pattern: "{check}"},
    {name: "Time, any format: 9:30, 15:26, 1526, 9:30a, 9:30 pm"
   , pattern: TimeRx},
    {name: "Time range, first time (start): 15:26 - 16:30 -> 15:26"
   , pattern: RangeStartRx},
    {name: "Time range, second time (stop): 15:26 - 16:30 -> 16:30"
   , pattern: RangeStopRx},
    {name: "Time: 9:30, 15:26 or 4-digit 1526"
   , pattern: "(?:(?:[01]?\d|2[0-3]):[0-5]\d|(?:[01]\d|2[0-3])[0-5]\d)(?!\d)"},
    {name: "Time: 9:30, 15:26, 4-digit 1526 or 3-digit 930"
   , pattern: "(?<![\d:])(?:(?:[01]?\d|2[0-3]):[0-5]\d|(?:[01]\d|2[0-3])[0-5]\d|[1-9][0-5]\d)(?!\d)"},
    {name: "Time with AM/PM: 9:30 am, 12:05PM"
   , pattern: "(?:0?[1-9]|1[0-2]):[0-5]\d\s*[ap]\.?m\.?"},
    {name: "Date: 12/20/2026, 12-20-26"
   , pattern: "\d{1,2}[/-]\d{1,2}[/-](?:\d{4}|\d{2})(?!\d)"},
    {name: "Whole number: 1562"
   , pattern: "\d+"},
    {name: "Number with decimals: 12.5"
   , pattern: "\d+(?:\.\d+)?"},
    {name: "One word: zhh"
   , pattern: "[^\s,;]+"},
    {name: "Rest of the text"
   , pattern: ".+"},
    {name: "MAC address: colon-separated 00:1A:2B:3C:4D:5E"
   , pattern: "(?<![0-9A-Fa-f])(?<![0-9A-Fa-f][:.-])(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}(?![:.-]?[0-9A-Fa-f])"},
    {name: "MAC address: hyphen-separated 00-1A-2B-3C-4D-5E"
   , pattern: "(?<![0-9A-Fa-f])(?<![0-9A-Fa-f][:.-])(?:[0-9A-Fa-f]{2}-){5}[0-9A-Fa-f]{2}(?![:.-]?[0-9A-Fa-f])"},
    {name: "MAC address: Cisco dot-separated 001A.2B3C.4D5E"
   , pattern: "(?<![0-9A-Fa-f])(?<![0-9A-Fa-f][:.-])(?:[0-9A-Fa-f]{4}\.){2}[0-9A-Fa-f]{4}(?![:.-]?[0-9A-Fa-f])"},
    {name: "MAC address: unseparated 001A2B3C4D5E"
   , pattern: "(?<![0-9A-Fa-f])(?<![0-9A-Fa-f][:.-])[0-9A-Fa-f]{12}(?![:.-]?[0-9A-Fa-f])"},
    {name: "MAC address: all formats above"
   , pattern: "(?<![0-9A-Fa-f])(?<![0-9A-Fa-f][:.-])(?:(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}|(?:[0-9A-Fa-f]{4}\.){2}[0-9A-Fa-f]{4}|[0-9A-Fa-f]{12})(?![:.-]?[0-9A-Fa-f])"}
]

; Output columns used the first time (or when ExcelExtractor.ini is missing,
; or after "Use defaults").
; take: 1 = first match, 2 = all matches comma-separated, 3 = all matches one per line
; Rules with the same name fill one column: the first that finds a value wins.
DefaultColumns := [
    {name: "Tech", keywords: "", value: "{tech}", take: 1},
    {name: "Start", keywords: "", value: "{start}", take: 1},
    {name: "Stop", keywords: "", value: "{stop}", take: 1},
    {name: "Check", keywords: "", value: "{check}", take: 1},
    {name: "Closing codes", keywords: "closing codes, closing code", value: "z[a-z]{2}\b", take: 2}
]

TakeNames := ["First match", "All matches, comma-separated", "All matches, one per line"]
TakeKeys  := ["first", "all", "lines"]          ; how Take is written in the setup file

; -----------------------------------------------------------------------------

Main()

Main() {
    path := A_Args.Length ? A_Args[1] : PickFile()
    if (path = "")
        ExitApp()
    ShowWindow(path)
}

PickFile() => FileSelect(1, , "Select the Excel file to extract from"
    , "Excel Files (*.xlsx; *.xlsm; *.xlsb; *.xls; *.csv)")

; ---------------------------- EXTRACTING -------------------------------------

; Builds the rule of one output column: extract(text) returns an array of the
; values found (empty when nothing is found). Throws with a readable message
; when the value regex is invalid.
;   keywords: comma-separated, the value must come right after one of them
;             (KeywordGap may sit between). "" = the value can be anywhere.
;   takeAll:  false = only the first value. true = every value: after each
;             keyword the values that follow one another (ValueGap between),
;             or with no keywords every match in the text. Repeats are dropped.
MakeExtractor(keywords, value, takeAll, caseSensitive) {
    if (Trim(value) = "")
        throw Error("the value regex is empty")
    if (field := TicketField(value)) {
        if (Trim(keywords, " `t`r`n,") != "")
            throw Error(value " finds its own keywords: empty the Comes after box")
        return (text) => (v := ParseTicket(text).%field%) = "" ? [] : [v]
    }
    try RegExMatch("", value)
    catch as err
        throw Error("value regex: " err.Message, , err.Extra)

    prefix := (caseSensitive ? "" : "i)") "(*UCP)"      ; (*UCP): \w knows accented letters
    words := []
    for w in StrSplit(keywords, ["`n", ","], " `t`r")
        if (w != "")
            words.Push(w)
    i := 2                                ; longest first, so "start time" wins over "start"
    while (i <= words.Length) {
        j := i
        while (j > 1 && StrLen(words[j]) > StrLen(words[j - 1])) {
            t := words[j], words[j] := words[j - 1], words[j - 1] := t
            j--
        }
        i++
    }
    alt := ""
    for w in words
        alt .= (alt = "" ? "" : "|") "\Q" StrReplace(w, "\E", "\E\\E\Q") "\E"   ; plain text

    v := "(?:" value ")"
    hasKeywords := (alt != "")
    firstPat := hasKeywords ? prefix "(?<!\w)(?:" alt ")(?!\w)" KeywordGap "\K" v : prefix v
    nextPat := prefix "\G" ValueGap "\K" v
    try RegExMatch("", firstPat), RegExMatch("", nextPat)
    catch as err
        throw Error("value regex: " err.Message, , err.Extra)
    return Extract

    Extract(text) {
        out := [], seen := Map()
        seen.CaseSense := caseSensitive
        pos := 1
        while RegExMatch(text, firstPat, &m, pos) {
            if !m.Len[0] {                       ; an empty value: look further on
                pos := m.Pos[0] + 1
                continue
            }
            Keep(m[0])
            if !takeAll
                break
            pos := m.Pos[0] + m.Len[0]
            if hasKeywords                       ; the values right after this keyword
                while RegExMatch(text, nextPat, &m, pos) && m.Len[0] {
                    Keep(m[0])
                    pos := m.Pos[0] + m.Len[0]
                }
        }
        return out

        Keep(s) {
            if !seen.Has(s) {
                seen[s] := true
                out.Push(s)
            }
        }
    }
}

; "start", "stop", "tech" or "check" for a value such as {start}, "" for a regex.
TicketField(value) => RegExMatch(value, "i)^\s*\{(start|stop|tech|check)\}\s*$", &m) ? StrLower(m[1]) : ""

; Joins the values of one output column the way its Take setting says.
JoinValues(vals, take) {
    s := ""
    for v in vals
        s .= (A_Index = 1 ? "" : take = 3 ? "`n" : CommaJoin) v
    return s
}

; ---------------------------- SETUP FILE -------------------------------------

DefaultCopy() {
    out := []
    for c in DefaultColumns
        out.Push(c.Clone())
    return out
}

LoadColumns(file) {
    out := []
    if !FileExist(file)
        return out
    try n := Integer(IniRead(file, "Columns", "Count", 0))
    catch
        return out
    Loop n {
        sec := "Column" A_Index
        name := IniRead(file, sec, "Name", "")
        if (name = "")
            continue
        take := 1
        key := IniRead(file, sec, "Take", "first")
        for k, t in TakeKeys
            if (t = key)
                take := k
        out.Push({name: name, keywords: IniRead(file, sec, "Keywords", "")
            , value: IniRead(file, sec, "Value", ""), take: take})
    }
    return out
}

SaveColumns(file, columns) {
    try FileDelete(file)
    IniWrite(columns.Length, file, "Columns", "Count")
    for k, c in columns {
        sec := "Column" k
        IniWrite(c.name, file, sec, "Name")
        IniWrite(c.keywords, file, sec, "Keywords")
        IniWrite(c.value, file, sec, "Value")
        IniWrite(TakeKeys[c.take], file, sec, "Take")
    }
}

; ---------------------------- EXCEL ------------------------------------------

; Opens the workbook read-only in its own hidden Excel, so workbooks you
; already have open are not touched. Macros and link updates are disabled.
OpenWorkbook(path) {
    xl := ComObject("Excel.Application")
    try {
        xl.Visible := false
        xl.DisplayAlerts := false
        xl.AutomationSecurity := 3       ; msoAutomationSecurityForceDisable
        ; The dummy password makes a protected file fail instead of waiting
        ; on a hidden password prompt. Other files ignore it.
        wb := xl.Workbooks.Open(path, 0, true, , "-")
    } catch as err {
        try xl.Quit()
        throw err
    }
    return {app: xl, wb: wb}
}

CloseWorkbook(book) {
    try book.wb.Close(false)
    try book.app.Quit()
}

; Reads the whole used area of a sheet in one call.
ReadSheet(sheet) {
    used := sheet.UsedRange
    return {
        values: used.Value2,
        firstRow: used.Row,              ; the used area may not start at A1
        firstCol: used.Column,
        rowCount: used.Rows.Count,
        colCount: used.Columns.Count
    }
}

RawValue(data, r, c) =>
    (data.rowCount = 1 && data.colCount = 1) ? data.values : data.values[r, c]

; Plain text of a cell from the raw values, used for header names.
CellText(data, r, c) {
    v := RawValue(data, r, c)
    if IsObject(v)                       ; error cells such as #N/A
        return ""
    if (v is Float && v = Floor(v) && Abs(v) < 1e15)
        return String(Integer(v))
    return String(v)
}

; The text of every cell of one column as Excel displays it, so a time stored
; as a number (0.5208...) is read as "12:30" and not as a fraction.
; Text cells are used as they are; only number cells ask Excel to format them.
ColumnTexts(book, sheet, data, c) {
    texts := []
    col := data.firstCol + c - 1
    wf := book.app.WorksheetFunction

    ; Set when every cell below the first row has the same format (the first
    ; row is usually the header, so it is checked on its own).
    colFormat := ""
    if (data.rowCount > 1)
        try {
            f := sheet.Range(sheet.Cells(data.firstRow + 1, col)
                , sheet.Cells(data.firstRow + data.rowCount - 1, col)).NumberFormatLocal
            if (f is String)
                colFormat := f
        }

    cache := Map()
    Loop data.rowCount {
        r := A_Index
        v := RawValue(data, r, c)
        if IsObject(v) {                 ; error cells such as #N/A
            texts.Push("")
            continue
        }
        if (v is String) {
            texts.Push(v)
            continue
        }
        cell := ""
        fmt := (r = 1) ? "" : colFormat
        if (fmt = "") {
            cell := sheet.Cells(data.firstRow + r - 1, col)
            try fmt := cell.NumberFormatLocal
        }
        if (v is Float && (fmt = "General" || fmt = "") && v = Floor(v) && Abs(v) < 1e15) {
            texts.Push(String(Integer(v)))
            continue
        }
        key := fmt "|" v
        if !cache.Has(key) {
            try {
                if !(v is Float)         ; TRUE / FALSE
                    throw Error()
                t := wf.Text(v, fmt)
            } catch {
                if !IsObject(cell)
                    cell := sheet.Cells(data.firstRow + r - 1, col)
                try t := cell.Text
                catch
                    t := String(v)
            }
            cache[key] := t
        }
        texts.Push(cache[key])
        if (Mod(r, 2000) = 0)
            ToolTip("Reading column " ColumnLetter(col) ": row " r " of " data.rowCount "...")
    }
    ToolTip()
    return texts
}

ColumnLetter(n) {
    s := ""
    while (n > 0) {
        s := Chr(65 + Mod(n - 1, 26)) s
        n := (n - 1) // 26
    }
    return s
}

; Position of a header name or column letter in the column list, or 0.
FindColumn(want, names, letters) {
    want := Trim(want)
    if (want = "")
        return 0
    for i, n in names
        if (n = want)                    ; not case-sensitive
            return i
    for i, l in letters
        if (l = want)
            return i
    return 0
}

; ---------------------------- WINDOW -----------------------------------------

ShowWindow(path) {
    title := "Excel Extractor"
    book := "", data := "", sheet := ""
    textCache := Map(), startR := 1
    headerNames := []                    ; header name (or letter) of each sheet column
    view := []                           ; the entries of found shown in the preview list
    found := ""                          ; one {row, i, text, values, hitAny} per data row
    tryLater := (*) => TryIt()

    cols := LoadColumns(SetupFile)       ; the rules of the output columns
    if !cols.Length
        cols := DefaultCopy()
    outNames := [], outWrap := []        ; the output columns (rules with one name share one)

    g := Gui("+Resize +MinSize900x600", title)
    g.MarginX := 10, g.MarginY := 10
    g.SetFont("s10", "Segoe UI")

    openBtn := g.Add("Button", "xm w110", "Open file...")
    fileCtl := g.Add("Text", "x+10 yp+5 w860", "")

    g.Add("Text", "xm y+15", "Sheet:")
    sheetCtl := g.Add("DropDownList", "x+5 yp-3 w220")
    g.Add("Text", "x+15 yp+3", "Header row:")
    headerCtl := g.Add("Edit", "x+5 yp-3 w50 Number", HeaderRow)
    caseCtl := g.Add("CheckBox", "x+20 yp+3", "Case-sensitive")
    problemCtl := g.Add("CheckBox", "x+20", "Preview only rows to check (missing or unsure)")

    g.Add("Text", "xm y+15", "Column 1:")
    col1Ctl := g.Add("DropDownList", "x+5 yp-3 w280")
    g.Add("Text", "x+15 yp+3", "Column 2:")
    col2Ctl := g.Add("DropDownList", "x+5 yp-3 w280")
    g.Add("Text", "x+10 yp+3", "(read as one text)")
    textCtl := g.Add("CheckBox", "x+15 Checked", "Save this text too")

    g.Add("Text", "xm y+15", "Output columns:")
    g.Add("Text", "x+10", "Rules with the same column name fill one column: the first rule that finds a value wins.")
    colList := g.Add("ListView", "xm y+5 w820 r5 Grid -Multi NoSortHdr"
        , ["Column", "Comes after (keywords)", "Value (regex)", "Take"])
    colList.ModifyCol(1, 140)
    colList.ModifyCol(2, 200)
    colList.ModifyCol(3, 290)
    colList.ModifyCol(4, 185)
    upBtn := g.Add("Button", "x+10 yp w130", "Move up")
    downBtn := g.Add("Button", "xp y+4 w130", "Move down")
    removeBtn := g.Add("Button", "xp y+4 w130", "Remove")
    loadBtn := g.Add("Button", "xp y+12 w130", "Load setup...")
    saveSetupBtn := g.Add("Button", "xp y+4 w130", "Save setup...")
    defaultsBtn := g.Add("Button", "xp y+4 w130", "Use defaults")

    g.Add("Text", "xm y+10 w95", "Column name:")
    nameCtl := g.Add("Edit", "x+5 yp-3 w200")
    g.Add("Text", "x+15 yp+3", "Take:")
    takeCtl := g.Add("DropDownList", "x+5 yp-3 w240 Choose1", TakeNames)

    g.Add("Text", "xm y+10 w95", "Comes after:")
    wordsCtl := g.Add("Edit", "x+5 yp-3 w420")
    g.Add("Text", "x+10 yp+3", "Keywords, comma-separated. Empty = anywhere in the text.")

    g.Add("Text", "xm y+10 w95", "Value regex:")
    valueCtl := g.Add("Edit", "x+5 yp-3 w420")
    presetNames := ["(pick a preset to use its pattern)"]
    for vp in ValuePresets
        presetNames.Push(vp.name)
    presetCtl := g.Add("DropDownList", "x+10 w340 Choose1", presetNames)

    g.Add("Text", "xm y+10 w95", "Try it on:")
    testCtl := g.Add("Edit", "x+5 yp-3 w770"
        , "tech 1562 close job start 15:26 stop 16:30 closing codes zhh zkk")
    g.Add("Text", "xm y+8 w95", "Result:")
    tryCtl := g.Add("Edit", "x+5 yp-3 w770 ReadOnly", "")

    addBtn := g.Add("Button", "xm+100 y+8 w170", "Add as new column")
    updateBtn := g.Add("Button", "x+10 w170", "Update selected")
    clearBtn := g.Add("Button", "x+10 w100", "Clear")

    rowNumCtl := g.Add("CheckBox", "xm y+15 Checked", "Add Excel row number column")
    g.Add("Text", "x+20", "Also copy column:")
    idCtl := g.Add("DropDownList", "x+5 yp-3 w240")
    skipCtl := g.Add("CheckBox", "x+20 yp+3", "Leave out rows where nothing was found")

    statusCtl := g.Add("Text", "xm y+12 w960", "")
    list := g.Add("ListView", "xm y+5 w960 h200 Grid NoSortHdr", ["Row", "Text"])
    list.ModifyCol(1, "60 Integer")
    list.ModifyCol(2, 380)
    saveBtn := g.Add("Button", "xm w220", "Save new Excel file...")
    closeBtn := g.Add("Button", "x+10 w100", "Close")

    openBtn.OnEvent("Click", (*) => ((p := PickFile()) != "" ? LoadFile(p) : 0))
    sheetCtl.OnEvent("Change", (*) => LoadSheet())
    headerCtl.OnEvent("Change", (*) => (data ? FillColumns(col1Ctl.Value, col2Ctl.Value, idCtl.Value) : 0))
    for ctl in [col1Ctl, col2Ctl]
        ctl.OnEvent("Change", (*) => Preview())
    caseCtl.OnEvent("Click", (*) => (Preview(), TryIt()))
    problemCtl.OnEvent("Click", (*) => Preview())
    colList.OnEvent("ItemSelect", PickColumn)
    for ctl in [wordsCtl, valueCtl, testCtl]
        ctl.OnEvent("Change", (*) => SetTimer(tryLater, -300))   ; wait for typing to pause
    takeCtl.OnEvent("Change", (*) => TryIt())
    presetCtl.OnEvent("Change", UsePreset)
    addBtn.OnEvent("Click", AddColumn)
    updateBtn.OnEvent("Click", UpdateColumn)
    clearBtn.OnEvent("Click", ClearEditor)
    upBtn.OnEvent("Click", (*) => MoveColumn(-1))
    downBtn.OnEvent("Click", (*) => MoveColumn(1))
    removeBtn.OnEvent("Click", RemoveColumn)
    loadBtn.OnEvent("Click", LoadSetup)
    saveSetupBtn.OnEvent("Click", SaveSetup)
    defaultsBtn.OnEvent("Click", UseDefaults)
    list.OnEvent("Click", UseRowText)
    list.OnEvent("ContextMenu", ShowRowMenu)
    menuRows := []                       ; the preview rows the right-click menu works on
    rowMenu := Menu()
    rowMenu.Add("Copy text", CopyRowText)
    rowMenu.Add("Copy row (all columns)", CopyWholeRows)
    saveBtn.OnEvent("Click", SaveOutput)
    closeBtn.OnEvent("Click", (*) => ExitApp())
    g.OnEvent("Close", (*) => ExitApp())
    g.OnEvent("Escape", (*) => ExitApp())
    g.OnEvent("Size", OnSize)
    OnExit((*) => (book ? CloseWorkbook(book) : 0, 0))   ; never leave a hidden Excel running

    ShowColumns(0)
    g.Show()
    TryIt()
    LoadFile(path)

    ; ---- file and sheet ----

    LoadFile(newPath) {
        ToolTip("Opening in Excel...")
        try {
            newBook := OpenWorkbook(newPath)
        } catch as err {
            ToolTip()
            MsgBox("Could not open the file in Excel:`n" newPath "`n`n" err.Message
                . "`n`nExcel must be installed, and password-protected files are not supported."
                , title, "Icon!")
            return
        }
        ToolTip()
        if book
            CloseWorkbook(book)
        book := newBook, path := newPath
        fileCtl.Value := path

        sheets := []
        for s in book.wb.Worksheets
            sheets.Push(s.Name)
        sheetCtl.Delete()
        sheetCtl.Add(sheets)
        pick := 1
        for wanted in [book.wb.ActiveSheet.Name, SheetName]    ; the setting wins if it exists
            for i, n in sheets
                if (n = wanted)
                    pick := i
        sheetCtl.Choose(pick)
        LoadSheet()
    }

    LoadSheet() {
        if !book
            return
        ToolTip("Reading sheet...")
        try {
            sheet := book.wb.Worksheets.Item(sheetCtl.Text)
            data := ReadSheet(sheet)
        } catch as err {
            ToolTip()
            data := "", found := "", view := []
            col1Ctl.Delete(), col2Ctl.Delete(), idCtl.Delete(), list.Delete()
            statusCtl.Value := ""
            MsgBox("Could not read the sheet:`n" err.Message, title, "Icon!")
            return
        }
        ToolTip()
        textCache := Map()
        FillColumns(0, 0, 0)
    }

    ; Fills the column lists from the header row. keep1 / keep2 / keepId keep
    ; the current choice (0 = use the settings at the top of the script).
    FillColumns(keep1, keep2, keepId) {
        hdr := Trim(headerCtl.Value) = "" ? 0 : Integer(headerCtl.Value)
        headerAt := hdr - data.firstRow + 1
        startR := Max(1, headerAt + 1)
        names := [], letters := [], items := []
        headerNames := []
        Loop data.colCount {
            letter := ColumnLetter(data.firstCol + A_Index - 1)
            name := (headerAt >= 1 && headerAt <= data.rowCount)
                ? Trim(RegExReplace(CellText(data, headerAt, A_Index), "\s+", " ")) : ""
            letters.Push(letter), names.Push(name)
            headerNames.Push(name = "" ? letter : name)
            items.Push(letter (name = "" ? "" : " - " name))
        }
        missing := ""
        if !keep1 {
            keep1 := FindColumn(Column1Default, names, letters)
            if (!keep1 && Trim(Column1Default) != "")
                missing .= '`n"' Column1Default '"'
        }
        if !keep2 {
            keep2 := FindColumn(Column2Default, names, letters)
            if (!keep2 && Trim(Column2Default) != "")
                missing .= '`n"' Column2Default '"'
        }
        for ctl in [col1Ctl, col2Ctl] {
            ctl.Delete()
            ctl.Add(items)
        }
        col1Ctl.Choose(keep1 ? keep1 : 1)
        col2Ctl.Choose(keep2 ? keep2 : Min(2, data.colCount))
        idCtl.Delete()
        idCtl.Add(["(none)"])
        idCtl.Add(items)
        idCtl.Choose(keepId ? keepId : 1)
        Preview()
        if (missing != "")
            MsgBox("These columns are not on this sheet, so the first columns were picked:" missing
                , title, "Icon!")
    }

    Texts(c) {
        if !textCache.Has(c)
            textCache[c] := ColumnTexts(book, sheet, data, c)
        return textCache[c]
    }

    ; ---- output columns ----

    ShowColumns(select) {
        colList.Delete()
        for c in cols
            colList.Add(, c.name, c.keywords, c.value, TakeNames[c.take])
        if select
            colList.Modify(select, "Select Focus Vis")
    }

    PickColumn(lv, item, selected) {
        if !selected || item < 1 || item > cols.Length
            return
        c := cols[item]
        nameCtl.Value := c.name
        wordsCtl.Value := c.keywords
        valueCtl.Value := c.value
        takeCtl.Choose(c.take)
        TryIt()
    }

    ; The column described in the editor, or "" (after saying why) when it is
    ; not usable yet.
    ReadEditor() {
        c := {name: Trim(nameCtl.Value), keywords: Trim(wordsCtl.Value)
            , value: Trim(valueCtl.Value), take: takeCtl.Value}
        if (c.name = "") {
            MsgBox("Type a column name.", title, "Icon!")
            return ""
        }
        try {
            MakeExtractor(c.keywords, c.value, c.take > 1, caseCtl.Value)
        } catch as err {
            MsgBox("This rule does not work yet:`n" err.Message
                . (err.Extra != "" ? " (" err.Extra ")" : ""), title, "Icon!")
            return ""
        }
        return c
    }

    AddColumn(*) {
        if !(c := ReadEditor())
            return
        cols.Push(c)
        Changed(cols.Length)
    }

    UpdateColumn(*) {
        n := colList.GetNext()
        if !n {
            MsgBox("Select the column to update in the list first.", title, "Icon!")
            return
        }
        if !(c := ReadEditor())
            return
        cols[n] := c
        Changed(n)
    }

    RemoveColumn(*) {
        n := colList.GetNext()
        if !n
            return
        cols.RemoveAt(n)
        Changed(Min(n, cols.Length))
    }

    MoveColumn(step) {
        n := colList.GetNext()
        m := n + step
        if (!n || m < 1 || m > cols.Length)
            return
        t := cols[n], cols[n] := cols[m], cols[m] := t
        Changed(m)
    }

    Changed(select) {
        ShowColumns(select)
        try SaveColumns(SetupFile, cols)
        Preview()
    }

    ClearEditor(*) {
        colList.Modify(0, "-Select")
        nameCtl.Value := "", wordsCtl.Value := "", valueCtl.Value := ""
        takeCtl.Choose(1)
        TryIt()
    }

    UsePreset(*) {
        if (presetCtl.Value < 2)
            return
        valueCtl.Value := ValuePresets[presetCtl.Value - 1].pattern
        if TicketField(valueCtl.Value)
            wordsCtl.Value := ""             ; these find their own keywords
        presetCtl.Choose(1)              ; so the same preset can be picked again later
        TryIt()
    }

    ; Runs the rule in the editor on the "Try it on" text.
    TryIt() {
        SetTimer(tryLater, 0)
        if (Trim(valueCtl.Value) = "") {
            tryCtl.Value := "(type a value regex or pick a preset)"
            return
        }
        try {
            ex := MakeExtractor(wordsCtl.Value, Trim(valueCtl.Value), takeCtl.Value > 1, caseCtl.Value)
        } catch as err {
            tryCtl.Value := "Error: " err.Message (err.Extra != "" ? " (" err.Extra ")" : "")
            return
        }
        vals := ex(testCtl.Value)
        tryCtl.Value := vals.Length ? StrReplace(JoinValues(vals, takeCtl.Value), "`n", "  |  ")
            : "(nothing found)"
    }

    UseRowText(lv, row) {
        if (!row || row > view.Length)
            return
        testCtl.Value := OneLine(view[row].text)
        TryIt()
    }

    ; Right-click on the preview: works on the selected rows when the clicked
    ; row is one of them, otherwise on the clicked row only.
    ShowRowMenu(lv, item, isRightClick, x, y) {
        if (!item || item > view.Length)
            return
        menuRows := []
        r := 0
        while (r := lv.GetNext(r))
            menuRows.Push(r)
        isSelected := false
        for r in menuRows
            if (r = item)
                isSelected := true
        if !isSelected
            menuRows := [item]
        rowMenu.Show(x, y)
    }

    ; The full text of the rows (both source cells), one row per line.
    CopyRowText(*) {
        s := ""
        for r in menuRows
            s .= (A_Index = 1 ? "" : "`r`n") OneLine(view[r].text)
        A_Clipboard := s
        Notify("Copied the text of " menuRows.Length " row" (menuRows.Length = 1 ? "" : "s"))
    }

    ; Every preview column, tab-separated, so it pastes into Excel as columns.
    CopyWholeRows(*) {
        s := ""
        n := list.GetCount("Col")
        for r in menuRows {
            line := ""
            Loop n
                line .= (A_Index = 1 ? "" : "`t") list.GetText(r, A_Index)
            s .= (A_Index = 1 ? "" : "`r`n") line
        }
        A_Clipboard := s
        Notify("Copied " menuRows.Length " row" (menuRows.Length = 1 ? "" : "s"))
    }

    LoadSetup(*) {
        file := FileSelect(1, A_ScriptDir, "Load output columns", "Setup files (*.ini)")
        if (file = "")
            return
        loaded := LoadColumns(file)
        if !loaded.Length {
            MsgBox("No output columns found in that file.", title, "Icon!")
            return
        }
        cols := loaded
        Changed(0)
    }

    UseDefaults(*) {
        if MsgBox("Replace the output columns with the default ones?", title, "YesNo Icon?") != "Yes"
            return
        cols := DefaultCopy()
        Changed(0)
    }

    SaveSetup(*) {
        file := FileSelect("S16", A_ScriptDir "\MyColumns.ini", "Save the output columns as"
            , "Setup files (*.ini)")
        if (file = "")
            return
        if !RegExMatch(file, "i)\.ini$")
            file .= ".ini"
        try {
            SaveColumns(file, cols)
        } catch as err {
            MsgBox("Could not save the setup:`n" err.Message, title, "Icon!")
            return
        }
        Notify("Setup saved")
    }

    ; ---- preview and saving ----

    Preview() {
        found := "", view := []
        list.Delete()
        while (list.GetCount("Col") > 2)      ; Row and Text stay
            list.DeleteCol(3)
        if !data
            return
        if !cols.Length {
            statusCtl.Value := "Add an output column first."
            return
        }
        rules := []
        for c in cols {
            try {
                rules.Push(MakeExtractor(c.keywords, c.value, c.take > 1, caseCtl.Value))
            } catch as err {
                statusCtl.Value := 'Column "' c.name '": ' err.Message
                return
            }
        }
        outNames := [], outWrap := [], groupOf := [], isCheck := [], hasCheck := false
        index := Map()
        index.CaseSense := false
        for c in cols {
            if !index.Has(c.name) {
                outNames.Push(c.name), outWrap.Push(false)
                index[c.name] := outNames.Length
            }
            isCheck.Push(TicketField(c.value) = "check")     ; a note, not a value that was found
            hasCheck := hasCheck || isCheck[isCheck.Length]
            gi := index[c.name]
            groupOf.Push(gi)
            if (c.take = 3)
                outWrap[gi] := true
        }
        for k, name in outNames
            list.InsertCol(k + 2, "110", name)
        try {
            t1 := Texts(col1Ctl.Value), t2 := Texts(col2Ctl.Value)
        } catch as err {
            ToolTip()
            statusCtl.Value := "Could not read the columns: " err.Message
            return
        }
        same := (col1Ctl.Value = col2Ctl.Value)

        found := [], counts := [], withAny := 0, withCheck := 0
        Loop outNames.Length
            counts.Push(0)
        r := startR
        while (r <= data.rowCount) {
            text := same ? t1[r] : Trim(t1[r] " " t2[r])
            vals := [], hitAny := false, toCheck := false
            Loop outNames.Length
                vals.Push("")
            for k, rule in rules {
                gi := groupOf[k]
                if (vals[gi] != "")              ; an earlier rule already found it
                    continue
                v := JoinValues(rule(text), cols[k].take)
                if (v != "") {
                    vals[gi] := v
                    counts[gi]++
                    if isCheck[k]
                        toCheck := true
                    else
                        hitAny := true
                }
            }
            if !hasCheck                             ; without a check column: any empty value
                for v in vals
                    if (v = "")
                        toCheck := true
            withCheck += toCheck
            withAny += hitAny
            found.Push({row: data.firstRow + r - 1, i: r, text: text, values: vals, hitAny: hitAny})
            if (toCheck || !problemCtl.Value)
                view.Push(found[found.Length])
            if (Mod(found.Length, 2000) = 0)
                ToolTip("Extracting: row " r " of " data.rowCount "...")
            r++
        }

        ToolTip()
        list.Opt("-Redraw")
        shown := 0
        for f in view {
            if (++shown > MaxPreviewRows)
                break
            cells := [f.row, OneLine(f.text)]
            for v in f.values
                cells.Push(StrReplace(v, "`n", " | "))
            list.Add(, cells*)
        }
        list.Opt("+Redraw")
        s := withAny " of " found.Length " rows have a value.   To check: " withCheck "."
        for k, name in outNames
            s .= "   " name ": " counts[k]
        if (view.Length > MaxPreviewRows)
            s .= "   (preview shows the first " MaxPreviewRows ")"
        statusCtl.Value := s
    }

    SaveOutput(*) {
        Preview()
        if !found {
            MsgBox("Open a file and add an output column first.", title, "Icon!")
            return
        }
        SplitPath(path, , &dir, , &nameNoExt)
        dest := FileSelect("S16", dir "\" nameNoExt "_extracted.xlsx"
            , "Save the extracted columns as", "Excel Workbook (*.xlsx)")
        if (dest = "")
            return
        if !RegExMatch(dest, "i)\.xlsx$")
            dest .= ".xlsx"

        addRow := rowNumCtl.Value
        idCol := idCtl.Value - 1             ; 0 = (none)
        heads := []
        if addRow
            heads.Push("Row")
        if idCol
            heads.Push(headerNames[idCol])
        textFrom := addRow ? 2 : 1           ; first column saved as text
        textCol := 0                         ; where the text of columns 1 and 2 goes, 0 = not saved
        if textCtl.Value {
            heads.Push("Text")
            textCol := heads.Length
        }
        firstValue := heads.Length + 1
        for name in outNames
            heads.Push(name)

        keep := []
        for f in found
            if (f.hitAny || !skipCtl.Value)
                keep.Push(f)
        try {
            idTexts := idCol ? Texts(idCol) : ""
        } catch as err {
            MsgBox("Could not read the column to copy:`n" err.Message, title, "Icon!")
            return
        }

        arr := ComObjArray(12, keep.Length + 1, heads.Length)    ; 12 = VT_VARIANT
        for k, h in heads
            arr[0, k - 1] := h
        for n, f in keep {
            c := 0
            if addRow {
                arr[n, c] := f.row
                c++
            }
            if idCol {
                arr[n, c] := idTexts[f.i]
                c++
            }
            if textCol {
                arr[n, c] := SubStr(f.text, 1, 32767)    ; the most an Excel cell can hold
                c++
            }
            for v in f.values {
                arr[n, c] := v
                c++
            }
        }

        ToolTip("Saving...")
        xl := book.app, newWb := "", failed := ""
        try {
            xl.ScreenUpdating := false
            newWb := xl.Workbooks.Add()
            ws := newWb.Worksheets.Item(1)
            lastCell := ws.Cells(keep.Length + 1, heads.Length)
            if (SaveAsText && textFrom <= heads.Length)
                ws.Range(ws.Cells(1, textFrom), lastCell).NumberFormat := "@"
            if textCol                       ; always text, so "=..." or "-..." is not a formula
                ws.Columns.Item(textCol).NumberFormat := "@"
            rng := ws.Range(ws.Cells(1, 1), lastCell)
            rng.Value2 := arr
            ws.Range("1:1").Font.Bold := true
            rng.Columns.AutoFit()
            if textCol {                     ; long tickets: one line each, not a very wide column
                ws.Columns.Item(textCol).WrapText := false
                ws.Columns.Item(textCol).ColumnWidth := 60
            }
            for k, wrap in outWrap           ; one value per line: wrap so every line shows
                if wrap
                    ws.Columns.Item(firstValue + k - 1).WrapText := true
            rng.Rows.AutoFit()
            newWb.SaveAs(dest, 51)           ; xlOpenXMLWorkbook (.xlsx)
        } catch as err {
            failed := err.Message
        } finally {
            if newWb
                try newWb.Close(false)
            try xl.ScreenUpdating := true
        }
        ToolTip()
        if (failed != "") {
            MsgBox("Could not save " dest ":`n" failed
                . "`n`nIf the file is open in Excel, close it and try again.", title, "Icon!")
            return
        }
        if MsgBox("Saved " keep.Length " row" (keep.Length = 1 ? "" : "s") " to`n" dest
            . "`n`nOpen the folder?", title, "YesNo Iconi") = "Yes"
            Run('explorer.exe /select,"' dest '"')
    }

    OnSize(gObj, minMax, w, h) {
        if (minMax = -1)
            return
        list.GetPos(, &ly)
        list.Move(, , w - 20, h - ly - 50)
        statusCtl.Move(, , w - 20)
        for btn in [saveBtn, closeBtn]
            btn.Move(, h - 40)
    }
}

OneLine(s) => RegExReplace(s, "\s+", " ")

Notify(msg) {
    ToolTip(msg)
    SetTimer(() => ToolTip(), -2000)
}
