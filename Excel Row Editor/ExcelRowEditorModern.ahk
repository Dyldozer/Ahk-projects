#Requires AutoHotkey v2.0
#SingleInstance Force

; =============================================================================
;  Excel Row Editor - modern window
;  The same tool as ExcelRowEditor.ahk in a window made with AxAHK. What the
;  boxes hold is highlighted in the full comments, one color per box, so you can
;  see where it came from. Click in a box to make its highlights stand out.
;
;  Your codes and settings are at the top of ExcelRowEditor.ahk, which must be in
;  the same folder: this script uses its code.
;
;  Needs the "lib" folder of https://github.com/owhs/AxAHK in this folder too.
;  See README.md.
; =============================================================================

; ---------------------------- SETTINGS ---------------------------------------

WindowTheme := "system"    ; "system" (follows Windows), "dark" or "light"

; -----------------------------------------------------------------------------

#Include ExcelRowEditor.ahk
#Include lib\AxGui.ahk

; Before the file dialog: set later, AxAHK would have to restart the script the first
; time, and the file you picked would be lost.
AxSys.BrowserEmulation(11001)

if (A_LineFile = A_ScriptFullPath)
    Main(ModernRowEditor)

; ---------------------------- WHERE THE VALUES ARE IN THE COMMENTS -----------

; Every place in the comments that holds something from the boxes, in order:
; {pos, len, src}. boxes: {account, tech, start, stop, add, rem, codes, extra},
; the texts of the boxes. src is one of those names, or "mac" for a MAC address
; that is in neither box.
FindSources(text, boxes) {
    found := []
    added := KeysOfMacs(boxes.add), removed := KeysOfMacs(boxes.rem)
    pos := 1
    while RegExMatch(text, MacRx, &m, pos) {
        key := MacKey(m[0])
        found.Push({pos: m.Pos, len: m.Len, src: added.Has(key) ? "add" : removed.Has(key) ? "rem" : "mac"})
        pos := m.Pos + m.Len
    }
    MarkAll(found, text, IdPattern(boxes.account), "account")
    MarkAll(found, text, IdPattern(boxes.tech), "tech")
    MarkTimes(found, text, boxes.start, "start")
    MarkTimes(found, text, boxes.stop, "stop")
    for code in CodesIn(boxes.codes)
        MarkAll(found, text, WordPattern(code), "codes")
    for line in StrSplit(boxes.extra, "`n", " `t`r")
        if (StrLen(line) >= 4)
            MarkAll(found, text, WordPattern(line), "extra")
    return SortByPos(found)
}

KeysOfMacs(text) {
    keys := Map()
    for m in FindMacs(text)
        keys[m.key] := true
    return keys
}

; Adds every match that does not touch a place that is already taken.
MarkAll(found, text, pattern, src) {
    pos := 1
    while (pattern != "" && RegExMatch(text, pattern, &m, pos)) {
        MarkPlace(found, m.Pos, m.Len, src)
        pos := m.Pos + Max(m.Len, 1)
    }
}

MarkPlace(found, pos, len, src) {
    for f in found
        if (pos < f.pos + f.len && f.pos < pos + len)
            return
    found.Push({pos: pos, len: len, src: src})
}

; A text as a whole word, in any case and with any spacing.
WordPattern(text) {
    words := ""
    for word in StrSplit(RegExReplace(Trim(text, " `t`r`n"), "\s+", " "), " ")
        words .= (A_Index = 1 ? "" : "\s+") "\Q" StrReplace(word, "\E", "\E\\E\Q") "\E"
    return (words = "\Q\E" || words = "") ? "" : "i)(?<![0-9A-Za-z])" words "(?![0-9A-Za-z])"
}

; An account number or tech id. Long numbers are also found when they are written
; with spaces or dashes, and with leading zeros that Excel dropped.
IdPattern(id) {
    id := Trim(id, " `t`r`n")
    if (StrLen(id) < 2)                  ; a single digit would be found everywhere
        return ""
    if !RegExMatch(id, "^\d{6,}$")
        return WordPattern(id)
    return "(?<![0-9A-Za-z])0*" RegExReplace(id, "(\d)(?!$)", "$1[ -]?") "(?![0-9A-Za-z])"
}

