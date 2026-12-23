#Requires AutoHotkey v2.0

; =============================================================================
;  UiaKit - what the functions made with the UIA Function Builder run on
;
;  Needs UIA.ahk from https://github.com/Descolada/UIA-v2 (and UIA_Browser.ahk
;  for the browser methods). Include those yourself: the exported files do.
;
;  UiaBy  says where an element is, without looking for it yet.
;  UiaKit looks for it, waits for it and does something with it.
;
;      win := UiaKit.Window("Notepad", 5000)
;      UiaKit.Click(UiaBy.Props(win, {Type:"Button", Name:"Save"}), "auto", 5000)
;
;  Every "timeout" is in milliseconds. 0 looks once, -1 waits forever.
;  Whatever can't be found in time throws a TargetError.
; =============================================================================

class UiaBy {
    __New(text, one, all := 0) {
        this.Text := text, this._one := one, this._all := all
    }

    ; The element, or 0 when it is not there now.
    First() => UiaBy._Quiet(this._one, 0)

    ; Every element there now.
    All() {
        if this._all
            return UiaBy._Quiet(this._all, [])
        return (el := this.First()) ? [el] : []
    }

    ; An element that is not there, or went away while looking, is no error. A
    ; mistake in the condition is.
    static _Quiet(fn, missing) {
        try
            return fn() || missing
        catch TargetError, IndexError, UnsetError {
            return missing
        } catch OSError as err {
            UiaKit.LastError := err.Message
            return missing
        }
    }

    ; The element to start from: an element, or a UiaBy that is looked up again.
    static _Start(start) {
        if (start is UiaBy) {
            if !(el := start.First())
                throw TargetError("The element to start from was not found: " start.Text)
            return el
        }
        if !IsObject(start)
            throw UiaKit.NoElement("There is no window or element to start from.")
        return start
    }

    ; ---- the ways to find an element

    ; By its properties. opts: {index, scope, order}
    static Props(start, cond, opts := "") {
        o := IsObject(opts) ? opts : {}
        index := o.HasOwnProp("index") ? o.index : 1
        scope := o.HasOwnProp("scope") ? o.scope : "Descendants"
        order := o.HasOwnProp("order") ? o.order : 0
        return UiaBy(UiaKit.Describe(cond) (index = 1 ? "" : " number " index)
            , () => UiaBy._Start(start).FindElement(cond, scope, index, order)
            , () => UiaBy._Start(start).FindElements(cond, scope, order))
    }

    ; Any element that shows this text. The smallest one, so not the whole window.
    static Text(start, text) {
        cond := [{Name: text, mm: 2, cs: 0}, {ValueValue: text, mm: 2, cs: 0}]
        all := () => UiaKit._Sort(UiaBy._Start(start).FindElements(cond), (el) => UiaKit._Area(el))
        return UiaBy('text "' text '"', () => (found := all()).Length ? found[1] : 0, all)
    }

    ; A path copied from UIAViewer, or one such as "3,2" or "Button3,2".
    static Path(start, path) => UiaBy("path " path
        , () => UiaBy._Start(start).ElementFromPath(IsInteger(path) ? Integer(path) : path))

    ; One condition for each level of the tree, from the top down.
    static Route(start, conds) => UiaBy("route " UiaKit.Describe(conds)
        , () => UiaBy._Start(start).ElementFromPath(conds*))

    ; p = parent, 2 = 2nd child, +1 = next, -1 = previous: "p,+1,2"
    static Walk(start, path, cond := "") => UiaBy("walk " path
        , () => IsObject(cond) ? UiaBy._Start(start).WalkTree(path, cond) : UiaBy._Start(start).WalkTree(path))

    ; The closest element that is right of, below, left of or above another one,
    ; such as the box after a label.
    static Near(start, labelCond, side, cond) {
        all := () => UiaBy._NearAll(UiaBy._Start(start), labelCond, side, cond)
        return UiaBy(UiaKit.Describe(cond) " " side " " UiaKit.Describe(labelCond)
            , () => (found := all()).Length ? found[1] : 0, all)
    }

    static _NearAll(start, labelCond, side, cond) {
        label := start.FindElement(labelCond), a := label.BoundingRectangle
        found := [], far := Map()
        for el in start.FindElements(cond) {
            try b := el.BoundingRectangle
            catch
                continue
            if (b.r <= b.l || b.b <= b.t || (b.l = a.l && b.t = a.t && b.r = a.r && b.b = a.b))
                continue
            dist := UiaBy._Distance(a, b, side)
            if (dist = "")
                continue
            far[ObjPtr(el)] := dist, found.Push(el)
        }
        return UiaKit._Sort(found, (el) => far[ObjPtr(el)])
    }

    ; How far b is from a on that side, or "" when it is not there.
    static _Distance(a, b, side) {
        sameRow := Min(a.b, b.b) - Max(a.t, b.t) > 0
        sameCol := Min(a.r, b.r) - Max(a.l, b.l) > 0
        slack := 4                        ; borders may overlap a little
        switch side, 0 {
            case "right": return sameRow && b.l >= a.r - slack ? b.l - a.r : ""
            case "left":  return sameRow && b.r <= a.l + slack ? a.l - b.r : ""
            case "below": return sameCol && b.t >= a.b - slack ? b.t - a.b : ""
            case "above": return sameCol && b.b <= a.t + slack ? a.t - b.b : ""
            case "nearest":
                dx := Max(b.l - a.r, a.l - b.r, 0), dy := Max(b.t - a.b, a.t - b.b, 0)
                return Sqrt(dx * dx + dy * dy)
        }
        throw ValueError("The side must be right, left, below, above or nearest.", -1, side)
    }

    ; A cell of a table. Row 1 is the first; col is a number or a column header.
    static Cell(start, row, col) => UiaBy("cell " row ", " col
        , () => (g := UiaKit._Grid(UiaBy._Start(start)), g.GridPattern.GetItem(row - 1, UiaKit._Column(g, col) - 1)))

    ; The closest element around this one that matches, going up.
    static Around(start, cond) => UiaBy("around it " UiaKit.Describe(cond), () => UiaBy._Up(UiaBy._Start(start), cond))

    static _Up(el, cond) {
        loop {
            el := el.Parent               ; throws at the top
            if el.ValidateCondition(cond)
                return el
        }
    }

    static Selected(start) => UiaBy.Props(start, {SelectionItemIsSelected: 1})

    ; A classic control by its ClassNN, as Window Spy shows it.
    static Control(start, classNN) => UiaBy("control " classNN
        , () => UIA.ElementFromHandle(ControlGetHwnd(classNN, "ahk_id " UiaKit.Hwnd(UiaBy._Start(start)))))

