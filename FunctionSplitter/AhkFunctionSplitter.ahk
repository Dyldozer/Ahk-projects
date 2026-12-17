;==============================================================================
; AHK v2 Function Splitter
;
; Compares the top-level functions and classes of two AutoHotkey v2 scripts.
;   - Functions that are the same (ignoring whitespace) go into a shared library:
;         <Base>.ahk
;   - Everything else goes into one difference file per source:
;         <Base>-<TagA>.ahk   and   <Base>-<TagB>.ahk
;   - An HTML report shows every difference side by side.
;
; GUI:  run the script, pick (or drag in) two files, click Compare.
;       You can also pass the two files on the command line.
; CLI:  AutoHotkey64.exe AhkFunctionSplitter.ahk --cli FileA FileB OutDir Base TagA TagB
;           [--ignore-comments] [--no-include] [--html ReportPath]
;==============================================================================
#Requires AutoHotkey v2.0
#SingleInstance Off
FileEncoding "UTF-8"

global G := {}                 ; GUI controls
global ResA := "", ResB := ""  ; parsed files
global Items := []             ; comparison results
global UserUnchecked := Map()  ; identical keys the user chose to keep out of the library
UserUnchecked.CaseSense := false

if A_Args.Length >= 1 && A_Args[1] = "--cli"
    ExitApp(RunCli(A_Args))

BuildGui()
if A_Args.Length >= 2 {
    G.EditA.Value := A_Args[1], G.EditB.Value := A_Args[2]
    AutoFill()
    DoCompare()
}

;==============================================================================
; Parsing
;==============================================================================

; Returns {Path, Blocks: [block...], TopText}
; block: {Name, Kind ("func"|"class"), Key, Start, End, LeadStart, Lead, Code, Full, LineCount}
ParseFile(path) {
    text := FileRead(path)
    text := StrReplace(StrReplace(text, "`r`n", "`n"), "`r", "`n")
    lines := StrSplit(text, "`n")
    res := {Path: path, Blocks: [], TopText: ""}
    n := lines.Length
    owned := Map()
    seen := Map(), seen.CaseSense := false
    inBC := false, inCont := false
    i := 1
    while i <= n {
        t := Trim(lines[i])
        if inBC {
            if InStr(t, "*/")
                inBC := false
            i++
            continue
        }
        if inCont {
            if SubStr(t, 1, 1) = ")"
                inCont := false
            i++
            continue
        }
        if SubStr(t, 1, 2) = "/*" {
            if !InStr(SubStr(t, 3), "*/")
                inBC := true
            i++
            continue
        }
        if IsContStart(t) {
            inCont := true
            i++
            continue
        }
        h := MatchHeader(lines, i)
        if h {
            endLine := h.Arrow ? i : FindBlockEnd(lines, h.BraceLine, h.BracePos)
            if endLine {
                ; attach comment lines directly above the definition (doc comments)
                lead := i, j := i - 1
                while j >= 1 && !owned.Has(j) {
                    tj := Trim(lines[j])
                    if SubStr(tj, 1, 1) = ";" {
                        lead := j, j--
                    } else if SubStr(tj, -2) = "*/" {
                        k := j
                        while k >= 1 && !owned.Has(k) && SubStr(Trim(lines[k]), 1, 2) != "/*"
                            k--
                        if k < 1 || owned.Has(k)
                            break
                        lead := k, j := k - 1
                    } else
                        break
                }
                key := (h.Kind = "class" ? "class " : "") h.Name
                if seen.Has(key) {
                    seen[key] += 1
                    key .= " #" seen[key]
                } else
                    seen[key] := 1
                leadText := lead < i ? JoinLines(lines, lead, i - 1) : ""
                code := JoinLines(lines, i, endLine)
                full := leadText = "" ? code : leadText "`n" code
                res.Blocks.Push({Name: h.Name, Kind: h.Kind, Key: key, Start: i, End: endLine
                    , LeadStart: lead, Lead: leadText, Code: code, Full: full
                    , LineCount: endLine - lead + 1})
                loop endLine - lead + 1
                    owned[lead + A_Index - 1] := true
                i := endLine + 1
                continue
            }
        }
        i++
    }
    ; everything that is not inside a function/class is "top-level code"
    top := "", prevBlank := true
    loop n {
        if owned.Has(A_Index)
            continue
        l := RTrim(lines[A_Index])
        if Trim(l) = "" {
            if prevBlank
                continue
            prevBlank := true
        } else
            prevBlank := false
        top .= l "`n"
    }
    res.TopText := Trim(top, "`n")
    return res
}

; Detects a function / class definition starting on line i.
; Returns {Name, Kind, Arrow, BraceLine, BracePos} or "".
MatchHeader(lines, i) {
    static kw := "|if|else|while|for|loop|switch|case|catch|try|finally|return|until|throw|not|and|or|is|in|global|local|static|class|"
    code := CodePart(lines[i])
    if RegExMatch(code, "i)^\s*class\s+([\w.]+)(?:\s+extends\s+[\w.]+)?\s*(\{.*)?$", &m) {
        h := {Name: m[1], Kind: "class", Arrow: false}
    } else if RegExMatch(code, "^\s*(\w+)\(.*?\)\s*(\{.*|=>.*)?$", &m) && !InStr(kw, "|" m[1] "|") {
        h := {Name: m[1], Kind: "func", Arrow: SubStr(m[2], 1, 2) = "=>"}
        if h.Arrow
            return h
    } else
        return ""
    if m[2] != "" {
        h.BraceLine := i, h.BracePos := m.Pos(2)
        return h
    }
    ; opening brace on the next code line
    j := i + 1
    while j <= lines.Length {
        t := Trim(CodePart(lines[j]))
        if t = "" {
            j++
            continue
        }
        if SubStr(t, 1, 1) = "{" {
            h.BraceLine := j, h.BracePos := InStr(lines[j], "{")
            return h
        }
        return ""
    }
    return ""
}

