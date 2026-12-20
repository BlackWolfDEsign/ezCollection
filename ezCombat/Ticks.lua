local _, ns = ...
local L = ns.L

-- Kraftleiste des Spielerfensters (Blizzards Manaleiste, die auch Energie zeigt):
--   • Energie-Tick (Schurke, Druide in Katzengestalt): Energie kommt alle 2 s in einem Schub. Ein Funke wandert
--     über die Leiste und erreicht das Ende, wenn der nächste Schub kommt – wichtig zum Energie-Sparen.
--   • 5-Sekunden-Regel (Mana): Nach dem Ausgeben von Mana ruht die Regeneration 5 s. Der Funke wandert in
--     diesen 5 s einmal langsam über die Leiste; danach zeigt er die 2-s-Ticks der Mana-Regeneration.
-- Den Takt liest ezCombat aus den Kraftänderungen selbst. Regeneriert der Client fließend statt in Schüben,
-- erkennt ezCombat keinen Tick und zeigt nichts: Energie zählt nur Anstiege ab MIN_ENERGY_TICK, Mana nur Anstiege im
-- Takt (Ticks.ManaRise – etwa TICK oder ein Vielfaches nach dem letzten Anstieg bzw. Tick; nach fließender
-- Regeneration erst zwei Abstände im Takt in Folge; seit der Prüfung aller Module vom 05.12.2026, P3-ezCombat-11: bis
-- dahin war jeder Mana-Anstieg ein Tick, bei fließender Regeneration klebte der Funke dann zuckend am Anfang der Leiste).
-- Den Takt von 2 s (TICK) und die Schwelle MIN_ENERGY_TICK nennt keine Client-Tabelle (GlobalStrings nennen nur Raten,
-- GetPowerRegenForPowerType eine Rate je Sekunde): Sie stammen aus dem klassischen Spiel und werden nach dem Spieltest
-- von Hand angepasst, nicht zur Laufzeit gelernt. Gemessen wird mit der Spielprüfung „/ez debug pruefe krafttakt“
-- (Ticks.CheckTakt: schneidet die Anstiege 12 s lang mit und nennt Abstände, Mengen und das Urteil).
-- Gesperrte Kraft (UnitPower, UnitPowerMax oder UnitPowerType geheim): Der Takt lässt sich dann nicht lesen – der
-- Funke ruht, ns.NoteSecret("power"), und /ezk status sowie die Tooltips der beiden Schalter sagen es (Vollprüfung
-- W-03: sichtbarer Hinweis statt stiller Lücke). Forever sperrt Mana, Wut und Energie der eigenen Einheit im Kampf
-- (Daten-Probe 15.11.2026); außerhalb des Kampfes war Mana offen (Daten-Probe 23.11.2026, Station R; Energie dort
-- zeigt die Spielprüfung). Der Funke läuft also nur außerhalb des Kampfes.
local Ticks = {}
ns.Ticks = Ticks

local TICK = 2.0
local FIVE_SECONDS = 5.0
local MIN_ENERGY_TICK = 9       -- ab hier ist ein Anstieg ein Schub (20, mit Adrenalinrausch 40)
local TICK_TOLERANCE = 0.25     -- so weit darf ein Mana-Anstieg neben dem Takt liegen (Ereignis-Verzug)
local MAX_BEATS = 5             -- höchstens so viele Takte zwischen zwei Anstiegen (5-Sekunden-Regel, volle Leiste)
local OFF_BEAT_LIMIT = 3        -- so viele Anstiege neben dem Takt in Folge: fließend – kein Tick mehr
local CONFIRM_GAPS = 2          -- so viele Abstände im Takt in Folge braucht ein neuer Takt (nach „fließend“, verschoben)
local SPARK_ATLAS = { "ui-castingbar-pip" }
local SPARK_FILE = "Interface\\CastingBar\\UI-CastingBar-Spark"

local holder, spark
local state = {}
local previewUntil = 0

local function PowerTypes()
    local types = Enum and Enum.PowerType or {}
    return types.Mana or 0, types.Energy or 3
end

local function PowerBar()
    local bar = ezCore.Call(rawget(_G, "PlayerFrame_GetManaBar"))
    if type(bar) == "table" then return bar end
    return rawget(_G, "PlayerFrameManaBar")
end

