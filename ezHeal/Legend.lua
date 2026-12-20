local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Klick-Legende im Tooltip von Blizzards Gruppen- und Raidrahmen (HL-01, VP-54): Zeigt der Tooltip ein Mitglied
    über einem Rahmen aus ezCore.GroupFrames, hängt ezHeal die geltende Klick-Belegung an
    („Umschalt + Linksklick   Blitzheilung (Rang 7)“). Kein eigener Tooltip-Hook: ezCores Einheiten-Pipeline
    (Core.Tooltip.AddUnitSection, UnitTooltip.lua) ruft den Abschnitt; gelesen wird über Core.ClickBindings.List.

      Legend.Lines(einheit?)          → { { key = Text, what = Text, self = true | nil, blocked = Gestalt | nil,
                                         notSelf = true | nil } … }, weitere | nil   (nil: nichts zu zeigen; self: liegt
                                         auf Blizzards Selbstwirk-Taste, wirkt auf dich – rot; blocked: deine Gestalt
                                         sperrt den Zauber laut Client-Tabelle – grau „nicht in …“; notSelf: am eigenen
                                         Rahmen ein Zauber, der laut Client nicht auf dich wirkt – grau)
      Legend.RowText(zeile)           → Text, Rolle der rechten Spalte ("bad", "gray", "highlight")
      Legend.FrameUnit(tooltip)       → Einheit, wenn der Tooltip zu einem Gruppen- oder Raidrahmen gehört (GF.TooltipUnit)
      Legend.AddSection(tooltip, unit) hängt die Zeilen an (Abschnitt der Pipeline)
      Legend.Other()                  → Anzeigename des Addons, das die Legende schon zeigt, oder nil

    Regeln:
      - nur am Rahmen aus Core.GroupFrames (Besitzer des Tooltips oder dessen Elternrahmen), nie an Namensplaketten,
        der Welt-Einheit oder anderen Einheitenrahmen
      - nur lesbare Einträge: Core.ClickBindings.List lässt Unlesbares weg; geheime Werte werden nie verglichen
      - Zauber im geltenden Rang: der Rang der belegten Zauber-ID (Core.Spells.Rank), nicht der höchste bekannte
      - Blizzards Standard (Linksklick = Ziel, Rechtsklick = Menü ohne Umschalttaste) kennt jeder: ausgelassen
      - tote Einträge (Core.ClickBindings.Dead: nur eine Hälfte einer Umschalttaste, etwa Umschalt als 1 aus der Zeit
        vor dem 15.11.2026) greifen beim Klick nie: ausgelassen, sonst stünde „Umschalt + Linksklick“ doppelt da
        (Gesamtreview 18.11.2026, T4-NG4)
      - Schalter clickLegend unter „Anzeige“. Läuft „Click Casting Tooltip“ (Core.WhoHandles("clickLegend"), Liste in
        ezCore/OtherAddOns.lua), hält sich die Legende zurück; das sagen der Tooltip des Schalters und /ezheal status
      - übernimmt ein anderes Addon das Klick-Zaubern (Clique …), kann es Tasten überdecken: eine graue Zeile sagt es
    Die Belegung wird bei jedem Aufruf frisch gelesen (Blizzard frischt den Tooltip am Rahmen laufend auf; Änderungen
    in Blizzards Fenster stehen so sofort da). Lesen ist auch im Kampf erlaubt.
]]

local Legend = {}
ns.Legend = Legend

Legend.KEY = "ezHeal.clickLegend"
Legend.ORDER = 55          -- nach den Zeilen ohne Platzangabe (50), vor möglicher Beute (ezLoot, 60)
Legend.MAX = 12            -- mehr Zeilen machen den Tooltip unlesbar; der Rest steht als Anzahl da
Legend.BUTTON_ORDER = { left = 1, right = 2, middle = 3 }

local function CB() return Core.ClickBindings end

function Legend.Other()
    return (ns.OtherFor("clickLegend"))
end

-- Blizzards Standard ohne Umschalttaste: Links = Ziel, Rechts = Menü
local function IsStandard(entry)
    if entry.kind ~= "interaction" or entry.modifiers ~= 0 then return false end
    return (entry.button == "LeftButton" and entry.action == "target")
        or (entry.button == "RightButton" and entry.action == "menu")
end

-- Was auf der Taste liegt, als Text; nil = nichts Nennenswertes (unbekannte Art)
local function What(entry)
    local cb = CB()
    if entry.kind == "spell" then
        local name = ns.Templates and ns.Templates.SpellName(entry.id) or Core.SpellName(entry.id)
        if type(name) ~= "string" or name == "" then return nil end
        local rank = Core.Spells and Core.Spells.Rank and Core.Spells.Rank(entry.id)
        -- zuerst IsSecret: im Client hat ein gesperrter Rang den Typ "number" (Leitlinie 6)
        if not Core.IsSecret(rank) and type(rank) == "number" and rank > 0 then
            name = name .. " (" .. L.RANK:format(rank) .. ")"
        end
        return name
    end
    if entry.kind == "pet" then return L.BINDING_PET end
    if entry.kind == "macro" or entry.kind == "interaction" then
        local text = cb and cb.Describe and cb.Describe(entry)
        if type(text) == "string" and text ~= "" and text ~= Core.L.CLICK_OTHER then return text end
    end
    return nil
