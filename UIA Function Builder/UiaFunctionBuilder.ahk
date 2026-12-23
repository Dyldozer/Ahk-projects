#Requires AutoHotkey v2.0
#SingleInstance Force

; =============================================================================
;  UIA Function Builder
;  Makes AutoHotkey functions that read and operate other programs through UI
;  Automation, one step at a time, with a "Try it now" for every step.
;  Uses https://github.com/Descolada/UIA-v2 (in the Lib folder).
;  See README.md.
;
;  The parts:
;    Lib\UiaKit.ahk        what the steps do; the finished functions use it too
;    src\Catalog.ahk       the list of steps: add your own there
;    src\Model.ahk         code, checks and running step by step
;    src\Inspector.ahk     picking with the mouse, and the element tree
;    src\StepEditor.ahk    the window for one step
; =============================================================================

#Include Lib\UIA.ahk
#Include Lib\UIA_Browser.ahk
#Include Lib\UiaKit.ahk
#Include src\Catalog.ahk
#Include src\Model.ahk
#Include src\Inspector.ahk
#Include src\StepEditor.ahk

if (A_LineFile = A_ScriptFullPath)
    BuilderApp().Start()

class BuilderApp {
    static Title := "UIA Function Builder"
    fns := [], at := 1, file := "", exported := "", saved := "", past := [], copied := []
    busy := false, editor := 0, results := Map(), quiet := false, listed := ""

    ini => A_ScriptDir "\UiaFunctionBuilder.ini"
    fn => this.fns[this.at]

    Start(file := "") {
        this.Build()
        this.New()
        if (file = "" && A_Args.Length)
            file := A_Args[1]
        if (file = "")
            file := IniRead(this.ini, "Last", "File", "")
        if (file != "" && FileExist(file))
            this.Open(file)
        this.gui.Show("w1180 h760")
        return this
    }

    ; ---------------------------- THE WINDOW ---------------------------------

