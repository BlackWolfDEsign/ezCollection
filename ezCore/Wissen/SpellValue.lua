local _, ns = ...
local Core = ezCore

--[[
    Werte einer Fähigkeit – Grundlage, um Fähigkeiten gegeneinander abzuwägen (Auftrag des Nutzers vom 23.11.2026,
    wörtlich: „ezrotation: muss die stats der fähigkeiten berücksichtigen, z.b. schattenblitz vs zauberstab, was ist im
    moment besser, wenn das geht, voll durchdacht für alle klassen“; Plan: docs/roadmap/ezCombat.md, „Offen: Werte der
    Fähigkeiten abwägen“). Quelle (Leitlinie 11): die ausgelieferten Client-Tabellen Wissen/Client/Direct.lua
    (Sofortwirkung, Kanal) und Wissen/Client/Periodic.lua (über Zeit, ezCore.Periodic), beide laut wago.tools, erzeugt
    von tools/wago_ausliefern.lua; Zauberzeit, globale Abklingzeit und Kosten fragt ezCore den Client (mit Talenten und
    Tempo), Zaubermacht und Angriffskraft wie ezCore.Periodic, den Zauberstab über UnitRangedDamage wie Blizzards
    Charakterfenster (Forever-Quelle Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua: Mittel aus min und max plus
    Boni, mal Prozent, geteilt durch das Tempo).

    Geschätzt wird nur mit offenen Werten (Leitlinie 6). Im Kampf sperrt Forever Zaubermacht und Werte: Dann gilt die
    letzte offene Rechnung desselben Zaubers (meist die vor dem Kampf) – zweiter Rückgabewert "memo"; gab es keine,
    nil und der Grund. Nicht eingerechnet: kritische Treffer, Treffer- und Widerstandschance (beide Seiten eines
    Vergleichs gleich), Schadens-Talente in Prozent, Schwächungen des Ziels, Procs.

      SpellValue.KEY                      "direct" (Schlüssel in ezCore.ClientData)
      SpellValue.MARK, SpellValue.HasMark(feld, bit) Merkmale einer Tabellenzeile (Feld 12; dieselben wie
                                          ezCore.Periodic): area = 1 Fläche, ap = 2 Angriffskraft, combo = 4 Kombopunkte
      SpellValue.GCD                      1,5 – globale Abklingzeit, wenn der Client sie nicht nennt (Annahme wie
                                          tools/talent_sim.lua, Sim.MECH)
      SpellValue.Info(zauber)             → { id, school, kind ("damage" | "heal"), base, perLevel, coefSP, coefAP,
                                             baseLevel, maxLevel, spellLevel, channel (Sekunden, 0 = kein Kanal),
                                             ticks (0 = einmal), area, ap, combo } oder nil. area = true: Schaden auf
                                             mehrere Gegner (Merkmal 1 – Arkane Explosion, Flammenstoß, Kältekegel,
                                             Donnerknall, Höllenfeuer …; seit 15.12.2026, P3-ezCore-53: vorher fehlten diese
                                             Zauber ganz, Info gab nil). ap = true: der Schaden hängt an der Angriffskraft,
                                             die die Tabelle nicht nennt (Blutdurst, Siegesrausch); combo = true: Punkte je
                                             Kombopunkt (Ausweiden, Wilder Biss) – beide seit 15.12.2026, P3-ezCore-55.
                                             coefSP ist bei Schaden einer rein körperlichen Schule 0 (Periodic.SpellCoef;
                                             die Tabelle nennt dort oft 1: Schildhieb, Ausweiden …)
      SpellValue.Amount(zauber)           → erwartete Menge je Wurf: Sofortwirkung (× Takte beim Kanal mit
                                             ausgelöstem Zauber) + Wirkung über Zeit (ezCore.Periodic) – oder nil, grund
                                             ("unknown" | "secret" | "ap" | "combo": hängt an Angriffskraft bzw.
                                             Kombopunkten – statt einer zu kleinen Zahl)
      SpellValue.Time(zauber)             → Sekunden, die der Wurf bindet: Kanaldauer, sonst die größere von Zauberzeit
                                             und globaler Abklingzeit
      SpellValue.Cost(zauber)             → Mana-Kosten (0 = keine) oder nil, true (gesperrt)
      SpellValue.Of(zauber)               → { id, amount, direct, time, cost, dps, dpm (nil ohne Kosten), at, cycle, rate,
                                             part } oder die letzte offene Rechnung und "memo", oder nil, grund. dps =
                                             Menge je gebundener Zeit (ein Wurf nach dem anderen); seit 14.12.2026 dazu
                                             die Dauerrate im Kampf rate über den Zyklus cycle, und zwar die größere von
                                             zwei Weisen: die ganze Menge je SpellValue.Cycle (part "all": auffrischen,
                                             wenn die Wirkung über Zeit abläuft) oder nur der Sofortteil direct je
                                             Zauberzeit bzw. Abklingzeit (part "direct": immer wieder wirken – Feuerball,
                                             Nachwachsen, Pyroschlag, deren Wirkung über Zeit nur nebenbei läuft)
      SpellValue.Coef(zauber)             → { sp, ap, spDirect, apDirect, kind ("damage" | "heal"), school (Maske), time,
                                             cycle, unknown } je Wurf: wie viel Zaubermacht bzw. Angriffskraft ein Wurf umsetzt
                                             (unknown = "ap" | "combo": der Anteil der Angriffskraft bzw. der Kombopunkte
                                             fehlt in der Tabelle, ap ist dann nicht alles)
                                             (Sofortteil × Takte beim Kanal + Wirkung über Zeit × Ticks; spDirect, apDirect
                                             nur der Sofortteil; ohne Prozent-Wirkungen) oder nil (unbekannt). time wie
                                             SpellValue.Time (nil, wenn gesperrt und nie gelesen). Für ezGears Bewertung:
                                             Anteil eines Punkts Zaubermacht am eigenen Schaden – zu Of mit part "direct"
                                             gehört spDirect.
      Hauptzauber (14.12.2026, Prüfung aller Module vom 05.12.2026, P3-ezCore-16; vorher wählte ezGear nach dps, und Omen
      der Verdammnis, Verzweifeltes Gebet oder Exorzismus standen vor Schattenblitz bzw. Großer Heilung):
      SpellValue.Cycle(zauber)            → Sekunden eines Zyklus, { time, cooldown, duration } | nil, grund: das Größte aus
                                             SpellValue.Time, Grund-Abklingzeit (Core.Spells.BaseCooldown: Client, sonst
                                             Client-Tabelle Cooldowns) und Dauer der Wirkung über Zeit (Core.Periodic) –
                                             so oft lässt sich die ganze Wirkung im Kampf höchstens wirken bzw.
                                             auffrischen (den Zyklus des Sofortteils allein wählt Of)
      SpellValue.Conditional(zauber)      → Grund ("execute" | "health" | "creature" | "cc" | "self" | "notself") | nil:
                                             Zauber, die nur unter einer Bedingung nützen und darum kein Hauptzauber sind –
                                             nur unter 20 % Leben des Ziels (Core.Spells.IsExecute über die Grund-ID),
                                             seit 15.12.2026 laut Client-Tabelle SpellConditions auch andere Lebensgrenzen
                                             ("health": Göttliche Gnade unter 50 %; SpellValue.HEALTH_STATES) und nur gegen
                                             manche Wesenarten ("creature": Exorzismus nur Untote und Dämonen), Kontrolle
                                             (Art "cc" laut Client-Tabelle SpellKinds: Wurzeln, Furcht, Verwandlung …) bzw.
                                             nur auf dich selbst oder als Fläche um dich und am Boden (Art "self":
                                             Verzweifeltes Gebet, Höllenfeuer, Blizzard …) und Heilung, die nicht auf dich
                                             geht ("notself": Kennzeichen „nicht auf dich“ laut SpellConditions) – ezGear
                                             lässt "self" und "notself" nur zu, wenn eine Rotation sie nennt.
      SpellValue.Family(zauber)           → Ausschlussgruppe (Core.Spells.FamilyOf: „nur ein Omen je Ziel“, Flüche, Stiche
                                             …) | nil – von einer Gruppe zählt nur einer
      SpellValue.Wand()                   → { dps, speed, amount, item } des Zauberstabs im Fernkampfplatz oder die
                                             letzte offene Lesung und "memo", oder nil, grund ("none" | "secret")
      SpellValue.SourceText()             → „geschätzt aus den Client-Tabellen (wago.tools, Build …) und deinen Werten“
]]

