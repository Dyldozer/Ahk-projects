#Requires AutoHotkey v2.0
#SingleInstance Force

; =============================================================================
;  CSV Blank-Field Validator
;  Checks every row of a CSV, reports which columns are blank, and for each
;  blank checks other rows with the same area (column 3) to see whether a
;  duplicate exists and whether that duplicate is also blank.
; =============================================================================

; ---------------------------- SETTINGS ---------------------------------------

; Paste your column header names here, in order. These names are used in the
; output ("Bluffington is missing Region"). Leave a name as "" (or leave the
; list short) to fall back to the CSV's own header row, then "Column N".
ColumnNames := [
    "Column 1",
    "Column 2",
    "Area",
    "Region",
    "Column 5"
]

; Values (besides empty / spaces only) that count as blank. Not case-sensitive.
; Add your own, e.g. "-", "TBD", "#N/A".
BlankValues := [
    "N/A",
    "NA",
    "NULL"
]

; Columns that are allowed to be blank and should never be reported.
; Use column numbers or column names, e.g. [7, 12] or [7, "Notes"]
IgnoreColumns := []

AreaColumn     := 3      ; Column that identifies the row (area designation)
HasHeaderRow   := true   ; true = skip the first line of the CSV
Delimiter      := ","    ; Use "`t" for tab-separated files
AreaCaseSense  := false  ; false = "Bluffington" and "BLUFFINGTON" are duplicates
MaxRow         := 0      ; Last spreadsheet row to check (header = row 1). 0 = check every row.
                         ; Duplicates are still looked up across the whole file.

; -----------------------------------------------------------------------------

FileEncoding "UTF-8"
Main()