; Finds the line holding the brace that closes the block opened at (startLine, startPos).
; Skips strings, ; comments, /* */ comments and continuation sections. Returns 0 if unbalanced.
FindBlockEnd(lines, startLine, startPos) {
    depth := 0, inBC := false, inCont := false
    ln := startLine
    while ln <= lines.Length {
        line := lines[ln]
        t := LTrim(line)
        from := 1
        if ln = startLine {
            from := startPos
        } else if inBC {
            if InStr(line, "*/")
                inBC := false
            ln++
            continue
        } else if inCont {
            if SubStr(t, 1, 1) != ")" {
                ln++
                continue
            }
            inCont := false
            from := StrLen(line) - StrLen(t) + 2
            ch := SubStr(line, from, 1)
            if ch == '"' || ch == "'"
                from++
        } else if SubStr(t, 1, 2) = "/*" {
            if !InStr(SubStr(t, 3), "*/")
                inBC := true
            ln++
            continue
        } else if IsContStart(t) {
            inCont := true
            ln++
            continue
        }
        q := "", esc := false
        prev := from = 1 ? " " : SubStr(line, from - 1, 1)
        Loop Parse SubStr(line, from) {
            c := A_LoopField
            if q != "" {
                if esc
                    esc := false
                else if c == "``"
                    esc := true
                else if c == q
                    q := ""
            } else if c == '"' || c == "'" {
                q := c
            } else if c == ";" && (prev == " " || prev == "`t") {
                break
            } else if c == "{" {
                depth++
            } else if c == "}" {
                depth--
                if depth = 0
                    return ln
            }
            prev := c
        }
        ln++
    }
    return 0
}

; A line starting with "(" and no ")" opens a continuation section.
IsContStart(t) => SubStr(t, 1, 1) = "(" && !InStr(t, ")")

; The line without its trailing ; comment (string aware).
CodePart(line) {
    q := "", esc := false, prev := " "
    Loop Parse line {
        c := A_LoopField
        if q != "" {
            if esc
                esc := false
            else if c == "``"
                esc := true
            else if c == q
                q := ""
        } else if c == '"' || c == "'" {
            q := c
        } else if c == ";" && (prev == " " || prev == "`t") {
            return SubStr(line, 1, A_Index - 1)
        }
        prev := c
    }
    return line
}

StripComments(text) {
    out := "", inBC := false
    for line in StrSplit(text, "`n") {
        t := Trim(line)
        if inBC {
            if InStr(t, "*/")
                inBC := false
            continue
        }
        if SubStr(t, 1, 2) = "/*" {
            if !InStr(SubStr(t, 3), "*/")
                inBC := true
            continue
        }
        out .= CodePart(line) "`n"
    }
    return out
}

; "|" prefix keeps == a plain case-sensitive string compare (no numeric compare)
NormCode(text, ignoreComments) => "|" RegExReplace(ignoreComments ? StripComments(text) : text, "\s+")
NormLine(line, ignoreComments) => "|" RegExReplace(ignoreComments ? CodePart(line) : line, "\s+")

JoinLines(lines, a, b) {
    s := ""
    loop b - a + 1
        s .= (A_Index > 1 ? "`n" : "") lines[a + A_Index - 1]
    return s
}

JoinArr(arr, sep) {
    s := ""
    for v in arr
        s .= (A_Index > 1 ? sep : "") v
    return s
}

;==============================================================================
; Comparing
;==============================================================================

; item: {Key, Name, Kind, A, B, Status, ToLib}
; Status: "Identical" | "Different" | "Only in A" | "Only in B"
CompareFiles(a, b, ignoreComments) {
    items := []
    mapB := Map(), mapB.CaseSense := false
    for blk in b.Blocks
        mapB[blk.Key] := blk
    mapA := Map(), mapA.CaseSense := false
    for blk in a.Blocks
        mapA[blk.Key] := blk

    if a.TopText != "" || b.TopText != "" {
        ta := a.TopText != "" ? TopBlock(a.TopText) : ""
        tb := b.TopText != "" ? TopBlock(b.TopText) : ""
        items.Push(MakeItem("(top-level code)", "(top-level code)", "top", ta, tb, ignoreComments))
    }
    for blk in a.Blocks
        items.Push(MakeItem(blk.Key, blk.Name, blk.Kind, blk, mapB.Has(blk.Key) ? mapB[blk.Key] : "", ignoreComments))
    for blk in b.Blocks
        if !mapA.Has(blk.Key)
            items.Push(MakeItem(blk.Key, blk.Name, blk.Kind, "", blk, ignoreComments))
    return items
}

TopBlock(text) => {Full: text, Code: text, Lead: "", LeadStart: 0, Start: 0, End: 0
    , LineCount: StrSplit(text, "`n").Length}

MakeItem(key, name, kind, ba, bb, ignoreComments) {
    if ba && bb {
        ca := ignoreComments ? ba.Code : ba.Full
        cb := ignoreComments ? bb.Code : bb.Full
        status := NormCode(ca, ignoreComments) == NormCode(cb, ignoreComments) ? "Identical" : "Different"
    } else
        status := ba ? "Only in A" : "Only in B"
    toLib := status = "Identical" && !UserUnchecked.Has(key)
    return {Key: key, Name: name, Kind: kind, A: ba, B: bb, Status: status, ToLib: toLib}
}

InLib(it) => it.Status = "Identical" && it.ToLib

;==============================================================================
; Output files
;==============================================================================

; opt: {Name, TagA, TagB, AddInclude, IgnoreComments}
BuildOutputs(a, b, items, opt) {
    byKey := Map(), byKey.CaseSense := false
    top := ""
    for it in items {
        if it.Kind = "top"
            top := it
        else
            byKey[it.Key] := it
    }
    stamp := FormatTime(, "yyyy-MM-dd HH:mm")

    hdr := "; " Rule() "`n"
        . "; " opt.Name ".ahk - shared library (functions identical in both sources)`n"
        . "; Generated " stamp " by AHK Function Splitter`n"
        . ";   A [" opt.TagA "]: " a.Path "`n"
        . ";   B [" opt.TagB "]: " b.Path "`n"
        . "; " Rule() "`n"
    body := []
    if top && InLib(top)
        body.Push(top.A.Full)
    else if RegExMatch(a.TopText, "im)^\s*#Requires\b.*$", &m)
        body.Push(Trim(m[0]))
    nLib := 0
    for blk in a.Blocks {
        if InLib(byKey[blk.Key])
            body.Push(blk.Full), nLib++
    }
    lib := hdr "`n" JoinArr(body, "`n`n") "`n"

    dA := BuildDiff(a, "A", opt.TagA, opt.TagB, top, byKey, opt, stamp)
    dB := BuildDiff(b, "B", opt.TagB, opt.TagA, top, byKey, opt, stamp)
    return {Lib: lib, DiffA: dA.Text, DiffB: dB.Text, NLib: nLib, NA: dA.Count, NB: dB.Count}
}

