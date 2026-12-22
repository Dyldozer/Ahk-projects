#Requires AutoHotkey v2.0
#SingleInstance Force

; =============================================================================
;  Excel Row Editor
;  Shows one row of an Excel file at a time in edit boxes, so missing data can
;  be filled in and saved back to the same file. MAC addresses found in the
;  comments are listed with checkboxes that put them in, or take them out of,
;  the "MACs to add" and "MACs to remove" boxes. A searchable list of codes
;  works the same way.
;  Needs Microsoft Excel installed.
; =============================================================================

; ---------------------------- CODES ------------------------------------------

; The codes in the searchable list: "description", "code". Keep the codes in
; quotes, so leading zeros stay. A code can't contain a comma or semicolon.
; Every description must be different: of two that are the same, only the last
; one's code is kept. The list shows them sorted by description.
CodeMap := Map(                          ; PLACEHOLDER - put your own codes here
    "Description of code 1", "CODE1",
    "Description of code 2", "CODE2",
    "Description of code 3", "CODE3"
)

; ---------------------------- SETTINGS ---------------------------------------

HeaderRow    := 1          ; Row holding the column names. 0 = no header row.
FirstColumn  := 1          ; Column of the account number (1 = A). The others follow it, in
                           ; this order: tech id, start, stop, add, remove, comments.
CodesColumn  := 9          ; Column of the codes (9 = I)
BuryColumn   := 10         ; Column of "Refer to bury" (10 = J)
MaintColumn  := 11         ; Column of "Refer to Maint" (11 = K)
ExtraColumn  := 12         ; Column of the additional comments (12 = L)
NotDoneColumn := 13        ; Column of "Not Done" (13 = M)
CheckedText  := "Yes"      ; Written for a checked checkbox. Unchecked = empty cell
MissingColor := "FFF4C2"   ; Background of an empty box
MacSeparator := ":"        ; How checked MACs are written: ":" "-" or "" (none)

; "Save & next" writes the file to disk after this many rows. If your file is so
; large that every save is slow, use for example 10. "Save row", opening another
; file and closing the window always write to disk.
RowsPerFileSave := 1

; 02:5E:10:AF:33:C8, 02-5E-10-AF-33-C8, 025E.10AF.33C8 or 025E10AF33C8
MacRx := "(?<![0-9A-Fa-f])(?<![0-9A-Fa-f][:.-])(?:(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}"
    . "|(?:[0-9A-Fa-f]{4}\.){2}[0-9A-Fa-f]{4}|[0-9A-Fa-f]{12})(?![:.-]?[0-9A-Fa-f])"

; -----------------------------------------------------------------------------

if (A_LineFile = A_ScriptFullPath)
    Main()

; editorClass: ExcelRowEditorModern.ahk uses its own window with the code of this file.
Main(editorClass := RowEditor) {
    path := A_Args.Length ? A_Args[1] : PickFile()
    editor := editorClass()
    while !(path != "" && editor.Open(path)) {
        if (path = "")
            ExitApp()
        path := PickFile()
    }
}

PickFile() => FileSelect(1, , "Select the Excel file to edit"
    , "Excel Files (*.xlsx; *.xlsm; *.xlsb; *.xls)")

; ---------------------------- MAC ADDRESSES ----------------------------------

; The 12 hex digits of a MAC in any format, for comparing.
MacKey(mac) => StrUpper(RegExReplace(mac, "[^0-9A-Fa-f]"))

FormatMac(mac) => RegExReplace(MacKey(mac), "(..)(?!$)", "$1" MacSeparator)

; Every different MAC in the text, in order: {key, mac, context}.
FindMacs(text) {
    out := [], seen := Map(), pos := 1
    while RegExMatch(text, MacRx, &m, pos) {
        pos := m.Pos + m.Len
        key := MacKey(m[0])
        if seen.Has(key)
            continue
        seen[key] := true
        start := Max(1, m.Pos - 35)
        before := SubStr(text, start, m.Pos - start)
        after := SubStr(text, pos, 35)
        if (start > 1)                                   ; cut at whole words
            before := "..." RegExReplace(before, "^\S*\s+")
        if (pos + 35 <= StrLen(text))
            after := RegExReplace(after, "\s+\S*$") "..."
        out.Push({key: key, mac: FormatMac(key)
            , context: Trim(RegExReplace(before "[MAC]" after, "\s+", " "))})
    }
    return out
}

