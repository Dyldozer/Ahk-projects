#Requires AutoHotkey v2.0
#SingleInstance Force

; =============================================================================
;  Excel Parser
;  Opens an Excel file, takes two columns and searches them with a regular
;  expression or a keyword list. Then saves two new Excel files: one with the
;  rows that match and one with the rows that do not.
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
                         ; Rows up to this one are kept at the top of both output files.
MaxPreviewRows := 5000   ; Most rows shown in the preview list (counts and saves use every row)

; Ready-made patterns for the "Preset" list. Add your own.
Presets := [
    {name: "Timestamps: x:xx, xx:xx, xxxx (valid times only)"
   , pattern: "(?<![\d:])(?:(?:[01]?\d|2[0-3]):[0-5]\d|(?:[01]\d|2[0-3])[0-5]\d)(?!\d)"},
    {name: "Timestamps: x:xx, xx:xx, xxxx (any digits)"
   , pattern: "(?<![\d:])(?:\d{1,2}:\d{2}|\d{4})(?!\d)"},
    {name: "Times with a colon only: x:xx, xx:xx"
   , pattern: "(?<![\d:])(?:[01]?\d|2[0-3]):[0-5]\d(?!\d)"},
    {name: "4-digit times only: xxxx"
   , pattern: "(?<![\d:])(?:[01]\d|2[0-3])[0-5]\d(?!\d)"},
    {name: "Times with AM/PM: 9:30 am, 12:05PM"
   , pattern: "(?<![\d:])(?:0?[1-9]|1[0-2]):[0-5]\d\s*[ap]\.?m\.?"},
    {name: "MAC address: colon-separated 00:1A:2B:3C:4D:5E"
   , pattern: "(?<![0-9A-Fa-f])(?<![0-9A-Fa-f][:.-])(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}(?![:.-]?[0-9A-Fa-f])"},
    {name: "MAC address: hyphen-separated 00-1A-2B-3C-4D-5E"
   , pattern: "(?<![0-9A-Fa-f])(?<![0-9A-Fa-f][:.-])(?:[0-9A-Fa-f]{2}-){5}[0-9A-Fa-f]{2}(?![:.-]?[0-9A-Fa-f])"},
    {name: "MAC address: Cisco dot-separated 001A.2B3C.4D5E"
   , pattern: "(?<![0-9A-Fa-f])(?<![0-9A-Fa-f][:.-])(?:[0-9A-Fa-f]{4}\.){2}[0-9A-Fa-f]{4}(?![:.-]?[0-9A-Fa-f])"},
    {name: "MAC address: unseparated 001A2B3C4D5E"
   , pattern: "(?<![0-9A-Fa-f])(?<![0-9A-Fa-f][:.-])[0-9A-Fa-f]{12}(?![:.-]?[0-9A-Fa-f])"},
    {name: "MAC address: all formats above"
   , pattern: "(?<![0-9A-Fa-f])(?<![0-9A-Fa-f][:.-])(?:(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}|(?:[0-9A-Fa-f]{4}\.){2}[0-9A-Fa-f]{4}|[0-9A-Fa-f]{12})(?![:.-]?[0-9A-Fa-f])"},
    {name: "Any number", pattern: "\d+"},
    {name: "Blank cell", pattern: "^\s*$"}
]

; -----------------------------------------------------------------------------

Main()

Main() {
    path := A_Args.Length ? A_Args[1] : PickFile()
    if (path = "")
        ExitApp()
    ShowWindow(path)
}

PickFile() => FileSelect(1, , "Select the Excel file to parse"
    , "Excel Files (*.xlsx; *.xlsm; *.xlsb; *.xls; *.csv)")

; ---------------------------- MATCHING ---------------------------------------

