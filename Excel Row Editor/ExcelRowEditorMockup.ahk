#Requires AutoHotkey v2.0
#SingleInstance Force

; =============================================================================
;  Excel Row Editor - GUI MOCKUP
;  Shows the look of the window only, filled with made-up sample data.
;  It does not open, read or save any Excel file. The boxes can be typed in and
;  the window can be resized, but the buttons and checkboxes do nothing yet.
; =============================================================================

MissingColor := "FFF4C2"   ; background of a box whose Excel cell is blank

ShowMockup()

ShowMockup() {
    comments := "Tech 1562 on site 9:30a, customer reports no internet in the back office. "
        . "Swapped failed modem, old modem mac 02:1A:4B:7C:90:1E removed from account. "
        . "Installed new modem 02:5E:10:AF:33:C8 and new router 025E.10B2.7741, both online.`r`n`r`n"
        . "Customer also returned an unused extender 021A4B8820F5. Signal levels in spec, "
        . "speed test passed on wired and wireless. Customer signed off, job closed 11:15a."

    ; Every MAC found in the comments is listed under both boxes.
    found := [
        ["02:1A:4B:7C:90:1E", "...failed modem, old modem mac [MAC] removed from account..."],
        ["02:5E:10:AF:33:C8", "...Installed new modem [MAC] and new router..."],
        ["02:5E:10:B2:77:41", "...and new router [MAC], both online..."],
        ["02:1A:4B:88:20:F5", "...returned an unused extender [MAC]. Signal levels..."]
    ]

    g := Gui("+Resize +MinSize900x640", "Excel Row Editor - MOCKUP (sample data)")
    g.MarginX := 14, g.MarginY := 12
    g.SetFont("s10", "Segoe UI")

    ; ----- File -----
    g.Add("Button", "xm ym w110 h28", "Open file...")
    g.Add("Text", "x134 yp+5 w560", "C:\Jobs\Completed jobs.xlsx")
    sheetText := g.Add("Text", "x744 yp w45", "Sheet:")
    sheetCtl := g.Add("DropDownList", "x792 yp-4 w194 Choose1", ["Sheet1", "Sheet2"])

    ; ----- Row number, and the rows to work on -----
    g.SetFont("s18 bold")
    g.Add("Text", "xm y50 w140 h34 +0x200", "Row 17")
    g.SetFont("s10 norm")
    g.Add("Text", "x154 y50 w170 h34 +0x200", "16 of 499 in range")
    g.Add("Text", "x344 y50 h34 +0x200", "Begin row:")
    g.Add("Edit", "x416 y54 w70 Number", "2")
    g.Add("Text", "x502 y50 h34 +0x200", "End row:")
    g.Add("Edit", "x562 y54 w70 Number", "500")
    g.Add("Button", "x642 y53 w90 h28", "Set range")
    prevBtn := g.Add("Button", "x776 y53 w100 h28", "< Previous")
    nextBtn := g.Add("Button", "x886 y53 w100 h28", "Next >")

    ; ----- Full comments -----
    g.Add("Text", "xm y94", "Full comments:")
    g.SetFont("s11")
    commentsCtl := g.Add("Edit", "xm y115 w972 h180 Multi WantReturn VScroll", comments)
    g.SetFont("s10")

    ; ----- One-line columns -----
    AddField(g, 14, "Account number:", "8245100012345678")
    AddField(g, 261, "Tech ID:", "1562")
    AddField(g, 508, "Start time:", "9:30a")
    AddField(g, 755, "Stop time:", "")

    ; ----- MACs to add / remove -----
    add := AddMacPanel(g, 14, "MACs to add:", "02:5E:10:AF:33:C8`r`n02:5E:10:B2:77:41", found, [2, 3])
    rem := AddMacPanel(g, 508, "MACs to remove:", "", found, [])

    ; ----- Bottom -----
    status := g.Add("Text", "xm y651 w420", "Yellow = blank in Excel. This row has unsaved changes.")
    undoBtn := g.Add("Button", "x618 y645 w120 h30", "Undo changes")
    saveBtn := g.Add("Button", "x748 y645 w100 h30", "Save row")
    saveNextBtn := g.Add("Button", "x858 y645 w128 h30 Default", "Save && next >")

    g.OnEvent("Size", Resize)
    g.OnEvent("Close", (*) => ExitApp())
    g.OnEvent("Escape", (*) => ExitApp())
    g.Show("w1000 h687")
    saveNextBtn.Focus()

    ; Extra width goes to the comments and MAC panels, extra height to the MAC lists.
    Resize(gui, minMax, w, h) {
        if (minMax = -1)
            return
        half := (w - 28 - 22) // 2
        commentsCtl.Move(, , w - 28)
        sheetText.Move(w - 256), sheetCtl.Move(w - 208)
        prevBtn.Move(w - 224), nextBtn.Move(w - 114)
        for i, panel in [add, rem] {
            x := 14 + (i - 1) * (half + 22)
            panel.label.Move(x)
            panel.edit.Move(x, , half)
            panel.hint.Move(x)
            panel.list.Move(x, , half, h - 687 + 145)
            panel.list.ModifyCol(2, half - 175)
        }
        status.Move(, h - 36)
        undoBtn.Move(w - 382, h - 42)
        saveBtn.Move(w - 252, h - 42)
        saveNextBtn.Move(w - 142, h - 42)
        for ctl in gui
            ctl.Redraw()
    }
}

; A label with a one-line edit box under it.
AddField(g, x, label, value) {
    g.Add("Text", "x" x " y307", label)
    g.Add("Edit", "x" x " y328 w231" Highlight(value), value)
}

; A multi-line edit box with the list of MACs found in the comments under it.
AddMacPanel(g, x, label, value, found, checked) {
    panel := {}
    panel.label := g.Add("Text", "x" x " y367 w300", label)
    panel.edit := g.Add("Edit", "x" x " y388 w475 h72 Multi WantReturn VScroll" Highlight(value), value)
    panel.hint := g.Add("Text", "x" x " y467 w400", "Found in comments (check to put in the box above):")
    panel.list := g.Add("ListView", "x" x " y488 w475 h145 Checked Grid -Multi NoSortHdr"
        , ["MAC address", "Text around it"])
    for mac in found
        panel.list.Add(, mac*)
    for row in checked
        panel.list.Modify(row, "Check")
    panel.list.ModifyCol(1, 150)
    return panel
}

Highlight(value) => value = "" ? " Background" MissingColor : ""