; 9:30, 0930, 9:30a, 9:30 PM, 15:26:00, 1526hrs
TimesIn(text) {
    static rx := "i)(?<![\w:.])(\d{1,2})(:?)([0-5]\d)(?::[0-5]\d)?(?:\s?([ap])(?:m\b|\.m\b\.?)|([ap])(?![A-Za-z]))?"
        . "(?:(?=\s?h(?:rs?|ours?)?\b)|(?![\w:]|\.\d))"
    out := [], pos := 1
    while RegExMatch(text, rx, &m, pos) {
        pos := m.Pos + m.Len
        h := Integer(m[1]), half := StrLower(m[4] m[5])
        if (h > 23 || (half != "" && (h < 1 || h > 12)))
            continue
        exact := (half != "" || h > 12 || h = 0)     ; else it can be morning or afternoon
        if (half != "")
            h := Mod(h, 12) + (half = "p" ? 12 : 0)
        out.Push({pos: m.Pos, len: m.Len, h: h, min: m[3], exact: exact, sure: half != "" || m[2] = ":"})
    }
    return out
}

; A bare number such as 1526 counts only when the time is not written with a colon
; or am/pm anywhere: it can also be a house number.
MarkTimes(found, text, value, src) {
    times := TimesIn(value)
    if !times.Length
        return
    want := times[1], sure := [], bare := []
    for t in TimesIn(text)
        if (t.min = want.min && (t.h = want.h || (!(t.exact && want.exact) && Mod(t.h, 12) = Mod(want.h, 12))))
            (t.sure ? sure : bare).Push(t)
    for t in (sure.Length ? sure : bare)
        MarkPlace(found, t.pos, t.len, src)
}

SortByPos(found) {
    byPos := Map()                       ; a Map goes through its numbers in order
    for f in found
        byPos[f.pos] := f
    out := []
    for , f in byPos
        out.Push(f)
    return out
}

HtmlEscape(text) => StrReplace(StrReplace(StrReplace(StrReplace(text
    , "&", "&amp;"), "<", "&lt;"), ">", "&gt;"), '"', "&quot;")

; The comments with <mark> tags around the places found.
MarkedHtml(text, found) {
    ; <wbr>: without it the engine breaks lines at other spaces than in the box
    static Part := (t) => StrReplace(HtmlEscape(t), " ", " <wbr>")
    html := "", pos := 1
    for f in found {
        html .= Part(SubStr(text, pos, f.pos - pos))
            . '<mark class="s-' f.src '">' Part(SubStr(text, f.pos, f.len)) '</mark>'
        pos := f.pos + f.len
    }
    return html Part(SubStr(text, pos)) "`n "        ; as high as the box after a last line break
}

; ---------------------------- PARTS OF THE WINDOW ----------------------------
; These answer to what RowEditor asks of AutoHotkey's own controls.

class PageBox {
    __New(gui, id, digits := false) => (this.gui := gui, this.id := id, this.digits := digits)
    Value {
        get {
            text := StrReplace(this.gui.El(this.id).value, "`r")
            return this.digits ? RegExReplace(text, "\D") : text
        }
        set => this.gui.El(this.id).value := value
    }
}

class PageCheck {
    __New(gui, id) => (this.gui := gui, this.id := id)
    Value {
        get => this.gui.Value(this.id) ? 1 : 0
        set => this.gui.Value(this.id, value ? 1 : 0)
    }
}

class PageText {
    __New(gui, id) => (this.gui := gui, this.id := id)
    Value {
        get => this.gui.Text(this.id)
        set => this.gui.Text(this.id, value)
    }
}

class PageSheets {
    names := []
    __New(gui, id) => (this.gui := gui, this.id := id, this.ctl := AxGui.Control(gui, id, "DDL"))
    Delete() => (this.ctl.Delete(), this.names := [])
    Add(names) => (this.ctl.Add(names), this.names := names)
    Text {
        get => this.gui.Value(this.id)
        set {
            for name in this.names
                if (name = value)
                    return this.gui.Value(this.id, name)
            throw ValueError("No such sheet", -1, value)
        }
    }
    Value {
        set => this.Text := this.names[value]
    }
}

