local _, ns = ...
local Core = ezCore

--[[
    Schaden und Heilung über Zeit eigener Zauber – Grundlage für Restschaden und Restheilung am Lebensbalken (Auftrag:
    docs/roadmap/ezCore.md, „Restschaden und Restheilung – Kern“; Wunsch und Entscheidungen des Nutzers vom 22.11.2026
    im ROADMAP-Index). Quelle (Leitlinie 11): die ausgelieferte Client-Tabelle Wissen/Client/Periodic.lua (laut
    wago.tools, erzeugt von tools/wago_ausliefern.lua, A.Periodic). Geschätzt wird nur mit offenen Werten (Leitlinie 6):
    ist Stufe, Zaubermacht oder Angriffskraft gesperrt, gibt es keine Schätzung – nie eine Rechnung mit einem gesperrten
    Wert. Nicht eingerechnet: Talente, Tempo, Boni, kritische Treffer, Widerstände; darum heißt jede Zahl „geschätzt“.

      Periodic.KEY                        "periodic" (Schlüssel in ezCore.ClientData)
      Periodic.KIND                       Art laut Tabelle → "dot" (1), "hot" (2), "percent" (3, Prozent des Höchstlebens)
      Periodic.Info(zauber)               → { id, duration, period (Sekunden), ticks, school (Maske), kind, base,
                                             perLevel, coefSP, coefAP, baseLevel, maxLevel, spellLevel, area } oder nil
                                             (Tabelle fehlt, Zauber unbekannt, gesperrt). Den Sofortteil desselben
                                             Zaubers führt seit 23.11.2026 ezCore.SpellValue (Client/Direct.lua).
                                             area = true: über Zeit auf mehrere Gegner (Merkmal 1, P3-ezCore-53);
                                             combo = true: Punkte je Kombopunkt (Merkmal 4, Blutung, Zerfetzen –
                                             P3-ezCore-55; Tick dann nil, "combo"). coefSP ist bei Schaden einer rein
                                             körperlichen Schule 0 (Periodic.SpellCoef)
      Periodic.MARK, Periodic.HasMark(feld, bit) → Merkmale einer Zeile in Client/Direct.lua und Client/Periodic.lua
                                             (Feld 12, Bits laut tools/wago_ausliefern.lua A.MARK_*; fehlt = keins):
                                             area = 1 Fläche, ap = 2 Angriffskraft, combo = 4 Kombopunkte – die eine
                                             Stelle auch für ezCore.SpellValue
      Periodic.SpellCoef(faktor, schule, heilung) → Zaubermacht-Faktor beim Lesen: 0 für Schaden ohne Schulbit 2–64
      Periodic.Level(info)                → Stufe für die Punkte je Stufe: eigene Stufe zwischen Grund- und Höchststufe
                                             (Annahme nach der üblichen Formel: gezählt ab der Zauberstufe; in Build
                                             1.60.1.71037 sind Grund- und Zauberstufe bei allen Zeilen mit Punkten je
                                             Stufe gleich) oder nil, "secret"
      Periodic.Power(info)                → Zaubermacht (bei Heilung die Heilungsboni), Angriffskraft – nur die, die der
                                             Tick braucht (sonst 0; der Sofortteil zählt nicht) – oder nil, "secret"
      Periodic.Tick(zauber)               → geschätzte Höhe eines Ticks oder nil, grund ("unknown" | "secret" | "percent"
                                             | "combo")
      Periodic.Total(zauber)              → Tick × Ticks (ohne Sofortteil) oder nil, grund
      Periodic.Left(info, seit)           → noch ausstehende Ticks seit dem Wirken (seit in Sekunden, 0 … ticks) oder nil
      Periodic.Remaining(zauber, seit)    → Rest der Wirkung: Tick × ausstehende Ticks, oder nil, grund
      Periodic.SourceText()               → „geschätzt aus den Client-Tabellen (wago.tools, Build …)“
]]

local Periodic = {}
Core.Periodic = Periodic

Periodic.KEY = "periodic"
Periodic.KIND = { [1] = "dot", [2] = "hot", [3] = "percent" }
Periodic.MARK = { area = 1, ap = 2, combo = 4 }   -- wie tools/wago_ausliefern.lua A.MARK_AREA, A.MARK_AP, A.MARK_COMBO
-- Schulbits mit Zaubermacht (Heilig bis Arkan, 2–64); rein körperlich (1) zieht nichts aus Zaubermacht – Blizzards
-- Charakterfenster zählt Zaubermacht nur für die Schulen 2–7 (Forever-Quelle Blizzard_UIPanels_Game/Camelot/
-- PaperDollFrameStats.lua). P3-ezCore-55: die Tabellen geben 58 körperlichen Fähigkeiten den Faktor 1 (Schildhieb,
-- Ausweiden, Blutdurst …); beim Lesen zählt er für Schaden nur mit einem dieser Bits.
Periodic.MAGIC_SCHOOLS = 0x7E

function Periodic.HasMark(marks, flag)
    marks = Core.Num(marks)
    return marks ~= nil and flag ~= nil and bit.band(marks, flag) ~= 0
end

-- Zaubermacht-Faktor einer Zeile beim Lesen: Schaden einer rein körperlichen Schule → 0 (Heilung zählt Heilungsboni,
-- unabhängig von der Schule)
function Periodic.SpellCoef(coef, school, heal)
    if heal or bit.band(Core.Num(school) or 0, Periodic.MAGIC_SCHOOLS) ~= 0 then return coef or 0 end
    return 0
end

local L = Core.NewLocale({
    PERIODIC_SOURCE = "geschätzt aus den Client-Tabellen (wago.tools, Build %s)",
}, {
    PERIODIC_SOURCE = "estimated from the client tables (wago.tools, build %s)",
})
Periodic.L = L