-- Funke auf Blizzards Leiste: eigener Rahmen als Kind der Leiste, außerhalb des Kampfs angelegt.
local function Holder()
    if holder then return holder end
    if ns.InCombat() then return nil end
    local bar = PowerBar()
    if not bar then return nil end
    holder = CreateFrame("Frame", nil, bar)
    holder:SetAllPoints(bar)
    holder:SetFrameLevel(bar:GetFrameLevel() + 3)
    holder:EnableMouse(false)
    spark = holder:CreateTexture(nil, "OVERLAY")
    local atlas = ns.FirstAtlas(SPARK_ATLAS)
    if atlas then
        spark:SetAtlas(atlas)
    else
        spark:SetTexture(SPARK_FILE)
    end
    spark:SetBlendMode("ADD")
    holder:Hide()
    holder:SetScript("OnUpdate", function() ns.Try("Ticks", Ticks.Draw) end)
    return holder
end

function Ticks.Reset(powerType)
    state = { powerType = powerType }
end

-- Liegt ein Abstand im Takt? Etwa TICK oder ein Vielfaches davon (höchstens MAX_BEATS), je ± TICK_TOLERANCE.
function Ticks.OnBeat(gap)
    if type(gap) ~= "number" or gap <= 0 then return false end
    local beats = math.floor(gap / TICK + 0.5)
    return beats >= 1 and beats <= MAX_BEATS and math.abs(gap - beats * TICK) <= TICK_TOLERANCE
end

-- Mana-Anstieg (P3-ezCombat-11): Ein Tick ist er erst im Takt – gemessen am letzten erkannten Tick, ohne einen (oder
-- liegt er mehr als MAX_BEATS Takte zurück) am letzten Anstieg. Ein Anstieg daneben (Trank, Getränk) verschiebt den
-- Takt nicht; OFF_BEAT_LIMIT solche in Folge heißen „fließend“: kein Tick mehr, der Funke ruht (wie bei fließender
-- Energie, Kopf). Einen neuen Takt gibt es danach erst nach CONFIRM_GAPS Abständen im Takt in Folge – eine einzelne
-- zufällige Lücke von 2 s im Fluss ließ den Funken sonst kurz aufblitzen. Liegen so viele Anstiege in Folge im Takt
-- zueinander, aber neben dem alten Tick, hat sich der Takt verschoben: Der neue gilt sofort, statt erst nach
-- „fließend“ (Nachbesserung zu P3-ezCombat-11 vom 05.12.2026).
function Ticks.ManaRise(now)
    local tick, rise = state.lastTick, state.lastRise
    if tick and now - tick > MAX_BEATS * TICK + TICK_TOLERANCE then tick = nil end
    -- Abstände im Takt zum jeweils vorigen Anstieg in Folge, gleich ob die Anstiege Ticks waren
    state.inBeat = rise and Ticks.OnBeat(now - rise) and (state.inBeat or 0) + 1 or 0
    local isTick
    if tick then
        isTick = Ticks.OnBeat(now - tick) or state.inBeat >= CONFIRM_GAPS
    else
        local fluid = (state.offBeat or 0) >= OFF_BEAT_LIMIT
        isTick = state.inBeat >= (fluid and CONFIRM_GAPS or 1)
    end
    if isTick then
        state.lastTick, state.seen, state.offBeat = now, true, 0
    else
        state.offBeat = (state.offBeat or 0) + 1
        if state.offBeat >= OFF_BEAT_LIMIT then state.lastTick, state.seen = nil, nil end
    end
    state.lastRise = now
end

-- Mitschnitt der Spielprüfung „krafttakt“ (Ticks.CheckTakt): jede gelesene Kraftänderung mit Zeit und Menge
local record
local RECORD_MAX = 200

