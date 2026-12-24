local ADDON = ...
local Core = ezCore

--[[
    Lastmessung – Prüfschritt „/ez debug pruefe last“ (Befund des Nutzers vom 16.12.2026, wörtlich „mein spiel hat alle
    2s einen mikroruckler“). Kein Takt der ezCollection läuft ab Werk mit 2 s; der 2-s-Schub der Regeneration (Mana,
    Energie, Leben außerhalb des Kampfes) weckt aber Zuhörer, deren teure Arbeit hinter Core.Throttle, Core.Ticker,
    Core.Try und ns.Try in C_Timer läuft – das sah der Mitschnitt (/ez debug) nicht. Diese Messung schneidet
    Last.SECONDS (20 s) lang jedes Bild mit und meldet danach über out (Core.Debug.AddCheck) die Ruckler mit ihrer
    Zuschreibung. Entwicklerwerkzeug: nur mit dem Entwicklerschalter, Ausgabe nur deutsch (Leitlinie 7, Ausnahme für
    Diagnose), liest nur, darf im Kampf laufen. Gesperrte Werte (Leben, Kraft, Zahlen des Profilers) werden nie
    verglichen oder gerechnet, der Bericht sagt „gesperrt“ (Leitlinie 6).

    Je Bild (OnUpdate eines eigenen Rahmens ohne Eltern, nur im Messfenster): Bilddauer (debugprofilestop zwischen zwei
    Bildern), Speicher (collectgarbage("count")). Ein Ruckler ist ein Bild über Last.Threshold(Mitte) =
    max(Last.FACTOR × Mitte, Mitte + Last.MARGIN) – Mitte = gleitender Median der letzten Last.WINDOW Bilder, gesucht
    erst ab Last.WARMUP Bildern. Je Ruckler (höchstens Last.MAX_SPIKES): Zeitpunkt, Dauer, Mitte, ob der Speicher fiel
    (Müllsammeln), die Ereignisse der eigenen Einheit in den Last.BEFORE (0,6 s) davor (Last.UNIT_EVENTS, eigener
    Rahmen über RegisterUnitEvent; Last.REGEN zählt als Regenerationsschub), die teuersten Rückrufe der ezCollection
    seit dem vorigen Bild und – sofern Blizzards Addon-Profiler da und an ist (C_AddOnProfiler.IsEnabled; Doku
    Blizzard_APIDocumentationGenerated/AddOnProfilerDocumentation.lua und AddOnProfilerConstantsDocumentation.lua,
    Build 1.60.1.71427) – Zeit des Spiels, aller Addons und der ezCollection im Bild des Rucklers (Kennzahl LastTime;
    von zwei Proben, im Bild des Rucklers und im nächsten, die mit der längeren Zeit des Spiels) und die drei
    teuersten Addons (GetTopKAddOnsForMetric; nur Name und Zahl zur Laufzeit, fremde Addons werden nicht gelesen,
    Leitlinie 10).

    Zuschreibung: Während der Messung hängt ein Fühler unter dem Schlüssel "last" an Core.SetProbe (Core.lua) – je
    Zuhörer, Nachricht, Core.Try, ns.Try, Rückruf von Core.Throttle und Takt von Core.Ticker Art, Name (bei Throttle
    und Ticker die Herkunft beim Anlegen), Besitzer und Laufzeit. Je Rückruf Zahl, Summe, Spitze. Ohne Messung hängt
    kein Fühler: ezCore vergleicht dann nur einmal je Aufruf mit nil.

    Kosten: keine Tabelle je Bild – Bilddauern im festen Ring (Fenster des Medians, sortiert mitgeführt), Verteilung in
    ganzen Millisekunden (Last.HIST_MAX Fächer), Ereignisse im Ring (Last.EVENT_RING), Rückrufe des laufenden Bilds im
    Ring (Last.FRAME_CALLS); Tabellen entstehen nur je neuem Rückruf und je Ruckler. Die Messung gehört zu ezCore, also
    zählt Blizzards Profiler ihre Arbeit zur ezCollection: Der Bericht sagt es und nennt die gemessenen eigenen Kosten
    („Messung selbst“: der OnUpdate samt Abfragen beim Profiler, eine Uhr mehr je Bild; je Ruckler die des Bilds, aus
    dem die geltende Probe stammt). Nicht darin: der Fühler je Rückruf und die Uhr, die ezCore dafür liest.

    Bericht zum Kopieren: Das Ende der Messung kommt ohne Klick (C_Timer) und darf im Kampf liegen. Darum öffnet es das
    Textfenster nie im Kampf (dann nach dem Kampf, Core.AfterCombat; nur, wenn bis dahin keine neue Messung läuft), nie
    über einem anderen offenen Textfenster der ezCollection (dann nur ein Hinweis im Bericht der Spielprüfung; einen offenen Bericht der
    Lastmessung ersetzt es) und immer ohne Tastaturfokus (Core.TextDialog noFocus) – die Tasten bleiben beim Spiel.
    Auf Befehl zeigt der Prüfschritt „lastbericht“ den
    Bericht der letzten Messung sofort, mit Fokus, wie jeder andere Aufruf von Core.TextDialog.

      Last.Start(out, sekunden) → true | false, "running"   startet; der Bericht folgt nach Ablauf über out
      Last.Running() → läuft?      Last.Finish(marke) → true | false   beendet und berichtet (sonst nach Ablauf von selbst)
      Last.Result() → Ergebnis der letzten Messung { seconds, frames, median, max, spikes = { { t, ms, median, drop,
          events, regen, ez, calls, app, all, ezc, top, self } }, more, gaps, gapMedian, regenSpikes, gcSpikes,
          dropFrames, calls, ezTotal, selfTotal, selfMax, profiler, addons, recent, start, finish, probeAuto,
          probeRecord, debug, developer, lines }
      Last.Threshold(mitte) → Bilddauer in ms, ab der ein Bild ein Ruckler ist
      Last.Report(ergebnis, out, dialog) → Zeilen   Bericht über out, die Zeilen gemerkt (ergebnis.lines), dazu
          als Text zum Kopieren: dialog = false ohne, true sofort (Last.ShowText(true)), sonst wie nach einer Messung
          (Last.ShowText(false)); Last.ReportLines(ergebnis, out) nur die Zeilen
      Last.ShowText(asked, out) → "shown" | "combat" | "busy" | "none" | "nodialog"   Bericht der letzten Messung im
          Textfenster; asked = true auf Befehl, sonst mit den Sperren oben (out nennt den Grund)
]]