HasMac(text, key) {
    for found in FindMacs(text)
        if (found.key = key)
            return true
    return false
}

AddMac(text, key) {
    if HasMac(text, key)
        return text
    return AppendLine(text, FormatMac(key))
}

AppendLine(text, line) {
    text := RTrim(text, " `t`r`n")
    return text (text = "" ? "" : "`n") line
}

; Takes a MAC out in whatever format it is written, with the comma or the line
; it leaves behind. Other text in the box is kept.
RemoveMac(text, key) {
    out := []
    for line in StrSplit(text, "`n", "`r") {
        pos := 1, hit := false
        while RegExMatch(line, MacRx, &m, pos) {
            if (MacKey(m[0]) = key) {
                line := SubStr(line, 1, m.Pos - 1) SubStr(line, m.Pos + m.Len)
                pos := m.Pos, hit := true
            } else
                pos := m.Pos + m.Len
        }
        if hit {
            line := RegExReplace(line, "[,;]\s*(?=[,;]|$)")
            line := Trim(RegExReplace(line, "^\s*[,;]\s*"))
            if (line = "")
                continue
        }
        out.Push(line)
    }
    s := ""
    for line in out
        s .= (A_Index = 1 ? "" : "`n") line
    return s
}

; ---------------------------- CODES ------------------------------------------

; The entries of a text, one per line or separated by commas or semicolons, as
; the keys of a Map that ignores case.
CodesIn(text) {
    out := Map()
    out.CaseSense := false
    for part in StrSplit(text, ["`n", ",", ";"], " `t`r")
        if (part != "")
            out[part] := true
    return out
}

; Takes a code out, with the comma or the line it leaves behind.
RemoveCode(text, code) {
    out := ""
    for line in StrSplit(text, "`n", "`r") {
        line := RegExReplace(line, "i)(?:^|[,;])\s*\Q" code "\E\s*(?=[,;]|$)", , &hits)
        if hits {
            line := Trim(RegExReplace(line, "^\s*[,;]\s*"))
            if (line = "")
                continue
        }
        out .= line "`n"
    }
    return SubStr(out, 1, -1)
}

; True when every word of the search is in the code or its description.
CodeMatches(search, code, description) {
    for word in StrSplit(search, " ")
        if !InStr(code " " description, word) && word != ""
            return false
    return true
}

; ---------------------------- EXCEL ------------------------------------------

; Opens the workbook in its own hidden Excel, so workbooks you already have
; open are not touched. Macros and link updates are disabled.
OpenWorkbook(path) {
    try xl := ComObject("Excel.Application")
    catch as err {
        if (err.Message ~= "i)800401F3|80040154")   ; invalid class string, class not registered
            throw Error("The desktop version of Microsoft Excel is not installed on this computer. "
                . "This tool needs it to open and save files.")
        throw err
    }
    try {
        xl.Visible := false
        xl.DisplayAlerts := false
        xl.AutomationSecurity := 3       ; msoAutomationSecurityForceDisable
        ; The dummy passwords make a protected file fail instead of waiting
        ; on a hidden password prompt. Other files ignore them.
        wb := xl.Workbooks.Open(path, 0, false, , "-", "-", true)
        if wb.ReadOnly
            throw Error("It can only be opened read-only. If it is open in Excel or in use by "
                . "someone else, close it there and try again.")
        try wb.CheckCompatibility := false
    } catch as err {
        try wb.Close(false)
        try xl.Quit()
        throw err
    }
    return {app: xl, wb: wb}
}

CloseWorkbook(book) {
    try book.wb.Close(false)
    try book.app.Quit()
}

; The last row with anything in the seven columns.
LastDataRow(sheet) {
    cell := sheet.Range(sheet.Columns(FirstColumn), sheet.Columns(FirstColumn + 6))
        .Find("*", , -4123, , 1, 2)      ; xlFormulas, xlByRows, xlPrevious
    return cell ? cell.Row : 0
}

; Whether the text of a cell means that its checkbox is checked.
IsYes(text) => !RegExMatch(Trim(text), "i)^(|no?|false|0)$")

