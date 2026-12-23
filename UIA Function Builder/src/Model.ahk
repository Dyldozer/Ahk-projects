#Requires AutoHotkey v2.0

; =============================================================================
;  What the window works with: functions made of steps, their code, the checks
;  on them, and running them step by step. Nothing here needs a window.
;
;  function  {name, note, params: [{name, value}], ret, steps: [step]}
;  step      {act, on, note, start, sel, args: {key: text}, out, wait, fail}
;  sel       {kind, rows: [{p, op, v, cs}], any, f: {key: text}, index, scope, last}
;  fail      stop, continue, next or return
; =============================================================================

; ---------------------------- JSON -------------------------------------------

class Json {
    static Dump(v, indent := "") {
        next := indent "  "
        if (v is Array) {
            if !v.Length
                return "[]"
            out := ""
            for item in v
                out .= (A_Index = 1 ? "" : ",") "`n" next Json.Dump(item, next)
            return "[" out "`n" indent "]"
        }
        if IsObject(v) {
            out := ""
            for k, item in v.OwnProps()
                out .= (A_Index = 1 ? "" : ",") "`n" next Json.Dump(k) ": " Json.Dump(item, next)
            return out = "" ? "{}" : "{" out "`n" indent "}"
        }
        if (v is Number)
            return String(v)
        for pair in [["\", "\\"], ['"', '\"'], ["`n", "\n"], ["`r", "\r"], ["`t", "\t"]]
            v := StrReplace(v, pair[1], pair[2])
        while RegExMatch(v, "[\x00-\x1F]", &m)
            v := StrReplace(v, m[0], Format("\u{:04x}", Ord(m[0])))
        return '"' v '"'
    }

    static Load(text) {
        pos := 1
        value := Json._Value(text, &pos)
        Json._Skip(text, &pos)
        if (pos <= StrLen(text))
            Json._Bad(pos)
        return value
    }

    static _Skip(text, &pos) => pos := RegExMatch(text, "[^\s\x{FEFF}]", , pos) || StrLen(text) + 1

    static _Bad(pos) {
        throw ValueError("This is not a project file (position " pos ").")
    }

    static _Value(text, &pos) {
        Json._Skip(text, &pos)
        c := SubStr(text, pos, 1)
        if (c = "{") {
            out := {}, pos++
            loop {
                Json._Skip(text, &pos)
                if (SubStr(text, pos, 1) = "}")
                    return (pos++, out)
                if (A_Index > 1) {
                    if (SubStr(text, pos, 1) != ",")
                        Json._Bad(pos)
                    pos++, Json._Skip(text, &pos)
                }
                key := Json._String(text, &pos), Json._Skip(text, &pos)
                if (SubStr(text, pos, 1) != ":")
                    Json._Bad(pos)
                pos++, out.DefineProp(key, {Value: Json._Value(text, &pos), Enumerable: 1, Configurable: 1, Writable: 1})
            }
        }
        if (c = "[") {
            out := [], pos++
            loop {
                Json._Skip(text, &pos)
                if (SubStr(text, pos, 1) = "]")
                    return (pos++, out)
                if (A_Index > 1) {
                    if (SubStr(text, pos, 1) != ",")
                        Json._Bad(pos)
                    pos++
                }
                out.Push(Json._Value(text, &pos))
            }
        }
        if (c = '"')
            return Json._String(text, &pos)
        if RegExMatch(text, "A)(true|false|null|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)", &m, pos) {
            pos += m.Len
            return m[0] = "true" ? 1 : m[0] = "false" ? 0 : m[0] = "null" ? "" : Number(m[0])
        }
        Json._Bad(pos)
    }

    static _String(text, &pos) {
        if !RegExMatch(text, 'As)"((?:[^"\\]|\\.)*+)"', &m, pos)
            Json._Bad(pos)
        pos += m.Len, raw := m[1], out := "", at := 1
        while (found := InStr(raw, "\", , at)) {
            out .= SubStr(raw, at, found - at), c := SubStr(raw, found + 1, 1), at := found + 2
            switch c, 1 {
                case "n": out .= "`n"
                case "r": out .= "`r"
                case "t": out .= "`t"
                case "b": out .= "`b"
                case "f": out .= "`f"
                case "u": out .= Chr("0x" SubStr(raw, at, 4)), at += 4
                default: out .= c
            }
        }
        return out SubStr(raw, at)
    }
}

; ---------------------------- TEXTS WITH {VARIABLES} -------------------------
; {name}, {rec[Field]}, {row[2]} and {place.x} are values, but only when the
; function has that variable: {Enter} stays the key it is.

class Txt {
    ; [{lit: "text"}, {name: "row", path: [["[]", 2]]}]
    static Parts(text, known) {
        out := [], pos := 1, lit := ""
        while RegExMatch(text, "\{([A-Za-z_]\w*)((?:\.[A-Za-z_]\w*|\[[^\[\]{}]+\])*)\}", &m, pos) {
            lit .= SubStr(text, pos, m.Pos - pos)
            if known.Has(m[1]) {
                if (lit != "")
                    out.Push({lit: lit}), lit := ""
                out.Push({name: m[1], path: Txt._Path(m[2])})
            } else
                lit .= m[0]
            pos := m.Pos + m.Len
        }
        lit .= SubStr(text, pos)
        if (lit != "" || !out.Length)
            out.Push({lit: lit})
        return out
    }