    ; A window itself, by its title as in UiaKit.Window.
    static Window(title, match := "contains") {
        by := UiaBy("window " title, () => (hwnd := UiaKit._Win(title, match)) ? UIA.ElementFromHandle(hwnd) : 0
            , () => UiaKit.Windows(title, match))
        by.Titled := [title, match]          ; lets the window steps go without UIA
        return by
    }

    static Focused() => UiaBy("the focused element", () => UIA.GetFocusedElement())

    static Mouse() => UiaBy("the element under the mouse", () => UIA.SmallestElementFromPoint())

    ; x and y count from the top left corner of start, or of the screen when start is "".
    static Point(start, x, y) => UiaBy("point " x ", " y, () => UiaBy._AtPoint(start, x, y))

    static _AtPoint(start, x, y) {
        if (start != "")
            r := UiaBy._Start(start).BoundingRectangle, x += r.l, y += r.t
        return UIA.SmallestElementFromPoint(x, y)
    }
}

class UiaKit {
    static Tick := 50              ; pause between two looks, in milliseconds
    static StopNow := false        ; set by the builder's Stop button
    static LastError := ""

    class NoElement extends TargetError {
    }
    class Stopped extends Error {
    }

    ; ---------------------------- LOOKING AND WAITING ------------------------

    ; Calls fn until it returns something true. Always looks at least once.
    static Poll(fn, timeout) {
        end := A_TickCount + timeout
        loop {
            if UiaKit.StopNow
                throw UiaKit.Stopped("Stopped.")
            if (result := fn())
                return result
            if (timeout >= 0 && A_TickCount >= end)
                return 0
            Sleep(UiaKit.Tick)
        }
    }

    ; The element of a UiaBy, waiting for it if it has to. An element stays itself.
    static Get(target, timeout := 5000) {
        if !(target is UiaBy) {
            if !IsObject(target)
                throw UiaKit.NoElement("There is no element: the variable is empty.")
            return target
        }
        UiaKit.LastError := ""
        if !(el := UiaKit.Poll(() => target.First(), timeout))
            throw TargetError("Not found" UiaKit._Within(timeout) ": " target.Text
                . (UiaKit.LastError = "" ? "" : " (" UiaKit.LastError ")"), -2)
        return el
    }

    static _Within(timeout) => timeout > 0 ? " within " Round(timeout / 1000, 1) " s" : ""

    static Find(target, timeout := 5000) => UiaKit.Get(target, timeout)

    ; Every match as an array. Waits for the first one; none is an empty array.
    static FindAll(target, timeout := 0) {
        if !(target is UiaBy)
            return [UiaKit.Get(target)]
        found := []
        UiaKit.Poll(() => (found := target.All()).Length, timeout)
        return found
    }

    ; 1 when it is there, or comes within the time. Else 0, no error.
    static Exists(target, timeout := 0) {
        if (target is UiaBy)
            return UiaKit.Poll(() => target.First(), timeout) ? 1 : 0
        return UiaKit._Alive(target)
    }

    ; 1 when it is not there, or goes away within the time. Else 0, no error.
    static IsGone(target, timeout := 0) {
        return UiaKit.Poll(() => target is UiaBy ? !target.First() : !UiaKit._Alive(target), timeout) ? 1 : 0
    }

    static _Alive(el) {
        if !IsObject(el)
            return 0
        try {
            pid := el.ProcessId, r := el.BoundingRectangle
            return (r.r > r.l && r.b > r.t) ? 1 : 0
        }
        return 0
    }

    static WaitExist(target, timeout := -1) => UiaKit.Get(target, timeout)

    static WaitGone(target, timeout := -1) {
        if !UiaKit.IsGone(target, timeout)
            throw TargetError("Still there" UiaKit._Within(timeout) ": " UiaKit.Name(target), -1)
        return 1
    }

    ; Waits for one of several conditions and says which one came: 1, 2, 3...
    static WaitFirst(start, conds, timeout := -1) {
        which := 0
        look() {
            for cond in conds
                if UiaBy.Props(start, cond).First()
                    return which := A_Index
            return 0
        }
        if !UiaKit.Poll(look, timeout)
            throw TargetError("None of the " conds.Length " elements came" UiaKit._Within(timeout), -1)
        return which
    }

    static WaitCount(target, op, count, timeout := -1) {
        n := 0
        if !UiaKit.Poll(() => UiaKit.Compare(n := UiaKit.Count(target), op, count), timeout)
            throw TargetError("The number of elements is " n ", not " op " " count UiaKit._Within(timeout), -1)
        return n
    }

    ; Waits until a property compares as asked, and returns it.
    static WaitProp(target, prop, op, value, timeout := -1) {
        seen := ""
        look() {
            try seen := UiaKit.GetProp(target, prop, 0)
            catch TargetError, OSError, UnsetError
                return 0
            return UiaKit.Compare(seen, op, value)
        }
        if !UiaKit.Poll(look, timeout)
            throw TargetError(prop ' is "' UiaKit._Short(seen) '", not ' op ' "' value '"' UiaKit._Within(timeout), -1)
        return seen
    }

    ; Waits until a property is something else than it is now, and returns it.
    static WaitChange(target, prop, timeout := -1) {
        was := UiaKit.GetProp(target, prop), now := was
        look() {
            try now := UiaKit.GetProp(target, prop, 0)
            catch TargetError, OSError, UnsetError
                return 0
            return UiaKit._Same(now, was) ? 0 : 1
        }
        if !UiaKit.Poll(look, timeout)
            throw TargetError(prop ' stayed "' UiaKit._Short(was) '"' UiaKit._Within(timeout), -1)
        return now
    }

    ; Waits until the text, the place and the number of children stay the same.
    static WaitStill(target, quiet := 500, timeout := 10000) {
        last := "", since := A_TickCount
        look() {
            now := "gone"
            try {
                el := UiaKit.Get(target, 0), r := el.BoundingRectangle
                now := UiaKit.TextOf(el) "|" el.Children.Length "|" r.l "," r.t "," r.r "," r.b
            } catch TargetError, OSError, UnsetError
                now := "gone"
            if (now !== last)
                last := now, since := A_TickCount
            return now != "gone" && A_TickCount - since >= quiet
        }
        if !UiaKit.Poll(look, timeout)
            throw TargetError((last = "gone" ? "Not found" : "Still changing") UiaKit._Within(timeout) ": " UiaKit.Name(target), -1)
        return 1
    }

    static WaitState(target, state, wanted := "yes", timeout := -1) {
        want := UiaKit._Yes(wanted)
        if !UiaKit.Poll(() => UiaKit.Is(target, state) = want, timeout)
            throw TargetError("Not " (want ? "" : "un") state UiaKit._Within(timeout) ": " UiaKit.Name(target), -1)
        return 1
    }