; The text of a cell as Excel displays it, but long numbers with all digits.
ReadCell(book, cell) {
    v := cell.Value2
    if (v is String)
        return StrReplace(StrReplace(v, "`r`n", "`n"), "`r", "`n")
    if !(v is Float)                     ; TRUE / FALSE, or an error such as #N/A
        return cell.Text
    whole := (v = Floor(v) && Abs(v) < 1e16)
    if (cell.NumberFormat = "General" || cell.NumberFormat = "@")
        return whole ? Format("{:d}", Integer(v)) : Format("{:.15g}", v)
    try text := book.app.WorksheetFunction.Text(v, cell.NumberFormatLocal)
    catch
        text := cell.Text
    return whole && RegExMatch(text, "i)^-?\d[.,]?\d*E\+") ? Format("{:d}", Integer(v)) : text
}

; What a column holds, from its first filled cell: "text", "number", "time" or
; "" when it is empty. New values are stored the same way.
ColumnStyle(sheet, col) {
    Loop 50 {
        cell := sheet.Cells(HeaderRow + A_Index, col)
        v := cell.Value2
        if (v is String && v = "")
            continue
        if !(v is Float)
            return {type: "text"}
        fmt := cell.NumberFormat
        return {type: IsTimeFormat(fmt) ? "time" : "number", format: fmt}
    }
    return {type: ""}
}

IsTimeFormat(fmt) => InStr(fmt, "h") > 0

; Writes one box to its cell. kind: "id", "time", "text" or "check".
WriteCell(cell, kind, text, style) {
    if (StrLen(text) > 32767)
        throw Error("The text is longer than the 32,767 characters an Excel cell can hold.")
    fmt := cell.NumberFormat
    if (text = "" || fmt = "@") {
        cell.Value2 := text
        return
    }
    if (kind = "id" && style.type = "number" && RegExMatch(text, "^(0|[1-9]\d{0,14})$")) {
        cell.Value2 := Float(text)       ; Excel keeps only 15 digits of a number
        return
    }
    if (kind = "time") {
        isTime := IsTimeFormat(fmt)
        if (!isTime && fmt = "General" && style.type = "time") {
            cell.NumberFormat := style.format
            isTime := true
        }
        if (isTime && (clock := ClockTime(text)) != "") {
            cell.Value2 := clock
            return
        }
        ; Like typing it into Excel, unless the column holds text or Excel would
        ; read it as a formula or drop a leading 0.
        if (style.type != "text" && !RegExMatch(text, "^([=+\-@]|0\d+$)")) {
            cell.Value2 := text
            return
        }
    }
    cell.Value2 := "'" text              ; the ' tells Excel to keep it as text
}

; 9:30, 930, 1526, 9:30a, 9:30 pm -> 24-hour "15:26", or "" if it is not a time.
ClockTime(text) {
    if !RegExMatch(Trim(text), "i)^(\d{1,2}):?(\d{2})\s*(?:([ap])\.?(?:m\.?)?)?$", &m)
        return ""
    h := Integer(m[1])
    if (m[2] > 59 || h > 23 || (m[3] != "" && (h < 1 || h > 12)))
        return ""
    if (m[3] != "")
        h := Mod(h, 12) + (m[3] = "p" ? 12 : 0)
    return Format("{:02}:{}", h, m[2])
}

; ---------------------------- WINDOW -----------------------------------------

class RowEditor {
    book := "", sheet := "", path := "", sheetName := ""
    row := 0, first := 0, last := 0, lastData := 0
    unsavedRows := 0                     ; rows in Excel's memory but not on disk yet

    __New() {
        this.refreshLater := (*) => this.RefreshMacs()
        this.Build()
        OnExit((*) => (this.CloseBook(), 0))
    }