    static _Path(text) {
        path := [], pos := 1
        while RegExMatch(text, "\.(\w+)|\[([^\]]+)\]", &m, pos) {
            key := Trim(m[2], " `"'")
            path.Push(m[1] != "" ? [".", m[1]] : ["[]", IsInteger(key) ? Integer(key) : key])
            pos := m.Pos + m.Len
        }
        return path
    }

    ; Words in braces that look like variables but are not.
    static Unknown(text, known) {
        out := [], pos := 1
        while RegExMatch(text, "\{([A-Za-z_]\w*)(?:[.\[][^{}]*)?\}", &m, pos) {
            if !known.Has(m[1])
                out.Push(m[1])
            pos := m.Pos + m.Len
        }
        return out
    }

    static Code(text, known) {
        out := ""
        for part in Txt.Parts(text, known)
            out .= (A_Index = 1 ? "" : " ") (part.HasOwnProp("lit") ? Txt.Quote(part.lit) : Txt.VarCode(part))
        return out
    }

    static VarCode(part) {
        code := part.name
        for p in part.path
            code .= p[1] = "." ? "." p[2] : "[" (p[2] is Integer ? p[2] : Txt.Quote(p[2])) "]"
        return code
    }

    ; A single {variable} gives its value as it is, so also a list or element.
    static Value(text, vars) {
        parts := Txt.Parts(text, vars)
        if (parts.Length = 1)
            return parts[1].HasOwnProp("lit") ? parts[1].lit : Txt.VarValue(parts[1], vars)
        out := ""
        for part in parts {
            v := part.HasOwnProp("lit") ? part.lit : Txt.VarValue(part, vars)
            if IsObject(v)
                throw TypeError("{" part.name "} is a " Type(v) " and can't be put inside a text.")
            out .= v
        }
        return out
    }

    static VarValue(part, vars) {
        v := vars[part.name]
        for p in part.path {
            if !IsObject(v)
                throw UnsetError("{" Txt.VarCode(part) "} can't be read: {" part.name "} is " (v = "" ? "empty" : "a text") ".")
            v := p[1] = "." ? v.%p[2]% : v[p[2]]
        }
        return v
    }

    ; `n, `t and `r typed in a box are a new line, a tab and a return.
    static Unescape(text) {
        if !InStr(text, "``")
            return text
        out := "", pos := 1
        while (at := InStr(text, "``", , pos)) {
            c := SubStr(text, at + 1, 1)
            out .= SubStr(text, pos, at - pos)
            switch c, 1 {
                case "n": out .= "`n"
                case "t": out .= "`t"
                case "r": out .= "`r"
                case "``": out .= "``"
                default: out .= "``" c
            }
            pos := at + 2
        }
        return out SubStr(text, pos)
    }

    static Quote(text) {
        for pair in [["``", "````"], ['"', '``"'], ["`n", "``n"], ["`r", "``r"], ["`t", "``t"]]
            text := StrReplace(text, pair[1], pair[2])
        return '"' RegExReplace(text, "(^|\s);", "$1``;") '"'
    }
}

; ---------------------------- CONDITIONS -------------------------------------
; Reads a UIA-v2 condition such as {Type:"Button", not:{Name:"Cancel"}} into
; nodes: {t: "str"|"num"|"var"|"obj"|"arr", v}. The value of a key can be a
; variable: {Name:account}. Texts can hold {variables} too.

class Cond {
    static Parse(text) {
        pos := 1
        node := Cond._Node(text, &pos)
        if (Cond._Peek(text, &pos) != "")
            Cond._Bad("There is something after the condition", text, pos)
        if (node.t != "obj" && node.t != "arr")
            throw ValueError("A condition looks like {Type:`"Button`", Name:`"OK`"}.")
        return node
    }

    static _Bad(why, text, pos) {
        throw ValueError(why ': "' SubStr(text, pos, 20) '"')
    }

    static _Peek(text, &pos) {
        pos := RegExMatch(text, "\S", , pos) || StrLen(text) + 1
        return SubStr(text, pos, 1)
    }

    static _Node(text, &pos) {
        c := Cond._Peek(text, &pos)
        if (c = "{" || c = "[") {
            close := c = "{" ? "}" : "]", items := [], seen := Map(), seen.CaseSense := "Off", pos++
            loop {
                if (Cond._Peek(text, &pos) = close)
                    return (pos++, {t: c = "{" ? "obj" : "arr", v: items})
                if (A_Index > 1) {
                    if (SubStr(text, pos, 1) != ",")
                        Cond._Bad("A comma or " close " is missing", text, pos)
                    pos++, Cond._Peek(text, &pos)
                }
                if (c = "[") {
                    items.Push(Cond._Node(text, &pos))
                    continue
                }
                if !RegExMatch(text, "A)(\w+)\s*:", &m, pos)
                    Cond._Bad('A property and ":" is missing', text, pos)
                if seen.Has(m[1])
                    throw ValueError(m[1] " is in the condition twice.")
                seen[m[1]] := 1, pos += m.Len
                items.Push([m[1], Cond._Node(text, &pos)])
            }
        }
        if (c = '"' || c = "'") {
            if !RegExMatch(text, "As)" c "((?:[^" c "``]|``.)*+)" c, &m, pos)
                Cond._Bad("The quotes are not closed", text, pos)
            pos += m.Len, raw := m[1]
            for pair in [['``"', '"'], ["``'", "'"], ["``;", ";"]]
                raw := StrReplace(raw, pair[1], pair[2])
            return {t: "str", v: Txt.Unescape(raw)}
        }
        if RegExMatch(text, "A)-?\d+(?:\.\d+)?", &m, pos)
            return (pos += m.Len, {t: "num", v: Number(m[0])})
        if RegExMatch(text, "iA)UIA\.\w+\.\w+", &m, pos)
            return (pos += m.Len, {t: "num", v: Cond._Constant(m[0]), code: m[0]})
        if RegExMatch(text, "A)[A-Za-z_]\w*", &m, pos) {
            pos += m.Len
            return m[0] = "true" ? {t: "num", v: 1} : m[0] = "false" ? {t: "num", v: 0} : {t: "var", v: m[0]}
        }
        Cond._Bad("A value is missing", text, pos)
    }

    static _Constant(name) {
        parts := StrSplit(name, ".")
        try
            return UIA.%parts[2]%.%parts[3]%
        throw ValueError("The UIA library has no " name ".")
    }

    static Code(node, known) {
        switch node.t {
            case "str": return Txt.Code(node.v, known)
            case "num": return node.HasOwnProp("code") ? node.code : String(node.v)
            case "var": return node.v
        }
        out := ""
        for item in node.v
            out .= (A_Index = 1 ? "" : ", ") (node.t = "obj" ? item[1] ": " Cond.Code(item[2], known) : Cond.Code(item, known))
        return node.t = "obj" ? "{" out "}" : "[" out "]"
    }