BuildDiff(res, side, tag, otherTag, top, byKey, opt, stamp) {
    hdr := "; " Rule() "`n"
        . "; " opt.Name "-" tag ".ahk - code that differs from (or is missing in) [" otherTag "]`n"
        . "; Generated " stamp " by AHK Function Splitter`n"
        . ";   Source: " res.Path "`n"
        . "; Shared functions live in " opt.Name ".ahk`n"
        . "; " Rule() "`n"
    body := []
    if top && !InLib(top) && top.%side%
        body.Push(top.%side%.Full)
    if opt.AddInclude
        body.Push("#Include %A_LineFile%\..\" opt.Name ".ahk")
    n := 0
    for blk in res.Blocks {
        if !InLib(byKey[blk.Key])
            body.Push(blk.Full), n++
    }
    return {Text: hdr "`n" JoinArr(body, "`n`n") "`n", Count: n}
}

OutputPaths(outDir, opt) => [outDir "\" opt.Name ".ahk"
    , outDir "\" opt.Name "-" opt.TagA ".ahk"
    , outDir "\" opt.Name "-" opt.TagB ".ahk"]

WriteOutputs(outDir, a, b, items, opt) {
    if !DirExist(outDir)
        DirCreate(outDir)
    o := BuildOutputs(a, b, items, opt)
    p := OutputPaths(outDir, opt)
    WriteText(p[1], o.Lib)
    WriteText(p[2], o.DiffA)
    WriteText(p[3], o.DiffB)
    return o
}

WriteText(path, text) {
    f := FileOpen(path, "w", "UTF-8")
    f.Write(StrReplace(text, "`n", "`r`n"))
    f.Close()
}

Rule() => StrReplace(Format("{:70}", ""), " ", "=")

SummaryText(items, opt) {
    c := Map("Identical", 0, "Different", 0, "Only in A", 0, "Only in B", 0)
    nLib := 0, nA := 0, nB := 0
    for it in items {
        c[it.Status] += 1
        if InLib(it)
            nLib++
        else {
            if it.A
                nA++
            if it.B
                nB++
        }
    }
    return Format("{} identical, {} different, {} only in A, {} only in B   ->   "
        . "{}.ahk: {}  |  {}-{}.ahk: {}  |  {}-{}.ahk: {}"
        , c["Identical"], c["Different"], c["Only in A"], c["Only in B"]
        , opt.Name, nLib, opt.Name, opt.TagA, nA, opt.Name, opt.TagB, nB)
}

;==============================================================================
; Line diff (LCS on whitespace-normalised lines)
;==============================================================================

; Returns [{T: "eq"|"del"|"add", A, B, LA, LB}]
DiffLines(a, b, ignoreComments) {
    na := [], nb := []
    for l in a
        na.Push(NormLine(l, ignoreComments))
    for l in b
        nb.Push(NormLine(l, ignoreComments))
    n := a.Length, m := b.Length
    ops := []
    pre := 0
    while pre < n && pre < m && na[pre + 1] == nb[pre + 1]
        pre++
    suf := 0
    while suf < n - pre && suf < m - pre && na[n - suf] == nb[m - suf]
        suf++
    loop pre
        ops.Push({T: "eq", A: a[A_Index], B: b[A_Index], LA: A_Index, LB: A_Index})

    n2 := n - pre - suf, m2 := m - pre - suf
    if n2 = 0 || m2 = 0 || n2 * m2 > 1500000 {
        loop n2
            ops.Push({T: "del", A: a[pre + A_Index], LA: pre + A_Index})
        loop m2
            ops.Push({T: "add", B: b[pre + A_Index], LB: pre + A_Index})
    } else {
        W := m2 + 2
        dp := Buffer((n2 + 2) * W * 4, 0)
        i := n2
        while i >= 1 {
            j := m2
            while j >= 1 {
                if na[pre + i] == nb[pre + j]
                    v := NumGet(dp, ((i + 1) * W + j + 1) * 4, "Int") + 1
                else
                    v := Max(NumGet(dp, ((i + 1) * W + j) * 4, "Int"), NumGet(dp, (i * W + j + 1) * 4, "Int"))
                NumPut("Int", v, dp, (i * W + j) * 4)
                j--
            }
            i--
        }
        i := 1, j := 1
        while i <= n2 && j <= m2 {
            if na[pre + i] == nb[pre + j] {
                ops.Push({T: "eq", A: a[pre + i], B: b[pre + j], LA: pre + i, LB: pre + j})
                i++, j++
            } else if NumGet(dp, ((i + 1) * W + j) * 4, "Int") >= NumGet(dp, (i * W + j + 1) * 4, "Int") {
                ops.Push({T: "del", A: a[pre + i], LA: pre + i})
                i++
            } else {
                ops.Push({T: "add", B: b[pre + j], LB: pre + j})
                j++
            }
        }
        while i <= n2
            ops.Push({T: "del", A: a[pre + i], LA: pre + i}), i++
        while j <= m2
            ops.Push({T: "add", B: b[pre + j], LB: pre + j}), j++
    }
    loop suf
        ops.Push({T: "eq", A: a[n - suf + A_Index], B: b[m - suf + A_Index]
            , LA: n - suf + A_Index, LB: m - suf + A_Index})
    return ops
}

;==============================================================================
; HTML report
;==============================================================================

Esc(s) => StrReplace(StrReplace(StrReplace(StrReplace(s, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"), '"', "&quot;")

StatusClass(st) => st = "Identical" ? "s-identical" : st = "Different" ? "s-different" : st = "Only in A" ? "s-onlya" : "s-onlyb"

StatusLabel(it, opt) => it.Status = "Only in A" ? "Only in " opt.TagA : it.Status = "Only in B" ? "Only in " opt.TagB : it.Status

KindLabel(kind) => kind = "func" ? "function" : kind = "class" ? "class" : "top-level"

DestOf(it, opt) {
    if InLib(it)
        return opt.Name ".ahk"
    d := []
    if it.A
        d.Push(opt.Name "-" opt.TagA ".ahk")
    if it.B
        d.Push(opt.Name "-" opt.TagB ".ahk")
    return JoinArr(d, " + ")
}

BuildHtml(a, b, items, opt) {
    css := "
    (
    *{box-sizing:border-box}
    body{font-family:"Segoe UI",Arial,sans-serif;margin:0;background:#f5f6f8;color:#1d2129}
    header{background:#1f2937;color:#fff;padding:18px 28px}
    header h1{margin:0 0 6px;font-size:20px;font-weight:600}
    header .meta{font-size:12px;opacity:.85;line-height:1.7}
    header code{background:rgba(255,255,255,.12);padding:1px 5px;border-radius:3px}
    main{padding:20px 28px 60px}
    .cards{display:flex;gap:12px;flex-wrap:wrap;margin-bottom:16px}
    .card{background:#fff;border:1px solid #e3e6ea;border-radius:8px;padding:10px 16px;min-width:130px}
    .card b{display:block;font-size:22px}
    .card span{font-size:12px;color:#5b6470}
    h2{font-size:16px;margin:28px 0 8px}
    table.idx{border-collapse:collapse;background:#fff;width:100%;font-size:13px;border:1px solid #e3e6ea}
    table.idx th{background:#f0f2f5;font-weight:600}
    table.idx th,table.idx td{border-bottom:1px solid #eceff2;padding:6px 10px;text-align:left}
    table.idx a{color:#1f4f9c;text-decoration:none}
    table.idx a:hover{text-decoration:underline}
    .badge{display:inline-block;padding:1px 9px;border-radius:10px;font-size:11px;font-weight:600;white-space:nowrap}
    .s-identical{background:#e3f4e8;color:#1c6b34}
    .s-different{background:#fdeaea;color:#a32020}
    .s-onlya{background:#e6effc;color:#1f4f9c}
    .s-onlyb{background:#f3e8fc;color:#6b2a9c}
    .muted{color:#7a828c;font-weight:400;font-size:12px}
    details{background:#fff;border:1px solid #e3e6ea;border-radius:8px;margin:10px 0;overflow:hidden}
    summary{cursor:pointer;padding:9px 14px;font-weight:600;font-size:14px}
    summary:hover{background:#fafbfc}
    .diff{width:100%;border-collapse:collapse;font-family:Consolas,"Courier New",monospace;font-size:12px;table-layout:fixed;border-top:1px solid #eceff2}
    .diff th{font-family:"Segoe UI",Arial,sans-serif;font-size:12px;text-align:left;padding:5px 8px;background:#f0f2f5}
    .diff td{padding:0 6px;white-space:pre-wrap;word-break:break-all;vertical-align:top;tab-size:4;line-height:1.5}
    .diff td.ln{width:46px;color:#8a929c;text-align:right;user-select:none;background:#fafbfc;border-right:1px solid #eceff2}
    .diff tr.del td.a,.diff tr.chg td.a{background:#ffe7e7}
    .diff tr.add td.b,.diff tr.chg td.b{background:#e3fbe8}
    .diff tr.ws td.code{background:#fff8db}
    .diff td.empty{background:#f3f4f6}
    pre.code{margin:0;padding:8px 14px;font-family:Consolas,"Courier New",monospace;font-size:12px;overflow:auto;tab-size:4;border-top:1px solid #eceff2;line-height:1.5}
    .toolbar{margin:4px 0 14px;display:flex;gap:8px;align-items:center;flex-wrap:wrap}
    button{font:inherit;font-size:12px;padding:5px 12px;border:1px solid #c9ced6;background:#fff;border-radius:6px;cursor:pointer}
    button:hover{background:#f0f2f5}
    .legend span{display:inline-block;padding:1px 8px;margin-right:6px;border-radius:3px;font-size:12px}
    .dest{font-size:12px;color:#5b6470}
    )"
    js := "
    (
    function setAll(o){document.querySelectorAll('details').forEach(function(d){d.open=o;});}
    function only(cls){document.querySelectorAll('tr.row').forEach(function(r){r.style.display=(!cls||r.classList.contains(cls))?'':'none';});}
    )"
    c := Map("Identical", 0, "Different", 0, "Only in A", 0, "Only in B", 0)
    for it in items
        c[it.Status] += 1

    h := "<!DOCTYPE html>`n<html lang='en'><head><meta charset='utf-8'>"
    h .= "<title>" Esc(opt.Name) " - function comparison</title><style>" css "</style><script>" js "</script></head><body>`n"
    h .= "<header><h1>Function comparison: " Esc(opt.Name) "</h1><div class='meta'>"
    h .= "A <code>" Esc(opt.TagA) "</code> " Esc(a.Path) "<br>"
    h .= "B <code>" Esc(opt.TagB) "</code> " Esc(b.Path) "<br>"
    h .= "Generated " FormatTime(, "yyyy-MM-dd HH:mm") " &middot; whitespace ignored"
    h .= (opt.IgnoreComments ? " &middot; comments ignored" : "") "</div></header>`n<main>`n"

    h .= "<div class='cards'>"
    h .= "<div class='card'><b>" c["Identical"] "</b><span>identical</span></div>"
    h .= "<div class='card'><b>" c["Different"] "</b><span>different</span></div>"
    h .= "<div class='card'><b>" c["Only in A"] "</b><span>only in " Esc(opt.TagA) "</span></div>"
    h .= "<div class='card'><b>" c["Only in B"] "</b><span>only in " Esc(opt.TagB) "</span></div>"
    h .= "</div>`n"

    h .= "<div class='toolbar'><button onclick='setAll(true)'>Expand all</button><button onclick='setAll(false)'>Collapse all</button>"
    h .= "<span class='muted'>Index filter:</span><button onclick='only()'>All</button>"
    h .= "<button onclick=`"only('s-different')`">Different</button><button onclick=`"only('s-onlya')`">Only " Esc(opt.TagA) "</button>"
    h .= "<button onclick=`"only('s-onlyb')`">Only " Esc(opt.TagB) "</button><button onclick=`"only('s-identical')`">Identical</button></div>`n"

    ; index table
    h .= "<table class='idx'><tr><th>Name</th><th>Type</th><th>Status</th><th>Lines " Esc(opt.TagA) "</th><th>Lines " Esc(opt.TagB) "</th><th>Goes to</th></tr>`n"
    for idx, it in items {
        h .= "<tr class='row " StatusClass(it.Status) "'><td><a href='#item-" idx "'>" Esc(it.Name) "</a></td>"
        h .= "<td>" KindLabel(it.Kind) "</td><td><span class='badge " StatusClass(it.Status) "'>" Esc(StatusLabel(it, opt)) "</span></td>"
        h .= "<td>" (it.A ? it.A.LineCount : "&ndash;") "</td><td>" (it.B ? it.B.LineCount : "&ndash;") "</td>"
        h .= "<td class='dest'>" Esc(DestOf(it, opt)) "</td></tr>`n"
    }
    h .= "</table>`n"

    groups := [["Different", "Different"], ["Only in A", "Only in " opt.TagA], ["Only in B", "Only in " opt.TagB], ["Identical", "Identical"]]
    for grp in groups {
        if !c[grp[1]]
            continue
        h .= "<h2>" Esc(grp[2]) " (" c[grp[1]] ")</h2>`n"
        if grp[1] = "Different"
            h .= "<div class='legend muted'><span style='background:#ffe7e7'>removed / changed in " Esc(opt.TagA) "</span>"
                . "<span style='background:#e3fbe8'>added / changed in " Esc(opt.TagB) "</span>"
                . "<span style='background:#fff8db'>whitespace-only change</span></div>`n"
        for idx, it in items {
            if it.Status != grp[1]
                continue
            open := it.Status = "Identical" ? "" : " open"
            h .= "<details id='item-" idx "'" open "><summary><span class='badge " StatusClass(it.Status) "'>"
                . Esc(StatusLabel(it, opt)) "</span> " Esc(it.Name) " <span class='muted'>" KindLabel(it.Kind)
                . " &middot; goes to " Esc(DestOf(it, opt)) "</span></summary>`n"
            if it.Status = "Different"
                h .= DiffTable(it, opt)
            else {
                blk := it.A ? it.A : it.B
                h .= "<pre class='code'>" Esc(blk.Full) "</pre>"
            }
            h .= "</details>`n"
        }
    }
    h .= "</main></body></html>`n"
    return h
}

DiffTable(it, opt) {
    aL := StrSplit(it.A.Full, "`n"), bL := StrSplit(it.B.Full, "`n")
    offA := it.A.LeadStart ? it.A.LeadStart - 1 : 0
    offB := it.B.LeadStart ? it.B.LeadStart - 1 : 0
    ops := DiffLines(aL, bL, opt.IgnoreComments)
    s := "<table class='diff'><colgroup><col style='width:46px'><col><col style='width:46px'><col></colgroup>"
    s .= "<tr><th colspan='2'>" Esc(opt.TagA) (offA ? " &middot; lines " offA + 1 "&ndash;" offA + aL.Length : "") "</th>"
    s .= "<th colspan='2'>" Esc(opt.TagB) (offB ? " &middot; lines " offB + 1 "&ndash;" offB + bL.Length : "") "</th></tr>`n"
    k := 1
    while k <= ops.Length {
        op := ops[k]
        if op.T = "eq" {
            cls := StrCompare(op.A, op.B, true) = 0 ? "" : " class='ws'"
            s .= "<tr" cls "><td class='ln'>" op.LA + offA "</td><td class='code a'>" Esc(op.A)
                . "</td><td class='ln'>" op.LB + offB "</td><td class='code b'>" Esc(op.B) "</td></tr>`n"
            k++
            continue
        }
        dels := [], adds := []
        while k <= ops.Length && ops[k].T != "eq" {
            if ops[k].T = "del"
                dels.Push(ops[k])
            else
                adds.Push(ops[k])
            k++
        }
        loop Max(dels.Length, adds.Length) {
            d := A_Index <= dels.Length ? dels[A_Index] : ""
            ad := A_Index <= adds.Length ? adds[A_Index] : ""
            cls := d && ad ? "chg" : d ? "del" : "add"
            s .= "<tr class='" cls "'>"
            s .= d ? "<td class='ln'>" d.LA + offA "</td><td class='code a'>" Esc(d.A) "</td>"
                   : "<td class='ln'></td><td class='code a empty'></td>"
            s .= ad ? "<td class='ln'>" ad.LB + offB "</td><td class='code b'>" Esc(ad.B) "</td>"
                    : "<td class='ln'></td><td class='code b empty'></td>"
            s .= "</tr>`n"
        }
    }
    return s "</table>"
}

;==============================================================================
; CLI
;==============================================================================

RunCli(args) {
    if args.Length < 7 {
        FileAppend("usage: --cli FileA FileB OutDir Base TagA TagB [--ignore-comments] [--no-include] [--html path]`n", "*")
        return 2
    }
    opt := {Name: args[5], TagA: args[6], TagB: args[7], AddInclude: true, IgnoreComments: false}
    html := ""
    i := 8
    while i <= args.Length {
        switch args[i] {
            case "--ignore-comments": opt.IgnoreComments := true
            case "--no-include": opt.AddInclude := false
            case "--html":
                i++
                html := args[i]
        }
        i++
    }
    try {
        a := ParseFile(args[2]), b := ParseFile(args[3])
        items := CompareFiles(a, b, opt.IgnoreComments)
        WriteOutputs(args[4], a, b, items, opt)
        if html != ""
            WriteText(html, BuildHtml(a, b, items, opt))
        out := SummaryText(items, opt) "`n"
        for it in items
            out .= Format("{:-12} {:-10} {}`n", it.Status, KindLabel(it.Kind), it.Key)
        FileAppend(out, "*")
    } catch as e {
        FileAppend("error: " e.Message " (line " e.Line ")`n", "*")
        return 1
    }
    return 0
}

;==============================================================================
; GUI
;==============================================================================

BuildGui() {
    global G
    g := Gui("+Resize +MinSize960x600", "AHK v2 Function Splitter")
    G.Gui := g
    g.SetFont("s9", "Segoe UI")
    g.OnEvent("Close", (*) => ExitApp())
    g.OnEvent("Size", Gui_Size)
    g.OnEvent("DropFiles", Gui_DropFiles)

    G.TxtA := g.AddText("x10 y13 w42", "File A:")
    G.EditA := g.AddEdit("x55 y10 w600")
    G.BtnA := g.AddButton("x660 y9 w30 h24", "...")
    G.TxtTagA := g.AddText("x700 y13 w40", "Tag A:")
    G.TagA := g.AddEdit("x745 y10 w110")

    G.TxtB := g.AddText("x10 y43 w42", "File B:")
    G.EditB := g.AddEdit("x55 y40 w600")
    G.BtnB := g.AddButton("x660 y39 w30 h24", "...")
    G.TxtTagB := g.AddText("x700 y43 w40", "Tag B:")
    G.TagB := g.AddEdit("x745 y40 w110")

    G.ChkIgnore := g.AddCheckbox("x10 y76 w195", "Ignore comments when comparing")
    G.BtnCompare := g.AddButton("x210 y71 w90 h26 Default", "Compare")
    G.TxtShow := g.AddText("x315 y76 w35", "Show:")
    G.Filter := g.AddDropDownList("x352 y72 w140 Choose1"
        , ["All", "Identical", "Different", "Only in A", "Only in B", "Not in library"])
    G.BtnAll := g.AddButton("x500 y71 w125 h26", "Check all identical")
    G.BtnNone := g.AddButton("x630 y71 w95 h26", "Uncheck all")
    G.Summary := g.AddText("x735 y76 w300", "Pick two files (or drag them onto this window) and click Compare.")

    G.LV := g.AddListView("x10 y104 w900 h220 Checked Grid -Multi"
        , ["Name", "Type", "Status", "Lines A", "Lines B", "#"])
    G.LV.ModifyCol(1, 300), G.LV.ModifyCol(2, 80), G.LV.ModifyCol(3, 130)
    G.LV.ModifyCol(4, "70 Integer"), G.LV.ModifyCol(5, "70 Integer"), G.LV.ModifyCol(6, "0 Integer")

    G.LblA := g.AddText("x10 y330 w440", "File A")
    G.LblB := g.AddText("x460 y330 w440", "File B")
    g.SetFont("s9", "Consolas")
    G.CodeA := g.AddEdit("x10 y348 w440 h200 ReadOnly Multi -Wrap HScroll VScroll")
    G.CodeB := g.AddEdit("x460 y348 w440 h200 ReadOnly Multi -Wrap HScroll VScroll")
    g.SetFont("s9", "Segoe UI")

    G.TxtOut := g.AddText("x10 y600 w80", "Output folder:")
    G.OutDir := g.AddEdit("x92 y597 w500")
    G.BtnOut := g.AddButton("x600 y596 w30 h24", "...")
    G.TxtBase := g.AddText("x640 y600 w62", "Base name:")
    G.BaseName := g.AddEdit("x705 y597 w160")

    G.ChkInclude := g.AddCheckbox("x10 y632 w250 Checked", "Add #Include of the library to difference files")
    G.BtnExport := g.AddButton("x265 y627 w150 h26", "Export .ahk files")
    G.BtnHtml := g.AddButton("x420 y627 w150 h26", "Export HTML report")
    G.Preview := g.AddText("x580 y632 w400", "")

    G.SB := g.AddStatusBar()

    G.BtnA.OnEvent("Click", (*) => BrowseFile(G.EditA, "File A"))
    G.BtnB.OnEvent("Click", (*) => BrowseFile(G.EditB, "File B"))
    G.BtnOut.OnEvent("Click", BrowseOut)
    G.BtnCompare.OnEvent("Click", DoCompare)
    G.ChkIgnore.OnEvent("Click", (*) => (Items.Length ? DoCompare() : 0))
    G.Filter.OnEvent("Change", (*) => PopulateLV())
    G.BtnAll.OnEvent("Click", (*) => SetAllLib(true))
    G.BtnNone.OnEvent("Click", (*) => SetAllLib(false))
    G.LV.OnEvent("ItemCheck", LV_ItemCheck)
    G.LV.OnEvent("ItemSelect", LV_ItemSelect)
    G.BtnExport.OnEvent("Click", ExportAhk)
    G.BtnHtml.OnEvent("Click", ExportHtml)
    for ctl in [G.BaseName, G.TagA, G.TagB]
        ctl.OnEvent("Change", (*) => UpdateSummary())
    G.ChkInclude.OnEvent("Click", (*) => UpdateSummary())

    g.Show("w1180 h780")
}

Gui_Size(g, minMax, w, h) {
    if minMax = -1
        return
    G.TagA.Move(w - 120, , 110), G.TxtTagA.Move(w - 162), G.BtnA.Move(w - 200), G.EditA.Move(, , w - 200 - 6 - 55)
    G.TagB.Move(w - 120, , 110), G.TxtTagB.Move(w - 162), G.BtnB.Move(w - 200), G.EditB.Move(, , w - 200 - 6 - 55)
    G.Summary.Move(, , w - 745)

    sbH := 22
    row2 := h - sbH - 34, row1 := row2 - 32
    G.TxtOut.Move(, row1 + 3), G.BaseName.Move(w - 170, row1, 160), G.TxtBase.Move(w - 235, row1 + 3)
    G.BtnOut.Move(w - 272, row1 - 1), G.OutDir.Move(, row1, w - 272 - 6 - 92)
    G.ChkInclude.Move(, row2 + 5), G.BtnExport.Move(, row2), G.BtnHtml.Move(, row2)
    G.Preview.Move(, row2 + 5, w - 590)

    top := 104, bottom := row1 - 10
    lvH := Round((bottom - top) * 0.42)
    G.LV.Move(10, top, w - 20, lvH)
    lblY := top + lvH + 8, codeY := lblY + 18
    half := (w - 30) // 2
    G.LblA.Move(10, lblY, half), G.LblB.Move(20 + half, lblY, half)
    G.CodeA.Move(10, codeY, half, bottom - codeY), G.CodeB.Move(20 + half, codeY, half, bottom - codeY)
}

Gui_DropFiles(g, ctrl, files, x, y) {
    if files.Length >= 2 {
        G.EditA.Value := files[1], G.EditB.Value := files[2]
    } else if ctrl = G.EditB || (ctrl != G.EditA && G.EditA.Value != "" && G.EditB.Value = "") {
        G.EditB.Value := files[1]
    } else
        G.EditA.Value := files[1]
    AutoFill()
    if G.EditA.Value != "" && G.EditB.Value != ""
        DoCompare()
}

BrowseFile(edit, title) {
    start := edit.Value != "" ? edit.Value : (G.EditA.Value != "" ? G.EditA.Value : A_ScriptDir)
    f := FileSelect(1, start, "Select " title, "AutoHotkey scripts (*.ahk; *.ah2)")
    if f = ""
        return
    edit.Value := f
    AutoFill()
}

BrowseOut(*) {
    d := DirSelect("*" (G.OutDir.Value != "" ? G.OutDir.Value : A_ScriptDir), 3, "Select output folder")
    if d != "" {
        G.OutDir.Value := d
        UpdateSummary()
    }
}

; Fill base name / tags / output folder from the chosen files (without overwriting manual edits)
AutoFill() {
    a := Trim(G.EditA.Value, " `t`""), b := Trim(G.EditB.Value, " `t`"")
    if a = ""
        return
    SplitPath a, &nameA, &dirA, , &noExtA
    SetAuto("OutDir", dirA "\Split")
    if b = "" {
        SetAuto("BaseName", noExtA)
        return
    }
    SplitPath b, &nameB, &dirB, , &noExtB
    if nameA = nameB {
        ; same file name in two folders -> tag with the folder names
        base := noExtA
        SplitPath dirA, &tA
        SplitPath dirB, &tB
    } else {
        ; e.g. ApiDocs-rep3 / ApiDocs-rep4 -> base ApiDocs, tags rep3 / rep4
        pa := StrSplit(noExtA, ["-", "_", " ", "."]), pb := StrSplit(noExtB, ["-", "_", " ", "."])
        k := 0
        while k < pa.Length - 1 && k < pb.Length - 1 && pa[k + 1] = pb[k + 1]
            k++
        if k {
            base := LeadingTokens(noExtA, k)
            tA := Trim(SubStr(noExtA, StrLen(base) + 1), "-_ .")
            tB := Trim(SubStr(noExtB, StrLen(base) + 1), "-_ .")
        } else
            base := noExtA, tA := noExtA, tB := noExtB
    }
    if tA = tB || tA = "" || tB = ""
        tA := "A", tB := "B"
    SetAuto("BaseName", base)
    SetAuto("TagA", CleanName(tA))
    SetAuto("TagB", CleanName(tB))
    UpdateSummary()
}

; First k separator-delimited tokens of s, original separators kept
LeadingTokens(s, k) {
    pos := 0
    loop k {
        if !RegExMatch(s, "[-_ .]", &m, pos + 1)
            return s
        p := m.Pos
        if A_Index = k
            return SubStr(s, 1, p - 1)
        pos := p
    }
    return s
}

SetAuto(name, val) {
    static last := Map()
    ctl := G.%name%
    if ctl.Value = "" || (last.Has(name) && ctl.Value == last[name]) {
        ctl.Value := val
        last[name] := val
    }
}

CleanName(s) => Trim(RegExReplace(s, '[\\/:*?"<>|]'))

GuiOpt() => {Name: CleanName(G.BaseName.Value), TagA: CleanName(G.TagA.Value), TagB: CleanName(G.TagB.Value)
    , AddInclude: G.ChkInclude.Value, IgnoreComments: G.ChkIgnore.Value}

DoCompare(*) {
    global ResA, ResB, Items
    a := Trim(G.EditA.Value, " `t`""), b := Trim(G.EditB.Value, " `t`"")
    if !FileExist(a) || !FileExist(b) {
        MsgBox("Pick two existing .ahk files first.", "Compare", "Icon!")
        return
    }
    try {
        ResA := ParseFile(a), ResB := ParseFile(b)
    } catch as e {
        MsgBox("Could not read the files:`n" e.Message, "Compare", "Iconx")
        return
    }
    Items := CompareFiles(ResA, ResB, G.ChkIgnore.Value)
    PopulateLV()
    G.CodeA.Value := "", G.CodeB.Value := ""
    G.LblA.Value := "File A", G.LblB.Value := "File B"
    UpdateSummary()
    G.SB.SetText(Format("  Parsed {} blocks in A and {} in B. Tick = goes into the library. "
        . "Only identical functions can be ticked.", ResA.Blocks.Length, ResB.Blocks.Length))
}

PassFilter(it, f) {
    switch f {
        case "All": return true
        case "Not in library": return !InLib(it)
        default: return it.Status = f
    }
}

PopulateLV() {
    opt := GuiOpt()
    G.LV.Opt("-Redraw")
    G.LV.Delete()
    for idx, it in Items {
        if !PassFilter(it, G.Filter.Text)
            continue
        G.LV.Add(it.ToLib ? "Check" : "", it.Name, KindLabel(it.Kind), StatusLabel(it, opt)
            , it.A ? it.A.LineCount : "", it.B ? it.B.LineCount : "", idx)
    }
    G.LV.Opt("+Redraw")
}

LV_ItemCheck(lv, row, *) {
    if row < 1 || row > lv.GetCount()
        return
    checked := lv.GetNext(row - 1, "Checked") = row      ; read the real state
    it := Items[Integer(lv.GetText(row, 6))]
    if checked = it.ToLib
        return
    if it.Status != "Identical" {
        if checked
            lv.Modify(row, "-Check")
        G.SB.SetText("  Only identical functions can go into the library - '" it.Name "' is " it.Status ".")
        return
    }
    it.ToLib := checked
    if checked
        UserUnchecked.Delete(it.Key)
    else
        UserUnchecked[it.Key] := true
    UpdateSummary()
}

LV_ItemSelect(lv, row, selected) {
    if !selected
        return
    it := Items[Integer(lv.GetText(row, 6))]
    opt := GuiOpt()
    ShowCode(G.CodeA, G.LblA, it.A, "A", opt.TagA, ResA.Path)
    ShowCode(G.CodeB, G.LblB, it.B, "B", opt.TagB, ResB.Path)
    G.SB.SetText("  " it.Name ": " StatusLabel(it, opt) "  ->  goes to " DestOf(it, opt))
}

ShowCode(edit, lbl, blk, side, tag, path) {
    SplitPath path, &fname
    if !blk {
        lbl.Value := "File " side " [" tag "] " fname " - not present"
        edit.Value := ""
        return
    }
    lines := blk.LeadStart ? "  lines " blk.LeadStart "-" blk.End : "  (all top-level lines)"
    lbl.Value := "File " side " [" tag "] " fname lines
    edit.Value := StrReplace(blk.Full, "`n", "`r`n")
}

SetAllLib(on) {
    for it in Items {
        if it.Status != "Identical"
            continue
        it.ToLib := on
        if on
            UserUnchecked.Delete(it.Key)
        else
            UserUnchecked[it.Key] := true
    }
    PopulateLV()
    UpdateSummary()
}

UpdateSummary() {
    opt := GuiOpt()
    if !Items.Length {
        G.Preview.Value := ""
        return
    }
    c := Map("Identical", 0, "Different", 0, "Only in A", 0, "Only in B", 0)
    nLib := 0, nA := 0, nB := 0
    for it in Items {
        c[it.Status] += 1
        if InLib(it)
            nLib++
        else {
            if it.A
                nA++
            if it.B
                nB++
        }
    }
    G.Summary.Value := Format("{} identical  |  {} different  |  {} only in A  |  {} only in B"
        , c["Identical"], c["Different"], c["Only in A"], c["Only in B"])
    G.Preview.Value := Format("{}.ahk: {}   |   {}-{}.ahk: {}   |   {}-{}.ahk: {}"
        , opt.Name, nLib, opt.Name, opt.TagA, nA, opt.Name, opt.TagB, nB)
}

ValidateOpt(opt) {
    if !Items.Length {
        MsgBox("Run Compare first.", "Export", "Icon!")
        return false
    }
    if opt.Name = "" || opt.TagA = "" || opt.TagB = "" {
        MsgBox("Base name, Tag A and Tag B must not be empty.", "Export", "Icon!")
        return false
    }
    if opt.TagA = opt.TagB {
        MsgBox("Tag A and Tag B must be different.", "Export", "Icon!")
        return false
    }
    return true
}

ExportAhk(*) {
    opt := GuiOpt()
    if !ValidateOpt(opt)
        return
    outDir := RTrim(Trim(G.OutDir.Value, " `t`""), "\")
    if outDir = "" {
        MsgBox("Choose an output folder.", "Export", "Icon!")
        return
    }
    paths := OutputPaths(outDir, opt)
    existing := "", hitsSource := false
    for p in paths {
        if FileExist(p)
            existing .= "`n   " p
        fp := FullPath(p)
        if fp = FullPath(ResA.Path) || fp = FullPath(ResB.Path)
            hitsSource := true
    }
    if hitsSource {
        if MsgBox("WARNING: one of the output files is one of your SOURCE files and will be overwritten:"
            . existing "`n`nContinue anyway?", "Export", "YesNo Icon! Default2") != "Yes"
            return
    } else if existing != "" {
        if MsgBox("These files already exist and will be overwritten:" existing "`n`nContinue?"
            , "Export", "YesNo Icon? Default2") != "Yes"
            return
    }
    try
        o := WriteOutputs(outDir, ResA, ResB, Items, opt)
    catch as e {
        MsgBox("Export failed:`n" e.Message, "Export", "Iconx")
        return
    }
    G.SB.SetText("  Exported to " outDir)
    msg := Format("Written to {}:`n`n   {}.ahk  ({} shared)`n   {}-{}.ahk  ({})`n   {}-{}.ahk  ({})`n`nOpen the folder?"
        , outDir, opt.Name, o.NLib, opt.Name, opt.TagA, o.NA, opt.Name, opt.TagB, o.NB)
    if MsgBox(msg, "Export", "YesNo Iconi") = "Yes"
        Run(outDir)
}

ExportHtml(*) {
    opt := GuiOpt()
    if !ValidateOpt(opt)
        return
    dir := Trim(G.OutDir.Value, " `t`"")
    if !DirExist(dir)
        SplitPath ResA.Path, , &dir
    f := FileSelect("S16", dir "\" opt.Name "-compare.html", "Save HTML report", "HTML (*.html; *.htm)")
    if f = ""
        return
    if !RegExMatch(f, "i)\.html?$")
        f .= ".html"
    try
        WriteText(f, BuildHtml(ResA, ResB, Items, opt))
    catch as e {
        MsgBox("Could not write the report:`n" e.Message, "Export HTML", "Iconx")
        return
    }
    G.SB.SetText("  Report saved: " f)
    Run(f)
}

FullPath(p) {
    buf := Buffer(2048 * 2, 0)
    DllCall("GetFullPathNameW", "Str", p, "UInt", 2048, "Ptr", buf, "Ptr", 0)
    return StrGet(buf)
}