local Last = {}
Core.Last = Last

Last.SECONDS = 20
Last.WINDOW = 31          -- Bilder im gleitenden Median
Last.WARMUP = 15          -- erst ab so vielen Bildern Ruckler suchen
Last.FACTOR = 1.6         -- Ruckler: über 1,6 × Mitte …
Last.MARGIN = 8           -- … und über Mitte + 8 ms
Last.BEFORE = 0.6         -- Sekunden vor dem Ruckler, deren Ereignisse zählen
Last.MAX_SPIKES = 60
Last.SHOW_SPIKES = 8
Last.TOP_CALLS = 5
Last.TOP_FRAME = 3        -- teuerste Rückrufe je Ruckler
Last.TOP_ADDONS = 3
Last.FRAME_CALLS = 256    -- Rückrufe je Bild, die einzeln gemerkt werden (die übrigen nur in der Summe)
Last.EVENT_RING = 256
Last.HIST_MAX = 250       -- Verteilung der Bilddauer in ganzen ms, längere im letzten Fach
Last.REGEN_TICK = 2       -- Takt der Regeneration (s) für das Urteil über den Abstand
Last.REGEN_TOLERANCE = 0.3
Last.UNIT_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_MAXPOWER",
    "UNIT_AURA" }
Last.REGEN = { UNIT_POWER_UPDATE = true, UNIT_POWER_FREQUENT = true, UNIT_HEALTH = true }
Last.KIND_TEXT = { event = "Ereignis", message = "Nachricht", try = "Try", throttle = "Throttle", ticker = "Ticker" }

local Num, Peek, Call, IsSecret = Core.Num, Core.Peek, Core.Call, Core.IsSecret
local current, result, frame
local token = 0

function Last.Threshold(median)
    median = Num(median) or 0
    return math.max(Last.FACTOR * median, median + Last.MARGIN)
end

function Last.Running() return current ~= nil end
function Last.Result() return result end

local function Ms(value) return Core.Decimal(value, 1) .. " ms" end
local function Sec(value) return Core.Seconds(value, 1) end

local function MakeClock()
    local clock = rawget(_G, "debugprofilestop")
    if type(clock) == "function" then return clock end
    return function() return (Num(GetTime and GetTime()) or 0) * 1000 end
end

local function Memory()
    local gc = rawget(_G, "collectgarbage")
    if type(gc) ~= "function" then return nil end
    local ok, kb = pcall(gc, "count")
    return ok and Num(kb) or nil
end

---------------------------------------------------------------------------
-- Blizzards Addon-Profiler (C_AddOnProfiler, Enum.AddOnProfilerMetric)
---------------------------------------------------------------------------

-- → "on", Profiler, Kennzahlen | "off" | "missing" | "noenum"
local function Profiler()
    local P = rawget(_G, "C_AddOnProfiler")
    if type(P) ~= "table" then return "missing" end
    local M = Peek(rawget(_G, "Enum"), "AddOnProfilerMetric")
    if type(M) ~= "table" or not Num(Peek(M, "LastTime")) then return "noenum" end
    local on = Call(P.IsEnabled)
    if IsSecret(on) or on ~= true then return "off" end
    return "on", P, M
end

local PROFILER_TEXT = {
    on = "an",
    off = "aus – Blizzard misst die Addons gerade nicht; der Bericht nennt keine Addon-Zahlen",
    missing = "fehlt in diesem Client – der Bericht nennt keine Addon-Zahlen",
    noenum = "ohne Kennzahlen (Enum.AddOnProfilerMetric fehlt) – der Bericht nennt keine Addon-Zahlen",
}