    static Value(node, vars) {
        switch node.t {
            case "str": return Txt.Value(node.v, vars)
            case "num": return node.v
            case "var":
                if !vars.Has(node.v)
                    throw UnsetError(node.v " in the condition is not a variable of this function. Texts need quotes.")
                return vars[node.v]
            case "arr":
                out := []
                for item in node.v
                    out.Push(Cond.Value(item, vars))
                return out
        }
        out := {}
        for item in node.v
            out.%item[1]% := Cond.Value(item[2], vars)
        return out
    }

    ; Names a condition uses as variables.
    static Vars(node, out := []) {
        if (node.t = "var")
            out.Push(node.v)
        else if (node.t = "arr" || node.t = "obj") {
            for item in node.v
                Cond.Vars(node.t = "arr" ? item : item[2], out)
        }
        return out
    }

    ; Property names the library does not know, which would only show when it runs.
    static BadProps(node, out := []) {
        static others := "i)^(index|i|scope|order|matchmode|mm|casesense|cs|operator|op|flags|not|startingElement)$"
        if (node.t = "arr") {
            for item in node.v
                Cond.BadProps(item, out)
        } else if (node.t = "obj")
            for item in node.v {
                if (item[2].t = "obj" || item[2].t = "arr") && !UIA.Property.HasOwnProp(item[1])
                    Cond.BadProps(item[2], out)
                else if !(item[1] ~= others) && !UIA.Property.HasOwnProp(item[1])
                    out.Push(item[1])
            }
        return out
    }

    ; ---- the rows of the "Its properties" table
    ; UIA-v2 matches everything between one pair of braces the same way, so rows
    ; that compare differently go in braces of their own.
    static FromRows(rows, any := 0) {
        plain := [], inner := [], nots := []
        for row in rows {
            r := Cond._Row(row)
            if any
                plain.Push(r.no ? Cond._Obj([["not", Cond._Obj(r.items)]]) : Cond._Obj(r.items))
            else if r.no
                nots.Push(Cond._Obj(r.items))
            else if (r.items.Length > 1)
                inner.Push(r.items)
            else
                plain.Push(r.items[1])
        }
        if any
            return plain.Length = 1 ? plain[1] : {t: "arr", v: plain}
        seen := Map(), seen.CaseSense := "Off", items := [], texts := 0
        for item in plain {
            if seen.Has(item[1])
                inner.Push([item])        ; the same property twice
            else
                seen[item[1]] := 1, items.Push(item), texts += Cond._IsText(item[1])
        }
        if (inner.Length = 1 && !texts && !seen.Has(inner[1][1][1]))
            items.Push(inner[1]*)
        else
            for extra in inner
                items.Push(["and" A_Index, Cond._Obj(extra)])
        if nots.Length
            items.Push(["not", nots.Length = 1 ? nots[1] : {t: "arr", v: nots}])
        return Cond._Obj(items)
    }

    static _Obj(items) => {t: "obj", v: items}

    static _IsText(prop) {
        try
            return UIA.PropertyVariantType[UIA.Property.%prop%] = 8
        return false
    }

    static _Row(row) {
        no := 0, mm := 0, v := row.v, prop := row.p, isText := Cond._IsText(prop)
        switch row.op {
            case "contains": mm := 2
            case "starts with": mm := 1
            case "ends with": mm := "RegEx", v := Cond._Literal(v) "$"
            case "matches regex": mm := "RegEx"
            case "is not": no := 1
            case "does not contain": no := 1, mm := 2
            case "does not match regex": no := 1, mm := "RegEx"
        }
        items := []
        if (isText || prop = "Type")
            items.Push([prop, {t: "str", v: v}])
        else if (Trim(v) ~= "i)^(yes|true)$")
            items.Push([prop, {t: "num", v: 1}])
        else if (Trim(v) ~= "i)^(no|false)$")
            items.Push([prop, {t: "num", v: 0}])
        else
            items.Push([prop, IsNumber(v) ? {t: "num", v: Number(v)} : {t: "str", v: v}])
        if (isText && mm)
            items.Push(["mm", mm = "RegEx" ? {t: "str", v: mm} : {t: "num", v: mm}])
        if (isText && !row.cs)
            items.Push(["cs", {t: "num", v: 0}])
        return {items: items, no: no}
    }

    static _Literal(text) => "\Q" StrReplace(text, "\E", "\E\\E\Q") "\E"
}

; ---------------------------- STEPS AND FUNCTIONS ----------------------------

NewFunction(name := "MyFunction") => {name: name, note: "", params: [], ret: "", steps: []}

NewSelector(kind := "self") {
    sel := {kind: kind, rows: [], any: 0, f: {}, index: 1, scope: "Descendants", last: 0}
    for f in Catalog.Selector(kind).fields
        sel.f.%f[1]% := f[4]
    return sel
}

NewStep(id, start := "") {
    e := Catalog.Get(id)
    step := {act: id, on: 1, note: "", start: start, sel: NewSelector(e.t = 1 ? "props" : "self"), args: {}, out: e.kind = "for" || e.out != "" ? e.out : ""
        , wait: e.wait, fail: "stop"}
    for a in e.args
        step.args.%a.key% := a.def
    ; for reading and checking, most of the time the window itself is not meant
    if (id = "activate" || id ~= "^win" || id = "dump" || id = "menu")
        step.sel := NewSelector("self")
    return step
}

; Variables that hold a window.
IsWindowVar(fn, name) {
    if (name != "")
        for step in fn.steps
            if (step.out = name && (step.act ~= "^(window|start|active|browser|forWindow)$" || step.act = "waitExist" && step.sel.kind = "window"))
                return true
    return false
}

; What a step works on: "window" or "element".
AimOf(step, fn) {
    e := Catalog.Get(step.act)
    if (step.sel.kind = "window")
        return "window"
    if (step.sel.kind != "self" || e.aim = "element")
        return "element"
    return e.aim = "window" || IsWindowVar(fn, step.start) ? "window" : "element"
}

; A project file from another version can miss parts: they get their defaults.
FixStep(step) {
    full := NewStep(step.act)
    for k, v in full.OwnProps()
        if !step.HasOwnProp(k)
            step.%k% := v
    for k, v in full.args.OwnProps()
        if !step.args.HasOwnProp(k)
            step.args.%k% := v
    sel := NewSelector(step.sel.kind)
    for k, v in sel.OwnProps()
        if !step.sel.HasOwnProp(k)
            step.sel.%k% := v
    for k, v in sel.f.OwnProps()
        if !step.sel.f.HasOwnProp(k)
            step.sel.f.%k% := v
    return step
}