; Builds the test run on each cell: test(text, &hit) returns true when text
; matches and puts the matched text in hit. Returns "" when there is nothing to
; search for yet. Throws with a readable message when a pattern is invalid.
;   mode: 1 = regular expressions, one per line of patternText; a cell
;             matches when any of them matches
;         2 = keywords
MakeMatcher(mode, patternText, keywordText, allKeywords, wholeWords, caseSensitive) {
    opts := caseSensitive ? "" : "i"
    pat := "", pats := []

    if (mode = 1) {
        for line in StrSplit(patternText, "`n", "`r") {
            if (Trim(line) = "")
                continue
            p := AddOptions(line, opts)
            try RegExMatch("", p)        ; throws on a bad pattern
            catch as err
                throw Error("line " A_Index ": " err.Message, , err.Extra)
            pats.Push(p)
        }
        if !pats.Length
            return ""
        if (pats.Length = 1) {
            pat := pats[1]
            return TestOne
        }
        return TestFirst
    }

    words := []
    for w in StrSplit(keywordText, ["`n", ","], " `t`r")
        if (w != "")
            words.Push(w)
    if !words.Length
        return ""

    prefix := (opts = "" ? "" : opts ")") "(*UCP)"      ; (*UCP): \w knows accented letters
    alt := ""
    for w in words {
        p := "\Q" StrReplace(w, "\E", "\E\\E\Q") "\E"  ; keywords are plain text, not regex
        if wholeWords
            p := "(?<!\w)" p "(?!\w)"
        alt .= (alt = "" ? "" : "|") p
        pats.Push(prefix p)
    }
    if allKeywords
        return TestAll
    pat := prefix "(?:" alt ")"
    return TestOne

    TestOne(text, &hit) {
        if !RegExMatch(text, pat, &m)
            return false
        hit := m[0]
        return true
    }

    TestFirst(text, &hit) {              ; any pattern; the first one that matches wins
        for q in pats
            if RegExMatch(text, q, &m) {
                hit := m[0]
                return true
            }
        return false
    }

    TestAll(text, &hit) {
        found := ""
        for q in pats {
            if !RegExMatch(text, q, &m)
                return false
            found .= (found = "" ? "" : ", ") m[0]
        }
        hit := found
        return true
    }
}

; Adds AutoHotkey regex options (such as "i") to a pattern, merging them
; with options the pattern already starts with ("m)abc" -> "im)abc").
AddOptions(pattern, opts) {
    if (opts = "")
        return pattern
    if RegExMatch(pattern, "^(?:[imsxADJUXSC]|``[nra])*\)")
        return opts pattern
    return opts ")" pattern
}