-- teuerste Addons für eine Kennzahl → { { name, ms } … } (Name „gesperrt“, Zahl nil bei gesperrten Werten)
local function TopAddOns(P, metric, k)
    local list = {}
    local top = Call(P.GetTopKAddOnsForMetric, metric, k)
    if IsSecret(top) or type(top) ~= "table" then return list end
    for i = 1, k do
        local entry = Peek(top, i)
        if entry == nil then break end
        local name = Peek(entry, "addOnName")
        if IsSecret(name) then name = "gesperrt" elseif type(name) ~= "string" then name = "?" end
        list[#list + 1] = { name = name, ms = Num(Peek(entry, "metricValue")) }
    end
    return list
end

-- Zeit der ezCollection (ezCore und alle angemeldeten Module) für eine Kennzahl; nil, wenn keine Zahl lesbar war
local function OwnTime(P, metric, names)
    local sum, any = 0, false
    for i = 1, #names do
        local value = Num(Call(P.GetAddOnMetric, names[i], metric))
        if value then sum, any = sum + value, true end
    end
    return any and sum or nil
end

local function OwnAddOns()
    local names, seen = { ADDON }, { [ADDON] = true }
    for _, name in ipairs(Core.moduleOrder or {}) do
        if type(name) == "string" and not seen[name] then seen[name] = true names[#names + 1] = name end
    end
    return names
end

---------------------------------------------------------------------------
-- Leben und Kraft (gesperrt: nie verglichen)
---------------------------------------------------------------------------

local function UnitNumbers(value, maximum)
    if IsSecret(value) or IsSecret(maximum) then return nil, nil, true end
    return Num(value), Num(maximum), false
end

local function PowerState()
    local state = {}
    local health, healthMax, healthLocked = UnitNumbers(Call(rawget(_G, "UnitHealth"), "player"),
        Call(rawget(_G, "UnitHealthMax"), "player"))
    state.health, state.healthMax, state.healthLocked = health, healthMax, healthLocked
    local powerType, powerToken = Call(rawget(_G, "UnitPowerType"), "player")
    if IsSecret(powerToken) or type(powerToken) ~= "string" then powerToken = nil end
    local power, powerMax, powerLocked = UnitNumbers(Call(rawget(_G, "UnitPower"), "player"),
        Call(rawget(_G, "UnitPowerMax"), "player"))
    state.powerToken, state.power, state.powerMax, state.powerLocked = powerToken, power, powerMax, powerLocked
    state.powerType = Num(powerType)
    state.healthFull = health ~= nil and healthMax ~= nil and healthMax > 0 and health >= healthMax
    -- Wut und Runenmacht ruhen bei 0, alles andere bei voll
    local rests = powerToken == "RAGE" or powerToken == "RUNIC_POWER"
    if power ~= nil and powerMax ~= nil then
        state.powerSteady = rests and power <= 0 or (not rests and power >= powerMax)
    end
    state.steady = state.healthFull and (state.powerSteady == true or (powerMax ~= nil and powerMax <= 0))
    return state
end

local function PowerName(state)
    local powerToken = state.powerToken
    local text = powerToken and rawget(_G, powerToken)
    if not IsSecret(text) and type(text) == "string" and text ~= "" then return text end
    return powerToken or "Kraft"
end

local function StateText(state)
    local parts = {}
    if state.healthLocked then parts[#parts + 1] = "Leben gesperrt"
    elseif state.health and state.healthMax then
        parts[#parts + 1] = state.healthFull and "Leben voll"
            or ("Leben %d / %d"):format(state.health, state.healthMax)
    else parts[#parts + 1] = "Leben unbekannt" end
    if state.powerLocked then parts[#parts + 1] = PowerName(state) .. " gesperrt"
    elseif state.power and state.powerMax then
        if state.powerMax <= 0 then
            parts[#parts + 1] = "keine Kraftleiste"
        else
            local full = state.power >= state.powerMax
            parts[#parts + 1] = full and (PowerName(state) .. " voll")
                or ("%s %d / %d"):format(PowerName(state), state.power, state.powerMax)
        end
    else parts[#parts + 1] = PowerName(state) .. " unbekannt" end
    return table.concat(parts, ", ")
end

local STEADY_HINT = "Leben und Kraft sind voll bzw. ruhen – dann kommt kein Regenerationsschub; zum Vergleich vorher etwas "
    .. "Leben und Mana bzw. Energie verlieren"

---------------------------------------------------------------------------
-- Messung
---------------------------------------------------------------------------

-- gleitender Median: Ring win (Einfügefolge) und dieselben Werte sortiert in sorted
local function WindowMedian(m)
    local n, s = m.winN, m.sorted
    if n == 0 then return 0 end
    if n % 2 == 1 then return s[(n + 1) / 2] end
    return (s[n / 2] + s[n / 2 + 1]) / 2
end

local function WindowAdd(m, dt)
    local s, n = m.sorted, m.winN
    if n == Last.WINDOW then
        local old = m.win[m.winPos]
        local i = 1
        while i < n and s[i] ~= old do i = i + 1 end
        for j = i, n - 1 do s[j] = s[j + 1] end
        s[n] = nil
        n = n - 1
    end
    local i = n
    while i >= 1 and s[i] > dt do
        s[i + 1] = s[i]
        i = i - 1
    end
    s[i + 1] = dt
    m.winN = n + 1
    m.win[m.winPos] = dt
    m.winPos = m.winPos % Last.WINDOW + 1
end

local function HistMedian(m)
    local half, seen = m.frames / 2, 0
    for ms = 0, Last.HIST_MAX do
        seen = seen + m.hist[ms]
        if seen >= half and seen > 0 then return ms + 0.5 end
    end
    return 0
end

-- Ereignisse der eigenen Einheit von from bis to (ms) → Liste { { name, n } … } meiste zuerst, Regenerationsschub?
local function EventsBetween(m, from, to)
    local counts, regen = {}, false
    local total = math.min(m.evCount, Last.EVENT_RING)
    for back = 0, total - 1 do
        local slot = (m.evCount - 1 - back) % Last.EVENT_RING + 1
        local t = m.evT[slot]
        if t < from then break end
        if t <= to then
            local name = m.evName[slot]
            counts[name] = (counts[name] or 0) + 1
            if Last.REGEN[name] then regen = true end
        end
    end
    local list = {}
    for name, n in pairs(counts) do list[#list + 1] = { name = name, n = n } end
    table.sort(list, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.name < b.name
    end)
    return list, regen
end

-- teuerste Rückrufe seit dem vorigen Bild → { { rec, ms, n, inner } … }
local function FrameCalls(m)
    local byRec, list = {}, {}
    for i = 1, math.min(m.frameCalls, Last.FRAME_CALLS) do
        local rec = m.callRec[i]
        local entry = byRec[rec]
        if not entry then
            entry = { rec = rec, ms = 0, n = 0, inner = false }
            byRec[rec] = entry
            list[#list + 1] = entry
        end
        entry.ms, entry.n = entry.ms + m.callMs[i], entry.n + 1
        if m.callInner[i] then entry.inner = true end
    end
    table.sort(list, function(a, b) return a.ms > b.ms end)
    for i = #list, Last.TOP_FRAME + 1, -1 do list[i] = nil end
    return list
end

-- Blizzards Zahlen gelten je Bild des Clients (Kennzahl LastTime: das zuletzt beendete Bild). Ob die Arbeit eines
-- Rucklers dort im eben beendeten oder im laufenden Bild zählt, hängt davon ab, ob sie vor oder nach diesem OnUpdate
-- lief. Darum zwei Proben – im Bild des Rucklers und im nächsten –, es gilt die mit der längeren Zeit des Spiels.
local function ProfileSample(m)
    local P, metric = m.P, m.M.LastTime
    return { app = Num(Call(P.GetApplicationMetric, metric)), all = Num(Call(P.GetOverallMetric, metric)),
        ezc = OwnTime(P, metric, m.own), top = TopAddOns(P, metric, Last.TOP_ADDONS) }
end

local function Spike(m, now, dt, median, drop)
    if #m.spikes >= Last.MAX_SPIKES then
        m.more = m.more + 1
        return
    end
    local events, regen = EventsBetween(m, now - dt - Last.BEFORE * 1000, now)
    local spike = { t = (now - m.startT) / 1000, ms = dt, median = median, drop = drop, events = events, regen = regen,
        ez = m.frameOuter, calls = FrameCalls(m), moreCalls = math.max(0, m.frameCalls - Last.FRAME_CALLS) }
    if m.profiler == "on" then
        -- eigene Kosten im Bild, das die erste Probe liest: der OnUpdate davor (die zweite: dieser, siehe OnUpdate)
        spike.firstSelf = m.lastSelf
        spike.first = ProfileSample(m)
        m.pending = spike
    end
    m.spikes[#m.spikes + 1] = spike
end

-- zweite Probe des Profilers im Bild nach dem Ruckler (oder beim Ende der Messung ohne sie)
local function ResolvePending(m, second)
    local spike = m.pending
    if not spike then return end
    m.pending = nil
    local first = spike.first
    spike.first = nil
    local sample, own = first, spike.firstSelf
    -- m.lastSelf ist hier noch der OnUpdate, in dem der Ruckler gefunden wurde – das Bild, das die zweite Probe liest
    if second and (second.app or -1) > (first.app or -1) then sample, own = second, m.lastSelf end
    spike.firstSelf = nil
    spike.self = own
    spike.app, spike.all, spike.ezc, spike.top = sample.app, sample.all, sample.ezc, sample.top
    for _, addon in ipairs(sample.top) do
        local total = m.addons[addon.name]
        if not total then
            total = { name = addon.name, ms = nil, n = 0 }   -- ms bleibt nil, solange jede Zahl gesperrt war
            m.addons[addon.name] = total
        end
        total.n = total.n + 1
        if addon.ms then total.ms = (total.ms or 0) + addon.ms end
    end
end

local function OnUpdate()
    local m = current
    if not m then return end
    local now = m.clock()
    if m.pending then ResolvePending(m, ProfileSample(m)) end
    local mem = Memory()
    if m.prevT then
        local dt = now - m.prevT
        m.frames = m.frames + 1
        local bucket = math.floor(dt)
        if bucket < 0 then bucket = 0 elseif bucket > Last.HIST_MAX then bucket = Last.HIST_MAX end
        m.hist[bucket] = m.hist[bucket] + 1
        if dt > m.max then m.max = dt end
        local drop = nil
        if mem and m.prevMem and mem < m.prevMem then
            drop = m.prevMem - mem
            m.dropFrames = m.dropFrames + 1
        end
        if m.winN >= Last.WARMUP then
            local median = WindowMedian(m)
            if dt > Last.Threshold(median) then Spike(m, now, dt, median, drop) end
        end
        WindowAdd(m, dt)
    end
    m.ezTotal = m.ezTotal + m.frameOuter
    m.prevT, m.prevMem = now, mem
    m.frameCalls, m.frameOuter = 0, 0
    -- Kosten dieses OnUpdate samt Abfragen beim Profiler: Blizzards Profiler zählt sie zur ezCollection
    local spent = m.clock() - now
    if spent < 0 then spent = 0 end
    m.selfTotal = m.selfTotal + spent
    if spent > m.selfMax then m.selfMax = spent end
    m.lastSelf = spent
end

-- Fühler (Core.SetProbe, Schlüssel "last"): je gemessenem Aufruf
local function OnProbe(kind, name, owner, ms, inner)
    local m = current
    if not m or kind == "fire" or type(ms) ~= "number" then return end
    if name == nil then name = "?" end
    if owner == nil then owner = "?" end
    local byKind = m.stats[kind]
    if not byKind then
        byKind = {}
        m.stats[kind] = byKind
    end
    local byOwner = byKind[owner]
    if not byOwner then
        byOwner = {}
        byKind[owner] = byOwner
    end
    local rec = byOwner[name]
    if not rec then
        rec = { kind = kind, name = tostring(name), owner = tostring(owner), n = 0, ms = 0, max = 0, inner = 0 }
        byOwner[name] = rec
    end
    rec.n, rec.ms = rec.n + 1, rec.ms + ms
    if ms > rec.max then rec.max = ms end
    if inner then rec.inner = rec.inner + 1 else m.frameOuter = m.frameOuter + ms end
    local i = m.frameCalls + 1
    m.frameCalls = i
    if i <= Last.FRAME_CALLS then
        m.callRec[i], m.callMs[i], m.callInner[i] = rec, ms, inner == true
    end
end

local function OnEvent(_, event)
    local m = current
    if not m then return end
    local i = m.evCount % Last.EVENT_RING + 1
    m.evT[i], m.evName[i] = m.clock(), event
    m.evCount = m.evCount + 1
end

local function Frame()
    if not frame and CreateFrame then
        frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", OnEvent)
    end
    return frame
end

local function Listen(on)
    local f = Frame()
    if not f then return end
    for _, event in ipairs(Last.UNIT_EVENTS) do
        if on then
            if type(f.RegisterUnitEvent) ~= "function" or not pcall(f.RegisterUnitEvent, f, event, "player") then
                pcall(f.RegisterEvent, f, event)
            end
        else
            pcall(f.UnregisterEvent, f, event)
        end
    end
    f:SetScript("OnUpdate", on and OnUpdate or nil)
end

function Last.Start(out, seconds)
    if type(out) ~= "function" then out = function() end end
    seconds = Num(seconds) or Last.SECONDS
    if seconds <= 0 then seconds = Last.SECONDS end
    if current then
        out("Messung", ("läuft schon – der Bericht folgt nach %s"):format(Sec(math.max(0,
            current.seconds - (current.clock() - current.startT) / 1000))))
        return false, "running"
    end
    token = token + 1
    local clock = MakeClock()
    local m = {
        out = out, token = token, seconds = seconds, clock = clock, startT = clock(),
        frames = 0, max = 0, hist = {}, win = {}, sorted = {}, winN = 0, winPos = 1, dropFrames = 0,
        spikes = {}, more = 0, stats = {}, addons = {}, ezTotal = 0, frameOuter = 0, frameCalls = 0,
        selfTotal = 0, selfMax = 0, lastSelf = 0,
        callRec = {}, callMs = {}, callInner = {}, evT = {}, evName = {}, evCount = 0, own = OwnAddOns(),
    }
    for ms = 0, Last.HIST_MAX do m.hist[ms] = 0 end
    m.profiler, m.P, m.M = Profiler()
    m.start = PowerState()
    current = m
    Core.SetProbe(OnProbe, "last")
    Listen(true)
    out("Messung", ("%s – stillstehen, nichts anklicken; der Bericht folgt hier"):format(Sec(seconds)))
    out("Leben und Kraft", StateText(m.start))
    if m.start.steady then out("Hinweis", STEADY_HINT) end
    out("Blizzards Addon-Profiler", PROFILER_TEXT[m.profiler])
    local mine = token
    C_Timer.After(seconds + 0.05, function() Core.Try(ADDON, "Lastmessung", Last.Finish, mine) end)
    return true
end

---------------------------------------------------------------------------
-- Bericht
---------------------------------------------------------------------------

local function Median(list)
    local n = #list
    if n == 0 then return nil end
    if n % 2 == 1 then return list[(n + 1) / 2] end
    return (list[n / 2] + list[n / 2 + 1]) / 2
end

local function CallText(rec, ms, extra)
    return ("%s %s (%s) %s%s"):format(Last.KIND_TEXT[rec.kind] or rec.kind, rec.name, rec.owner, Ms(ms), extra or "")
end

-- Addons mit Zahl; mehr als limit (Standard Last.TOP_ADDONS): die übrigen als „+N weitere“
local function AddOnList(list, limit)
    local parts = {}
    local shown = math.min(#list, limit or Last.TOP_ADDONS)
    for i = 1, shown do
        local addon = list[i]
        parts[#parts + 1] = ("%s %s"):format(addon.name, addon.ms and Ms(addon.ms) or "gesperrt")
    end
    if #list > shown then parts[#parts + 1] = ("+%d weitere"):format(#list - shown) end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

local function Build(m)
    local r = { seconds = (m.clock() - m.startT) / 1000, frames = m.frames, max = m.max, spikes = m.spikes,
        more = m.more, dropFrames = m.dropFrames, ezTotal = m.ezTotal, profiler = m.profiler, start = m.start,
        finish = PowerState(), regenSpikes = 0, gcSpikes = 0, selfTotal = m.selfTotal, selfMax = m.selfMax }
    r.median = m.frames > 0 and HistMedian(m) or 0
    local gaps = {}
    for i, spike in ipairs(m.spikes) do
        if i > 1 then
            spike.gap = spike.t - m.spikes[i - 1].t
            gaps[#gaps + 1] = spike.gap
        end
        if spike.regen then r.regenSpikes = r.regenSpikes + 1 end
        if spike.drop then r.gcSpikes = r.gcSpikes + 1 end
    end
    table.sort(gaps)
    r.gaps, r.gapMedian = gaps, Median(gaps)
    local calls = {}
    for _, byOwner in pairs(m.stats) do
        for _, byName in pairs(byOwner) do
            for _, rec in pairs(byName) do calls[#calls + 1] = rec end
        end
    end
    table.sort(calls, function(a, b)
        if a.ms ~= b.ms then return a.ms > b.ms end
        if a.n ~= b.n then return a.n > b.n end
        return a.name < b.name
    end)
    r.calls = calls
    local addons = {}
    for _, total in pairs(m.addons) do addons[#addons + 1] = total end
    table.sort(addons, function(a, b)
        local x, y = a.ms or -1, b.ms or -1
        if x ~= y then return x > y end
        return a.name < b.name
    end)
    r.addons = addons
    if m.profiler == "on" then
        local metric = m.M.RecentAverageTime
        if Num(metric) then
            r.recent = { app = Num(Call(m.P.GetApplicationMetric, metric)), all = Num(Call(m.P.GetOverallMetric, metric)),
                ezc = OwnTime(m.P, metric, m.own), top = TopAddOns(m.P, metric, Last.TOP_ADDONS) }
        end
    end
    local Probe = Core.Probe
    local auto = Probe and Probe.Auto and Call(Probe.Auto.Enabled)
    local record = Probe and Probe.Record and Call(Probe.Record.Running)
    r.probeAuto, r.probeRecord = auto == true, record == true
    local Debug = Core.Debug
    r.debug = Debug and Call(Debug.Running) == true or false
    r.developer = Debug and Call(Debug.Developer) == true or false
    return r
end

local function ReportSpike(out, i, spike, profiler)
    local since = spike.gap and (", %s nach dem vorigen"):format(Sec(spike.gap)) or ""
    out(("Ruckler %d"):format(i), ("bei %s%s: %s statt %s"):format(Sec(spike.t), since, Ms(spike.ms), Ms(spike.median)))
    if profiler == "on" then
        out("  Addons (Profiler)", ("Spiel %s, alle Addons %s, davon ezCollection %s%s; teuerste: %s"):format(
            spike.app and Ms(spike.app) or "gesperrt", spike.all and Ms(spike.all) or "gesperrt",
            spike.ezc and Ms(spike.ezc) or "gesperrt",
            spike.self and (" (darin die Messung selbst etwa %s)"):format(Ms(spike.self)) or "",
            AddOnList(spike.top or {}) or "keine"))
    end
    local calls = {}
    for _, entry in ipairs(spike.calls) do
        calls[#calls + 1] = CallText(entry.rec, entry.ms, (entry.n > 1 and (" ×" .. entry.n) or "")
            .. (entry.inner and " (verschachtelt)" or ""))
    end
    out("  ezCollection (Messfühler)", ("%s seit dem vorigen Bild%s"):format(Ms(spike.ez),
        #calls > 0 and ("; teuerste: " .. table.concat(calls, "; ")) or " – kein Rückruf gemessen"))
    out("  Speicher", spike.drop and ("fiel um %s KB (Müllsammeln)"):format(Core.Decimal(spike.drop, 0)) or "fiel nicht")
    local events = {}
    for _, event in ipairs(spike.events) do events[#events + 1] = ("%s ×%d"):format(event.name, event.n) end
    out(("  Ereignisse davor (%s)"):format(Sec(Last.BEFORE)), #events > 0 and table.concat(events, ", ") or "keine")
end

local AFTER_COMBAT_KEY = "ezCore.Last.Bericht"
local ASK_TEXT = "/ez debug pruefe lastbericht"

-- Ist ein anderes Textfenster der ezCollection offen (Core.TextDialog: eines für alle)? Ein offener Bericht der
-- Lastmessung oder ein Bericht der Diagnose (report) zählt nicht: nur lesen, ihn zu ersetzen nimmt niemandem etwas.
local function OtherTextOpen()
    if type(Core.TextDialogCurrent) == "function" then
        local opts = Core.TextDialogCurrent()
        return opts ~= nil and not (type(opts) == "table" and (opts.ezLast or opts.report))
    end
    local f = type(Core.TextDialogFrame) == "function" and Core.TextDialogFrame() or nil
    if type(f) ~= "table" or type(f.IsShown) ~= "function" then return false end
    local ok, shown = pcall(f.IsShown, f)
    return ok and Core.Bool(shown, false)
end

-- Text von r im Fenster „Lastmessung“; asked = auf Befehl (sofort, mit Fokus), sonst mit den Sperren (Kopf der Datei)
local function OpenText(r, asked, out)
    if type(Core.TextDialog) ~= "function" then return "nodialog" end
    if not asked then
        if Core.InCombat() then
            -- nach dem Kampf, sofern bis dahin keine neue Messung lief oder läuft (sie bringt ihren eigenen Bericht)
            local latest = result
            Core.AfterCombat(function()
                if result == latest and not current then OpenText(r, false, out) end
            end, AFTER_COMBAT_KEY, ADDON)
            out("Bericht zum Kopieren", ("nach dem Kampf im Fenster „Lastmessung“, sofort mit %s"):format(ASK_TEXT))
            return "combat"
        end
        if OtherTextOpen() then
            out("Bericht zum Kopieren", ("ein anderes Textfenster ist offen und bleibt – den Bericht zeigt %s")
                :format(ASK_TEXT))
            return "busy"
        end
    end
    Core.CancelAfterCombat(AFTER_COMBAT_KEY)
    Core.Call(Core.TextDialog, { title = "Lastmessung", text = table.concat(r.lines or {}, "\n"), readOnly = true,
        select = true, maxLetters = 0, owner = ADDON, noFocus = not asked, ezLast = true,
        hint = asked and "Bericht der Lastmessung – mit Strg+C kopieren oder als Bildschirmfoto schicken"
            or "Bericht der Lastmessung – „Alles markieren“, dann Strg+C, oder als Bildschirmfoto schicken" })
    return "shown"
end

function Last.ShowText(asked, out)
    if type(out) ~= "function" then out = function() end end
    if type(result) ~= "table" or type(result.lines) ~= "table" then
        out("Lastmessung", "noch keine – erst /ez debug pruefe last")
        return "none"
    end
    return OpenText(result, asked == true, out)
end

-- Bericht über out, die Zeilen gemerkt (r.lines), dazu als Text zum Kopieren (siehe Kopf)
function Last.Report(r, out, dialog)
    if type(out) ~= "function" then out = function() end end
    local lines, chat = {}, out
    out = function(label, value)
        lines[#lines + 1] = ("%s: %s"):format(tostring(label), tostring(value))
        return chat(label, value)
    end
    Last.ReportLines(r, out)
    r.lines = lines
    if dialog ~= false then OpenText(r, dialog == true, chat) end
    return lines
end

function Last.ReportLines(r, out)
    local n = #r.spikes
    local fps = r.median > 0 and Core.Decimal(1000 / r.median, 0) or "?"
    out("Messung beendet", ("%d Bilder in %s, Mitte etwa %s (%s Bilder je Sekunde), längstes %s"):format(r.frames,
        Sec(r.seconds), Ms(r.median), fps, Ms(r.max)))
    local rule = ("Bild über %s × Mitte und über Mitte + %s"):format(Core.Decimal(Last.FACTOR, 1), Ms(Last.MARGIN))
    out("Ruckler", n == 0 and ("keine (%s)"):format(rule) or ("%d (%s)"):format(n + r.more, rule))
    for i = 1, math.min(n, Last.SHOW_SPIKES) do ReportSpike(out, i, r.spikes[i], r.profiler) end
    if n + r.more > Last.SHOW_SPIKES then out("weitere Ruckler", n + r.more - Last.SHOW_SPIKES) end
    if r.gapMedian then
        local fits = math.abs(r.gapMedian - Last.REGEN_TICK) <= Last.REGEN_TOLERANCE
        out("Abstand der Ruckler", ("kleinster %s, Mitte %s, größter %s – %s"):format(Sec(r.gaps[1]), Sec(r.gapMedian),
            Sec(r.gaps[#r.gaps]), fits and ("passt zum Takt der Regeneration (%s)"):format(Sec(Last.REGEN_TICK))
            or "kein Takt der Regeneration"))
    end
    if n > 0 then
        out("Mit Regenerationsschub", ("%d von %d Rucklern hatten in den %s davor ein Ereignis zu Leben oder Kraft "
            .. "(UNIT_POWER_UPDATE, UNIT_POWER_FREQUENT, UNIT_HEALTH)"):format(r.regenSpikes, n, Sec(Last.BEFORE)))
        out("Müllsammeln", ("in %d von %d Rucklern fiel der Speicher (sonst in %s der Bilder)"):format(r.gcSpikes, n,
            Core.Percent(r.frames > 0 and (r.dropFrames - r.gcSpikes) * 100 / math.max(1, r.frames - n) or 0, 0)))
    end
    out("ezCollection gesamt (Messfühler)", ("%s in %s, im Schnitt %s je Bild"):format(Ms(r.ezTotal), Sec(r.seconds),
        Ms(r.frames > 0 and r.ezTotal / r.frames or 0)))
    local selfTotal = Num(r.selfTotal) or 0
    out("Messung selbst", ("%s in %s, im Schnitt %s je Bild, Spitze %s (ihr OnUpdate samt Abfragen beim Profiler; "
        .. "ohne den Fühler je Rückruf)"):format(Ms(selfTotal), Sec(r.seconds),
        Ms(r.frames > 0 and selfTotal / r.frames or 0), Ms(Num(r.selfMax) or 0)))
    out("Teuerste Rückrufe", #r.calls == 0 and "keiner gemessen" or ("%d verschiedene, die teuersten:"):format(#r.calls))
    for i = 1, math.min(#r.calls, Last.TOP_CALLS) do
        local rec = r.calls[i]
        out(("  %d"):format(i), ("%s %s (%s): %d×, zusammen %s, Spitze %s%s"):format(Last.KIND_TEXT[rec.kind] or rec.kind,
            rec.name, rec.owner, rec.n, Ms(rec.ms), Ms(rec.max), rec.inner > 0 and ", verschachtelt" or ""))
    end
    if r.profiler == "on" then
        out("Teuerste Addons in den Rucklern", AddOnList(r.addons) or (n == 0 and "keine Ruckler" or "keine Zahlen"))
        local recent = r.recent
        if recent then
            out("Schnitt der letzten 60 Bilder (Profiler)", ("Spiel %s, alle Addons %s, davon ezCollection %s; teuerste: %s")
                :format(recent.app and Ms(recent.app) or "gesperrt", recent.all and Ms(recent.all) or "gesperrt",
                recent.ezc and Ms(recent.ezc) or "gesperrt", AddOnList(recent.top) or "keine"))
        end
        out("Hinweis zum Profiler", "die Zeit der ezCollection laut Profiler enthält die Messung selbst (sie gehört zu "
            .. "ezCore) – ihren gemessenen Teil nennen „Messung selbst“ und je Ruckler „darin die Messung selbst“")
    end
    out("Blizzards Addon-Profiler", PROFILER_TEXT[r.profiler])
    out("Leben und Kraft zu Beginn", StateText(r.start))
    out("Leben und Kraft am Ende", StateText(r.finish))
    if r.start.steady then out("Hinweis", STEADY_HINT) end
    out("Daten-Probe", ("Automatik %s, Mitschnitt der Probe %s"):format(r.probeAuto and "an" or "aus",
        r.probeRecord and "läuft" or "aus"))
    out("Mitschnitt /ez debug", r.debug and "läuft" or "aus")
    out("Entwicklerschalter", r.developer and "an" or "aus")
    out("Weiter", r.start.steady and "Leben oder Mana bzw. Energie verlieren und noch einmal messen – zum Vergleich"
        or "noch einmal mit voller Leiste messen (stillstehen, bis Leben und Kraft voll sind) – verschwinden die "
        .. "Ruckler dann, liegt es am Regenerationsschub")
end

function Last.Finish(mark)
    local m = current
    if not m or (mark ~= nil and m.token ~= mark) then return false end
    current = nil
    Core.SetProbe(nil, "last")
    Listen(false)
    ResolvePending(m, nil)
    result = Build(m)
    Last.Report(result, m.out)       -- ohne Klick: Textfenster nur mit den Sperren (Kopf der Datei)
    return true
end

---------------------------------------------------------------------------
-- Prüfschritt
---------------------------------------------------------------------------

local Debug = Core.Debug
if Debug and Debug.AddCheck then
    Debug.AddCheck("last", {
        owner = ADDON, combat = true,
        title = ("Ruckler messen: %s lang Bilddauer, Speicher, Addon-Profiler und die teuersten Rückrufe der "
            .. "ezCollection"):format(Core.Seconds(Last.SECONDS)),
        run = function(out) Last.Start(out) end,
    })
    Debug.AddCheck("lastbericht", {
        owner = ADDON, combat = true,
        title = "Bericht der letzten Lastmessung im Fenster „Lastmessung“ zum Kopieren",
        run = function(out)
            local how = Last.ShowText(true, out)
            if how == "shown" then
                out("Bericht zum Kopieren", ("im Fenster „Lastmessung“ (letzte Messung: %s, %d Ruckler)"):format(
                    Sec(result.seconds), #result.spikes + result.more))
            elseif how == "nodialog" then
                out("Bericht zum Kopieren", "kein Textfenster in diesem Client")
            end
        end,
    })
end