local SpellValue = {}
Core.SpellValue = SpellValue

SpellValue.KEY = "direct"
SpellValue.GCD = 1.5
-- Merkmale einer Tabellenzeile (Feld 12): eine Stelle in ezCore.Periodic (lädt vorher), hier dieselben
SpellValue.MARK, SpellValue.HasMark = Core.Periodic.MARK, Core.Periodic.HasMark

local L = Core.NewLocale({
    SPELLVALUE_SOURCE = "geschätzt aus den Client-Tabellen (wago.tools, Build %s) und deinen Werten",
}, {
    SPELLVALUE_SOURCE = "estimated from the client tables (wago.tools, build %s) and your stats",
})
SpellValue.L = L

local memo, wandMemo = {}, nil

function SpellValue.Info(spellID)
    local id = Core.Num(spellID)
    local CD = Core.ClientData
    local data = id and CD and CD.Table and CD.Table(SpellValue.KEY)
    local row = type(data) == "table" and data[id] or nil
    if type(row) ~= "table" then return nil end
    local P, mark = Core.Periodic, SpellValue.MARK
    local info = { id = id, school = row[1] or 0, kind = row[2] == 2 and "heal" or "damage", base = row[3] or 0,
        perLevel = row[4] or 0, coefSP = P.SpellCoef(row[5], row[1], row[2] == 2), coefAP = row[6] or 0,
        baseLevel = row[7] or 0, maxLevel = row[8] or 0, channel = (row[10] or 0) / 1000, ticks = row[11] or 0,
        area = SpellValue.HasMark(row[12], mark.area) or nil, ap = SpellValue.HasMark(row[12], mark.ap) or nil,
        combo = SpellValue.HasMark(row[12], mark.combo) or nil }
    info.spellLevel = row[9] or info.baseLevel
    return info