Main() {
    path := FileSelect(1, , "Select the CSV file to validate", "CSV Files (*.csv; *.txt)")
    if (path = "")
        ExitApp()

    blankLookup := Map()
    blankLookup.CaseSense := "Off"
    for v in BlankValues
        blankLookup[Trim(v)] := true

    ; ---- Read and parse -------------------------------------------------------
    rows := ReadCsvRecords(path, Delimiter)
    header := []
    if (HasHeaderRow && rows.Length)
        header := rows.RemoveAt(1).fields

    ; ---- Work out column count and names --------------------------------------
    numCols := Max(ColumnNames.Length, header.Length)
    for rec in rows
        numCols := Max(numCols, rec.fields.Length)

    names := []
    Loop numCols {
        n := ""
        if (A_Index <= ColumnNames.Length)
            n := Trim(ColumnNames[A_Index])
        if (n = "" && A_Index <= header.Length)
            n := Trim(header[A_Index])
        if (n = "")
            n := "Column " A_Index
        names.Push(n)
    }

    ; ---- Columns to ignore (numbers, "7", or column names) --------------------
    ignore := Map()
    unmatchedIgnore := []
    for entry in IgnoreColumns {
        e := Trim(String(entry))
        col := 0
        if IsInteger(e) {
            col := Integer(e)
        } else {
            for i, n in names
                if (n = e) {          ; not case-sensitive
                    col := i
                    break
                }
        }
        if (col >= 1 && col <= numCols)
            ignore[col] := true
        else
            unmatchedIgnore.Push(e)
    }

    ; ---- Index rows by area ---------------------------------------------------
    areaIndex := Map()
    areaIndex.CaseSense := AreaCaseSense ? "On" : "Off"
    for idx, rec in rows {
        area := Trim(GetField(rec.fields, AreaColumn))
        if IsBlank(area, blankLookup)
            continue
        if !areaIndex.Has(area)
            areaIndex[area] := []
        areaIndex[area].Push(idx)
    }

    ; ---- Validate -------------------------------------------------------------
    groupBlankCache := Map()      ; "area`tcol" -> number of rows in group blank in col
    groupBlankCache.CaseSense := AreaCaseSense ? "On" : "Off"
    results := []                 ; one text block per row that has blanks (GUI)
    reportRows := []              ; same data, structured (HTML export)
    blankFieldCount := 0
    noDupCount := 0, dupAlsoBlankCount := 0, dupHasValueCount := 0, noAreaCount := 0

    checkedCount := 0
    for idx, rec in rows {
        if (MaxRow > 0 && rec.row > MaxRow)
            break
        checkedCount++
        if (Mod(idx, 2000) = 0)
            ToolTip("Validating row " idx " of " rows.Length "...")

        area := Trim(GetField(rec.fields, AreaColumn))
        areaBlank := IsBlank(area, blankLookup)
        items := []
        sItems := []

        Loop numCols {
            c := A_Index
            if ignore.Has(c)
                continue
            if !IsBlank(GetField(rec.fields, c), blankLookup)
                continue

            if (c = AreaColumn) {
                items.Push(names[c] " - cannot check duplicates")
                sItems.Push([names[c], "cannot check duplicates", "noarea"])
                noAreaCount++
                continue
            }
            if areaBlank {
                msg := "no " names[AreaColumn] " to check duplicates"
                items.Push(names[c] " - " msg)
                sItems.Push([names[c], msg, "noarea"])
                noAreaCount++
                continue
            }

            group := areaIndex[area]
            dupCount := group.Length - 1

            cacheKey := area "`t" c
            if !groupBlankCache.Has(cacheKey) {
                cnt := 0
                for rIdx in group
                    if IsBlank(GetField(rows[rIdx].fields, c), blankLookup)
                        cnt++
                groupBlankCache[cacheKey] := cnt
            }
            alsoBlank := groupBlankCache[cacheKey] - 1   ; exclude this row

            if (dupCount = 0) {
                dupMsg := "no duplicate", status := "nodup"
                noDupCount++
            } else if (alsoBlank = 0) {
                dupMsg := Plural(dupCount, "duplicate") ", " (dupCount = 1 ? "it has a value" : "none also blank")
                status := "dupvalue"
                dupHasValueCount++
            } else if (alsoBlank = dupCount) {
                dupMsg := Plural(dupCount, "duplicate") ", " (dupCount = 1 ? "also blank" : "all also blank")
                status := "dupblank"
                dupAlsoBlankCount++
            } else {
                dupMsg := Plural(dupCount, "duplicate") ", " alsoBlank " also blank"
                status := "dupvalue"
                dupHasValueCount++
            }
            items.Push(names[c] " - " dupMsg)
            sItems.Push([names[c], dupMsg, status])
        }

        if items.Length {
            blankFieldCount += items.Length
            title := areaBlank ? "NO " StrUpper(names[AreaColumn]) : area
            block := "[" title " (ROW " rec.row ")]`r`nMissing:"
            for item in items
                block .= "`r`n  " item
            results.Push(block)
            reportRows.Push({title: title, row: rec.row, items: sItems})
        }
    }
    ToolTip()

    dupAreas := 0
    for area, group in areaIndex
        if (group.Length > 1)
            dupAreas++

    summary := "File: " path "`n"
        . "Rows checked: " checkedCount (MaxRow > 0 ? " (up to row " MaxRow ")" : "") "    Rows with blanks: " results.Length
        . "    Blank fields: " blankFieldCount "    Areas with duplicates: " dupAreas "`n"
        . "Blanks with no duplicate: " noDupCount
        . "    Duplicate has a value: " dupHasValueCount
        . "    Duplicate(s) all blank: " dupAlsoBlankCount
    ignoredNames := ""
    if ignore.Count {
        for col in ignore
            ignoredNames .= (ignoredNames = "" ? "" : ", ") names[col] " (" col ")"
        summary .= "`nIgnored columns: " ignoredNames
    }
    if unmatchedIgnore.Length {
        bad := ""
        for e in unmatchedIgnore
            bad .= (bad = "" ? "" : ", ") e
        summary .= "`nWARNING - IgnoreColumns entries that match no column: " bad
    }

    SplitPath(path, &fileName)
    report := {
        file: fileName,
        areaLabel: names[AreaColumn],
        rows: reportRows,
        stats: [
            ["checked", checkedCount], ["withBlanks", results.Length], ["blankFields", blankFieldCount],
            ["dupAreas", dupAreas], ["nodup", noDupCount], ["dupvalue", dupHasValueCount],
            ["dupblank", dupAlsoBlankCount], ["noarea", noAreaCount], ["maxRow", MaxRow]
        ],
        ignored: ignoredNames
    }

    ShowResults(path, summary, results, report)
}