local function Note(kind, now, delta, powerType)
    if not record or now > record.stop then return end
    if kind == "locked" then record.locked = record.locked + 1 return end
    if #record.changes < RECORD_MAX then
        record.changes[#record.changes + 1] = { at = now, delta = delta, powerType = powerType }
    end
end

-- Kraftänderung auswerten.
function Ticks.OnPower()
    local rawType, rawPower, rawMax = UnitPowerType("player"), UnitPower("player"), UnitPowerMax("player")
    local powerType, power, maxPower = ns.Num(rawType), ns.Num(rawPower), ns.Num(rawMax)
    if not (powerType and power and maxPower) then
        -- Unbekannt: nichts zeigen. Vermerkt wird nur ein wirklich gesperrter Wert (kein Hinweis auf Verdacht).
        if ns.IsSecret(rawType) or ns.IsSecret(rawPower) or ns.IsSecret(rawMax) then
            ns.NoteSecret("power")
            Note("locked", GetTime())
        end
        Ticks.Reset(nil)
        Ticks.Refresh()
        return
    end
    if powerType ~= state.powerType then
        Ticks.Reset(powerType)
        state.power, state.max = power, maxPower
        Ticks.Refresh()
        return
    end
    local mana, energy = PowerTypes()
    local delta = power - (state.power or power)
    local now = GetTime()
    if delta ~= 0 then Note("change", now, delta, powerType) end
    if powerType == energy then
        if delta >= MIN_ENERGY_TICK then state.lastTick, state.seen = now, true end
    elseif powerType == mana then
        if delta < 0 then
            state.fiveStart = now
        elseif delta > 0 then
            Ticks.ManaRise(now)
        end
    end
    state.power, state.max = power, maxPower
    Ticks.Refresh()
end

-- Was gerade zu zeigen ist: Anteil 0..1 auf der Leiste oder nil.
function Ticks.Position(now)
    now = now or GetTime()
    if now < previewUntil then
        return ((now % TICK) / TICK)
    end
    local mana, energy = PowerTypes()
    local powerType = state.powerType
    if powerType == energy and not ns.Enabled("energyTick") then return nil end
    if powerType == mana and not ns.Enabled("manaRule") then return nil end
    if powerType ~= energy and powerType ~= mana then return nil end
    if powerType == mana and state.fiveStart and now - state.fiveStart < FIVE_SECONDS then
        return (now - state.fiveStart) / FIVE_SECONDS
    end
    if not (state.seen and state.lastTick) then return nil end
    local full = state.max and state.power and state.power >= state.max
    if full and not ns.InCombat() then return nil end
    return ((now - state.lastTick) % TICK) / TICK
end

function Ticks.Draw()
    if not holder then return end
    local position = Ticks.Position()
    if not position then
        holder:Hide()
        return
    end
    local width, height = holder:GetWidth(), holder:GetHeight()
    spark:SetSize(math.max(8, height * 0.6), height * 1.8)
    spark:ClearAllPoints()
    spark:SetPoint("CENTER", holder, "LEFT", width * position, 0)
end

function Ticks.Refresh()
    if not Ticks.Position() then
        if holder then holder:Hide() end
        return
    end
    if Holder() then
        holder:Show()
        Ticks.Draw()
    end
end

-- Nur für den Spieler (ns.OnUnit: Blizzard weckt den Zuhörer nur für ihn, V-042). Eine gesperrte Einheit stellt
-- ezCore trotzdem zu – sie zählt als der Spieler und wird nie verglichen (Leitlinie 6).
ns.OnUnit("UNIT_POWER_FREQUENT", "player", function(_, unit)
    if ns.IsSecret(unit) or unit == "player" then Ticks.OnPower() end
end)
-- Ebenso Kraftart und Höchstwert (T3-2): nur der Spieler, ohne eigenen Vergleich – der Filter liegt bei ezCore.
for _, event in ipairs({ "UNIT_DISPLAYPOWER", "UNIT_MAXPOWER" }) do
    ns.OnUnit(event, "player", function() Ticks.OnPower() end)
end
ns.On("PLAYER_REGEN_DISABLED", function()
    Holder()
    Ticks.Refresh()
end)
ns.On("PLAYER_REGEN_ENABLED", Ticks.Refresh)

ns.OnSettingChanged(function(key)
    if key == "energyTick" or key == "manaRule" then Ticks.Refresh() end
end)

ns.OnReady(function()
    Holder()
    Ticks.OnPower()
end)

-- /ezk status: nur, wenn die Kraft wirklich gesperrt gesehen wurde (hier oder in der Rotation) – sagt, was ruht.
ns.AddStatusLine(function()
    if not ns.secretSeen.power then return nil end
    return L.STATUS_POWER_LOCKED
end)

-- Vorschau: der Funke läuft 4 Sekunden im 2-s-Takt über die Kraftleiste.
ns.AddPreview("ticks", 60, function()
    if not Holder() then return false end
    previewUntil = GetTime() + 4
    Ticks.Refresh()
    C_Timer.After(4.1, Ticks.Refresh)
    return true
end)

---------------------------------------------------------------------------
-- Spielprüfung „/ez debug pruefe krafttakt“ (Prüfung aller Module vom 05.12.2026, P3-ezCombat-11): Kommt die Kraft
-- auf Forever in Schüben alle 2 s (TICK) oder fließend? Keine Client-Tabelle sagt es. Nur außerhalb des Kampfes (dort
-- ist die Kraft offen); vorher Energie bzw. Mana ausgeben – bei voller Leiste gibt es keinen Anstieg. Schneidet
-- Ticks.RECORD_SECONDS lang jede gelesene Änderung mit (dieselben Ereignisse, nach denen der Funke läuft) und nennt
-- danach je Anstieg Abstand und Menge, das Urteil, den Zustand des Funkens und – nur als Zusatz – die Rate laut
-- GetPowerRegenForPowerType (sagt nichts über Schübe, kann gesperrt sein). Ausgabe deutsch (Diagnose).
---------------------------------------------------------------------------
Ticks.RECORD_SECONDS = 12
local SHOW_RISES = 10

-- Sekunden mit zwei Nachkommastellen, Einheit aus ezCore (eine Stelle für Einheiten)
local function Seconds(value) return ezCore.Seconds(value, 2) end

-- Was ezCombat annimmt (TICK) – Urteil und Erwartung der Spielprüfung
function Ticks.TaktExpected() return ("Schübe alle %s"):format(ezCore.Seconds(TICK)) end

local POWER_NAMES = { [0] = "Mana", [1] = "Wut", [3] = "Energie" }

local function Median(list)
    if #list == 0 then return nil end
    local sorted = {}
    for i, value in ipairs(list) do sorted[i] = value end
    table.sort(sorted)
    local middle = math.floor((#sorted + 1) / 2)
    if #sorted % 2 == 0 then return (sorted[middle] + sorted[middle + 1]) / 2 end
    return sorted[middle]
end

-- Urteil über die Anstiege { { at, delta } } eines Mitschnitts
function Ticks.TaktVerdict(rises)
    if #rises == 0 then return "kein Anstieg – vorher Kraft ausgeben (Leiste nicht voll)" end
    if #rises == 1 then return "nur ein Anstieg – länger warten oder mehr ausgeben" end
    local gaps, beat = {}, true
    for i = 2, #rises do
        local gap = rises[i].at - rises[i - 1].at
        gaps[#gaps + 1] = gap
        if not Ticks.OnBeat(gap) then beat = false end
    end
    if beat then return Ticks.TaktExpected() end
    if Median(gaps) < TICK / 2 then return "fließend (viele kleine Anstiege)" end
    return "unregelmäßig"
end

-- Rate laut Client als Zusatz: gesperrt bleibt gesperrt (out zeigt „gesperrt“), nie gerechnet (Leitlinie 6)
local function RegenRate(out, powerType)
    local fn = rawget(_G, "GetPowerRegenForPowerType")
    if type(fn) ~= "function" or type(powerType) ~= "number" then
        out("Regeneration laut Client (GetPowerRegenForPowerType)", "nicht vorhanden")
        return
    end
    local ok, base, casting = pcall(fn, powerType)
    if not ok then out("Regeneration laut Client (GetPowerRegenForPowerType)", "Fehler") return end
    local function Show(value)
        if ns.IsSecret(value) then return value end
        local number = ns.Num(value)
        return number and ("%s je Sekunde"):format(ezCore.Decimal(number, 2)) or tostring(value)
    end
    out("Regeneration laut Client, nur Rate (außerhalb des Zauberns)", Show(base))
    out("Regeneration laut Client, nur Rate (beim Zaubern)", Show(casting))
end

function Ticks.FinishTakt(token)
    local done = record
    -- ein früherer Lauf beendet keinen neueren (die Prüfung zweimal hintereinander gestartet)
    if not done or (token ~= nil and done.token ~= token) then return false end
    record = nil
    local out = done.out
    local rises, drops, firstAfterDrop, lastDrop = {}, 0, nil, nil
    for _, change in ipairs(done.changes) do
        if change.delta > 0 then
            rises[#rises + 1] = change
            if lastDrop and not firstAfterDrop then firstAfterDrop = change.at - lastDrop end
        else
            drops, lastDrop, firstAfterDrop = drops + 1, change.at, nil
        end
    end
    out("Mitschnitt beendet", ("%d Anstiege, %d Mal ausgegeben in %s"):format(#rises, drops, ezCore.Seconds(done.seconds)))
    for i = 1, math.min(#rises, SHOW_RISES) do
        local rise = rises[i]
        local since = i == 1 and ("%s nach Beginn"):format(Seconds(rise.at - done.start))
            or ("%s nach dem vorigen"):format(Seconds(rise.at - rises[i - 1].at))
        out(("Anstieg %d"):format(i), ("+%d, %s"):format(rise.delta, since))
    end
    if #rises > SHOW_RISES then out("weitere Anstiege", #rises - SHOW_RISES) end
    if #rises >= 2 then
        local gaps, amounts = {}, {}
        for i = 2, #rises do gaps[#gaps + 1] = rises[i].at - rises[i - 1].at end
        for i, rise in ipairs(rises) do amounts[i] = rise.delta end
        table.sort(gaps)
        table.sort(amounts)
        out("Abstand der Anstiege", ("kleinster %s, Mitte %s, größter %s"):format(Seconds(gaps[1]), Seconds(Median(gaps)),
            Seconds(gaps[#gaps])))
        out("Menge je Anstieg", ("kleinste %d, größte %d"):format(amounts[1], amounts[#amounts]))
    end
    if firstAfterDrop then out("erster Anstieg nach dem letzten Ausgeben", Seconds(firstAfterDrop)) end
    if done.locked > 0 then out("gesperrte Lesungen (Kampf begonnen?)", done.locked) end
    out("Takt laut Mitschnitt", Ticks.TaktVerdict(rises), Ticks.TaktExpected())
    local now = GetTime()
    out("Funke: Kraftart", POWER_NAMES[state.powerType] or state.powerType)
    out("Funke: Tick erkannt", state.seen and "ja" or "nein")
    out("Funke: letzter Tick vor", state.lastTick and Seconds(now - state.lastTick) or "keinem")
    out("Funke: 5-Sekunden-Regel seit", state.fiveStart and Seconds(now - state.fiveStart) or "–")
    local position = Ticks.Position(now)
    out("Funke: Lage auf der Leiste", position and ezCore.Percent(position * 100) or "aus")
    RegenRate(out, done.powerType or state.powerType)
    out("Schwellen in ezCombat", ("Takt %s, Energie-Schub ab %d"):format(Seconds(TICK), MIN_ENERGY_TICK))
    return true
end

-- run der Spielprüfung: Zustand jetzt, dann Mitschnitt starten (seconds: nur für die Prüfungen im Stub)
function Ticks.CheckTakt(out, seconds)
    seconds = seconds or Ticks.RECORD_SECONDS
    local rawType, rawPower, rawMax = UnitPowerType("player"), UnitPower("player"), UnitPowerMax("player")
    -- gesperrt (Leitlinie 6): nie gerechnet, die Ausgabe sagt „gesperrt“
    local locked = ns.IsSecret(rawType) or ns.IsSecret(rawPower) or ns.IsSecret(rawMax)
    local powerType, power, maxPower = ns.Num(rawType), not locked and ns.Num(rawPower), not locked and ns.Num(rawMax)
    out("Kraftart", powerType and (POWER_NAMES[powerType] or powerType) or rawType)
    if power and maxPower then
        out("Kraft jetzt", ("%d / %d"):format(power, maxPower))
        if power >= maxPower then out("Hinweis", "Leiste voll – erst Energie bzw. Mana ausgeben, sonst kommt kein Anstieg") end
    else
        out("Kraft jetzt", rawPower)
        out("Höchstwert jetzt", rawMax)
    end
    out("Schalter energyTick / manaRule", ("%s / %s"):format(ns.Enabled("energyTick") and "an" or "aus",
        ns.Enabled("manaRule") and "an" or "aus"))
    local now = GetTime()
    local token = {}
    record = { start = now, stop = now + seconds, seconds = seconds, powerType = powerType, changes = {}, locked = 0,
        out = out, token = token }
    -- den Zustand jetzt lesen, damit die erste Änderung gegen ihn zählt
    Ticks.OnPower()
    out("Mitschnitt", ("%s – jetzt Kraft ausgeben, ohne einen Kampf zu beginnen (etwa ein Buff auf dich), oder gleich "
        .. "nach einem Kampf starten; dann stillhalten, das Ergebnis folgt hier"):format(ezCore.Seconds(seconds)))
    C_Timer.After(seconds + 0.05, function() ns.Try("Ticks", function() Ticks.FinishTakt(token) end) end)
    return true
end

if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("krafttakt", {
        owner = "ezCombat",
        title = "Kraft-Takt: Energie bzw. Mana 12 s mitschneiden – Schübe alle 2 s oder fließend?",
        run = function(out) Ticks.CheckTakt(out) end,
    })
end