end

-- Sofortwirkung einmal (ohne Takte) → Menge oder nil, grund
local function Direct(info)
    if (info.base or 0) == 0 and (info.perLevel or 0) == 0 and (info.coefSP or 0) == 0 and (info.coefAP or 0) == 0 then
        return 0
    end
    local Periodic = Core.Periodic
    local level, why = Periodic.Level(info)
    if not level then return nil, why end
    -- Zaubermacht bzw. Heilungsboni und Angriffskraft wie ezCore.Periodic (dessen Art "hot" heißt Heilungsboni)
    local sp, ap = Periodic.Power({ coefSP = info.coefSP, coefAP = info.coefAP, school = info.school,
        kind = info.kind == "heal" and "hot" or "dot" })
    if not sp then return nil, ap end
    local amount = info.base + info.perLevel * (level - info.spellLevel) + info.coefSP * sp + info.coefAP * ap
    if amount < 0 then amount = 0 end
    return amount
end

-- Menge je Wurf → gesamt, Sofortteil (× Takte beim Kanal) oder nil, grund
local function Amounts(spellID)
    local info = SpellValue.Info(spellID)
    local periodic = Core.Periodic and Core.Periodic.Info(spellID)
    if not info and not periodic then return nil, "unknown" end
    -- hängt an Angriffskraft bzw. Kombopunkten, die die Tabelle nicht nennt (P3-ezCore-55): keine zu kleine Zahl
    if info and info.ap then return nil, "ap" end
    if (info and info.combo) or (periodic and periodic.combo) then return nil, "combo" end
    local total, now = 0, 0
    if info then
        local direct, why = Direct(info)
        if not direct then return nil, why end
        now = direct * math.max(1, info.ticks or 0)
        total = total + now
    end
    if periodic and periodic.kind ~= "percent" then
        local over, why = Core.Periodic.Total(spellID)
        if not over then return nil, why end
        total = total + over
    end
    return total, now
