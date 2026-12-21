; Checks TicketParser.ahk against ways technicians really type things.
; Found a ticket that is read wrong? Add its text and the right answer to
; Cases, fix the rule in TicketParser.ahk and run this to see nothing else broke.
#Requires AutoHotkey v2.0
#SingleInstance Force
#Include "%A_ScriptDir%\TicketParser.ahk"

if (A_Args.Length > 1)                               ; run without windows: errors go to the file too
    OnError((e, *) => (FileOpen(A_Args[2], "w", "UTF-8").Write(e.Message " " e.Extra "`n" e.Stack), ExitApp(2)))

; [text, start, stop, tech] or [text, start, stop, tech, part of the check note]
; Without the fifth value, the only check notes allowed are "no ..." ones.
Cases := [
    ; the four that started this
    ["start1530", "15:30", "", ""],
    ["start/stop 1530 to 1550", "15:30", "15:50", ""],
    ["tech id: christian 1555", "", "", "1555"],
    ["15:30 - 4pm", "15:30", "16:00", ""],
    ; already worked before
    ["tech 1562 close job start 15:26 stop 16:30 closing codes zhh zkk", "15:26", "16:30", "1562"],
    ["job 15:26 - 16:30", "15:26", "16:30", ""],
    ["worked 0930-1045", "09:30", "10:45", ""],
    ["9:30a-4:15p", "09:30", "16:15", ""],
    ["9:30 am - 4:15 pm", "09:30", "16:15", ""],
    ["start 9:30pm stop 10:15 pm", "21:30", "22:15", ""],
    ["start time = 15:26 end time: 16:30", "15:26", "16:30", ""],
    ; keyword and value
    ["START1530STOP1550TECH1562", "15:30", "15:50", "1562"],
    ["start:1530 stop:1550 techid:1562", "15:30", "15:50", "1562"],
    ["started at 1530, finished at 1615", "15:30", "16:15", ""],
    ["start time was approx 3:30pm, end time 4pm", "15:30", "16:00", ""],
    ["start 12/20/26 1530 stop 12/20/26 1630", "15:30", "16:30", ""],
    ["start date 12/20/2026 start time 1530 stop time 1630", "15:30", "16:30", ""],
    ["start 2026-12-20T15:30 stop 2026-12-20 16:30:00", "15:30", "16:30", ""],
    ["Start Time 1530 hrs Stop Time 1630 hrs", "15:30", "16:30", ""],
    ["start 930 stop 1015", "09:30", "10:15", ""],
    ["start 15;30 stop 16: 30", "15:30", "16:30", ""],
    ["start 8am stop noon", "08:00", "12:00", ""],
    ["start tech 1562 1530 stop 1600", "15:30", "16:00", "1562"],
    ["1530 start 1630 stop tech 1562", "15:30", "16:30", "1562"],
    ["1530start 1630stop", "15:30", "16:30", ""],
    ["job 0900 start 1530 stop 1630", "15:30", "16:30", ""],
    ["time in 0900 time out 1030", "09:00", "10:30", ""],
    ["arrived 0900 start 0930 stop 1045", "09:30", "10:45", ""],
    ["arrived at 0900 completed at 1030 tech# 1562", "09:00", "10:30", "1562"],
    ["in 0900 out 1030", "09:00", "10:30", ""],
    ["start 8 stop 10", "08:00", "10:00", "", "unclear"],
    ["start 3 30 pm stop 4 15 pm", "15:30", "16:15", ""],
    ["start 11/5 1530 stop 11/5 1620", "15:30", "16:20", ""],
    ["start 1530est stop 1620est", "15:30", "16:20", ""],
    ["start 15.30 stop 16.15", "15:30", "16:15", "", "unclear"],
    ["stop1550 start1530", "15:30", "15:50", ""],
    ["start 1530 replaced 1000 ft drop, signal -8 to 4, stop 1620", "15:30", "16:20", ""],
    ["customer since 2019 start 1530 stop 1550", "15:30", "15:50", ""],
    ["START TIME - 0830 STOP TIME - 0915 TECH ID - J SMITH 4432", "08:30", "09:15", "4432"],
    ; pairs and ranges
    ["start/stop: 15:30/15:50", "15:30", "15:50", ""],
    ["start / stop time 1530 1550", "15:30", "15:50", ""],
    ["start & stop times: 1530 & 1550", "15:30", "15:50", ""],
    ["start-stop 1530-1550 tech id 1562", "15:30", "15:50", "1562"],
    ["start stop 3:30pm 4pm", "15:30", "16:00", ""],
    ["in/out 0900/1030", "09:00", "10:30", ""],
    ["start/stop 8/10", "08:00", "10:00", "", "unclear"],
    ["start 1530 - 1630", "15:30", "16:30", ""],
    ["start 1530 to 1630 tech christian 1555", "15:30", "16:30", "1555"],
    ["1530to1550", "15:30", "15:50", ""],
    ["1530 until 1550", "15:30", "15:50", ""],
    ["from 3:30 to 4pm", "15:30", "16:00", ""],
    ["between 9:30am and 11am", "09:30", "11:00", ""],
    ["3:30-4pm", "15:30", "16:00", ""],
    ["11-1pm", "11:00", "13:00", "", "unclear"],
    ["11pm - 1am", "23:00", "01:00", ""],
    ["start 8:00 stop 4:30", "08:00", "16:30", ""],
    ["9:30pm-10:15", "21:30", "22:15", ""],
    ["15:30 " Chr(0x2013) " 16:30", "15:30", "16:30", ""],
    ; tech ids
    ["tech id christian smith #1555 start 1530 stop 1600", "15:30", "16:00", "1555"],
    ["tech: christian 1555 1530-1600", "15:30", "16:00", "1555"],
    ["tech christian 1562 - 1530 to 1600", "15:30", "16:00", "1562"],
    ["tech christian 1530 - 1600", "15:30", "16:00", ""],
    ["tech christian start 1530 stop 1600 tech id 1562", "15:30", "16:00", "1562"],
    ["tech arrived 1530 tech id 1562", "15:30", "", "1562"],
    ["tech called at 1530", "", "", ""],
    ["technician 1562", "", "", "1562"],
    ["1562 tech start 1530 stop 1600", "15:30", "16:00", "1562", "before the keyword"],
    ["tech 1562 & 1563 start 1530 stop 1600", "15:30", "16:00", "1562", "more than one tech"],
    ["tech 12 start 1530 stop 1600", "15:30", "16:00", "12", "unusual"],
    ["technical support 1234", "", "", ""],
    ; not times
    ["ticket 1530 unit 1204 done", "", "", ""],
    ["2024-01-05 replaced modem", "", "", ""],
    ["call 555-123-4567 mac 00:1A:2B:3C:4D:15", "", "", ""],
    ["restart 1530", "", "", ""],
    ["took 2 hrs, 1000 ft of cable, speed 940 mbps", "", "", ""],
    ["put in 1530 left it running", "", "", ""],
    ["appt window 8am-12pm start 0930 stop 1015", "09:30", "10:15", ""],
    ["appt window 8am-12pm", "", "", ""],
    ; guesses are marked
    ["start 1530 1630", "15:30", "16:30", "", "guess"],
    ["on it 9:30am, all good 10:15am", "09:30", "10:15", "", "guess"],
    ["start 3:30 stop 4:15", "03:30", "04:15", "", "am/pm"],
    ["start 0900 stop 1000 start 1300 stop 1400", "09:00", "10:00", "", "more than one"],
    ["start 1630 stop 1530", "16:30", "15:30", "", "before start"],
    ["start/stop 1530", "15:30", "", "", "only one"],
    ["", "", "", ""]
]

failed := "", bad := 0
for c in Cases {
    p := ParseTicket(c[1])
    noted := RegExReplace(p.check, "(?:^|; )no (?:start|stop|tech id)")
    if (p.start == c[2] && p.stop == c[3] && p.tech == c[4]
        && (c.Length > 4 ? InStr(p.check, c[5]) : (noted = "" || c[2] c[3] = "")))
        continue
    bad++
    failed .= "`n" c[1] "`n    wanted  " c[2] " | " c[3] " | " c[4] (c.Length > 4 ? " | " c[5] : "")
        . "`n    got     " p.start " | " p.stop " | " p.tech " | " p.check "`n"
}
result := (Cases.Length - bad) " of " Cases.Length " passed`n" failed
if (A_Args.Length && A_Args[1] = "/file")            ; /file <path>: write instead of show
    FileOpen(A_Args[2], "w", "UTF-8").Write(result)
else
    MsgBox(result, "Ticket parser test")
ExitApp(bad ? 1 : 0)