    Build() {
        g := this.gui := Gui("+Resize +MinSize1000x640", "Excel Row Editor")
        g.MarginX := 14, g.MarginY := 12
        g.SetFont("s10", "Segoe UI")

        ; ----- File -----
        g.Add("Button", "xm ym w110 h28", "Open file...").OnEvent("Click", (*) => this.OpenOther())
        this.fileText := g.Add("Text", "x134 yp+5 w590 r1 +0x4000 +0x80")   ; long paths end in ...
        this.sheetText := g.Add("Text", "x744 yp w45", "Sheet:")
        this.sheetCtl := g.Add("DropDownList", "x792 yp-4 w194")
        this.sheetCtl.OnEvent("Change", (*) => this.ChangeSheet())

        ; ----- Row number, and the rows to work on -----
        g.SetFont("s18 bold")
        this.rowText := g.Add("Text", "xm y50 w150 h34 +0x200")
        g.SetFont("s10 norm")
        this.posText := g.Add("Text", "x166 y50 w170 h34 +0x200")
        g.Add("Text", "x344 y50 h34 +0x200", "Begin row:")
        this.beginCtl := g.Add("Edit", "x416 y54 w70 Number")
        g.Add("Text", "x502 y50 h34 +0x200", "End row:")
        this.endCtl := g.Add("Edit", "x562 y54 w70 Number")
        g.Add("Button", "x642 y53 w90 h28", "Set range").OnEvent("Click", (*) => this.SetRange())
        this.prevBtn := g.Add("Button", "x776 y53 w100 h28", "< Previous")
        this.nextBtn := g.Add("Button", "x886 y53 w100 h28", "Next >")
        this.prevBtn.OnEvent("Click", (*) => this.Go(-1))
        this.nextBtn.OnEvent("Click", (*) => this.Go(1))

        ; ----- Full comments -----
        g.Add("Text", "xm y94", "Full comments:")
        g.SetFont("s11")
        comments := g.Add("Edit", "xm y115 w972 h180 Multi WantReturn VScroll")
        g.SetFont("s10")
        this.commentsCtl := comments

        ; ----- The other columns -----
        account := this.AddField(14, "Account number:")
        tech := this.AddField(166, "Tech ID:")
        start := this.AddField(318, "Start time:")
        stop := this.AddField(470, "Stop time:")
        bury := g.Add("CheckBox", "x628 y328 w116 h25", "Refer to bury")
        maint := g.Add("CheckBox", "x752 y328 w124 h25", "Refer to Maint")
        notDone := g.Add("CheckBox", "x884 y328 w102 h25", "Not Done")
        this.add := this.AddMacPanel(14, "MACs to add:")
        this.rem := this.AddMacPanel(412, "MACs to remove:")
        this.extraLabel := g.Add("Text", "xm y629 w300", "Additional comments:")
        this.extraCtl := g.Add("Edit", "xm y650 w774 h56 Multi WantReturn VScroll")
        this.codes := this.AddCodePanel(810)
        this.lower := []                 ; everything under the comments, for Resize
        for ctl in g {
            ctl.GetPos(, &y)
            if (y > 300)
                this.lower.Push({ctl: ctl, y: y})
        }
        this.add.other := this.rem, this.rem.other := this.add

        ; The first seven are in the order of the Excel columns.
        this.fields := [
            {name: "Account number", ctl: account, kind: "id"},
            {name: "Tech ID", ctl: tech, kind: "id"},
            {name: "Start time", ctl: start, kind: "time"},
            {name: "Stop time", ctl: stop, kind: "time"},
            {name: "MACs to add", ctl: this.add.edit, kind: "text", wrap: true},
            {name: "MACs to remove", ctl: this.rem.edit, kind: "text", wrap: true},
            {name: "Full comments", ctl: comments, kind: "text"},
            {name: "Codes", ctl: this.codes.edit, kind: "text", wrap: true, col: CodesColumn},
            {name: "Refer to bury", ctl: bury, kind: "check", col: BuryColumn},
            {name: "Refer to Maint", ctl: maint, kind: "check", col: MaintColumn},
            {name: "Additional comments", ctl: this.extraCtl, kind: "text", col: ExtraColumn},
            {name: "Not Done", ctl: notDone, kind: "check", col: NotDoneColumn}
        ]
        for i, f in this.fields {
            if (i <= 7)
                f.col := FirstColumn + i - 1
            f.loaded := "", f.yellow := false
            f.ctl.OnEvent(f.kind = "check" ? "Click" : "Change", (*) => this.BoxChanged())
        }
        comments.OnEvent("Change", (*) => SetTimer(this.refreshLater, -300))   ; wait for a pause

        ; ----- Bottom -----
        this.statusCtl := g.Add("Text", "xm y651 w590 r1 +0x4000")
        this.undoBtn := g.Add("Button", "x618 y645 w120 h30", "Undo changes")
        this.saveBtn := g.Add("Button", "x748 y645 w100 h30", "Save row")
        this.saveNextBtn := g.Add("Button", "x858 y645 w128 h30 Default", "Save && next >")
        this.undoBtn.OnEvent("Click", (*) => this.ShowRow(this.row))
        this.saveBtn.OnEvent("Click", (*) => this.SaveRow(true))
        this.saveNextBtn.OnEvent("Click", (*) => this.SaveAndNext())

        g.OnEvent("Size", (gui, minMax, w, h) => this.Resize(minMax, w, h))
        g.OnEvent("Close", (*) => this.Close())
    }