; A list with checkboxes, used like a ListView. Rows are drawn at Opt("+Redraw").
class PageList {
    rows := []
    __New(gui, id, emptyText) => (this.gui := gui, this.id := id, this.emptyText := emptyText)
    Delete() => this.rows := []
    GetCount() => this.rows.Length
    Add(options, name, description) => this.rows.Push({on: options = "Check", name: name, about: description})
    GetNext(after, *) {
        Loop this.rows.Length - after
            if this.rows[after + A_Index].on
                return after + A_Index
        return 0
    }
    Modify(i, options) {
        this.rows[i].on := (options = "Check")
        this.gui.El(this.id "_" i).checked := this.rows[i].on
    }
    Opt(options) {
        if (options != "+Redraw")
            return
        html := ""
        for i, r in this.rows
            html .= '<label class="check rx-item"><input type="checkbox" id="' this.id "_" i '"' (r.on ? " checked" : "")
                . '><span class="box"></span><span class="rx-name">' HtmlEscape(r.name)
                . '</span><span class="rx-about" title="' HtmlEscape(r.about) '">' HtmlEscape(r.about) '</span></label>'
        this.gui.Html(this.id, html = "" ? '<div class="rx-none">' this.emptyText '</div>' : html)
    }
}

; ---------------------------- WINDOW -----------------------------------------

class ModernRowEditor extends RowEditor {
    Build() {
        MonitorGetWorkArea(, , &top, , &bottom)
        room := (bottom - top) * 96 // A_ScreenDPI - 20
        g := this.gui := AxGui({Title: "Excel Row Editor", Width: 1240, Height: Max(660, Min(840, room))
            , MinWidth: 1020, MinHeight: 660, Theme: WindowTheme, Icon: "E70F", AutoRestart: false
            , Css: ModernRowEditor.Css})
        g.AddHtml("vrx", ModernRowEditor.Page)

        for name, id in Map("fileText", "rxFile", "rowText", "rxRow", "posText", "rxPos", "statusCtl", "rxStatus")
            this.%name% := PageText(g, id)
        this.sheetCtl := PageSheets(g, "rxSheet")
        this.beginCtl := PageBox(g, "rxBegin", true), this.endCtl := PageBox(g, "rxEnd", true)
        this.commentsCtl := PageBox(g, "rxComments"), this.extraCtl := PageBox(g, "rxExtra")
        this.prevBtn := AxGui.Control(g, "rxPrev", "Button"), this.nextBtn := AxGui.Control(g, "rxNext", "Button")
        this.add := {edit: PageBox(g, "rxAdd"), list: PageList(g, "rxAddList", "No MAC addresses in the comments")}
        this.rem := {edit: PageBox(g, "rxRem"), list: PageList(g, "rxRemList", "No MAC addresses in the comments")}
        this.add.other := this.rem, this.rem.other := this.add
        this.codes := {edit: PageBox(g, "rxCodes"), search: PageBox(g, "rxSearch")
            , list: PageList(g, "rxCodesList", "No codes found"), shown: []}

        ; In the order of RowEditor.Build. src: the name of the box in FindSources.
        this.fields := [
            {name: "Account number", ctl: PageBox(g, "rxAccount"), kind: "id", src: "account"},
            {name: "Tech ID", ctl: PageBox(g, "rxTech"), kind: "id", src: "tech"},
            {name: "Start time", ctl: PageBox(g, "rxStart"), kind: "time", src: "start"},
            {name: "Stop time", ctl: PageBox(g, "rxStop"), kind: "time", src: "stop"},
            {name: "MACs to add", ctl: this.add.edit, kind: "text", wrap: true, src: "add"},
            {name: "MACs to remove", ctl: this.rem.edit, kind: "text", wrap: true, src: "rem"},
            {name: "Full comments", ctl: this.commentsCtl, kind: "text"},
            {name: "Codes", ctl: this.codes.edit, kind: "text", wrap: true, col: CodesColumn, src: "codes"},
            {name: "Refer to bury", ctl: PageCheck(g, "rxBury"), kind: "check", col: BuryColumn},
            {name: "Refer to Maint", ctl: PageCheck(g, "rxMaint"), kind: "check", col: MaintColumn},
            {name: "Additional comments", ctl: this.extraCtl, kind: "text", col: ExtraColumn, src: "extra"},
            {name: "Not Done", ctl: PageCheck(g, "rxNotDone"), kind: "check", col: NotDoneColumn}
        ]
        for i, f in this.fields {
            if (i <= 7)
                f.col := FirstColumn + i - 1
            f.loaded := "", f.yellow := false
        }

        for id, action in Map("rxOpen", (*) => this.OpenOther(), "rxRange", (*) => this.SetRange()
            , "rxPrev", (*) => this.Go(-1), "rxNext", (*) => this.Go(1)
            , "rxUndo", (*) => this.ShowRow(this.row), "rxSave", (*) => this.SaveRow(true)
            , "rxSaveNext", (*) => this.SaveAndNext())
            g.On("click", id, action)
        for id in ["rxBury", "rxMaint", "rxNotDone"]
            g.OnValue(id, (*) => this.BoxChanged())
        g.OnValue("rxSheet", (*) => SetTimer(() => this.ChangeSheet(), -1))
        g.On("click", "rxPing", (el, *) => this.PageEvent(el.getAttribute("data-what"), el.getAttribute("data-id")))
        g.OnBeforeClose((*) => !this.MayClose())
        g.Show()
        g.WaitReady()
        script := g.Doc.createElement("script")
        script.text := ModernRowEditor.Script
        g.Doc.body.appendChild(script)
        this.FilterCodes()
    }