CloneDeep(v) {
    if (v is Array) {
        out := []
        for item in v
            out.Push(CloneDeep(item))
        return out
    }
    if !IsObject(v)
        return v
    out := {}
    for k, item in v.OwnProps()
        out.%k% := CloneDeep(item)
    return out
}

; The variables of a function: name -> number of the first step that fills it
; (0 for its parameters).
KnownVars(fn) {
    known := Map()
    known.CaseSense := "Off"
    for p in fn.params
        known[p.name] := 0
    for step in fn.steps
        if (step.on && step.out != "" && !known.Has(step.out))
            known[step.out] := A_Index
    return known
}

; For every If and loop where its Else and End are: links[i] = {else, end, start}.
Blocks(steps, &problems := "") {
    links := Map(), open := [], problems := []
    for step in steps {
        if !step.on
            continue
        kind := Catalog.Get(step.act).kind
        switch kind {
            case "if", "while", "for":
                links[A_Index] := {kind: kind, start: A_Index, else: 0, end: 0}, open.Push(A_Index)
            case "else":
                if (!open.Length || links[open[-1]].kind != "if" || links[open[-1]].else)
                    problems.Push([A_Index, "This Else has no If before it."])
                else
                    links[open[-1]].else := A_Index, links[A_Index] := links[open[-1]]
            case "end":
                if !open.Length
                    problems.Push([A_Index, "This End has no If or loop before it."])
                else
                    links[A_Index] := links[open[-1]], links[open.Pop()].end := A_Index
            case "break", "continue":
                if !InLoop(links, open)
                    problems.Push([A_Index, "This only works inside a loop."])
        }
    }
    for i in open
        problems.Push([i, "The End of this is missing."])
    return links
}

InLoop(links, open) {
    for i in open
        if (links[i].kind != "if")
            return true
    return false
}

; How deep each step is, for the list and the code.
StepDepths(steps) {
    depth := 0, out := []
    for step in steps {
        kind := step.on ? Catalog.Get(step.act).kind : ""
        if (kind = "end" || kind = "else")
            depth := Max(depth - 1, 0)
        out.Push(depth)
        if (kind = "if" || kind = "for" || kind = "while" || kind = "else")
            depth++
    }
    return out
}

; ---------------------------- A STEP IN WORDS --------------------------------

StepText(step) {
    e := Catalog.Get(step.act), out := ""
    if (e.kind = "code")
        return "Code: " StrReplace(step.args.code, "`n", " | ")
    for a in e.args {
        if (a.type = "self")
            continue
        v := StrReplace(step.args.%a.key%, "`n", " | ")
        if (a.key = "neg") {
            if (v = "it is not so")
                out .= ", NOT"
        } else if (v != "" && !(a.type = "choice" && v = a.def && a.key != "op") && a.key != "limit")
            out .= (out = "" ? "" : a.key = "op" || (A_Index > 1 && e.args[A_Index - 1].key = "op") ? " " : ", ") v
    }
    return e.label (out = "" ? "" : ": " LTrim(out, ", "))
}

TargetText(step) {
    e := Catalog.Get(step.act)
    if !e.t
        return ""
    if (e.t = 2 || step.sel.kind = "self")
        return step.start
    s := Catalog.Selector(step.sel.kind), text := ""
    if (s.id = "props") {
        for r in step.sel.rows
            text .= (A_Index = 1 ? "" : step.sel.any ? " or " : ", ") (r.p = "Type" && r.op = "is" ? r.v : r.p " " (r.op = "is" ? "=" : r.op) ' "' r.v '"')
        if (step.sel.last)
            text .= ", the last"
        else if (step.sel.index != 1)
            text .= ", number " step.sel.index
    } else if (s.id = "window") {
        text := 'Window "' step.sel.f.title '"' (step.sel.f.match = "contains" ? "" : " (" step.sel.f.match ")")
    } else {
        for f in s.fields
            text .= (A_Index = 1 ? "" : " ") StrReplace(step.sel.f.%f[1]%, "`n", " > ")
        if (s.id != "cond")
            text := s.label (text = "" ? "" : ": " text)
    }
    return (s.HasOwnProp("noStart") ? "" : step.start " > ") text
}

; ---------------------------- CODE -------------------------------------------

class Gen {
    ; ---- one box

    static Num(text, known) {
        text := Trim(text)
        if (text = "")
            return '""'
        if IsNumber(text)
            return text
        if known.Has(text)
            return text
        parts := Txt.Parts(text, known)
        if (parts.Length = 1 && !parts[1].HasOwnProp("lit"))
            return Txt.VarCode(parts[1])
        throw ValueError('"' text '" is not a number or a variable.')
    }

    static Arg(a, text, known) {
        switch a.type {
            case "num": return Gen.Num(text, known)
            case "cond": return Trim(text) = "" ? '""' : Cond.Code(Cond.Parse(text), known)
            case "conds", "list":
                out := ""
                for line in Gen.Lines(text)
                    out .= (A_Index = 1 ? "" : ", ") (a.type = "list" ? Gen.ListItem(line, known) : Cond.Code(Cond.Parse(line), known))
                return "[" out "]"
            case "keys": return Txt.Code(text, known)
            case "text": return (a.key ~= "^(col|group|view)$" && IsInteger(text)) ? text : Txt.Code(Txt.Unescape(text), known)
            default: return Txt.Quote(text)
        }
    }

    static ListItem(line, known) => IsNumber(line) ? line : Txt.Code(Txt.Unescape(line), known)

    static Lines(text) {
        out := []
        for line in StrSplit(text, "`n", " `t`r")
            if (line != "")
                out.Push(line)
        return out
    }

    ; ---- where

    static Start(step) => step.start = "Desktop" ? "UiaKit.Desktop()" : step.start