    ; A label with a one-line edit box under it.
    AddField(x, label) {
        this.gui.Add("Text", "x" x " y307", label)
        return this.gui.Add("Edit", "x" x " y328 w140")
    }

    ; A multi-line edit box with the list of MACs found in the comments under it.
    AddMacPanel(x, label) {
        g := this.gui, p := {}
        p.label := g.Add("Text", "x" x " y367 w376", label)
        p.edit := g.Add("Edit", "x" x " y388 w376 h72 Multi WantReturn VScroll")
        p.hint := g.Add("Text", "x" x " y467 w300", "Found in comments (check to add):")
        p.list := g.Add("ListView", "x" x " y488 w376 h145 Checked Grid -Multi NoSortHdr"
            , ["MAC address", "Text around it"])
        p.list.ModifyCol(1, 150)
        p.list.OnEvent("ItemCheck", (ctl, item, *) => this.MacChecked(p, item))
        return p
    }

    ; A search box, the list of codes and an edit box with the checked ones.
    AddCodePanel(x) {
        g := this.gui, p := {shown: []}
        p.label := g.Add("Text", "x" x " y367 w300", "Codes (check to add to the box below):")
        p.search := g.Add("Edit", "x" x " y388 w376")
        SendMessage(0x1501, 1, StrPtr("Search code or description"), p.search)   ; EM_SETCUEBANNER
        p.list := g.Add("ListView", "x" x " y420 w376 h133 Checked Grid -Multi NoSortHdr"
            , ["Code", "Description"])
        p.list.ModifyCol(1, 110)
        p.edit := g.Add("Edit", "x" x " y561 w376 h72 Multi WantReturn VScroll")
        p.search.OnEvent("Change", (*) => this.FilterCodes())
        p.list.OnEvent("ItemCheck", (ctl, item, *) => this.CodeChecked(item))
        this.codes := p
        this.FilterCodes()
        return p
    }

    ; Extra width goes to the comments and the panels, extra height to the lists. In a low
    ; window the comments get up to 50 lower, and what is under them moves up.
    Resize(minMax, w, h) {
        if (minMax = -1)
            return
        third := (w - 28 - 44) // 3
        up := Max(0, Min(50, 760 - h))
        this.commentsCtl.Move(, , w - 28, 180 - up)
        for c in this.lower
            c.ctl.Move(, c.y - up)
        this.fileText.Move(, , w - 410)
        this.sheetText.Move(w - 256), this.sheetCtl.Move(w - 208)
        this.prevBtn.Move(w - 224), this.nextBtn.Move(w - 114)
        for i, p in [this.add, this.rem] {
            x := 14 + (i - 1) * (third + 22)
            p.label.Move(x)
            p.edit.Move(x, , third)
            p.hint.Move(x)
            p.list.Move(x, , third, h + up - 626)
            p.list.ModifyCol(2, third - 175)
        }
        this.extraLabel.Move(, h - 131)
        this.extraCtl.Move(, h - 110, 2 * third + 22)
        p := this.codes, x := 14 + 2 * (third + 22)
        p.label.Move(x)
        p.search.Move(x, , third)
        p.list.Move(x, , third, h + up - 554)
        p.list.ModifyCol(2, third - 135)
        p.edit.Move(x, h - 126, third)
        this.statusCtl.Move(, h - 36, w - 410)
        this.undoBtn.Move(w - 382, h - 42)
        this.saveBtn.Move(w - 252, h - 42)
        this.saveNextBtn.Move(w - 142, h - 42)
        for ctl in this.gui
            ctl.Redraw()
    }