    ShowWindow() => this.gui.Show()

    ; Typing, a checkbox in a list, or Enter in a one-line box; see Script.
    PageEvent(what, id) {
        if (what = "enter") {
            if (id = "rxBegin" || id = "rxEnd")
                SetTimer(() => this.SetRange(), -1)
            else if (id != "rxSearch")   ; Enter after a search must not save the row
                SetTimer(() => this.SaveAndNext(), -1)
        } else if (what = "check") {
            part := StrSplit(id, "_"), item := Integer(part[2])
            for p in [this.add, this.rem, this.codes]
                if (p.list.id = part[1] && item <= p.list.rows.Length) {
                    p.list.rows[item].on := this.gui.El(id).checked ? true : false
                    (p = this.codes) ? this.CodeChecked(item) : this.MacChecked(p, item)
                }
        } else if (id = "rxSearch")
            this.FilterCodes()
        else if (id != "rxBegin" && id != "rxEnd") {
            this.BoxChanged()
            if (id = "rxComments")
                SetTimer(this.refreshLater, -300)
        }
    }

    BoxChanged() {
        super.BoxChanged()
        this.gui.Dirty := this.Changed().Length > 0
        this.Highlight()
    }

    MarkEmpty(f, empty) => AxWindow._SetClass(this.gui.El(f.ctl.id), "rx-missing", empty)

    Highlight() {
        boxes := {}
        for f in this.fields
            if f.HasOwnProp("src")
                boxes.%f.src% := f.ctl.Value
        text := this.commentsCtl.Value
        this.gui.Html("rxBack", MarkedHtml(text, FindSources(text, boxes)))
        this.gui.El("rxBack").scrollTop := this.gui.El("rxComments").scrollTop
    }

    FocusedBox() => ""                   ; Enter is handled in PageEvent

    ; Returns the name of the button, as MsgBox does.
    Ask(text, options) {
        if InStr(options, "YesNoCancel")
            labels := ["Save", "Don't save", "Cancel"], names := ["Yes", "No", "Cancel"]
        else if InStr(options, "YesNo")
            labels := ["Close anyway", "Cancel"], names := ["Yes", "No"]
        else
            labels := ["Replace", "Cancel"], names := ["OK", "Cancel"]
        answer := this.gui.Dialog(text, "Excel Row Editor", labels, {Kind: "warning"}).Button
        for i, label in labels
            if (label = answer)
                return names[i]
        return names[names.Length]
    }

    Warn(text) => this.gui.Dialog(text, "Excel Row Editor", ["OK"], {Kind: "warning"})

    ; ----- The page -----