; Reads the CSV into an array of {row, fields}. Handles quoted fields,
; including delimiters, escaped quotes ("") and line breaks inside quotes.
ReadCsvRecords(path, delim) {
    records := []
    pending := ""
    pendingQuotes := 0
    rowNum := 0          ; spreadsheet row number (header = row 1), matches Excel

    Loop Read path {
        line := A_LoopReadLine
        StrReplace(line, '"', '"', , &q)

        if (pending != "" || pendingQuotes) {
            pending .= "`n" line
            pendingQuotes += q
        } else {
            pending := line
            pendingQuotes := q
        }

        if Mod(pendingQuotes, 2)     ; unbalanced quotes: record continues on next line
            continue

        rowNum++
        if (Trim(pending, " `t" delim) != "")
            records.Push({row: rowNum, fields: ParseCsvLine(pending, delim)})
        pending := "", pendingQuotes := 0

        if (Mod(A_Index, 5000) = 0)
            ToolTip("Reading line " A_Index "...")
    }
    if (pending != "")   ; file ended inside an unclosed quote
        records.Push({row: rowNum + 1, fields: ParseCsvLine(pending, delim)})
    ToolTip()
    return records
}

ParseCsvLine(line, delim) {
    if !InStr(line, '"')
        return StrSplit(line, delim)

    fields := []
    field := ""
    inQuotes := false
    len := StrLen(line)
    i := 1
    while (i <= len) {
        ch := SubStr(line, i, 1)
        if inQuotes {
            if (ch == '"') {
                if (SubStr(line, i + 1, 1) == '"') {
                    field .= '"'
                    i++
                } else {
                    inQuotes := false
                }
            } else {
                field .= ch
            }
        } else if (ch == '"') {
            inQuotes := true
        } else if (ch == delim) {
            fields.Push(field)
            field := ""
        } else {
            field .= ch
        }
        i++
    }
    fields.Push(field)
    return fields
}

GetField(fields, col) => col <= fields.Length ? fields[col] : ""

IsBlank(value, blankLookup) {
    v := Trim(value, " `t`r`n")
    return v = "" || blankLookup.Has(v)
}

Plural(n, word) => n " " word (n = 1 ? "" : "s")

; ---------------------------- RESULTS WINDOW ---------------------------------