    ; ----- Files, sheets and ranges -----

    ; Returns true when the file is open and shown.
    Open(path) {
        ToolTip("Opening " path " ...")
        book := ""
        try {
            book := OpenWorkbook(path)
            names := []
            for ws in book.wb.Worksheets
                names.Push(ws.Name)
            active := book.wb.ActiveSheet.Name
        } catch as err {
            ToolTip()
            if book
                CloseWorkbook(book)
            this.Warn("Could not open the file:`n" path "`n`n" err.Message)
            return false
        }
        ToolTip()
        this.CloseBook()
        this.book := book, this.path := path
        this.fileText.Value := path
        this.sheetCtl.Delete()
        this.sheetCtl.Add(names)
        try this.sheetCtl.Text := active
        catch
            this.sheetCtl.Value := 1     ; a chart sheet was active
        this.LoadSheet()
        this.ShowWindow()
        return true
    }

    ShowWindow() {
        if DllCall("IsWindowVisible", "ptr", this.gui.Hwnd)
            this.gui.Show()
        else {                           ; not higher than the screen has room for
            MonitorGetWorkArea(, , &top, , &bottom)
            room := (bottom - top) * 96 // A_ScreenDPI - 40
            this.gui.Show("w1200 h" Max(640, Min(760, room)))
        }
    }

    OpenOther() {
        if !this.MayLeaveRow() || (this.unsavedRows && !this.SaveFile())
            return
        path := PickFile()
        if (path = "")
            return
        if (path = this.path)
            this.Status("That file is already open.")
        else
            this.Open(path)
    }

    ChangeSheet() {
        if (this.sheetCtl.Text = this.sheetName)
            return
        if this.MayLeaveRow()
            this.LoadSheet()
        else
            this.sheetCtl.Text := this.sheetName
    }

    LoadSheet() {
        this.sheetName := this.sheetCtl.Text
        this.sheet := this.book.wb.Worksheets.Item(this.sheetName)
        try {
            this.lastData := Max(LastDataRow(this.sheet), HeaderRow + 1)
            for f in this.fields
                f.style := ColumnStyle(this.sheet, f.col)
        } catch as err {
            this.lastData := HeaderRow + 1
            this.Warn("Could not read the sheet:`n" err.Message)
        }
        this.first := HeaderRow + 1, this.last := this.lastData
        this.beginCtl.Value := this.first, this.endCtl.Value := this.last
        this.ShowRow(this.first)
    }

    SetRange() {
        b := this.beginCtl.Value, e := this.endCtl.Value
        b := (b = "") ? HeaderRow + 1 : Max(Integer(b), HeaderRow + 1)
        e := (e = "") ? this.lastData : Min(Integer(e), this.lastData)
        if (b > e) {
            this.Warn("The begin row must not be after the end row.`nThis sheet has data in rows "
                (HeaderRow + 1) " to " this.lastData ".")
            return
        }
        inside := (this.row >= b && this.row <= e)
        if (!inside && !this.MayLeaveRow())
            return
        this.first := b, this.last := e
        this.beginCtl.Value := b, this.endCtl.Value := e
        if inside
            this.ShowPosition()
        else
            this.ShowRow(b)
    }

    ; ----- Rows -----

    ShowRow(row) {
        try {
            texts := []
            for f in this.fields
                texts.Push(ReadCell(this.book, this.sheet.Cells(row, f.col)))
        } catch as err {
            this.Warn("Could not read row " row ":`n" err.Message)
            return false
        }
        SetTimer(this.refreshLater, 0)
        this.row := row
        for i, f in this.fields {
            f.ctl.Value := (f.kind = "check") ? IsYes(texts[i]) : texts[i]
            f.loaded := f.ctl.Value      ; as the box gives it back, to compare with later
        }
        this.ShowPosition()
        this.RefreshMacs()
        this.BoxChanged()
        return true
    }

    ShowPosition() {
        this.rowText.Value := "Row " this.row
        this.posText.Value := (this.row - this.first + 1) " of " (this.last - this.first + 1) " in range"
        this.prevBtn.Enabled := this.row > this.first
        this.nextBtn.Enabled := this.row < this.last
    }

