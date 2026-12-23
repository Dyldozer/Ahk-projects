#Requires AutoHotkey v2.0

; =============================================================================
;  The window to add or change one step: what to do, on which element, where to
;  save the result, and "Try it now".
; =============================================================================

class StepEditor {
    static Fails := ["stop with an error", "go on with the next step", "go to the next round of the loop", "leave the function"]
    static FailIds := ["stop", "continue", "next", "return"]
    static Scopes := ["Descendants", "Children", "Subtree", "Family"]
    static ScopeNames := ["everywhere inside", "only its children", "itself and inside", "itself and its children"]

    ; app: the main window. index: where the step is, or goes when isNew.
    __New(app, step, index, isNew) {
        this.app := app, this.step := CloneDeep(step), this.index := index, this.isNew := isNew
        this.before := []                 ; "Attach to a window" steps a pick needed
        this.quiet := false, this.ways := [], this.others := Map(), this.aim := ""
        this.Build()
        this.FillTree("")
        this.Load()
        this.gui.Show("w900 h690")
        this.tree.Focus()
    }

    ; ---------------------------- THE WINDOW ---------------------------------

    Build() {
        g := this.gui := Gui("+Owner" this.app.gui.Hwnd, this.isNew ? "Add a step" : "Change step " this.index)
        g.SetFont("s9", "Segoe UI"), g.MarginX := g.MarginY := 10
        this.app.gui.Opt("+Disabled")
        g.OnEvent("Close", (*) => this.Close()), g.OnEvent("Escape", (*) => this.Close())

        this.search := g.AddEdit("x10 y10 w260")
        SendMessage(0x1501, 1, StrPtr("Search what to do"), this.search)       ; EM_SETCUEBANNER
        this.search.OnEvent("Change", (*) => this.FillTree(this.search.Value))
        this.tree := g.AddTreeView("x10 y38 w260 h600")
        this.tree.OnEvent("ItemSelect", (ctl, id) => this.ActionChosen(id))

        this.title := g.AddText("x285 y10 w605 h20"), this.title.SetFont("s11 bold")
        this.help := g.AddText("x285 y32 w605 h32 c606060")
        this.args := this.Pool(g, 285, 68, 4)

        this.box := g.AddGroupBox("x285 y206 w605 h272", "Element")
        this.target := g.AddDropDownList("x297 y226 w100")
        this.target.OnEvent("Change", (*) => this.TargetChosen())
        this.startLabel := g.AddText("x407 y230 w55", "Search in")
        this.start := g.AddComboBox("x464 y226 w120")
        this.byLabel := g.AddText("x596 y230 w45", "Find by")
        this.by := g.AddDropDownList("x642 y226 w236")
        this.by.OnEvent("Change", (*) => this.ByChosen())
        this.BuildProps(g)
        this.fields := this.Pool(g, 297, 258, 3)
        this.indexLabel := g.AddText("x297 y416 w80", "Match number")
        this.matchNo := g.AddEdit("x380 y412 w40")
        this.last := g.AddCheckbox("x430 y416 w70", "the last")
        this.scopeLabel := g.AddText("x510 y416 w40", "Look")
        this.scope := g.AddDropDownList("x545 y412 w150", StepEditor.ScopeNames)
        this.last.OnEvent("Click", (*) => this.matchNo.Enabled := !this.last.Value)
        this.pickBtn := g.AddButton("x297 y444 w140 h26", "Pick with the mouse")
        this.look := g.AddButton("x441 y444 w120 h26", "Look in the tree...")
        this.show := g.AddButton("x565 y444 w60 h26", "Show")
        this.way := g.AddDropDownList("x629 y445 w250")
        this.pickBtn.OnEvent("Click", (*) => this.Pick())
        this.look.OnEvent("Click", (*) => this.aim = "window" ? this.WindowMenu() : this.OpenTree())
        this.show.OnEvent("Click", (*) => this.ShowMatches())
        this.way.OnEvent("Change", (*) => this.WayChosen())

        this.outLabel := g.AddText("x285 y492 w60", "Save to")
        this.out := g.AddComboBox("x345 y488 w130")
        this.waitLabel := g.AddText("x490 y492 w110", "Wait up to (ms)")
        this.wait := g.AddEdit("x585 y488 w70")
        this.waitHint := g.AddText("x660 y492 w230 c606060", "0: look once   -1: wait forever")
        this.failLabel := g.AddText("x285 y522 w60", "If it fails")
        this.fail := g.AddDropDownList("x345 y518 w200", StepEditor.Fails)
        g.AddText("x560 y522 w35", "Note")
        this.note := g.AddEdit("x597 y518 w293")

        this.tryBtn := g.AddButton("x285 y552 w130 h32", "Try it now  (F5)"), this.tryBtn.SetFont("bold")
        this.tryBtn.OnEvent("Click", (*) => this.Try())
        this.stop := g.AddButton("x285 y588 w130 h26 Disabled", "Stop")
        this.stop.OnEvent("Click", (*) => UiaKit.StopNow := true)
        this.result := g.AddEdit("x425 y552 w465 h86 ReadOnly -Wrap +VScroll +HScroll")
        this.ok := g.AddButton("x690 y650 w97 h28 Default", this.isNew ? "Add" : "OK")
        this.ok.OnEvent("Click", (*) => this.Save())
        g.AddButton("x793 y650 w97 h28", "Cancel").OnEvent("Click", (*) => this.Close())
    }