    static Target(step, known) {
        e := Catalog.Get(step.act), sel := step.sel
        if (e.t = 2 || sel.kind = "self")
            return Gen.Start(step)
        s := Catalog.Selector(sel.kind), args := []
        if !s.HasOwnProp("noStart")
            args.Push(Gen.Start(step))
        if (s.id = "props")
            args.Push(Cond.Code(Cond.FromRows(sel.rows, sel.any), known))
        for f in s.fields {
            field := Catalog.Field(f)
            if (f[3] = "cond" && Trim(sel.f.%f[1]%) = "")
                continue
            args.Push(Gen.Arg(field, sel.f.%f[1]%, known))
        }
        if (s.by = "Props") && (opts := Gen.Opts(sel, known))
            args.Push(opts)
        return "UiaBy." s.by "(" Gen.List(args) ")"
    }

    static Opts(sel, known) {
        out := ""
        if sel.last
            out .= ", index: -1"
        else if (Trim(sel.index) != "1" && Trim(sel.index) != "")
            out .= ", index: " Gen.Num(sel.index, known)
        if (sel.scope != "Descendants")
            out .= ', scope: "' sel.scope '"'
        return out = "" ? "" : "{" SubStr(out, 3) "}"
    }

    static List(items) {
        out := ""
        for item in items
            out .= (A_Index = 1 ? "" : ", ") item
        return out
    }

    ; ---- one step, as one expression

    static Call(step, known) {
        e := Catalog.Get(step.act), args := []
        if e.t
            args.Push(Gen.Target(step, known))
        for a in e.args {
            if (a.key = "neg" || a.key = "limit")
                continue
            args.Push(a.type = "self" ? step.out : Gen.Arg(a, step.args.%a.key%, known))
        }
        if (e.wait != "")
            args.Push(Gen.Num(step.wait, known))
        return "UiaKit." e.m "(" Gen.List(args) ")"
    }

    static Expr(step, known) {
        switch Catalog.Get(step.act).kind {
            case "set": return Txt.Code(Txt.Unescape(step.args.value), known)
            case "call":
                args := []
                for line in Gen.Lines(step.args.args)
                    args.Push(Gen.ListItem(line, known))
                return step.args.fn "(" Gen.List(args) ")"
        }
        return Gen.Call(step, known)
    }

    ; The lines of one step, not indented.
    static Step(step, known, ret) {
        e := Catalog.Get(step.act), out := []
        no := step.args.HasOwnProp("neg") && step.args.neg = "it is not so" ? "!" : ""
        switch e.kind {
            case "if": return ["if " no Gen.Call(step, known) " {"]
            case "while": return ["while A_Index <= " Gen.Num(step.args.limit, known) " && " no Gen.Call(step, known) " {"]
            case "for": return ["for " step.out " in " Gen.Call(step, known) " {"]
            case "else": return ["} else {"]
            case "end": return ["}"]
            case "break", "continue": return [e.kind]
            case "return": return ["return " (step.args.value = "" ? ret : Txt.Code(Txt.Unescape(step.args.value), known))]
            case "code": return StrSplit(RTrim(step.args.code, " `t`r`n"), "`n", "`r")
        }
        self := e.args.Length && e.args[1].type = "self"
        line := (step.out = "" ? "" : step.out " := ") Gen.Expr(step, known)
        if (step.fail = "stop")
            return [line]
        if (step.fail = "continue" && (step.out = "" || self))
            return ["try " line]
        then := step.fail = "continue" ? step.out ' := ""' : step.fail = "next" ? "continue" : 'return ""'
        return ["try", "    " line, "catch", "    " then]
    }

    ; What the function gives back at its end.
    static Ret(fn) {
        names := Gen.RetNames(fn)
        if !names.Length
            return "1"
        if (names.Length = 1)
            return names[1]
        out := ""
        for name in names
            out .= (A_Index = 1 ? "" : ", ") name ": " name
        return "{" out "}"
    }

    static RetNames(fn) {
        out := []
        for name in StrSplit(fn.ret, [",", " ", ";"], " `t{}")
            if (name != "")
                out.Push(name)
        return out
    }

    ; lines: the line each step starts on, for showing the selected step.
    static Function(fn, &lines := "") {
        known := KnownVars(fn), ret := Gen.Ret(fn), depths := StepDepths(fn.steps), lines := []
        out := "", args := "", empty := "", n := 0
        put(text) => (out .= text "`n", n++)
        for line in StrSplit(fn.note, "`n", "`r")
            if (Trim(line) != "")
                put("; " Trim(line))
        for p in fn.params
            args .= (A_Index = 1 ? "" : ", ") p.name
        put(fn.name "(" args ") {")
        for name, i in known
            if (i && Catalog.Get(fn.steps[i].act).kind != "for")
                empty .= (empty = "" ? "" : " := ") name
        if (empty != "")
            put("    " empty ' := ""')
        lastKind := ""
        for step in fn.steps {
            pad := "    "
            loop depths[A_Index]
                pad .= "    "
            lines.Push(n + 1)
            for line in StrSplit(step.note, "`n", "`r")
                if (Trim(line) != "")
                    put(pad "; " Trim(line))
            if !step.on {
                put(pad "; (off) " StepText(step))
                continue
            }
            for line in Gen.Step(step, known, ret)
                put(pad line)
            lastKind := Catalog.Get(step.act).kind
        }
        if (lastKind != "return" || !fn.steps[-1].on)
            put("    return " ret)
        put("}")
        return out
    }

    ; A whole file. includes: the paths of the libraries.
    static File(fns, includes) {
        out := "#Requires AutoHotkey v2.0`n`n"
            . "; Made with the UIA Function Builder. Changes made here are lost when it exports again.`n"
            . "; Use it in a script with:  #Include " '"this file.ahk"' "`n"
            . "; If that script already includes UIA.ahk from another place, take the UIA line out here.`n`n"
        for path in includes
            out .= "#Include " path "`n"
        for fn in fns
            out .= "`n" Gen.Function(fn)
        return out
    }

    static UsesBrowser(fns) {
        for fn in fns
            for step in fn.steps
                if (step.on && step.act = "browser")
                    return true
        return false
    }
}

; ---------------------------- CHECKS -----------------------------------------

IsVarName(name) {
    static taken := "i)^(as|and|contains|false|in|is|IsSet|not|or|super|true|unset|this|if|else|loop|while|for|break|continue|return|throw|try|catch|finally|switch|case|default|goto|until|global|local|static|UIA|UiaKit|UiaBy|UIA_\w+|A_\w+)$"
    return name ~= "^[A-Za-z_]\w*$" && StrLen(name) < 200 && !(name ~= taken)
}