end

local function ButtonRank(button)
    local cb = CB()
    local key = cb and cb.ButtonKey and cb.ButtonKey(button)
    if not key then return 99 end
    if Legend.BUTTON_ORDER[key] then return Legend.BUTTON_ORDER[key] end
    return 3 + (tonumber(key:match("^button(%d+)$")) or 96)
end

local function ModifierCount(mask)
    local cb = CB()
    local names = cb and cb.ModifierNames and cb.ModifierNames(mask)
    return names and #names or 0
end

-- Zeilen der Legende in fester Reihenfolge (Maustaste, dann Zahl der Umschalttasten, dann Blizzards Maske).
-- unit (optional): Einheit des Rahmens – am eigenen Rahmen nennen Zauber, die laut Client nicht auf dich wirken, das
-- („wirkt nicht auf dich“, notSelf; Prüfung vom 15.12.2026, P4-ezHeal-03). Sperrt deine Gestalt einen Zauber laut
-- Client-Tabelle (Schattengestalt, Mondkin; P4-ezHeal-04), steht die Zeile grau mit „nicht in <Gestalt>“ (blocked).
function Legend.Lines(unit)
    local cb = CB()
    if not (cb and cb.Available and cb.Available()) then return nil end
    local list = cb.List()
    if type(list) ~= "table" then return nil end
    local rows = {}
    -- Blizzards Selbstwirk-Taste (Fehler vom 23.11.2026): Zauber, Makro und Begleiter-Aktion auf dieser Taste wirken
    -- auf dich statt auf den Rahmen – die Zeile sagt es (self = true); „Ziel“ und „Menü“ wirken nichts
    local selfKey = type(cb.SelfCastKey) == "function" and cb.SelfCastKey() or nil
    local T = ns.Templates
    local form = T and T.CurrentForm and T.CurrentForm() or nil
    local formName = form and (T.FormName(form) or tostring(form)) or nil
    local onSelf = unit ~= nil and Core.UnitIs(unit, "player") == true
    for _, entry in ipairs(list) do
        if type(entry) == "table" and not IsStandard(entry) and not (cb.Dead and cb.Dead(entry)) then
            local what = What(entry)
            if what then
                local casts = entry.kind == "spell" or entry.kind == "macro" or entry.kind == "pet"
                local spell = entry.kind == "spell" and entry.id or nil
                rows[#rows + 1] = { key = cb.KeyText(entry.button, entry.modifiers), what = what,
                    button = ButtonRank(entry.button), count = ModifierCount(entry.modifiers), mask = entry.modifiers,
                    self = casts and selfKey ~= nil and cb.HitsSelfCast(entry.modifiers, selfKey) ~= nil or nil,
                    blocked = spell and form and T.FormBlocks(spell, form) and formName or nil,
                    notSelf = spell and onSelf and T.NotSelf(spell) or nil }
            end
        end
    end
    if #rows == 0 then return nil end
    table.sort(rows, function(a, b)
        if a.button ~= b.button then return a.button < b.button end
        if a.count ~= b.count then return a.count < b.count end
        if a.mask ~= b.mask then return a.mask < b.mask end
        return a.what < b.what
    end)
    local more = 0
    while #rows > Legend.MAX do
        table.remove(rows)
        more = more + 1
    end
    return rows, more
end

-- Gehört der Tooltip zu einem Gruppen- oder Raidrahmen aus ezCore.GroupFrames? → Einheit | nil. Besitzer des Tooltips
-- oder dessen Elternrahmen (Blizzard setzt den Tooltip mancher Rahmen an ein Kind), gesperrte Werte zählen nicht – eine
-- Stelle in ezCore (GF.TooltipUnit, Welle 23a, A9; vorher stand dieselbe Suche hier und in ezCombat).
function Legend.FrameUnit(tooltip)
    local GF = Core.GroupFrames
    if not (GF and type(GF.TooltipUnit) == "function") then return nil end
    local ok, unit = pcall(GF.TooltipUnit, tooltip)
    if ok and type(unit) == "string" and not Core.IsSecret(unit) then return unit end
    return nil
end