end

function SpellValue.Amount(spellID)
    local total, why = Amounts(spellID)
    if not total then return nil, why end
    return total
end

-- Globale Abklingzeit eines Zaubers laut Client (GetSpellBaseCooldown, zweiter Wert in ms) oder SpellValue.GCD
local function Gcd(spellID)
    local fn = rawget(_G, "GetSpellBaseCooldown")
    if type(fn) == "function" then
        local ok, _, gcd = pcall(fn, spellID)
        if ok and not Core.IsSecret(gcd) then
            gcd = Core.Num(gcd)
            if gcd and gcd > 0 then return gcd / 1000 end
        end
    end
    return SpellValue.GCD
end

-- Zauberzeit in Sekunden laut Client (0 = sofort; gesperrt: die letzte offene Lesung, Core.Spells.CastTime) oder nil,
-- "secret" (gesperrt und nie offen gelesen – nicht dasselbe wie „sofort“)
function SpellValue.CastTime(spellID)
    local seconds, state = Core.Spells.CastTime(spellID)
    if state == "secret" then return nil, "secret" end
    return seconds
end

function SpellValue.Time(spellID)
    local id = Core.Num(spellID)
    if not id then return nil end
    local info = SpellValue.Info(id)
    if info and (info.channel or 0) > 0 then return info.channel end
    local cast, why = SpellValue.CastTime(id)
    if not cast then return nil, why end
    return math.max(cast, Gcd(id))
end

local function ManaType()
    local enum = rawget(_G, "Enum")
    return type(enum) == "table" and type(enum.PowerType) == "table" and enum.PowerType.Mana or 0
end

SpellValue.ManaType = ManaType

function SpellValue.Cost(spellID)
    local Spells = Core.Spells
    if not (Spells and Spells.PowerCost) then return 0 end
    local cost, secret = Spells.PowerCost(spellID, ManaType())
    if secret then return nil, true end
    return cost or 0
end

function SpellValue.Of(spellID)
    local id = Core.Num(spellID)
    if not id then return nil, "unknown" end
    local amount, direct = Amounts(id)
    local why
    if not amount then amount, why = nil, direct end
    local time, timeWhy = SpellValue.Time(id)
    why = why or timeWhy
    local cost, secret = SpellValue.Cost(id)
    if amount and time and time > 0 and not secret then
        -- Dauerrate (P3-ezCore-16, Review vom 14.12.2026): die ganze Menge je Zyklus oder – wenn das mehr bringt – nur
        -- der Sofortteil je Zauberzeit bzw. Abklingzeit (die Wirkung über Zeit wird dabei nur aufgefrischt)
        local full, parts = SpellValue.Cycle(id)
        local cycle = full or time
        local rate, part = amount / cycle, "all"
        local short = type(parts) == "table" and math.max(parts.time or time, parts.cooldown or 0) or time
        if direct > 0 and short > 0 and short < cycle and direct / short > rate then
            cycle, rate, part = short, direct / short, "direct"
        end
        local row = { id = id, amount = amount, direct = direct, time = time, cost = cost, dps = amount / time,
            dpm = cost > 0 and amount / cost or nil, at = Core.Uptime(), cycle = cycle, rate = rate, part = part }
        memo[id] = row
        return row
    end
    if memo[id] then return memo[id], "memo" end
    return nil, why or (secret and "secret") or "unknown"
end

