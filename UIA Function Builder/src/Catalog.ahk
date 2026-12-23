#Requires AutoHotkey v2.0

; =============================================================================
;  Everything a step can do. One line here is one entry in the "Add step" list,
;  its boxes, its code and what "Try it now" runs: all call UiaKit.<m>.
;
;  m      method of UiaKit. It gets the target, then the args, then the timeout
;  t      0 no target, 1 an element, 2 a browser variable
;  args   [key, label, type, default, choices]
;         types: text, keys, num, choice, combo, cond, conds, list, code, self
;         (self: the current value of the variable that is saved to)
;  wait   the default timeout; without it the method has none
;  out    suggested name for the variable to save to; "" when nothing comes back
;  kind   do (default), if, while, for, or one with rules of its own in Model.ahk
;  aim    what a step with t 1 works on: element (default), window, or both
;  safe   changes nothing in the app: "Try it now" may run it to fill a variable
; =============================================================================

class Catalog {
    static Match := ["contains", "starts", "exact", "regex"]
    static Ops := ["equals", "not equals", "contains", "not contains", "starts with", "ends with"
        , "matches regex", ">", ">=", "<", "<=", "is empty", "is not empty"]
    static States := ["enabled", "visible", "checked", "selected", "expanded", "focused", "read-only", "empty"]

    static List := []
    static ById := Map()