    ; Waits while the mouse pointer shows the app is busy.
    static WaitCursor(timeout := 30000) {
        if !UiaKit.Poll(() => A_Cursor != "Wait" && A_Cursor != "AppStarting", timeout)
            throw TargetError("The mouse pointer still shows busy" UiaKit._Within(timeout), -1)
        return 1
    }

    static Pause(ms) => UiaKit.Poll(() => 0, Max(ms, 0))

    ; ---------------------------- WINDOWS ------------------------------------

    static Desktop() => UIA.GetRootElement()

    static ActiveWindow() => UIA.ElementFromHandle(WinGetID("A"))

    ; title: as in WinActivate, with ahk_exe, ahk_class and so on.
    ; match: how the title compares: contains, starts, exact or regex.
    static Window(title, match := "contains", timeout := 5000) {
        if !(hwnd := UiaKit._WaitWin(title, match, timeout))
            throw TargetError("No such window" UiaKit._Within(timeout) ": " title, -1)
        return UIA.ElementFromHandle(hwnd)
    }

    static WindowExists(title, match := "contains", timeout := 0) => UiaKit._WaitWin(title, match, timeout) ? 1 : 0

    static WindowGone(title, match := "contains", timeout := -1) {
        if !UiaKit.Poll(() => !UiaKit._Win(title, match), timeout)
            throw TargetError("The window is still there" UiaKit._Within(timeout) ": " title, -1)
        return 1
    }

    ; Every matching window, for a loop.
    static Windows(title, match := "contains") {
        found := []
        for hwnd in UiaKit._WinList(title, match)
            try found.Push(UIA.ElementFromHandle(hwnd))
        return found
    }

    ; Starts a program and waits for its window. If the window is already open it
    ; is used as it is.
    static Start(command, title, match := "contains", timeout := 15000) {
        if (title != "" && (hwnd := UiaKit._Win(title, match)))
            return UIA.ElementFromHandle(hwnd)
        Run(command)
        return title = "" ? "" : UiaKit.Window(title, match, timeout)
    }

    static _WaitWin(title, match, timeout) => UiaKit.Poll(() => UiaKit._Win(title, match), timeout)

    static _Win(title, match) {
        old := A_TitleMatchMode
        SetTitleMatchMode(UiaKit._Match(match))
        try
            return WinExist(title)
        finally
            SetTitleMatchMode(old)
    }

    static _WinList(title, match) {
        old := A_TitleMatchMode
        SetTitleMatchMode(UiaKit._Match(match))
        try
            return WinGetList(title)
        finally
            SetTitleMatchMode(old)
    }

    static _Match(match) {
        static modes := Map("starts", 1, "contains", 2, "exact", 3, "regex", "RegEx")
        if !modes.Has(match)
            throw ValueError("The match must be contains, starts, exact or regex.", -1, match)
        return modes[match]
    }

    ; The window an element belongs to.
    static Hwnd(target) {
        if !(hwnd := UiaKit.Get(target).WinId)
            throw TargetError("The window of this element was not found.", -1)
        return hwnd
    }

    static _WinOf(target, timeout) {
        if !(target is UiaBy && target.HasOwnProp("Titled"))
            return "ahk_id " UiaKit.Hwnd(UiaKit.Get(target, timeout))
        if !(hwnd := UiaKit._WaitWin(target.Titled[1], target.Titled[2], timeout))
            throw TargetError("Not found" UiaKit._Within(timeout) ": " target.Text, -2)
        return "ahk_id " hwnd
    }

    static Activate(target, timeout := 5000) {
        win := UiaKit._WinOf(target, timeout)
        WinActivate(win)
        if !WinWaitActive(win, , 3)
            throw TargetError("The window did not come to the front.", -1)
        return 1
    }

    static WindowState(target, state, timeout := 5000) {
        win := UiaKit._WinOf(target, timeout)
        switch state, 0 {
            case "maximize": WinMaximize(win)
            case "minimize": WinMinimize(win)
            case "restore": WinRestore(win)
            case "hide": WinHide(win)
            case "show": WinShow(win)
            case "always on top": WinSetAlwaysOnTop(1, win)
            case "not on top": WinSetAlwaysOnTop(0, win)
            default: throw ValueError("Unknown window state.", -1, state)
        }
    }

    ; "" leaves a number as it is.
    static MoveWindow(target, x := "", y := "", w := "", h := "", timeout := 5000) {
        win := UiaKit._WinOf(target, timeout)
        WinMove(x = "" ? unset : x, y = "" ? unset : y, w = "" ? unset : w, h = "" ? unset : h, win)
    }

    static CloseWindow(target, timeout := 5000) => WinClose(UiaKit._WinOf(target, timeout))

    static WindowTitle(target, timeout := 5000) => WinGetTitle(UiaKit._WinOf(target, timeout))

    ; ---------------------------- CLICKING -----------------------------------