; Runs the test over the data rows. Returns {rows, matched} where rows holds
; one {i, row, match, hit} per data row (i = position in the sheet data,
; row = Excel row number).
;   scope: 1 = column 1, 2 = column 2, 3 = either column, 4 = both columns
MatchRows(data, startR, test, t1, t2, scope) {
    rows := [], matched := 0
    r := startR
    while (r <= data.rowCount) {
        h1 := "", h2 := ""
        switch scope {
            case 1: ok := test(t1[r], &h1)
            case 2: ok := test(t2[r], &h2)
            case 3:
                a := test(t1[r], &h1)
                b := test(t2[r], &h2)
                ok := a || b
            default: ok := test(t1[r], &h1) && test(t2[r], &h2)
        }
        hit := (h1 != "" && h2 != "") ? h1 " | " h2 : h1 h2
        rows.Push({i: r, row: data.firstRow + r - 1, match: ok, hit: hit})
        matched += ok
        r++
    }
    return {rows: rows, matched: matched}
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
; as a number (0.5208...) is searched as "12:30" and not as a fraction.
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

; Saves a copy of the sheet as a new workbook with the given rows taken out.
; The copy keeps the formatting, column widths and every other column.
; Formulas are turned into their values first, so deleting rows cannot
; break them.
ExportSheet(book, sheetName, deleteRows, dest) {
    xl := book.app
    newWb := ""
    try {
        xl.ScreenUpdating := false
        xl.EnableEvents := false
        book.wb.Worksheets.Item(sheetName).Copy()      ; no target = new workbook
        newWb := xl.ActiveWorkbook
        ws := newWb.Worksheets.Item(1)
        try ws.Unprotect("")                           ; works when there is no password
        try {
            if ws.FilterMode                           ; filtered rows would be skipped by Delete
                ws.ShowAllData()
        }
        try {                                          ; throws when there are no formulas
            for area in ws.UsedRange.SpecialCells(-4123).Areas   ; xlCellTypeFormulas
                area.Value2 := area.Value2
        }
        DeleteRows(ws, deleteRows)
        try {
            links := newWb.LinkSources(1)              ; xlExcelLinks
            if IsObject(links)
                for l in links
                    newWb.BreakLink(l, 1)
        }
        newWb.SaveAs(dest, 51)                         ; xlOpenXMLWorkbook (.xlsx)
    } finally {
        if newWb
            try newWb.Close(false)
        try xl.EnableEvents := true
        try xl.ScreenUpdating := true
    }
}

; Deletes whole rows (Excel row numbers, ascending). Runs of rows are deleted
; together, many runs per call, from the bottom up so the row numbers of the
; runs still to delete do not move.
DeleteRows(ws, rows) {
    if !rows.Length
        return
    blocks := []
    s := rows[1], e := s
    i := 2
    while (i <= rows.Length) {
        r := rows[i]
        if (r = e + 1) {
            e := r
        } else {
            blocks.Push([s, e])
            s := r, e := r
        }
        i++
    }
    blocks.Push([s, e])

    addr := "", done := 0
    i := blocks.Length
    while (i >= 1) {
        part := blocks[i][1] ":" blocks[i][2]
        if (addr != "" && StrLen(addr) + StrLen(part) + 1 > 250) {   ; Range() takes 255 chars at most
            DeleteAddress(ws, addr)
            addr := ""
        }
        addr .= (addr = "" ? "" : ",") part
        i--
        if (Mod(++done, 500) = 0)
            ToolTip("Removing rows: " done " of " blocks.Length " groups...")
    }
    DeleteAddress(ws, addr)
    ToolTip()
}

; Deletes the rows of an address such as "40:52,31:31,7:9" (listed bottom
; first). Excel refuses some multi-part deletes, for example inside a table;
; then each part is deleted on its own.
DeleteAddress(ws, addr) {
    try {
        ws.Range(addr).EntireRow.Delete()
    } catch {
        for part in StrSplit(addr, ",")
            ws.Range(part).EntireRow.Delete()
    }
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
    title := "Excel Parser"
    book := "", data := "", sheet := ""
    textCache := Map(), result := "", startR := 1
    deferred := (*) => Search()

    g := Gui("+Resize +MinSize820x520", title)
    g.MarginX := 10, g.MarginY := 10
    g.SetFont("s10", "Segoe UI")

    openBtn := g.Add("Button", "xm w110", "Open file...")
    fileCtl := g.Add("Text", "x+10 yp+5 w860", "")

    g.Add("Text", "xm y+15", "Sheet:")
    sheetCtl := g.Add("DropDownList", "x+5 yp-3 w220")
    g.Add("Text", "x+15 yp+3", "Header row:")
    headerCtl := g.Add("Edit", "x+5 yp-3 w50 Number", HeaderRow)

    g.Add("Text", "xm y+12", "Column 1:")
    col1Ctl := g.Add("DropDownList", "x+5 yp-3 w260")
    g.Add("Text", "x+15 yp+3", "Column 2:")
    col2Ctl := g.Add("DropDownList", "x+5 yp-3 w260")
    g.Add("Text", "x+15 yp+3", "Search in:")
    scopeCtl := g.Add("DropDownList", "x+5 yp-3 w150 Choose3"
        , ["Column 1", "Column 2", "Either column", "Both columns"])

    modeRegex := g.Add("Radio", "xm y+15 Checked", "Regular expressions")
    modeWords := g.Add("Radio", "x+20", "Keywords")
    caseCtl := g.Add("CheckBox", "x+30", "Case-sensitive")

    g.Add("Text", "xm y+12 w70", "Preset:")
    names := ["(pick a preset to add it to the patterns)"]
    for p in Presets
        names.Push(p.name)
    presetCtl := g.Add("DropDownList", "x+5 yp-3 w420 Choose1", names)
    g.Add("Text", "x+10 yp+3", "A row matches when any pattern matches.")
    g.Add("Text", "xm y+10 w70", "Patterns:")
    patternCtl := g.Add("Edit", "x+5 yp-3 w880 r3 Multi WantReturn")
    g.Add("Text", "xp y+2", "One pattern per line.")

    g.Add("Text", "xm y+12 w70", "Keywords:")
    wordsCtl := g.Add("Edit", "x+5 yp-3 w500 r3 Multi WantReturn")
    g.Add("Text", "x+10 yp+3", "One per line or comma-separated.")
    allCtl := g.Add("DropDownList", "xp y+8 w220 Choose1"
        , ["Match any keyword", "Match all keywords"])
    wholeCtl := g.Add("CheckBox", "xp y+8 Checked", "Whole words only")

    g.Add("Text", "xm y+15", "Show:")
    showCtl := g.Add("DropDownList", "x+5 yp-3 w160 Choose1"
        , ["All rows", "Matching rows", "Non-matching rows"])
    statusCtl := g.Add("Text", "x+15 yp+3 w700", "")

    list := g.Add("ListView", "xm y+10 w960 h300 Grid"
        , ["Row", "Match", "Column 1", "Column 2", "Matched text"])
    list.ModifyCol(1, "70 Integer")
    list.ModifyCol(2, 60)
    list.ModifyCol(3, 330)
    list.ModifyCol(4, 330)
    list.ModifyCol(5, 150)

    saveBtn := g.Add("Button", "xm w270", "Save matching / non-matching files...")
    copyBtn := g.Add("Button", "x+10 w200", "Copy matching row numbers")
    closeBtn := g.Add("Button", "x+10 w100", "Close")

    openBtn.OnEvent("Click", (*) => ((p := PickFile()) != "" ? LoadFile(p) : 0))
    sheetCtl.OnEvent("Change", (*) => LoadSheet())
    headerCtl.OnEvent("Change", (*) => (data ? FillColumns(col1Ctl.Value, col2Ctl.Value) : 0))
    for ctl in [col1Ctl, col2Ctl, scopeCtl, allCtl, showCtl]
        ctl.OnEvent("Change", (*) => Search())
    for ctl in [modeRegex, modeWords]
        ctl.OnEvent("Click", (*) => (UpdateMode(), Search()))
    for ctl in [caseCtl, wholeCtl]
        ctl.OnEvent("Click", (*) => Search())
    for ctl in [patternCtl, wordsCtl]
        ctl.OnEvent("Change", (*) => SetTimer(deferred, -400))   ; wait for typing to pause
    presetCtl.OnEvent("Change", UsePreset)
    saveBtn.OnEvent("Click", SaveFiles)
    copyBtn.OnEvent("Click", CopyRows)
    closeBtn.OnEvent("Click", (*) => ExitApp())
    g.OnEvent("Close", (*) => ExitApp())
    g.OnEvent("Escape", (*) => ExitApp())
    g.OnEvent("Size", OnSize)
    OnExit((*) => (book ? CloseWorkbook(book) : 0, 0))   ; never leave a hidden Excel running

    UpdateMode()
    g.Show()
    LoadFile(path)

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
            data := "", result := ""
            col1Ctl.Delete(), col2Ctl.Delete(), list.Delete()
            statusCtl.Value := ""
            MsgBox("Could not read the sheet:`n" err.Message, title, "Icon!")
            return
        }
        ToolTip()
        textCache := Map()
        FillColumns(0, 0)
    }

    ; Fills both column lists from the header row. keep1 / keep2 keep the
    ; current choice (0 = use the settings at the top of the script).
    FillColumns(keep1, keep2) {
        hdr := Trim(headerCtl.Value) = "" ? 0 : Integer(headerCtl.Value)
        headerAt := hdr - data.firstRow + 1
        startR := Max(1, headerAt + 1)
        names := [], letters := [], items := []
        Loop data.colCount {
            letter := ColumnLetter(data.firstCol + A_Index - 1)
            name := (headerAt >= 1 && headerAt <= data.rowCount)
                ? Trim(RegExReplace(CellText(data, headerAt, A_Index), "\s+", " ")) : ""
            letters.Push(letter), names.Push(name)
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
        Search()
        if (missing != "")
            MsgBox("These columns are not on this sheet, so the first columns were picked:" missing
                , title, "Icon!")
    }

    UpdateMode() {
        rx := modeRegex.Value
        for ctl in [presetCtl, patternCtl]
            ctl.Enabled := rx
        for ctl in [wordsCtl, allCtl, wholeCtl]
            ctl.Enabled := !rx
    }

    UsePreset(*) {
        if (presetCtl.Value < 2)
            return
        add := Presets[presetCtl.Value - 1].pattern
        presetCtl.Choose(1)              ; so the same preset can be picked again later
        current := RTrim(patternCtl.Value, " `t`r`n")
        for line in StrSplit(current, "`n", "`r")
            if (line = add)
                return                   ; already in the list
        patternCtl.Value := current = "" ? add : current "`r`n" add
        modeRegex.Value := 1
        UpdateMode()
        Search()
    }

    Texts(c) {
        if !textCache.Has(c)
            textCache[c] := ColumnTexts(book, sheet, data, c)
        return textCache[c]
    }

    Search() {
        SetTimer(deferred, 0)
        result := ""
        list.Delete()
        if !data
            return
        c1 := col1Ctl.Value, c2 := col2Ctl.Value
        list.ModifyCol(3, , col1Ctl.Text)
        list.ModifyCol(4, , col2Ctl.Text)
        try {
            test := MakeMatcher(modeRegex.Value ? 1 : 2, patternCtl.Value, wordsCtl.Value
                , allCtl.Value = 2, wholeCtl.Value, caseCtl.Value)
        } catch as err {
            statusCtl.Value := "Pattern error: " err.Message
                . (err.Extra != "" ? " (" err.Extra ")" : "")
            return
        }
        if !test {
            statusCtl.Value := modeRegex.Value ? "Type a pattern or pick a preset." : "Type some keywords."
            return
        }
        try {
            t1 := Texts(c1), t2 := Texts(c2)
        } catch as err {
            ToolTip()
            statusCtl.Value := "Could not read the columns: " err.Message
            return
        }
        result := MatchRows(data, startR, test, t1, t2, scopeCtl.Value)

        show := showCtl.Value, shown := 0
        list.Opt("-Redraw")
        for res in result.rows {
            if (show = 2 && !res.match) || (show = 3 && res.match)
                continue
            if (++shown > MaxPreviewRows)
                break
            list.Add(, res.row, res.match ? "Yes" : "", OneLine(t1[res.i]), OneLine(t2[res.i]), res.hit)
        }
        list.Opt("+Redraw")
        total := result.rows.Length
        statusCtl.Value := result.matched " matching, " (total - result.matched) " not matching, of "
            . total " data rows" (shown > MaxPreviewRows ? "   (preview shows the first " MaxPreviewRows ")" : "")
    }

    SaveFiles(*) {
        Search()                         ; use what is typed right now
        if !result {
            MsgBox("Enter a pattern or keywords first.", title, "Icon!")
            return
        }
        SplitPath(path, , &dir, , &nameNoExt)
        dest1 := FileSelect("S16", dir "\" nameNoExt "_matching.xlsx"
            , "Save the matching rows as (the non-matching file is saved next to it)"
            , "Excel Workbook (*.xlsx)")
        if (dest1 = "")
            return
        if !RegExMatch(dest1, "i)\.xlsx$")
            dest1 .= ".xlsx"
        SplitPath(dest1, , &outDir, , &base)
        dest2 := outDir "\" RegExReplace(base, "i)_matching$") "_not_matching.xlsx"
        if (dest2 = dest1)
            dest2 := outDir "\" base "_2.xlsx"
        if FileExist(dest2) && MsgBox(dest2 "`n`nalready exists. Replace it?", title, "YesNo Icon?") != "Yes"
            return

        matchRows := [], otherRows := []
        for res in result.rows
            (res.match ? matchRows : otherRows).Push(res.row)

        done := []
        for job in [{dest: dest1, del: otherRows, n: matchRows.Length, what: "matching"}
                  , {dest: dest2, del: matchRows, n: otherRows.Length, what: "non-matching"}] {
            ToolTip("Saving the " job.what " rows...")
            try {
                ExportSheet(book, sheetCtl.Text, job.del, job.dest)
            } catch as err {
                ToolTip()
                MsgBox("Could not save " job.dest ":`n" err.Message
                    . "`n`nIf the file is open in Excel, close it and try again.", title, "Icon!")
                return
            }
            done.Push(job.n " " job.what " row" (job.n = 1 ? "" : "s") ":`n" job.dest)
        }
        ToolTip()
        if MsgBox("Saved`n`n" done[1] "`n`n" done[2] "`n`nOpen the folder?", title, "YesNo Iconi") = "Yes"
            Run('explorer.exe /select,"' dest1 '"')
    }

    CopyRows(*) {
        Search()
        if !result || !result.matched {
            Notify("No matching rows to copy")
            return
        }
        text := ""
        for res in result.rows
            if res.match
                text .= (text = "" ? "" : "`r`n") res.row
        A_Clipboard := text
        Notify("Copied " result.matched " row number" (result.matched = 1 ? "" : "s"))
    }

    OnSize(gObj, minMax, w, h) {
        if (minMax = -1)
            return
        list.GetPos(, &ly)
        list.Move(, , w - 20, h - ly - 50)
        patternCtl.Move(, , w - 95)
        for btn in [saveBtn, copyBtn, closeBtn]
            btn.Move(, h - 40)
    }
}

OneLine(s) => RegExReplace(s, "\s+", " ")

Notify(msg) {
    ToolTip(msg)
    SetTimer(() => ToolTip(), -2000)
}