    static __New() {
        M := this.Match, O := this.Ops, S := this.States
        title := ["title", "Window title or ahk_exe / ahk_class", "text", ""]
        match := ["match", "Title compares as", "choice", "contains", M]
        prop := ["prop", "Property", "prop", "Text"]
        op := ["op", "Compare", "choice", "equals", O]
        value := ["value", "Value", "text", ""]
        when := ["neg", "Go in when", "choice", "it is so", ["it is so", "it is not so"]]
        limit := ["limit", "At most this many rounds", "num", "100"]

        c := "Windows and apps"
        this.Add(c, "window", "Attach to a window", "Window", 0, [title, match], {wait: 5000, out: "win", safe: 1
            , help: "Most functions start with this. The other steps search inside the window it finds. Waits for the window if it is not open yet."})
        this.Add(c, "start", "Start an app or use it if it is open", "Start", 0, [["cmd", "Program or file", "text", ""], title, match], {wait: 15000, out: "win"
            , help: "Runs the program only when no window with that title is open."})
        this.Add(c, "active", "Use the active window", "ActiveWindow", 0, [], {out: "win", safe: 1
            , help: "While you try it here, the active window is this builder unless 'Hide while trying' is ticked."})
        this.Add(c, "windowGone", "Wait until a window is closed", "WindowGone", 0, [title, match], {wait: 30000})
        this.Add(c, "activate", "Bring a window to the front", "Activate", 1, [], {aim: "window", wait: 5000})
        this.Add(c, "winState", "Maximize, minimize, restore...", "WindowState", 1, [["state", "Do", "choice", "maximize", ["maximize", "minimize", "restore", "hide", "show", "always on top", "not on top"]]], {aim: "window", wait: 5000})
        this.Add(c, "winMove", "Move or resize a window", "MoveWindow", 1, [["x", "X (empty: as it is)", "num", ""], ["y", "Y", "num", ""], ["w", "Width", "num", ""], ["h", "Height", "num", ""]], {aim: "window", wait: 5000})
        this.Add(c, "winClose", "Close a window", "CloseWindow", 1, [], {aim: "window", wait: 5000})
        this.Add(c, "winTitle", "Read a window's title", "WindowTitle", 1, [], {aim: "window", wait: 5000, out: "title", safe: 1})

        c := "Find and check"
        this.Add(c, "find", "Find an element and keep it", "Find", 1, [], {wait: 5000, out: "el", safe: 1
            , help: "Keeps the element in a variable, so later steps can use it or search inside it."})
        this.Add(c, "findAll", "Find all matching elements", "FindAll", 1, [], {wait: 2000, out: "items", safe: 1
            , help: "Gives a list, empty when nothing matches. Use it in 'For each in a list'."})
        this.Add(c, "exists", "Check if an element or window is there", "Exists", 1, [], {aim: "both", wait: 0, out: "found", safe: 1
            , help: "Gives 1 or 0 and never stops the function. With a wait it gives the element time to come."})
        this.Add(c, "isGone", "Check if an element or window is gone", "IsGone", 1, [], {aim: "both", wait: 0, out: "gone", safe: 1})
        this.Add(c, "is", "Check a state (enabled, checked, visible...)", "Is", 1, [["state", "State", "choice", "enabled", S]], {aim: "both", wait: 0, out: "yes", safe: 1})
        this.Add(c, "propIs", "Compare a property", "PropIs", 1, [prop, op, value], {aim: "both", wait: 0, out: "yes", safe: 1})
        this.Add(c, "count", "Count matching elements", "Count", 1, [], {out: "count", safe: 1})
        this.Add(c, "scrollUntil", "Scroll down until an element comes", "ScrollUntil", 1, [["cond", "Condition of the element to look for", "cond", '{Name:""}'], ["pages", "At most this many pages", "num", "50"]], {wait: 5000, out: "el"
            , help: "The element of this step is the list or page that scrolls. For lists that only load what you can see."})
        this.Add(c, "findItem", "Find an item in a virtual list by name", "FindItem", 1, [["name", "Name of the item", "text", ""]], {wait: 5000, out: "el", safe: 1
            , help: "Asks the list itself for the item (ItemContainer pattern), also when it is not loaded yet."})
        this.Add(c, "highlight", "Show an element with a red frame", "Highlight", 1, [["ms", "Milliseconds", "num", "1500"]], {aim: "both", wait: 5000, safe: 1})
        this.Add(c, "patterns", "List what an element supports", "Patterns", 1, [], {aim: "both", wait: 5000, out: "patterns", safe: 1})
        this.Add(c, "dump", "Dump the element tree as text", "Dump", 1, [], {aim: "both", wait: 5000, out: "tree", safe: 1})

        c := "Wait"
        this.Add(c, "waitExist", "Wait until an element or window shows", "WaitExist", 1, [], {aim: "both", wait: 30000, out: "el", safe: 1
            , help: "When the time is up the function stops with an error, unless you choose something else under 'If it fails'."})
        this.Add(c, "waitGone", "Wait until an element or window disappears", "WaitGone", 1, [], {aim: "both", wait: 30000
            , help: "For loading texts, spinners and pop-ups."})
        this.Add(c, "waitFirst", "Wait for the first of several elements", "WaitFirst", 1, [["conds", "Conditions, one on each line", "conds", '{Name:"Saved"}`n{Name:"Error"}']], {aim: "both", wait: 30000, out: "which", safe: 1
            , help: "Gives 1, 2, 3...: which line came first. The element of this step is the window to look in."})
        this.Add(c, "waitState", "Wait for a state (enabled, checked...)", "WaitState", 1, [["state", "State", "choice", "enabled", S], ["wanted", "Wanted", "choice", "yes", ["yes", "no"]]], {aim: "both", wait: 30000})
        this.Add(c, "waitProp", "Wait until a property has a value", "WaitProp", 1, [prop, op, value], {aim: "both", wait: 30000, out: "text", safe: 1})
        this.Add(c, "waitChange", "Wait until a property changes", "WaitChange", 1, [prop], {aim: "both", wait: 30000, out: "text", safe: 1})
        this.Add(c, "waitCount", "Wait for a number of elements", "WaitCount", 1, [["op", "Compare", "choice", ">=", ["equals", ">", ">=", "<", "<="]], ["count", "Number", "num", "1"]], {wait: 30000, out: "count", safe: 1})
        this.Add(c, "waitStill", "Wait until an element stops changing", "WaitStill", 1, [["quiet", "Unchanged for (ms)", "num", "500"]], {aim: "both", wait: 10000, safe: 1})
        this.Add(c, "waitCursor", "Wait until the busy pointer is gone", "WaitCursor", 0, [], {wait: 30000, safe: 1})
        this.Add(c, "pause", "Pause", "Pause", 0, [["ms", "Milliseconds", "num", "500"]], {help: "Waiting for an element is faster and safer than a fixed pause."})

        c := "Click and mouse"
        this.Add(c, "click", "Click", "Click", 1, [["how", "How", "choice", "auto", ["auto", "invoke", "default", "left", "right", "double", "middle", "hover", "control"]]], {wait: 5000
            , help: "auto uses what the element supports (Invoke, Toggle, Expand, Select) and does not move the mouse. left, right, double, middle and hover do. control sends the click to the window."})
        this.Add(c, "clickAt", "Click a spot inside an element", "ClickAt", 1, [["x", "X from its left", "num", "5"], ["y", "Y from its top", "num", "5"], ["button", "Button", "choice", "left", ["left", "right", "middle"]]], {aim: "both", wait: 5000})
        this.Add(c, "drag", "Drag an element", "Drag", 1, [["x", "Pixels to the right", "num", "100"], ["y", "Pixels down", "num", "0"]], {wait: 5000})
        this.Add(c, "dragTo", "Drag an element onto a kept element", "DragTo", 1, [["other", "Kept element, such as {el}", "text", "{el}"]], {wait: 5000})
        this.Add(c, "wheel", "Turn the mouse wheel over an element", "Wheel", 1, [["side", "Direction", "choice", "down", ["down", "up", "left", "right"]], ["n", "Notches", "num", "3"]], {aim: "both", wait: 5000})
        this.Add(c, "menu", "Choose from a menu", "Menu", 1, [["path", "Menu path", "text", "File->Save"]], {aim: "both", wait: 5000
            , help: "The element of this step is the window or its menu bar."})
        this.Add(c, "focus", "Give an element the focus", "Focus", 1, [], {aim: "both", wait: 5000})

        c := "Type"
        this.Add(c, "setText", "Fill in a box", "SetText", 1, [["text", "Text", "text", ""], ["how", "How", "choice", "auto", ["auto", "value", "type", "paste"]]], {wait: 5000
            , help: "Replaces what is in the box. auto sets the value directly. If the app or web page does not notice, use type or paste. {name} puts in a variable."})
        this.Add(c, "addText", "Type text at the cursor", "AddText", 1, [["text", "Text", "text", ""]], {wait: 5000})
        this.Add(c, "keys", "Press keys in an element", "SendKeys", 1, [["keys", "Keys, such as ^s or {Enter}", "keys", "{Enter}"]], {aim: "both", wait: 5000})
        this.Add(c, "keysActive", "Press keys where the focus is", "KeysToActive", 0, [["keys", "Keys", "keys", "{Tab}"]], {})
        this.Add(c, "keysWindow", "Send keys to a window in the background", "SendToWindow", 1, [["keys", "Keys", "keys", "{Enter}"]], {aim: "window", wait: 5000, help: "Does not bring the window to the front. Not every app listens."})

        c := "Choose and change"
        this.Add(c, "check", "Tick or clear a check box", "Check", 1, [["wanted", "Ticked", "choice", "yes", ["yes", "no"]]], {wait: 5000, help: "Does nothing when it is already so. Also picks radio buttons."})
        this.Add(c, "toggle", "Toggle", "Toggle", 1, [], {wait: 5000})
        this.Add(c, "choose", "Choose an item in a combo box or list", "Choose", 1, [["item", "Text of the item", "text", ""]], {wait: 5000})
        this.Add(c, "select", "Select an item, row or tab", "Select", 1, [["how", "How", "choice", "only", ["only", "add", "remove"]]], {wait: 5000})
        this.Add(c, "expand", "Expand or collapse", "Expand", 1, [["wanted", "Open", "choice", "yes", ["yes", "no"]]], {wait: 5000})
        this.Add(c, "setNumber", "Set a slider or number", "SetNumber", 1, [["n", "Number", "num", "50"]], {wait: 5000})
        this.Add(c, "scrollTo", "Scroll an element into view", "ScrollTo", 1, [], {wait: 5000})
        this.Add(c, "scroll", "Scroll a list or page", "Scroll", 1, [["side", "Direction", "choice", "down", ["down", "up", "left", "right"]], ["amount", "Amount", "choice", "page", ["page", "line"]], ["times", "Times", "num", "1"]], {wait: 5000})
        this.Add(c, "scrollPercent", "Scroll to a percentage", "ScrollPercent", 1, [["down", "Down, 0 to 100 (-1: leave)", "num", "100"], ["across", "Across, 0 to 100 (-1: leave)", "num", "-1"]], {wait: 5000})
        this.Add(c, "realize", "Load a virtual item", "Realize", 1, [], {wait: 5000})
        this.Add(c, "selectText", "Select text in a document", "SelectText", 1, [["text", "Text to select", "text", ""]], {wait: 5000})
        this.Add(c, "setView", "Change the view", "SetView", 1, [["view", "Name or number of the view", "text", ""]], {wait: 5000})
        this.Add(c, "dock", "Dock a pane", "Dock", 1, [["side", "Side", "choice", "Left", ["Top", "Left", "Bottom", "Right", "Fill", "None"]]], {wait: 5000})
        this.Add(c, "transform", "Move, resize, rotate or zoom an element", "Transform", 1, [["what", "Do", "choice", "move", ["move", "resize", "rotate", "zoom"]], ["a", "X, width, degrees or percent", "num", "0"], ["b", "Y or height", "num", "0"]], {aim: "both", wait: 5000})
        this.Add(c, "method", "Call any UIA pattern method", "Method", 1, [["pattern", "Pattern", "combo", "Invoke", Catalog.PatternNames()], ["method", "Method", "text", "Invoke"], ["args", "Its values, one on each line", "list", ""]], {aim: "both", wait: 5000, out: "result"
            , help: "For everything that has no step of its own. The names are those of the UIA-v2 library: pattern Scroll, method SetScrollPercent, values 50 and -1."})

        c := "Read"
        this.Add(c, "getText", "Read the text", "GetText", 1, [], {aim: "both", wait: 5000, out: "text", safe: 1, help: "What a person would read: the content of a box, else the name of the element."})
        this.Add(c, "getProp", "Read any property", "GetProp", 1, [prop], {aim: "both", wait: 5000, out: "value", safe: 1})
        this.Add(c, "getAllText", "Read all text inside an element", "GetAllText", 1, [["sep", "Between the parts (``n is a new line)", "text", "``n"]], {aim: "both", wait: 5000, out: "text", safe: 1})
        this.Add(c, "getEach", "Read a property of every match", "GetEach", 1, [prop], {wait: 2000, out: "values", safe: 1, help: "Gives a list with one value for each element that matches."})
        this.Add(c, "getItems", "Read the items of a list, combo box or tree", "GetItems", 1, [], {wait: 5000, out: "items", safe: 1})
        this.Add(c, "getSelected", "Read the selected items", "GetSelected", 1, [], {wait: 5000, out: "selected", safe: 1})
        this.Add(c, "getTable", "Read a table", "GetTable", 1, [["as", "As", "choice", "records", ["records", "rows"]]], {wait: 5000, out: "rows", safe: 1
            , help: 'records: a list of Maps by column header, so {row[Name]} in a loop. rows: a list of lists, so {row[1]}.'})
        this.Add(c, "getCell", "Read a table cell", "GetCell", 1, [["row", "Row (1 is the first)", "num", "1"], ["col", "Column number or header", "text", "1"]], {wait: 5000, out: "text", safe: 1})
        this.Add(c, "getCells", "Read the cells of a row element", "GetCells", 1, [], {wait: 5000, out: "cells", safe: 1})
        this.Add(c, "findRow", "Find the row that has a value", "FindRow", 1, [["col", "Column number or header", "text", "1"], op, value], {wait: 5000, out: "row", safe: 1, help: "Gives the row number, 0 when there is none."})
        this.Add(c, "rowCount", "Count the rows of a table", "RowCount", 1, [], {wait: 5000, out: "count", safe: 1})
        this.Add(c, "getDocText", "Read a document's text", "GetDocText", 1, [["part", "Part", "choice", "all", ["all", "selected", "visible"]]], {wait: 5000, out: "text", safe: 1})
        this.Add(c, "getPlace", "Read the place and size", "GetPlace", 1, [], {aim: "both", wait: 5000, out: "place", safe: 1, help: "Use it as {place.x}, {place.y}, {place.w} and {place.h}."})
        this.Add(c, "copyWith", "Copy with keys and read it", "CopyWith", 0, [["keys", "Keys that copy", "keys", "^c"]], {wait: 2000, out: "text", help: "For apps that do not show their text to UIA. Your clipboard is put back."})

        c := "Data"
        this.Add(c, "set", "Set a variable", "", 0, [["value", "Value", "text", ""]], {kind: "set", out: "value", safe: 1})
        this.Add(c, "extract", "Take a part out of a text (regex)", "Extract", 0, [["text", "Text", "text", "{text}"], ["regex", "Regular expression", "text", "\d+"], ["group", "Group (0: all of it)", "text", "0"]], {out: "value", safe: 1})
        this.Add(c, "extractAll", "Take out every match (regex)", "ExtractAll", 0, [["text", "Text", "text", "{text}"], ["regex", "Regular expression", "text", "\d+"], ["group", "Group (0: all of it)", "text", "0"]], {out: "values", safe: 1})
        this.Add(c, "replace", "Replace in a text (regex)", "Replace", 0, [["text", "Text", "text", "{text}"], ["regex", "Regular expression", "text", ""], ["with", "Replace with", "text", ""]], {out: "text", safe: 1})
        this.Add(c, "clean", "Clean up a text", "Clean", 0, [["text", "Text", "text", "{text}"], ["what", "How", "choice", "trim", ["trim", "one line", "upper", "lower", "title", "digits"]]], {out: "text", safe: 1})
        this.Add(c, "number", "Take the number out of a text", "ToNumber", 0, [["text", "Text", "text", "{text}"]], {out: "number", safe: 1})
        this.Add(c, "split", "Split a text into a list", "Split", 0, [["text", "Text", "text", "{text}"], ["sep", "Split at", "text", "``n"]], {out: "parts", safe: 1})
        this.Add(c, "join", "Join a list into a text", "Join", 0, [["list", "List", "text", "{items}"], ["sep", "Between them", "text", ", "]], {out: "text", safe: 1})
        this.Add(c, "size", "Count the items of a list", "Size", 0, [["list", "List", "text", "{items}"]], {out: "count", safe: 1})
        this.Add(c, "newList", "Start an empty list", "NewList", 0, [], {out: "rows", safe: 1})
        this.Add(c, "addTo", "Add a value to a list", "Add", 0, [["self", "", "self", ""], ["value", "Value", "text", "{text}"]], {out: "rows", help: "'Save to' is the list. It is made when it is still empty."})
        this.Add(c, "newRecord", "Start an empty record", "NewRecord", 0, [], {out: "rec", safe: 1, help: "In a loop, start a new one in every round before you fill it."})
        this.Add(c, "put", "Put a field in a record", "Put", 0, [["self", "", "self", ""], ["field", "Field", "text", "Name"], ["value", "Value", "text", "{text}"]], {out: "rec", help: "'Save to' is the record. Read it as {rec[Name]}."})
        this.Add(c, "clip", "Put a text on the clipboard", "SetClipboard", 0, [["text", "Text", "text", "{text}"]], {})
        this.Add(c, "time", "Get the date or time", "Time", 0, [["format", "Format", "text", "yyyy-MM-dd HH:mm:ss"]], {out: "now", safe: 1})
        this.Add(c, "say", "Show a message", "Say", 0, [["text", "Message", "text", ""]], {})
        this.Add(c, "tip", "Show a tip next to the mouse", "Tip", 0, [["text", "Text", "text", ""], ["ms", "Milliseconds", "num", "2000"]], {})

        c := "If, loops and return"
        this.Add(c, "ifExists", "If an element or window is there", "Exists", 1, [when], {aim: "both", kind: "if", wait: 0})
        this.Add(c, "ifIs", "If an element is enabled, checked...", "Is", 1, [["state", "State", "choice", "enabled", S], when], {aim: "both", kind: "if", wait: 0})
        this.Add(c, "ifProp", "If a property compares", "PropIs", 1, [prop, op, value, when], {aim: "both", kind: "if", wait: 0})
        this.Add(c, "ifWindow", "If a window is open", "WindowExists", 0, [title, match, when], {kind: "if", wait: 0})
        this.Add(c, "ifValue", "If a variable compares", "Compare", 0, [["a", "Value", "text", "{text}"], op, ["b", "With", "text", ""]], {kind: "if"})
        this.Add(c, "else", "Else", "", 0, [], {kind: "else"})
        this.Add(c, "forEach", "For each matching element", "FindAll", 1, [], {kind: "for", wait: 2000, out: "item"
            , help: "Runs the steps up to End once for each element. In them, choose the variable as the place to search in."})
        this.Add(c, "forList", "For each in a list", "Items", 0, [["list", "List", "text", "{items}"]], {kind: "for", out: "item"})
        this.Add(c, "forWindow", "For each open window", "Windows", 0, [title, match], {kind: "for", out: "win"})
        this.Add(c, "repeat", "Repeat a number of times", "Range", 0, [["times", "Times", "num", "10"]], {kind: "for", out: "i"})
        this.Add(c, "whileExists", "While an element or window is there", "Exists", 1, [when, limit], {aim: "both", kind: "while", wait: 0})
        this.Add(c, "whileValue", "While a variable compares", "Compare", 0, [["a", "Value", "text", "{text}"], op, ["b", "With", "text", ""], limit], {kind: "while"})
        this.Add(c, "end", "End", "", 0, [], {kind: "end"})
        this.Add(c, "break", "Leave the loop", "", 0, [], {kind: "break"})
        this.Add(c, "continue", "Go on with the next round", "", 0, [], {kind: "continue"})
        this.Add(c, "return", "Leave the function", "", 0, [["value", "Return (empty: what the function returns)", "text", ""]], {kind: "return"})
        this.Add(c, "call", "Call another function of this project", "", 0, [["fn", "Function", "fn", ""], ["args", "Its parameters, one on each line", "list", ""]], {kind: "call", out: "result"})
        this.Add(c, "code", "AutoHotkey code of your own", "", 0, [["code", "Code", "code", ""]], {kind: "code"
            , help: "Goes into the function as it is and can use its variables. It can't be tried by itself: use 'Test function'."})

        c := "Browser"
        this.Add(c, "browser", "Attach to a browser", "Browser", 0, [["title", "Window title or ahk_exe", "text", "ahk_exe chrome.exe"], match], {wait: 5000, out: "web", safe: 1
            , help: "Chrome, Edge, Brave, Vivaldi and Firefox. The other steps can search in it as in a window."})
        this.Add(c, "webGo", "Go to an address", "BrowserGo", 2, [["url", "Address", "text", "https://"]], {wait: 30000})
        this.Add(c, "webLoaded", "Wait until the page has loaded", "BrowserLoaded", 2, [["title", "Title has to contain (may be empty)", "text", ""]], {wait: 30000, safe: 1})
        this.Add(c, "webPage", "Get the page to search in", "BrowserPage", 2, [], {out: "page", safe: 1, help: "Searching in the page skips the tabs and buttons of the browser."})
        this.Add(c, "webUrl", "Read the address", "BrowserUrl", 2, [], {out: "url", safe: 1})
        this.Add(c, "webText", "Read all text", "BrowserText", 2, [], {out: "text", safe: 1})
        this.Add(c, "webLinks", "Read all links", "BrowserLinks", 2, [], {out: "links", safe: 1, help: "A list of records: {link[Name]} and {link[Url]}."})
        this.Add(c, "webTabs", "Read the names of the tabs", "BrowserTabs", 2, [], {out: "tabs", safe: 1})
        this.Add(c, "webTab", "Go to a tab", "BrowserTab", 2, [["name", "Name of the tab", "text", ""], match], {})
        this.Add(c, "webCloseTab", "Close a tab", "BrowserCloseTab", 2, [["name", "Name (empty: this tab)", "text", ""], match], {})
        this.Add(c, "webKey", "Back, forward, reload, new tab", "BrowserKey", 2, [["what", "Button", "choice", "reload", ["back", "forward", "reload", "home", "new tab"]]], {})
        this.Add(c, "webJs", "Run JavaScript", "BrowserJs", 2, [["js", "JavaScript", "text", ""]], {})
        this.Add(c, "webJsGet", "Run JavaScript and read the result", "BrowserJsGet", 2, [["js", "JavaScript expression", "text", "document.title"]], {out: "value"})
        this.Add(c, "webJsClick", "Click by CSS selector", "BrowserJsClick", 2, [["css", "CSS selector", "text", ""]], {})
        this.Add(c, "webAlert", "Read and close an alert", "BrowserAlert", 2, [], {wait: 3000, out: "text"})
    }