-- Schulmaske → Index für GetSpellBonusDamage (1 körperlich, 2 Heilig, 3 Feuer, 4 Natur, 5 Frost, 6 Schatten, 7 Arkan)
local SCHOOLS = { 1, 2, 4, 8, 16, 32, 64 }

-- Aufruf einer Client-Funktion → offene Zahl, false (gesperrt oder Fehler) bzw. nil (Funktion fehlt)
local function Ask(name, ...)
    local fn = rawget(_G, name)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok or Core.IsSecret(value) then return false end
    return Core.Num(value) or false
end

function Periodic.Info(spellID)
    local id = Core.Num(spellID)
    local CD = Core.ClientData
    local data = id and CD and CD.Table and CD.Table(Periodic.KEY)
    local row = type(data) == "table" and data[id] or nil
    if type(row) ~= "table" then return nil end
    local duration, period = (row[1] or 0) / 1000, (row[2] or 0) / 1000
    if duration <= 0 or period <= 0 then return nil end
    local kind = Periodic.KIND[row[4]] or "dot"
    local info = { id = id, duration = duration, period = period, ticks = math.floor(duration / period + 1e-6),
        school = row[3] or 0, kind = kind, base = row[5] or 0, perLevel = row[6] or 0,
        coefSP = Periodic.SpellCoef(row[7], row[3], kind == "hot"), coefAP = row[8] or 0, baseLevel = row[9] or 0,
        maxLevel = row[10] or 0, area = Periodic.HasMark(row[12], Periodic.MARK.area) or nil,
        combo = Periodic.HasMark(row[12], Periodic.MARK.combo) or nil }
    info.spellLevel = row[11] or info.baseLevel
    return info
end

function Periodic.Level(info)
    if type(info) ~= "table" then return nil, "unknown" end
    if (info.perLevel or 0) == 0 then return info.baseLevel or 0 end   -- ohne Punkte je Stufe egal
    local level = Ask("UnitLevel", "player")
    if not level then return nil, "secret" end
    if (info.maxLevel or 0) > 0 and level > info.maxLevel then level = info.maxLevel end
    if level < (info.baseLevel or 0) then level = info.baseLevel or 0 end
    return level
end

-- Zaubermacht der Schule: die höchste der Schulen in der Maske (Mischschulen)
local function SpellDamage(mask)
    local best
    for index, bitValue in ipairs(SCHOOLS) do
        if bit.band(mask or 0, bitValue) ~= 0 then
            local value = Ask("GetSpellBonusDamage", index)
            if value == false then return nil end
            if value and (not best or value > best) then best = value end
        end
    end
    return best or 0
end

local function AttackPower()
    local fn = rawget(_G, "UnitAttackPower")
    if type(fn) ~= "function" then return 0 end
    local ok, base, plus, minus = pcall(fn, "player")
    if not ok then return nil end
    local total = 0
    -- jeder Rohwert zuerst über Core.IsSecret (kein „or 0“ mit einem gesperrten Wert, Review vom 23.11.2026; Core.Usable
    -- zählt über select("#"), auch hinter einem nil)
    if not Core.Usable(base, plus, minus) then return nil end
    for _, value in pairs({ base, plus, minus }) do
        local n = Core.Num(value)
        if n == nil then return nil end
        total = total + n
    end
    return total
end

function Periodic.Power(info)
    if type(info) ~= "table" then return nil, "unknown" end
    local sp, ap = 0, 0
    if (info.coefSP or 0) ~= 0 then
        if info.kind == "hot" then
            sp = Ask("GetSpellBonusHealing")
            if sp == false then return nil, "secret" end
            sp = sp or 0
        else
            sp = SpellDamage(info.school)
            if sp == nil then return nil, "secret" end
        end
    end
    if (info.coefAP or 0) ~= 0 then
        ap = AttackPower()
        if ap == nil then return nil, "secret" end
    end
    return sp, ap
end

function Periodic.Tick(spellID)
    local info = Periodic.Info(spellID)
    if not info then return nil, "unknown" end
    if info.kind == "percent" then return nil, "percent" end   -- braucht das Höchstleben des Ziels
    if info.combo then return nil, "combo" end                 -- hängt an den Kombopunkten (P3-ezCore-55)
    local level, why = Periodic.Level(info)
    if not level then return nil, why end
    local sp, ap = Periodic.Power(info)
    if not sp then return nil, ap end
    local tick = info.base + info.perLevel * (level - info.spellLevel) + info.coefSP * sp + info.coefAP * ap
    if tick < 0 then tick = 0 end
    return tick
end

function Periodic.Total(spellID)
    local tick, why = Periodic.Tick(spellID)
    if not tick then return nil, why end
    return tick * Periodic.Info(spellID).ticks
end

function Periodic.Left(info, since)
    since = Core.Num(since)
    if type(info) ~= "table" or not since or since < 0 or (info.period or 0) <= 0 then return nil end
    local done = math.floor(since / info.period + 1e-6)
    if done > info.ticks then done = info.ticks end
    return info.ticks - done
end

function Periodic.Remaining(spellID, since)
    local info = Periodic.Info(spellID)
    if not info then return nil, "unknown" end
    local left = Periodic.Left(info, since)
    if not left then return nil, "unknown" end
    local tick, why = Periodic.Tick(spellID)
    if not tick then return nil, why end
    return tick * left
end

function Periodic.SourceText()
    local CD = Core.ClientData
    return L.PERIODIC_SOURCE:format(CD and CD.Build and CD.Build(Periodic.KEY) or "?")
end