    ; how: auto (whatever the element supports, without the mouse), invoke, default,
    ; left, right, middle, double, hover (with the mouse) or control (ControlClick).
    static Click(target, how := "auto", timeout := 5000) {
        el := UiaKit.Get(target, timeout)
        switch how, 0 {
            case "auto":
                if !el.Click()
                    UiaKit._ToView(el), el.Click("left")
            case "invoke": UiaKit._Pattern(el, "Invoke").Invoke()
            case "default": UiaKit._Pattern(el, "LegacyIAccessible").DoDefaultAction()
            case "left", "right", "middle": UiaKit._ToView(el), el.Click(how)
            case "double": UiaKit._ToView(el), el.Click("left", 2)
            case "control": el.ControlClick()
            case "hover":
                UiaKit._ToView(el), r := el.BoundingRectangle
                UiaKit._Mouse(() => MouseMove((r.l + r.r) // 2, (r.t + r.b) // 2))
            default: throw ValueError("Unknown way to click.", -1, how)
        }
    }

    ; x and y count from the top left corner of the element.
    static ClickAt(target, x, y, button := "left", timeout := 5000) {
        el := UiaKit.Get(target, timeout)
        UiaKit._ToView(el), UiaKit._Front(el), r := el.BoundingRectangle
        UiaKit._Mouse(() => Click(r.l + x, r.t + y, button))
    }

    static Drag(target, x, y, timeout := 5000) {
        el := UiaKit.Get(target, timeout)
        UiaKit._ToView(el), UiaKit._Front(el), r := el.BoundingRectangle
        cx := (r.l + r.r) // 2, cy := (r.t + r.b) // 2
        UiaKit._Mouse(() => MouseClickDrag("left", cx, cy, cx + x, cy + y, 10))
    }

    static DragTo(target, other, timeout := 5000) {
        r := UiaKit.Get(target, timeout).BoundingRectangle, o := UiaKit.Get(other, timeout).BoundingRectangle
        UiaKit.Drag(target, (o.l + o.r - r.l - r.r) // 2, (o.t + o.b - r.t - r.b) // 2, timeout)
    }

    static Wheel(target, side := "down", notches := 3, timeout := 5000) {
        el := UiaKit.Get(target, timeout), UiaKit._Front(el), r := el.BoundingRectangle
        key := Map("down", "WheelDown", "up", "WheelUp", "left", "WheelLeft", "right", "WheelRight")[side]
        UiaKit._Mouse(() => Click((r.l + r.r) // 2, (r.t + r.b) // 2, key, notches))
    }

    static _Mouse(fn) {
        old := A_CoordModeMouse
        CoordMode("Mouse", "Screen")
        try
            fn()
        finally
            CoordMode("Mouse", old)
    }

    static _ToView(el) {
        try
            if el.IsOffscreen
                el.ScrollItemPattern.ScrollIntoView(), Sleep(100)
    }

    static _Front(el) {
        try {
            win := "ahk_id " el.WinId
            if !WinActive(win)
                WinActivate(win), WinWaitActive(win, , 2)
        }
    }

    ; "File->Save As": opens each menu and clicks the last one.
    static Menu(target, path, timeout := 5000) {
        el := UiaKit.Get(target, timeout), pid := el.ProcessId
        parts := StrSplit(path, "->", " `t")
        for name in parts {
            if !(item := UiaKit.Poll(() => UiaKit._MenuItem(el, pid, name, A_Index = 1), timeout))
                throw TargetError("No menu item: " name, -1)
            opened := false
            if (A_Index < parts.Length)
                try item.ExpandCollapsePattern.Expand(), opened := true
            if !opened
                UiaKit.Click(item)
            Sleep(100)
        }
    }

    ; Menus open in windows of their own, so those are searched before the window.
    static _MenuItem(el, pid, name, inBar) {
        places := inBar ? [el] : []
        for hwnd in WinGetList("ahk_pid " pid)
            if (hwnd != el.WinId)
                try places.Push(UIA.ElementFromHandle(hwnd))
        if !inBar
            places.Push(el)
        for cond in [{Type: "MenuItem", Name: name, cs: 0}, {Type: "MenuItem", Name: name, mm: 1, cs: 0}]
            for place in places
                if (item := UiaBy.Props(place, cond).First())
                    return item
        return 0
    }

    static Focus(target, timeout := 5000) => UiaKit.Get(target, timeout).SetFocus()

    static Highlight(target, ms := 1500, timeout := 5000) => (UiaKit.Get(target, timeout).Highlight(ms), "")

    ; ---------------------------- TYPING -------------------------------------

    ; how: auto (sets the value; types when that is refused), value, type or paste.
    ; Some web pages only notice typing.
    static SetText(target, text, how := "auto", timeout := 5000) {
        el := UiaKit.Get(target, timeout), text := String(text)
        switch how, 0 {
            case "auto":
                try
                    return (el.ValuePattern.SetValue(text), "")
                try
                    if !el.IsValuePatternAvailable
                        return (el.LegacyIAccessiblePattern.SetValue(text), "")
                UiaKit._Fill(el, () => SendText(text))
            case "value": UiaKit._Pattern(el, "Value").SetValue(text)
            case "type": UiaKit._Fill(el, () => SendText(text))
            case "paste": UiaKit._Fill(el, () => UiaKit._Paste(text))
            default: throw ValueError("Unknown way to set the text.", -1, how)
        }
    }

    static _Fill(el, typeIt) {
        UiaKit._Front(el), el.SetFocus(), Sleep(50)
        Send("^a{Delete}")
        typeIt()
    }

    static _Paste(text) {
        if (text = "")
            return
        saved := ClipboardAll()
        A_Clipboard := text
        if ClipWait(2)
            Send("^v"), Sleep(200)
        A_Clipboard := saved
    }

    ; Adds text where the cursor is.
    static AddText(target, text, timeout := 5000) {
        el := UiaKit.Get(target, timeout)
        UiaKit._Front(el), el.SetFocus(), Sleep(50)
        SendText(text)
    }

    ; Keys as in AutoHotkey's Send, such as ^s or {Enter}.
    static SendKeys(target, keys, timeout := 5000) {
        el := UiaKit.Get(target, timeout)
        UiaKit._Front(el), el.SetFocus(), Sleep(50)
        Send(keys)
    }

    ; Sends keys to the window without bringing it to the front. Not every app listens.
    static SendToWindow(target, keys, timeout := 5000) {
        if (target is UiaBy && target.HasOwnProp("Titled"))
            return ControlSend(keys, , UiaKit._WinOf(target, timeout))
        el := UiaKit.Get(target, timeout)
        ControlSend(keys, , "ahk_id " (el.ControlId || UiaKit.Hwnd(el)))
    }

    static KeysToActive(keys) => Send(keys)

    ; ---------------------------- STATES AND CHOICES -------------------------

    ; Ticks or clears a check box, whatever it is now.
    static Check(target, wanted := "yes", timeout := 5000) {
        el := UiaKit.Get(target, timeout), want := UiaKit._Yes(wanted)
        if !el.IsTogglePatternAvailable {
            if !want
                throw TargetError("This can't be cleared: " UiaKit.Name(el), -1)
            UiaKit._Pattern(el, "SelectionItem").Select()
            return
        }
        toggle := UiaKit._Pattern(el, "Toggle")
        loop 3 {                          ; some have a third state
            if (toggle.ToggleState = want)
                return
            toggle.Toggle(), Sleep(50)
        }
        if (toggle.ToggleState != want)
            throw TargetError("The check box did not change: " UiaKit.Name(el), -1)
    }

    static Toggle(target, timeout := 5000) => UiaKit._Pattern(UiaKit.Get(target, timeout), "Toggle").Toggle()

    static Expand(target, wanted := "yes", timeout := 5000) {
        p := UiaKit._Pattern(UiaKit.Get(target, timeout), "ExpandCollapse")
        if (UiaKit._Yes(wanted) != (p.ExpandCollapseState = 1))
            UiaKit._Yes(wanted) ? p.Expand() : p.Collapse()
    }

    ; how: only (nothing else stays selected), add or remove.
    static Select(target, how := "only", timeout := 5000) {
        el := UiaKit.Get(target, timeout), p := UiaKit._Pattern(el, "SelectionItem")
        switch how, 0 {
            case "only": p.Select()
            case "add": p.AddToSelection()
            case "remove": p.RemoveFromSelection()
            default: throw ValueError("Unknown way to select.", -1, how)
        }
    }

    ; Picks an item of a combo box or list by its text, opening it if it has to.
    static Choose(target, item, timeout := 5000) {
        el := UiaKit.Get(target, timeout), pid := el.ProcessId, box := ""
        if el.IsExpandCollapsePatternAvailable
            try box := el.ExpandCollapsePattern, box.Expand(), Sleep(100)
        found := UiaKit.Poll(() => UiaKit._ListItem(el, pid, item), Min(timeout < 0 ? 5000 : timeout, 5000))
        if !found {
            if box
                try box.Collapse()
            throw TargetError('No item "' item '" in ' UiaKit.Name(el), -1)
        }
        try found.ScrollItemPattern.ScrollIntoView()
        done := false
        try found.SelectionItemPattern.Select(), done := true
        if !done
            UiaKit.Click(found)
        if box
            try box.Collapse()
    }

    ; An open list can be a window of its own.
    static _ListItem(el, pid, name) {
        conds := [{Name: name, cs: 0, kind: UiaKit._Types("ListItem", "DataItem", "TreeItem", "TabItem", "RadioButton", "MenuItem")}
            , {Name: name, cs: 0}]
        for cond in conds
            if (item := UiaBy.Props(el, cond).First())
                return item
        for hwnd in WinGetList("ahk_pid " pid)
            try
                if (hwnd != el.WinId && item := UiaBy.Props(UIA.ElementFromHandle(hwnd), conds[1]).First())
                    return item
        try {
            list := el.ItemContainerPattern.FindItemByProperty(0, UIA.Property.Name, name)
            if list {
                try list.VirtualizedItemPattern.Realize()
                return list
            }
        }
        return 0
    }

    ; An item of a list that only makes the items you can see.
    static FindItem(target, name, timeout := 5000) {
        el := UiaKit.Get(target, timeout), p := UiaKit._Pattern(el, "ItemContainer")
        if !(item := UiaKit.Poll(() => p.FindItemByProperty(0, UIA.Property.Name, name), timeout))
            throw TargetError("No item: " name, -1)
        try item.VirtualizedItemPattern.Realize()
        return item
    }

    static Realize(target, timeout := 5000) => UiaKit._Pattern(UiaKit.Get(target, timeout), "VirtualizedItem").Realize()

    ; Sliders, scroll bars and number boxes.
    static SetNumber(target, number, timeout := 5000) => UiaKit._Pattern(UiaKit.Get(target, timeout), "RangeValue").SetValue(number)

    static SetView(target, view, timeout := 5000) {
        p := UiaKit._Pattern(UiaKit.Get(target, timeout), "MultipleView")
        for id in p.GetSupportedViews()
            if (id = view || p.GetViewName(id) = view)
                return p.SetView(id)
        throw TargetError("No such view: " view, -1)
    }

    static Dock(target, side, timeout := 5000) => UiaKit._Pattern(UiaKit.Get(target, timeout), "Dock").SetDockPosition(side)

    ; what: move (x, y), resize (width, height), rotate (degrees) or zoom (percent).
    static Transform(target, what, a, b := 0, timeout := 5000) {
        p := UiaKit._Pattern(UiaKit.Get(target, timeout), "Transform")
        switch what, 0 {
            case "move": p.Move(a, b)
            case "resize": p.Resize(a, b)
            case "rotate": p.Rotate(a)
            case "zoom": p.Zoom(a)
            default: throw ValueError("Unknown transform.", -1, what)
        }
    }

    ; Any method of any pattern: UiaKit.Method(el, "Scroll", "SetScrollPercent", [50, -1])
    static Method(target, pattern, method, args, timeout := 5000) {
        list := []
        for arg in args
            list.Push(IsNumber(arg) ? Number(arg) : arg)
        return UiaKit._Pattern(UiaKit.Get(target, timeout), StrReplace(pattern, "Pattern")).%method%(list*)
    }

    ; ---------------------------- SCROLLING ----------------------------------

    static ScrollTo(target, timeout := 5000) => UiaKit._Pattern(UiaKit.Get(target, timeout), "ScrollItem").ScrollIntoView()

    static Scroll(target, side := "down", amount := "page", times := 1, timeout := 5000) {
        p := UiaKit._Pattern(UiaKit.Get(target, timeout), "Scroll")
        back := (side = "up" || side = "left"), page := (amount = "page")
        step := back ? (page ? 0 : 1) : (page ? 3 : 4)      ; UIA.ScrollAmount
        loop times {
            (side = "up" || side = "down") ? p.Scroll(step, -1) : p.Scroll(-1, step)
            Sleep(30)
        }
    }

    ; Percent from 0 to 100. -1 leaves that direction alone.
    static ScrollPercent(target, down := -1, across := -1, timeout := 5000) {
        UiaKit._Pattern(UiaKit.Get(target, timeout), "Scroll").SetScrollPercent(down, across)
    }

    ; Scrolls down page by page until an element comes, and returns it.
    static ScrollUntil(target, cond, pages := 50, timeout := 5000) {
        el := UiaKit.Get(target, timeout), p := UiaKit._Pattern(el, "Scroll"), by := UiaBy.Props(el, cond)
        loop pages + 1 {
            if (found := UiaKit.Poll(() => by.First(), 100))
                return found
            before := p.VerticalScrollPercent
            if (!p.VerticallyScrollable || before >= 100)
                break
            p.Scroll(3, -1), Sleep(100)
            if (p.VerticalScrollPercent = before)
                break
        }
        throw TargetError("Not found while scrolling: " by.Text, -1)
    }

    ; ---------------------------- READING ------------------------------------

    static GetText(target, timeout := 5000) => UiaKit.TextOf(UiaKit.Get(target, timeout))

    ; What a person would read: the content of a box, else the name.
    static TextOf(el) {
        type := name := ""
        try type := el.Type
        try name := el.Name
        ; the value of a link is its address, and of a check box or item often empty
        if (type != 50005) {
            try
                if (el.IsValuePatternAvailable && (value := el.ValuePattern.Value) != "")
                    return value
            if (type = 50004 || type = 50030) {
                try
                    if el.IsTextPatternAvailable
                        return el.TextPattern.DocumentRange.GetText()
                try
                    if el.IsValuePatternAvailable
                        return ""         ; an empty box: its name is only its label
                try
                    return el.LegacyIAccessiblePattern.Value
            }
            try
                if el.IsRangeValuePatternAvailable
                    return String(el.RangeValuePattern.Value)
        }
        return name
    }

    ; Any UIA property by name, and "Text" for what GetText gives.
    static GetProp(target, prop, timeout := 5000) => UiaKit.PropOf(UiaKit.Get(target, timeout), prop)

    static PropOf(el, prop) {
        switch prop, 0 {
            case "Text": return UiaKit.TextOf(el)
            case "Value":
                try
                    return el.Value
                return ""
            case "Type", "ControlType": return UiaKit.TypeName(el.Type)
            case "Location", "BoundingRectangle":
                r := el.BoundingRectangle
                return r.l "," r.t "," (r.r - r.l) "," (r.b - r.t)
            case "RuntimeId", "Id": return el.RuntimeId
            case "WinId": return el.WinId
        }
        value := el.GetPropertyValue(prop)
        if (value is ComObjArray) || (value is Array) {
            text := ""
            for v in value
                text .= (A_Index = 1 ? "" : ",") (IsObject(v) ? Type(v) : v)
            return text
        }
        return value
    }

    static TypeName(type) {
        try
            return UIA.Type[type]
        return String(type)
    }

    ; The same property of every match, as an array.
    static GetEach(target, prop := "Text", timeout := 0) {
        out := []
        for el in UiaKit.FindAll(target, timeout)
            try out.Push(UiaKit.PropOf(el, prop))
            catch
                out.Push("")
        return out
    }

    ; Everything that can be read inside an element, joined.
    static GetAllText(target, separator := "`n", timeout := 5000) {
        out := "", last := ""
        for part in UiaKit._Leaves(UiaKit.Get(target, timeout)) {
            if (part != "" && part !== last)
                out .= (out = "" ? "" : separator) part, last := part
        }
        return out
    }

    static _Leaves(el, depth := 0) {
        kids := []
        try kids := el.Children
        if !kids.Length
            return [UiaKit.TextOf(el)]
        out := []
        try
            if (el.Type = 50004 || el.Type = 50030) && el.IsTextPatternAvailable
                return [el.TextPattern.DocumentRange.GetText()]
        if (depth < 60)
            for kid in kids
                try out.Push(UiaKit._Leaves(kid, depth + 1)*)
        return out
    }

    ; The texts of the items of a list, combo box, tree, menu or tab strip.
    static GetItems(target, timeout := 5000) {
        el := UiaKit.Get(target, timeout), box := ""
        cond := UiaKit._Types("ListItem", "DataItem", "TreeItem", "TabItem", "MenuItem")
        items := UiaBy.Props(el, cond).All()
        if (!items.Length && el.IsExpandCollapsePatternAvailable) {
            try box := el.ExpandCollapsePattern, box.Expand(), Sleep(200)
            items := UiaBy.Props(el, cond).All()
        }
        out := []
        for item in items
            out.Push(UiaKit.TextOf(item))
        if box
            try box.Collapse()
        return out
    }

    ; The texts of the selected items.
    static GetSelected(target, timeout := 5000) {
        el := UiaKit.Get(target, timeout), out := []
        try items := el.SelectionPattern.GetSelection()
        catch
            items := UiaBy.Selected(el).All()
        for item in items
            out.Push(UiaKit.TextOf(item))
        return out
    }

    ; part: all, selected or visible.
    static GetDocText(target, part := "all", timeout := 5000) {
        p := UiaKit._Pattern(UiaKit.Get(target, timeout), "Text")
        ranges := part = "selected" ? p.GetSelection() : part = "visible" ? p.GetVisibleRanges() : [p.DocumentRange]
        out := ""
        for range in ranges
            out .= (A_Index = 1 ? "" : "`n") range.GetText()
        return out
    }

    ; Selects a piece of the text in a document or box.
    static SelectText(target, text, timeout := 5000) {
        p := UiaKit._Pattern(UiaKit.Get(target, timeout), "Text")
        range := 0
        try range := p.DocumentRange.FindText(text, false, true)
        if !range
            throw TargetError("The text was not found: " text, -1)
        range.Select()
        try range.ScrollIntoView()
    }

    static Count(target) => target is UiaBy ? target.All().Length : UiaKit._Alive(target)

    ; {x, y, w, h} on the screen.
    static GetPlace(target, timeout := 5000) {
        r := UiaKit.Get(target, timeout).BoundingRectangle
        return {x: r.l, y: r.t, w: r.r - r.l, h: r.b - r.t}
    }

    ; 1 or 0. An element that is not there is 0 for every state.
    static Is(target, state, timeout := 0) {
        try {
            el := UiaKit.Get(target, timeout)
            switch state, 0 {
                case "checked": return el.IsTogglePatternAvailable ? (el.TogglePattern.ToggleState = 1 ? 1 : 0)
                    : el.IsSelectionItemPatternAvailable ? (el.SelectionItemPattern.IsSelected ? 1 : 0) : 0
                case "selected": return el.IsSelectionItemPatternAvailable && el.SelectionItemPattern.IsSelected ? 1 : 0
                case "expanded": return el.IsExpandCollapsePatternAvailable && el.ExpandCollapsePattern.ExpandCollapseState = 1 ? 1 : 0
                case "enabled": return el.IsEnabled ? 1 : 0
                case "visible": return UiaKit._Alive(el) && !el.IsOffscreen ? 1 : 0
                case "focused": return el.HasKeyboardFocus ? 1 : 0
                case "read-only": return el.IsValuePatternAvailable && !el.ValuePattern.IsReadOnly ? 0 : 1
                case "empty": return UiaKit.TextOf(el) = "" ? 1 : 0
            }
        } catch TargetError, OSError, UnsetError
            return 0
        throw ValueError("Unknown state.", -1, state)
    }

    ; For an If: 0 when the element is not there.
    static PropIs(target, prop, op, value, timeout := 0) {
        try seen := UiaKit.GetProp(target, prop, timeout)
        catch TargetError, OSError, UnsetError
            return 0
        return UiaKit.Compare(seen, op, value)
    }

    ; The names of the patterns an element supports: what can be done with it.
    static Patterns(target, timeout := 5000) {
        el := UiaKit.Get(target, timeout), out := []
        for prop in UIA.Property.OwnProps()
            if RegExMatch(prop, "^Is(\w+?)PatternAvailable$", &m)
                try
                    if el.GetPropertyValue(prop)
                        out.Push(m[1])
        return out
    }

    ; The element and everything in it, for looking around.
    static Dump(target, timeout := 5000) => UiaKit.Get(target, timeout).DumpAll()

    ; ---------------------------- TABLES -------------------------------------

    static _Grid(el) {
        if el.IsGridPatternAvailable
            return el
        return el.FindElement({IsGridPatternAvailable: 1})
    }

    static _Headers(grid) {
        heads := []
        try heads := grid.TablePattern.GetColumnHeaders()
        if !heads.Length
            try heads := grid.FindElements({Type: "HeaderItem"})
        out := []
        for h in heads
            out.Push(Trim(UiaKit.TextOf(h)))
        return out
    }

    ; The number of a column that is given as a number or a header.
    static _Column(grid, col) {
        if IsInteger(col)
            return Integer(col)
        for name in UiaKit._Headers(grid)
            if (name = Trim(col))
                return A_Index
        throw UiaKit.NoElement("No column with the header " col)
    }

    ; form: "records" is one Map for each row, by header. "rows" is one array for each row.
    static GetTable(target, form := "records", timeout := 5000) {
        el := UiaKit.Get(target, timeout), rows := []
        try {
            grid := UiaKit._Grid(el), p := grid.GridPattern
            heads := UiaKit._Headers(grid), cols := p.ColumnCount
            loop p.RowCount {
                r := A_Index - 1, cells := []
                loop cols {
                    text := ""
                    try text := UiaKit.TextOf(p.GetItem(r, A_Index - 1))
                    cells.Push(text)
                }
                rows.Push(cells)
            }
        } catch TargetError, OSError, UnsetError {
            heads := [], rows := []       ; no grid: the items and what is in them
            for item in el.FindElements(UiaKit._Types("DataItem", "ListItem", "TreeItem"))
                rows.Push(UiaKit._Cells(item))
        }
        return form = "rows" ? rows : UiaKit._Records(rows, heads)
    }

    static _Records(rows, heads) {
        names := [], seen := Map()
        width := heads.Length
        for row in rows
            width := Max(width, row.Length)
        loop width {
            name := A_Index <= heads.Length && heads[A_Index] != "" ? heads[A_Index] : "Column " A_Index
            seen[name] := (seen.Has(name) ? seen[name] : 0) + 1
            names.Push(seen[name] = 1 ? name : name " " seen[name])
        }
        out := []
        for row in rows {
            rec := UiaKit.NewRecord()
            for name in names
                rec[name] := A_Index <= row.Length ? row[A_Index] : ""
            out.Push(rec)
        }
        return out
    }

    static _Cells(item) {
        cells := []
        for kid in item.Children
            cells.Push(UiaKit.TextOf(kid))
        return cells.Length ? cells : [UiaKit.TextOf(item)]
    }

    ; The texts of one row, given one element of a table or list.
    static GetCells(target, timeout := 5000) => UiaKit._Cells(UiaKit.Get(target, timeout))

    static GetCell(target, row, col, timeout := 5000) => UiaKit.TextOf(UiaKit.Get(UiaBy.Cell(target, row, col), timeout))

    ; The number of the first row that has this text in a column, else 0.
    static FindRow(target, col, op, value, timeout := 5000) {
        grid := UiaKit._Grid(UiaKit.Get(target, timeout)), p := grid.GridPattern, c := UiaKit._Column(grid, col) - 1
        loop p.RowCount
            try
                if UiaKit.Compare(UiaKit.TextOf(p.GetItem(A_Index - 1, c)), op, value)
                    return A_Index
        return 0
    }

    static RowCount(target, timeout := 5000) => UiaKit._Grid(UiaKit.Get(target, timeout)).GridPattern.RowCount

    ; ---------------------------- DATA ---------------------------------------

    static Compare(a, op, b) {
        if IsObject(a)
            a := UiaKit.Join(a, ",")
        a := String(a), b := String(b)
        switch op, 0 {
            case "equals": return a = b ? 1 : 0
            case "not equals": return a = b ? 0 : 1
            case "contains": return InStr(a, b) ? 1 : 0
            case "not contains": return InStr(a, b) ? 0 : 1
            case "starts with": return SubStr(a, 1, StrLen(b)) = b ? 1 : 0
            case "ends with": return b = "" || SubStr(a, -StrLen(b)) = b ? 1 : 0
            case "matches regex": return RegExMatch(a, b) ? 1 : 0
            case "is empty": return a = "" ? 1 : 0
            case "is not empty": return a = "" ? 0 : 1
        }
        x := UiaKit.ToNumber(a), y := UiaKit.ToNumber(b)
        if (x = "" || y = "")
            return 0
        switch op {
            case ">": return x > y ? 1 : 0
            case ">=": return x >= y ? 1 : 0
            case "<": return x < y ? 1 : 0
            case "<=": return x <= y ? 1 : 0
        }
        throw ValueError("Unknown comparison.", -1, op)
    }

    ; The first number in a text: "$1,234.50" is 1234.5. "" when there is none.
    static ToNumber(text) {
        if !RegExMatch(StrReplace(String(text), ","), "-?\s*\$?\s*(\d+(?:\.\d+)?|\.\d+)", &m)
            return ""
        return (SubStr(m[0], 1, 1) = "-" ? -1 : 1) * Number(m[1])
    }

    ; group: a number or a name. "" when nothing matches.
    static Extract(text, regex, group := 0) => RegExMatch(text, regex, &m) ? m[group] : ""

    static ExtractAll(text, regex, group := 0) {
        out := [], pos := 1
        while (pos := RegExMatch(text, regex, &m, pos))
            out.Push(m[group]), pos += Max(m.Len, 1)
        return out
    }

    static Replace(text, regex, with := "") => RegExReplace(text, regex, with)

    ; what: trim, one line, upper, lower, title or digits.
    static Clean(text, what := "trim") {
        switch what, 0 {
            case "trim": return Trim(text, " `t`r`n" Chr(160))
            case "one line": return Trim(RegExReplace(text, "[\s\x{A0}]+", " "))
            case "upper": return StrUpper(text)
            case "lower": return StrLower(text)
            case "title": return StrTitle(text)
            case "digits": return RegExReplace(text, "\D")
        }
        throw ValueError("Unknown way to clean.", -1, what)
    }

    static Split(text, separator := "`n") => StrSplit(text, separator, " `t`r")

    static Join(list, separator := ", ") {
        out := ""
        for k, v in list
            out .= (A_Index = 1 ? "" : separator) (IsObject(v) ? UiaKit._Short(v) : v)
        return out
    }

    static Size(list) => !IsObject(list) ? StrLen(list) : list is Map ? list.Count : list.Length

    static NewList() => []

    static NewRecord() {
        rec := Map()
        rec.CaseSense := "Off", rec.Default := ""
        return rec
    }

    ; Both return the list or record, and make it when the variable is still empty.
    static Add(list, value) {
        if !IsObject(list)
            list := []
        list.Push(value)
        return list
    }

    static Put(rec, field, value) {
        if !IsObject(rec)
            rec := UiaKit.NewRecord()
        rec[field] := value
        return rec
    }

    ; What a loop goes through.
    static Items(list) {
        if !IsObject(list)
            return list = "" ? [] : UiaKit.Split(list)
        out := []
        for k, v in list
            out.Push(v)
        return out
    }

    static Range(count) {
        out := []
        loop count
            out.Push(A_Index)
        return out
    }

    static SetClipboard(text) {
        A_Clipboard := text
        return ""
    }

    ; Presses keys that copy, such as ^c, and returns what was copied.
    static CopyWith(keys := "^c", timeout := 2000) {
        saved := ClipboardAll(), A_Clipboard := ""
        Send(keys)
        text := ClipWait(timeout / 1000) ? A_Clipboard : ""
        A_Clipboard := saved
        return text
    }

    static Time(format := "yyyy-MM-dd HH:mm:ss") => FormatTime(, format)

    static Say(text) => (MsgBox(UiaKit._Text(text)), "")

    ; A tip next to the mouse that goes away by itself.
    static Tip(text, ms := 2000) {
        ToolTip(UiaKit._Text(text))
        SetTimer(() => ToolTip(), -Max(ms, 1))
    }

    static _Text(value) => IsObject(value) ? UiaKit.ToText(value) : value

    ; Any value as text for people, lists and records with one part on each line.
    static ToText(value, indent := "") {
        if !IsObject(value)
            return String(value)
        out := "", next := indent "    "
        if (value is Array) {
            for v in value
                out .= "`n" indent A_Index ": " UiaKit.ToText(IsSet(v) ? v : "", next)
            return value.Length ? out : "(empty list)"
        }
        if (value is Map || Type(value) = "Object") {
            for k, v in (value is Map ? value : value.OwnProps())
                out .= "`n" indent k ": " UiaKit.ToText(v, next)
            return out = "" ? "(empty record)" : out
        }
        return UiaKit.Name(value)
    }

    ; ---------------------------- BROWSER ------------------------------------
    ; These take what UiaKit.Browser returns. It also works as a window to search in.

    static Browser(title, match := "contains", timeout := 5000) {
        if !(hwnd := UiaKit._WaitWin(title, match, timeout))
            throw TargetError("No such browser window" UiaKit._Within(timeout) ": " title, -1)
        name := "UIA_Browser"
        try
            maker := %name%
        catch
            throw Error("UIA_Browser.ahk is not included.", -1)
        return maker("ahk_id " hwnd)
    }

    static BrowserGo(web, url, timeout := 30000) {
        web.SetURL(url, true)
        return UiaKit.BrowserLoaded(web, "", timeout)
    }

    static BrowserLoaded(web, title := "", timeout := 30000) {
        if !web.WaitPageLoad(title, timeout, 300, 2, false)
            throw TargetError("The page did not finish loading" UiaKit._Within(timeout), -1)
        return 1
    }

    static BrowserPage(web) => web.GetCurrentDocumentElement()
    static BrowserUrl(web) => web.GetCurrentURL()
    static BrowserText(web) => web.GetAllText()
    static BrowserTabs(web) => web.GetAllTabNames()
    static BrowserTab(web, name, match := "contains") => (web.SelectTab(name, UiaKit._Match(match), false), "")
    static BrowserCloseTab(web, name := "", match := "contains") => web.CloseTab(name, UiaKit._Match(match), false)
    static BrowserKey(web, what) {
        switch what, 0 {
            case "back": web.Back()
            case "forward": web.Forward()
            case "reload": web.Reload()
            case "home": web.Home()
            case "new tab": web.NewTab()
            default: throw ValueError("Unknown browser button.", -1, what)
        }
    }
    static BrowserLinks(web) {
        out := []
        for link in web.GetAllLinks() {
            rec := UiaKit.NewRecord(), rec["Name"] := rec["Url"] := ""
            try rec["Name"] := link.Name
            try rec["Url"] := link.Value
            out.Push(rec)
        }
        return out
    }
    static BrowserJs(web, js) => (web.JSExecute(js), "")
    static BrowserJsGet(web, js) => web.JSReturnThroughClipboard(js)
    static BrowserJsClick(web, css) => (web.JSClickElement(css), "")
    static BrowserAlert(web, timeout := 3000) => web.GetAlertText(true, timeout)

    ; ---------------------------- SMALL PARTS --------------------------------

    static _Pattern(el, name) {
        try
            return el.%name%Pattern
        throw TargetError("This element does not support " name ": " UiaKit.Name(el), -2)
    }

    ; A condition for any of these types.
    static _Types(names*) {
        out := []
        for name in names
            out.Push({Type: name})
        return out
    }

    static _Yes(value) => (value = "yes" || value = 1) ? 1 : 0

    static _Same(a, b) => IsObject(a) || IsObject(b) ? a = b : String(a) == String(b)

    static _Area(el) {
        try {
            r := el.BoundingRectangle
            return (r.r - r.l) * (r.b - r.t) || 1.0e12       ; no size: last
        }
        return 1.0e12
    }

    ; Smallest number first; equal ones stay in order.
    static _Sort(list, number) {
        out := [], keys := []
        for item in list {
            key := number(item), at := keys.Length + 1
            while (at > 1 && keys[at - 1] > key)
                at--
            keys.InsertAt(at, key), out.InsertAt(at, item)
        }
        return out
    }

    ; An element in a few words.
    static Name(target) {
        if (target is UiaBy)
            return target.Text
        if !IsObject(target)
            return "nothing"
        type := "Element", name := ""
        try type := UiaKit.TypeName(target.Type)
        try name := target.Name
        return type (name = "" ? "" : ' "' UiaKit._Short(name, 40) '"')
    }

    static _Short(value, max := 60) {
        if IsObject(value) {
            if (value is Array)
                value := "[" value.Length "] " UiaKit.Join(value)
            else if (value is Map || Type(value) = "Object") {
                text := ""
                for k, v in (value is Map ? value : value.OwnProps())
                    text .= (A_Index = 1 ? "" : ", ") k ": " (IsObject(v) ? Type(v) : v)
                value := "{" text "}"
            } else
                value := UiaKit.Name(value)
        }
        value := StrReplace(StrReplace(String(value), "`r"), "`n", " ")
        return StrLen(value) > max ? SubStr(value, 1, max - 3) "..." : value
    }

    ; A condition as text.
    static Describe(cond) {
        if (cond is Array) {
            out := ""
            for c in cond
                out .= (A_Index = 1 ? "" : ", ") UiaKit.Describe(c)
            return "[" out "]"
        }
        if (Type(cond) = "Object") {
            out := ""
            for k, v in cond.OwnProps()
                out .= (A_Index = 1 ? "" : ", ") k ":" UiaKit.Describe(v)
            return "{" out "}"
        }
        return IsObject(cond) ? Type(cond) : cond is Number ? String(cond) : '"' cond '"'
    }
}