    Go(step) {
        row := this.row + step
        if (row < this.first || row > this.last || !this.MayLeaveRow())
            return
        this.ShowRow(row)
    }

    Changed() {
        out := []
        for i, f in this.fields
            if !(f.ctl.Value == f.loaded)
                out.Push(i)
        return out
    }

    ; Asks what to do with unsaved changes. False = stay on this row.
    MayLeaveRow() {
        if !this.Changed().Length
            return true
        answer := this.Ask("Row " this.row " has unsaved changes. Save them?", "YesNoCancel Icon?")
        return answer = "No" || (answer = "Yes" && this.SaveRow(true))
    }

    ; Writes the changed boxes, and only those, to their cells.
    SaveRow(toDisk) {
        changed := this.Changed()
        if !changed.Length {
            if (this.unsavedRows && toDisk)
                return this.SaveFile()
            this.Status("Nothing to save in row " this.row ".")
            return true
        }
        try {
            formulas := ""
            for i in changed
                if this.sheet.Cells(this.row, this.fields[i].col).HasFormula
                    formulas .= "`n" this.fields[i].name
            if (formulas != "" && this.Ask("These cells hold a formula, which your text will replace:`n"
                formulas, "OKCancel Icon!") != "OK")
                return false
            for i in changed {
                f := this.fields[i], cell := this.sheet.Cells(this.row, f.col)
                if (i > 7 && HeaderRow && this.sheet.Cells(HeaderRow, f.col).Text = "")
                    this.sheet.Cells(HeaderRow, f.col).Value2 := f.name
                text := (f.kind != "check") ? f.ctl.Value : f.ctl.Value ? CheckedText : ""
                WriteCell(cell, f.kind, text, f.style)
                f.loaded := f.ctl.Value
                if (A_Index = 1)
                    this.unsavedRows++
                if (f.HasOwnProp("wrap") && InStr(f.ctl.Value, "`n"))
                    try cell.WrapText := true
            }
        } catch as err {
            this.BoxChanged()
            this.Warn("Could not write row " this.row ":`n" err.Message)
            return false
        }
        if ((toDisk || this.unsavedRows >= RowsPerFileSave) && !this.SaveFile())
            return false
        saved := this.row
        this.ShowRow(saved)              ; show it the way Excel stored it
        this.Status("Row " saved " saved." this.NotOnDisk())
        return true
    }

    SaveAndNext() {
        ; Enter in a range box sets the range instead.
        focus := this.FocusedBox()
        if (focus = this.beginCtl || focus = this.endCtl)
            return this.SetRange()
        if (focus = this.codes.search)   ; Enter after a search must not save the row
            return
        saved := this.row
        hadChanges := this.Changed().Length
        if !this.SaveRow(false)
            return
        if (saved >= this.last) {
            if this.unsavedRows && !this.SaveFile()
                return
            this.Status((hadChanges ? "Row " saved " saved. " : "") "This is the last row in the range.")
        } else if (this.ShowRow(saved + 1) && hadChanges)
            this.Status("Row " saved " saved." this.NotOnDisk())
    }

    FocusedBox() => this.gui.FocusedCtrl

    NotOnDisk() => this.unsavedRows ? " Rows not written to disk yet: " this.unsavedRows "." : ""

    SaveFile() {
        this.Status("Saving the file...")
        try this.book.wb.Save()
        catch as err {
            this.Status("The file is NOT saved.")
            this.Warn("Could not save the file:`n" err.Message
                "`n`nYour changes are kept while this window stays open. Click Save row to try again.")
            return false
        }
        this.unsavedRows := 0
        this.Status("File saved.")
        return true
    }

    ; ----- Boxes and MAC lists -----

    ; Colors the empty boxes, checks the MACs that are in the boxes, sets the status.
    BoxChanged() {
        for f in this.fields {
            empty := (f.kind != "check" && Trim(f.ctl.Value, " `t`r`n") = "")
            if (empty != f.yellow) {
                f.yellow := empty
                this.MarkEmpty(f, empty)
            }
        }
        this.SyncChecks()
        this.SyncCodes()
        this.Status(this.Changed().Length ? "This row has unsaved changes." : "")
    }

    MarkEmpty(f, empty) {
        f.ctl.Opt("Background" (empty ? MissingColor : "Default"))
        f.ctl.Redraw()
    }