; Is it the name of a function or class that AutoHotkey itself has?
IsBuiltIn(name) {
    static classes := "i)^(Any|Array|BoundFunc|Buffer|Class|ClipboardAll|Closure|Com\w+|Enumerator|\w*Error|File|Float|Func|Gui|InputHook|Integer|Map|Menu|MenuBar|Number|Object|Primitive|RegExMatchInfo|String|VarRef)$"
    if (name ~= classes)
        return true
    try
        return %name% is Func && %name%.IsBuiltIn
    return false
}

; [{step, text, bad}]: bad ones keep the code from working, others are hints.
CheckFunction(fn, fns) {
    out := []
    say(step, text, bad := 1) => out.Push({step: step, text: text, bad: bad})
    known := KnownVars(fn), names := Map(), names.CaseSense := "Off"
    if !IsVarName(fn.name) || IsBuiltIn(fn.name)
        say(0, '"' fn.name '" can' "'" 't be the name of a function.')
    for other in fns
        if (other != fn && other.name = fn.name)
            say(0, "Two functions are called " fn.name ".")
    for p in fn.params {
        if !IsVarName(p.name)
            say(0, '"' p.name '" can' "'" 't be the name of a parameter.')
        if names.Has(p.name)
            say(0, "The parameter " p.name " is there twice.")
        if (p.name = fn.name)
            say(0, "The parameter " p.name " has the name of the function.")
        names[p.name] := 1
    }
    for name in Gen.RetNames(fn)
        if !known.Has(name)
            say(0, "The function returns " name ", but no step saves to it.")
    if !fn.steps.Length
        say(0, "There are no steps yet.", 0)
    links := Blocks(fn.steps, &problems)
    for p in problems
        say(p[1], p[2])
    hasCode := false
    for step in fn.steps
        hasCode := hasCode || (step.on && step.act = "code")
    for step in fn.steps {
        if !step.on
            continue
        i := A_Index
        for item in CheckStep(step, known, fn, fns)
            say(i, item.text, item.bad && !(hasCode && item.HasOwnProp("var")))
        if (step.fail = "next" && !StepInLoop(links, i))
            say(i, '"Next round" only works inside a loop.')
    }
    return out
}

StepInLoop(links, i) {
    for , b in links
        if (b.kind != "if" && b.start < i && i < b.end)
            return true
    return false
}

CheckStep(step, known, fn, fns) {
    e := Catalog.Get(step.act), out := []
    say(text, bad := 1) => out.Push({text: text, bad: bad})
    noVar(name) => out.Push({text: "Nothing is saved to the variable " name ".", bad: 1, var: 1})
    if (step.out != "") {
        if !IsVarName(step.out)
            say('"' step.out '" can' "'" 't be the name of a variable.')
        else if IsBuiltIn(step.out)
            say(step.out " is also an AutoHotkey function. That works, but another name is clearer.", 0)
        for other in fns
            if (other.name = step.out)
                say(step.out " is the name of a function in this project.")
    } else if (e.kind = "for" || e.kind = "set" || (e.args.Length && e.args[1].type = "self"))
        say("This needs a variable to save to.")
    noStart := e.t = 1 && Catalog.Selector(step.sel.kind).HasOwnProp("noStart")
    if (e.t && !noStart) {
        if (step.start = "")
            say(e.t = 2 ? "Choose the browser variable." : "Choose where to search: a window or an element.")
        else if (step.start != "Desktop" && !known.Has(step.start))
            noVar(step.start)
    }
    boxes := []
    if (e.t = 1) {
        if (step.sel.kind = "props") {
            if !step.sel.rows.Length
                say("Nothing says which element: add a property.")
            for r in step.sel.rows {
                if !UIA.Property.HasOwnProp(r.p)
                    say("There is no property " r.p ".")
                if (r.p = "Type" && !InStr(r.v, "{") && !UIA.Type.HasOwnProp(r.v))
                    say("There is no type " r.v ".")
                if (InStr(r.op, "regex") && !InStr(r.v, "{"))
                    try RegExMatch("", r.v)
                    catch
                        say("This regular expression has a mistake: " r.v)
                boxes.Push([{type: "text", key: "", label: r.p}, r.v])
            }
            if (step.sel.rows.Length = 1 && step.sel.rows[1].p = "Type" && !step.sel.last && step.sel.index = 1)
                say("Only the type is given: that finds the first " step.sel.rows[1].v ".", 0)
        }
        for f in Catalog.Selector(step.sel.kind).fields {
            field := Catalog.Field(f)
            if (field.type = "conds" && !Gen.Lines(step.sel.f.%field.key%).Length)
                say(field.label ": there is no condition.")
            boxes.Push([field, step.sel.f.%field.key%])
        }
        boxes.Push([{type: "num", key: "index", label: "Match number"}, step.sel.index])
    }
    for a in e.args
        boxes.Push([a, step.args.%a.key%])
    if (e.wait != "")
        boxes.Push([{type: "num", key: "wait", label: "Wait up to"}, step.wait])
    for box in boxes {
        a := box[1], text := box[2]
        switch a.type {
            case "num":
                try Gen.Num(text, known)
                catch Error as err
                    say(a.label ": " err.Message)
                if (Trim(text) = "" && !(step.act = "winMove" && a.key ~= "^[xywh]$"))
                    say(a.label ": a number is missing.")
            case "cond", "conds":
                for line in a.type = "cond" ? (Trim(text) = "" ? [] : [text]) : Gen.Lines(text) {
                    try node := Cond.Parse(line)
                    catch Error as err {
                        say(a.label ": " err.Message)
                        continue
                    }
                    for name in Cond.Vars(node)
                        if !known.Has(name)
                            noVar(name)
                    for name in Cond.BadProps(node)
                        say(a.label ": there is no property " name ".")
                    for name in Txt.Unknown(RegExReplace(line, "^\s*[\[{]|[\]}]\s*$"), known)
                        if InStr(line, '{' name '}')
                            say("{" name "} is not a variable, so it is searched for as it is.", 0)
                }
                if (a.type = "cond" && Trim(text) = "" && !(step.sel.kind = "walk"))
                    say(a.label ": there is no condition.")
            case "text", "list":
                for name in Txt.Unknown(text, known)
                    say("{" name "} is not a variable, so it is used as it is.", 0)
            case "fn":
                target := FindFunction(fns, text)
                if !target
                    say("Choose the function to call.")
                else if (Gen.Lines(step.args.args).Length != target.params.Length)
                    say(target.name " has " target.params.Length " parameter(s), but " Gen.Lines(step.args.args).Length " are given.")
            case "code":
                if (Trim(text, " `t`r`n") = "")
                    say("There is no code.", 0)
        }
    }
    if (step.act ~= "^(window|windowGone|ifWindow|forWindow|browser)$" && Trim(step.args.title) = "")
        say("The window title is empty.")
    if (e.t = 1 && step.sel.kind = "window" && Trim(step.sel.f.title) = "")
        say("The title of the window to use is empty.")
    return out
}