    static Field(id, src, label) => '<div class="rx-field"><label class="rx-label" for="' id '"><i class="dot s-' src '"></i>'
        . label '</label><div class="textbox"><input type="text" id="' id '" data-src="' src '"></div></div>'

    static Area(id, src) => '<div class="textbox"><textarea id="' id '" data-src="' src '"></textarea></div>'

    static MacPanel(cls, id, src, label) => '<div class="rx-panel ' cls '"><label class="rx-label" for="' id '"><i class="dot s-'
        . src '"></i>' label '</label>' ModernRowEditor.Area(id, src)
        . '<div class="rx-hint">Found in the comments - check to add</div><div class="rx-list" id="' id 'List"></div></div>'

    static Page => '
        (
        <div class="rx-top">
          <ax-button id="rxOpen" icon="E8E5">Open file</ax-button>
          <span id="rxFile" class="rx-file"></span>
          <span class="rx-side">Sheet</span><ax-dropdown id="rxSheet" options="" width="190"></ax-dropdown>
        </div>
        <div class="rx-nav">
          <span id="rxRow" class="rx-row"></span><span id="rxPos" class="rx-pos"></span>
          <span class="rx-side">Rows</span>
          <div class="textbox rx-num"><input type="text" id="rxBegin"></div><span class="rx-to">to</span>
          <div class="textbox rx-num"><input type="text" id="rxEnd"></div>
          <ax-button id="rxRange">Set range</ax-button>
          <span class="rx-gap"></span>
          <ax-button id="rxPrev">&lt; Previous</ax-button><ax-button id="rxNext">Next &gt;</ax-button>
        </div>
        <div class="rx-comments">
          <label class="rx-label" for="rxComments">Full comments</label>
          <div class="rx-stack textbox"><div id="rxBack"></div><textarea id="rxComments"></textarea></div>
        </div>
        <div class="rx-fields">
        )'
        . ModernRowEditor.Field("rxAccount", "account", "Account number") ModernRowEditor.Field("rxTech", "tech", "Tech ID")
        . ModernRowEditor.Field("rxStart", "start", "Start time") ModernRowEditor.Field("rxStop", "stop", "Stop time")
        . '
        (
          <div class="rx-checks"><ax-check id="rxBury">Refer to bury</ax-check><ax-check id="rxMaint">Refer to Maint</ax-check>
          <ax-check id="rxNotDone">Not Done</ax-check></div>
        </div>
        <div class="rx-panels">
        )'
        . ModernRowEditor.MacPanel("p1", "rxAdd", "add", "MACs to add") ModernRowEditor.MacPanel("p2", "rxRem", "rem", "MACs to remove")
        . '<div class="rx-panel p3"><label class="rx-label" for="rxCodes"><i class="dot s-codes"></i>Codes</label>'
        . '<ax-search id="rxSearch" placeholder="Search code or description"></ax-search>'
        . '<div class="rx-list" id="rxCodesList"></div>' ModernRowEditor.Area("rxCodes", "codes") '</div>'
        . '<div class="rx-extra"><label class="rx-label" for="rxExtra"><i class="dot s-extra"></i>Additional comments</label>'
        . ModernRowEditor.Area("rxExtra", "extra") '</div></div>'
        . '
        (
        <div class="rx-bottom">
          <span id="rxStatus" class="rx-status"></span>
          <ax-button id="rxUndo">Undo changes</ax-button><ax-button id="rxSave">Save row</ax-button>
          <ax-button id="rxSaveNext" kind="accent">Save &amp; next &gt;</ax-button>
        </div>
        <span id="rxPing"></span>
        )'