    Build() {
        g := this.gui := Gui("+Resize +MinSize980x620", BuilderApp.Title)
        g.SetFont("s9", "Segoe UI")
        g.OnEvent("Close", (*) => this.Quit()), g.OnEvent("Size", ObjBindMethod(this, "Size"))
        g.OnEvent("DropFiles", (gui, ctl, files, *) => this.MayLeave() && this.Open(files[1]))

        project := Menu()
        project.Add("&New`tCtrl+N", (*) => this.MayLeave() && this.New())
        project.Add("&Open...`tCtrl+O", (*) => this.AskOpen())
        project.Add("&Save`tCtrl+S", (*) => this.Save())
        project.Add("Save &as...", (*) => this.Save(true))
        project.Add()
        project.Add("&Export functions to an .ahk file...`tCtrl+E", (*) => this.Export())
        project.Add("Copy this function's code", (*) => this.CopyCode())
        stepMenu := this.stepMenu := Menu()
        stepMenu.Add("&Add...`tIns", (*) => this.AddStep())
        stepMenu.Add("&Change...`tEnter", (*) => this.EditStep())
        stepMenu.Add("Turn on or off`tSpace", (*) => this.OnOff())
        stepMenu.Add()
        stepMenu.Add("Copy`tCtrl+C", (*) => this.CopySteps())
        stepMenu.Add("Paste`tCtrl+V", (*) => this.PasteSteps())
        stepMenu.Add("Delete`tDel", (*) => this.DeleteSteps())
        stepMenu.Add("Undo`tCtrl+Z", (*) => this.Undo())
        stepMenu.Add()
        stepMenu.Add("Move up`tCtrl+Up", (*) => this.MoveSteps(-1))
        stepMenu.Add("Move down`tCtrl+Down", (*) => this.MoveSteps(1))
        tools := Menu()
        tools.Add("Look in a window's element &tree...", (*) => Inspector(g, (el) => this.Log("Chosen: " UiaKit.Name(el))))
        tools.Add("&Clear the saved values", (*) => this.ClearValues())
        bar := MenuBar()
        bar.Add("&Project", project), bar.Add("&Step", stepMenu), bar.Add("&Tools", tools)
        g.MenuBar := bar

        g.AddText("x10 y14 w55", "Function")
        this.list := g.AddDropDownList("x65 y10 w200")
        this.list.OnEvent("Change", (*) => this.GoTo(this.list.Value))
        this.list.OnCommand(8, (*) => SetTimer(() => this.FillList(), -20))   ; closed: Esc puts the old one back
        g.AddButton("x270 y9 w50 h25", "New").OnEvent("Click", (*) => this.AddFunction())
        g.AddButton("x323 y9 w50 h25", "Copy").OnEvent("Click", (*) => this.AddFunction(true))
        g.AddButton("x376 y9 w55 h25", "Delete").OnEvent("Click", (*) => this.DeleteFunction())
        g.AddText("x10 y44 w55", "Name")
        this.name := g.AddEdit("x65 y40 w200")
        g.AddText("x276 y44 w48", "Returns")
        this.ret := g.AddComboBox("x325 y40 w200")
        g.AddText("x10 y74 w55", "What for")
        this.note := g.AddEdit("x65 y70 w460")
        g.AddText("x540 y14 w100 h60", "Parameters, one on each line:`nname = value to try with")
        this.params := g.AddEdit("x645 y10 w300 h82 Multi WantReturn -Wrap +VScroll")
        for ctl in [this.name, this.note, this.params, this.ret]
            ctl.OnEvent("Change", (*) => this.HeadEdited())
        this.name.OnEvent("LoseFocus", (*) => this.FillList())

        this.addBtn := this.Button("x10 y102 w90", "Add step...", (*) => this.AddStep())
        this.Button("x104 y102 w75", "Change...", (*) => this.EditStep())
        this.Button("x183 y102 w60", "Delete", (*) => this.DeleteSteps())
        this.Button("x247 y102 w40", "Up", (*) => this.MoveSteps(-1))
        this.Button("x291 y102 w50", "Down", (*) => this.MoveSteps(1))
        this.Button("x345 y102 w55", "On/off", (*) => this.OnOff())
        this.Button("x404 y102 w55", "Undo", (*) => this.Undo())

        this.steps := g.AddListView("x10 y134 w660 h400 Grid NoSortHdr", ["#", "Step", "Where", "Saves to", "Result"])
        for w in [32, 235, 190, 70, 125]
            this.steps.ModifyCol(A_Index, w)
        this.steps.OnEvent("DoubleClick", (*) => this.EditStep())
        this.steps.OnEvent("ItemSelect", (*) => this.StepChosen())
        this.steps.OnEvent("ContextMenu", (ctl, row, isRight, x, y) => this.stepMenu.Show())

        this.tryBtn := this.Button("x10 y540 w130 h32", "Try it now  (F5)", (*) => this.TryNow())
        this.tryBtn.SetFont("bold")
        this.stepBtn := this.Button("x144 y540 w120 h32", "Try, go to next (F10)", (*) => this.StepOnce())
        this.runBtn := this.Button("x268 y540 w100 h32", "Run all (F9)", (*) => this.RunAll())
        this.testBtn := this.Button("x372 y540 w100 h32", "Test function", (*) => this.TestFunction())
        this.stopBtn := this.Button("x476 y540 w60 h32 Disabled", "Stop", (*) => UiaKit.StopNow := true)
        this.hide := g.AddCheckbox("x545 y548 w130", "Hide while trying")
        this.hide.Value := IniRead(this.ini, "Options", "Hide", 0)

        this.tabs := g.AddTab3("x680 y102 w490 h470", ["Code", "Values", "Problems"])
        this.tabs.UseTab(1)
        this.code := g.AddEdit("x690 y132 w470 h400 ReadOnly -Wrap +HScroll +VScroll BackgroundWhite")
        this.code.SetFont("s9", "Consolas")
        this.tabs.UseTab(2)
        this.values := g.AddListView("x690 y132 w470 h400 Grid -Multi", ["Variable", "Value"])
        this.values.ModifyCol(1, 110), this.values.ModifyCol(2, 335)
        this.values.OnEvent("DoubleClick", (ctl, row) => this.ShowValue(row))
        this.tabs.UseTab(3)
        this.problems := g.AddListView("x690 y132 w470 h400 Grid -Multi NoSortHdr", ["Step", "Problem"])
        this.problems.ModifyCol(1, 45), this.problems.ModifyCol(2, 400)
        this.problems.OnEvent("DoubleClick", (ctl, row) => this.GoToProblem(row))
        this.tabs.UseTab()
        this.logBox := g.AddEdit("x10 y580 w1160 h130 ReadOnly +VScroll")
        this.status := g.AddStatusBar()
        this.Keys()
    }

