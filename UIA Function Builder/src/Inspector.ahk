#Requires AutoHotkey v2.0

; =============================================================================
;  Pointing at an element: with the mouse (Picker), or in the tree of a window
;  (Inspector). Both hand the element to a callback. Suggest finds out how a
;  step can find it again.
; =============================================================================

class Picker {
    static Active := false

    ; done(el): the element that was picked, or 0. With windows it picks whole
    ; windows and hands over the number of the window instead.
    static Start(done, windows := false) {
        if this.Active
            return
        this.Windows := windows, this.Hwnd := 0
        this.Active := true, this.Done := done, this.El := 0, this.Seen := "", this.Busy := false
        this.Take := (*) => this.Stop(true), this.Leave := (*) => this.Stop(false)
        Hotkey("~*LCtrl", this.Take, "On"), Hotkey("*Escape", this.Leave, "On")
        this.Timer := ObjBindMethod(this, "Look")
        SetTimer(this.Timer, 120)
    }

    static Look() {
        if (this.Busy || !this.Active)
            return
        this.Busy := true
        try {
            if this.Windows {
                MouseGetPos(, , &hwnd)
                el := UIA.ElementFromHandle(hwnd), seen := hwnd
            } else {
                el := UIA.SmallestElementFromPoint(), r := el.BoundingRectangle
                seen := r.l "," r.t "," r.r "," r.b
                try seen .= el.RuntimeId
            }
            if this.Active {
                if (seen != this.Seen) {
                    this.Clear()
                    this.Seen := seen, this.El := el, this.Hwnd := this.Windows ? hwnd : 0
                    el.Highlight(0)
                }
                ToolTip(UiaKit.Name(el) "`nCtrl: take this " (this.Windows ? "window" : "element") "    Esc: cancel")
            }
        }
        this.Busy := false
    }

    static Clear() {
        if this.El
            try this.El.Highlight("clear")
    }

    static Stop(take) {
        if !this.Active
            return
        this.Active := false
        SetTimer(this.Timer, 0)
        Hotkey("~*LCtrl", "Off"), Hotkey("*Escape", "Off")
        ToolTip(), this.Clear()
        el := !take ? 0 : this.Windows ? this.Hwnd : this.El, this.El := 0
        this.Done.Call(el)
    }
}

; ---------------------------- HOW TO FIND IT AGAIN ---------------------------

; The windows of other programs: [{hwnd, text}].
OpenWindows() {
    own := ProcessExist(), out := []
    for hwnd in WinGetList()
        try {
            title := WinGetTitle(hwnd)
            if (title != "" && WinGetPID(hwnd) != own)
                out.Push({hwnd: hwnd, text: title "  -  " WinGetProcessName(hwnd)})
        }
    return out
}

; Titles that find a window again, the best first: [{title, text}].
SuggestTitles(hwnd) {
    out := [], many := []
    for title in TitleTries(WinGetTitle(hwnd), WinGetClass(hwnd), WinGetProcessName(hwnd)) {
        n := UiaKit._WinList(title, "contains").Length
        (n = 1 ? out : many).Push({title: title, text: title (n = 1 ? "" : "  (" n " windows)")})
    }
    out.Push(many*)
    return out
}

; Titles often change with the document, and the class of some kinds of programs
; is another one every time they start. Store apps all share one class and exe.
TitleTries(title, class, exe) {
    title := StrReplace(title, "``", "````"), byTitle := [], byClass := []
    if (title != "")
        byTitle.Push(title " ahk_exe " exe, title)
    if (exe = "ApplicationFrameHost.exe" && title != "")
        return byTitle
    if !(class ~= "i)^(HwndWrapper|Afx:|ATL:|WindowsForms)")
        byClass.Push("ahk_class " class " ahk_exe " exe)
    byClass.Push("ahk_exe " exe)
    first := class = "#32770" ? byTitle : byClass, last := class = "#32770" ? byClass : byTitle
    first.Push(last*)
    return first
}

; Ways to find el inside root, the best first: [{sel, text, count}].
SuggestSelectors(root, el) {
    p := {}
    for name in ["Name", "AutomationId", "ClassName"]
        try p.%name% := el.%name%
        catch
            p.%name% := ""
    type := UiaKit.TypeName(el.Type)
    tries := SelectorTries(type, p.Name, p.AutomationId, p.ClassName)
    good := [], rest := []
    for rows in tries {
        sel := NewSelector("props"), sel.rows := rows
        found := UiaBy.Props(root, Cond.Value(Cond.FromRows(rows), Map())).All(), at := 0
        for other in found
            if SameElement(other, el) {
                at := A_Index
                break
            }
        if !at
            continue
        sel.index := at
        item := {sel: sel, count: found.Length, text: RowsText(rows) (found.Length = 1 ? "" : "  (number " at " of " found.Length ")")}
        (found.Length = 1 ? good : rest).Push(item)
        if (good.Length = 3)
            break
    }
    for item in UiaKit._Sort(rest, (r) => r.count)
        good.Push(item)
    try {
        path := NumericPath(root, el)
        if (path != "")
            sel := NewSelector("path"), sel.f.path := path, good.Push({sel: sel, count: 1, text: "Number path " path})
    }
    return good
}

