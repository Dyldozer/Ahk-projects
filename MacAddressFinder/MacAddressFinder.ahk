#Requires AutoHotkey v2.0
#SingleInstance Force

; =============================================================================
;  MAC Address Finder
;  Opens an Excel file, looks for MAC addresses in one column (or in every
;  column) and lists the row number of each row that contains at least one.
;  Text around the address, such as "/" or "MAC:", does not matter.
;  Needs Microsoft Excel installed. The workbook is opened read-only.
; =============================================================================

; ---------------------------- SETTINGS ---------------------------------------

; Column to search when a file opens: a header name ("Device ID") or a column
; letter ("F"). "" = all columns. You can also change it in the window.
SearchColumn := ""

SheetName       := ""     ; Sheet to open first. "" = the sheet that was active when saved
HeaderRow       := 1      ; Row holding the column names (only used to label columns)
LastRowColumn   := "A"    ; The search stops at the last filled row of this column (letter).
                          ; "" = search everything. You can also type a last row in the window.
SkipHiddenRows  := false  ; true = start with "Skip hidden rows" ticked
AllowDigitsOnly := true   ; true = 12 digits with no letters (123456789012) count as a MAC.
                          ; Set to false if serial or phone numbers show up in the results.

; -----------------------------------------------------------------------------

; Accepted formats (upper or lower case):
;   00:1A:2B:3C:4D:5E   00-1A-2B-3C-4D-5E   001A.2B3C.4D5E   001A-2B3C-4D5E
;   001A2B-3C4D5E       001A2B3C4D5E
; Longer hex strings, IPv6 addresses and GUIDs are not matched.
MacPattern := "i)(?:(?<![0-9A-F])|(?<=MAC))(?!(?<=M)AC[:-])(?:"
    . "(?<!\b[0-9A-F]{2}:)[0-9A-F]{2}(?::[0-9A-F]{2}){5}(?!:[0-9A-F]{2}(?![0-9A-F]))"
    . "|(?<!\b[0-9A-F]{2}-)[0-9A-F]{2}(?:-[0-9A-F]{2}){5}(?!-[0-9A-F]{2}(?![0-9A-F]))"
    . "|(?<!\b[0-9A-F]{4}[.-])[0-9A-F]{4}([.-])[0-9A-F]{4}\1[0-9A-F]{4}(?![.-][0-9A-F]{4})"
    . "|[0-9A-F]{6}-[0-9A-F]{6}"
    . "|(?<!-[0-9A-F]{4}-)[0-9A-F]{12}"
    . ")(?![0-9A-F])"

Main()

Main() {
    path := A_Args.Length ? A_Args[1] : PickFile()
    if (path = "")
        ExitApp()
    ShowWindow(path)
}

PickFile() => FileSelect(1, , "Select the Excel file to search"
    , "Excel Files (*.xlsx; *.xlsm; *.xlsb; *.xls; *.csv)")

; ---------------------------- MATCHING ---------------------------------------

; Returns an array of every MAC address found in text, as written.
FindMacs(text) {
    found := []
    if (StrLen(text) < 12)
        return found
    pos := 1
    while (pos := RegExMatch(text, MacPattern, &m, pos)) {
        if (AllowDigitsOnly || RegExMatch(m[0], "i)[A-F:.]") || StrLen(m[0]) = 17)
            found.Push(m[0])
        pos += m.Len
    }
    return found
}