    Button(at, text, fn) {
        b := this.gui.AddButton(at (InStr(at, " h") ? "" : " h26"), text)
        b.OnEvent("Click", fn)
        return b
    }

    Keys() {
        here := (*) => WinActive(this.gui) && !this.busy
        inList := (*) => WinActive(this.gui) && !this.busy && this.InSteps()
        HotIf(here)
        Hotkey("F5", (*) => this.TryNow()), Hotkey("F10", (*) => this.StepOnce()), Hotkey("F9", (*) => this.RunAll())
        Hotkey("^s", (*) => this.Save()), Hotkey("^o", (*) => this.AskOpen()), Hotkey("^e", (*) => this.Export())
        Hotkey("^n", (*) => this.MayLeave() && this.New())
        HotIf(inList)
        Hotkey("Insert", (*) => this.AddStep()), Hotkey("Enter", (*) => this.EditStep()), Hotkey("Delete", (*) => this.DeleteSteps())
        Hotkey("Space", (*) => this.OnOff()), Hotkey("^c", (*) => this.CopySteps()), Hotkey("^v", (*) => this.PasteSteps())
        Hotkey("^Up", (*) => this.MoveSteps(-1)), Hotkey("^Down", (*) => this.MoveSteps(1))
        Hotkey("^z", (*) => this.Undo())
        HotIf((*) => this.editor && WinActive(this.editor.gui) && !this.busy)
        Hotkey("F5", (*) => this.editor.Try())
        HotIf((*) => this.busy)
        Hotkey("^!s", (*) => UiaKit.StopNow := true)
        HotIf()
    }

    InSteps() {
        try
            return ControlGetFocus(this.gui) = this.steps.Hwnd
        return false
    }

    Size(g, state, w, h) {
        if (state = -1)
            return
        logH := 120, bottom := h - logH - 34, left := (w - 30) * 57 // 100, right := w - left - 30
        this.steps.Move(, , left, bottom - 134 - 40)
        this.steps.ModifyCol(5, Max(left - 32 - 235 - 190 - 70 - 25, 90))
        for ctl in [this.tryBtn, this.stepBtn, this.runBtn, this.testBtn, this.stopBtn]
            ctl.Move(, bottom - 34)
        this.hide.Move(, bottom - 26)
        this.tabs.Move(left + 20, , right, bottom - 102)
        for ctl in [this.code, this.values, this.problems]
            ctl.Move(left + 30, , right - 20, bottom - 102 - 42)
        this.values.ModifyCol(2, right - 160), this.problems.ModifyCol(2, right - 95)
        this.logBox.Move(, bottom + 6, w - 20, logH)
        this.params.Move(, , w - 655)
    }

    Log(text) {
        this.logBox.Value .= FormatTime(, "HH:mm:ss") "  " StrReplace(StrReplace(text, "`r"), "`n", "`r`n            ") "`r`n"
        SendMessage(0x115, 7, 0, this.logBox)                ; to the bottom
    }

    ; ---------------------------- PROJECT ------------------------------------

    New() {
        this.fns := [NewFunction()], this.file := "", this.exported := "", this.past := []
        this.saved := this.Text()
        this.GoTo(1)
    }

    Text() => Json.Dump({format: "uia-function-builder", version: 1, exported: this.exported, functions: this.fns})

    MayLeave() {
        this.ReadHead()
        if (this.Text() = this.saved)
            return true
        answer := MsgBox("Save the changes first?", BuilderApp.Title, "YesNoCancel Icon? Owner" this.gui.Hwnd)
        return answer = "No" || (answer = "Yes" && this.Save())
    }

    AskOpen() {
        if !this.MayLeave()
            return
        if (file := FileSelect(1, this.file, "Open a project", "Projects (*.json)"))
            this.Open(file)
    }

    Open(file) {
        try {
            data := Json.Load(FileRead(file, "UTF-8"))
            if !(IsObject(data) && data.HasOwnProp("functions") && data.functions is Array && data.functions.Length)
                throw ValueError("This is not a project of the UIA Function Builder.")
            for fn in data.functions {
                for k, v in NewFunction().OwnProps()
                    if !fn.HasOwnProp(k)
                        fn.%k% := v
                for step in fn.steps
                    FixStep(step)
            }
        } catch Error as err
            return MsgBox("The file could not be opened:`n" file "`n`n" err.Message, BuilderApp.Title, "Icon!")
        this.fns := data.functions, this.file := file, this.past := []
        this.exported := data.HasOwnProp("exported") ? data.exported : ""
        this.saved := this.Text()
        IniWrite(file, this.ini, "Last", "File")
        this.GoTo(1)
        this.Log("Opened " file)
    }