; An AutomationId that is only digits is often a new one every time.
SelectorTries(type, name, id, class) {
    row(p, v) => {p: p, op: "is", v: v, cs: 1}
    t := row("Type", type), out := []
    useName := name != "" && StrLen(name) <= 100 && !(name ~= "[\r\n{}]")
    if (id != "" && !(id ~= "^\d+$") && !(id ~= "[{}]"))
        out.Push([t, row("AutomationId", id)])
    if useName
        out.Push([t, row("Name", name)])
    if (useName && id != "" && !(id ~= "[{}]"))
        out.Push([t, row("Name", name), row("AutomationId", id)])
    if (id ~= "^\d+$")
        out.Push([t, row("AutomationId", id)])
    if (class != "" && !(class ~= "[{}]")) {
        if useName
            out.Push([t, row("Name", name), row("ClassName", class)])
        out.Push([t, row("ClassName", class)])
    }
    out.Push([t])
    return out
}

RowsText(rows) {
    out := ""
    for r in rows
        out .= (A_Index = 1 ? "" : ", ") (r.p = "Type" ? r.v : r.p ' "' UiaKit._Short(r.v, 40) '"')
    return out
}

SameElement(a, b) {
    try
        return UIA.CompareElements(a, b)
    return false
}

; From el up to root: [child of root, ..., el], or 0 when el is not inside it.
PathDown(root, el) {
    chain := []
    loop 200 {
        if SameElement(el, root)
            return chain
        chain.InsertAt(1, el)
        try el := el.Parent
        catch
            return 0
    }
    return 0
}

NumericPath(root, el) {
    if !(chain := PathDown(root, el))
        return ""
    out := "", at := root
    for step in chain {
        n := 0
        for kid in at.Children
            if SameElement(kid, step) {
                n := A_Index
                break
            }
        if !n
            return ""
        out .= (A_Index = 1 ? "" : ",") n, at := step
    }
    return out
}

; ---------------------------- THE TREE OF A WINDOW ---------------------------

class Inspector {
    ; done(el): the element that was chosen. owner: the Gui it belongs to.
    __New(owner, done, root := 0, el := 0) {
        this.done := done, this.els := Map(), this.loaded := Map(), this.shown := 0
        g := this.gui := Gui("+Resize +MinSize640x420 +Owner" owner.Hwnd, "Look in the tree")
        g.SetFont("s9", "Segoe UI"), g.MarginX := g.MarginY := 10
        g.AddText("xm ym+4 w50", "Window")
        this.wins := g.AddDropDownList("x+4 yp-4 w560")
        g.AddButton("x+6 yp-1 w70", "Reload").OnEvent("Click", (*) => this.ListWindows())
        g.AddButton("x+6 yp w150", "Pick with the mouse").OnEvent("Click", (*) => this.Pick())
        g.AddText("xm y+10 w50", "Text")
        this.find := g.AddEdit("x+4 yp-4 w300")
        g.AddButton("x+6 yp-1 w100 Default", "Find in tree").OnEvent("Click", (*) => this.FindText())
        this.tree := g.AddTreeView("xm y+10 w430 h440")
        this.props := g.AddListView("x+10 yp w440 h440 Grid -Multi", ["Property", "Value"])
        this.props.ModifyCol(1, 170), this.props.ModifyCol(2, 245)
        this.useBtn := g.AddButton("xm y+10 w160", "Use this element")
        this.markBtn := g.AddButton("x+6 yp w100", "Show it")
        this.path := g.AddButton("x+6 yp w140", "Copy number path")
        this.info := g.AddText("x+10 yp+5 w440", "Double-click a property to copy it.")
        this.wins.OnEvent("Change", (*) => this.OpenWindow())
        this.tree.OnEvent("ItemExpand", (ctl, id, open) => open ? this.Load(id) : 0)
        this.tree.OnEvent("ItemSelect", (ctl, id) => this.ShowProps(id))
        this.tree.OnEvent("DoubleClick", (*) => this.Use())
        this.props.OnEvent("DoubleClick", (ctl, row) => row && this.Copy(ctl.GetText(row, 2)))
        this.useBtn.OnEvent("Click", (*) => this.Use())
        this.markBtn.OnEvent("Click", (*) => this.Mark())
        this.path.OnEvent("Click", (*) => this.CopyPath())
        g.OnEvent("Close", (*) => this.Close()), g.OnEvent("Escape", (*) => this.Close())
        g.OnEvent("Size", ObjBindMethod(this, "Size"))
        this.ListWindows()
        g.Show()
        if root
            this.Open(root, el)
    }