function SpellValue.Coef(spellID)
    local id = Core.Num(spellID)
    if not id then return nil end
    local info = SpellValue.Info(id)
    local periodic = Core.Periodic and Core.Periodic.Info(id)
    if periodic and periodic.kind == "percent" then periodic = nil end
    if not info and not periodic then return nil end
    local sp, ap, kind, school = 0, 0, nil, nil
    if info then
        local n = math.max(1, info.ticks or 0)
        sp, ap = sp + (info.coefSP or 0) * n, ap + (info.coefAP or 0) * n
        kind, school = info.kind, info.school
    end
    local spDirect, apDirect = sp, ap
    if periodic then
        sp, ap = sp + (periodic.coefSP or 0) * periodic.ticks, ap + (periodic.coefAP or 0) * periodic.ticks
        kind = kind or (periodic.kind == "hot" and "heal" or "damage")
        school = school or periodic.school
    end
    -- unknown: Angriffskraft bzw. Kombopunkte, die die Tabelle nicht nennt (P3-ezCore-55) – ap ist dann nicht der ganze Anteil
    local unknown = (info and info.ap and "ap") or (((info and info.combo) or (periodic and periodic.combo)) and "combo") or nil
    return { sp = sp, ap = ap, spDirect = spDirect, apDirect = apDirect, kind = kind, school = school,
        time = (SpellValue.Time(id)), cycle = (SpellValue.Cycle(id)), unknown = unknown }
end

-- Zyklus (P3-ezCore-16): Zauberzeit bzw. globale Abklingzeit, Grund-Abklingzeit und Dauer der Wirkung über Zeit
function SpellValue.Cycle(spellID)
    local id = Core.Num(spellID)
    if not id then return nil, "unknown" end
    local time, why = SpellValue.Time(id)
    if not time then return nil, why end
    local Spells = Core.Spells
    local cooldown = Spells and Spells.BaseCooldown and Core.Num((Spells.BaseCooldown(id))) or 0
    local periodic = Core.Periodic and Core.Periodic.Info(id)
    local duration = type(periodic) == "table" and Core.Num(periodic.duration) or 0
    return math.max(time, cooldown, duration), { time = time, cooldown = cooldown, duration = duration }
end

-- Bedingungen laut Client-Tabelle SpellConditions (15.12.2026, P3-ezCore-16, Punkt 2): Zustand des Ziels → Lebensgrenze in
-- Prozent. Belegt im Build 1.60.1.71427 an den Zaubern selbst: 2 = Hammer des Zorns 24275 „Only usable on enemies that have
-- 20% or less health“ (auch Hinrichten; Early Demise 1310076 „at or below $s2% health“, $s2 = 20), 25 = Göttliche Gnade 1277378
-- „below $s2% Health“ ($s2 = 50). Andere Zustände (15 Rasche Heilung: eigene Verjüngung auf dem Ziel, 4 Tiefkühlen:
-- gefrorenes Ziel) schafft die Rotation selbst – sie gelten nicht als bedingt.
SpellValue.HEALTH_STATES = { [2] = 20, [25] = 50 }
-- Wesenarten, gegen die man draußen kämpft: Wildtier, Drachkin, Dämon, Elementar, Riese, Untoter, Humanoid (Kennung 1–7,
-- Bit = Kennung − 1; Bits laut den Zaubertexten: Exorzismus „Undead or Demon“ = 36, Winterschlaf „Beast or Dragonkin“ = 3).
-- Ein Zauber, dessen Maske nicht alle sieben trifft, wirkt nur gegen manche Gegner (Heilender Regen 895 trifft alle).
SpellValue.COMMON_CREATURES = 7

-- Trifft die Wesenart-Maske nur einen Teil der üblichen Gegner?
local function OnlySomeCreatures(mask)
    mask = Core.Num(mask) or 0
    if mask == 0 then return false end
    for n = 0, SpellValue.COMMON_CREATURES - 1 do
        if not Core.HasBitAt(mask, n) then return true end
    end
    return false
end