FindFunction(fns, name) {
    for fn in fns
        if (fn.name = name)
            return fn
    return 0
}

; ---------------------------- RUNNING ----------------------------------------

; Runs the steps here in the builder, with the same UiaKit calls as the code.
class Runner {
    __New(fn, fns, depth := 0) {
        this.fn := fn, this.fns := fns, this.depth := depth
        this.Reset()
    }

    Reset() {
        this.vars := Map(), this.vars.CaseSense := "Off"
        this.given := Map(), this.given.CaseSense := "Off"
        this.loops := Map(), this.result := "", this.done := false
        this.UseParams()
    }

    ; The test values of the parameters, and "" for what no step has saved yet, as
    ; in the code. Values the steps saved stay.
    UseParams() {
        for name in KnownVars(this.fn)
            if !this.vars.Has(name)
                this.vars[name] := ""
        for p in this.fn.params
            if (!this.given.Has(p.name) || this.given[p.name] !== p.value)
                this.vars[p.name] := this.given[p.name] := p.value
    }

    ; ---- the value of one box: the same rules as Gen

    Num(text) {
        text := Trim(text)
        if (text = "" || IsNumber(text))
            return text = "" ? "" : Number(text)
        v := this.vars.Has(text) ? this.vars[text] : Txt.Value(text, this.vars)
        if !IsNumber(v)
            throw TypeError('"' text '" is not a number' (this.vars.Has(text) && v = "" ? ": the variable is empty." : "."))
        return Number(v)
    }

    Arg(a, text) {
        switch a.type {
            case "num": return this.Num(text)
            case "cond": return Trim(text) = "" ? "" : Cond.Value(Cond.Parse(text), this.vars)
            case "conds", "list":
                out := []
                for line in Gen.Lines(text)
                    out.Push(a.type = "list" ? this.ListItem(line) : Cond.Value(Cond.Parse(line), this.vars))
                return out
            case "keys": return Txt.Value(text, this.vars)
            case "text": return (a.key ~= "^(col|group|view)$" && IsInteger(text)) ? Integer(text) : Txt.Value(Txt.Unescape(text), this.vars)
            default: return text
        }
    }

    ListItem(line) => IsNumber(line) ? Number(line) : Txt.Value(Txt.Unescape(line), this.vars)

    Start(step) {
        if (step.start = "Desktop")
            return UiaKit.Desktop()
        if (step.start = "")
            throw UiaKit.NoElement("Choose where to search: a window or an element.")
        if (!this.vars.Has(step.start) || !IsObject(this.vars[step.start]))
            throw UiaKit.NoElement("The variable " step.start " is still empty. Run the step that fills it first.")
        return this.vars[step.start]
    }

    Target(step) {
        e := Catalog.Get(step.act), sel := step.sel
        if (e.t = 2 || sel.kind = "self")
            return this.Start(step)
        s := Catalog.Selector(sel.kind), args := []
        if !s.HasOwnProp("noStart")
            args.Push(this.Start(step))
        if (s.id = "props")
            args.Push(Cond.Value(Cond.FromRows(sel.rows, sel.any), this.vars))
        for f in s.fields {
            if (f[3] = "cond" && Trim(sel.f.%f[1]%) = "")
                continue
            args.Push(this.Arg(Catalog.Field(f), sel.f.%f[1]%))
        }
        if (s.by = "Props") {
            index := sel.last ? -1 : Trim(sel.index) = "" ? 1 : this.Num(sel.index)
            args.Push({index: index, scope: sel.scope})
        }
        return UiaBy.%s.by%(args*)
    }

    Call(step) {
        e := Catalog.Get(step.act), args := []
        if e.t
            args.Push(this.Target(step))
        for a in e.args {
            if (a.key = "neg" || a.key = "limit")
                continue
            args.Push(a.type = "self" ? (this.vars.Has(step.out) ? this.vars[step.out] : "") : this.Arg(a, step.args.%a.key%))
        }
        if (e.wait != "")
            args.Push(this.Num(step.wait))
        return UiaKit.%e.m%(args*)
    }

    ; A step that does something. Gives back what it saved or returned.
    Do(step) {
        switch Catalog.Get(step.act).kind {
            case "set": value := Txt.Value(Txt.Unescape(step.args.value), this.vars)
            case "call": value := this.CallFunction(step)
            case "code": throw Error("Your own code can't be tried by itself. Use 'Test function', which runs the real code.")
            default:
                value := this.Call(step)
                if (Catalog.Get(step.act).out = "")     ; nothing worth telling
                    value := ""
        }
        value := IsSet(value) ? value : ""
        if (step.out != "")
            this.vars[step.out] := value
        return value
    }

    CallFunction(step) {
        fn := FindFunction(this.fns, step.args.fn)
        if !fn
            throw ValueError("There is no function " step.args.fn " in this project.")
        if (this.depth > 20)
            throw Error("The functions keep calling each other.")
        inner := Runner(fn, this.fns, this.depth + 1), values := Gen.Lines(step.args.args)
        for p in fn.params
            inner.vars[p.name] := A_Index <= values.Length ? this.ListItem(values[A_Index]) : ""
        return inner.RunAll()
    }

