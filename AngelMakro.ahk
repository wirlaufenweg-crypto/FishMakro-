; ============================================================
;  AngelMakro 1.7  -  fuer AutoHotkey v1.1
;  Alles geht über die Knöpfe im Fenster. Esc stoppt das Makro.
;  Tasten für später:
;  Strg+L = Angeln bearbeiten (Name, Lure)
;  Strg+K = Leiste automatisch scannen (einmal pro Fenstergroesse)
;  Strg+O = nur Balken spielen (auswerfen und Shake von Hand)
;  Strg+P = alles automatisch / Stopp
;  Strg+J = Handmodus: 5 Stellen anklicken (nur falls der Scan versagt)
;  Strg+M = Makro beenden
;  Liest nur Bildschirmfarben. Kein Internet, keine Downloads.
; ============================================================
#Requires AutoHotkey v1.1.33
#NoEnv
#SingleInstance Force
SetBatchLines, -1
ListLines, Off
SendMode, Event
SetKeyDelay, 10, 20
SetMouseDelay, -1
SetDefaultMouseSpeed, 0
SetWorkingDir, %A_ScriptDir%
CoordMode, Mouse, Screen

global GAME := "ahk_exe RobloxPlayerBeta.exe"
global INI := A_ScriptDir . "\AngelMakro.ini"
global running := false, busy := false, mode := "", mouseHeld := false
global caught := 0, lastFish := -1, calibrated := false
global rod, navKey, castMs, shakeTimeout, afterCatch, tolFish, tolBar
global relX1, relX2, relY, calW, calH, colFish, colBar1, colBar2
global stripW := 0, stripDC := 0, stripBmp := 0, stripBits := 0
global stripX := 0, stripY := 0, stripH := 1, stripMid := 0
global rodLure := "", rodShake := "auto"
global hGo := 0, tints := {}, MainScanB, MainTestB
global hMain := 0, hLive := 0, MainStatus, MainNext, MainRod, MainLure, MainCount, MainGo, LiveBar, LiveFish, LiveCircle, LiveText
global steerHist := [], steerLast := false, steerSince := 0, steerAcc := 1.5, react := 80
global hitRate := "", frameMs := ""
global playing := false, stopTick := 0
global askAnswer := "", scanAbort := false
global hInfo := 0, InfoText
global lull := "", lullHits := 0, lullDC := 0, lullBmp := 0, lullBits := 0
global stripUp := 0, circleX := -1, circleAt := 0, circles := 0
global style := "", endSeen := 0, lastBar := -1, navOn := false
global detect := "auto", barCols := 0, widths := []
global castWide := [], castAt := 0, castL := 0, castR := 0
global castAim := "zeit", castLow := 5, castLag := 35, castGot := "", castMiss := 0, meter := "", MainTop, MainLow, MainLowPct, MainLowTxt, MainLowUD, MainHandT
global meterDC := 0, meterBmp := 0, meterBits := 0, meterW := 0, meterH := 0
global homeX1 := 0, homeX2 := 0, homeY := 0, probeN := 0, probeOff := 0, probeHits := 0, helpN := 0, helpNext := 0, kindShown := ""
global inPlay := false, noteDC := 0, noteBmp := 0, noteBits := 0, noteTop := 0, noteH := 0, notes := [], noteAt := 0, noteProg := -1, glueAt := 0, glueLo := 0, glueHi := 0, noteHold := 0
global noteStart := 0, noteLoss := 0.10, noteOut := 0, noteOutP := 0
global noteRow := 0, noteRes := 0, noteResLost := 0, noteNext := "", noteDone := "", noteText := ""

DllCall("winmm\timeBeginPeriod", "UInt", 1)
OnExit("Cleanup")
LoadSettings()
BuildMain()
Status("Bereit")
return

; ---------------- Tasten (nur wenn Roblox vorne ist) ----------------
#IfWinActive ahk_exe RobloxPlayerBeta.exe
^p::Toggle("alles")
^o::Toggle("balken")
^k::ScanAuto()
^j::ScanHand()
#If running
Esc::StopMacro("Gestoppt")
#If running && MouseOnStop()
LButton::StopMacro("Gestoppt")
#If
^l::OpenMenu()
^m::ExitApp

Toggle(newMode) {
    global
    if (running) {
        StopMacro("Gestoppt")
        return
    }
    if (busy)
        return
    if (!calibrated) {
        Status("Erst die Leiste scannen")
        return
    }
    KeyWait, Ctrl
    MoveMainAway()
    if (!PrepareStrip())
        return
    mode := newMode
    running := true
    RefreshMain()
    SetTimer, MainLoop, -10
}

MainLoop:
    busy := true
    RunMacro()
    HoldMouse(false)
    busy := false
    running := false
    RefreshMain()
return

RunMacro() {
    global
    while (running) {
        if (mode = "alles") {
            if (!CastRod())
                return
            if (!AwaitBite())
                continue
        } else {
            Status("Warte auf den Balken (bitte selbst auswerfen)")
            if (!WaitForBar(0))
                return
        }
        playing := true
        PlayBar()
        playing := false
        if (!running)
            return
        caught++
        Status("Runde fertig")
        RefreshMain()
        if (!WaitMs(afterCatch))
            return
    }
}

; ---------------- Ablauf ----------------
CastRod() {
    global
    local cx, cy, cw, ch, mx, my, got
    Status("Auswerfen")
    if (!GetClient(cx, cy, cw, ch))
        return false
    mx := cx + cw // 2
    my := cy + ch // 2
    MouseMove, %mx%, %my%
    if (castAim != "zeit") {
        ; Anzeige zuletzt nicht gefunden: unten nur kurz klicken, ab und zu neu suchen
        castGot := ""
        if (castAim = "unten" && castMiss && Mod(castMiss, 5)) {
            castMiss++
            HoldMouse(true)
            got := WaitMs(60)
            HoldMouse(false)
            Status("Wurfanzeige nicht gefunden, kurz geklickt")
            return got
        }
        HoldMouse(true)
        got := MeterCast(cx, cy, cw, ch)
        HoldMouse(false)
        if (got < 0)
            return false
        castMiss := got ? 0 : castMiss + 1
        Status(!got ? "Wurfanzeige nicht gefunden" : castGot = "" ? "Ausgeworfen" : "Wurf: " . castGot . " %")
        return WaitMs(got ? 300 : 0)
    }
    HoldMouse(true)
    if (!WaitMs(castMs))
        return false
    HoldMouse(false)
    return true
}

