#Requires AutoHotkey v2.0
#SingleInstance Force

; =============================================================================
;  Tests of the UIA Function Builder. Run it: it shows what failed.
;  With /quiet it writes that to UiaFunctionBuilderTest.log instead.
;
;  They use a made-up window (class Fake) in place of a real program, so they
;  check the builder and its code, not what a real program does. The conditions
;  are matched by the UIA library itself.
; =============================================================================

#Include UiaFunctionBuilder.ahk

global Passed := 0, Failures := ""

Eq(name, got, want) {
    global Passed, Failures
    got := IsObject(got) ? UiaKit.ToText(got) : String(got), want := IsObject(want) ? UiaKit.ToText(want) : String(want)
    if (got == want)
        Passed++
    else
        Failures .= "`n" name "`n   got:  " got "`n   want: " want
}

Throws(name, fn, part) {
    try {
        fn()
        Eq(name, "no error", "an error with: " part)
    } catch Error as err
        Eq(name, InStr(err.Message, part) ? part : err.Message " @" err.Line, part)
}

; ---------------------------- A MADE-UP WINDOW -------------------------------

class Fake {
    Kids := [], Up := 0, Log := []
    __New(type, name := "", more := "", kids*) {
        this.P := Map(), this.P.CaseSense := "Off"
        this.P["ControlType"] := UIA.Type.%type%, this.P["Name"] := name, this.R := [0, 0, 100, 20]
        this.P["IsEnabled"] := 1, this.P["IsOffscreen"] := 0, this.P["AutomationId"] := "", this.P["ClassName"] := ""
        for k, v in IsObject(more) ? more.OwnProps() : {}.OwnProps()
            (k = "R") ? this.R := v : this.P[k] := v
        for kid in kids
            this.Add(kid)
    }
    Add(kid) => (kid.Up := this, this.Kids.Push(kid), kid)
    Remove(kid) {
        for k in this.Kids
            if (k = kid)
                return this.Kids.RemoveAt(A_Index)
    }
    GetPropertyValue(id) {
        name := IsNumber(id) ? UIA.Property[Integer(id)] : id
        for alias, real in Map("Type", "ControlType", "Value", "ValueValue")
            if (name = alias)
                name := real
        return this.P.Has(name) ? this.P[name] : name ~= "^Is" ? 0 : ""
    }
    __Get(name, params) {
        if RegExMatch(name, "^(\w+)Pattern$", &m) {
            if !this.GetPropertyValue("Is" m[1] "PatternAvailable")
                throw OSError("No pattern")
            return FakePattern(this, m[1])
        }
        if UIA.Property.HasOwnProp(name)
            return this.GetPropertyValue(name)
        throw PropertyError("Fake has no " name)
    }
    BoundingRectangle => {l: this.R[1], t: this.R[2], r: this.R[1] + this.R[3], b: this.R[2] + this.R[4]}
    Children => this.Kids.Clone()
    Parent {
        get {
            if !this.Up
                throw TargetError("No parent")
            return this.Up
        }
    }
    Value {
        get => this.GetPropertyValue("ValueValue")
    }
    ProcessId => 1
    WinId => 0
    All(out := "") {
        out := IsObject(out) ? out : []
        for kid in this.Kids
            out.Push(kid), kid.All(out)
        return out
    }
    FindElements(cond, scope := 4, order := 0) {
        found := []
        for el in UIA.TypeValidation.TreeScope(scope) = 2 ? this.Kids : this.All()
            if el.ValidateCondition(cond)
                found.Push(el)
        return found
    }
    FindElement(cond, scope := 4, index := 1, order := 0) {
        found := this.FindElements(cond, scope)
        if (Abs(index) > found.Length || !index)
            throw TargetError("An element matching the condition was not found")
        return found[index]
    }
    ValidateCondition(cond, more*) => (UIA.IUIAutomationElement.Prototype.ValidateCondition)(this, cond, more*)
    ElementFromPath(paths*) {
        el := this
        for p in paths
            for part in IsObject(p) ? [p] : StrSplit(p, ",") {
                if IsObject(part)
                    el := el.FindElement(part, 2)
                else if (part <= el.Kids.Length)
                    el := el.Kids[Integer(part)]
                else
                    throw IndexError("Invalid index")
            }
        return el
    }
    WalkTree(path) {
        if (path != "p")
            throw IndexError("Only p here")
        return this.Parent
    }
    Click(how := "", count := 1) => (this.Log.Push("click " how " " count), this.HasOwnProp("OnClick") ? (this.OnClick)() : 0, "Invoke")
    SetFocus() => this.Log.Push("focus")
}

class FakePattern {
    __New(el, name) => (this.el := el, this.name := name)
    Value => this.el.P["ValueValue"]
    IsReadOnly => 0
    SetValue(v) => this.el.P[this.name = "RangeValue" ? "RangeValueValue" : "ValueValue"] := v
    ToggleState => this.el.P["ToggleToggleState"]
    Toggle() => this.el.P["ToggleToggleState"] := !this.el.P["ToggleToggleState"]
    IsSelected => this.el.P["SelectionItemIsSelected"]
    Select() {
        for el in this.el.Up.Kids
            el.P["SelectionItemIsSelected"] := el = this.el
    }
    ExpandCollapseState => this.el.P.Has("Open") ? this.el.P["Open"] : 0
    Expand() => this.el.P["Open"] := 1
    Collapse() => this.el.P["Open"] := 0
    RowCount => this.el.Rows.Length
    ColumnCount => this.el.Rows[1].Length
    GetItem(r, c) => this.el.Rows[r + 1][c + 1]
    SetScrollPercent(a, b) => this.el.Log.Push("scroll " a " " b)
}