; Searches sheet data from column first to last (positions inside the data).
; Returns one {row, cols, macs, text} per matching row; row is the Excel row.
FindMacRows(data, first, last) {
    results := []
    Loop data.rowCount {
        r := A_Index
        cols := "", macs := "", text := ""
        c := first
        while (c <= last) {
            value := CellText(data, r, c)
            found := FindMacs(value)
            if found.Length {
                cols .= (cols = "" ? "" : ", ") ColumnLetter(data.firstCol + c - 1)
                text .= (text = "" ? "" : " | ") RegExReplace(value, "\s+", " ")
                for mac in found
                    macs .= (macs = "" ? "" : ", ") mac
            }
            c++
        }
        if (macs != "")
            results.Push({row: data.firstRow + r - 1, cols: cols, macs: macs, text: text})
        if (Mod(r, 2000) = 0)
            ToolTip("Searching row " r " of " data.rowCount "...")
    }
    ToolTip()
    return results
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

CellText(data, r, c) {
    ; A one-cell sheet gives a plain value instead of an array
    v := (data.rowCount = 1 && data.colCount = 1) ? data.values : data.values[r, c]
    if IsObject(v)                       ; error cells such as #N/A
        return ""
    if (v is Float && v = Floor(v) && Abs(v) < 1e15)
        return String(Integer(v))        ; 123456789012.0 -> 123456789012
    return String(v)
}

; Excel row of the last cell with a value in the given column, or 0 if none.
LastFilledRow(data, letter) {
    Loop data.colCount {
        c := A_Index
        if (ColumnLetter(data.firstCol + c - 1) != letter)
            continue
        r := data.rowCount
        while (r > 0) {
            if (Trim(CellText(data, r, c), " `t`r`n") != "")
                return data.firstRow + r - 1
            r--
        }
    }
    return 0
}

; Marks each result whose row is hidden or filtered out in Excel.
MarkHidden(sheet, found) {
    for res in found {
        res.hidden := false
        try res.hidden := sheet.Rows.Item(res.row).Hidden ? true : false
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

; Position of SearchColumn in the dropdown (1 = all columns), or 0 if missing.
FindSearchColumn(names, letters) {
    want := Trim(SearchColumn)
    if (want = "")
        return 1
    for i, n in names
        if (n = want)                    ; not case-sensitive
            return i + 1
    for i, l in letters
        if (l = want)
            return i + 1
    return 0
}

; ---------------------------- WINDOW -----------------------------------------

ShowWindow(path) {
    book := "", data := "", sheet := "", allFound := [], results := []

    g := Gui("+Resize +MinSize700x400", "MAC Address Finder")
    g.MarginX := 10, g.MarginY := 10
    g.SetFont("s10", "Segoe UI")

    openBtn := g.Add("Button", "xm w110", "Open file...")
    fileCtl := g.Add("Text", "x+10 yp+5 w760", "")
    g.Add("Text", "xm y+15", "Sheet:")
    sheetCtl := g.Add("DropDownList", "x+5 yp-3 w220")
    g.Add("Text", "x+15 yp+3", "Column:")
    colCtl := g.Add("DropDownList", "x+5 yp-3 w300")

    g.Add("Text", "xm y+15", "Last row to search:")
    lastCtl := g.Add("Edit", "x+5 yp-3 w80 Number")
    hiddenCtl := g.Add("Checkbox", "x+15 yp+3 " (SkipHiddenRows ? "Checked" : ""), "Skip hidden rows")
    countCtl := g.Add("Text", "x+15 yp w480", "")

    list := g.Add("ListView", "xm y+15 w900 h450 Grid", ["Row", "Column", "MAC address", "Cell text", "Hidden"])
    list.ModifyCol(1, "70 Integer")
    list.ModifyCol(2, 80)
    list.ModifyCol(3, 260)
    list.ModifyCol(4, 390)
    list.ModifyCol(5, 60)

    copyBtn := g.Add("Button", "xm w150", "Copy row numbers")
    saveBtn := g.Add("Button", "x+10 w110", "Save CSV...")
    closeBtn := g.Add("Button", "x+10 w110", "Close")

    openBtn.OnEvent("Click", (*) => ((p := PickFile()) != "" ? LoadFile(p) : 0))
    sheetCtl.OnEvent("Change", (*) => LoadSheet())
    colCtl.OnEvent("Change", (*) => Search())
    lastCtl.OnEvent("Change", (*) => ShowFound())
    hiddenCtl.OnEvent("Click", (*) => ShowFound())
    copyBtn.OnEvent("Click", CopyRows)
    saveBtn.OnEvent("Click", SaveCsv)
    closeBtn.OnEvent("Click", (*) => ExitApp())
    g.OnEvent("Close", (*) => ExitApp())
    g.OnEvent("Escape", (*) => ExitApp())
    g.OnEvent("Size", OnSize)
    OnExit((*) => (book ? CloseWorkbook(book) : 0, 0))   ; never leave a hidden Excel running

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
                , "MAC Address Finder", "Icon!")
            return
        }
        ToolTip()
        if book
            CloseWorkbook(book)
        book := newBook, path := newPath
        fileCtl.Value := path

        sheets := []
        for ws in book.wb.Worksheets
            sheets.Push(ws.Name)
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
            data := "", allFound := [], results := []
            colCtl.Delete(), list.Delete()
            countCtl.Value := ""
            MsgBox("Could not read the sheet:`n" err.Message, "MAC Address Finder", "Icon!")
            return
        }
        ToolTip()

        names := [], letters := [], items := ["(All columns)"]
        headerAt := HeaderRow - data.firstRow + 1
        Loop data.colCount {
            letter := ColumnLetter(data.firstCol + A_Index - 1)
            name := (headerAt >= 1 && headerAt <= data.rowCount)
                ? Trim(RegExReplace(CellText(data, headerAt, A_Index), "\s+", " ")) : ""
            letters.Push(letter), names.Push(name)
            items.Push(letter (name = "" ? "" : " - " name))
        }
        colCtl.Delete()
        colCtl.Add(items)
        pick := FindSearchColumn(names, letters)
        colCtl.Choose(pick ? pick : 1)
        lastRow := LastRowColumn = "" ? 0 : LastFilledRow(data, LastRowColumn)
        lastCtl.Value := lastRow ? lastRow : ""
        Search()
        if !pick
            MsgBox('No column named "' SearchColumn '" on this sheet, so all columns were searched.'
                , "MAC Address Finder", "Icon!")
    }

    Search() {
        if !data
            return
        n := colCtl.Value - 1            ; 0 = all columns
        found := n ? FindMacRows(data, n, n) : FindMacRows(data, 1, data.colCount)
        MarkHidden(sheet, found)
        allFound := found
        ShowFound()
    }

    ; Lists the matches allowed by "Last row" and "Skip hidden rows", and says
    ; how many were left out so nothing goes missing unnoticed.
    ShowFound() {
        lastRow := lastCtl.Value = "" ? 0 : Integer(lastCtl.Value)     ; 0 = no limit
        results := [], below := 0, hidden := 0
        for res in allFound {
            if (lastRow && res.row > lastRow)
                below++
            else if (hiddenCtl.Value && res.hidden)
                hidden++
            else
                results.Push(res)
        }
        list.Opt("-Redraw")
        list.Delete()
        for res in results
            list.Add(, res.row, res.cols, res.macs, res.text, res.hidden ? "Yes" : "")
        list.Opt("+Redraw")
        countCtl.Value := results.Length (results.Length = 1 ? " row found" : " rows found")
            . (below ? "   (" below " more below row " lastRow ")" : "")
            . (hidden ? "   (" hidden " hidden, skipped)" : "")
    }

    CopyRows(*) {
        if !results.Length {
            Notify("No rows to copy")
            return
        }
        text := ""
        for res in results
            text .= (A_Index > 1 ? "`r`n" : "") res.row
        A_Clipboard := text
        Notify("Copied " results.Length " row number" (results.Length = 1 ? "" : "s"))
    }

    SaveCsv(*) {
        SplitPath(path, , &dir, , &nameNoExt)
        dest := FileSelect("S16", dir "\" nameNoExt "_mac_rows.csv", "Save results", "CSV (*.csv)")
        if (dest = "")
            return
        if !RegExMatch(dest, "i)\.csv$")
            dest .= ".csv"
        body := "Row,Column,MAC address,Cell text,Hidden`r`n"
        for res in results
            body .= res.row "," CsvField(res.cols) "," CsvField(res.macs) "," CsvField(res.text) "," (res.hidden ? "Yes" : "") "`r`n"
        try {
            f := FileOpen(dest, "w", "UTF-8")
            f.Write(body)
            f.Close()
        } catch as err {
            MsgBox("Could not save the file:`n" err.Message, "MAC Address Finder", "Icon!")
            return
        }
        Notify("Saved to " dest)
    }

    OnSize(gObj, minMax, w, h) {
        if (minMax = -1)
            return
        list.GetPos(, &ly)
        list.Move(, , w - 20, h - ly - 50)
        for btn in [copyBtn, saveBtn, closeBtn]
            btn.Move(, h - 40)
    }
}

CsvField(s) => '"' StrReplace(s, '"', '""') '"'

Notify(msg) {
    ToolTip(msg)
    SetTimer(() => ToolTip(), -2000)
}