    ; #rxBack lies under the comments box with the same text, invisible, and the
    ; colored marks. It must have the same font, padding and border as the box.
    static Css => ModernRowEditor.Colors() '
        (
        #content { padding: 0 !important; margin: 0 !important; overflow: hidden !important; position: relative; }
        #content > .ax-line { position: static; margin: 0; }
        #rx { position: absolute; left: 18px; right: 18px; top: 6px; bottom: 14px; }
        .rx-top, .rx-nav, .rx-fields, .rx-bottom { display: flex; align-items: center; position: absolute; left: 0; right: 0; }
        .rx-top { top: 0; height: 32px; z-index: 5; } .rx-nav { top: 42px; height: 36px; }
        .rx-top .btn, .rx-nav .btn, .rx-bottom .btn { flex: none; white-space: nowrap; margin: 0 0 0 8px; }
        .rx-top .btn { margin: 0; }
        .rx-file { flex: 1 1 0%; min-width: 0; margin: 0 16px 0 12px; opacity: .7; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
        .rx-side { flex: none; margin-right: 10px; opacity: .7; }
        .rx-row { flex: none; font-size: 24px; font-weight: 600; margin-right: 14px; }
        .rx-pos { flex: none; opacity: .7; margin-right: 36px; } .rx-gap { flex: 1 1 0%; }
        .rx-num { flex: none; width: 76px; } .rx-to { flex: none; margin: 0 8px; opacity: .7; }
        .rx-label { display: block; height: 22px; line-height: 18px; font-size: 13px; font-weight: 600; white-space: nowrap; }
        .dot { display: inline-block; width: 10px; height: 10px; border-radius: 5px; margin-right: 7px; }

        .rx-comments { position: absolute; left: 0; right: 0; top: 90px; bottom: calc(53% + 68px); }
        .rx-stack { position: absolute; left: 0; right: 0; top: 22px; bottom: 0; }
        #rxBack, .rx-stack #rxComments { position: absolute; left: 0; top: 0; width: 100%; height: 100%; box-sizing: border-box;
            margin: 0; padding: 8px 12px; border: 1px solid rgba(128,128,128,.4); border-radius: 6px; font: 15px/23px "Segoe UI", sans-serif;
            letter-spacing: normal; white-space: pre-wrap; word-wrap: break-word; overflow-x: hidden; overflow-y: auto; transition: none; }
        #rxBack { color: transparent; border-color: transparent; background: rgba(255,255,255,.05); -ms-user-select: none; user-select: none; }
        body.theme-light #rxBack { background: #fff; }
        .rx-stack #rxComments { background: transparent !important; }
        #rxBack mark { color: transparent; border-radius: 3px; }

        .rx-fields { bottom: 53%; height: 58px; align-items: flex-end; }
        .rx-field { flex: 1 1 0%; margin-right: 14px; min-width: 0; }
        .rx-checks { flex: none; height: 32px; white-space: nowrap; }
        .rx-checks .check { display: inline-flex; align-items: center; height: 32px; margin: 0 0 0 14px; }

        .rx-panels { position: absolute; left: 0; right: 0; top: 47%; margin-top: 14px; bottom: 46px; }
        .rx-panel { position: absolute; top: 0; bottom: 84px; width: 32.4%; }
        .rx-panel.p1 { left: 0; } .rx-panel.p2 { left: 33.8%; } .rx-panel.p3 { right: 0; bottom: 0; }
        .rx-panel .textbox { position: absolute; left: 0; right: 0; top: 22px; height: 68px; }
        .rx-panel.p3 .textbox { top: auto; bottom: 0; }
        .rx-panel .searchbox { position: absolute; left: 0; right: 0; top: 22px; }
        .rx-hint { position: absolute; top: 96px; font-size: 12px; opacity: .65; }
        .rx-list { position: absolute; left: 0; right: 0; top: 116px; bottom: 0; overflow-y: auto; overflow-x: hidden;
            border-radius: 6px; border: 1px solid rgba(128,128,128,.25); background: rgba(128,128,128,.06); }
        .p3 .rx-list { top: 60px; bottom: 76px; }
        .rx-extra { position: absolute; left: 0; width: 66.2%; bottom: 0; height: 74px; }
        .rx-extra .textbox { position: absolute; left: 0; right: 0; top: 22px; bottom: 0; }
        #rx textarea { height: 100% !important; box-sizing: border-box; }
        .check.rx-item { display: flex; align-items: center; height: 30px; margin: 0; padding: 0 10px; }
        .rx-item:hover { background: rgba(128,128,128,.14); }
        /* checkboxes: a thin box and a tick, both in the accent color when checked */
        #rx .check .box { flex: none; position: relative; box-sizing: border-box; width: 16px; height: 16px;
            border: 1.5px solid #8a8a8a; border-radius: 3px; background: transparent; }
        #rx .check:hover .box { border-color: #4cc2ff; }
        #rx .check input:checked + .box { border-color: #4cc2ff; background: transparent; }
        #rx .check input:checked + .box:before { content: ""; position: absolute; box-sizing: content-box; left: 4px; top: 0;
            width: 4px; height: 8px; border: solid #4cc2ff; border-width: 0 2px 2px 0; transform: rotate(45deg); }
        body.theme-light #rx .check:hover .box, body.theme-light #rx .check input:checked + .box,
        body.theme-light #rx .check input:checked + .box:before { border-color: #0067c0; }
        .rx-name { flex: none; min-width: 72px; margin: 0 12px 0 9px; font-family: Consolas, monospace; font-size: 13px; }
        .rx-about { flex: 1 1 0%; min-width: 0; font-size: 12px; opacity: .7; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
        .rx-none { padding: 10px 12px; font-size: 12px; opacity: .6; }
        #rx .textbox .rx-missing { background: rgba(255,185,0,.13); border-color: rgba(255,185,0,.55); }
        body.theme-light #rx .textbox .rx-missing { background: #fff6d6; border-color: #e2b84a; }
        .rx-stack #rxComments.rx-missing { background: rgba(255,185,0,.13) !important; }

        .rx-bottom { bottom: 0; height: 32px; }
        .rx-status { flex: 1 1 0%; min-width: 0; opacity: .8; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
        )'

    ; A color for each box: its dot, its highlight, and the stronger highlight while
    ; the cursor is in the box. A MAC that is in neither box gets a dashed line.
    static Colors() {
        css := "#rxBack mark.s-mac { background: transparent; border-bottom: 1px dashed #999; }"
        for src, rgb in Map("account", "59,142,255", "tech", "176,112,255", "start", "0,190,200", "stop", "255,140,40"
            , "add", "60,190,80", "rem", "240,75,75", "codes", "225,190,0", "extra", "255,105,185")
            css .= ".dot.s-" src " { background: rgb(" rgb "); }"
                . "#rxBack mark.s-" src " { background: rgba(" rgb ",.33); box-shadow: inset 0 -2px 0 rgb(" rgb "); }"
                . "#rxBack.on-" src " mark.s-" src " { background: rgba(" rgb ",.62); box-shadow: 0 0 0 2px rgb(" rgb "); }"
        return css
    }

    ; Tells PageEvent what happens in the page, by a click on a hidden element. Keeps
    ; the highlights in line with the comments, and shows those of the box you are in.
    static Script := '
        (
        (function () {
            var d = document, ping = d.getElementById("rxPing");
            var back = d.getElementById("rxBack"), box = d.getElementById("rxComments");
            function tell(what, id) {
                ping.setAttribute("data-what", what); ping.setAttribute("data-id", id); ping.click();
            }
            d.addEventListener("input", function (e) {
                var t = e.target, own = t.id && t.id.indexOf("rx") === 0;
                if (own && (t.tagName === "TEXTAREA" || t.type === "text")) { tell("input", t.id); }
            }, true);
            d.addEventListener("change", function (e) {
                if (/^rx\w+List_\d+$/.test(e.target.id)) { tell("check", e.target.id); }
            }, true);
            d.addEventListener("keydown", function (e) {
                var t = e.target;
                if (e.keyCode === 13 && t.type === "text" && /^rx/.test(t.id || "")) { e.preventDefault(); tell("enter", t.id); }
            }, true);
            box.addEventListener("scroll", function () { back.scrollTop = box.scrollTop; });
            d.addEventListener("focus", function (e) {
                var src = e.target.getAttribute ? e.target.getAttribute("data-src") : "";
                back.className = src ? "on-" + src : "";
                var m = src ? back.querySelector("mark.s-" + src) : null;
                if (!m) { return; }
                var y = m.offsetTop;
                if (y < box.scrollTop || y + 30 > box.scrollTop + box.clientHeight) { box.scrollTop = Math.max(0, y - 40); }
                back.scrollTop = box.scrollTop;
            }, true);
        })();
        )'
}