    Size(g, state, w, h) {
        if (state = -1)
            return
        half := (w - 30) // 2, top := 76, tall := h - top - 50
        this.tree.Move(10, top, half, tall), this.props.Move(20 + half, top, half, tall)
        this.props.ModifyCol(2, half - 195)
        for ctl in [this.useBtn, this.markBtn, this.path]
            ctl.Move(, h - 38)
        this.info.Move(, h - 33)
    }

    Close() {
        this.Unmark()
        this.gui.Destroy(), this.closed := true
    }

    ListWindows() {
        names := [], this.hwnds := []
        for win in OpenWindows()
            names.Push(win.text), this.hwnds.Push(win.hwnd)
        this.wins.Delete(), this.wins.Add(names)
    }

    OpenWindow() {
        try this.Open(UIA.ElementFromHandle(this.hwnds[this.wins.Value]))
        catch Error as err
            this.info.Value := err.Message
    }

    Open(root, el := 0) {
        this.root := root
        this.tree.Delete(), this.els := Map(), this.loaded := Map()
        id := this.AddNode(root, 0)
        this.Load(id), this.tree.Modify(id, "Expand Select")
        if el
            this.Reveal(el)
    }

    AddNode(el, parent) {
        id := this.tree.Add(UiaKit.Name(el), parent)
        this.els[id] := el
        has := 0
        try has := UIA.TreeWalkerTrue.TryGetFirstChildElement(el)
        if has
            this.tree.Add("...", id)      ; makes the plus sign; real ones come when it opens
        return id
    }

    Load(id) {
        if (this.loaded.Has(id) || !this.els.Has(id))
            return
        this.loaded[id] := true
        this.tree.Opt("-Redraw")
        if (kid := this.tree.GetChild(id))
            this.tree.Delete(kid)
        try
            for el in this.els[id].Children
                this.AddNode(el, id)
        this.tree.Opt("+Redraw")
    }

    ; Opens the tree down to an element.
    Reveal(el) {
        if !(chain := PathDown(this.root, el))
            return this.info.Value := "That element is not in this window."
        id := this.tree.GetNext()
        for step in chain {
            this.Load(id), kid := this.tree.GetChild(id), next := 0
            while kid {
                if SameElement(this.els[kid], step) {
                    next := kid
                    break
                }
                kid := this.tree.GetNext(kid)
            }
            if !next
                break
            id := next
        }
        this.tree.Modify(id, "Select Vis")
    }

    FindText() {
        if !this.HasOwnProp("root") || (this.find.Value = "")
            return
        if (el := UiaBy.Text(this.root, this.find.Value).First())
            this.Reveal(el)
        else
            this.info.Value := "No element shows that text."
    }

    Selected() => (id := this.tree.GetSelection()) && this.els.Has(id) ? this.els[id] : 0

    ShowProps(id) {
        this.props.Delete()
        if !this.els.Has(id)
            return
        el := this.els[id]
        this.props.Opt("-Redraw")
        can := ""
        try
            for name in UiaKit.Patterns(el)
                can .= (A_Index = 1 ? "" : ", ") name
        this.props.Add(, "Text", UiaKit.TextOf(el)), this.props.Add(, "Supports", can)
        for name in Catalog.PropNames() {
            if (name ~= "PatternAvailable$|Pattern$")
                continue
            value := ""
            try value := UiaKit.PropOf(el, name)
            if (IsObject(value) || String(value) = "")
                continue
            this.props.Add(, name, value)
        }
        this.props.Opt("+Redraw")
        this.Unmark(), this.shown := el
    }

    Unmark() {
        if this.shown
            try this.shown.Highlight("clear")
    }

    Mark() {
        if (el := this.Selected())
            el.Highlight(-2000)
    }

    Copy(text) => (A_Clipboard := text, this.info.Value := "Copied: " UiaKit._Short(text))

    CopyPath() {
        if (el := this.Selected())
            this.Copy(NumericPath(this.root, el))
    }

    Pick() {
        this.gui.Hide()
        Picker.Start((el) => this.Picked(el))
    }

    Picked(el) {
        this.gui.Show()
        if !el
            return
        try this.Open(UIA.ElementFromHandle(el.WinId), el)
        catch Error as err
            this.info.Value := err.Message
    }

    Use() {
        if !(el := this.Selected())
            return
        this.Close(), this.done.Call(el)
    }
}