    ; Lists the MACs in the comments under both boxes.
    RefreshMacs() {
        was := Critical("On")            ; no checkbox events halfway through
        this.found := FindMacs(this.commentsCtl.Value)
        for p in [this.add, this.rem] {
            p.list.Opt("-Redraw")
            p.list.Delete()
            for m in this.found
                p.list.Add(HasMac(p.edit.Value, m.key) ? "Check" : "", m.mac, m.context)
            p.list.Opt("+Redraw")
        }
        Critical(was)
    }

    SyncChecks() {
        was := Critical("On")
        for p in [this.add, this.rem]
            for i, m in this.found
                if (i <= p.list.GetCount()) {
                    want := HasMac(p.edit.Value, m.key)
                    if (want != this.IsChecked(p, i))
                        p.list.Modify(i, want ? "Check" : "-Check")
                }
        Critical(was)
    }

    IsChecked(p, item) => p.list.GetNext(item - 1, "C") = item

    ; A box was checked or unchecked: puts the MAC in the edit box or takes it out.
    MacChecked(p, item) {
        if (item < 1 || item > this.found.Length || item > p.list.GetCount())
            return
        key := this.found[item].key
        checked := this.IsChecked(p, item)
        if (checked = HasMac(p.edit.Value, key))
            return
        if checked {
            p.edit.Value := AddMac(p.edit.Value, key)
            if HasMac(p.other.edit.Value, key)       ; a MAC is added or removed, not both
                p.other.edit.Value := RemoveMac(p.other.edit.Value, key)
        } else
            p.edit.Value := RemoveMac(p.edit.Value, key)
        this.BoxChanged()
    }

    ; ----- Codes list -----

    ; Lists the codes that match the search box.
    FilterCodes() {
        was := Critical("On")
        p := this.codes, p.shown := []
        inBox := CodesIn(p.edit.Value)
        p.list.Opt("-Redraw")
        p.list.Delete()
        for description, code in CodeMap
            if CodeMatches(p.search.Value, code, description) {
                p.shown.Push(String(code))
                p.list.Add(inBox.Has(String(code)) ? "Check" : "", code, description)
            }
        p.list.Opt("+Redraw")
        Critical(was)
    }

    ; Checks the codes that are in the box.
    SyncCodes() {
        was := Critical("On")
        p := this.codes, inBox := CodesIn(p.edit.Value)
        for i, code in p.shown
            if (inBox.Has(code) != this.IsChecked(p, i))
                p.list.Modify(i, inBox.Has(code) ? "Check" : "-Check")
        Critical(was)
    }

    ; A code was checked or unchecked: puts it in the edit box or takes it out.
    CodeChecked(item) {
        p := this.codes
        if (item < 1 || item > p.shown.Length || item > p.list.GetCount())
            return
        code := p.shown[item], checked := this.IsChecked(p, item)
        if (checked = CodesIn(p.edit.Value).Has(code))
            return
        p.edit.Value := checked ? AppendLine(p.edit.Value, code) : RemoveCode(p.edit.Value, code)
        this.BoxChanged()
    }

    ; ----- Closing and messages -----

    ; Returning true keeps the window open.
    Close() {
        if !this.MayClose()
            return true
        ExitApp()
    }

    MayClose() {
        if !this.MayLeaveRow()
            return false
        if (this.unsavedRows && !this.SaveFile()) {
            if (this.Ask("Close anyway and lose the changes that are not in the file?"
                , "YesNo Icon! Default2") != "Yes")
                return false
            this.unsavedRows := 0
        }
        return true
    }

    CloseBook() {
        if !this.book
            return
        if this.unsavedRows
            try this.book.wb.Save()
        this.sheet := ""
        CloseWorkbook(this.book)
        this.book := "", this.unsavedRows := 0
    }

    Status(text) {
        this.statusCtl.Value := text
    }

    ; Returns the name of the button, as MsgBox does.
    Ask(text, options) {
        this.gui.Opt("+OwnDialogs")
        return MsgBox(text, "Excel Row Editor", options)
    }

    Warn(text) {
        this.gui.Opt("+OwnDialogs")
        MsgBox(text, "Excel Row Editor", "Icon!")
    }
}