    static Add(cat, id, label, method, target, args, more) {
        e := {cat: cat, id: id, label: label, m: method, t: target, args: [], kind: "do", out: "", help: "", safe: 0, wait: "", aim: "element"}
        for k, v in more.OwnProps()
            e.%k% := v
        for a in args
            e.args.Push({key: a[1], label: a[2], type: a[3], def: a[4], choices: a.Length > 4 ? a[5] : []})
        this.List.Push(e), this.ById[id] := e
    }

    ; Steps that name a window in boxes of their own.
    static HasTitle(e) {
        for a in e.args
            if (a.key = "title" && e.args.Length > A_Index && e.args[A_Index + 1].key = "match")
                return true
        return false
    }

    static Get(id) {
        if !this.ById.Has(id)
            throw ValueError("Unknown step: " id)
        return this.ById[id]
    }

    ; ---------------------------- WAYS TO FIND AN ELEMENT --------------------
    ; by: UiaBy.<by>(start, fields...). noStart: it does not get the start.
    static Selectors := [
        {id: "props", label: "Its properties", by: "Props", fields: []},
        {id: "self", label: "The start itself", by: "", fields: []},
        {id: "window", label: "A window by its title", by: "Window", fields: [["title", "Window title or ahk_exe / ahk_class", "text", ""], ["match", "Title compares as", "choice", "contains", Catalog.Match]], noStart: 1},
        {id: "text", label: "Text it shows", by: "Text", fields: [["text", "Text (any part, any case)", "text", ""]]},
        {id: "near", label: "Next to another element (label)", by: "Near", fields: [["label", "Condition of the label", "cond", '{Name:""}'], ["side", "It is", "choice", "right", ["right", "below", "left", "above", "nearest"]], ["cond", "Condition of the element", "cond", '{Type:"Edit"}']]},
        {id: "cond", label: "UIA-v2 condition", by: "Props", fields: [["cond", "Condition", "cond", '{Type:"Button", Name:""}']]},
        {id: "route", label: "Conditions level by level", by: "Route", fields: [["conds", "One condition for each level", "conds", '{Type:"Pane"}`n{Type:"Button"}']]},
        {id: "path", label: "UIA path or number path", by: "Path", fields: [["path", "Path from UIAViewer, or 3,2 or Button3,2", "text", ""]]},
        {id: "walk", label: "Step through the tree", by: "Walk", fields: [["path", "p parent, 2 second child, +1 next, -1 previous", "text", "p,+1"], ["cond", "Only see elements that match (may be empty)", "cond", ""]]},
        {id: "around", label: "Closest parent that matches", by: "Around", fields: [["cond", "Condition of the parent", "cond", '{Type:"ListItem"}']]},
        {id: "cell", label: "Table cell", by: "Cell", fields: [["row", "Row (1 is the first)", "num", "1"], ["col", "Column number or header", "text", "1"]]},
        {id: "selected", label: "The selected item", by: "Selected", fields: []},
        {id: "control", label: "Control by ClassNN", by: "Control", fields: [["class", "ClassNN from Window Spy", "text", "Edit1"]]},
        {id: "point", label: "Point in the start", by: "Point", fields: [["x", "X from its left", "num", "10"], ["y", "Y from its top", "num", "10"]]},
        {id: "focused", label: "Whatever has the focus", by: "Focused", fields: [], noStart: 1},
        {id: "mouse", label: "Whatever is under the mouse", by: "Mouse", fields: [], noStart: 1}
    ]