    ; Boxes for the parts that differ from step to step. Each row has one of every
    ; kind and shows the one it needs.
    Pool(g, x, y, count) {
        pool := {x: x, y: y, rows: [], used: []}
        loop count {
            row := {label: g.AddText("x" x " y" y " w215 Hidden")}
            row.edit := g.AddEdit("x" x " y" y " w370 r1 -Multi Hidden")
            row.memo := g.AddEdit("x" x " y" y " w370 h40 Multi WantTab T16 Hidden -Wrap +HScroll")
            row.list := g.AddDropDownList("x" x " y" y " w370 Hidden")
            row.combo := g.AddComboBox("x" x " y" y " w370 Hidden")
            pool.rows.Push(row)
        }
        return pool
    }

    ShowPool(pool, specs, values, room) {
        for row in pool.rows
            for name in ["label", "edit", "memo", "list", "combo"]
                row.%name%.Visible := false
        pool.used := [], y := pool.y, memos := 0
        for a in specs
            memos += a.type ~= "^(conds|list|code)$" ? 1 : 0
        single := (specs.Length - memos) * 32
        for a in specs {
            if (a.type = "self")
                continue
            row := pool.rows[pool.used.Length + 1]
            row.label.Text := a.label, row.label.Move(pool.x, y + 4), row.label.Visible := true
            tall := 24, value := String(values.%a.key%)
            switch a.type {
                case "choice":
                    ctl := row.list, ctl.Delete(), ctl.Add(a.choices)
                    try ctl.Text := value
                    catch
                        ctl.Value := 1
                case "prop", "combo", "fn":
                    ctl := row.combo, ctl.Delete()
                    ctl.Add(a.type = "combo" ? a.choices : a.type = "fn" ? this.OtherFunctions() : this.PropList())
                    ctl.Text := value
                case "conds", "list", "code": ctl := row.memo, tall := Max((room - single) // memos - 6, 24), ctl.Value := value
                default: ctl := row.edit, ctl.Value := value
            }
            ctl.Move(pool.x + 220, y, , ctl = row.memo ? tall : unset), ctl.Visible := true
            pool.used.Push({a: a, ctl: ctl})
            y += tall + 8
        }
    }

    ReadPool(pool, into) {
        for u in pool.used
            into.%u.a.key% := (u.ctl.Type = "DDL" || u.ctl.Type = "ComboBox") ? u.ctl.Text : StrReplace(u.ctl.Value, "`r")
    }

    BuildProps(g) {
        this.rowsList := g.AddListView("x297 y256 w582 h92 -Multi Grid NoSortHdr", ["Property", "Is", "Value", "Case"])
        for w in [150, 120, 240, 45]
            this.rowsList.ModifyCol(A_Index, w)
        this.rowsList.OnEvent("ItemSelect", (ctl, row, on) => on && this.RowChosen(row))
        this.rowProp := g.AddComboBox("x297 y354 w150", Catalog.PropNames())
        this.rowOp := g.AddDropDownList("x451 y354 w125", Catalog.RowOps)
        this.rowValue := g.AddComboBox("x580 y354 w205")
        this.rowCase := g.AddCheckbox("x791 y358 w90", "Match case")
        this.rowAdd := g.AddButton("x297 y382 w110 h24", "Add property")
        this.rowDel := g.AddButton("x411 y382 w110 h24", "Remove")
        this.any := g.AddCheckbox("x531 y386 w300", "One of them is enough (otherwise all have to fit)")
        this.rowProp.OnEvent("Change", (*) => (this.ValueChoices(), this.RowEdited()))
        for ctl in [this.rowOp, this.rowValue]
            ctl.OnEvent("Change", (*) => this.RowEdited())
        this.rowCase.OnEvent("Click", (*) => this.RowEdited())
        this.rowAdd.OnEvent("Click", (*) => this.AddRow({p: "Name", op: "is", v: "", cs: 1}))
        this.rowDel.OnEvent("Click", (*) => this.RemoveRow())
        this.propCtls := [this.rowsList, this.rowProp, this.rowOp, this.rowValue, this.rowCase, this.rowAdd, this.rowDel, this.any]
    }

    PropList() {
        list := Catalog.PropNames()
        list.InsertAt(1, "Text")
        return list
    }

    OtherFunctions() {
        out := []
        for fn in this.app.fns
            if (fn != this.app.fn)
                out.Push(fn.name)
        return out
    }

    ; ---------------------------- CHOOSING WHAT TO DO ------------------------

    FillTree(filter) {
        this.quiet := true
        this.tree.Opt("-Redraw"), this.tree.Delete(), this.ids := Map()
        groups := Map(), pick := 0
        for e in Catalog.List {
            if (filter != "" && !this.Fits(e.cat " " e.label " " e.help " " e.m, filter))
                continue
            if !groups.Has(e.cat)
                groups[e.cat] := this.tree.Add(e.cat, , filter = "" ? "" : "Expand")
            id := this.tree.Add(e.label, groups[e.cat]), this.ids[id] := e.id
            if (e.id = this.step.act)
                pick := id
        }
        this.tree.Opt("+Redraw")
        if pick
            this.tree.Modify(pick, "Select Vis")
        this.quiet := false
    }

    Fits(text, filter) {
        for word in StrSplit(Trim(filter), " ")
            if (word != "" && !InStr(text, word))
                return false
        return true
    }

    ActionChosen(id) {
        if (this.quiet || !this.ids.Has(id) || this.ids[id] = this.step.act)
            return
        this.Read()
        old := this.step, new := NewStep(this.ids[id], old.start)
        for k, v in new.args.OwnProps()              ; keep what both have
            if (old.args.HasOwnProp(k) && this.SameKind(old.act, new.act, k))
                new.args.%k% := old.args.%k%
        e := Catalog.Get(new.act)
        if (Catalog.Get(old.act).t = 1 && e.t = 1 && (old.sel.kind != "self" || !this.isNew) && (e.aim = "both" || e.aim = this.aim))
            new.sel := old.sel
        if (Catalog.Get(old.act).t != e.t || (e.aim = "window" && !this.IsWindow(new.start)))
            new.start := this.app.DefaultStart(this.index, e.t)
        if (e.aim = "window" && new.sel.kind = "self" && new.start = "")
            new.sel := NewSelector("window")
        this.ways := [], this.others := Map()
        new.note := old.note, new.fail := old.fail
        if (new.out != "" && Catalog.Get(new.act).kind != "for" && !(Catalog.Get(new.act).args.Length && Catalog.Get(new.act).args[1].type = "self"))
            new.out := this.app.FreeName(new.out)
        this.step := new
        this.Load()
    }

    SameKind(oldAct, newAct, key) {
        a := b := ""
        for x in Catalog.Get(oldAct).args
            if (x.key = key)
                a := x
        for x in Catalog.Get(newAct).args
            if (x.key = key)
                b := x
        return a && b && a.type = b.type && a.label = b.label
    }

    ; ---------------------------- STEP <-> WINDOW ----------------------------

    Load() {
        this.quiet := true
        s := this.step, e := Catalog.Get(s.act)
        this.title.Text := e.label, this.help.Text := e.help
        this.ShowPool(this.args, e.args, s.args, 134)
        this.start.Delete(), this.start.Add(this.app.VarNames(this.index, true)), this.start.Text := s.start
        this.aim := e.t = 1 ? AimOf(s, this.WithBefore()) : Catalog.HasTitle(e) ? "window" : ""
        this.FillTargets()
        this.matchNo.Value := s.sel.index, this.last.Value := s.sel.last, this.matchNo.Enabled := !s.sel.last
        for i, scope in StepEditor.Scopes
            if (scope = s.sel.scope)
                this.scope.Value := i
        this.any.Value := s.sel.any
        this.rowsList.Delete()
        for r in s.sel.rows
            this.rowsList.Add(, r.p, r.op, r.v, r.cs ? "yes" : "no")
        this.ShowTarget()
        this.out.Delete(), this.out.Add(this.app.VarNames(this.index)), this.out.Text := s.out
        hasOut := e.out != ""
        this.outLabel.Visible := this.out.Visible := hasOut
        this.outLabel.Text := e.kind = "for" ? "Each as" : "Save to"
        for ctl in [this.waitLabel, this.wait, this.waitHint]
            ctl.Visible := e.wait != ""
        this.wait.Value := s.wait
        canFail := e.kind = "do" || e.kind = "call"
        this.failLabel.Visible := this.fail.Visible := canFail
        for i, id in StepEditor.FailIds
            if (id = s.fail)
                this.fail.Value := i
        this.note.Value := s.note
        this.quiet := false
        if (s.sel.kind = "props" && s.sel.rows.Length)
            this.rowsList.Modify(1, "Select Focus"), this.RowChosen(1)
        else
            this.RowEmpty()
    }

    ; Shows the parts of the "Element" box that this step and way to find need.
    ShowTarget() {
        e := Catalog.Get(this.step.act), kind := this.step.sel.kind, s := Catalog.Selector(kind)
        element := e.t = 1, props := element && kind = "props", titled := !e.t && this.aim = "window"
        this.box.Visible := e.t > 0 || titled, this.box.Text := e.t = 2 ? "Browser" : titled ? "Window" : "Target"
        needStart := e.t && !(element && s.HasOwnProp("noStart"))
        this.startLabel.Visible := this.start.Visible := needStart
        this.startLabel.Text := e.t = 2 ? "Browser" : this.aim = "window" ? "Window" : "Search in"
        for ctl in [this.target, this.byLabel, this.by]
            ctl.Visible := element
        for ctl in [this.pickBtn, this.look, this.show]
            ctl.Visible := element || titled
        this.way.Visible := (element || titled) && this.ways.Length > 0
        this.look.Text := this.aim = "window" ? "Open windows..." : "Look in the tree..."
        y := this.aim != "window" ? 444 : titled ? 230 : kind = "window" ? 330 : 264
        for ctl in [this.pickBtn, this.look, this.show, this.way]
            ctl.Move(, ctl = this.way ? y + 1 : y)
        for ctl in this.propCtls
            ctl.Visible := props
        numbered := element && s.by = "Props"
        for ctl in [this.indexLabel, this.matchNo, this.last, this.scopeLabel, this.scope]
            ctl.Visible := numbered
        specs := []
        if (element && !props)
            for f in s.fields
                specs.Push(Catalog.Field(f))
        this.ShowPool(this.fields, specs, this.step.sel.f, 150)
        WinRedraw(this.gui)                  ; what was hidden can leave marks on what was moved
    }

    Read() {
        s := this.step, e := Catalog.Get(s.act)
        this.ReadPool(this.args, s.args)
        s.start := Trim(this.start.Text), s.out := e.out = "" ? "" : Trim(this.out.Text)
        s.wait := e.wait = "" ? "" : Trim(this.wait.Value), s.note := this.note.Value
        s.fail := StepEditor.FailIds[this.fail.Value || 1]
        this.ReadSelector()
        return s
    }

    ReadSelector() {
        sel := this.step.sel
        this.ReadPool(this.fields, sel.f)
        sel.index := Trim(this.matchNo.Value) = "" ? 1 : Trim(this.matchNo.Value), sel.last := this.last.Value
        sel.scope := StepEditor.Scopes[this.scope.Value || 1], sel.any := this.any.Value
        sel.rows := []
        loop this.rowsList.GetCount()
            sel.rows.Push({p: this.rowsList.GetText(A_Index, 1), op: this.rowsList.GetText(A_Index, 2)
                , v: this.rowsList.GetText(A_Index, 3), cs: this.rowsList.GetText(A_Index, 4) = "yes"})
    }

    ByChosen() {
        this.ReadSelector()
        old := this.step.sel, new := NewSelector(this.byIds[this.by.Value])
        new.rows := old.rows, new.any := old.any, new.index := old.index, new.scope := old.scope, new.last := old.last
        if (new.kind = "cond" && old.kind = "props" && old.rows.Length)      ; go on with it as text
            try new.f.cond := Cond.Code(Cond.FromRows(old.rows, old.any), Map())
        this.step.sel := new
        this.ShowTarget()
    }

    ; ---- an element or a window

    ; Which of the two this step can work on, and the ways to find that.
    FillTargets() {
        e := Catalog.Get(this.step.act), this.aims := e.aim = "both" ? ["element", "window"] : [e.aim]
        if (e.t = 1 && this.aim != e.aim && e.aim != "both")      ; from a project made before there was a choice
            this.aims.Push(this.aim)
        this.target.Delete()
        for aim in this.aims {
            this.target.Add([aim = "window" ? "A window" : "An element"])
            if (aim = this.aim)
                this.target.Value := A_Index
        }
        this.target.Enabled := this.aims.Length > 1
        this.FillBy()
    }

    FillBy() {
        this.by.Delete(), this.byIds := []
        for sel in Catalog.Selectors {
            if (this.aim = "window" ? !(sel.id = "window" || sel.id = "self") : sel.id = "window")
                continue
            this.by.Add([this.aim = "window" && sel.id = "self" ? "A window kept in a variable" : sel.label])
            this.byIds.Push(sel.id)
            if (sel.id = this.step.sel.kind)
                this.by.Value := this.byIds.Length
        }
    }

    TargetChosen() {
        this.Read()
        this.others[this.aim] := this.step.sel, this.aim := this.aims[this.target.Value], this.ways := []
        if this.others.Has(this.aim)
            this.step.sel := this.others[this.aim]
        else
            this.step.sel := NewSelector(this.aim = "element" ? "props" : this.IsWindow(this.step.start) ? "self" : "window")
        this.FillBy(), this.ShowTarget()
        if (this.step.sel.kind = "props" && !this.step.sel.rows.Length)
            this.rowsList.Delete(), this.RowEmpty()
    }

    IsWindow(name) => IsWindowVar(this.WithBefore(), name)

    ; The function with the "Attach to a window" steps a pick needed.
    WithBefore() {
        fn := this.app.fn.Clone(), fn.steps := fn.steps.Clone()
        fn.steps.Push(this.before*)
        return fn
    }

    ; ---- the table of properties: the boxes under it change the selected row

    AddRow(r) {
        this.rowsList.Modify(0, "-Select")
        this.rowsList.Add("Select Focus Vis", r.p, r.op, r.v, r.cs ? "yes" : "no")
        this.RowChosen(this.rowsList.GetCount())
        this.rowValue.Focus()
    }

    RemoveRow() {
        if (row := this.rowsList.GetNext())
            this.rowsList.Delete(row)
        if (n := this.rowsList.GetCount())
            this.rowsList.Modify(Min(row || 1, n), "Select Focus")
        else
            this.RowEmpty()
    }

    RowEmpty() {
        this.quiet := true
        this.rowProp.Text := "Name", this.rowOp.Value := 1, this.rowCase.Value := 1
        this.ValueChoices(), this.rowValue.Text := ""
        this.quiet := false
    }

    RowChosen(row) {
        was := this.quiet, this.quiet := true
        this.rowProp.Text := this.rowsList.GetText(row, 1)
        this.rowOp.Text := this.rowsList.GetText(row, 2)
        this.ValueChoices(), this.rowValue.Text := this.rowsList.GetText(row, 3)
        this.rowCase.Value := this.rowsList.GetText(row, 4) = "yes"
        this.quiet := was
    }

    RowEdited() {
        if this.quiet
            return
        row := this.rowsList.GetNext()
        if !row {
            this.quiet := true
            row := this.rowsList.Add("Select Focus"), this.quiet := false
        }
        this.rowsList.Modify(row, , this.rowProp.Text, this.rowOp.Text, this.rowValue.Text, this.rowCase.Value ? "yes" : "no")
    }

    ValueChoices() {
        prop := this.rowProp.Text, text := this.rowValue.Text, kind := ""
        try kind := UIA.PropertyVariantType[UIA.Property.%prop%]
        this.rowValue.Delete()
        if (prop = "Type")
            this.rowValue.Add(Catalog.TypeNames())
        else if (kind = 11)
            this.rowValue.Add(["yes", "no"])
        this.rowValue.Text := text
        this.rowCase.Enabled := kind = 8
    }

    ; ---------------------------- POINTING AT AN ELEMENT ---------------------

    Pick() {
        this.Read()
        this.gui.Hide(), this.app.gui.Hide()
        if (this.aim = "window")
            Picker.Start((hwnd) => this.WindowPicked(hwnd, true), true)
        else
            Picker.Start((el) => this.Picked(el, true))
    }

    WindowMenu() {
        list := Menu(), wins := OpenWindows()
        for win in wins
            list.Add(A_Index "  " StrReplace(UiaKit._Short(win.text, 90), "&", "&&"), ((hwnd, *) => this.WindowPicked(hwnd)).Bind(win.hwnd))
        if !wins.Length
            return this.Say("No other window is open.")
        list.Show()
    }

    ; Offers the ways to find a window again, and fills in the best one.
    WindowPicked(hwnd, wasHidden := false) {
        if wasHidden
            this.app.gui.Show("NA"), this.gui.Show()
        if !hwnd
            return
        this.Read()
        try {
            this.ways := [], name := WinGetTitle(hwnd)
            if (Catalog.Get(this.step.act).t = 1 && (kept := this.KeptWindow(hwnd)) != "")
                this.ways.Push({sel: NewSelector("self"), start: kept, text: "the window kept in " kept})
            for t in SuggestTitles(hwnd) {
                sel := NewSelector("window"), sel.f.title := t.title
                this.ways.Push({sel: sel, text: t.text})
            }
            if (this.step.act = "start" && Trim(this.step.args.cmd) = "")
                this.step.args.cmd := WinGetProcessPath(hwnd), this.Load()
        } catch Error as err
            return this.Say("That did not work: " err.Message)
        this.FillWays()
        this.Say('Window "' name '"')
    }

    FillWays() {
        names := []
        for w in this.ways
            names.Push(w.text)
        this.way.Delete(), this.way.Add(names), this.way.Value := 1
        this.WayChosen()
    }

    Picked(el, wasHidden := false) {
        if wasHidden
            this.app.gui.Show("NA"), this.gui.Show()
        if !el
            return
        this.Say("Looking for ways to find " UiaKit.Name(el) " again...")
        try {
            root := this.UseWindowOf(el)
            if SameElement(root, el)
                this.ways := [{sel: NewSelector("self"), text: "the window itself", count: 1}]
            else
                this.ways := SuggestSelectors(root, el)
        } catch Error as err
            return this.Say("That did not work: " err.Message)
        if !this.ways.Length
            return this.Say("No way was found to find this element again. Try 'Look in the tree'.")
        this.FillWays()
        text := UiaKit.Name(el) "`nNow it shows: " UiaKit._Short(UiaKit.TextOf(el), 200)
        if this.before.Length
            text .= "`nA step 'Attach to a window' for " this.before[1].args.title " will be added before this one."
        this.Say(text)
    }

    WayChosen() {
        if !this.way.Value
            return
        this.Read()
        way := this.ways[this.way.Value]
        if (Catalog.Get(this.step.act).t = 1) {
            this.step.sel := CloneDeep(way.sel)
            if way.HasOwnProp("start")
                this.step.start := way.start
        } else
            this.step.args.title := way.sel.f.title, this.step.args.match := way.sel.f.match
        this.Load()
    }

    ; Chooses the variable to search in: the one chosen now when the element is
    ; inside it, else one for its window, else a new "Attach to a window" step.
    UseWindowOf(el) {
        fn := this.app.fn, vars := this.app.runner.vars, start := this.step.start
        if (start = "Desktop")
            return UiaKit.Desktop()
        if (start != "" && vars.Has(start) && IsObject(vars[start]) && PathDown(vars[start], el))
            return vars[start]
        hwnd := el.WinId
        if ((kept := this.KeptWindow(hwnd)) != "") {
            this.step.start := kept
            this.start.Text := kept
            return UIA.ElementFromHandle(hwnd)
        }
        new := NewStep("window")
        new.args.title := SuggestTitles(hwnd)[1].title
        new.out := this.app.FreeName("win"), new.note := WinGetTitle(hwnd)
        this.before := [new], this.step.start := new.out
        this.start.Text := new.out
        return vars[new.out] := UIA.ElementFromHandle(hwnd)
    }

    ; The variable that a step before this one fills with that window, or "".
    KeptWindow(hwnd) {
        steps := this.before.Clone()
        loop Min(this.index - 1, this.app.fn.steps.Length)
            steps.InsertAt(1, this.app.fn.steps[A_Index])
        for s in steps
            if (s.on && s.out != "" && s.act ~= "^(window|start|browser)$" && Trim(s.args.title) != "")
                for win in UiaKit._WinList(Txt.Value(Txt.Unescape(s.args.title), this.app.runner.vars), s.args.match)
                    if (win = hwnd)
                        return s.out
        return ""
    }

    OpenTree() {
        this.Read(), root := 0
        try root := this.app.StartElement(this.Draft(), this.DraftIndex())
        Inspector(this.gui, (el) => this.Picked(el), root)
    }

    ShowMatches() {
        this.Read()
        try {
            draft := this.Draft(), at := this.DraftIndex()
            this.app.Prepare(draft, at)
            if (Catalog.Get(this.step.act).t = 1)
                target := this.app.runner.Target(draft.steps[at])
            else
                target := UiaBy.Window(Txt.Value(Txt.Unescape(this.step.args.title), this.app.runner.vars), this.step.args.match)
            found := target is UiaBy ? target.All() : [target]
        } catch Error as err
            return this.Say("Not found: " err.Message)
        one := target is UiaBy ? target.First() : target
        text := found.Length " match(es)."
        for el in found {
            if (A_Index > 20)
                break
            text .= "`n" A_Index ": " UiaKit.Name(el)
        }
        if one {
            text .= "`nThis step uses " UiaKit.Name(one) "."
            this.app.Aside(this.gui, () => one.Highlight(1200))
        }
        this.Say(text)
    }

    Say(text) => this.result.Value := StrReplace(text, "`n", "`r`n")

    ; ---------------------------- TRYING, SAVING -----------------------------

    ; The function as it would be with this step in it.
    Draft() {
        fn := this.app.fn, draft := fn.Clone(), draft.steps := fn.steps.Clone()
        if !this.isNew
            draft.steps.RemoveAt(this.index)
        new := this.before.Clone(), new.Push(this.step)
        draft.steps.InsertAt(this.index, new*)
        return draft
    }

    DraftIndex() => this.index + this.before.Length

    Try() {
        if this.app.busy
            return
        this.Read()
        this.tryBtn.Enabled := false, this.stop.Enabled := true
        this.Say("Trying...")
        this.Say(this.app.Try(this.Draft(), this.DraftIndex(), this.gui).text)
        this.tryBtn.Enabled := true, this.stop.Enabled := false
    }

    Save() {
        this.Read()
        draft := this.Draft(), bad := ""
        for p in CheckFunction(draft, this.app.OtherFns(draft))
            if (p.bad && p.step = this.DraftIndex())
                bad .= "`n- " p.text
        if (bad != "" && MsgBox("This step does not work yet:`n" bad "`n`nKeep it anyway?", "UIA Function Builder", "YesNo Icon! Owner" this.gui.Hwnd) = "No")
            return
        steps := this.before.Clone(), steps.Push(this.step)
        app := this.app, index := this.index, isNew := this.isNew
        this.Close()
        app.StepSaved(steps, index, isNew)
    }

    Close() {
        if this.app.busy
            UiaKit.StopNow := true
        this.app.gui.Opt("-Disabled")
        this.app.editor := 0
        this.gui.Destroy()
        WinActivate(this.app.gui)
    }
}