; ---------------- Wurfanzeige (senkrechter Balken neben der Figur) ----------------
; Gruene Kappe oben, weisse Fuellung von unten. Laeuft beim Halten rauf und runter.
; Farben nach DeepFish (Yato).
MeterGrab(x, y, w, h) {
    global meterDC, meterBmp, meterBits, meterW, meterH
    if (!meterDC || meterW != w || meterH != h) {
        MeterFree()
        VarSetCapacity(bi, 40, 0)
        NumPut(40, bi, 0, "UInt"), NumPut(w, bi, 4, "Int"), NumPut(-h, bi, 8, "Int"), NumPut(1, bi, 12, "UShort"), NumPut(32, bi, 14, "UShort")
        hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
        meterDC := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr"), bits := 0
        meterBmp := DllCall("CreateDIBSection", "Ptr", hdc, "Ptr", &bi, "UInt", 0, "Ptr*", bits, "Ptr", 0, "UInt", 0, "Ptr")
        DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
        meterBits := bits, meterW := w, meterH := h
        if (!bits)
            return false
        DllCall("SelectObject", "Ptr", meterDC, "Ptr", meterBmp)
    }
    hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
    DllCall("BitBlt", "Ptr", meterDC, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", hdc, "Int", x, "Int", y, "UInt", 0x00CC0020)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
    DllCall("GdiFlush")
    return true
}

MeterFree() {
    global meterDC, meterBmp, meterBits
    if (meterDC)
        DllCall("DeleteDC", "Ptr", meterDC)
    if (meterBmp)
        DllCall("DeleteObject", "Ptr", meterBmp)
    meterDC := 0, meterBmp := 0, meterBits := 0
}

IsCap(c) {
    return Abs(((c >> 16) & 255) - 96) <= 14 && Abs(((c >> 8) & 255) - 170) <= 14 && Abs((c & 255) - 74) <= 14
}

IsFill(c) {
    return ((c >> 16) & 255) > 215 && ((c >> 8) & 255) > 205 && (c & 255) > 190
}

; Weisse Fuellung in einer Spalte: laengstes weisses Stueck, kleine Luecken erlaubt
FillRun(x, y0, y1, ByRef top, ByRef bot) {
    global meterBits, meterW
    p := meterBits + (y0 * meterW + x) * 4, step := meterW * 4
    best := 0, a := -1, last := -9
    Loop, % y1 - y0
    {
        i := A_Index - 1
        if (IsFill(NumGet(p + i * step, "UInt"))) {
            if (a < 0 || i - last > 3)
                a := i
            last := i
            if (i - a + 1 > best)
                best := i - a + 1, top := y0 + a, bot := y0 + i
        }
    }
    return best
}

; Sucht die gruene Kappe und prueft, ob genau darunter die weisse Fuellung steht
FindMeter(cx, cy, cw, ch) {
    global meter, meterBits, meterW
    x0 := Round(cw * 0.25), y0 := Round(ch * 0.13), w := Round(cw * 0.60), h := Round(ch * 0.77)
    if (!MeterGrab(cx + x0, cy + y0, w, h))
        return false
    y := 0
    while (y < h - 20) {
        p := meterBits + y * w * 4, x := 0
        while (x < w) {
            if (!IsCap(NumGet(p + x * 4, "UInt"))) {
                x += 5
                continue
            }
            a := x, b := x
            while (a > 0 && IsCap(NumGet(p + (a - 1) * 4, "UInt")))
                a--
            while (b < w - 1 && IsCap(NumGet(p + (b + 1) * 4, "UInt")))
                b++
            x := b + 5, cap := b - a + 1
            if (cap < 5 || cap > 60)
                continue
            mid := (a + b) // 2, t := y
            while (t > 0 && IsCap(NumGet(meterBits + ((t - 1) * w + mid) * 4, "UInt")))
                t--
            if (FillRun(mid, y, Min(h, y + Round(ch * 0.62)), top, bot) < 5)
                continue
            if (bot - t < cap * 6)
                continue
            ; Fuellung muss so schmal sein wie die Kappe
            r := meterBits + ((top + bot) // 2) * w * 4, i := mid, j := mid
            while (i > 0 && mid - i < 70 && IsFill(NumGet(r + (i - 1) * 4, "UInt")))
                i--
            while (j < w - 1 && j - mid < 70 && IsFill(NumGet(r + (j + 1) * 4, "UInt")))
                j++
            if (Abs((j - i + 1) - cap) > Max(5, cap * 0.45))
                continue
            meter := {x: x0 + mid, top: y0 + t, bot: y0 + bot, w: cw, h: ch}
            return true
        }
        y += 3
    }
    return false
}

; Fuellstand in Prozent, "" wenn nichts zu sehen ist
MeterFill(cx, cy, ByRef t) {
    global meter, meterBits, meterW, meterH
    pad := 14, w := 5, h := meter.bot - meter.top + 1 + 2 * pad
    t := Clock()
    if (!MeterGrab(cx + meter.x - 2, cy + meter.top - pad, w, h))
        return ""
    ; Kappe suchen: die Anzeige kann mit der Figur leicht wandern
    cap := -1
    Loop, % 2 * pad {
        if (IsCap(NumGet(meterBits + ((A_Index - 1) * w + 2) * 4, "UInt"))) {
            cap := A_Index - 1
            break
        }
    }
    n := FillRun(2, 0, h, top, bot)
    if (cap < 0 && n < 5)
        return ""
    total := meter.bot - meter.top
    if (cap >= 0 && cap != pad) {
        meter.top += cap - pad, meter.bot += cap - pad
    } else
        cap := pad
    if (n < 2)
        return 0
    return Max(0, Min(100, (cap + total + 1 - top) / total * 100))
}

; Haelt die Maus, bis die Anzeige an der gewuenschten Stelle ist.
; oben: im Steigen kurz vor der Spitze. unten: im Fallen kurz vor dem Boden.
; Rueckgabe: 1 losgelassen, 0 Anzeige nicht gefunden, -1 abgebrochen
MeterCast(cx, cy, cw, ch) {
    global castAim, castLow, castLag, castMs, castGot, meter
    up := (castAim = "oben"), goal := up ? 98 : LowPct(castLow)
    start := Clock(), found := false, hist := [], miss := 0, fallback := castMs / 1000
    if (IsObject(meter) && (meter.w != cw || meter.h != ch))
        meter := ""
    old := IsObject(meter)
    Loop {
        if (!StillOk())
            return -1
        now := Clock()
        if (now - start > 6)
            return 0
        if (!found) {
            if (now - start > fallback)
                return 0
            ; erst an der alten Stelle, dann ueberall
            if (old && now - start < 0.25 && MeterFill(cx, cy, t) != "" && MeterFill(cx, cy, t) > 0)
                found := true
            else if (!old || now - start >= 0.25)
                found := FindMeter(cx, cy, cw, ch)
            if (!found)
                Sleep, 5
            continue
        }
        v := MeterFill(cx, cy, t)
        if (v = "") {
            if (++miss > 8)
                found := false, old := false, miss := 0, hist := []
            continue
        }
        miss := 0
        n := hist.Length()
        if (n && Abs(v - hist[n][2]) < 0.4)
            continue                    ; noch dasselbe Bild
        ; Umkehrpunkt: nur Werte in einer Richtung zaehlen
        if (n >= 2 && (v - hist[n][2]) * (hist[n][2] - hist[n - 1][2]) < 0)
            hist := [hist[n]]
        hist.Push([t, v])
        while (hist.Length() > 5)
            hist.RemoveAt(1)
        n := hist.Length()
        if (n < 3)
            continue
        speed := (hist[n][2] - hist[1][2]) / (hist[n][1] - hist[1][1])
        if (up != (speed > 0) || Abs(speed) < 5)
            continue
        wait := (goal - v) / speed - castLag / 1000 - (Clock() - t)
        if (wait > 0.025 || wait < -0.045)
            continue
        until := Clock() + wait
        while (Clock() < until) {
            if (until - Clock() > 0.004)
                Sleep, 1
        }
        HoldMouse(false)
        MeterResult(cx, cy, up, goal, Abs(speed), v)
        return 1
    }
}

; Nach dem Loslassen bleibt die Anzeige kurz stehen: ablesen und daraus lernen
MeterResult(cx, cy, up, goal, speed, v0) {
    global castGot, castLag, INI
    start := Clock(), last := v0, same := 0, turned := false, since := start, castGot := ""
    while (Clock() - start < 0.6) {
        v := MeterFill(cx, cy, t)
        if (v = "")
            break
        d := up ? v - last : last - v
        if (d < -1.5)
            turned := true
        if (Abs(v - last) > 0.6)
            since := t, last := v
        else if (t - since > 0.12) {
            castGot := Round(v)
            break
        }
        Sleep, 5
    }
    if (castGot = "")
        return
    ; zu frueh oder zu spaet? Vorhalt langsam anpassen
    err := up ? (turned ? 200 - last : last) - goal : (turned ? last : -last) + goal
    if (Abs(err) > 1)
        castLag := Max(-20, Min(150, castLag + err / speed * 1000 * 0.5))
    castLag := Round(castLag, 1)
    IniWrite, %castLag%, %INI%, Allgemein, WurfVorhaltMs
}

LowPct(v) {
    v := Trim(v)
    if v is not number
        return 5
    return Max(1, Min(50, Round(v)))
}

; Ab wann nach dem Auswerfen geshaked wird. Ab 100 % Lure beisst der Fisch
; sofort, dann gibt es keinen Shake. Der Balken geht immer vor.
ShakeStart() {
    global
    if (rodShake = "nie")
        return -1
    if (rodShake = "auto" && NoShakeNeeded())
        return -1       ; ab 100 % wird nie geshaked
    return 1500
}

NoShakeNeeded() {
    global
    return (rodLure != "" && rodLure + 0 >= 100)
}

AwaitBite() {
    global
    local startT, from, lastNav, lastEnter, hits, f, l, r
    startT := A_TickCount
    from := ShakeStart()
    lastNav := 0
    lastEnter := 0
    hits := 0, inPlay := false
    GoHome()
    NewRound()
    helpNext := A_TickCount + 2500
    Status(rod . ": warte auf Biss" . (from = 1500 ? "" : ", ohne Shake"))
    while (StillOk()) {
        if (Analyze(f, l, r)) {
            hits++
            if (hits >= 5)
                return true
        } else {
            hits := Max(0, hits - 0.5)
            if (!hits)
                style := "", widths := [], barCols := 0, castWide := [], lastFish := -1, lastBar := -1
            if (!hits && A_TickCount > helpNext) {
                SaveHelp("nichts erkannt")
                helpNext := A_TickCount + 4000
            }
            if (hits < 1 && from >= 0 && A_TickCount - startT > from) {
                ; Navigation bleibt im Spiel an, nur einschalten oder nach 6 s nachhelfen
                if (!navOn || (lastNav && A_TickCount - lastNav > 5000)) {
                    Status(rod . ": Shake")
                    SendNav()
                    navOn := true
                    lastNav := A_TickCount
                } else if (!lastNav) {
                    Status(rod . ": Shake")
                    lastNav := A_TickCount
                }
                if (A_TickCount - lastEnter > 70) {
                    SendEvent, {Enter}
                    lastEnter := A_TickCount
                }
            }
        }
        ; ohne Shake ab 100 % beisst der Fisch sofort, sonst neu auswerfen
        if (A_TickCount - startT > (rodShake = "auto" && NoShakeNeeded() ? 10000 : shakeTimeout)) {
            Status("Kein Balken gefunden, neuer Versuch")
            return false
        }
        Sleep, 10
    }
    return false
}

WaitForBar(maxMs) {
    global
    local startT, hits, f, l, r
    startT := A_TickCount
    hits := 0, inPlay := false
    GoHome()
    NewRound()
    helpNext := A_TickCount + 2500
    while (StillOk()) {
        hits := Analyze(f, l, r) ? hits + 1 : Max(0, hits - 0.5)
        if (hits >= 5)
            return true
        ; nichts da: eine falsche Vermutung vom Hintergrund wieder vergessen
        if (!hits)
            style := "", widths := [], barCols := 0, castWide := [], lastFish := -1, lastBar := -1
        if (maxMs && A_TickCount - startT > maxMs)
            return false
        if (!hits && A_TickCount > helpNext) {
            SaveHelp("nichts erkannt")
            helpNext := A_TickCount + 4000
        }
        Sleep, 10
    }
    return false
}

; Maus halten = Balken nach rechts, loslassen = nach links
PlayBar() {
    global
    local f, l, r, now, lastSeen, want, nextStatus, frames, inside, startT, goal
    startT := Clock()
    lastSeen := startT
    nextStatus := 0
    frames := 0
    inside := 0
    SteerReset()
    inPlay := true
    FineTune()
    kindShown := KindName(), helpNext := A_TickCount + 1500
    Status("Balken wird gespielt: " . kindShown)
    while (StillOk()) {
        now := Clock()
        if (Analyze(f, l, r)) {
            lastSeen := now
            goal := f
            if (style != "noten" && KindName() != kindShown) {
                kindShown := KindName()
                Status("Balken wird gespielt: " . kindShown)
            }
            ; einmal pro Runde ein Kontrollbild, wenn es wie eine normale Leiste aussieht
            if (helpNext && kindShown = "normal" && A_TickCount > helpNext) {
                SaveHelp("als normal gespielt")
                helpNext := 0
            }
            ; Treffer zaehlen nur, wenn Fisch UND Kreis im Balken sind: Mitte zwischen beiden.
            ; Liegen sie zu weit auseinander, so nah wie moeglich, ohne den Fisch zu verlieren.
            if (style = "halibut" && circleX >= 0)
                goal := Abs(circleX - f) < (r - l) * 0.9 ? (circleX + f) / 2 : f + (circleX > f ? 1 : -1) * (r - l) * 0.38
            if (style = "noten")
                goal := NotePlan(now, f, l, r)
            want := Steer(now, goal, l, r)
            HoldMouse(want)
            if (style != "halibut" && style != "castbound" && !IsTheme(style) && LullStep(now)) {
                LullTap()
                RefreshCount()
            }
            if (now - startT > 1.5) {
                frames++
                if (f >= l && f <= r)
                    inside++
                hitRate := Round(100 * inside / frames)
                frameMs := Round(1000 * (now - startT - 1.5) / frames)
            }
            if (now > nextStatus) {
                ShowLive(f, l, r, want)
                nextStatus := now + 0.1
            }
        } else if (now - lastSeen > 1.2) {
            HoldMouse(false)
            return
        }
        Sleep, 1
    }
    HoldMouse(false)
}

; Genaue Uhr in Sekunden (A_TickCount springt unter Windows in 16-ms-Stufen)
Clock() {
    static freq := 0
    if (!freq)
        DllCall("QueryPerformanceFrequency", "Int64*", freq)
    DllCall("QueryPerformanceCounter", "Int64*", t)
    return t / freq
}

SteerReset() {
    global steerHist := [], steerLast := false, steerSince := 0, steerAcc := 1.5
}

; Steigung (Pixel pro Sekunde) der Werte aus den letzten "win" Sekunden
Slope(now, from, to, k) {
    global steerHist
    n := 0, mt := 0, my := 0
    for i, q in steerHist {
        d := now - q[1]
        if (d >= from && d <= to)
            n++, mt += q[1], my += q[k]
    }
    if (n < 2)
        return 0
    mt /= n, my /= n, up := 0, down := 0
    for i, q in steerHist {
        d := now - q[1]
        if (d >= from && d <= to)
            up += (q[1] - mt) * (q[k] - my), down += (q[1] - mt) ** 2
    }
    return down > 0.000000001 ? up / down : 0
}

; Rechnet voraus, wo der Balken gleich ist, und bremst rechtzeitig ab
Steer(now, f, l, r) {
    global steerHist, steerLast, steerSince, steerAcc, stripW, react
    c := (l + r) / 2, half := (r - l) / 2, tw := stripW - 1
    steerHist.Push([now, c, f])
    while (now - steerHist[1][1] > 0.25)
        steerHist.RemoveAt(1)
    if (steerHist.Length() < 3)
        return f > c
    vBar := Slope(now, 0, 0.07, 2)
    vFish := Slope(now, 0, 0.12, 3)
    ; lernt, wie stark der Balken bei dieser Angel beschleunigt
    if (now - steerSince > 0.22 && l > 4 && r < tw - 4) {
        k := Abs(Slope(now, 0, 0.10, 2) - Slope(now, 0.05, 0.15, 2)) / 0.05 / tw
        if (k > 0.2 && k < 8)
            steerAcc := steerAcc * 0.9 + k * 0.1
    }
    acc := steerAcc * tw
    ahead := react / 1000
    target := Min(Max(f + vFish * 0.1, half), tw - half)
    if (f <= half || f >= tw - half)
        vFish := 0
    push := steerLast ? acc : -acc
    cSoon := c + vBar * (ahead + 0.035) + push * ahead * ahead / 2
    vRel := vBar + push * (ahead + 0.035) - vFish
    want := (target - cSoon) > vRel * Abs(vRel) / (2 * acc) + vRel * 0.02
    if (want != steerLast)
        steerLast := want, steerSince := now
    return want
}

; ---------------- Lullaby: Pendel ueber der Leiste ----------------
; Winkel: 180 = links, 270 = oben, 360 = rechts. Dort liegen die drei Felder.
LullReset() {
    global lull
    lull := {on: 0, tries: 0, next: 0, pos: "", vel: 0, t: 0, half: 9, seen: 0, a1: true, a2: true, a3: true}
}

LullGrab() {
    global
    local hdc, bi, bits
    if (!lullDC || lull.w != Round(stripW * 0.46) || lull.h != Round(stripW * 0.28)) {
        LullFree()
        lull.w := Round(stripW * 0.46), lull.h := Round(stripW * 0.28)
        VarSetCapacity(bi, 40, 0), bits := 0
        NumPut(40, bi, 0, "UInt"), NumPut(lull.w, bi, 4, "Int"), NumPut(-lull.h, bi, 8, "Int")
        NumPut(1, bi, 12, "UShort"), NumPut(32, bi, 14, "UShort")
        hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
        lullDC := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr")
        lullBmp := DllCall("CreateDIBSection", "Ptr", hdc, "Ptr", &bi, "UInt", 0, "Ptr*", bits, "Ptr", 0, "UInt", 0, "Ptr")
        lullBits := bits
        DllCall("SelectObject", "Ptr", lullDC, "Ptr", lullBmp)
        DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
    }
    ; unterer Bildrand = Mitte der Leiste, unabhaengig von der Feinabstimmung
    hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
    DllCall("BitBlt", "Ptr", lullDC, "Int", 0, "Int", 0, "Int", lull.w, "Int", lull.h, "Ptr", hdc, "Int", stripX + (stripW - lull.w) // 2, "Int", stripY + stripMid - relY + Round(calH * 0.8555) - lull.h, "UInt", 0x00CC0020)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
    DllCall("GdiFlush")
}

LullFree() {
    global
    if (lullDC)
        DllCall("DeleteDC", "Ptr", lullDC)
    if (lullBmp)
        DllCall("DeleteObject", "Ptr", lullBmp)
    lullDC := 0, lullBmp := 0, lullBits := 0
}

LullLum(deg, r, up) {
    global lull, lullBits
    x := Round(lull.w / 2 + r * Cos(deg * 0.0174533)), y := Round(lull.h - up + r * Sin(deg * 0.0174533))
    if (x < 0 || y < 0 || x >= lull.w || y >= lull.h)
        return -1
    return Lum(NumGet(lullBits + (y * lull.w + x) * 4, "UInt"))
}

; Sucht den dunklen Bogen mit hellem Feld oben und hellem Mond darunter
LullFind() {
    global lull, stripW
    LullGrab()
    best := 0, sr := 0, su := 0, n := 0
    Loop, 14 {
        up := stripW * (0.028 + 0.004 * A_Index)
        Loop, 15 {
            r := stripW * (0.135 + 0.005 * A_Index), dark := 0
            Loop, 12 {
                v := LullLum(204 + 4 * A_Index, r, up)
                dark += (v >= 0 && v < 75)
                v := LullLum(284 + 4 * A_Index, r, up)
                dark += (v >= 0 && v < 75)
                if (A_Index = 6 && dark < 6)
                    break
            }
            if (dark < 16 || LullLum(268, r, up) < 125 || LullLum(272, r, up) < 125 || LullLum(245, r * 0.6, up) + LullLum(295, r * 0.6, up) < 220)
                continue
            if (dark > best)
                best := dark, sr := 0, su := 0, n := 0
            if (dark = best)
                sr += r, su += up, n++
        }
    }
    if (!n)
        return false
    lull.r := sr / n, lull.up := su / n
    return true
}

; Ein Schritt: Pendel verfolgen. true = jetzt klicken
LullStep(now) {
    global lull
    if (!lull.on) {
        if (lull.tries >= 14 || now < lull.next)
            return false
        lull.tries++, lull.next := now + 0.25
        if (LullFind())
            lull.on := 1
        return false
    }
    LullGrab()
    ; auf dem dunklen Bogen ist das helle Pendel gut zu sehen
    bestN := 0, c0 := 0, c1 := 0, zone := 0
    for z, from in [204, 284] {
        a := -1, b := -1, cnt := 0
        Loop, 28 {
            d := from + 2 * (A_Index - 1)
            v := A_Index <= 27 ? Max(LullLum(d, lull.r, lull.up), LullLum(d, lull.r * 1.05, lull.up)) : 0
            if (v >= 95) {
                if (a < 0)
                    a := d, cnt := 0
                b := d, cnt++
            } else if (a >= 0 && (d - b > 7 || A_Index = 28)) {
                if (cnt > bestN)
                    bestN := cnt, c0 := a, c1 := b, zone := from
                a := -1
            }
        }
    }
    dt := now - lull.t
    if (bestN >= 2) {
        half := (c1 - c0) / 2, atLow := c0 <= zone + 1, atHigh := c1 >= zone + 51
        if (atLow && !atHigh)
            pos := c1 - lull.half        ; ragt links noch ins Feld
        else if (atHigh && !atLow)
            pos := c0 + lull.half
        else
            pos := (c0 + c1) / 2, lull.half := lull.half * 0.9 + Min(Max(half, 4), 14) * 0.1
        if (lull.pos != "" && dt > 0.004 && dt < 0.4 && now - lull.seen < 0.25)
            lull.vel := lull.vel * 0.55 + (pos - lull.pos) / dt * 0.45
        lull.pos := pos, lull.seen := now
    } else if (lull.pos != "") {
        ; gerade vor einem hellen Feld: mit dem letzten Tempo weiterrechnen
        if (now - lull.seen < 0.45)
            lull.pos := lull.pos + lull.vel * dt
    }
    lull.t := now
    if (lull.pos = "" || Abs(lull.vel) < 12)
        return false
    p := lull.pos, soon := p + lull.vel * 0.035
    if (Abs(p - 270) > 26)
        lull.a2 := true
    if (p > 218)
        lull.a1 := true
    if (p < 322)
        lull.a3 := true
    if (lull.a2 && Abs(soon - 270) < 7) {
        lull.a2 := false
        return true
    }
    if (lull.a1 && lull.vel < 0 && soon <= 196) {
        lull.a1 := false
        return true
    }
    if (lull.a3 && lull.vel > 0 && soon >= 344) {
        lull.a3 := false
        return true
    }
    return false
}

; Klick, ohne den Balken lange zu stoeren
LullTap() {
    global mouseHeld, lullHits
    lullHits++
    if (mouseHeld) {
        Click, Up
        Sleep, 12
        Click, Down
    } else {
        Click, Down
        Sleep, 18
        Click, Up
    }
}

; ---------------- Bildauswertung: eine Pixelzeile ----------------
Analyze(ByRef fish, ByRef bL, ByRef bR) {
    global
    if (detect = "auto")
        return AnalyzeAuto(fish, bL, bR)
    return AnalyzeHand(fish, bL, bR)
}

NewRound() {
    global
    LullReset()
    lastFish := -1, lastBar := -1, barCols := 0, widths := [], style := "", circleX := -1, circleAt := 0, castWide := [], castAt := 0
    notes := [], noteAt := 0, noteProg := -1, glueAt := 0, noteHold := 0, noteStart := 0, noteOut := 0
    noteRow := 0, noteRes := 0, noteResLost := 0, noteNext := "", noteDone := "", noteText := ""
}

; Mehrere Hinweise stimmen gemeinsam ab: Form, Weiss, Helligkeit, Kanten.
; Faellt einer aus (dunkel, bunt, Muster im Hintergrund), zaehlen die anderen.
AnalyzeAuto(ByRef fish, ByRef bL, ByRef bR) {
    global
    local hdc, tw, q, n, sure
    hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
    DllCall("BitBlt", "Ptr", stripDC, "Int", 0, "Int", 0, "Int", stripW + 40, "Int", stripH, "Ptr", hdc, "Int", stripX - 20, "Int", stripY, "UInt", 0x00CC0020)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
    DllCall("GdiFlush")
    tw := stripW - 1
    ; Halibut Harpoon hat eine eigene Leiste mit festen Farben
    if ((style != "normal" || !inPlay) && ReadHalibut(stripBits, stripW + 40, 20, tw, fish, bL, bR)) {
        style := "halibut"
        lastFish := fish, lastBar := bL
        n := FindCircle(stripBits, stripW + 40, 20, tw)
        if (n >= 0) {
            if (circleX < 0)
                circles++
            circleX := n, circleAt := A_TickCount
        } else if (circleX >= 0 && A_TickCount - circleAt > 150) {
            circleX := -1
        }
        return true
    }
    if (style = "halibut")
        return false
    ; Angeln mit ganz eigener Leiste (Noten, Loeffel, Gold, Drache, grauer Balken)
    n := IsTheme(style) ? ReadTheme(stripBits, stripW + 40, 20, tw, style, fish, bL, bR) : ProbeTheme(fish, bL, bR)
    if (n != "") {
        style := n, castAt := A_TickCount
        CastSteady(bL, bR)
        lastFish := fish, lastBar := bL
        return true
    }
    if (IsTheme(style))
        return false
    ; Castbound: lila Leiste, bunter Balken, Schwert statt Strich
    if (ReadCastbound(stripBits, stripW + 40, 20, tw, fish, bL, bR)) {
        if (fish >= 0)
            style := "castbound", castAt := A_TickCount
        else if (lastFish >= 0 && A_TickCount - castAt < 200)
            fish := lastFish        ; Schwert kurz verdeckt
        else
            return false
        CastSteady(bL, bR)
        lastFish := fish, lastBar := bL
        return true
    }
    if (style = "castbound")
        return false
    q := Max(EndQuality(stripBits, stripW + 40, 20, stripMid, tw, 1, 0.12), EndQuality(stripBits, stripW + 40, 20 + tw, stripMid, tw, -1, 0.12))
    if (!ReadBar(stripBits, stripW + 40, 20, stripMid, tw, lastFish, lastBar, barCols, fish, bL, bR, sure))
        return false
    ; ohne sichtbares Leistenende nur kurz weiterspielen, nie damit anfangen
    ; Leistenende im Dunkeln unsichtbar? Der Halbkreis der Lullaby zaehlt auch
    if (!q && !lull.on && !barCols && sure > 0.45 && Clock() > lull.next) {
        lull.next := Clock() + 0.25
        if (LullFind())
            lull.on := 1
    }
    if (sure > 5 || lull.on)
        q := 1
    if (q)
        endSeen := A_TickCount
    if (sure < (q ? 0.45 : 0.6) || (!q && (!barCols || A_TickCount - endSeen > 1000)))
        return false
    lastFish := fish, lastBar := bL
    if (widths.Length() > 6 || barCols)
        style := "normal"
    if (!barCols) {
        widths.Push(Round(bR - bL))
        n := widths.Length()
        if (n >= 7)
            barCols := MedianOf(widths)
    } else {
        ; Balken schrumpft bei manchen Angeln (Ruinous Oath): Breite laufend nachfuehren.
        ; Der Mittelwert der letzten Bilder haelt kurze Stoerungen heraus.
        widths.Push(Round(bR - bL))
        while (widths.Length() > 7)
            widths.RemoveAt(1)
        barCols := Max(MedianOf(widths), Round(tw * 0.05))
    }
    return true
}

; Castbound. Farben der Leiste und des Schwerts nach DeepFish (Yato).
; fish = -1, wenn nur das Schwert fehlt.
ReadCastbound(bits, stride, x1, tw, ByRef fish, ByRef bL, ByRef bR) {
    global stripMid, stripH
    base := bits + (stripMid * stride + x1) * 4, line := stride * 4, seen := 0
    ; schneller Vortest: ist die Leiste ueberhaupt lila?
    Loop, 24 {
        c := NumGet(base + Round(tw * (A_Index - 0.5) / 24) * 4, "UInt")
        cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255, sum := cr + cg + cb
        if (cb - cg > 20 && cr - cg > 5 && sum >= 160 && sum <= 560)
            seen++
    }
    if (seen < 3)
        return false
    d := Round(tw * 0.012)
    rows := [base - d * line, base, base + d * line, base - Round(tw * 0.042) * line]
    st := Max(1, Round(tw / 400)), n := tw // st, gap := Max(3, Round(n * 0.012)), sGap := Max(2, Round(n * 0.008))
    track := 0, first := -1, final := -1
    b0 := -1, bLast := -1, hole := 0, best := 0, from := 0, to := 0
    s0 := -1, sLast := -1, wide := 0, f := -1
    Loop, % n + 1
    {
        i := A_Index - 1, isTrack := 0, isSword := 0, isBar := 0
        for r, p in rows {
            c := NumGet(p + i * st * 4, "UInt")
            cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255, sum := cr + cg + cb
            if (cg < 95 && cb > 130 && cb - cg > 80 && cr < 165)
                isSword++
            else if (r < 4) {
                if (cb - cg > 20 && cr - cg > 5 && sum >= 160 && sum <= 560)
                    isTrack++
                else if (sum >= 110)
                    isBar++
            }
        }
        if (isTrack >= 2) {
            track++
            if (first < 0)
                first := i
            final := i
        }
        if (isBar >= 2) {
            if (b0 < 0)
                b0 := i
            bLast := i, hole := 0
        } else if (b0 >= 0 && isTrack) {
            hole++                  ; unter dem Schwert zaehlt die Luecke nicht
            if (hole > gap) {
                if (bLast - b0 > best)
                    best := bLast - b0, from := b0, to := bLast
                b0 := -1, hole := 0
            }
        }
        if (isSword >= 2) {
            if (s0 < 0)
                s0 := i
            sLast := i
        } else if (s0 >= 0 && i - sLast > sGap) {
            if (sLast - s0 > wide)
                wide := sLast - s0, f := (s0 + sLast) / 2
            s0 := -1
        }
    }
    if (b0 >= 0 && bLast - b0 > best)
        best := bLast - b0, from := b0, to := bLast
    if (s0 >= 0 && sLast - s0 > wide)
        wide := sLast - s0, f := (s0 + sLast) / 2
    if (track < n * 0.08 || Max(final, to) - Min(first, from) < n * 0.6 || best < n * 0.05 || best > n * 0.92)
        return false
    fish := (f >= 0 && wide * st > tw * 0.006 && wide < n * 0.08) ? f * st : -1
    bL := from * st, bR := to * st
    return true
}

IsTheme(name) {
    return name != "" && InStr("|noten|loeffel|gold|drache|grau|regenbogen|zucker|burger|", "|" . name . "|")
}

; Sucht eine besondere Leiste an der Grundstellung, nicht dort, wohin die
; Feineinstellung der letzten Angel gerutscht ist. Prueft auch waehrend des Spielens
; weiter, falls die Leiste beim Einblenden erst fuer eine normale gehalten wurde.
ProbeTheme(ByRef fish, ByRef bL, ByRef bR) {
    global
    local n, dx, dy, keep, tw, off
    probeN++
    if (style = "castbound" || (inPlay && Mod(probeN, 5)))
        return ""
    dy := homeY - relY
    dx := homeX1 - relX1, tw := homeX2 - homeX1
    if (Abs(dx) > 18 || stripMid + dy + Round(tw * 0.046) >= stripH || stripMid + dy < Round(tw * 0.076))
        return ""
    keep := stripMid, stripMid += dy
    n := ReadTheme(stripBits, stripW + 40, 20 + dx, tw, "", fish, bL, bR)
    ; Erst wenn die richtige Hoehe nichts zeigt, etwas hoeher und tiefer nachsehen.
    ; Das muss dreimal hintereinander passen.
    if (n != "") {
        probeOff := 0
    } else if (!inPlay) {
        off := Round((probeOff ? probeOff : Mod(probeN, 2) ? 7 : -7) * calH / 1080)
        stripMid += off
        n := ReadTheme(stripBits, stripW + 40, 20 + dx, tw, "", fish, bL, bR)
        if (n = "") {
            probeOff := 0, probeHits := 0
        } else {
            probeOff := off > 0 ? 7 : -7
            if (++probeHits < 3)
                n := ""
            else
                dy += off, probeOff := 0
        }
    }
    stripMid := keep
    if (n = "") {
        if (inPlay)
            probeHits := 0
        return ""
    }
    if (inPlay && ++probeHits < 2)
        return ""
    probeHits := 0
    if (inPlay || style = "normal")
        castWide := [], SteerReset()
    if (dx || dy || tw != relX2 - relX1) {
        relX1 := homeX1, relX2 := homeX2, relY += dy
        PrepareStrip()
    }
    return n
}

; Zurueck zur Grundstellung, vor jeder Runde
GoHome() {
    global
    if (detect != "auto" || !homeX2 || (relX1 = homeX1 && relX2 = homeX2 && relY = homeY))
        return
    relX1 := homeX1, relX2 := homeX2, relY := homeY
    PrepareStrip()
}

KindName() {
    global style, detect
    static names := {halibut: "Halibut", castbound: "Castbound", regenbogen: "Castbound", zucker: "Zuckerstange", burger: "Burger", noten: "Noten-Angel", loeffel: "Löffel", gold: "Gold", drache: "Drache", grau: "grauer Balken"}
    if (detect != "auto")
        return "von Hand"
    return names.HasKey(style) ? names[style] : "normal"
}

; Bild vom unteren Teil des Spiels speichern, damit man sieht, was nicht erkannt wurde.
; Hoechstens 12 Bilder, das aelteste wird ueberschrieben.
SaveHelp(why) {
    global
    local cx, cy, cw, ch, shot, dir, file, si, token, pic, clsid, y0, txt
    if (!GetClient(cx, cy, cw, ch))
        return
    dir := A_ScriptDir . "\AngelMakro_Bilder"
    FileCreateDir, %dir%
    helpN := Mod(helpN, 12) + 1
    file := dir . "\Bild_" . SubStr("0" . helpN, -1) . ".png"
    y0 := Round(ch * 0.55), shot := {}
    TakeShot(shot, cx, cy + y0, cw, ch - y0)
    if (!DllCall("GetModuleHandle", "Str", "gdiplus", "Ptr"))
        DllCall("LoadLibrary", "Str", "gdiplus")
    VarSetCapacity(si, 24, 0), NumPut(1, si, 0, "UInt"), token := 0, pic := 0
    DllCall("gdiplus\GdiplusStartup", "Ptr*", token, "Ptr", &si, "Ptr", 0)
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "Ptr", shot.bmp, "Ptr", 0, "Ptr*", pic)
    VarSetCapacity(clsid, 16, 0)
    DllCall("ole32\CLSIDFromString", "WStr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "Ptr", &clsid)
    FileDelete, %file%
    if (pic) {
        DllCall("gdiplus\GdipSaveImageToFile", "Ptr", pic, "WStr", file, "Ptr", &clsid, "Ptr", 0)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pic)
    }
    DllCall("gdiplus\GdiplusShutdown", "Ptr", token)
    FreeShot(shot)
    txt := A_Now . " Bild_" . SubStr("0" . helpN, -1) . " " . why . " | 1.7 " . detect . " Art " . style . " Fenster " . cw . "x" . ch . " Leiste " . relX1 . "-" . relX2 . " y " . relY . " Grund " . homeX1 . "-" . homeX2 . " y " . homeY . "`n"
    FileAppend, %txt%, %dir%\Info.txt
}

; Leisten mit eigenem Aussehen. Gibt den Namen zurueck oder "".
; now = schon erkannte Sorte: dann wird nur noch diese geprueft.
ReadTheme(bits, stride, x1, tw, now, ByRef fish, ByRef bL, ByRef bR) {
    global stripMid
    if (now != "" && !IsTheme(now))
        return ""
    base := bits + (stripMid * stride + x1) * 4, line := stride * 4
    if (now = "") {
        ; schneller Vortest auf der Mitte der Leiste
        purple := 0, gold := 0, teal := 0, pale := 0, grey := 0, rain := 0, candy := 0, food := 0
        for k, dy in [0, -0.012] {
            Loop, 30 {
                c := NumGet(base + Round(dy * tw) * line + Round(tw * (A_Index - 0.5) / 30) * 4, "UInt")
                cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
                mx := Max(cr, cg, cb), mn := Min(cr, cg, cb)
                if (cb - cg > 60 && cb > 110 && cr > cg)
                    purple++
                if (cr - cb > 45 && cr >= cg && cg > cb && cr > 120)
                    gold++
                if (cb - cr > 8 && mx < 175)
                    teal++
                if (mn > 150)
                    pale++
                if (mx - mn <= 28 && mx > 55 && mx < 195)
                    grey++
                if (cg - cr > 12 && cg > 140 || cb - cr > 40 && cb > 140)
                    rain++
                if (cr - cg > 80 && cr > 150 && cr > cb)
                    candy++
                if (Max(cr, cg) - cb > 45 && Max(cr, cg) > 120)
                    food++
            }
        }
        try := (rain >= 3 ? "regenbogen|" : "") . (candy >= 3 ? "zucker|" : "") . (food >= 26 ? "burger|" : "") . (purple >= 6 ? "loeffel|" : "") . (gold >= 24 ? "gold|" : "") . (pale >= 34 ? "noten|" : "") . (teal >= 30 ? "drache|" : "") . (grey >= 12 ? "grau|" : "")
    } else {
        try := now . "|"
    }
    Loop, Parse, try, |
    {
        if (A_LoopField = "")
            continue
        fn := "Theme_" . A_LoopField
        if (%fn%(base, line, tw, fish, bL, bR))
            return A_LoopField
    }
    return ""
}

; Senkrechte Linien, die durch alle Zeilen gehen. sign = 1: hell, -1: dunkel, 0: Farbsprung
VertLines(base, line, tw, rows, sign, least, need) {
    st := Max(1, Round(tw / 760)), out := [], from := -1, n := tw // st
    d := Max(3, Round(tw * 0.0055)) * 4, ptr := []
    for k, dy in rows
        ptr.Push(base + Round(dy * tw) * line)
    m := ptr.Length(), miss := m - need, bestQ := 0, bestI := 0
    Loop, % n + 1
    {
        i := (A_Index - 1) * st, hit := 0, fail := 0, q := 0
        for k, p in ptr {
            a := NumGet(p + i * 4 - d, "UInt"), b := NumGet(p + i * 4 + d, "UInt")
            if (sign) {
                c := NumGet(p + i * 4, "UInt")
                v := ((c >> 16) & 255) + ((c >> 8) & 255) + (c & 255)
                va := ((a >> 16) & 255) + ((a >> 8) & 255) + (a & 255), vb := ((b >> 16) & 255) + ((b >> 8) & 255) + (b & 255)
                e := sign > 0 ? Min(v - va, v - vb) : Min(va - v, vb - v)
            } else {
                e := Abs((a & 255) - (b & 255)) + Abs(((a >> 8) & 255) - ((b >> 8) & 255)) + Abs(((a >> 16) & 255) - ((b >> 16) & 255))
            }
            if (e >= least)
                hit++, q += Min(e, least * 4)
            else if (++fail > miss)
                break
        }
        if (hit >= need) {
            if (from < 0)
                from := i, bestQ := 0
            if (q > bestQ)
                bestQ := q, bestI := i
        } else if (from >= 0) {
            out.Push([bestI, bestQ])
            from := -1
        }
    }
    if (from >= 0)
        out.Push([bestI, bestQ])
    return out
}

; Schmaler blaugrauer Strich, wie bei den normalen Angeln: dunkler und
; blauer als die Stellen links und rechts daneben
SlateLine(base, line, tw) {
    ptr := [], from := -1, best := 0, x := -1, d := Round(tw * 0.013)
    for k, dy in [-0.034, -0.015, -0.011, -0.0085, -0.005, 0.005, 0.0085, 0.011, 0.015, 0.032]
        ptr.Push(base + Round(dy * tw) * line)
    Loop, % tw - 2 * d + 1
    {
        i := A_Index - 1 + d, hit := 0
        for k, p in ptr {
            c := NumGet(p + i * 4, "UInt"), cr := (c >> 16) & 255, cb := c & 255, cg := (c >> 8) & 255
            if (cb < 180 && cb - cr > -14 && cb - cr < 60 && cb >= cg - 7) {
                a := NumGet(p + (i - d) * 4, "UInt"), b := NumGet(p + (i + d) * 4, "UInt")
                ar := (a >> 16) & 255, ab := a & 255, br := (b >> 16) & 255, bb := b & 255
                if (cb - cr - Max(ab - ar, bb - br) >= 9 && Min(ar + ((a >> 8) & 255), br + ((b >> 8) & 255)) - cr - cg >= 24)
                    hit++
            }
            if (k - hit > 6)
                break
        }
        if (hit >= 4) {
            if (from < 0)
                from := i, sum := 0
            sum += hit
        } else if (from >= 0) {
            w := i - from
            if (w >= tw * 0.003 && w <= tw * 0.02 && sum > best)
                best := sum, x := (from + i - 1) / 2
            from := -1
        }
    }
    return x
}

; Goldene Leiste mit Mustern: Balken = Kasten mit dunklem Rand
Theme_gold(base, line, tw, ByRef fish, ByRef bL, ByRef bR) {
    fish := SlateLine(base, line, tw)
    if (fish < 0)
        return false
    list := VertLines(base, line, tw, [-0.023, -0.018, -0.013, -0.007, 0.007, 0.013, 0.018, 0.023], -1, 24, 5)
    ; Der Balken ist hoeher als die Leiste: knapp darueber und darunter noch goldfarben
    s := [], s[0] := 0, p1 := base - Round(tw * 0.0245) * line, p2 := base + Round(tw * 0.0245) * line
    Loop, % tw + 1
    {
        i := (A_Index - 1) * 4, a := NumGet(p1 + i, "UInt"), b := NumGet(p2 + i, "UInt")
        s[A_Index] := s[A_Index - 1] + (((a >> 16) & 255) - (a & 255) > 30 && ((b >> 16) & 255) - (b & 255) > 30)
    }
    return BestPair(list, tw, fish, bL, bR, s)
}

; Drache: Balken = weisser Rahmen, Fisch = blauer Eiszapfen
Theme_drache(base, line, tw, ByRef fish, ByRef bL, ByRef bR) {
    list := VertLines(base, line, tw, [-0.016, -0.012, -0.008, -0.004, 0.004, 0.008, 0.012, 0.016], 1, 60, 6)
    if (!BestPair(list, tw, -99, bL, bR))
        return false
    ptr := [], from := -1, last := -1, best := 0, fish := -1, gap := Round(tw * 0.004)
    for k, dy in [0.030, 0.034, 0.038, 0.042]
        ptr.Push(base + Round(dy * tw) * line)
    Loop, % tw + 1
    {
        i := A_Index - 1, hit := 0
        for k, p in ptr {
            c := NumGet(p + i * 4, "UInt"), cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
            if (cb - cr > 62 && cb - cg > 22 && cb > 110)
                hit++
        }
        if (hit >= 2) {
            if (from < 0)
                from := i, sum := 0
            last := i, sum += hit
        } else if (from >= 0 && i - last > gap) {
            w := last - from + 1
            if (w >= tw * 0.016 && w <= tw * 0.06 && sum > best && IcyAt(base, line, tw, from, last))
                best := sum, fish := (from + last) / 2
            from := -1
        }
    }
    return fish >= 0
}

; Castbound: Balken oben gelb und unten blau, Schwert lila. Die Leiste dahinter ist
; durchsichtig und nimmt die Farbe vom Boden an, darum zaehlt sie hier nicht.
Theme_regenbogen(base, line, tw, ByRef fish, ByRef bL, ByRef bR) {
    up := [], down := [], sw := [], gap := Round(tw * 0.014)
    for k, dy in [-0.020, -0.016, -0.012]
        up.Push(base + Round(dy * tw) * line)
    for k, dy in [0.012, 0.016, 0.020]
        down.Push(base + Round(dy * tw) * line)
    for k, dy in [-0.050, -0.040, -0.014, -0.004, 0.006, 0.014]
        sw.Push(base + Round(dy * tw) * line)
    b0 := -1, last := -1, best := 0, s0 := -1, sl := -1, top := 0, fish := -1, hole := 0, parts := []
    Loop, % tw // 2 + 1
    {
        i := (A_Index - 1) * 2, y := 0, b := 0, q := 0
        for k, p in sw {
            c := NumGet(p + i * 4, "UInt"), cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
            if (cb - cg > 58 && cr - cg > 8 && cr < 175 && cb > 105 && cb - cr > 20)
                q++
        }
        if (q >= 2) {
            if (s0 < 0)
                s0 := i, sum := 0, mid := 0
            sl := i, sum += q, mid += q * i
        } else if (s0 >= 0 && i - sl > tw * 0.012) {
            if (sl - s0 >= tw * 0.01 && sl - s0 < tw * 0.07 && sum > top)
                top := sum, fish := mid / sum
            s0 := -1
        }
        for k, p in up {
            c := NumGet(p + i * 4, "UInt"), cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
            if (cg > 150 && cr > 100 && cg - cb > 24)
                y++
        }
        if (y)
            for k, p in down {
                c := NumGet(p + i * 4, "UInt"), cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
                if (cb > 130 && cb - cr > 30 && cg > 100)
                    b++
            }
        if (y && b && y + b >= 3) {
            if (b0 < 0)
                b0 := i
            last := i, hole := 0
        } else if (b0 >= 0) {
            if (!q)
                hole += 2           ; das Schwert selbst zaehlt nicht als Luecke
            if (hole > gap) {
                parts.Push([b0, last])
                b0 := -1, hole := 0
            }
        }
    }
    if (b0 >= 0)
        parts.Push([b0, last])
    if (s0 >= 0 && sl - s0 >= tw * 0.01 && sl - s0 < tw * 0.07 && sum > top)
        top := sum, fish := mid / sum
    if (fish < 0)
        return false
    ; das Schwert kann den Balken optisch in zwei Stuecke teilen
    for k, q in parts {
        if (k > 1 && last - fish < 0 && fish - last < tw * 0.045 && q[1] - fish > 0 && q[1] - fish < tw * 0.045)
            last := q[2]
        else
            b0 := q[1], last := q[2]
        if (last - b0 > best)
            best := last - b0, bL := b0, bR := last
    }
    return best > tw * 0.05 && best < tw * 0.92
}

; Zuckerstange: Balken rot-weiss gestreift, Schwert rot-weiss
Theme_zucker(base, line, tw, ByRef fish, ByRef bL, ByRef bR) {
    global lastFish
    ptr := [], sw := [], gap := Round(tw * 0.012)
    for k, dy in [-0.018, -0.011, -0.004, 0.004, 0.011, 0.018]
        ptr.Push(base + Round(dy * tw) * line)
    for k, dy in [-0.072, -0.066, -0.060, -0.054, -0.048, -0.042]
        sw.Push(base + Round(dy * tw) * line)
    b0 := -1, last := -1, best := 0, s0 := -1, sl := -1, top := 0, fish := -1
    Loop, % tw // 2 + 1
    {
        i := (A_Index - 1) * 2, hit := 0, red := 0, q := 0, mark := -1
        for k, p in ptr {
            c := NumGet(p + i * 4, "UInt"), cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
            if (cr > 165 && cr - cg > 70 && cb - cg < 90)
                hit++, red++, mark := k = 3 ? 1 : mark
            else if (cr > 170 && cg > 150 && cb > 150)
                hit++, mark := k = 3 ? 0 : mark
        }
        if (hit >= 5) {
            if (b0 < 0)
                b0 := i, reds := 0, whites := 0, flips := 0, was := -1
            if (mark >= 0) {
                if (was >= 0 && mark != was)
                    flips++
                was := mark
            }
            last := i, reds += red, whites += hit - red
        } else if (b0 >= 0 && i - last > gap) {
            if (last - b0 > best && reds * 5 > whites && whites * 5 > reds && flips * tw * 0.04 > last - b0)
                best := last - b0, bL := b0, bR := last
            b0 := -1
        }
        for k, p in sw {
            c := NumGet(p + i * 4, "UInt"), cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
            if (cr > 150 && cr - cg > 55 && cr - cb > 25)
                q++
        }
        if (q >= 2) {
            if (s0 < 0)
                s0 := i, sum := 0
            sl := i, sum += q
        } else if (s0 >= 0 && i - sl > tw * 0.026) {
            if (sl - s0 >= tw * 0.012 && sl - s0 < tw * 0.07) {
                q := sum - (lastFish >= 0 ? Abs((s0 + sl) / 2 - lastFish) / tw * 200 : 0) + 1000
                if (q > top)
                    top := q, fish := (s0 + sl) / 2
            }
            s0 := -1
        }
    }
    if (b0 >= 0 && last - b0 > best && reds * 5 > whites && whites * 5 > reds && flips * tw * 0.04 > last - b0)
        best := last - b0, bL := b0, bR := last
    return fish >= 0 && best > tw * 0.07 && best < tw * 0.92
}

; Burger: Balken mit weissem Rahmen, Messer mit silberner Klinge
Theme_burger(base, line, tw, ByRef fish, ByRef bL, ByRef bR) {
    ptr := [], s0 := -1, sl := -1, top := 0, fish := -1
    for k, dy in [-0.034, -0.015, -0.009, -0.003, 0.003, 0.009, 0.015, 0.034, 0.042]
        ptr.Push(base + Round(dy * tw) * line)
    Loop, % tw // 2 + 1
    {
        i := (A_Index - 1) * 2, q := 0
        for k, p in ptr {
            c := NumGet(p + i * 4, "UInt"), cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
            if (Max(cr, cg, cb) - Min(cr, cg, cb) < 36 && cb > 105)
                q++
        }
        if (q >= 6) {
            if (s0 < 0)
                s0 := i, sum := 0
            sl := i, sum += q
        } else if (s0 >= 0 && i - sl > 4) {
            if (sl - s0 >= tw * 0.014 && sl - s0 < tw * 0.06 && sum > top)
                top := sum, fish := (s0 + sl) / 2
            s0 := -1
        }
    }
    if (fish < 0)
        return false
    list := VertLines(base, line, tw, [-0.014, -0.010, -0.006, -0.002, 0.002, 0.006, 0.010, 0.014], 1, 45, 6)
    ; der Balken ist hoeher als die Leiste: oben und unten laeuft sein weisser Rand
    s := [], s[0] := 0
    Loop, % tw + 1
    {
        i := A_Index - 1, hit := 0
        for k, sign in [-1, 1]
            Loop, 9 {
                c := NumGet(base + sign * Round(tw * (0.0235 + A_Index * 0.0013)) * line + i * 4, "UInt")
                if (Min((c >> 16) & 255, (c >> 8) & 255, c & 255) > 185) {
                    hit++
                    break
                }
            }
        s[A_Index] := s[A_Index - 1] + (hit > 0)
    }
    return BestPair(list, tw, fish, bL, bR, s)
}

; Eiszapfen: auch in der Leiste hell oder blau, nicht nur darunter
IcyAt(base, line, tw, a, b) {
    n := 0
    for k, dy in [-0.012, -0.006, 0, 0.006, 0.012] {
        p := base + Round(dy * tw) * line, i := a
        while (i <= b) {
            c := NumGet(p + i * 4, "UInt")
            if ((c & 255) > 165 && ((c >> 8) & 255) > 135) {
                n++
                break
            }
            i += 2
        }
    }
    return n >= 3
}

; Zwei passende Raender: gleich deutlich und weit genug auseinander
BestPair(list, tw, fish, ByRef bL, ByRef bR, tall := "") {
    global castWide
    w0 := castWide.Length() >= 5 ? MedianOf(castWide) : 0, top := 0
    for i, a in list {
        if (Abs(a[1] - fish) < tw * 0.012)
            continue
        for j, b in list {
            w := b[1] - a[1]
            if (j <= i || w < tw * 0.12 || w > tw * 0.92 || Abs(b[1] - fish) < tw * 0.012)
                continue
            q := Min(a[2], b[2])
            if (tall && tall[b[1] + 1] - tall[a[1]] < w * 0.8)
                continue
            if (w0)
                q -= Abs(w - w0) / tw * 3000
            if (q > top)
                top := q, bL := a[1], bR := b[1]
        }
    }
    return top > 0
}

; Glatter grauer Balken vor bunter oder heller Leiste. Der Balken ist hoeher
; als die Leiste, darum wird auch knapp ueber und unter ihr gemessen.
Theme_grau(base, line, tw, ByRef fish, ByRef bL, ByRef bR) {
    fish := SlateLine(base, line, tw)
    if (fish < 0)
        return false
    ptr := [], ref := []
    for k, dy in [-0.015, -0.009, 0.009, 0.015, -0.024, 0.024] {
        p := base + Round(dy * tw) * line, txt := "", cnt := 0
        Loop, 60 {
            c := NumGet(p + Round((A_Index - 0.5) * tw / 60) * 4, "UInt")
            cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255, mx := Max(cr, cg, cb)
            if (mx - Min(cr, cg, cb) <= 28 && mx > 74 && mx < 222)
                txt .= (cr + cg + cb) . "." . (c & 0xFFFFFF) . "`n", cnt++
        }
        if (cnt < 8)
            return false
        Sort, txt, N
        part := StrSplit(StrSplit(txt, "`n")[cnt // 2 + 1], ".")
        ptr.Push(p), ref.Push(part[2])
    }
    gap := Round(tw * 0.012), b0 := -1, last := -1, best := 0, tall := 0, t0 := 0
    Loop, % tw // 2 + 1
    {
        i := (A_Index - 1) * 2, hit := 0
        near := Abs(i - fish) < tw * 0.012
        Loop, 4
            if (ColDiff(NumGet(ptr[A_Index] + i * 4, "UInt"), ref[A_Index]) <= 20)
                hit++
        if (hit >= 3) {
            if (b0 < 0)
                b0 := i, t0 := 0
            last := i
            if (ColDiff(NumGet(ptr[5] + i * 4, "UInt"), ref[1]) <= 34 || ColDiff(NumGet(ptr[6] + i * 4, "UInt"), ref[4]) <= 34)
                t0++
        } else if (b0 >= 0 && !near && i - last > gap) {
            if (last - b0 > best)
                best := last - b0, bL := b0, bR := last, tall := t0
            b0 := -1
        }
    }
    if (b0 >= 0 && last - b0 > best)
        best := last - b0, bL := b0, bR := last, tall := t0
    return best > tw * 0.12 && best < tw * 0.92 && tall * 2 > best * 0.65
}

; Loeffel und Messer: weisser Balken vor kraeftig lila Leiste mit weisser Schrift
Theme_loeffel(base, line, tw, ByRef fish, ByRef bL, ByRef bR) {
    ptr := [], b0 := -1, last := -1, best := 0, track := 0, run := 0
    for k, dy in [-0.007, -0.0035, 0, 0.0035, 0.007]
        ptr.Push(base + Round(dy * tw) * line)
    Loop, % tw // 2 + 1
    {
        i := (A_Index - 1) * 2, hit := 0, dark := 0
        for k, p in ptr {
            c := NumGet(p + i * 4, "UInt"), cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
            if (cb - cg > 45 && cr > cg && cb > 100)
                hit++
            else if (cg < 145 && cb - cg < 42)
                dark++
        }
        if (hit >= 1)
            track++, run++
        else
            run := 0
        ; der Rand ist eine schwarze Linie, die Schrift auf der Leiste ist nur weiss
        if (!hit && dark) {
            if (b0 < 0)
                b0 := i
            last := i
        } else if (b0 >= 0 && run >= 2) {
            if (last - b0 > best)
                best := last - b0, bL := b0, bR := last
            b0 := -1
        }
    }
    if (b0 >= 0 && last - b0 > best)
        best := last - b0, bL := b0, bR := last
    if (track * 2 < tw * 0.12 || best < tw * 0.12 || best > tw * 0.9)
        return false
    ; Fisch: kleines weisses Messer mit schwarzem Rand ueber der Leiste
    ptr := [], from := -1, top := 0, fish := -1
    for k, dy in [-0.074, -0.068, -0.062, -0.056, -0.050]
        ptr.Push(base + Round(dy * tw) * line)
    d := Round(tw * 0.011), lo := Round(tw * 0.006), hi := Round(tw * 0.022)
    Loop, % tw // 2 - 1
    {
        i := A_Index * 2, q := 0
        for k, p in ptr {
            if (k - 1 - q > 2)
                break
            c := NumGet(p + i * 4, "UInt")
            v := Min((c >> 16) & 255, (c >> 8) & 255, c & 255)
            if (v < 120)
                continue
            ; naechster dunkler Rand links und rechts
            a := 0, b := 0, w := lo
            while (w <= hi && !(a && b)) {
                if (!a) {
                    c := NumGet(p + (i - w) * 4, "UInt")
                    if (v * 3 - ((c >> 16) & 255) - ((c >> 8) & 255) - (c & 255) > 190)
                        a := w
                }
                if (!b) {
                    c := NumGet(p + (i + w) * 4, "UInt")
                    if (v * 3 - ((c >> 16) & 255) - ((c >> 8) & 255) - (c & 255) > 190)
                        b := w
                }
                w++
            }
            if (a && b && Abs(a - b) <= 3)
                q++
        }
        if (q >= 3) {
            if (from < 0)
                from := i, sum := 0, cnt := 0
            sum += i * q, cnt += q
        } else if (from >= 0) {
            if (cnt > top)
                top := cnt, fish := sum / cnt
            from := -1
        }
    }
    return fish >= 0
}

; Noten-Angel (Pinion's Aria): helle Leiste, Strich oben tuerkis und unten lila
Theme_noten(base, line, tw, ByRef fish, ByRef bL, ByRef bR) {
    fish := -1, up := [], down := [], bestQ := 0
    for k, dy in [-0.036, -0.033, -0.030]
        up.Push(base + Round(dy * tw) * line)
    for k, dy in [0.031, 0.034, 0.037]
        down.Push(base + Round(dy * tw) * line)
    from := -1
    Loop, % tw + 1
    {
        i := A_Index - 1, t := 0, m := 0
        for k, p in up {
            c := NumGet(p + i * 4, "UInt"), cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
            if (cg - cr > 38 && cb - cr > 28 && cg > 150)
                t++
        }
        for k, p in down {
            c := NumGet(p + i * 4, "UInt"), cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
            if (cb - cg > 30 && cr - cg > 10 && cb > 165)
                m++
        }
        if (t + m >= 2) {
            if (from < 0)
                from := i, sum := 0, ts := 0, ms := 0
            sum += t + m, ts += t, ms += m
        } else if (from >= 0) {
            w := i - from
            if (w >= tw * 0.003 && w <= tw * 0.025 && ts && ms && sum > bestQ)
                bestQ := sum, fish := (from + i - 1) / 2
            from := -1
        }
    }
    if (fish < 0)
        return false
    ; Balken: hoeher als die Leiste. Oben und unten zaehlt, wo die helle Farbe weitergeht.
    st := 2, n := tw // st, s := [], e := [], s[0] := 0
    a1 := base - Round(tw * 0.0245) * line, a2 := base - Round(tw * 0.013) * line
    b1 := base + Round(tw * 0.0245) * line, b2 := base + Round(tw * 0.013) * line
    Loop, % n + 1
    {
        i := (A_Index - 1) * st * 4
        ; oben und unten getrennt zaehlen, eine Seite allein kann taeuschen
        d := Min(ColDiff(NumGet(a1 + i, "UInt"), NumGet(a2 + i, "UInt")), 60) + Min(ColDiff(NumGet(b1 + i, "UInt"), NumGet(b2 + i, "UInt")), 60)
        s[A_Index] := s[A_Index - 1] + d / 2
        e[A_Index - 1] := 0
    }
    for k, q in VertLines(base, line, tw, [-0.015, -0.010, -0.005, 0, 0.005, 0.010, 0.015], 0, 24, 5)
        if (Abs(q[1] - fish) > tw * 0.012)
            e[Round(q[1] / st)] := 1
    cand := [], cand.Push(0)
    Loop, % n - 1
        if (e[A_Index])
            cand.Push(A_Index)
    cand.Push(n)
    top := 0.25, all := s[n + 1]
    for k, i in cand
        for q, j in cand {
            w := j - i
            if (w < n * 0.15 || w > n * 0.75)
                continue
            in := (s[j + 1] - s[i]) / (w + 1), out := (all - s[j + 1] + s[i]) / Max(1, n - w)
            v := (out - in) / 30 + (i ? e[i] * 0.15 : 0.1) + (j < n ? e[j] * 0.15 : 0.1)
            if (v > top)
                top := v, bL := i * st, bR := j * st
        }
    return top > 0.25
}

; ---------------- Noten: finden, verfolgen, auffangen ----------------
NoteGrab(now) {
    global
    local bi, hdc, bits, found, y, x, p, c, from, i, b, t, hit, k, old, sp, w, r0, seen, warm, cool
    w := notes.Length() ? 0.11 : 0.05
    for i, b in notes
        if (b.n < 5)
            w := 0.03
    if (now - noteAt < w)
        return
    noteAt := now
    if (!noteDC) {
        noteTop := Round(calH * 0.10), noteH := Round(calH * 0.93) - noteTop
        VarSetCapacity(bi, 40, 0)
        NumPut(40, bi, 0, "UInt"), NumPut(stripW, bi, 4, "Int"), NumPut(-noteH, bi, 8, "Int"), NumPut(1, bi, 12, "UShort"), NumPut(32, bi, 14, "UShort")
        hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
        noteDC := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr"), bits := 0
        noteBmp := DllCall("CreateDIBSection", "Ptr", hdc, "Ptr", &bi, "UInt", 0, "Ptr*", bits, "Ptr", 0, "UInt", 0, "Ptr")
        noteBits := bits
        DllCall("SelectObject", "Ptr", noteDC, "Ptr", noteBmp)
        DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
        if (!noteBits)
            return
    }
    hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
    DllCall("BitBlt", "Ptr", noteDC, "Int", 0, "Int", 0, "Int", stripW, "Int", noteH, "Ptr", hdc, "Int", stripX, "Int", stripY + stripMid - relY + noteTop, "UInt", 0x00CC0020)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
    DllCall("GdiFlush")
    ; Fortschritt: helles Stueck gegen lila Rest
    warm := 0, cool := 0
    p := noteBits + (Round(calH * 0.9111) - noteTop) * stripW * 4
    Loop, 50 {
        c := NumGet(p + Round(stripW * (0.24 + A_Index * 0.0102)) * 4, "UInt")
        r0 := (c >> 16) & 255, b := c & 255
        if (r0 > 215 && r0 >= b - 5)
            warm++
        else if (b - r0 > 25 && b > 150)
            cool++
    }
    noteProg := warm + cool >= 38 ? warm / (warm + cool) : -1
    ; helle blaue Stellen von unten nach oben
    found := [], y := Round(relY - calH * 0.045) - noteTop
    while (y > 0) {
        p := noteBits + y * stripW * 4, x := 4, from := -1
        while (x <= stripW) {
            hit := false
            if (x < stripW) {
                c := NumGet(p + x * 4, "UInt")
                b := c & 255
                if (b > 236) {
                    r0 := (c >> 16) & 255, k := (c >> 8) & 255
                    hit := (Abs(r0 - 178) <= 20 && Abs(k - 207) <= 20)
                }
            }
            if (hit) {
                if (from < 0)
                    from := x
            } else if (from >= 0) {
                w := x - from
                if (w >= 8 && w <= stripW * 0.16) {
                    seen := false
                    for i, t in found
                        if (Abs(t[1] - from - w / 2) <= stripW * 0.055 && t[3] - y <= 60) {
                            t[3] := y, t[1] := (t[1] * t[4] + from + w / 2) / (t[4] + 1), t[4]++, seen := true
                            break
                        }
                    if (!seen && found.Length() < 12) {
                        ; Unterkante genau suchen, sonst stimmt die Fallzeit nicht
                        k := 0, i := noteBits + (y * stripW + Round(from + w / 2)) * 4
                        Loop, 13 {
                            t := NumGet(i + A_Index * stripW * 4, "UInt")
                            if ((t & 255) < 230 || Abs(((t >> 16) & 255) - 178) > 26 || Abs(((t >> 8) & 255) - 207) > 26)
                                break
                            k := A_Index
                        }
                        found.Push([from + w / 2, y + k, y, 1])
                    }
                }
                from := -1
            }
            x += 4
        }
        y -= 13
    }
    ; mit den Noten von eben verbinden. Was sich nicht bewegt, ist Hintergrund.
    old := notes, notes := []
    for i, t in found {
        hit := 0
        for k, b in old
            if (!b.used && Abs(b.x - t[1]) < stripW * 0.045 && t[2] >= b.y - 6 && t[2] - b.y < calH * (0.05 + (now - b.t) * 1.4)) {
                hit := b, b.used := 1
                break
            }
        if (hit)
            notes.Push({x: hit.x * 0.7 + t[1] * 0.3, y: t[2], t: now, y0: hit.y0, t0: hit.t0, n: hit.n + 1, used: 0})
        else
            notes.Push({x: t[1], y: t[2], t: now, y0: t[2], t0: now, n: 1, used: 0})
    }
    ; kurz verschwundene behalten, sie fallen weiter
    for k, b in old
        if (!b.used && b.n >= 3 && now - b.t < 0.35 && (b.y - b.y0) / (b.t - b.t0) > calH * 0.25)
            notes.Push(b)
}

; Wie lange braucht der Balken fuer die Strecke d, wenn er dort auch bremst?
; w = jetziges Tempo zum Ziel hin, a = Beschleunigung
NoteTime(d, w, a) {
    if (d < 0)
        d := -d, w := -w
    if (w < 0 || w * w <= 2 * a * d)
        return (2 * Sqrt(Max(0, w * w / 2 + a * d)) - w) / a
    return w / a + 2 * Sqrt((w * w / (2 * a) - d) / a)
}

Clamp(v, lo, hi) {
    return Min(Max(v, lo), hi)
}

; Noten-Angel: 7 Noten in Folge, eine verpasst = wieder von vorn. Danach haengt der
; Fisch fest am Balken (Resonance), dann zaehlen nur noch die Noten.
NotePlan(now, f, l, r) {
    global notes, noteProg, stripW, relY, calH, noteTop, circleX, glueAt, glueLo, glueHi, noteHold, steerAcc, steerLast, react, noteLoss, noteOut, noteOutP
    global noteRow, noteRes, noteResLost, noteNext, noteDone, noteText
    NoteGrab(now)
    tw := stripW - 1, c := (l + r) / 2 / tw, half := (r - l) / 2 / tw, f := f / tw
    ; Noten nach Landezeit sortieren
    list := []
    for i, b in notes {
        if (b.n < 3 || b.t - b.t0 < 0.06)
            continue
        v := (b.y - b.y0) / (b.t - b.t0)
        if (v < calH * 0.25 || v > calH * 1.6)
            continue
        at := b.t + (relY - calH * 0.02 - noteTop - b.y) / v, x := b.x / tw
        if (at < now - 0.4 || (IsObject(noteDone) && Abs(at - noteDone[1]) < 0.3 && Abs(x - noteDone[2]) < 0.06))
            continue
        k := 1
        while (k <= list.Length() && list[k][1] < at)
            k++
        list.InsertAt(k, [at, x])
    }
    ; ist die naechste Note jetzt unten? Dann zaehlen: im Balken oder daneben
    if (list.Length() && list[1][1] <= now)
        noteNext := list.RemoveAt(1)
    else if (IsObject(noteNext) && noteNext[1] > now)
        noteNext := list.Length() ? list[1] : noteNext
    if (IsObject(noteNext) && noteNext[1] <= now) {
        if (now - noteNext[1] < 0.3)
            noteRow := Abs(noteNext[2] - c) <= half - 0.005 ? noteRow + 1 : 0
        noteDone := noteNext, noteNext := ""
    } else if (list.Length())
        noteNext := list[1]
    circleX := list.Length() ? list[1][2] * tw : -1
    ; Resonance erkennen: der Fisch bleibt in der Mitte, obwohl der Balken faehrt
    off := Abs(f - c)
    if (off < 0.025) {
        if (!glueAt)
            glueAt := now, glueLo := c, glueHi := c
        glueLo := Min(glueLo, c), glueHi := Max(glueHi, c)
    } else
        glueAt := 0
    if (noteRes) {
        if (off <= 0.06)
            noteResLost := 0
        else if (!noteResLost)
            noteResLost := now
        else if (now - noteResLost > 0.25)
            noteRes := 0, noteRow := noteRow >= 7 ? 0 : noteRow, noteResLost := 0, glueAt := 0
    } else if (glueAt && ((noteRow >= 7 && now - glueAt > 0.1) || (noteRow >= 6 && now - glueAt > 0.4 && glueHi - glueLo > 0.12) || (now - glueAt > 1.2 && glueHi - glueLo > 0.3)))
        noteRes := 1, noteResLost := 0
    k := noteRes ? "Fisch hängt, nur noch Noten" : "Noten: " . noteRow . " von 7"
    if (k != noteText) {
        noteText := k
        Status(k)
    }
    ; wie schnell faellt der Fortschritt, wenn der Fisch draussen ist?
    if (off > half && noteProg >= 0) {
        if (!noteOut)
            noteOut := now, noteOutP := noteProg
        else if (now - noteOut > 0.35 && noteOutP > noteProg)
            noteLoss := noteLoss * 0.7 + Clamp((noteOutP - noteProg) / (now - noteOut), 0.04, 0.6) * 0.3, noteOut := now, noteOutP := noteProg
    } else
        noteOut := 0
    if (!list.Length()) {
        noteHold := 0
        return (noteRes ? c : f) * tw
    }
    ; wo ist der Balken, wenn der naechste Klick wirkt?
    ahead := react / 1000, a := Max(0.6, steerAcc), v := Slope(now, 0, 0.09, 2) / tw, p := steerLast ? a : -a
    c0 := c + v * ahead + p * ahead * ahead / 2, v0 := v + p * ahead, a *= 0.8
    nx := list[1][2], land := list[1][1] - now, m := half - Min(0.075, half * 0.45)
    lo := Max(half, nx - m), hi := Min(1 - half, nx + m)
    if (lo > hi)
        lo := hi := Clamp(nx, half, 1 - half)
    ; Fisch haengt fest: Note fangen und dabei schon zur naechsten hin
    if (noteRes)
        return Clamp(list.Length() > 1 ? list[2][2] : c, lo, hi) * tw
    ; Note fangen, so nah wie moeglich am Fisch
    goal := Clamp(f, lo, hi)
    if (list.Length() > 1) {
        ; liegt die uebernaechste weit weg, in dieser Note schon ein Stueck dorthin
        q := Clamp(goal, list[2][2] - m, list[2][2] + m), z := list[2][1] - list[1][1]
        need := Abs(q - goal) - 0.175 * a * z * z
        if (need > 0)
            goal := Clamp(goal + (q > goal ? need : -need), lo, hi)
    }
    out := Abs(goal - f) - half * 0.9
    if (out <= 0)
        return (land < 1.3 ? goal : f) * tw
    near := Clamp(f + (goal > f ? 1 : -1) * half * 0.7, half, 1 - half)
    if (!noteHold || Abs(noteHold - nx) > 0.04) {
        ; reicht der Fortschritt? In einer laufenden Serie darf er tiefer fallen.
        z := Max(0, land) + 1.4 * Sqrt(out / a)
        if (noteProg >= 0 && noteProg - noteLoss * z < (noteRow ? 0.06 : 0.15))
            return near * tw
        if (land > (NoteTime(goal - c0, v0, a) + ahead) * 1.2 + 0.15)
            return near * tw
        noteHold := nx
    }
    return goal * tw
}

; Schnitte quer durch die Leiste verlaengern den Balken fuer einzelne Bilder.
; Dann gilt die Kante, die sich weniger bewegt hat, und die uebliche Breite.
CastSteady(ByRef bL, ByRef bR) {
    global castWide, castL, castR, style
    w := bR - bL
    castWide.Push(w)
    while (castWide.Length() > 9)
        castWide.RemoveAt(1)
    if (castWide.Length() >= 5) {
        m := MedianOf(castWide)
        if (style = "loeffel")
            m := Min(castWide*)     ; die Schrift daneben macht ihn nur breiter
        if (Abs(w - m) > m * 0.1) {
            if (Abs(bL - castL) <= Abs(bR - castR))
                bR := bL + m
            else
                bL := bR - m
        }
    }
    castL := bL, castR := bR
}

; Halibut Harpoon: Rahmen gold, Leiste dunkelblau, Balken lila, Strich fast schwarz.
; In der Mitte laeuft eine helle Welle, darum nur Zeilen darueber und darunter.
ReadHalibut(bits, stride, x1, tw, ByRef fish, ByRef bL, ByRef bR) {
    global calW, calH, relY, stripMid, stripH
    bottom := 0.88251 * calH - 15.39, height := 0.01548 * calW - 0.76
    rows := []
    for i, part in [0.8, 0.7, 0.3, 0.2] {
        y := Round(bottom - height * part) - relY + stripMid
        if (y >= 0 && y < stripH)
            rows.Push(bits + (y * stride + x1) * 4)
    }
    if (rows.Length() < 4)
        return false
    st := Max(1, Round(tw / 400)), n := tw // st, blue := 0
    gap := Max(4, Round(n * 0.03)), wide := Max(4, Round(n * 0.02))
    b0 := -1, bLast := -1, best := 0, from := 0, to := 0
    d0 := -1, hits := 0, bestHits := 0, f := -1
    Loop, % n + 2
    {
        i := A_Index - 1, bar := 0, dark := 0
        if (i <= n) {
            for r, p in rows {
                c := NumGet(p + i * st * 4, "UInt")
                cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
                if (Abs(cr - 83) <= 14 && Abs(cg - 72) <= 14 && Abs(cb - 160) <= 16)
                    bar++
                else if (Abs(cr - 42) <= 13 && Abs(cg - 38) <= 13 && Abs(cb - 117) <= 15)
                    blue++
                else if (Max(cr, cg, cb) < 60 && Max(cr, cg, cb) - Min(cr, cg, cb) <= 12)
                    dark++
            }
            ; hier kann es keine Harpunen-Leiste sein
            if (i = 60 && !blue && b0 < 0)
                return false
        }
        if (bar >= 2) {
            if (b0 < 0)
                b0 := i
            bLast := i
        } else if (b0 >= 0 && (i - bLast > gap || i > n)) {
            if (bLast - b0 > best)
                best := bLast - b0, from := b0, to := bLast
            b0 := -1
        }
        if (dark >= 2) {
            if (d0 < 0)
                d0 := i, hits := 0
            hits += dark
        } else if (d0 >= 0) {
            if (i - d0 <= wide && hits > bestHits)
                bestHits := hits, f := (d0 + i - 1) / 2
            d0 := -1
        }
    }
    if (blue < n * 0.5 || best < n * 0.08 || best > n * 0.88 || f < 0)
        return false
    fish := f * st, bL := from * st, bR := to * st
    return true
}

; Blauer Kreis mit Ausrufezeichen ueber der Harpunen-Leiste. Gibt seine Mitte zurueck.
FindCircle(bits, stride, x1, tw) {
    global calW, calH, relY, stripMid
    d := calH * 0.040, st := 2, found := -1
    top := 0.88251 * calH - 15.39 - 0.01548 * calW - relY + stripMid
    ; drei Hoehen probieren, ein Lauf Blau in Kreisbreite
    for i, up in [0.75, 1.0, 1.25, 0.55] {
        y := Round(top - d * up)
        if (y < 0)
            continue
        row := bits + (y * stride + x1) * 4, x := 0, a := -1, b := -1
        while (x <= tw + d) {
            is := false
            if (x <= tw) {
                c := NumGet(row + x * 4, "UInt")
                is := IsCircleBlue(c)
            }
            if (is) {
                if (a < 0)
                    a := x
                b := x
            } else if (a >= 0 && x - b > d * 0.3) {
                if (b - a > d * 0.35 && b - a < d * 1.5) {
                    found := CheckCircle(bits, stride, x1, tw, a, b, Round(top), d)
                    if (found >= 0)
                        return found
                }
                a := -1
            }
            x += st
        }
    }
    return -1
}

IsCircleBlue(c) {
    r := (c >> 16) & 255, g := (c >> 8) & 255, b := c & 255
    return b >= 90 && b - r >= 45 && b - g >= 45 && r <= 90 && g <= 90
}

; rund, richtig gross und gut gefuellt? Sonst ist es nur etwas Blaues im Hintergrund
CheckCircle(bits, stride, x1, tw, a, b, top, d) {
    a := Max(0, Round(a - d * 0.35)), b := Min(tw, Round(b + d * 0.35))
    n := 0, l := 99999, r := -1, t := 99999, u := -1
    y := Max(0, Round(top - d * 1.8)), last := top - 2
    while (y <= last) {
        x := a, row := bits + (y * stride + x1) * 4
        while (x <= b) {
            if (IsCircleBlue(NumGet(row + x * 4, "UInt")))
                n++, l := Min(l, x), r := Max(r, x), t := Min(t, y), u := y
            x += 3
        }
        y += 3
    }
    if (n < 8)
        return -1
    w := r - l + 3, h := u - t + 3
    if (w < d * 0.45 || w > d * 1.5 || h < d * 0.45 || h > d * 1.5 || Abs(w - h) > 0.35 * Max(w, h))
        return -1
    if (n * 9 / (0.7854 * w * h) < 0.55)
        return -1
    return (l + r) / 2
}

MedianOf(list) {
    txt := ""
    for i, v in list
        txt .= v . "`n"
    Sort, txt, N
    part := StrSplit(Trim(txt, "`n"), "`n")
    return part[part.Length() // 2 + 1]
}

; Wie viel dunkler ist innen gegenueber aussen? 0 = gar nicht, 1 = maximal
Drop(cIn, cOut) {
    i := Lum(cIn), o := Lum(cOut)
    return (o - i) / (o + 12)
}

; Prueft ein Ende der Leiste: Kante zur Seite und Ecken oben/unten.
; dir = 1: linkes Ende, dir = -1: rechtes Ende
EndQuality(bits, stride, xEnd, y, tw, dir, atLeast) {
    i := Round(tw * 0.0165), t := Round(tw * 0.0235)
    pIn := bits + (y * stride + xEnd + 3 * dir) * 4
    pOut := bits + (y * stride + xEnd - 3 * dir) * 4
    pCor := bits + (y * stride + xEnd + 4 * dir) * 4
    low := 1
    for k, dy in [0, -i, i, -(i // 2), i // 2] {
        q := Drop(NumGet(pIn + dy * stride * 4, "UInt"), NumGet(pOut + dy * stride * 4, "UInt"))
        if (q < low) {
            low := q
            if (low < atLeast)
                return 0
        }
    }
    q := Drop(NumGet(pCor - i * stride * 4, "UInt"), NumGet(pCor - t * stride * 4, "UInt"))
    low := Min(low, q)
    q := Drop(NumGet(pCor + i * stride * 4, "UInt"), NumGet(pCor + t * stride * 4, "UInt"))
    low := Min(low, q)
    return low < atLeast ? 0 : low
}

; Beide Enden zusammen. Steht der Balken an einem Ende, reicht dort eine
; beliebige Kante, wenn das andere Ende eindeutig ist.
PairQuality(bits, stride, m, hw, y) {
    qL := EndQuality(bits, stride, m - hw, y, 2 * hw, 1, 0.12)
    qR := EndQuality(bits, stride, m + hw, y, 2 * hw, -1, 0.12)
    if (qL && qR)
        return 1 + Min(qL, qR)
    if (qL >= 0.2 && AnyEdge(bits, stride, m + hw, y, 2 * hw))
        return qL
    if (qR >= 0.2 && AnyEdge(bits, stride, m - hw, y, 2 * hw))
        return qR
    return 0
}

AnyEdge(bits, stride, x, y, tw) {
    i := Round(tw * 0.0165)
    for k, dy in [0, -i, i, -(i // 2), i // 2] {
        p := bits + ((y + dy) * stride + x) * 4
        if (ColDiff(NumGet(p - 12, "UInt"), NumGet(p + 12, "UInt")) < 12)
            return false
    }
    return true
}

ColDiff(a, b) {
    return Max(Abs((a & 255) - (b & 255)), Abs(((a >> 8) & 255) - ((b >> 8) & 255)), Abs(((a >> 16) & 255) - ((b >> 16) & 255)))
}

; Liest Strich und Balken. Ergebnis in Pixeln ab dem linken Leistenende.
ReadBar(bits, stride, x1, y, tw, last, lastL, known, ByRef fish, ByRef bL, ByRef bR, ByRef sure) {
    static pA := [], pW := [], pB := [], lum := [], edge := []
    st := Max(1, Round(tw / 400)), n := tw // st, k := Max(2, Round(tw * 0.010 / st)), kb := k * st * 4
    base := bits + (y * stride + x1) * 4, line := stride * 4
    f1 := base - Round(tw * 0.0345) * line, f2 := base + Round(tw * 0.0345) * line
    f3 := base - Round(tw * 0.0375) * line, f4 := base + Round(tw * 0.0375) * line
    g1 := base - Round(tw * 0.050) * line, g2 := base + Round(tw * 0.050) * line
    t1 := base - Round(tw * 0.0228) * line, t2 := base - Round(tw * 0.0178) * line
    u1 := base + Round(tw * 0.0228) * line, u2 := base + Round(tw * 0.0178) * line
    v1 := base - Round(tw * 0.0130) * line, v2 := base + Round(tw * 0.0130) * line
    w1 := base - Round(tw * 0.0065) * line, w2 := base + Round(tw * 0.0065) * line
    all := [f1, f2, f3, f4, v1, v2], inner := [v1, v2, w1, w2]
    best := 0.25, bestI := -1, bestCol := false, sA := 0, sW := 0, lo := 255, hi := 0
    pA[0] := 0, pW[0] := 0, pB[0] := 0
    Loop, % n + 1
    {
        i := A_Index - 1, o := i * st * 4
        ; Form: der Balken ist hoeher als die dunkle Leiste
        c := NumGet(t1 + o, "UInt"), a := NumGet(t2 + o, "UInt")
        if (Abs((c & 255) - (a & 255)) < 14 && Abs(((c >> 8) & 255) - ((a >> 8) & 255)) < 14 && Abs(((c >> 16) & 255) - ((a >> 16) & 255)) < 14) {
            c := NumGet(u1 + o, "UInt"), a := NumGet(u2 + o, "UInt")
            if (Abs((c & 255) - (a & 255)) < 14 && Abs(((c >> 8) & 255) - ((a >> 8) & 255)) < 14 && Abs(((c >> 16) & 255) - ((a >> 16) & 255)) < 14)
                sA++
        }
        pA[i + 1] := sA
        ; Weiss und Helligkeit
        c := NumGet(v1 + o, "UInt"), cr := (c >> 16) & 255, cg := (c >> 8) & 255, cb := c & 255
        ; weiss, und auf dem Weg nach Rot (Ruinous Oath)
        if (cr > 222 && (cg > 222 && cb > 222 || cr - cg > 25 && Abs(cg - cb) < 22))
            sW++
        pW[i + 1] := sW
        l := (cr * 3 + cg * 6 + cb) // 10
        lum[i] := l
        if (l < lo)
            lo := l
        if (l > hi)
            hi := l
        ; Kanten: senkrechte Linie, die durch die ganze Leiste geht
        e := 0
        for r, p in inner {
            c := NumGet(p + o - 8, "UInt"), a := NumGet(p + o + 8, "UInt")
            if (Abs((c & 255) - (a & 255)) > 16 || Abs(((c >> 8) & 255) - ((a >> 8) & 255)) > 16 || Abs(((c >> 16) & 255) - ((a >> 16) & 255)) > 16)
                e++
            else if (r = 2 && !e)
                break
        }
        edge[i] := e >= 3 ? 1 : 0
        ; Fisch-Strich: bekannte Farbe oder Kontrast oben und unten
        if (i >= k && i <= n - k) {
            pen := (last < 0) ? 0 : Abs(i * st - last) / tw * 1.4
            val := 0
            isCol := (Abs(cr - 67) < 15 && Abs(cg - 75) < 15 && Abs(cb - 91) < 15)
            if (isCol) {
                hit := 1
                for r, p in [v2, f1, f2] {
                    c := NumGet(p + o, "UInt")
                    if (Abs(((c >> 16) & 255) - 67) < 15 && Abs(((c >> 8) & 255) - 75) < 15 && Abs((c & 255) - 91) < 15)
                        hit++
                }
                if (hit >= 3 && FishContrast([v1, v2], o, kb) > 16)
                    val := 0.7
                else
                    isCol := false
            }
            ; oben, unten und innen einzeln messen: im Dunkeln ist oft nur eins davon sichtbar
            q1 := LineAt(f1 + o, kb), q2 := LineAt(f2 + o, kb)
            if (q1 < 10 && q2 < 10 && !val)
                continue
            q1 := q1 < 10 ? 0 : Min(q1, LineAt(f3 + o, kb), 60), q2 := q2 < 10 ? 0 : Min(q2, LineAt(f4 + o, kb), 60)
            q3 := Min(LineAt(v1 + o, kb), LineAt(v2 + o, kb), 60)
            m := Min(q1, q2) + Max(q1, q2) * 0.5 + q3 * 0.4
            if (m < 6)
                m := 0
            val += m / 60 - pen
            if (val > best) {
                ; ein Pfahl im Hintergrund geht weiter, der Strich hoert auf
                if (!isCol)
                    for r, p in [g1, g2]
                        val -= Min(60, ColDiff(NumGet(p + o, "UInt"), NumGet(p + o - kb, "UInt")), ColDiff(NumGet(p + o, "UInt"), NumGet(p + o + kb, "UInt"))) / 120
                if (val > best)
                    best := val, bestI := i, bestCol := isCol
            }
        }
    }
    if (bestI < 0)
        return false
    ; Mitte des Strichs
    ; nur die Zeilen nehmen, in denen er dort wirklich zu sehen ist
    rows := []
    for r, p in all
        if (LineAt(p + bestI * st * 4, kb) > 12)
            rows.Push(p)
    if (!rows.Length())
        return false
    full := FishContrast(rows, bestI * st * 4, kb), sw2 := 0, cnt := 0
    Loop, % 2 * k + 1
    {
        i := bestI - k + A_Index - 1
        if (i >= k && i <= n - k && FishContrast(rows, i * st * 4, kb) > full * 0.6)
            sw2 += i, cnt++
    }
    fi := cnt ? sw2 / cnt : bestI
    fish := fi * st
    ; Helligkeit: ueber der Mitte zwischen dunkelster und hellster Stelle
    thr := lo + (hi - lo) * 0.5, sB := 0, useB := (hi - lo >= 24)
    Loop, % n + 1
    {
        if (useB && lum[A_Index - 1] > thr)
            sB++
        pB[A_Index] := sB
    }
    top := -9, bi := -1, bw := 0
    if (known) {
        w := Round(known / st)
        Loop, % n - w + 1
        {
            i := A_Index - 1, j := i + w + 1, x := w + 1, z := Max(1, n - w)
            v := (pA[j] - pA[i]) * (1 / x + 1 / z) - pA[n + 1] / z + (pW[j] - pW[i]) * (1 / x + 1 / z) - pW[n + 1] / z + ((pB[j] - pB[i]) * (1 / x + 1 / z) - pB[n + 1] / z) * 0.5
            if (edge[i] || edge[i + 1])
                v += 0.2
            if (edge[i + w] || edge[i + w - 1])
                v += 0.2
            if (lastL >= 0)
                v -= Abs(i * st - lastL) / tw * 0.5
            if (v > top)
                top := v, bi := i
        }
        bw := w
        ; beide Kanten einzeln nachmessen: der Balken kann waehrend des Fangs schrumpfen
        if (bi >= 0) {
            c0 := bi, e0 := bi + w, limit := top + 0.02
            Loop, 9 {
                i := c0 - 5 + A_Index
                if (i < 0)
                    continue
                Loop, 9 {
                    q := e0 - 5 + A_Index, bwN := q - i
                    if (q > n || bwN = w || bwN < n * 0.05)
                        continue
                    j := q + 1, x := bwN + 1, z := Max(1, n - bwN)
                    v := (pA[j] - pA[i]) * (1 / x + 1 / z) - pA[n + 1] / z + (pW[j] - pW[i]) * (1 / x + 1 / z) - pW[n + 1] / z + ((pB[j] - pB[i]) * (1 / x + 1 / z) - pB[n + 1] / z) * 0.5
                    if (edge[i] || edge[i + 1])
                        v += 0.2
                    if (edge[q] || edge[q - 1])
                        v += 0.2
                    if (lastL >= 0)
                        v -= Abs(i * st - lastL) / tw * 0.5
                    if (v > limit)
                        limit := v, top := v, bi := i, bw := bwN
                }
            }
        }
    } else {
        ; Kandidaten: laengster Lauf je Hinweis und alle Kantenpaare
        cand := []
        for r, arr in [pA, pW, pB] {
            sum := 0, from := 0, most := 0, a0 := 0, a1 := 0
            Loop, % n + 1
            {
                if (Abs(A_Index - 1 - fi) <= k + 1)
                    continue        ; hier steht der Strich davor
                sum += (arr[A_Index] - arr[A_Index - 1]) ? 1 : -2
                if (sum <= 0)
                    sum := 0, from := A_Index
                else if (sum > most)
                    most := sum, a0 := from, a1 := A_Index - 1
            }
            if (a1 > a0)
                cand.Push([a0, a1])
        }
        lines := [], lastE := -9
        Loop, % n + 1
        {
            i := A_Index - 1
            if (edge[i]) {
                if (i - lastE > 2 && Abs(i - fi) > k + 1)
                    lines.Push(i)
                lastE := i
            }
        }
        if (lines.Length() <= 16)
            for q1, i in lines
                for q2, j in lines
                    if (j > i)
                        cand.Push([i, j])
        for r, q in cand {
            i := q[1], w := q[2] - i
            if (w < n * 0.08 || w > n * 0.88)
                continue
            j := i + w + 1, x := w + 1, z := Max(1, n - w)
            v := (pA[j] - pA[i]) * (1 / x + 1 / z) - pA[n + 1] / z + (pW[j] - pW[i]) * (1 / x + 1 / z) - pW[n + 1] / z + ((pB[j] - pB[i]) * (1 / x + 1 / z) - pB[n + 1] / z) * 0.5
            if (edge[i] || edge[i + 1] || edge[i - 1] || i < 2)
                v += 0.2
            if (edge[i + w] || edge[i + w - 1] || edge[i + w + 1] || i + w > n - 2)
                v += 0.2
            if (v > top)
                top := v, bi := i, bw := w
        }
    }
    if (bi < 0)
        return false
    sure := top + (bestCol ? 0.3 : 0)
    ; eindeutig: bekannte Strichfarbe, und fast alles Weiss steckt im Balken
    x := pW[bi + bw + 1] - pW[bi]
    if (bestCol && x > bw * 0.75 && pW[n + 1] - x < (n - bw) * 0.05)
        sure += 5
    bL := bi * st, bR := (bi + bw) * st
    return true
}

; Unterschied einer Stelle zu links UND rechts daneben
LineAt(p, kb) {
    c := NumGet(p + 0, "UInt"), a := NumGet(p - kb, "UInt"), b := NumGet(p + kb, "UInt")
    return Min(Max(Abs((c & 255) - (a & 255)), Abs(((c >> 8) & 255) - ((a >> 8) & 255)), Abs(((c >> 16) & 255) - ((a >> 16) & 255))), Max(Abs((c & 255) - (b & 255)), Abs(((c >> 8) & 255) - ((b >> 8) & 255)), Abs(((c >> 16) & 255) - ((b >> 16) & 255))))
}

FishContrast(rows, o, kb) {
    m := 255
    for r, p in rows {
        c := NumGet(p + o, "UInt")
        m := Min(m, ColDiff(c, NumGet(p + o - kb, "UInt")), ColDiff(c, NumGet(p + o + kb, "UInt")))
    }
    return m
}

; Reserve: feste Farben aus dem Handmodus, eine Pixelzeile
AnalyzeHand(ByRef fish, ByRef bL, ByRef bR) {
    global
    local hdc, i, c, r, g, b, fr, fg, fb, ar, ag, ab, er, eg, eb
    local fRun, bRun, maxFish, best, bestD, mid, d
    hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
    DllCall("BitBlt", "Ptr", stripDC, "Int", 0, "Int", 0, "Int", stripW, "Int", 1, "Ptr", hdc, "Int", stripX, "Int", stripY, "UInt", 0x00CC0020)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
    DllCall("GdiFlush")

    fr := (colFish >> 16) & 255, fg := (colFish >> 8) & 255, fb := colFish & 255
    ar := (colBar1 >> 16) & 255, ag := (colBar1 >> 8) & 255, ab := colBar1 & 255
    er := (colBar2 >> 16) & 255, eg := (colBar2 >> 8) & 255, eb := colBar2 & 255
    maxFish := Max(8, stripW * 0.04)
    fRun := 0, bRun := 0, best := -1, bestD := 999999
    bL := -1, bR := -1

    Loop, % stripW + 1
    {
        i := A_Index - 1
        if (i < stripW) {
            c := NumGet(stripBits + 0, i * 4, "UInt")
            r := (c >> 16) & 255, g := (c >> 8) & 255, b := c & 255
        } else {
            r := -999, g := -999, b := -999
        }
        if (Abs(r - fr) <= tolFish && Abs(g - fg) <= tolFish && Abs(b - fb) <= tolFish) {
            fRun++
        } else if (fRun) {
            ; Fischstrich ist schmal, breite Flaechen sind Hintergrund
            if (fRun >= 2 && fRun <= maxFish) {
                mid := i - fRun / 2
                d := (lastFish < 0) ? 0 : Abs(mid - lastFish)
                if (d < bestD)
                    best := mid, bestD := d
            }
            fRun := 0
        }
        if ((Abs(r - ar) <= tolBar && Abs(g - ag) <= tolBar && Abs(b - ab) <= tolBar) || (Abs(r - er) <= tolBar && Abs(g - eg) <= tolBar && Abs(b - eb) <= tolBar)) {
            bRun++
            if (bRun >= 4) {
                if (bL < 0)
                    bL := i - 3
                bR := i
            }
        } else {
            bRun := 0
        }
    }
    if (best < 0 || bL < 0 || bR - bL < stripW * 0.03)
        return false
    fish := best
    lastFish := best
    return true
}

; Im Spiel liegt die Leiste immer an derselben Stelle. Ein Scan verfeinert das nur.
StandardPos(cw, ch) {
    global
    relX1 := Round(cw * 0.3016), relX2 := Round(cw * 0.6985), relY := Round(ch * 0.8555)
    calW := cw, calH := ch
    homeX1 := relX1, homeX2 := relX2, homeY := relY
}

; Sucht die genaue Lage rund um die bekannte Stelle, sobald die Leiste da ist
FineTune() {
    global
    local cx, cy, cw, ch, shot, hw, y, q, best, bw, by, w0, y0, mid
    if (detect != "auto" || style = "halibut" || style = "castbound" || IsTheme(style) || !GetClient(cx, cy, cw, ch))
        return
    shot := {}, TakeShot(shot, cx, cy, cw, ch)
    mid := cw // 2, w0 := (relX2 - relX1) // 2, y0 := relY, best := 0
    hw := w0 - 8
    while (hw <= w0 + 8) {
        y := y0 - Round(ch * 0.034)
        while (y <= y0 + Round(ch * 0.02)) {
            q := PairQuality(shot.bits, cw, mid, hw, y)
            if (q > best)
                best := q, bw := hw, by := y
            y++
        }
        hw += 2
    }
    if (best) {
        ; Mitte aller gleich guten Hoehen
        q := 0, y := 0
        Loop, 15 {
            if (PairQuality(shot.bits, cw, mid, bw, by - 8 + A_Index) >= best * 0.9)
                y += by - 8 + A_Index, q++
        }
        if (q)
            by := Round(y / q)
        relX1 := mid - bw, relX2 := mid + bw, relY := by
        PrepareStrip()
    }
    FreeShot(shot)
}

PrepareStrip() {
    global
    local cx, cy, cw, ch, bi, hdc, bits
    if (!GetClient(cx, cy, cw, ch)) {
        Status("Roblox-Fenster nicht gefunden")
        return false
    }
    if (cw != calW || ch != calH) {
        if (detect = "auto") {
            StandardPos(cw, ch)
        } else {
            Status("Fenstergröße hat sich geändert. Bitte neu scannen")
            return false
        }
    }
    FreeStrip()
    stripW := relX2 - relX1 + 1
    stripX := cx + relX1
    if (detect = "auto") {
        stripUp := Round(ch * 0.075)
        stripMid := Round((stripW - 1) * 0.050) + 2 + stripUp
        stripH := stripMid * 2 + 1 - stripUp + Round(ch * 0.04)
    } else {
        stripMid := 0, stripH := 1
    }
    stripY := cy + relY - stripMid
    VarSetCapacity(bi, 40, 0)
    NumPut(40, bi, 0, "UInt")
    NumPut(stripW + (detect = "auto" ? 40 : 0), bi, 4, "Int")
    NumPut(-stripH, bi, 8, "Int")
    NumPut(1, bi, 12, "UShort")
    NumPut(32, bi, 14, "UShort")
    hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
    stripDC := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr")
    bits := 0
    stripBmp := DllCall("CreateDIBSection", "Ptr", hdc, "Ptr", &bi, "UInt", 0, "Ptr*", bits, "Ptr", 0, "UInt", 0, "Ptr")
    stripBits := bits
    DllCall("SelectObject", "Ptr", stripDC, "Ptr", stripBmp)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
    if (!stripBmp || !stripBits) {
        Status("Bildspeicher konnte nicht angelegt werden")
        return false
    }
    return true
}

FreeStrip() {
    global
    if (stripDC)
        DllCall("DeleteDC", "Ptr", stripDC)
    if (stripBmp)
        DllCall("DeleteObject", "Ptr", stripBmp)
    stripDC := 0, stripBmp := 0, stripBits := 0
    if (noteDC)
        DllCall("DeleteDC", "Ptr", noteDC)
    if (noteBmp)
        DllCall("DeleteObject", "Ptr", noteBmp)
    noteDC := 0, noteBmp := 0, noteBits := 0
}

; ---------------- Hauptfenster ----------------
; Nimmt beim Klicken keinen Fokus weg, Roblox bleibt also vorne.
BuildMain() {
    global
    local x, y, hBox
    OnMessage(0x138, "PaintTint")
    Gui, Main:New, +HwndhMain +AlwaysOnTop +E0x08000000 -MaximizeBox -DPIScale, AngelMakro 1.7
    Gui, Main:Color, 1F2933
    Gui, Main:Font, s10 cB8C4CE, Segoe UI
    Gui, Main:Add, Text, x20 y14 w60 h26 +0x200, Angel:
    Gui, Main:Font, s10 c000000, Segoe UI
    Gui, Main:Add, DropDownList, x80 y14 w190 vMainRod gMainPick
    Gui, Main:Add, Button, x282 y13 w118 h28 gOpenMenu, Bearbeiten
    Gui, Main:Font, s10 cB8C4CE, Segoe UI
    Gui, Main:Add, Text, x20 y48 w380 h20 vMainLure,
    ; grosser Startknopf
    Gui, Main:Font, s20 Bold cFFFFFF, Segoe UI
    Gui, Main:Add, Text, x20 y78 w380 h70 +0x201 vMainGo gMainStart HwndhGo, START
    Tint(hGo, 0x2E9E5B)
    Gui, Main:Font, s10 Norm c000000, Segoe UI
    Gui, Main:Add, Button, x20 y160 w184 h40 gMainScan vMainScanB, Leiste prüfen
    Gui, Main:Add, Button, x216 y160 w184 h40 gMainTest vMainTestB, Nur Balken testen
    ; Wurf: hoechstens eins von beiden, keins = nach Zeit
    Gui, Main:Font, s10 Norm cFFFFFF, Segoe UI
    Gui, Main:Add, Checkbox, x20 y212 w140 h24 vMainTop gMainTop, Wurf ganz oben
    Gui, Main:Add, Checkbox, x176 y212 w140 h24 vMainLow gMainLow, Wurf ganz unten
    Gui, Main:Font, s10 c000000, Segoe UI
    Gui, Main:Add, Edit, x316 y211 w58 h25 Number Limit2 vMainLowPct gMainLowPct HwndhLowPct, %castLow%
    Gui, Main:Add, UpDown, vMainLowUD Range1-50, %castLow%
    Gui, Main:Font, s10 cFFFFFF, Segoe UI
    Gui, Main:Add, Text, x380 y212 w20 h24 +0x200 vMainLowTxt, `%
    OnMessage(0x201, "LowFocus")
    ; Status
    Gui, Main:Font, s13 Bold cFFFFFF, Segoe UI
    Gui, Main:Add, Text, x20 y252 w380 h26 vMainStatus,
    Gui, Main:Font, s10 Norm cFFD166, Segoe UI
    Gui, Main:Add, Text, x20 y280 w380 h38 vMainNext,
    ; Live-Anzeige der Leiste
    Gui, Main:Font, s9 Norm cB8C4CE, Segoe UI
    Gui, Main:Add, Text, x20 y324 w380 h18, Das sieht das Makro (blau = Balken, grün = Fisch, ! = Kreis):
    Gui, Main:Font, s9 Bold cFFFFFF, Segoe UI
    Gui, Main:Add, Text, x20 y336 w12 h14 vLiveCircle HwndhBox +0x4000201 Hidden, !
    Tint(hBox, 0xE08A1E)
    Gui, Main:Font, s9 Norm cB8C4CE, Segoe UI
    Gui, Main:Add, Text, x20 y338 w6 h42 vLiveFish HwndhBox +0x4000000 Hidden
    Tint(hBox, 0x38D67A)
    Gui, Main:Add, Text, x20 y344 w100 h30 vLiveBar HwndhBox +0x4000000 Hidden
    Tint(hBox, 0x4DA3FF)
    Gui, Main:Add, Text, x20 y348 w380 h22 HwndhBox +0x4000000
    Tint(hBox, 0x0B1117)
    Gui, Main:Add, Text, x20 y388 w310 h20 vMainCount,
    Gui, Main:Add, Text, x300 y388 w100 h20 +Right vMainHandT gMainHand cB8C4CE, Von Hand
    FindSpot(x, y)
    RefreshMain()
    Gui, Main:Font, s8 c7B8794, Segoe UI
    Gui, Main:Add, Text, x20 y410 w380 h16, Dank an Yato (DeepFish) für Positionen und Farben im Spiel
    Gui, Main:Font, s10 Bold cFFD166, Segoe UI
    Gui, Main:Add, Text, x20 y430 w380 h20 +Center, Powered by QWert
    Gui, Main:Show, x%x% y%y% w420 h458 NoActivate
}

; Das Fenster nimmt sonst keinen Fokus. Zum Tippen braucht das Feld ihn aber.
LowFocus(wParam, lParam, msg, hwnd) {
    global hLowPct, running
    if (hwnd = hLowPct && !running)
        SetTimer, LowActivate, -30
}

LowActivate() {
    global hMain, hLowPct
    WinSet, ExStyle, -0x08000000, ahk_id %hMain%
    WinActivate, ahk_id %hMain%
    WinWaitActive, ahk_id %hMain%,, 1
    GuiControl, Main:Focus, MainLowPct
    SendMessage, 0xB1, 0, -1,, ahk_id %hLowPct%     ; alles markieren, dann einfach drueberschreiben
    SetTimer, LowDone, 300
}

; Sobald ein anderes Fenster vorne ist, wieder ohne Fokus
LowDone() {
    global hMain, running, castLow
    if (!running && WinActive("ahk_id " . hMain))
        return
    SetTimer, LowDone, Off
    WinSet, ExStyle, +0x08000000, ahk_id %hMain%
    GuiControl, Main:, MainLowPct, %castLow%
}

MainTop() {
    global
    local on
    GuiControlGet, on, Main:, MainTop
    SetAim(on ? "oben" : "zeit")
}

MainLow() {
    global
    local on
    GuiControlGet, on, Main:, MainLow
    SetAim(on ? "unten" : "zeit")
}

SetAim(aim) {
    global
    castAim := aim, castMiss := 0
    IniWrite, %castAim%, %INI%, Allgemein, Wurf
    ShowAim()
}

ShowAim() {
    global
    GuiControl, Main:, MainTop, % castAim = "oben" ? 1 : 0
    GuiControl, Main:, MainLow, % castAim = "unten" ? 1 : 0
    GuiControl, Main:, MainLowPct, %castLow%
    GuiControl, % "Main:Enable" . !running, MainTop
    GuiControl, % "Main:Enable" . !running, MainLow
    GuiControl, % "Main:Enable" . (!running && castAim = "unten" ? 1 : 0), MainLowPct
    GuiControl, % "Main:Enable" . (!running && castAim = "unten" ? 1 : 0), MainLowUD
}

MainLowPct() {
    global
    local val
    GuiControlGet, val, Main:, MainLowPct
    if (LowPct(val) = castLow)
        return
    castLow := LowPct(val)
    IniWrite, %castLow%, %INI%, Allgemein, WurfUntenProzent
}


; Farbflaechen: Windows fragt per Nachricht nach der Hintergrundfarbe
Tint(hwnd, rgb) {
    global tints
    static brushes := {}
    bgr := ((rgb & 255) << 16) | (rgb & 0xFF00) | (rgb >> 16)
    if (!brushes[bgr])
        brushes[bgr] := DllCall("gdi32\CreateSolidBrush", "UInt", bgr, "Ptr")
    tints[hwnd + 0] := {bgr: bgr, brush: brushes[bgr]}
    DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 1)
}

PaintTint(wParam, lParam) {
    global tints
    t := tints[lParam + 0]
    if (!t)
        return
    DllCall("gdi32\SetTextColor", "Ptr", wParam, "UInt", 0xFFFFFF)
    DllCall("gdi32\SetBkColor", "Ptr", wParam, "UInt", t.bgr)
    return t.brush
}

; Am besten auf dem Bildschirm, auf dem Roblox NICHT laeuft
FindSpot(ByRef x, ByRef y) {
    SysGet, n, MonitorCount
    gx := 0, gy := 0, gw := 0, gh := 0
    has := GetClient(gx, gy, gw, gh)
    Loop, %n% {
        SysGet, m, MonitorWorkArea, %A_Index%
        SysGet, p, MonitorPrimary
        inside := has ? (gx + gw // 2 >= mLeft && gx + gw // 2 < mRight && gy + gh // 2 >= mTop && gy + gh // 2 < mBottom) : (A_Index = p)
        if (!inside) {
            x := mLeft + 40, y := mTop + 40
            return
        }
    }
    x := 20, y := 40
}

; Das Fenster darf weder Leiste noch Bildmitte verdecken
MoveMainAway() {
    global hMain
    if (!GetClient(gx, gy, gw, gh))
        return
    WinGetPos, x, y, w, h, ahk_id %hMain%
    if (x + w <= gx || x >= gx + gw || y + h <= gy || y >= gy + gh)
        return
    if (y + h < gy + gh // 2 - 20)
        return
    WinMove, ahk_id %hMain%,, % gx + 10, % gy + 10
}

RefreshCount() {
    global
    GuiControl, Main:, MainCount, % "Runden: " . caught . (hitRate = "" ? "" : "   Im Balken: " . hitRate . " % (" . frameMs . " ms)") . (lullHits ? "   Pendel: " . lullHits : "")
}

RefreshMain() {
    global
    local list, all, name, state, nextText
    if (!hMain)
        return
    IniRead, list, %INI%, Angeln
    if (list = "" || list = "ERROR") {
        IniWrite, |auto, %INI%, Angeln, %rod%
        IniRead, list, %INI%, Angeln
    }
    all := "|"
    Loop, Parse, list, `n, `r
    {
        name := SubStr(A_LoopField, 1, InStr(A_LoopField, "=") - 1)
        if (name != "")
            all .= name . (name = rod ? "||" : "|")
    }
    GuiControl, Main:, MainRod, %all%
    GuiControl, Main:, MainLure, % "Lure: " . (rodLure = "" ? "unbekannt" : rodLure . " %") . "      Shake: " . ShakeText(rodLure, rodShake)
    RefreshCount()
    ShowAim()
    GuiControl, Main:, MainHandT, % detect = "auto" ? "Von Hand" : "Automatik an"
    state := running || busy
    Tint(hGo, state ? 0xD64545 : 0x2E9E5B)
    GuiControl, Main:, MainGo, % running ? "STOPP" : busy ? "ABBRECHEN" : "START"
    GuiControl, % "Main:Enable" . !state, MainScanB
    GuiControl, % "Main:Enable" . !state, MainTestB
    GuiControl, % "Main:Enable" . !state, MainRod
    if (running)
        nextText := "Maus und Tastatur nicht anfassen. Stoppen: Taste Esc oder hier auf STOPP."
    else if (busy)
        nextText := "Im Spiel auswerfen und shaken, bis die Leiste kommt."
    else if (!calibrated)
        nextText := "Nächster Schritt: auf ""Leiste prüfen"" klicken."
    else
        nextText := "Ans Wasser stellen, Angel in die Hand, dann START."
    GuiControl, Main:, MainNext, %nextText%
    if (!running || !playing) {
        GuiControl, Main:Hide, LiveBar
        GuiControl, Main:Hide, LiveFish
        GuiControl, Main:Hide, LiveCircle
    }
}

ShowLive(f, l, r, want) {
    global stripW, circleX
    static shown := false
    k := 380 / stripW
    if (circleX >= 0) {
        GuiControl, Main:Move, LiveCircle, % "x" . Round(14 + circleX * k)
        GuiControl, Main:Show, LiveCircle
        shown := true
    } else if (shown) {
        GuiControl, Main:Hide, LiveCircle
        shown := false
    }
    GuiControl, Main:Move, LiveBar, % "x" . Round(20 + l * k) . " w" . Round((r - l) * k)
    GuiControl, Main:Move, LiveFish, % "x" . Round(17 + f * k)
    GuiControl, Main:Show, LiveBar
    GuiControl, Main:Show, LiveFish
}

; STOPP muss auch gehen, waehrend das Makro selbst die Maustaste haelt
MouseOnStop() {
    global hGo
    WinGetPos, x, y, w, h, ahk_id %hGo%
    MouseGetPos, mx, my
    return mx >= x && mx < x + w && my >= y && my < y + h
}

MainOverGame(gx, gy, gw, gh) {
    global hMain
    WinGetPos, x, y, w, h, ahk_id %hMain%
    return hMain && x < gx + gw && x + w > gx && y < gy + gh && y + h > gy
}

GameReady() {
    global GAME
    if (!WinExist(GAME)) {
        Status("Roblox läuft nicht")
        return false
    }
    WinActivate, %GAME%
    WinWaitActive, %GAME%,, 2
    if (ErrorLevel) {
        Status("Bitte einmal ins Spiel klicken")
        return false
    }
    return true
}

MainStart() {
    global
    if (running) {
        StopMacro("Gestoppt")
        return
    }
    if (busy) {
        scanAbort := true
        askAnswer := "nein"
        return
    }
    if (A_TickCount - stopTick < 800 || !GameReady())
        return
    if (calibrated)
        Toggle("alles")
    else
        ScanAuto()
}

MainTest() {
    global
    if (!running && !busy && GameReady()) {
        if (calibrated)
            Toggle("balken")
        else
            ScanAuto()
    }
}

MainScan() {
    global
    if (!running && !busy && GameReady())
        ScanAuto()
}

MainHand() {
    global
    if (detect != "auto" && !running && !busy) {
        ; wieder zurueck zur Automatik
        detect := "auto", relX1 := 0, relX2 := 0, relY := 0, calW := 0, calH := 0, calibrated := true
        IniWrite, auto, %INI%, Allgemein, Erkennung
        IniDelete, %INI%, Auto
        Status("Automatik ist wieder an")
        RefreshMain()
        return
    }
    if (!running && !busy && GameReady())
        ScanHand()
}

MainPick() {
    global
    local name
    GuiControlGet, name, Main:, MainRod
    if (name != "" && name != rod) {
        PickRod(name)
        Status("Angel: " . rod)
    }
}

MainGuiClose:
ExitApp

; ---------------- Angel-Menü ----------------
OpenMenu() {
    global
    local list, line, part, val, row
    if (running)
        StopMacro("Gestoppt")
    Gui, Rods:New, +AlwaysOnTop, Angeln bearbeiten
    Gui, Rods:Font, s10
    Gui, Rods:Add, Text, w460, Angel anklicken und auf "Benutzen" gehen. Neue Angel: Namen und Lure eintragen, dann "Speichern".
    Gui, Rods:Add, ListView, w460 r8 -Multi AltSubmit gRodClick, Angel|Lure `%|Shake
    IniRead, list, %INI%, Angeln
    if (list = "" || list = "ERROR") {
        IniWrite, |auto, %INI%, Angeln, %rod%
        IniRead, list, %INI%, Angeln
    }
    Loop, Parse, list, `n, `r
    {
        line := InStr(A_LoopField, "=")
        if (!line)
            continue
        val := SubStr(A_LoopField, line + 1)
        part := StrSplit(val, "|")
        row := LV_Add("", SubStr(A_LoopField, 1, line - 1), part[1] = "" ? "?" : part[1], ShakeText(part[1], part[2]))
        if (SubStr(A_LoopField, 1, line - 1) = rod)
            LV_Modify(row, "Select Focus")
    }
    LV_ModifyCol(1, 190), LV_ModifyCol(2, 70), LV_ModifyCol(3, 175)
    Gui, Rods:Add, Text, xm w60 h24 +0x200, Name:
    Gui, Rods:Add, Edit, x+0 w170 vEdRod, %rod%
    Gui, Rods:Add, Text, x+15 w65 h24 +0x200, Lure `%:
    Gui, Rods:Add, Edit, x+0 w60 vEdLure, %rodLure%
    Gui, Rods:Add, Text, xm w60 h24 +0x200, Shake:
    Gui, Rods:Add, DropDownList, x+0 w310 vEdShake AltSubmit, Automatisch nach Lure (empfohlen)||Immer|Nie
    Gui, Rods:Add, Text, xm w460 cGray, Lure = Zahl neben der Stoppuhr bei der Angel, plus Köder und Boni. Leer = Makro merkt es selbst.
    Gui, Rods:Add, Button, xm w145 h32 gRodUse Default, Benutzen
    Gui, Rods:Add, Button, x+12 w145 h32 gRodSave, Speichern
    Gui, Rods:Add, Button, x+12 w145 h32 gRodDelete, Löschen
    ShowRod(rod)
    Gui, Rods:Show
}

ShakeText(lure, mode) {
    if (mode = "nie")
        return "nie"
    if (mode = "immer")
        return "immer"
    if (lure = "")
        return "automatisch"
    return lure + 0 >= 100 ? "AUS" : "AN"
}

ReadRod(name, ByRef lure, ByRef mode) {
    global INI
    IniRead, val, %INI%, Angeln, %name%, |auto
    part := StrSplit(val, "|")
    lure := part[1], mode := part[2] = "" ? "auto" : part[2]
}

ShowRod(name) {
    ReadRod(name, lure, mode)
    GuiControl, Rods:, EdRod, %name%
    GuiControl, Rods:, EdLure, %lure%
    GuiControl, Rods:Choose, EdShake, % mode = "immer" ? 2 : mode = "nie" ? 3 : 1
}

RodClick() {
    global
    local name
    if (A_GuiEvent != "Normal" && A_GuiEvent != "DoubleClick" && A_GuiEvent != "K")
        return
    Gui, Rods:Default
    LV_GetText(name, LV_GetNext())
    if (!LV_GetNext())
        return
    ShowRod(name)
    if (A_GuiEvent = "DoubleClick")
        RodUse()
}

StoreRod() {
    global
    local name, lure
    Gui, Rods:Submit, NoHide
    name := Trim(RegExReplace(EdRod, "[\[\]=;|]", ""))
    lure := Trim(StrReplace(StrReplace(EdLure, "%"), ",", "."))
    if (name = "") {
        MsgBox, 262192, AngelMakro, Bitte einen Namen eintragen.
        return ""
    }
    if (lure != "") {
        if lure is not number
        {
            MsgBox, 262192, AngelMakro, Lure muss eine Zahl sein`, zum Beispiel 85 oder 120.
            return ""
        }
    }
    lure .= "|" . (EdShake = 2 ? "immer" : EdShake = 3 ? "nie" : "auto")
    IniWrite, %lure%, %INI%, Angeln, %name%
    return name
}

RodSave() {
    global
    local name
    name := StoreRod()
    if (name = "")
        return
    PickRod(name)
    OpenMenu()
}

RodUse() {
    global
    local name
    name := StoreRod()
    if (name = "")
        return
    PickRod(name)
    Gui, Rods:Destroy
    WinActivate, %GAME%
    Status("Angel: " . rod)
}

RodDelete() {
    global
    local name
    Gui, Rods:Submit, NoHide
    name := Trim(EdRod)
    if (name = "")
        return
    IniDelete, %INI%, Angeln, %name%
    if (name = rod)
        PickRod("Standard")
    OpenMenu()
}

PickRod(name) {
    global
    IniWrite, %name%, %INI%, Allgemein, Angel
    LoadSettings()
    RefreshMain()
}

RodsGuiClose:
RodsGuiEscape:
    Gui, Rods:Destroy
return

; ---------------- Scannen ----------------
; Macht laufend Screenshots, bis eine Leiste zu sehen ist
ScanAuto() {
    global
    local cx, cy, cw, ch, shot, found, ok
    if (!ScanStart(cx, cy, cw, ch))
        return
    shot := {}, found := {}, ok := false
    KeyWait, Ctrl
    MoveMainAway()
    Loop {
        HidePanel()
        Sleep, 50
        FreeShot(shot)
        TakeShot(shot, cx, cy, cw, ch)
        Status("Suche die Leiste ...")
        if (FindBar(shot, found)) {
            ok := true
            break
        }
        if (scanAbort || GetKeyState("Esc", "P") || A_Index > 200)
            break
        Sleep, 150
    }
    if (ok)
        ok := Confirm(shot, found, cx, cy)
    if (ok) {
        detect := "auto"
        relX1 := found.x1, relX2 := found.x2, relY := found.y, calW := cw, calH := ch
        homeX1 := relX1, homeX2 := relX2, homeY := relY
    }
    ScanEnd(shot, ok, "Leiste gespeichert")
}

ScanHand() {
    global
    local cx, cy, cw, ch, shot, found, ok, name
    if (!ScanStart(cx, cy, cw, ch))
        return
    shot := {}, found := {}
    HidePanel()
    Sleep, 50
    TakeShot(shot, cx, cy, cw, ch)
    ok := ClickPoints(shot, found, cx, cy)
    if (ok) {
        detect := "hand"
        relX1 := found.x1, relX2 := found.x2, relY := found.y, calW := cw, calH := ch
        colFish := found.fish, colBar1 := found.bar1, colBar2 := found.bar2
        InputBox, name, AngelMakro, Name der Angel:,, 300, 140,,,,, %rod%
        if (!ErrorLevel && Trim(name) != "")
            rod := RegExReplace(Trim(name), "[\[\]=;]", "")
    }
    ScanEnd(shot, ok, "Handmodus gespeichert: " . rod)
}

ScanStart(ByRef cx, ByRef cy, ByRef cw, ByRef ch) {
    global
    if (running)
        StopMacro("Gestoppt")
    if (busy) {
        Status("Kurz warten und noch einmal drücken")
        return false
    }
    if (!GetClient(cx, cy, cw, ch))
        return false
    busy := true
    scanAbort := false
    RefreshMain()
    return true
}

ScanEnd(shot, ok, text) {
    global
    FreeShot(shot)
    HidePanel()
    if (ok) {
        SaveRod()
        calibrated := true
        Status(text)
    } else {
        Status("Scan abgebrochen")
    }
    busy := false
    RefreshMain()
    WinActivate, %GAME%
}

TakeShot(shot, cx, cy, w, h) {
    VarSetCapacity(bi, 40, 0)
    NumPut(40, bi, 0, "UInt"), NumPut(w, bi, 4, "Int"), NumPut(-h, bi, 8, "Int")
    NumPut(1, bi, 12, "UShort"), NumPut(32, bi, 14, "UShort")
    hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
    shot.dc := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr")
    bits := 0
    shot.bmp := DllCall("CreateDIBSection", "Ptr", hdc, "Ptr", &bi, "UInt", 0, "Ptr*", bits, "Ptr", 0, "UInt", 0, "Ptr")
    shot.bits := bits, shot.w := w, shot.h := h
    shot.old := DllCall("SelectObject", "Ptr", shot.dc, "Ptr", shot.bmp, "Ptr")
    DllCall("BitBlt", "Ptr", shot.dc, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", hdc, "Int", cx, "Int", cy, "UInt", 0x00CC0020)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
    DllCall("GdiFlush")
}

FreeShot(shot) {
    if (shot.dc) {
        DllCall("SelectObject", "Ptr", shot.dc, "Ptr", shot.old)
        DllCall("DeleteDC", "Ptr", shot.dc)
        DllCall("DeleteObject", "Ptr", shot.bmp)
    }
    shot.dc := 0, shot.bmp := 0
}

; Sucht die dunkle, halb durchsichtige Leiste: genau in der Bildmitte,
; feste Proportionen, innen dunkler als aussen. Farbe des Balkens ist egal.
FindBar(shot, found) {
    global relX1, relX2, relY, stripMid, stripH, calW, calH
    w := shot.w, h := shot.h, bits := shot.bits + 0, mid := w // 2
    if (calW != w || calH != h)
        StandardPos(w, h)
    keepM := stripMid, keepH := stripH
    stripMid := relY, stripH := h
    ok := ReadHalibut(bits, w, relX1, relX2 - relX1, f, b0, b1)
    cast := !ok && (ReadTheme(bits, w, relX1, relX2 - relX1, "", f, b0, b1) != "")
    cast := cast || !ok && ReadCastbound(bits, w, relX1, relX2 - relX1, f, b0, b1) && f >= 0
    stripMid := keepM, stripH := keepH
    if (cast) {
        found.x1 := relX1, found.x2 := relX2, found.y := relY
        found.y0 := relY - Round(w * 0.0113), found.y1 := relY + Round(w * 0.0113)
        found.b0 := relX1 + b0, found.b1 := relX1 + b1, found.f := Round(relX1 + f)
        return true
    }
    if (ok) {
        found.x1 := relX1, found.x2 := relX2, found.y := relY
        found.y0 := Round(0.88251 * h - 15.39 - 0.01548 * w), found.y1 := Round(0.88251 * h - 15.39)
        found.b0 := relX1 + b0, found.b1 := relX1 + b1, found.f := Round(relX1 + f)
        return true
    }
    best := 0, bw := 0, by := 0, bm := 0
    hw := Floor(w * 0.18), hwEnd := Floor(w * 0.45), yEnd := Floor(h * 0.93)
    while (hw < hwEnd) {
        y := Floor(h * 0.55), last := Min(yEnd, h - Floor(hw * 0.11))
        while (y < last) {
            p := bits + (y * w + mid) * 4
            ; schneller Vortest: rechts und links muss eine Kante sein
            c := NumGet(p + (hw - 3) * 4, "UInt"), o := NumGet(p + (hw + 3) * 4, "UInt")
            if (Abs(((o >> 8) & 255) - ((c >> 8) & 255)) > 5) {
                c := NumGet(p - (hw - 3) * 4, "UInt"), o := NumGet(p - (hw + 3) * 4, "UInt")
                if (Abs(((o >> 8) & 255) - ((c >> 8) & 255)) > 5) {
                    q := PairQuality(bits, w, mid, hw, y)
                    if (q > best)
                        best := q, bw := hw, by := y, bm := mid
                }
            }
            y += 3
        }
        hw += 2
    }
    if (!best)
        return false
    ; Feinsuche: Mitte aller gleich guten Lagen
    hw0 := bw, y0 := by, sx := 0, sy := 0, sm := 0, n := 0, limit := best > 1 ? 1 + (best - 1) * 0.85 : best * 0.85
    Loop, 9 {
        hw := hw0 - 5 + A_Index
        Loop, 13 {
            y := y0 - 7 + A_Index
            Loop, 3 {
                m := mid - 2 + A_Index
                if (PairQuality(bits, w, m, hw, y) >= limit)
                    sx += hw, sy += y, sm += m, n++
            }
        }
    }
    if (n)
        bw := Round(sx / n), by := Round(sy / n), bm := Round(sm / n)
    if (!ReadBar(bits, w, bm - bw, by, 2 * bw, -1, -1, 0, f, b0, b1, sure))
        return false
    found.x1 := bm - bw, found.x2 := bm + bw, found.y := by, found.quality := best
    found.y0 := by - Round(bw * 0.056), found.y1 := by + Round(bw * 0.056)
    found.b0 := found.x1 + b0, found.b1 := found.x1 + b1, found.f := Round(found.x1 + f)
    return true
}

Lum(c) {
    return (((c >> 16) & 255) * 30 + ((c >> 8) & 255) * 59 + (c & 255) * 11) // 100
}

; Eingefrorenes Bild anzeigen. mark = gefundene Stellen einrahmen
ShowShot(shot, cx, cy, mark := "") {
    w := shot.w, h := shot.h
    hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
    dcB := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr")
    ; 24 Bit ohne Transparenz, sonst werden die Rahmen durchsichtig
    VarSetCapacity(bi, 40, 0), bitsB := 0
    NumPut(40, bi, 0, "UInt"), NumPut(w, bi, 4, "Int"), NumPut(h, bi, 8, "Int")
    NumPut(1, bi, 12, "UShort"), NumPut(24, bi, 14, "UShort")
    bmpB := DllCall("CreateDIBSection", "Ptr", hdc, "Ptr", &bi, "UInt", 0, "Ptr*", bitsB, "Ptr", 0, "UInt", 0, "Ptr")
    oldB := DllCall("SelectObject", "Ptr", dcB, "Ptr", bmpB, "Ptr")
    DllCall("BitBlt", "Ptr", dcB, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", shot.dc, "Int", 0, "Int", 0, "UInt", 0x00CC0020)
    if (IsObject(mark)) {
        Frame(dcB, mark.x1 - 6, mark.y0 - 34, mark.x2 + 6, mark.y1 + 34, 0x0000FF)
        Frame(dcB, mark.b0, mark.y0 - 6, mark.b1, mark.y1 + 6, 0xFF8000)
        Frame(dcB, mark.f - 11, mark.y0 - 26, mark.f + 11, mark.y1 + 26, 0x00C000)
    }
    DllCall("SelectObject", "Ptr", dcB, "Ptr", oldB)
    DllCall("DeleteDC", "Ptr", dcB)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
    Gui, Cal:New, -Caption +AlwaysOnTop +ToolWindow -DPIScale
    Gui, Cal:Margin, 0, 0
    Gui, Cal:Add, Picture, x0 y0 w%w% h%h%, HBITMAP:%bmpB%
    Gui, Cal:Show, x%cx% y%cy% w%w% h%h%
}

Frame(dc, l, t, r, b, color) {
    FillBox(dc, l, t, r, t + 4, color)
    FillBox(dc, l, b - 4, r, b, color)
    FillBox(dc, l, t, l + 4, b, color)
    FillBox(dc, r - 4, t, r, b, color)
}

FillBox(dc, l, t, r, b, color) {
    VarSetCapacity(rc, 16, 0)
    NumPut(l, rc, 0, "Int"), NumPut(t, rc, 4, "Int"), NumPut(r, rc, 8, "Int"), NumPut(b, rc, 12, "Int")
    hBrush := DllCall("gdi32\CreateSolidBrush", "UInt", color, "Ptr")
    DllCall("user32\FillRect", "Ptr", dc, "Ptr", &rc, "Ptr", hBrush)
    DllCall("gdi32\DeleteObject", "Ptr", hBrush)
}

Confirm(shot, found, cx, cy) {
    global askAnswer
    HidePanel()
    ShowShot(shot, cx, cy, found)
    askAnswer := ""
    Gui, Ask:New, -Caption +AlwaysOnTop +ToolWindow +Border +E0x08000000 -DPIScale +HwndhAsk
    Gui, Ask:Color, FFFFFF
    Gui, Ask:Font, s14 Bold, Segoe UI
    Gui, Ask:Add, Text, x20 y14 w460 Center, Sitzen die Rahmen richtig?
    Gui, Ask:Font, s11 Norm, Segoe UI
    Gui, Ask:Add, Text, x20 y48 w460 Center, Rot = ganze Leiste    Blau = Balken    Grün = Strich
    Gui, Ask:Add, Button, x20 y84 w220 h46 gAskYes HwndhYes, Ja, speichern
    Gui, Ask:Add, Button, x260 y84 w220 h46 gAskNo, Nein
    ax := cx + shot.w // 2 - 250, ay := cy + 40
    Gui, Ask:Show, x%ax% y%ay% w500 h146 NoActivate
    WinSet, Top,, ahk_id %hAsk%
    KeyWait, Ctrl
    KeyWait, Enter
    while (askAnswer = "") {
        if (GetKeyState("Enter", "P"))
            askAnswer := "ja"
        else if (GetKeyState("Esc", "P"))
            askAnswer := "nein"
        Sleep, 15
    }
    Gui, Ask:Destroy
    Gui, Cal:Destroy
    return askAnswer = "ja"
}

AskYes() {
    global askAnswer
    askAnswer := "ja"
}

AskNo() {
    global askAnswer
    askAnswer := "nein"
}

; Reserve fuer Angeln mit eigenen Farben: 5 Stellen anklicken
ClickPoints(shot, found, cx, cy) {
    cw := shot.w, ch := shot.h, dcA := shot.dc
    ShowShot(shot, cx, cy)
    Gui, Mag:New, +OwnerCal -Caption +AlwaysOnTop +ToolWindow +Border -DPIScale +HwndmagHwnd
    Gui, Mag:Show, x%cx% y%cy% w180 h180 NoActivate
    steps := ["1/5  Ganz LINKES Ende der ganzen Leiste anklicken"
        , "2/5  Ganz RECHTES Ende der ganzen Leiste anklicken"
        , "3/5  Genau auf den schmalen FISCH-STRICH klicken (Lupe benutzen)"
        , "4/5  In die LINKE Hälfte des beweglichen Balkens klicken"
        , "5/5  In die RECHTE Hälfte des beweglichen Balkens klicken"]
    px := [], py := [], ok := true
    KeyWait, Ctrl
    KeyWait, LButton
    for i, name in steps {
        Panel(name . "`n(Esc = abbrechen)", cx + cw // 2 - 230, cy + 60)
        Loop {
            if (GetKeyState("Esc", "P")) {
                ok := false
                break
            }
            MouseGetPos, mx, my
            gx := mx + 30, gy := my - 210
            if (gy < cy)
                gy := my + 30
            if (gx + 185 > cx + cw)
                gx := mx - 215
            WinMove, ahk_id %magHwnd%,, %gx%, %gy%
            magDC := DllCall("GetDC", "Ptr", magHwnd, "Ptr")
            DllCall("StretchBlt", "Ptr", magDC, "Int", 0, "Int", 0, "Int", 180, "Int", 180, "Ptr", dcA, "Int", mx - cx - 7, "Int", my - cy - 7, "Int", 15, "Int", 15, "UInt", 0x00CC0020)
            DllCall("PatBlt", "Ptr", magDC, "Int", 84, "Int", 84, "Int", 12, "Int", 1, "UInt", 0x00550009)
            DllCall("PatBlt", "Ptr", magDC, "Int", 84, "Int", 95, "Int", 12, "Int", 1, "UInt", 0x00550009)
            DllCall("PatBlt", "Ptr", magDC, "Int", 84, "Int", 84, "Int", 1, "Int", 12, "UInt", 0x00550009)
            DllCall("PatBlt", "Ptr", magDC, "Int", 95, "Int", 84, "Int", 1, "Int", 12, "UInt", 0x00550009)
            DllCall("ReleaseDC", "Ptr", magHwnd, "Ptr", magDC)
            if (GetKeyState("LButton", "P")) {
                px[i] := mx - cx, py[i] := my - cy
                KeyWait, LButton
                break
            }
            Sleep, 15
        }
        if (!ok)
            break
    }
    HidePanel()
    Gui, Mag:Destroy
    Gui, Cal:Destroy
    if (ok && px[2] - px[1] < 50) {
        ok := false
        MsgBox, 262192, AngelMakro, Linkes und rechtes Ende passen nicht. Bitte noch einmal versuchen.
    }
    if (ok) {
        ; alle Farben in der Hoehe des Fisch-Klicks lesen
        found.x1 := px[1], found.x2 := px[2], found.y := py[3]
        found.fish := ReadPixel(dcA, px[3], py[3])
        found.bar1 := ReadPixel(dcA, px[4], py[3])
        found.bar2 := ReadPixel(dcA, px[5], py[3])
    }
    return ok
}

ReadPixel(dc, x, y) {
    c := DllCall("gdi32\GetPixel", "Ptr", dc, "Int", x, "Int", y, "UInt")
    return ((c & 255) << 16) | (c & 0xFF00) | ((c >> 16) & 255)
}

; ---------------- Einstellungen ----------------
LoadSettings() {
    global
    IniRead, rod, %INI%, Allgemein, Angel, Standard
    IniRead, navKey, %INI%, Allgemein, NavTaste, #
    IniRead, castMs, %INI%, Allgemein, WurfMs, 1000
    IniRead, shakeTimeout, %INI%, Allgemein, ShakeMaxMs, 30000
    IniRead, afterCatch, %INI%, Allgemein, PauseNachFangMs, 2500
    IniRead, react, %INI%, Allgemein, ReaktionMs, 80
    IniRead, tolFish, %INI%, Allgemein, ToleranzFisch, 12
    IniRead, tolBar, %INI%, Allgemein, ToleranzBalken, 25
    IniRead, castAim, %INI%, Allgemein, Wurf, zeit
    if (castAim != "oben" && castAim != "unten")
        castAim := "zeit"
    IniRead, castLow, %INI%, Allgemein, WurfUntenProzent, 5
    castLow := LowPct(castLow)
    IniRead, castLag, %INI%, Allgemein, WurfVorhaltMs, 35
    if castLag is not number
        castLag := 35
    if (!FileExist(INI)) {
        IniWrite, %rod%, %INI%, Allgemein, Angel
        IniWrite, %navKey%, %INI%, Allgemein, NavTaste
        IniWrite, %castMs%, %INI%, Allgemein, WurfMs
        IniWrite, %shakeTimeout%, %INI%, Allgemein, ShakeMaxMs
        IniWrite, %afterCatch%, %INI%, Allgemein, PauseNachFangMs
        IniWrite, %react%, %INI%, Allgemein, ReaktionMs
        IniWrite, %tolFish%, %INI%, Allgemein, ToleranzFisch
        IniWrite, %tolBar%, %INI%, Allgemein, ToleranzBalken
    }
    ReadRod(rod, rodLure, rodShake)
    ; neue Version: einmal alles auf Automatik und Grundstellung
    IniRead, detect, %INI%, Allgemein, Stand, 0
    if (detect < 1.5) {
        IniWrite, 1.5, %INI%, Allgemein, Stand
        IniWrite, auto, %INI%, Allgemein, Erkennung
        IniDelete, %INI%, Auto
    }
    IniRead, detect, %INI%, Allgemein, Erkennung, auto
    if (detect = "auto") {
        IniRead, relX1, %INI%, Auto, X1, 0
        IniRead, relX2, %INI%, Auto, X2, 0
        IniRead, relY, %INI%, Auto, Y, 0
        IniRead, calW, %INI%, Auto, Breite, 0
        IniRead, calH, %INI%, Auto, Hoehe, 0
        homeX1 := relX1, homeX2 := relX2, homeY := relY
        calibrated := true
        return
    }
    IniRead, relX1, %INI%, Angel_%rod%, X1, 0
    IniRead, relX2, %INI%, Angel_%rod%, X2, 0
    IniRead, relY, %INI%, Angel_%rod%, Y, 0
    IniRead, calW, %INI%, Angel_%rod%, Breite, 0
    IniRead, calH, %INI%, Angel_%rod%, Hoehe, 0
    IniRead, colFish, %INI%, Angel_%rod%, Fisch, 0
    IniRead, colBar1, %INI%, Angel_%rod%, Balken1, 0
    IniRead, colBar2, %INI%, Angel_%rod%, Balken2, 0
    calibrated := (relX2 > relX1)
}

SaveRod() {
    global
    IniWrite, %detect%, %INI%, Allgemein, Erkennung
    if (detect = "auto") {
        IniWrite, %relX1%, %INI%, Auto, X1
        IniWrite, %relX2%, %INI%, Auto, X2
        IniWrite, %relY%, %INI%, Auto, Y
        IniWrite, %calW%, %INI%, Auto, Breite
        IniWrite, %calH%, %INI%, Auto, Hoehe
        return
    }
    IniWrite, %rod%, %INI%, Allgemein, Angel
    IniWrite, %relX1%, %INI%, Angel_%rod%, X1
    IniWrite, %relX2%, %INI%, Angel_%rod%, X2
    IniWrite, %relY%, %INI%, Angel_%rod%, Y
    IniWrite, %calW%, %INI%, Angel_%rod%, Breite
    IniWrite, %calH%, %INI%, Angel_%rod%, Hoehe
    IniWrite, %colFish%, %INI%, Angel_%rod%, Fisch
    IniWrite, %colBar1%, %INI%, Angel_%rod%, Balken1
    IniWrite, %colBar2%, %INI%, Angel_%rod%, Balken2
}

; ---------------- Helfer ----------------
SendNav() {
    global navKey
    SendEvent, {%navKey%}
}

HoldMouse(down) {
    global mouseHeld
    static sent := 0
    if (down) {
        ; zur Sicherheit nachdruecken, falls das Spiel den Druck verloren hat
        if (!mouseHeld || !GetKeyState("LButton") || A_TickCount - sent > 400) {
            Click, Down
            sent := A_TickCount
        }
        mouseHeld := true
    } else if (mouseHeld) {
        Click, Up
        mouseHeld := false
    }
}

StillOk() {
    global
    if (!running)
        return false
    if (!WinActive(GAME)) {
        ; Klick auf das eigene Fenster ist kein Verlassen des Spiels
        if (WinActive("ahk_id " . hMain) || WinActive("ahk_id " . hInfo)) {
            WinActivate, %GAME%
            return true
        }
        StopMacro("Gestoppt: Roblox war nicht im Vordergrund")
        return false
    }
    return true
}

WaitMs(ms) {
    t := A_TickCount
    while (A_TickCount - t < ms) {
        if (!StillOk())
            return false
        Sleep, 15
    }
    return true
}

StopMacro(text) {
    global running, stopTick
    running := false
    navOn := false
    stopTick := A_TickCount
    HoldMouse(false)
    Status(text)
    RefreshMain()
}

GetClient(ByRef x, ByRef y, ByRef w, ByRef h) {
    global GAME
    hwnd := WinExist(GAME)
    if (!hwnd)
        return false
    VarSetCapacity(rc, 16, 0)
    VarSetCapacity(pt, 8, 0)
    DllCall("GetClientRect", "Ptr", hwnd, "Ptr", &rc)
    DllCall("ClientToScreen", "Ptr", hwnd, "Ptr", &pt)
    x := NumGet(pt, 0, "Int"), y := NumGet(pt, 4, "Int")
    w := NumGet(rc, 8, "Int"), h := NumGet(rc, 12, "Int")
    return (w > 0 && h > 0)
}

Status(text) {
    global hMain
    if (hMain)
        GuiControl, Main:, MainStatus, %text%
    if (GetClient(x, y, w, h) && !MainOverGame(x, y, w, h))
        Panel("AngelMakro: " . text, x + 10, y + h // 3)
    else if (!hMain)
        Panel("AngelMakro: " . text, 10, 200)
    else
        HidePanel()
}

; Eigene Anzeige statt ToolTip: laesst Klicks durch und nimmt keinen Fokus weg
Panel(text, x, y) {
    global hInfo, InfoText
    if (!hInfo) {
        Gui, Info:New, +HwndhInfo -Caption +AlwaysOnTop +ToolWindow +Border +E0x08000020 -DPIScale
        Gui, Info:Color, FFFFFF
        Gui, Info:Font, s10, Segoe UI
        Gui, Info:Margin, 6, 4
        Gui, Info:Add, Text, x6 y4 w600 h20 vInfoText,
        WinSet, Transparent, 235, ahk_id %hInfo%
    }
    lines := 0, longest := 0
    Loop, Parse, text, `n
    {
        lines++
        longest := Max(longest, StrLen(A_LoopField))
    }
    w := longest * 8 + 14, h := lines * 19 + 8
    GuiControl, Info:, InfoText, %text%
    GuiControl, Info:Move, InfoText, % "w" . (w - 10) . " h" . (h - 6)
    Gui, Info:Show, x%x% y%y% w%w% h%h% NoActivate
    WinSet, Top,, ahk_id %hInfo%
}

HidePanel() {
    global hInfo
    if (!hInfo)
        return
    Gui, Info:Hide
}

Cleanup() {
    HoldMouse(false)
    FreeStrip()
    LullFree()
    MeterFree()
    DllCall("winmm\timeEndPeriod", "UInt", 1)
}