    static Selector(id) {
        for s in this.Selectors
            if (s.id = id)
                return s
        throw ValueError("Unknown way to find: " id)
    }

    static Field(f) => {key: f[1], label: f[2], type: f[3], def: f[4], choices: f.Length > 4 ? f[5] : []}

    ; ---------------------------- NAMES FROM THE LIBRARY ---------------------

    static RowOps := ["is", "contains", "starts with", "ends with", "matches regex"
        , "is not", "does not contain", "does not match regex"]

    ; The useful ones first, then all the others.
    static PropNames() {
        first := ["Name", "Type", "AutomationId", "ClassName", "Value", "HelpText", "LocalizedType", "FullDescription"
            , "ItemType", "ItemStatus", "AcceleratorKey", "AccessKey", "AriaRole", "FrameworkId", "IsEnabled", "IsOffscreen"
            , "HasKeyboardFocus", "IsKeyboardFocusable", "IsPassword", "IsRequiredForForm", "ProcessId", "NativeWindowHandle"]
        skip := Map()
        skip.CaseSense := "Off"
        skip.Set("T", 1, "N", 1, "A", 1, "CN", 1, "ControlType", 1, "Id", 1, "LocalizedControlType", 1)
        out := first.Clone(), rest := ""
        for name in first
            skip[name] := 1
        for name, id in UIA.Property.OwnProps()
            if (IsInteger(id) && StrLen(name) > 2 && !skip.Has(name))
                rest .= name "`n"
        loop parse Sort(RTrim(rest, "`n")), "`n"
            out.Push(A_LoopField)
        return out
    }

    static TypeNames() {
        list := ""
        for name, id in UIA.Type.OwnProps()
            if IsInteger(id)
                list .= name "`n"
        return StrSplit(Sort(RTrim(list, "`n")), "`n")
    }

    static PatternNames() {
        list := ""
        for name, id in UIA.Pattern.OwnProps()
            if (IsInteger(id) && UIA.HasProp("IUIAutomation" name "Pattern"))
                list .= name "`n"
        return StrSplit(Sort(RTrim(list, "`n")), "`n")
    }
}