    Save(ask := false) {
        this.ReadHead()
        file := this.file
        if (ask || file = "") {
            if !(file := FileSelect("S16", file = "" ? this.fn.name ".json" : file, "Save the project", "Projects (*.json)"))
                return false
            if !(file ~= "i)\.json$")
                file .= ".json"
        }
        try WriteFile(file, this.Text())
        catch Error as err {
            MsgBox("The project could not be saved:`n" file "`n`n" err.Message, BuilderApp.Title, "Icon!")
            return false
        }
        this.file := file, this.saved := this.Text()
        IniWrite(file, this.ini, "Last", "File")
        this.ShowTitle(), this.Log("Saved " file)
        return true
    }

    Quit() {
        if !this.MayLeave()
            return true
        IniWrite(this.hide.Value, this.ini, "Options", "Hide")
        ExitApp()
    }

    ShowTitle() {
        SplitPath(this.file, &name)
        this.gui.Title := (name = "" ? "New project" : name) " - " BuilderApp.Title
    }

    ; ---------------------------- EXPORT -------------------------------------

    Export() {
        this.ReadHead()
        bad := ""
        for fn in this.fns
            for p in CheckFunction(fn, this.fns)
                if p.bad
                    bad .= "`n" fn.name (p.step ? ", step " p.step : "") ": " p.text
        if (bad != "")
            return MsgBox("Fix this first, or the file would not work:`n" bad, BuilderApp.Title, "Icon! Owner" this.gui.Hwnd)
        start := this.exported != "" ? this.exported : (this.file = "" ? this.fn.name : RegExReplace(this.file, "\.json$")) ".ahk"
        if !(file := FileSelect("S16", start, "Export the functions", "AutoHotkey (*.ahk)"))
            return
        if !(file ~= "i)\.ahk$")
            file .= ".ahk"
        try notes := ExportFunctions(this.fns, file, A_ScriptDir "\Lib")
        catch Error as err
            return MsgBox("The export failed:`n" err.Message, BuilderApp.Title, "Icon! Owner" this.gui.Hwnd)
        this.exported := file
        SplitPath(file, &name)
        this.Log("Exported " this.fns.Length " function(s) to " file notes "`nUse them in a script with:  #Include " name)
    }

    CopyCode() {
        try A_Clipboard := Gen.Function(this.fn), this.Log("The code of " this.fn.name " is on the clipboard. It needs UIA.ahk and UiaKit.ahk.")
        catch Error as err
            this.Log("There is no code yet: " err.Message)
    }

    ; ---------------------------- FUNCTIONS ----------------------------------

    GoTo(i) {
        this.at := i, this.results := Map(), this.runner := Runner(this.fn, this.fns)
        this.quiet := true
        this.name.Value := this.fn.name, this.note.Value := this.fn.note
        text := ""
        for p in this.fn.params
            text .= (A_Index = 1 ? "" : "`r`n") p.name (p.value = "" ? "" : " = " p.value)
        this.params.Value := text
        this.quiet := false
        this.FillList(), this.Refresh(1), this.ShowTitle()
    }

    FillList() {
        names := []
        for fn in this.fns
            names.Push(fn.name = "" ? "(no name)" : fn.name)
        ; only when they changed: this also runs while the list is dropped down
        if (UiaKit.Join(names, "|") !== this.listed)
            this.listed := UiaKit.Join(names, "|"), this.list.Delete(), this.list.Add(names)
        if (this.list.Value != this.at)
            this.list.Value := this.at
    }

    AddFunction(copy := false) {
        this.ReadHead(), this.Remember()
        fn := copy ? CloneDeep(this.fn) : NewFunction()
        base := RegExReplace(fn.name, "\d+$"), n := 2, fn.name := base
        while FindFunction(this.fns, fn.name)
            fn.name := base n++
        this.fns.Push(fn)
        this.GoTo(this.fns.Length)
        this.name.Focus()
    }