function SpellValue.Conditional(spellID)
    local id = Core.Num(spellID)
    if not id then return nil end
    local Spells, Kinds, CD = Core.Spells, Core.SpellKinds, Core.ClientData
    local base = Kinds and Kinds.Base and Kinds.Base(id) or id
    if Spells and Spells.IsExecute and (Spells.IsExecute(id) or Spells.IsExecute(base)) then return "execute" end
    local Condition = CD and CD.SpellCondition
    local cond = Condition and Condition(id) or nil
    if not cond and Condition and base ~= id then cond = Condition(base) end
    if type(cond) == "table" then
        if SpellValue.HEALTH_STATES[cond.targetState] then return "health" end
        if OnlySomeCreatures(cond.creatureMask) then return "creature" end
    end
    local kind = Kinds and Kinds.FromTable and (Kinds.FromTable(id)) or nil
    if kind == "cc" or kind == "self" then return kind end
    -- Fläche laut Direct.lua bzw. Periodic.lua (P3-ezCore-53): zählt wie „self“ (Fläche um dich, vor dir, am Boden) – die
    -- meisten nennt SpellKinds schon so, dieser Rückfall fängt Zauber ohne eigene Zeile dort (Sprengfalle 13812)
    local info, periodic = SpellValue.Info(id), Core.Periodic and Core.Periodic.Info(id)
    if (info and info.area) or (periodic and periodic.area) then return "self" end
    -- Heilung, die nicht auf dich geht (Kennzeichen „nicht auf dich“ laut Client-Tabelle): ohne zweites Ziel nicht zu
    -- wirken; das Kennzeichen tragen sonst vor allem Segen, Opferung und Hilfszauber ohne Heilwert, die schon an der Art
    -- scheitern
    if type(cond) == "table" and cond.notSelf then
        local coef = SpellValue.Coef(id)
        if type(coef) == "table" and coef.kind == "heal" then return "notself" end
    end
    return nil
end

function SpellValue.Family(spellID)
    local Spells = Core.Spells
    local id = Core.Num(spellID)
    if not (id and Spells and Spells.FamilyOf) then return nil end
    return Spells.FamilyOf(id)
end

-- Zauberstab im Fernkampfplatz: Schaden je Sekunde wie Blizzards Charakterfenster
function SpellValue.Wand()
    local item, why = Core.HandItem("ranged")
    if not item then
        -- leerer Platz: kein Stab; unbekannt (gesperrt): die letzte offene Lesung
        if why == "empty" then wandMemo = nil end
        if wandMemo then return wandMemo, "memo" end
        return nil, why == "empty" and "none" or "secret"
    end
    if Core.ItemWeaponKind(item) ~= "wand" then
        wandMemo = nil
        return nil, "none"
    end
    if wandMemo and wandMemo.item ~= item then wandMemo = nil end    -- anderer Stab: die alte Lesung gilt nicht
    local fn = rawget(_G, "UnitRangedDamage")
    local ok, speed, low, high, plus, minus, percent = false
    if type(fn) == "function" then ok, speed, low, high, plus, minus, percent = pcall(fn, "player") end
    -- jeder Rohwert zuerst über Core.IsSecret – auch ein „or 0“ ist mit einem gesperrten Wert verboten (Leitlinie 6);
    -- Core.Usable zählt über select("#"), auch hinter einem nil
    local open = ok and Core.Usable(speed, low, high, plus, minus, percent)
    if open then
        speed, low, high = Core.Num(speed), Core.Num(low), Core.Num(high)
        plus, minus, percent = Core.Num(plus) or 0, Core.Num(minus) or 0, Core.Num(percent) or 1
        if speed and low and high and speed > 0 and high > 0 then
            local amount = math.max(((low + high) / 2 + plus + minus) * percent, 1)
            wandMemo = { dps = amount / speed, speed = speed, amount = amount, item = item, at = Core.Uptime() }
            return wandMemo
        end
    end
    if wandMemo then return wandMemo, "memo" end
    return nil, "secret"
end

function SpellValue.SourceText()
    local CD = Core.ClientData
    return L.SPELLVALUE_SOURCE:format(CD and CD.Build and CD.Build(SpellValue.KEY) or "?")
end

-- Für Prüfungen: gemerkte Rechnungen vergessen
function SpellValue.Forget()
    memo, wandMemo = {}, nil
end
