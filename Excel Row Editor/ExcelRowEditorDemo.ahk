#Requires AutoHotkey v2.0
#SingleInstance Force

; =============================================================================
;  Excel Row Editor - demo
;  The modern window with made-up rows, to try it without Excel. Changes are kept
;  until you close the window; nothing is saved to a file.
;  Needs the same files as ExcelRowEditorModern.ahk, see README.md.
; =============================================================================

#Include ExcelRowEditorModern.ahk

if (A_LineFile = A_ScriptFullPath)
    DemoRowEditor().Open()

class DemoRowEditor extends ModernRowEditor {
    Open(*) {
        sheets := DemoRowEditor.Sheets()
        this.book := {app: "", wb: {Worksheets: {Item: (_, name) => sheets[name]}, Save: (*) => 0}}
        this.gui.SetTitle("Excel Row Editor - DEMO")
        this.fileText.Value := "Demo rows - nothing is saved to a file"
        names := []
        for name in sheets
            names.Push(name)
        this.sheetCtl.Delete()
        this.sheetCtl.Add(names)
        this.sheetCtl.Value := 1
        this.LoadSheet()
        this.ShowWindow()
        return true
    }

    OpenOther() => this.Warn("This is the demo. Use ExcelRowEditorModern.ahk to open an Excel file.")

    ; The first row holds the column names, as in the Excel file.
    static Sheets() {
        heads := ["Account Number", "Tech ID", "Start Time", "Stop Time", "MACs to Add", "MACs to Remove", "Full Comments", "Status", "Codes", "Refer to bury", "Refer to Maint", "Additional comments", "Not Done"]
        return Map("Week 1", DemoSheet([heads
        , ["8455100010011", "T4471", "9:30 AM", "10:45 AM", "", ""
            , "Acct 8455100010011 tech T4471. On site 9:30a, off site 10:45a. Installed 02:5E:10:01:00:01 in living room, removed 02:5E:10:01:00:02."
            , "Closed", "", "", "", "", ""]
        , ["8455100010022", "T4471", "", "", "", ""
            , "T4471 arrived 1:15 pm and left at 2:50 pm. Swapped modem, old 025E10020001 new 025E10020002. Acct 8455-1000-10022."
            , "Closed", "", "", "", "", ""]
        , ["", "", "", "", "", ""
            , "Acct 8455 1000 10033, tech T5120. Start 1526 stop 1710. Added box 02-5E-10-03-00-01 in bedroom. Used CODE2."
            , "Closed", "", "", "", "", ""]
        , ["8455100010044", "T5120", "8:00 AM", "9:05 AM", "", ""
            , "T5120 on site 8:00-9:05. No equipment changed, tightened connector at ground block. Signal good."
            , "Closed", "", "", "", "", ""]
        , ["8455100010055", "T3098", "1:00 PM", "", "", ""
            , "Tech T3098 start 1:00 PM. Three new units: 02:5E:10:05:00:01, 02:5E:10:05:00:02 and 025E.1005.0003. "
            . "Took back 02:5E:10:05:00:04 and 025E10050005. Done 3:35 PM."
            , "Open", "", "", "", "", ""]
        , ["8455100010066", "T3098", "4:10 PM", "4:20 PM", "", ""
            , "T3098 arrived 4:10p, nobody home. Called twice, no answer. Left door tag 4:20p. Needs new appointment."
            , "Open", "", "", "", "", ""]
        , ["8455100010077", "", "", "", "", ""
            , "Acct 8455-1000-10077, tech T4471 arrived 8:05 am. Customer reported slow speeds in the back bedroom "
            . "and no signal at all in the garage. Checked levels at the tap, ground block and every outlet`; the "
            . "splitter behind the TV was corroded, so it was replaced and the fittings were redone. Removed the "
            . "old modem 02:5E:10:07:00:01 and the old extender 02-5E-10-07-00-02 from the hallway closet. "
            . "Installed new modem 025E10070003 in the office and new extender 025E.1007.0004 in the back "
            . "bedroom.`nRan a new line along the baseboard to the garage. Customer asked for the cable to be "
            . "hidden, explained that needs a separate appointment. Speed test after the swap was fine on wired "
            . "and wireless, and all TVs were checked with the customer. The drop from the pole is lying on the "
            . "grass behind the shed and has to be buried before the lawn is mowed.`nLeft the old equipment tag on "
            . "the door and cleaned up. CODE1 and CODE3 used. Off site 11:40 am. Customer signed."
            , "Open", "", "", "", "", ""]
        , ["8455100010088", "T4471", "10:00 AM", "11:30 AM", "02:5E:10:08:00:01", "02:5E:10:08:00:02"
            , "This row is already filled in. T4471 10:00 am to 11:30 am, acct 8455100010088. New modem "
            . "02:5E:10:08:00:01, old modem 02:5E:10:08:00:02. Drop is on the ground, needs bury. CODE1."
            , "Closed", "CODE1", "Yes", "", "Drop is on the ground", ""]
        , ["8455100010099", "T6002", "", "", "", ""
            , "T6002. Start 9:15 stop 10:05 (no am or pm written). Same modem mentioned twice: 02:5E:10:09:00:01 installed, tested 025E10090001 online."
            , "Closed", "", "", "", "", ""]
        , ["8455100010110", "", "", "", "", ""
            , "No MAC addresses here. Outage in the area, noise on the line at the pole, refer to maintenance. T6002 left 7:45 pm, arrived 7:20 pm."
            , "Open", "", "", "", "", ""]
        , ["", "T6002", "12:05 PM", "12:55 PM", "", ""
            , "Acct 0012-3456-7 (short account with zeros in front). 12:05 pm - 12:55 pm. Special characters: "
            . "<old> & `"new`" box, 50% signal. Installed 02:5E:10:11:00:01."
            , "Closed", "", "", "", "", ""]
        , ["8455100010132", "T5120", "9:30 AM", "10:30 AM", "", ""
            , ""
            , "Open", "", "", "", "", ""]])
        , "Week 2", DemoSheet([heads
        , ["8455100020014", "T3098", "", "", "", ""
            , "Second sheet. T3098 on site 2:00 pm, off 3:15 pm. Installed 02:5E:10:21:00:01."
            , "Closed", "", "", "", "", ""]
        , ["8455100020025", "", "", "", "", ""
            , "T4471 0930-1045. Removed 02:5E:10:22:00:01, CODE3."
            , "Closed", "", "", "", "", ""]]))
    }
}

; What the editor uses of an Excel sheet and its cells.
class DemoSheet {
    __New(rows) => (this.rows := rows, this.Cells := DemoCells(rows))
    Columns(col) => col
    Range(*) => this.Cells
}

class DemoCells {
    __New(rows) {
        this.lines := []
        for row in rows {
            this.lines.Push(line := [])
            for value in row
                line.Push(DemoCells.Cell(value))
        }
    }

    ; sheet.Cells(row, col); cells after the last row are empty
    Call(sheet, row, col) => row > this.lines.Length ? DemoCells.Cell("") : this.lines[row][col]
    Find(*) => {Row: this.lines.Length}

    static Cell(value) => {Value2: value, Text: value, NumberFormat: "@", HasFormula: false, WrapText: false}
}