    DeleteFunction() {
        if (MsgBox("Delete the function " this.fn.name "?", BuilderApp.Title, "YesNo Icon? Owner" this.gui.Hwnd) = "No")
            return
        this.Remember()
        this.fns.RemoveAt(this.at)
        if !this.fns.Length
            this.fns.Push(NewFunction())
        this.GoTo(Min(this.at, this.fns.Length))
    }

    OtherFns(draft) {
        out := [draft]
        for fn in this.fns
            if (fn != this.fn)
                out.Push(fn)
        return out
    }

    HeadEdited() {
        if this.quiet
            return
        this.ReadHead(), this.ShowCode()
    }

    ReadHead() {
        fn := this.fn
        fn.name := Trim(this.name.Value), fn.note := this.note.Value, fn.ret := this.ret.Text, fn.params := []
        for line in StrSplit(this.params.Value, "`n", " `t`r")
            if (line != "") {
                part := StrSplit(line, "=", " `t", 2)
                fn.params.Push({name: part[1], value: part.Length > 1 ? part[2] : ""})
            }
    }

    ; ---------------------------- SHOWING THE STEPS --------------------------

    ; row: the step to select.
    Refresh(row := 0) {
        fn := this.fn, depths := StepDepths(fn.steps)
        row := row || this.steps.GetNext() || 1
        this.quiet := true
        this.steps.Opt("-Redraw"), this.steps.Delete()
        for step in fn.steps {
            pad := ""
            loop depths[A_Index]
                pad .= "      "
            this.steps.Add(, A_Index, pad (step.on ? "" : "(off) ") StepText(step), TargetText(step), step.out, this.results.Has(step) ? this.results[step] : "")
        }
        if fn.steps.Length
            this.steps.Modify(Min(row, fn.steps.Length), "Select Focus Vis")
        this.steps.Opt("+Redraw")
        text := fn.ret, this.ret.Delete(), this.ret.Add(this.VarNames(fn.steps.Length + 1)), this.ret.Text := text
        this.quiet := false
        this.ShowCode(), this.ShowValues()
    }

    ShowCode() {
        fn := this.fn
        try code := Gen.Function(fn, &lines), this.codeLines := lines
        catch Error as err
            code := "; There is no code yet: " err.Message, this.codeLines := []
        this.code.Value := StrReplace(code, "`n", "`r`n")
        this.found := CheckFunction(fn, this.fns)
        this.problems.Opt("-Redraw"), this.problems.Delete()
        bad := 0
        for p in this.found
            this.problems.Add(, p.step || "", (p.bad ? "" : "Hint: ") p.text), bad += p.bad ? 1 : 0
        this.problems.Opt("+Redraw")
        this.status.SetText("  " fn.steps.Length " steps.  " (bad ? bad " problem(s): see the Problems tab." : "No problems."))
        this.StepChosen()
    }

    ; Marks the code of the selected step.
    StepChosen() {
        row := this.steps.GetNext()
        if (this.quiet || !row || row > this.codeLines.Length)
            return
        first := this.codeLines[row], last := row < this.codeLines.Length ? this.codeLines[row + 1] - 1 : first
        from := SendMessage(0xBB, first - 1, 0, this.code), to := SendMessage(0xBB, last, 0, this.code)
        SendMessage(0xB1, from, to, this.code), SendMessage(0xB7, 0, 0, this.code)
    }

    ShowValues() {
        this.values.Opt("-Redraw"), this.values.Delete()
        for name, value in this.runner.vars
            this.values.Add(, name, UiaKit._Short(value, 200))
        this.values.Opt("+Redraw")
    }

    ShowValue(row) {
        if row
            this.Log(this.values.GetText(row, 1) " = " UiaKit.ToText(this.runner.vars[this.values.GetText(row, 1)]))
    }

    ClearValues() {
        this.runner := Runner(this.fn, this.fns), this.results := Map()
        this.Refresh(), this.Log("The saved values are cleared.")
    }

    GoToProblem(row) {
        if (row && (step := this.found[row].step)) {
            this.steps.Modify(0, "-Select"), this.steps.Modify(step, "Select Focus Vis")
            this.EditStep()
        }
    }