MakeWindow() {
    static on := (names*) => (o := {}, SetAll(o, names), o)
    SetAll(o, names) {
        for n in names
            o.%n% := 1
    }
    w := Fake("Window", "Customer 77 - Care")
    w.Add(Fake("Text", "Account:", {R: [10, 10, 60, 20]}))
    w.Add(Fake("Edit", "", {AutomationId: "acct", IsValuePatternAvailable: 1, ValueValue: "12345", R: [80, 10, 100, 20]}))
    w.Add(Fake("Text", "Balance:", {R: [10, 40, 60, 20]}))
    w.Add(Fake("Text", "$1,234.50", {R: [80, 40, 100, 20]}))
    w.Add(Fake("Text", "Due", {R: [200, 40, 100, 20]}))
    w.Add(Fake("Button", "Save", {AutomationId: "b1", ClassName: "Btn", R: [10, 70, 60, 20]}))
    w.Add(Fake("Button", "Save as", {AutomationId: "b2", ClassName: "Btn", R: [80, 70, 60, 20]}))
    w.Add(Fake("Button", "Cancel", {IsEnabled: 0, ClassName: "Btn", R: [150, 70, 60, 20]}))
    w.Add(Fake("CheckBox", "Active", {IsTogglePatternAvailable: 1, ToggleToggleState: 0, R: [10, 100, 60, 20]}))
    combo := w.Add(Fake("ComboBox", "State", {IsExpandCollapsePatternAvailable: 1, IsValuePatternAvailable: 1, ValueValue: "", R: [80, 100, 60, 20]}))
    for name in ["Ohio", "Texas"]
        combo.Add(Fake("ListItem", name, {IsSelectionItemPatternAvailable: 1, SelectionItemIsSelected: 0}))
    grid := w.Add(Fake("DataGrid", "Devices", {IsGridPatternAvailable: 1, R: [10, 130, 300, 90]}))
    grid.Rows := []
    for name in ["Type", "Mac"]
        grid.Add(Fake("HeaderItem", name))
    for row in [["Router", "AA:01"], ["Modem", "BB:02"], ["Router", "CC:03"]] {
        cells := [Fake("Text", row[1]), Fake("Text", row[2])]
        grid.Rows.Push(cells), grid.Add(Fake("DataItem", row[1], , cells*))
    }
    return w
}

; ---------------------------- HELPERS ----------------------------------------

; Step("click", {start: "win", rows: [...], out: "x", wait: 0, <arg>: value})
Step(id, more := "") {
    s := NewStep(id)
    for k, v in IsObject(more) ? more.OwnProps() : {}.OwnProps() {
        if (k = "rows")
            s.sel := NewSelector("props"), s.sel.rows := v
        else if (k = "cond")
            s.sel := NewSelector("cond"), s.sel.f.cond := v
        else if (k = "sel")
            s.sel := v
        else if s.args.HasOwnProp(k)
            s.args.%k% := v
        else
            s.%k% := v
    }
    if (s.wait != "" && !(IsObject(more) && more.HasOwnProp("wait")))
        s.wait := 0
    return s
}

Row(p, v, op := "is", cs := 1) => {p: p, op: op, v: v, cs: cs}

Sel(kind, fields) {
    s := NewSelector(kind)
    for k, v in fields.OwnProps()
        s.f.%k% := v
    return s
}

Func1(steps, params := "", ret := "", name := "Get") {
    fn := NewFunction(name)
    fn.steps := steps, fn.ret := ret
    for k, v in IsObject(params) ? params.OwnProps() : {}.OwnProps()
        fn.params.Push({name: k, value: v})
    return fn
}

; Runs a function on the made-up window, given as the parameter win.
RunFake(steps, ret := "", more := "", win := "") {
    p := IsObject(more) ? more : {}
    p.win := IsObject(win) ? win : MakeWindow()
    fn := Func1(steps, p, ret)
    return Runner(fn, [fn]).RunAll()
}

Known(names*) {
    m := Map(), m.CaseSense := "Off"
    for n in names
        m[n] := 1
    return m
}

RowsCode(any, rows*) => Cond.Code(Cond.FromRows(rows, any), Known("id"))

; ---------------------------- TESTS ------------------------------------------

TestTexts() {
    k := Known("name", "row", "place")
    Eq("text", Txt.Code("Hello", k), '"Hello"')
    Eq("text with variable", Txt.Code("Hi {name}!", k), '"Hi " name "!"')
    Eq("only a variable", Txt.Code("{name}", k), "name")
    Eq("keys stay", Txt.Code("{Enter}^{a}", k), '"{Enter}^{a}"')
    Eq("fields", Txt.Code("{row[Name]}{row[2]}{place.x}", k), 'row["Name"] row[2] place.x')
    Eq("quotes", Txt.Code('a"b``c `; d', k), '"a``"b````c ``; d"')
    Eq("new line", Txt.Code(Txt.Unescape("a``nb"), k), '"a``nb"')
    Eq("value", Txt.Value("Hi {name}, {row[A]}", Map("name", "Al", "row", Map("A", 5))), "Hi Al, 5")
    list := [1]
    Eq("value keeps a list", Txt.Value("{name}", Map("name", list)) = list, 1)
    Throws("list in a text", () => Txt.Value("a{name}", Map("name", [1])), "can't be put inside")
}