-- Text einer Zeile und ihre Rolle: Selbstwirk-Taste rot; gesperrt durch die Gestalt oder „wirkt nicht auf dich“ grau
-- (beides nur Anzeige, P4-ezHeal-03/-04); sonst weiß
function Legend.RowText(row)
    local notes = {}
    if row.self then notes[#notes + 1] = L.LEGEND_SELF end
    if row.blocked then notes[#notes + 1] = L.LEGEND_FORM:format(row.blocked) end
    if row.notSelf then notes[#notes + 1] = L.LEGEND_NOT_SELF end
    local text = #notes > 0 and (row.what .. " – " .. table.concat(notes, ", ")) or row.what
    if row.self then return text, "bad" end
    if row.blocked or row.notSelf then return text, "gray" end
    return text, "highlight"
end

function Legend.AddSection(tooltip, unit)
    if not ns.Enabled("clickLegend") or Legend.Other() then return end
    local frameUnit = Legend.FrameUnit(tooltip)
    if not frameUnit then return end
    local rows, more = Legend.Lines(frameUnit)
    if not rows then return end
    Core.Tooltip.Gap(tooltip)   -- ezCores einer Trenner (S-1811-Tooltipabstand): keine doppelte Leerzeile
    -- Rollen statt Farbzahlen (T9-6): Überschrift gold, Taste grau, Inhalt weiß, Hinweise grau
    Core.TipLine(tooltip, L.LEGEND_HEAD, "normal")
    for _, row in ipairs(rows) do
        local text, role = Legend.RowText(row)
        Core.TipDoubleLine(tooltip, row.key, text, "gray", role)
    end
    -- Rest der gekürzten Liste: ezCores „… und n weitere“ (Core.More) plus der Ort, an dem alles steht
    if more > 0 then Core.TipLine(tooltip, Core.More(more) .. " " .. L.LEGEND_MORE_WHERE, "hint") end
    local clique = ns.ClickCaster and ns.ClickCaster()
    if clique then Core.TipLine(tooltip, L.LEGEND_CLIQUE:format(clique), "hint", true) end
end

-- Abschnitt anmelden (einmal beim Laden)
if Core.Tooltip and Core.Tooltip.AddUnitSection then
    Core.Tooltip.AddUnitSection(Legend.KEY, Legend.ORDER, function(tooltip, unit) Legend.AddSection(tooltip, unit) end, ADDON)
end

-- Prüfschritt „/ez debug pruefe klicklegende“ (Prüfung vom 15.12.2026, P4-ezHeal-01/-03/-04; Diagnose deutsch): deine
-- Gestalt laut Client, die Zeilen der Legende an deinem eigenen Rahmen mit ihren Kennzeichen und welche Volkszauber
-- die Vorlage „Heilen“ für dein Volk führt
function Legend.RunCheck(out)
    local T = ns.Templates
    local raw = rawget(_G, "GetShapeshiftFormID")
    local form = T.CurrentForm()
    out("Gestalt (GetShapeshiftFormID)", form and (tostring(form) .. " – " .. tostring(T.FormName(form) or "?"))
        or (type(raw) == "function" and "keine oder gesperrt" or "Blizzards Abfrage fehlt"))
    local rows = Legend.Lines("player")
    if not rows then
        out("Legende", "nichts zu zeigen (keine Belegung oder Klick-Zauber nicht lesbar)")
    else
        for _, row in ipairs(rows) do
            local flags = {}
            if row.self then flags[#flags + 1] = "Selbstwirk-Taste" end
            if row.blocked then flags[#flags + 1] = "gesperrt in " .. tostring(row.blocked) end
            if row.notSelf then flags[#flags + 1] = "wirkt nicht auf dich" end
            out(row.key, row.what .. (#flags > 0 and (" – " .. table.concat(flags, ", ")) or " – frei"))
        end
    end
    local CD = Core.ClientData
    local race = CD and type(CD.PlayerRace) == "function" and CD.PlayerRace() or nil
    local slots = T.Slots("heal")
    local names = {}
    for _, slot in ipairs(T.SLOT_ORDER) do
        local value = slots[slot]
        if type(value) == "table" then
            for _, id in ipairs(value) do
                local entry = CD and type(CD.ClassSpell) == "function" and CD.ClassSpell(id) or nil
                if type(entry) == "table" and (tonumber(entry.raceMask) or 0) ~= 0 then
                    names[#names + 1] = slot .. ": " .. T.SpellName(id) .. " (" .. id .. ")"
                end
            end
        end
    end
    out("Volk (Volk-ID)", tostring(race or "unbekannt"))
    out("Volkszauber für dein Volk", #names > 0 and table.concat(names, ", ") or "keine")
end
if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("klicklegende", {
        owner = "ezHeal", combat = true,
        title = "Klick-Legende: Gestalt, gesperrte Zauber, „wirkt nicht auf dich“, Volkszauber der Vorlage",
        run = function(out) Legend.RunCheck(out) end,
    })
end

-- Tooltip des Schalters: läuft ein Addon, das die Legende schon zeigt, sagt es das (Leitlinie 9)
function Legend.OptionTip()
    local other = Legend.Other()
    if other then return L.OPT_clickLegend_TIP .. "\n\n" .. L.LEGEND_OTHER:format(other) end
    return L.OPT_clickLegend_TIP
end

-- Zeile für /ezheal status
function Legend.StatusLine()
    local other = Legend.Other()
    if other then return L.STATUS_LEGEND_OTHER:format(other) end
    return L.STATUS_LEGEND:format(ns.Enabled("clickLegend") and L.ON or L.OFF)
end