    ; Variables to choose from. starts: only what a step can search in.
    VarNames(before, starts := false) {
        out := [], had := Map(), had.CaseSense := "Off"
        if starts
            out.Push("Desktop")
        for step in this.fn.steps {
            if (step.out = "" || had.Has(step.out) || (starts && A_Index >= before))
                continue
            if (starts && !(step.act ~= "^(window|start|active|browser|webPage|find|waitExist|scrollUntil|findItem|forEach|forWindow|forList|set|call)$"))
                continue
            had[step.out] := 1, out.Push(step.out)
        }
        if starts
            return out
        for p in this.fn.params
            if !had.Has(p.name)
                out.Push(p.name)
        return out
    }

    FreeName(name) {
        known := KnownVars(this.fn), base := name, n := 2
        while (known.Has(name) || FindFunction(this.fns, name))
            name := base n++
        return name
    }

    ; The variable a new step searches in: the closest one before it.
    DefaultStart(index, target := 1) {
        i := Min(index - 1, this.fn.steps.Length), depths := StepDepths(this.fn.steps)
        depth := index <= depths.Length ? depths[index] : 0
        while (i > 0) {
            step := this.fn.steps[i]
            if (step.on && step.out != "" && depths[i] <= depth && step.act ~= (target = 2 ? "^browser$" : "^(window|start|active|browser|webPage|forEach|forWindow)$"))
                if !(step.act ~= "^for" && depths[i] >= depth)       ; that loop is over
                    return step.out
            i--
        }
        return ""
    }

    ; ---------------------------- CHANGING THE STEPS -------------------------

    Remember() {
        this.past.Push({fns: CloneDeep(this.fns), at: this.at})
        if (this.past.Length > 100)
            this.past.RemoveAt(1)
    }

    Undo() {
        if !this.past.Length
            return this.Log("There is nothing to undo.")
        was := this.past.Pop()
        this.fns := was.fns, row := this.steps.GetNext()
        this.GoTo(was.at), this.Refresh(row)
    }

    Chosen() {
        rows := [], row := 0
        while (row := this.steps.GetNext(row))
            rows.Push(row)
        return rows
    }

    AddStep() {
        if (this.editor || this.busy)
            return
        this.ReadHead()
        index := (this.steps.GetNext() || this.fn.steps.Length) + 1
        first := !this.fn.steps.Length
        step := NewStep(first ? "window" : "click", first ? "" : this.DefaultStart(index))
        if first
            step.out := this.FreeName(step.out)
        this.editor := StepEditor(this, step, index, true)
    }

    EditStep() {
        if (this.editor || this.busy || !(row := this.steps.GetNext()))
            return
        this.ReadHead()
        this.editor := StepEditor(this, this.fn.steps[row], row, false)
    }

    StepSaved(steps, index, isNew) {
        this.Remember()
        kind := Catalog.Get(steps[-1].act).kind
        if !isNew
            this.fn.steps.RemoveAt(index)
        else if (kind = "if" || kind = "for" || kind = "while")
            steps.Push(NewStep("end")), extra := 1
        this.fn.steps.InsertAt(index, steps*)
        this.steps.Modify(0, "-Select")
        this.Refresh(index + steps.Length - 1 - (IsSet(extra) ? 1 : 0))
        this.steps.Focus()
    }

    ; An If or loop takes its Else and End along; what is inside stays.
    DeleteSteps() {
        if (this.busy || !(rows := this.Chosen()).Length)
            return
        this.Remember()
        links := Blocks(this.fn.steps), gone := Map()
        for row in rows {
            gone[row] := 1
            if links.Has(row)
                for part in Catalog.Get(this.fn.steps[row].act).kind = "else" ? [] : [links[row].start, links[row].else, links[row].end]
                    if part
                        gone[part] := 1
        }
        keep := []
        for step in this.fn.steps
            if !gone.Has(A_Index)
                keep.Push(step)
        this.fn.steps := keep
        this.Refresh(rows[1])
    }

    MoveSteps(by) {
        rows := this.Chosen(), steps := this.fn.steps
        if (this.busy || !rows.Length || rows[1] + by < 1 || rows[-1] + by > steps.Length)
            return
        this.Remember()
        loop rows.Length {
            row := rows[by < 0 ? A_Index : -A_Index]
            step := steps.RemoveAt(row), steps.InsertAt(row + by, step)
        }
        this.Refresh(rows[1] + by)
        for row in rows
            this.steps.Modify(row + by, "Select")
    }