    Holds(step) {
        yes := this.Call(step) ? 1 : 0
        return step.args.HasOwnProp("neg") && step.args.neg = "it is not so" ? !yes : yes
    }

    ; ---- "Try it now": one step by itself, without going anywhere

    ; Gives {value, note}. Fills a missing window or element by running the step
    ; that makes it, when that step changes nothing.
    Try(i, used := "") {
        step := this.fn.steps[i], e := Catalog.Get(step.act)
        this.UseParams()
        note := this.Supply(i, IsObject(used) ? used : Map())
        switch e.kind {
            case "if", "while":
                yes := this.Holds(step)
                return {value: yes, note: note "It is " (yes ? "so: the steps below run." : "not so: the steps below are skipped.")}
            case "for":
                list := this.Call(step)
                if list.Length
                    this.vars[step.out] := list[1]
                return {value: list, note: note list.Length " round(s). " (list.Length ? step.out " is now the first one." : "")}
            case "else", "end", "break", "continue":
                return {value: "", note: "Nothing to try here: this only says where to go."}
            case "return":
                return {value: this.ReturnValue(step), note: note "The function would return this."}
        }
        return {value: this.Do(step), note: note}
    }

    Supply(i, used) {
        step := this.fn.steps[i], e := Catalog.Get(step.act), note := ""
        if (!e.t || step.start = "" || step.start = "Desktop" || Catalog.Selector(step.sel.kind).HasOwnProp("noStart"))
            return note
        if (this.vars.Has(step.start) && IsObject(this.vars[step.start]) && UiaKit._Alive(this.vars[step.start]))
            return note                   ; else it was never made, or the window was closed
        loop i - 1 {
            j := i - A_Index, maker := this.fn.steps[j], m := Catalog.Get(maker.act)
            if (!maker.on || maker.out != step.start || used.Has(j) || !(m.safe || m.kind = "for"))
                continue
            used[j] := 1
            this.Try(j, used)
            return "Ran step " j " first to fill " step.start ". "
        }
        return note
    }

    ReturnValue(step := "") {
        if (step && step.args.value != "")
            return Txt.Value(Txt.Unescape(step.args.value), this.vars)
        names := Gen.RetNames(this.fn)
        if !names.Length
            return 1
        if (names.Length = 1)
            return this.vars.Has(names[1]) ? this.vars[names[1]] : ""
        out := {}
        for name in names
            out.%name% := this.vars.Has(name) ? this.vars[name] : ""
        return out
    }

    ; ---- "Step": one step and where it goes next

    ; Runs step i. Gives {next, value, note}; next is 0 when the function is done.
    Step(i) {
        this.UseParams()
        steps := this.fn.steps, step := steps[i], value := "", note := "", next := i + 1
        if !step.on
            return this.At(next, "", "This step is off.")
        kind := Catalog.Get(step.act).kind, links := Blocks(steps, &problems)
        if problems.Length
            throw Error("Step " problems[1][1] ": " problems[1][2])
        switch kind {
            case "if":
                value := this.Holds(step), note := value ? "It is so." : "It is not so."
                if !value
                    next := (links[i].else || links[i].end) + 1
            case "else": next := links[i].end + 1       ; the If was so and is done
            case "end":
                if (links[i].kind != "if" && this.loops.Has(links[i].start))
                    next := links[i].start
            case "for":
                if !this.loops.Has(i)
                    this.loops[i] := {items: this.Call(step), at: 0}
                r := this.loops[i], r.at++
                if (r.at <= r.items.Length)
                    value := this.vars[step.out] := r.items[r.at], note := "Round " r.at " of " r.items.Length "."
                else
                    this.loops.Delete(i), next := links[i].end + 1, note := "The loop is done."
            case "while":
                if !this.loops.Has(i)
                    this.loops[i] := {at: 0}
                r := this.loops[i], r.at++
                if (r.at <= this.Num(step.args.limit) && (value := this.Holds(step)))
                    note := "Round " r.at "."
                else
                    this.loops.Delete(i), next := links[i].end + 1, note := "The loop is done."
            case "break", "continue": next := this.LeaveRound(links, i, kind = "break")
            case "return": value := this.result := this.ReturnValue(step), this.done := true, next := 0
            default:
                try
                    value := this.Do(step)
                catch UiaKit.Stopped
                    throw
                catch Error as err {
                    if (step.fail = "stop")
                        throw
                    note := "It failed (" err.Message ")"
                    if (step.fail = "continue") {
                        if (step.out != "" && !(Catalog.Get(step.act).args.Length && Catalog.Get(step.act).args[1].type = "self"))
                            this.vars[step.out] := ""
                        note .= ", going on."
                    } else if (step.fail = "next")
                        next := this.LeaveRound(links, i, false), note .= ", next round."
                    else
                        this.result := "", this.done := true, next := 0, note .= ", leaving the function."
                }
        }
        return this.At(next, value, note)
    }

    At(next, value, note) {
        if (next > this.fn.steps.Length) {
            next := 0
            if !this.done
                this.result := this.ReturnValue(), this.done := true
        }
        return {next: next, value: value, note: note}
    }

    LeaveRound(links, i, leave) {
        best := 0
        for , b in links
            if (b.kind != "if" && b.start < i && i < b.end && (!best || b.start > best.start))
                best := b
        if !best
            throw Error("This only works inside a loop.")
        for start in this.InnerLoops(best, links)
            this.loops.Delete(start)
        if leave {
            if this.loops.Has(best.start)
                this.loops.Delete(best.start)
            return best.end + 1
        }
        return this.loops.Has(best.start) ? best.start : best.end + 1
    }

    InnerLoops(block, links) {
        out := []
        for start in this.loops
            if (start > block.start && start < block.end)
                out.Push(start)
        return out
    }

    ; Runs everything from the top. onStep(i) before and onDone(i, result) after each.
    RunAll(onStep := "", onDone := "") {
        i := this.fn.steps.Length ? 1 : 0
        this.loops := Map(), this.done := false
        if !i
            return this.result := this.ReturnValue()
        while i {
            if UiaKit.StopNow
                throw UiaKit.Stopped("Stopped.")
            if onStep
                onStep(i)
            r := this.Step(i)
            if onDone
                onDone(i, r)
            i := r.next
        }
        return this.result
    }
}
