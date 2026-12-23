# UIA Function Builder (AutoHotkey v2)

Makes AutoHotkey functions that operate and read other programs through UI Automation, one step
at a time. Every step has a **Try it now** button. The finished functions go into an `.ahk` file
that your other scripts include, for example the ones that hold and gather your data.

It uses [UIA-v2](https://github.com/Descolada/UIA-v2) by Descolada, which is in the `Lib` folder.
You need [AutoHotkey v2](https://www.autohotkey.com/). There is nothing else to install.

## Make a function

1. Run `UiaFunctionBuilder.ahk`. To look around first, open `Example.json`.
2. Click **New** and give the function a **Name**. Write its **Parameters** one on each line,
   with a value to try them with: `account = 12345678`.
3. Click **Add step...**, choose what to do on the left and fill in the boxes. The search box
   finds steps by any word. The first step is normally **Attach to a window**.
4. Click **Pick with the mouse**, point at the element and press Ctrl (Esc cancels). The builder
   looks for ways to find that element again and puts the best one first; the list next to
   **Show** has the others. **Look in the tree...** is for elements the mouse can't reach.
   For a step that works on a window, the same button picks the whole window, and **Open
   windows...** lists the ones that are open.
5. Click **Try it now** (F5). It runs just this step and shows what came back. If the step
   needs a window you have not attached to yet, that step is run first.
6. Click **Add**, and go on with the next step.
7. Choose what the function **Returns**. One variable is returned as it is; several, as
   `name, balance`, become an object with `.name` and `.balance`.

In the main window:

| Button | Does |
| --- | --- |
| **Try it now** (F5) | Runs the selected step, and stays there |
| **Try, go to next** (F10) | Runs the selected step and selects the one that follows, also through Ifs and loops |
| **Run all** (F9) | Runs every step from the top, with empty variables |
| **Test function** | Runs the finished code in a process of its own and shows what it returns |
| **Stop** (Ctrl+Alt+S) | Stops a wait or a run |
| **Hide while trying** | Hides the builder while a step runs, when it is in the way |

**Try it now really does it**: a step that clicks Delete clicks Delete.

The tabs on the right show the **Code** so far, the **Values** in the variables (double-click one
to see all of it), and the **Problems** that keep the function from working.

Steps can be copied, pasted and moved, also to another function. Space turns a step off, Ctrl+Z
takes back the last change.

## Use it in your scripts

**Project > Export functions to an .ahk file** writes all functions of the project to one file.
What they run on is copied to a `Lib` folder next to it; keep the two together. Then:

```ahk
#Requires AutoHotkey v2.0
#Include CustomerFunctions.ahk

customer := GetCustomer("12345678")
if IsObject(customer)          ; a text such as "No such account" otherwise
    MsgBox(customer.name " owes " customer.balance)
```

A function that can't find something in time throws an error, so use `try` where that may happen.
When you change a step, change it in the builder and export again: the export replaces the file.

A `UIA.ahk` that is already in that `Lib` folder is left alone. `UiaKit.ahk` is replaced when it
differs from the builder's.

## Check and wait

| To | Use the step |
| --- | --- |
| Know if something is there | **Check if an element or window is there** (saves 1 or 0), or **If an element or window is there** |
| Wait until it shows | **Wait until an element or window shows** |
| Wait until it is gone, such as "Loading" | **Wait until an element or window disappears** |
| Wait for whichever comes first | **Wait for the first of several elements** |
| Wait until it can be used | **Wait for a state** (enabled, checked, visible and more) |
| Wait for a value or a change | **Wait until a property has a value**, **Wait until a property changes** |
| Wait for a list to fill | **Wait for a number of elements**, **Wait until an element stops changing** |

**Wait up to (ms)** is on nearly every step that uses an element: it looks again and again until
then. `0` looks once and `-1` waits forever. So a click needs no separate wait in front of it.
**If it fails** says what happens after that: stop with an error, go on, go to the next round of
the loop, or leave the function.

## An element or a window

**Target** in the step window says what the step works on. It depends on the step:

- Steps for windows, such as **Close a window**, take **A window**.
- Steps for what is inside a window, such as **Fill in a box**, take **An element**.
- Steps that make sense for both let you choose: checking, waiting, reading, pressing keys,
  **Call any UIA pattern method** and more.

A window is found **by its title**, as in AutoHotkey (`Save as ahk_exe notepad.exe`), or it is
**a window kept in a variable** by an earlier step. By its title needs no **Attach to a window**
first, so it is handy for pop-ups: wait until the window shows, then close it.

When you pick a window, the list next to **Show** has the ways to find it again. The best one that
fits only this window comes first; the number of windows is shown when there are more.

## Ways to find an element

| Find by | For |
| --- | --- |
| Its properties | Any of the UIA properties: is, contains, starts or ends with, regex, or not |
| Text it shows | Any element with this text in its name or value |
| Next to another element | The box to the right of, below, left of or above a label |
| UIA-v2 condition | A condition as in UIA-v2: `{Type:"Button", Name:"OK"}`, `[a, b]` for or, `{not:a}` |
| Conditions level by level | One condition for each level, for deep windows |
| UIA path or number path | A path copied from UIAViewer, or numbers as `3,2` |
| Step through the tree | Parent, child, next and previous from a known element |
| Closest parent that matches | From a text in a row to the row itself |
| Table cell | Row and column, by number or by header |
| The selected item, Control by ClassNN, Point in the start | |
| Whatever has the focus, Whatever is under the mouse | |
| The start itself | The window or kept element in **Search in** |

**Search in** is the window or element to look inside. Keep a panel or table with **Find an
element and keep it** and search in that: it is faster and finds fewer wrong ones.

## The steps

- **Windows and apps**: attach, start, wait until closed, front, minimize, move, close, title.
- **Find and check**: find one or all, check, count, scroll until it comes, red frame, dump the tree.
- **Click and mouse**: click in several ways, click a spot, drag, wheel, choose from a menu, focus.
- **Type**: fill in a box, type at the cursor, press keys, keys to a window in the background.
- **Choose and change**: check boxes, combo boxes, lists, tabs, tree items, sliders, scrolling,
  selecting text, views, docking, moving, and **Call any UIA pattern method** for all the rest.
- **Read**: text, any property, lists, tables as records, one cell, documents, place and size.
- **Data**: variables, regex, clean up, numbers, split, join, lists, records, date, messages.
- **If, loops and return**: if, else, for each element, item or window, repeat, while, call
  another function, and AutoHotkey code of your own.
- **Browser**: go to an address, wait for the page, read text, links and tabs, JavaScript.

## Variables

**Save to** gives a result a name. Use it in any text box as `{name}`:

- `{row[Status]}` is a field of a record, as **Read a table** makes for each row.
- `{place.x}` is a part of an object.
- `` `n `` is a new line and `` `t `` a tab.
- Only names the function has are replaced, so `{Enter}` in a keys box is still the Enter key.

## When something is not found

- Click **Show** in the step window: it lists every match and puts a red frame around the one used.
- Names that hold a number or date change. Use **starts with** or **contains** for those.
- If the program runs as administrator, run the builder as administrator too.
- Some lists and web pages only make an element once it is on the screen. Use **Scroll down until
  an element comes** or **Find an item in a virtual list by name**.
- If a program does not notice a filled in box or a click, choose another way in **How**.

## Files

- `UiaFunctionBuilder.ahk`: run this one. The rest of the builder is in `src`.
- `Lib\UiaKit.ahk`: what the steps do. The functions you export call the same code as Try it now.
- `src\Catalog.ahk`: the list of steps. A new step is one line there and one method in UiaKit.
- `UiaFunctionBuilderTest.ahk`: tests of the builder. They use a made-up window, not a real program.
- `Lib\UIA.ahk` and `Lib\UIA_Browser.ahk`: UIA-v2, not changed. Its license is next to them.