    OnOff() {
        if (this.busy || !(rows := this.Chosen()).Length)
            return
        this.Remember()
        on := !this.fn.steps[rows[1]].on
        links := Blocks(this.fn.steps)
        for row in rows {
            this.fn.steps[row].on := on
            if (!on && links.Has(row) && Catalog.Get(this.fn.steps[row].act).kind != "else")
                for part in [links[row].start, links[row].else, links[row].end]
                    if part
                        this.fn.steps[part].on := on
        }
        this.Refresh(rows[1])
        for row in rows
            this.steps.Modify(row, "Select")
    }

    CopySteps() {
        this.copied := []
        for row in this.Chosen()
            this.copied.Push(CloneDeep(this.fn.steps[row]))
        this.Log(this.copied.Length " step(s) copied.")
    }

    PasteSteps() {
        if (this.busy || !this.copied.Length)
            return
        this.Remember()
        rows := this.Chosen(), at := (rows.Length ? rows[-1] : this.fn.steps.Length) + 1
        this.fn.steps.InsertAt(at, CloneDeep(this.copied)*)
        this.steps.Modify(0, "-Select")
        this.Refresh(at)
    }

    ; ---------------------------- TRYING -------------------------------------

    ; Runs fn with the buttons off and, when asked for, the windows out of the way.
    Aside(window, fn) {
        hide := this.hide.Value, shown := []
        if hide {
            for g in [this.gui, window]
                if (DllCall("IsWindowVisible", "Ptr", g.Hwnd) && !(A_Index = 2 && g = this.gui))
                    shown.Push(g), g.Hide()
            Sleep(150)
        }
        try
            return fn()
        finally
            for g in shown
                g.Show()
    }

    SetBusy(on) {
        this.busy := on
        for ctl in [this.tryBtn, this.stepBtn, this.runBtn, this.testBtn, this.addBtn]
            ctl.Enabled := !on
        this.stopBtn.Enabled := on
        if on
            UiaKit.StopNow := false
    }

    ; The element a step starts from, making it when that is safe.
    StartElement(fn, i) {
        this.Prepare(fn, i)
        return this.runner.Start(fn.steps[i])
    }

    Prepare(fn, i) {
        UiaKit.StopNow := false
        this.runner.fn := fn, this.runner.UseParams()
        this.runner.Supply(i, Map())
    }

    ; Tries step i of fn, which may be a draft. Gives {ok, value, text}.
    Try(fn, i, window) {
        began := A_TickCount, this.SetBusy(true)
        this.runner.fn := fn, this.runner.fns := this.OtherFns(fn)
        try {
            r := this.Aside(window, () => this.runner.Try(i))
            value := IsObject(r.value) || r.value !== "" ? "Result: " LTrim(UiaKit.ToText(r.value), "`n") : ""
            out := {ok: 1, value: r.value, text: RTrim("OK (" (A_TickCount - began) " ms). " r.note "`n" value, "`n ")}
        } catch Error as err
            out := {ok: 0, value: "", text: ErrorText(err)}
        this.SetBusy(false)
        this.runner.fn := this.fn, this.runner.fns := this.fns
        this.ShowValues()
        return out
    }

    TryNow() {
        row := this.steps.GetNext()
        if (this.busy || !row)
            return
        this.ReadHead()
        r := this.Try(this.fn, row, this.gui)
        this.Mark(row, r.ok ? "OK" (IsObject(r.value) || r.value !== "" ? ": " UiaKit._Short(r.value) : "") : "Failed: " r.text)
        this.Log("Step " row ": " r.text)
        this.steps.Focus()
    }

    Mark(row, text) {
        this.results[this.fn.steps[row]] := text
        this.steps.Modify(row, "Col5", text)
    }

    ; One step, then the next one is selected: where the function would go.
    StepOnce() {
        row := this.steps.GetNext()
        if (this.busy || !row)
            return
        this.ReadHead(), this.SetBusy(true)
        this.runner.done := false
        try {
            r := this.Aside(this.gui, () => this.runner.Step(row))
            this.ShowDone(row, r)
            if r.next
                this.steps.Modify(0, "-Select"), this.steps.Modify(r.next, "Select Focus Vis")
            else
                this.Log("The function is done. It returns: " UiaKit.ToText(this.runner.result))
        } catch Error as err
            this.Mark(row, "Failed: " err.Message), this.Log("Step " row ": " ErrorText(err))
        this.SetBusy(false), this.ShowValues()
        this.steps.Focus()
    }