TestJson() {
    v := {a: 'x"\/' "`n`t" Chr(1) Chr(0x20AC), b: [1, 2.5, "3", [], {}], c: ""}
    text := Json.Dump(v), back := Json.Load(text)
    Eq("json text", back.a == v.a, 1), Eq("json", Json.Dump(back), text)
    Eq("json string stays", Type(back.b[3]), "String")
    Eq("json words", Json.Load('{"a": true, "b": null, "\u0041c": -1e2}').Ac, "-100.0")
    Throws("json broken", () => Json.Load('{"a": }'), "not a project")
    Throws("json cut off", () => Json.Load('{"a": [1'), "not a project")
}

TestConditions() {
    Eq("one level", RowsCode(0, Row("Type", "Button"), Row("Name", "OK")), '{Type: "Button", Name: "OK"}')
    Eq("contains", RowsCode(0, Row("Type", "Button"), Row("Name", "O", "contains", 0)), '{Type: "Button", Name: "O", mm: 2, cs: 0}')
    Eq("two ways to compare", RowsCode(0, Row("ClassName", "c"), Row("Name", "O", "starts with")), '{ClassName: "c", and1: {Name: "O", mm: 1}}')
    Eq("same property twice", RowsCode(0, Row("Name", "a", "contains"), Row("Name", "b", "contains")), '{and1: {Name: "a", mm: 2}, and2: {Name: "b", mm: 2}}')
    Eq("not", RowsCode(0, Row("Type", "Edit"), Row("Name", "x", "is not")), '{Type: "Edit", not: {Name: "x"}}')
    Eq("any", RowsCode(1, Row("Name", "a"), Row("Name", "b")), '[{Name: "a"}, {Name: "b"}]')
    Eq("yes and numbers", RowsCode(0, Row("IsEnabled", "yes"), Row("ProcessId", "5")), "{IsEnabled: 1, ProcessId: 5}")
    Eq("variable", RowsCode(0, Row("Name", "Order {id}")), '{Name: "Order " id}')
    Eq("text to code", Cond.Code(Cond.Parse("{Type:'Button', not:[{Name:id}, {Name:`"a {id}`"}], IsEnabled:true}"), Known("id"))
        , '{Type: "Button", not: [{Name: id}, {Name: "a " id}], IsEnabled: 1}')
    Eq("constants", Cond.Value(Cond.Parse("{Type:UIA.Type.Button}"), Map()).Type, 50000)
    Throws("open braces", () => Cond.Parse('{Name:"a"'), "missing")
    Throws("no quotes closed", () => Cond.Parse('{Name:"a}'), "not closed")
    Throws("twice", () => Cond.Parse('{Name:"a", name:"b"}'), "twice")
    Throws("only a text", () => Cond.Parse('"a"'), "looks like")

    w := MakeWindow()
    count := (any, rows*) => UiaBy.Props(w, Cond.Value(Cond.FromRows(rows, any), Map())).All().Length
    Eq("find is", count(0, Row("Type", "Button"), Row("Name", "Save")), 1)
    Eq("find contains", count(0, Row("Type", "Button"), Row("Name", "save", "contains", 0)), 2)
    Eq("find starts", count(0, Row("Name", "Save", "starts with")), 2)
    Eq("find ends", count(0, Row("Name", "ve", "ends with")), 2)
    Eq("find regex", count(0, Row("Name", "^\$[\d,.]+$", "matches regex")), 1)
    Eq("find mixed", count(0, Row("ClassName", "Btn"), Row("Name", "ve", "contains")), 2)
    Eq("find not", count(0, Row("Type", "Button"), Row("Name", "Save", "is not")), 2)
    Eq("find two nots", count(0, Row("Type", "Button"), Row("Name", "Save", "is not"), Row("Name", "Can", "does not contain")), 1)
    Eq("find not regex", count(0, Row("Type", "Button"), Row("Name", "^S", "does not match regex")), 1)
    Eq("find any", count(1, Row("Name", "Save"), Row("Name", "Cancel"), Row("Type", "Edit")), 3)
    Eq("find disabled", count(0, Row("Type", "Button"), Row("IsEnabled", "no")), 1)
    ; the library has to accept what the rows give
    for rows in [[Row("Name", "a", "ends with")], [Row("Type", "Edit"), Row("Name", "x", "does not match regex"), Row("Name", "y", "is not")], [Row("Name", "a", "contains", 0), Row("ClassName", "b")]]
        for any in [0, 1] {
            ok := 0
            try UIA.__ConditionBuilder(Cond.Value(Cond.FromRows(rows, any), Map()), &n := 0), ok := 1
            catch Error as err
                ok := InStr(err.Message, "0x80004001") ? 1 : err.Message      ; Wine has no such conditions
            Eq("library takes rows " A_Index, ok, 1)
        }
}

TestFinding() {
    w := MakeWindow()
    Eq("near right", UiaBy.Near(w, {Name: "Balance:"}, "right", {Type: "Text"}).First().Name, "$1,234.50")
    Eq("near all", UiaBy.Near(w, {Name: "Balance:"}, "right", {Type: "Text"}).All().Length, 2)
    Eq("near below", UiaBy.Near(w, {Name: "Account:"}, "below", {Type: "Text"}).First().Name, "Balance:")
    Eq("near left", UiaBy.Near(w, {Name: "Due"}, "left", {Type: "Text"}).First().Name, "$1,234.50")
    Eq("near above", UiaBy.Near(w, {Name: "Save"}, "above", {Type: "Text"}).First().Name, "Balance:")
    Eq("near nothing", UiaBy.Near(w, {Name: "No"}, "right", {Type: "Text"}).First(), 0)
    Eq("text", UiaBy.Text(w, "balance").First().Name, "Balance:")
    Eq("text in a box", UiaBy.Text(w, "234").First().AutomationId, "acct")
    Eq("index", UiaBy.Props(w, {Type: "Button"}, {index: 2}).First().Name, "Save as")
    Eq("last", UiaBy.Props(w, {Type: "Button"}, {index: -1}).First().Name, "Cancel")
    Eq("children only", UiaBy.Props(w, {Type: "ListItem"}, {scope: "Children"}).All().Length, 0)
    Eq("path", UiaBy.Path(w, "10,2").First().Name, "Texas"), Eq("path wrong", UiaBy.Path(w, "10,9").First(), 0)
    Eq("route", UiaBy.Route(w, [{Type: "ComboBox"}, {Name: "Texas"}]).First().Name, "Texas")
    Eq("cell", UiaBy.Cell(w, 2, "mac").First().Name, "BB:02"), Eq("cell wrong", UiaBy.Cell(w, 2, "No").First(), 0)
    Eq("around", UiaBy.Around(w.Kids[10].Kids[1], {Type: "ComboBox"}).First().Name, "State")
    Eq("around nothing", UiaBy.Around(w, {Type: "Button"}).First(), 0)
    Throws("a mistake shows", () => UiaBy.Props(w, {Name: "x", mm: "RegEx", cs: 5, Type: "Buton"}).First(), "Buton")
    Eq("suggest", SuggestFor(w, w.Kids[6]), "AutomationId b1"), Eq("suggest name", SuggestFor(w, w.Kids[8]), "Name Cancel")
}

SuggestFor(w, el) {
    rows := SelectorTries(UiaKit.TypeName(el.Type), el.Name, el.AutomationId, el.ClassName)[1]
    return rows[2].p " " rows[2].v
}

TestKit() {
    w := MakeWindow(), acct := UiaBy.Props(w, {AutomationId: "acct"}), gone := UiaBy.Props(w, {Name: "No"})
    Eq("get text", UiaKit.GetText(acct, 0), "12345")
    Eq("get name", UiaKit.GetText(UiaBy.Props(w, {Name: "Save"}), 0), "Save")
    UiaKit.SetText(acct, "99"), Eq("set text", UiaKit.GetText(acct), "99")
    UiaKit.SetText(acct, ""), Eq("empty box", UiaKit.GetText(acct), "")
    Eq("is empty", UiaKit.Is(acct, "empty"), 1)
    Throws("not found", () => UiaKit.GetText(gone, 0), "Not found")
    Throws("empty variable", () => UiaKit.GetText("", 0), "no element")
    Eq("exists", UiaKit.Exists(acct), 1), Eq("exists not", UiaKit.Exists(gone), 0), Eq("gone", UiaKit.IsGone(gone), 1)
    box := UiaBy.Props(w, {Type: "CheckBox"})
    UiaKit.Check(box, "yes"), UiaKit.Check(box, "yes"), Eq("check", UiaKit.Is(box, "checked"), 1)
    UiaKit.Check(box, "no"), Eq("clear", UiaKit.Is(box, "checked"), 0)
    combo := UiaBy.Props(w, {Type: "ComboBox"})
    Eq("items", UiaKit.Join(UiaKit.GetItems(combo)), "Ohio, Texas")
    UiaKit.Choose(combo, "texas", 0), Eq("choose", UiaKit.Join(UiaKit.GetSelected(combo)), "Texas")
    Eq("combo closed again", w.Kids[10].P["Open"], 0)
    Eq("enabled", UiaKit.Is(UiaBy.Props(w, {Name: "Cancel"}), "enabled"), 0)
    Eq("prop type", UiaKit.GetProp(acct, "Type"), "Edit"), Eq("prop place", UiaKit.GetProp(acct, "Location"), "80,10,100,20")
    Eq("prop is", UiaKit.PropIs(UiaBy.Text(w, "$1"), "Name", ">", 1000), 1)
    Eq("all text", InStr(UiaKit.GetAllText(w, "|"), "Balance:|$1,234.50|Due") > 0, 1)
    Eq("table", UiaKit.GetTable(w)[2]["mac"], "BB:02"), Eq("table rows", UiaKit.GetTable(w, "rows")[3][2], "CC:03")
    Eq("find row", UiaKit.FindRow(w, "Type", "equals", "Modem"), 2)
    Eq("cell text", UiaKit.GetCell(w, 1, 2), "AA:01")
    Eq("method", (w.P["IsScrollPatternAvailable"] := 1, UiaKit.Method(w, "Scroll", "SetScrollPercent", ["50", "-1"]), w.Log[-1]), "scroll 50 -1")
    Throws("pattern missing", () => UiaKit.Toggle(acct), "does not support Toggle")
    for t in [["$1,234.50", 1234.5], ["-3 left", -3], ["none", ""], [".5", 0.5], ["-$5", -5]]
        Eq("number " t[1], UiaKit.ToNumber(t[1]), t[2])
    for t in [["ABC", "equals", "abc", 1], ["abc", "ends with", "bc", 1], ["abc", "ends with", "x", 0], ["10", ">", "9", 1], ["a", ">", "1", 0], ["", "is empty", "", 1], ["a1", "matches regex", "\d", 1]]
        Eq("compare " t[1] " " t[2], UiaKit.Compare(t[1], t[2], t[3]), t[4])
}

TestWaiting() {
    w := MakeWindow(), spin := UiaBy.Props(w, {Name: "Loading"})
    late() => w.Add(Fake("Text", "Loading"))
    SetTimer(late, -200), began := A_TickCount
    Eq("wait shows", UiaKit.WaitExist(spin, 3000).Name, "Loading"), Eq("wait took a while", A_TickCount - began >= 150, 1)
    SetTimer(() => w.Remove(w.Kids[-1]), -200)
    Eq("wait disappears", UiaKit.WaitGone(spin, 3000), 1)
    Throws("wait too long", () => UiaKit.WaitExist(spin, 100), "Not found within")
    Throws("stays", () => UiaKit.WaitGone(UiaBy.Props(w, {Name: "Save"}), 100), "Still there")
    SetTimer(() => w.Add(Fake("Text", "Error")), -100)
    Eq("first of two", UiaKit.WaitFirst(w, [{Name: "Saved"}, {Name: "Error"}], 3000), 2)
    acct := w.Kids[2]
    SetTimer(() => acct.P["ValueValue"] := "done 5", -100)
    Eq("wait change", UiaKit.WaitChange(acct, "Text", 3000), "done 5")
    SetTimer(() => acct.P["ValueValue"] := "7", -100)
    Eq("wait value", UiaKit.WaitProp(acct, "Text", "equals", "7", 3000), "7")
    Eq("wait still", UiaKit.WaitStill(acct, 100, 3000), 1)
    SetTimer(() => w.Kids[8].P["IsEnabled"] := 1, -100)
    Eq("wait enabled", UiaKit.WaitState(w.Kids[8], "enabled", "yes", 3000), 1)
    Eq("wait count", UiaKit.WaitCount(UiaBy.Props(w, {Type: "Button"}), ">=", 3, 0), 3)
    SetTimer(() => UiaKit.StopNow := true, -100)
    Throws("stop", () => UiaKit.WaitExist(spin, -1), "Stopped")
    UiaKit.StopNow := false
}

TestRunning() {
    is1 := [Row("Name", "Save")]
    Eq("read", RunFake([Step("getText", {start: "win", sel: Sel("near", {label: '{Name:"Balance:"}', side: "right", cond: '{Type:"Text"}'}), out: "bal"})], "bal"), "$1,234.50")
    Eq("two values", UiaKit.Join(RunFake([Step("set", {value: "a", out: "x"}), Step("set", {value: "{x}b", out: "y"})], "x, y").y == "ab" ? ["ok"] : []), "ok")
    Eq("parameter", RunFake([Step("setText", {start: "win", rows: [Row("Type", "Edit")], text: "{acct}"}), Step("getText", {start: "win", rows: [Row("Type", "Edit")], out: "t"})], "t", {acct: "555"}), "555")
    ifs := (name) => [Step("ifExists", {start: "win", rows: [Row("Name", name)]}), Step("set", {value: "yes", out: "r"}), Step("else"), Step("set", {value: "no", out: "r"}), Step("end"), Step("set", {value: "{r}!", out: "r"})]
    Eq("if", RunFake(ifs("Save"), "r"), "yes!"), Eq("else", RunFake(ifs("No"), "r"), "no!")
    neg := ifs("No"), neg[1].args.neg := "it is not so", Eq("if not", RunFake(neg, "r"), "yes!")
    rows := [Step("getTable", {start: "win", sel: NewSelector("self"), out: "rows"}), Step("forList", {list: "{rows}", out: "row"})
        , Step("ifValue", {a: "{row[Type]}", op: "equals", b: "Router"}), Step("addTo", {value: "{row[Mac]}", out: "macs"}), Step("end"), Step("end")]
    Eq("loop", UiaKit.Join(RunFake(rows, "macs")), "AA:01, CC:03")
    each := [Step("forEach", {start: "win", rows: [Row("Type", "Button")], out: "b"}), Step("getText", {start: "b", sel: NewSelector("self"), out: "t"})
        , Step("ifValue", {a: "{t}", op: "equals", b: "Save as"}), Step("break"), Step("end"), Step("addTo", {value: "{t}", out: "all"}), Step("end")]
    Eq("for each, break", UiaKit.Join(RunFake(each, "all")), "Save")
    each[4] := Step("continue"), Eq("for each, continue", UiaKit.Join(RunFake(each, "all")), "Save, Cancel")
    nested := [Step("repeat", {times: "2", out: "i"}), Step("repeat", {times: "3", out: "j"}), Step("ifValue", {a: "{j}", op: "equals", b: "2"}), Step("break"), Step("end")
        , Step("addTo", {value: "{i}{j}", out: "all"}), Step("end"), Step("end")]
    Eq("loops in loops", UiaKit.Join(RunFake(nested, "all")), "11, 21")
    while1 := [Step("set", {value: "x", out: "t"}), Step("whileValue", {a: "{t}", op: "not equals", b: "xxxx", limit: "50"}), Step("set", {value: "{t}x", out: "t"}), Step("end")]
    Eq("while", RunFake(while1, "t"), "xxxx"), while1[2].args.limit := "2", Eq("while limit", RunFake(while1, "t"), "xxx")
    fail := (how) => [Step("set", {value: "before", out: "t"}), Step("getText", {start: "win", rows: [Row("Name", "No")], out: "t", fail: how}), Step("set", {value: "{t}after", out: "u"})]
    Throws("fail stops", () => RunFake(fail("stop"), "u"), "Not found")
    Eq("fail goes on", RunFake(fail("continue"), "u"), "after"), Eq("fail leaves", RunFake(fail("return"), "u"), "")
    next := [Step("repeat", {times: "3", out: "i"}), Step("getText", {start: "win", sel: Sel("path", {path: "10,{i}"}), out: "t", fail: "next"}), Step("addTo", {value: "{t}", out: "all"}), Step("end")]
    Eq("fail next round", UiaKit.Join(RunFake(next, "all")), "Ohio, Texas")
    Eq("return", RunFake([Step("return", {value: "early"}), Step("set", {value: "x", out: "r"})], "r"), "early")
    off := [Step("set", {value: "a", out: "r"}), Step("set", {value: "b", out: "r"})], off[2].on := 0
    Eq("off", RunFake(off, "r"), "a"), Eq("nothing to return", RunFake([Step("set", {value: "a", out: "r"})]), 1)
    rec := [Step("put", {field: "Name", value: "Al", out: "rec"}), Step("put", {field: "Age", value: "5", out: "rec"})]
    Eq("record", RunFake(rec, "rec")["age"], 5)

    inner := Func1([Step("set", {value: "<{t}>", out: "r"})], {t: ""}, "r", "Wrap")
    outer := Func1([Step("call", {fn: "Wrap", args: "a b", out: "x"})], , "x", "Outer")
    Eq("call", Runner(outer, [outer, inner]).RunAll(), "<a b>")
}

TestTrying() {
    p := {win: MakeWindow()}
    fn := Func1([Step("find", {start: "win", rows: [Row("Type", "ComboBox")], out: "combo"}), Step("getItems", {start: "combo", sel: NewSelector("self"), out: "items"})
        , Step("forList", {list: "{items}", out: "item"}), Step("say", {text: "{item}"}), Step("end"), Step("getText", {start: "nothing", sel: NewSelector("self"), out: "t"})], p)
    r := Runner(fn, [fn]), got := r.Try(2)
    Eq("try fills what it needs", got.note, "Ran step 1 first to fill combo. "), Eq("try", UiaKit.Join(got.value), "Ohio, Texas")
    Eq("try a loop", InStr(r.Try(3).note, "2 round(s)") > 0, 1), Eq("try sets the first", r.vars["item"], "Ohio")
    Throws("try without start", () => r.Try(6), "still empty")
    Eq("step into a loop", r.Step(3).next, 4), Eq("step back", r.Step(5).next, 3), Eq("round 2", r.Step(3).note, "Round 2 of 2.")
    Eq("step out", (r.Step(5), r.Step(3).next), 6)
}

TestCode() {
    fn := Func1([Step("window", {title: "Care", out: "win", wait: "5000"}), Step("ifExists", {start: "win", rows: [Row("Name", "Save")], wait: "100"})
        , Step("click", {start: "win", rows: [Row("Type", "Button"), Row("Name", "Save {acct}")], wait: "3000", fail: "return", note: "Save it"}), Step("else")
        , Step("waitGone", {start: "win", cond: '{Name:"Loading"}', wait: "-1", fail: "continue"}), Step("end")
        , Step("getText", {start: "win", sel: Sel("cell", {row: "2", col: "Mac"}), out: "mac", fail: "continue"})], {acct: "1"}, "mac", "GetMac")
    fn.note := "Reads the MAC"
    want := "
    (
; Reads the MAC
GetMac(acct) {
    mac := win := ""
    win := UiaKit.Window("Care", "contains", 5000)
    if UiaKit.Exists(UiaBy.Props(win, {Name: "Save"}), 100) {
        ; Save it
        try
            UiaKit.Click(UiaBy.Props(win, {Type: "Button", Name: "Save " acct}), "auto", 3000)
        catch
            return ""
    } else {
        try UiaKit.WaitGone(UiaBy.Props(win, {Name: "Loading"}), -1)
    }
    try
        mac := UiaKit.GetText(UiaBy.Cell(win, 2, "Mac"), 0)
    catch
        mac := ""
    return mac
}

)"
    Eq("code", Gen.Function(fn, &lines), want)
    Eq("lines of the steps", UiaKit.Join(lines), "4, 5, 6, 11, 12, 13, 14")
    Eq("no problems", CheckFunction(fn, [fn]).Length, 0)
}

TestChecks() {
    check := (steps, part, params := "", ret := "") => Eq("check " part, Finds(Func1(steps, params, ret), part), 1)
    check([Step("click", {start: "win", rows: [Row("Name", "a")]})], "Nothing is saved to the variable win")
    check([Step("click", {start: "win"})], "add a property", {win: 1})
    check([Step("ifValue")], "End of this is missing"), check([Step("end")], "no If"), check([Step("else")], "no If"), check([Step("break")], "inside a loop")
    check([Step("set", {out: "my var"})], "name of a variable"), check([Step("set", {out: "if"})], "name of a variable")
    check([Step("set", {value: "{foo}"})], "{foo} is not a variable")
    check([Step("click", {start: "win", cond: '{Nam:"x"}'})], "no property Nam", {win: 1})
    check([Step("click", {start: "win", cond: '{Name:acct}'})], "variable acct", {win: 1})
    check([Step("click", {start: "win", cond: '{Name:'})], "missing", {win: 1})
    check([Step("click", {start: "win", rows: [Row("Type", "Buton")]})], "no type Buton", {win: 1})
    check([Step("pause", {ms: "abc"})], "not a number"), check([Step("pause", {ms: ""})], "number is missing")
    check([Step("set")], "returns total", , "total")
    check([Step("call", {fn: "Nope"})], "Choose the function")
    Eq("name of AutoHotkey", Finds(Func1([], , , "MsgBox"), "name of a function"), 1)
}

Finds(fn, part) {
    for p in CheckFunction(fn, [fn])
        if InStr(p.text, part)
            return 1
    return 0
}

; Every step in the list has to give code that AutoHotkey reads, with a method
; that is there and takes that many values.
TestNames() {
    for list in [Catalog.PropNames(), Catalog.TypeNames(), Catalog.PatternNames()] {
        seen := Known(), twice := ""
        for name in list
            twice .= seen.Has(name) ? name " " : "", seen[name] := 1
        Eq("no name twice in list " A_Index, twice, "")
        Eq("list " A_Index " is not empty", list.Length > 10, 1)
    }
    r := Runner(Func1([Step("pause", {ms: "1"})]), []).Try(1)
    Eq("a pause has no result", r.value, "")
}

TestWindows() {
    at(act, kind, start := "win") {
        s := NewStep(act, start), s.sel := NewSelector(kind)
        return AimOf(s, Func1([Step("window", {title: "x", out: "win"}), Step("find", {out: "el"}), s]))
    }
    Eq("aim kept window", at("activate", "self"), "window"), Eq("aim title", at("waitExist", "window"), "window")
    Eq("aim of both, window", at("waitGone", "self"), "window"), Eq("aim of both, element", at("waitGone", "self", "el"), "element")
    Eq("aim element step", at("setText", "self"), "element"), Eq("aim old step", at("winClose", "props"), "element")
    Eq("titles", UiaKit.Join(TitleTries("a - Notepad", "Notepad", "notepad.exe"), "|"), "ahk_class Notepad ahk_exe notepad.exe|ahk_exe notepad.exe|a - Notepad ahk_exe notepad.exe|a - Notepad")
    Eq("titles, changing class", TitleTries("App", "HwndWrapper[App;;1-2]", "app.exe")[1], "ahk_exe app.exe")
    Eq("titles, dialog", TitleTries("Save as", "#32770", "app.exe")[1], "Save as ahk_exe app.exe")
    Eq("titles, store app", TitleTries("Calculator", "ApplicationFrameWindow", "ApplicationFrameHost.exe").Length, 2)

    ; a real window, of this script
    name := "UIA builder test window", g := Gui(, name), here := UiaBy.Window(name, "exact")
    Eq("window not there", UiaKit.Exists(here), 0), Eq("window gone", UiaKit.IsGone(here), 1), Eq("no windows", here.All().Length, 0)
    Throws("window wait", () => UiaKit.WindowTitle(here, 100), "Not found within 0.1 s: window UIA builder")
    SetTimer(() => g.Show("w200 h100 NA"), -200)
    Eq("window comes", IsObject(UiaKit.WaitExist(here, 5000)), 1), Eq("windows", here.All().Length, 1)
    Eq("window title", UiaKit.WindowTitle(UiaBy.Window("UIA builder", "starts"), 0), name)
    UiaKit.MoveWindow(here, 40, 50, , , 0), g.GetPos(&x, &y), Eq("window moved", x "," y, "40,50")
    UiaKit.SendToWindow(here, "{Shift}", 0)
    SetTimer(() => g.Destroy(), -200)
    Eq("window goes", UiaKit.WaitGone(here, 5000), 1)

    s := Step("winClose", {sel: Sel("window", {title: "Care {id}"}), wait: "5000"})
    fn := Func1([s], {id: "7"})
    Eq("window code", InStr(Gen.Function(fn), 'UiaKit.CloseWindow(UiaBy.Window("Care " id, "contains"), 5000)') > 0, 1)
    Eq("window step text", TargetText(s), 'Window "Care {id}"'), Eq("window step is fine", CheckFunction(fn, [fn]).Length, 0)
    s.sel.f.title := "", Eq("window without title", CheckFunction(fn, [fn])[1].text, "The title of the window to use is empty.")
}

TestEveryStep() {
    steps := [Step("browser", {out: "web"}), Step("window", {title: "x", out: "win"})]
    for e in Catalog.List {
        if (e.kind ~= "^(else|end|break|continue|call|return)$")
            continue
        s := NewStep(e.id, e.t = 2 ? "web" : e.t = 1 ? "win" : "")
        if (e.t = 1)
            s.sel := NewSelector("text"), s.sel.f.text := "x"
        if (e.kind = "code")
            s.args.code := "Sleep(1)`nSleep(2)"
        steps.Push(s)
        if (e.kind = "while" || e.kind = "for")
            steps.Push(Step("break"))
        if (e.kind = "if")
            steps.Push(Step("else"))
        if (e.kind ~= "^(if|for|while)$")
            steps.Push(Step("end"))
        if (e.m != "") {
            n := (e.t ? 1 : 0) + (e.wait = "" ? 0 : 1)
            for a in e.args
                n += a.key = "neg" || a.key = "limit" ? 0 : 1
            method := UiaKit.%e.m%           ; the first parameter is UiaKit itself
            Eq("method " e.m, n + 1 >= method.MinParams && n + 1 <= method.MaxParams, 1)
        }
    }
    for sel in Catalog.Selectors {
        s := NewStep("find", "win"), s.sel := NewSelector(sel.id), s.out := "el" A_Index, s.fail := StepEditor.FailIds[Mod(A_Index, 2) + 1]
        if (sel.id = "props")
            s.sel.rows := [Row("Name", "a `; b", "ends with"), Row("Type", "Button", "is not")]
        s.sel.last := Mod(A_Index, 2), s.sel.scope := "Children"
        steps.Push(s)
        if sel.by {
            n := sel.fields.Length + (sel.HasOwnProp("noStart") ? 0 : 1) + (sel.by = "Props" ? 1 : 0) + (sel.id = "props" ? 1 : 0)
            method := UiaBy.%sel.by%
            Eq("way " sel.id, n + 1 >= method.MinParams && n + 1 <= method.MaxParams, 1)
        }
    }
    text := "", el := "", items := "", place := ""
    fn := Func1(steps, {text: "", el: "", items: "", place: ""}, "", "Everything")
    for p in CheckFunction(fn, [fn])
        if (p.bad && !InStr(p.text, "is empty") && !InStr(p.text, "no property"))
            Eq("everything has no problem", p.step ": " p.text " (" fn.steps[p.step || 1].act ")", "")
    dir := A_Temp "\UiaFunctionBuilderTest"
    try DirDelete(dir, 1)
    DirCreate(dir)
    ExportFunctions([fn], dir "\Out.ahk", A_ScriptDir "\Lib")
    for name in ["UIA.ahk", "UIA_Browser.ahk", "UiaKit.ahk"]
        Eq("exported " name, !!FileExist(dir "\Lib\" name), 1)
    WriteFile(dir "\Use.ahk", '#Include "Out.ahk"`n#Include <UIA>`nFileAppend(Everything is Func, A_ScriptDir "\ok.txt")`nExitApp')
    code := RunWait('"' A_AhkPath '" /ErrorStdOut "' dir '\Use.ahk"', dir)
    Eq("the exported file loads", code = 0 && FileExist(dir "\ok.txt") ? FileRead(dir "\ok.txt") : "exit code " code, 1)

    ; and the code gives the same as running the steps here
    fn := Func1([Step("repeat", {times: "3", out: "i"}), Step("ifValue", {a: "{i}", op: "equals", b: "{skip}"}), Step("continue"), Step("end")
        , Step("put", {field: "N{i}", value: 'a"``;{i} `; é', out: "rec"}), Step("code", {code: "n := i * 2"}), Step("addTo", {value: "{rec}", out: "all"}), Step("end")
        , Step("extract", {text: "id 0042x", regex: "\d+", out: "num"})], {skip: "2"}, "num, rec", "Same")
    WriteFile(dir "\Same.ahk", '#Include "' A_ScriptDir '\Lib\UIA.ahk"`n#Include "' A_ScriptDir '\Lib\UiaKit.ahk"`nFileAppend(UiaKit.ToText(Same("2")), A_ScriptDir "\same.txt", "UTF-8-RAW")`nExitApp`n' Gen.File([fn], []))
    RunWait('"' A_AhkPath '" /ErrorStdOut "' dir '\Same.ahk"', dir)
    fn.steps[6].on := 0
    Eq("code and steps agree", FileExist(dir "\same.txt") ? StrReplace(FileRead(dir "\same.txt", "UTF-8"), "`r") : "no result", UiaKit.ToText(Runner(fn, [fn]).RunAll()))
    WriteFile(dir "\Test.ahk", TestScript(fn, [fn], A_ScriptDir "\Lib"))
    Eq("the test script loads", RunWait('"' A_AhkPath '" /ErrorStdOut /validate "' dir '\Test.ahk"', dir), 0)
    DirDelete(dir, 1)
}

TestSaving() {
    fn := Func1([Step("click", {start: "win", rows: [Row("Name", 'a "b"')]}), Step("code", {code: "x := 1`ny := 2"})], {win: "1"})
    text := Json.Dump({functions: [fn]}), back := Json.Load(text).functions[1]
    for s in back.steps
        FixStep(s)
    Eq("saved and opened", Gen.Function(back), Gen.Function(fn))
    old := Json.Load('{"act": "click", "start": "w", "sel": {"kind": "props", "rows": [], "f": {}}, "args": {}}')
    Eq("missing parts get defaults", FixStep(old).args.how old.fail old.sel.index, "autostop1")
}

for test in [TestTexts, TestJson, TestConditions, TestFinding, TestKit, TestWaiting, TestRunning, TestTrying, TestCode, TestChecks, TestNames, TestWindows, TestEveryStep, TestSaving]
    try test()
    catch Any as err
        Failures .= "`n" test.Name " stopped: " (err is Error ? err.Message " " err.Extra " (" err.What ", " err.File ":" err.Line ")`n" err.Stack : "?")

Report := Passed " tests passed." (Failures = "" ? "" : "`n`nFAILED:" Failures)
if (A_Args.Length && A_Args[1] = "/quiet")
    WriteFile(A_ScriptDir "\UiaFunctionBuilderTest.log", Report)
else
    MsgBox(Report, "UIA Function Builder tests")
ExitApp(Failures = "" ? 0 : 1)