ShowResults(path, summary, results, report) {
    allText := results.Length ? JoinBlocks(results) : "No blank fields found."

    g := Gui("+Resize +MinSize700x400", "CSV Validation Results")
    g.MarginX := 10, g.MarginY := 10
    g.SetFont("s10", "Segoe UI")
    summaryCtl := g.Add("Text", "w1000 r5", summary)

    g.Add("Text", "xm y+10 Section", "Filter:")
    filterCtl := g.Add("Edit", "ys-3 x+5 w400")
    countCtl := g.Add("Text", "ys x+10 w300", results.Length " rows")

    g.SetFont("s10", "Consolas")
    out := g.Add("Edit", "xm y+10 w1000 h550 ReadOnly Multi HScroll VScroll -Wrap", "")
    SendMessage(0xC5, 0, 0, out)      ; EM_LIMITTEXT: remove the default size limit
    out.Value := allText

    g.SetFont("s10", "Segoe UI")
    copyBtn := g.Add("Button", "xm w110", "Copy shown")
    saveBtn := g.Add("Button", "x+10 w110", "Save shown...")
    htmlBtn := g.Add("Button", "x+10 w130", "Export HTML...")
    closeBtn := g.Add("Button", "x+10 w110", "Close")

    filterCtl.OnEvent("Change", ApplyFilter)
    copyBtn.OnEvent("Click", (*) => (A_Clipboard := out.Value, ToolTip("Copied"), SetTimer(() => ToolTip(), -1000)))
    saveBtn.OnEvent("Click", SaveResults)
    htmlBtn.OnEvent("Click", (*) => ExportHtml(path, report))
    closeBtn.OnEvent("Click", (*) => ExitApp())
    g.OnEvent("Close", (*) => ExitApp())
    g.OnEvent("Escape", (*) => ExitApp())
    g.OnEvent("Size", OnSize)
    g.Show()

    ApplyFilter(*) {
        term := Trim(filterCtl.Value)
        if (term = "") {
            out.Value := allText
            countCtl.Value := results.Length " rows"
            return
        }
        shown := []
        for block in results            ; keep whole row blocks that contain the text
            if InStr(block, term)
                shown.Push(block)
        out.Value := shown.Length ? JoinBlocks(shown) : "(no rows match)"
        countCtl.Value := shown.Length " of " results.Length " rows"
    }

    SaveResults(*) {
        SplitPath(path, , &dir, , &nameNoExt)
        dest := FileSelect("S16", dir "\" nameNoExt "_validation.txt", "Save results", "Text (*.txt)")
        if (dest = "")
            return
        f := FileOpen(dest, "w", "UTF-8")
        body := StrReplace(StrReplace(out.Value, "`r`n", "`n"), "`n", "`r`n")
        f.Write(StrReplace(summary, "`n", "`r`n") "`r`n`r`n" body)
        f.Close()
        ToolTip("Saved to " dest)
        SetTimer(() => ToolTip(), -2000)
    }

    OnSize(gObj, minMax, w, h) {
        if (minMax = -1)
            return
        summaryCtl.Move(, , w - 20)
        out.GetPos(, &oy)
        out.Move(, , w - 20, h - oy - 50)
        for btn in [copyBtn, saveBtn, htmlBtn, closeBtn]
            btn.Move(, h - 40)
    }
}

JoinBlocks(arr) {
    text := ""
    VarSetStrCapacity(&text, arr.Length * 120)
    for block in arr
        text .= block "`r`n`r`n"
    return RTrim(text, "`r`n")
}

; ---------------------------- HTML EXPORT ------------------------------------

; Writes a single self-contained HTML report (all rows, with search) using
; ReportTemplate.html from the script folder, then opens it in the browser.
ExportHtml(csvPath, report) {
    templatePath := A_ScriptDir "\ReportTemplate.html"
    if !FileExist(templatePath) {
        MsgBox("Could not find ReportTemplate.html next to the script:`n" templatePath, "Export HTML", "Icon!")
        return
    }
    SplitPath(csvPath, , &dir, , &nameNoExt)
    dest := FileSelect("S16", dir "\" nameNoExt "_validation.html", "Save HTML report", "HTML (*.html)")
    if (dest = "")
        return
    if !RegExMatch(dest, "i)\.html?$")
        dest .= ".html"

    ToolTip("Building HTML report...")
    json := '{"file":' JsonStr(report.file)
        . ',"generated":' JsonStr(FormatTime(, "yyyy-MM-dd HH:mm"))
        . ',"areaLabel":' JsonStr(report.areaLabel)
        . ',"ignored":' JsonStr(report.ignored)
        . ',"stats":{'
    for i, pair in report.stats
        json .= (i > 1 ? "," : "") JsonStr(pair[1]) ":" pair[2]
    json .= '},"rows":['

    body := ""
    VarSetStrCapacity(&body, report.rows.Length * 150)
    for i, r in report.rows {
        body .= (i > 1 ? ",`n" : "") '{"t":' JsonStr(r.title) ',"r":' r.row ',"i":['
        for j, it in r.items
            body .= (j > 1 ? "," : "") "[" JsonStr(it[1]) "," JsonStr(it[2]) "," JsonStr(it[3]) "]"
        body .= "]}"
    }
    json .= body "]}"

    html := FileRead(templatePath, "UTF-8")
    html := StrReplace(html, "{{TITLE}}", HtmlEsc("Data Validation - " report.file))
    html := StrReplace(html, "{{REPORT_DATA}}", json)
    f := FileOpen(dest, "w", "UTF-8")
    f.Write(html)
    f.Close()
    ToolTip()
    Run(dest)
}

; JSON string literal, safe to embed inside a <script> tag.
JsonStr(s) {
    s := StrReplace(String(s), "\", "\\")
    s := StrReplace(s, '"', '\"')
    s := StrReplace(s, "`r", "\r")
    s := StrReplace(s, "`n", "\n")
    s := StrReplace(s, "`t", "\t")
    s := StrReplace(s, "<", "\u003c")
    s := StrReplace(s, ">", "\u003e")
    s := StrReplace(s, "&", "\u0026")
    return '"' s '"'
}

HtmlEsc(s) => StrReplace(StrReplace(StrReplace(StrReplace(s, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"), '"', "&quot;")