    ShowDone(row, r) {
        shown := IsObject(r.value) || r.value !== "" ? UiaKit._Short(r.value) : ""
        this.Mark(row, RTrim("OK. " r.note " " shown))
        this.Log("Step " row ": " RTrim("OK. " r.note " " shown))
    }

    ; All steps here in the builder, from the top and with empty variables.
    RunAll() {
        if (this.busy || !this.fn.steps.Length)
            return
        this.ReadHead(), this.results := Map(), this.runner := Runner(this.fn, this.fns)
        this.Refresh(1), this.SetBusy(true), at := 0
        before(i) {
            at := i, this.steps.Modify(0, "-Select"), this.steps.Modify(i, "Select Focus Vis")
        }
        this.Log("Running " this.fn.name "... (Ctrl+Alt+S stops it)")
        try {
            result := this.Aside(this.gui, () => this.runner.RunAll(before, (i, r) => this.ShowDone(i, r)))
            this.Log(this.fn.name " returns: " UiaKit.ToText(result))
        } catch Error as err {
            if at
                this.Mark(at, "Failed: " err.Message)
            this.Log("Step " at ": " ErrorText(err))
        }
        this.SetBusy(false), this.ShowValues()
    }

    ; The real code, in a process of its own.
    TestFunction() {
        if this.busy
            return
        this.ReadHead()
        for p in CheckFunction(this.fn, this.fns)
            if p.bad
                return (this.tabs.Value := 3, this.Log("Fix the problems first: " (p.step ? "step " p.step ": " : "") p.text))
        try {
            WriteFile(A_Temp "\UiaFunctionBuilderTest.ahk", TestScript(this.fn, this.fns, A_ScriptDir "\Lib"))
            Run('"' A_AhkPath '" "' A_Temp '\UiaFunctionBuilderTest.ahk"', A_Temp)
            this.Log("Testing the finished code of " this.fn.name ". A message shows what it returns.")
        } catch Error as err
            this.Log("The test could not start: " err.Message)
    }
}

ErrorText(err) => err is UiaKit.Stopped ? "Stopped." : "Failed: " err.Message (err.Extra = "" ? "" : " (" err.Extra ")")

WriteFile(file, text) {
    f := FileOpen(file, "w", "UTF-8")
    f.Write(text), f.Close()
}

; Writes the functions, with the libraries they need in a Lib folder next to them.
; Gives a text about what was copied.
ExportFunctions(fns, file, lib) {
    SplitPath(file, , &dir)
    needs := ["UIA.ahk", "UiaKit.ahk"], includes := [], notes := ""
    if Gen.UsesBrowser(fns)
        needs.InsertAt(2, "UIA_Browser.ahk")
    text := ""
    for name in needs
        includes.Push("%A_LineFile%\..\Lib\" name)
    text := Gen.File(fns, includes)                          ; first: this can fail
    if !DirExist(dir "\Lib")
        DirCreate(dir "\Lib")
    for name in needs {
        from := lib "\" name, to := dir "\Lib\" name
        ; a UIA.ahk that is there already stays; UiaKit has to fit this builder
        if !FileExist(to) || (name = "UiaKit.ahk" && FileRead(to, "UTF-8") !== FileRead(from, "UTF-8"))
            FileCopy(from, to, 1), notes .= "`nCopied " name " to " dir "\Lib"
    }
    WriteFile(file, text)
    return notes
}

TestScript(fn, fns, lib) {
    args := ""
    for p in fn.params
        args .= (A_Index = 1 ? "" : ", ") Txt.Quote(p.value)
    return "#Requires AutoHotkey v2.0`n#SingleInstance Force`n"
        . '#Include "' lib '\UIA.ahk"`n#Include "' lib '\UIA_Browser.ahk"`n#Include "' lib '\UiaKit.ahk"`n`n'
        . "try`n    TestResult := " fn.name "(" args ")`n"
        . "catch Error as TestError {`n"
        . '    MsgBox("' fn.name ' stopped:``n``n" TestError.Message, "Test function", "Icon!")`n    ExitApp`n}`n'
        . 'MsgBox("' fn.name ' returns:``n``n" SubStr(UiaKit.ToText(TestResult), 1, 3000), "Test function")`nExitApp`n`n'
        . Gen.File(fns, [])
}
