local ADDON, ns = ...
local Core = ezCore
local L = ns.L
local Traits = ns.Traits
local Templates = ns.Templates

--[[
    Übersicht über die eigenen Charaktere (Punkt 9).

    Die Charakterliste ist ezCores (Core.CharacterList: Name, Klasse, Stufe; Berufe über Core.Professions.Of) – keine
    zweite Liste. ezTalent merkt je Twink nur, was ezCore nicht erfasst, unter ezTalentDB.chars[charKey]:
      { specs = { [Gruppe] = { groups = { 12, 31, 8 }, primary = 2, template = "Name", config = Konfiguration } },
        active = Gruppe, groups, primary, template (die der aktiven Gruppe – Lesefallback älterer Daten ohne specs),
        legacy = { [treeID] = ausgegeben }, legacyTemplate = { [treeID] = "Name" }, applied = { [scope] = "Name" },
        appliedConfig = { [scope] = Konfiguration }, t = Zeitpunkt }
    Je Talentgruppe („Duale Talente“, P3-ezTalent-09): Gruppe 1 immer, Gruppe 2 nur mit zwei Gruppen
    (Core.Talents.NumSpecGroups) – vorher nur die gerade aktive, ohne Kennzeichen. Gesichert beim Ausloggen und gebündelt
    nach jeder bestätigten Änderung. Ein vergessener Twink (CHAR_FORGOTTEN) verschwindet auch hier (Core.lua).
]]

local Roster = {}
ns.Roster = Roster

-- Datensatz dieses Charakters über ns.CharRecord (Core.lua, eine Stelle)
local function Record(create) return ns.CharRecord(create) end

-- Stand einer Konfiguration: { groups, primary, template, config } | nil (Baum oder Punkte nicht lesbar – dann bleibt
-- der gemerkte Stand, statt ihn mit 0 / 0 / 0 zu überschreiben). Vorlage: zuerst die zuletzt übernommene, wenn sie
-- noch passt; sonst die erste gleiche.
local function GroupState(c, scope, configID)
    local treeID = configID and Traits.TreeOfConfig(configID)
    if not treeID then return nil end
    local groups, readable = Traits.Groups(configID, treeID)
    if readable == false or type(groups) ~= "table" or #groups == 0 then return nil end
    local state = { groups = {}, primary = Traits.PrimaryTree(groups), config = configID }
    for i, g in ipairs(groups) do state.groups[i] = g.spent end
    local snap = Traits.Snapshot(configID, treeID, true)
    local applied = type(c.applied) == "table" and c.applied[scope]
    if applied and Templates.Same(Templates.Get(scope, applied), snap) then state.template = applied
    else state.template = Templates.Match(scope, snap) end
    return state
end

-- Stand dieses Charakters merken (nur Bestätigtes, nie die Vorschau): je Talentgruppe, dazu die aktive in den alten
-- Feldern groups, primary und template (wie bisher).
function Roster.Save()
    local c = Record(true)
    if not c then return false end
    local scope, active = Templates.ClassScope(), Traits.ActiveSpecGroup()
    local count = math.min(Traits.NumSpecGroups(), 2)
    local specs = type(c.specs) == "table" and c.specs or {}
    for group = 1, 2 do
        if group > count then
            specs[group] = nil
        else
            -- die aktive Gruppe wie bisher über ihre Konfiguration (Rückfall C_ClassTalents.GetActiveConfigID)
            local configID = group == active and Traits.ClassConfigID() or Traits.ConfigIDForGroup(group)
            -- nicht lesbar (Client noch nicht bereit): den gemerkten Stand der Gruppe behalten
            specs[group] = GroupState(c, scope, configID) or specs[group]
        end
    end
    c.specs, c.active = specs, active
    local now = specs[active]
    if now then c.groups, c.primary, c.template = now.groups, now.primary, now.template end
    c.legacy, c.legacyTemplate = {}, {}
    for _, tree in ipairs(Traits.LegacyTrees()) do
        local legacyConfig = Traits.LegacyConfigID(tree.treeID)
        local _, spent = Traits.Currency(legacyConfig, tree.treeID)
        if spent then c.legacy[tree.treeID] = spent end
        if legacyConfig then
            c.legacyTemplate[tree.treeID] = Templates.Match(Templates.LegacyScope(tree.treeID),
                Traits.Snapshot(legacyConfig, tree.treeID, true))
        end
    end
    c.t = time and time() or 0
    return true
end

-- Name einer Talentgruppe: Blizzards eigener (DUAL_SPEC_PRIMARY bzw. DUAL_SPEC_SECONDARY, die Reiter des Talentfensters;
-- Leitlinie 1), ohne ihn der eigene Text.
function Roster.SpecName(group)
    local key = group == 2 and "DUAL_SPEC_SECONDARY" or "DUAL_SPEC_PRIMARY"
    local word = Core.Word and Core.Word(key)
    if type(word) ~= "string" or word == key or word == "" then word = L["ROSTER_SPEC_" .. (group == 2 and 2 or 1)] end
    return word
end

local function Points(groups)
    return type(groups) == "table" and #groups > 0 and table.concat(groups, " / ") or nil
end

-- Talentgruppen einer Zeile (P3-ezTalent-09): { { group, name (nur bei zwei Gruppen), active, talents, template,
-- applied } }. applied ist der Rückfall „zuletzt übernommen“ (ezTalentDB …applied) – nur bei der Gruppe, deren
-- Konfiguration die Übernahme hatte (appliedConfig); fehlt die Angabe (ältere Daten), bei der aktiven Gruppe. Ältere Daten
-- ohne specs: eine Zeile aus groups und template wie bisher.
function Roster.SpecRows(t, scope)
    local out = {}
    local appliedName = type(t.applied) == "table" and scope and t.applied[scope] or nil
    local appliedAt = type(t.appliedConfig) == "table" and scope and tonumber(t.appliedConfig[scope]) or nil
    local specs = type(t.specs) == "table" and next(t.specs) ~= nil and t.specs or nil
    if specs then
        local two = type(specs[2]) == "table"
        for group = 1, 2 do
            local s = specs[group]
            if type(s) == "table" then
                local row = { group = group, active = t.active == group, talents = Points(s.groups), template = s.template }
                if two then row.name = Roster.SpecName(group) end
                local here = appliedAt and appliedAt == tonumber(s.config) or (appliedAt == nil and row.active)
                if not row.template and appliedName and here then row.applied = appliedName end
                out[#out + 1] = row
            end
        end
    elseif Points(t.groups) or t.template or appliedName then
        out[1] = { active = true, talents = Points(t.groups), template = t.template,
            applied = not t.template and appliedName or nil }
    end
    return out
end

-- Zeilen der Übersicht: { { key, isMe, name, class, level, profs, talents, template, specs, legacy } } – talents und
-- template gelten der aktiven Talentgruppe (wie bisher), specs je Gruppe (Roster.SpecRows)
function Roster.List()
    local list = {}
    local mine = ns.db and ns.db.chars or {}
    for _, entry in ipairs(Core.CharacterList()) do
        local c, t = entry.c, mine[entry.key]
        t = type(t) == "table" and t or {}
        local profs = {}
        local known = Core.Professions and Core.Professions.Of and Core.Professions.Of(entry.key)
        for _, p in ipairs(type(known) == "table" and known or {}) do
            if p.name and p.primary ~= false then profs[#profs + 1] = p.name .. (p.rank and (" " .. p.rank) or "") end
        end
        local legacy = {}
        for _, tree in ipairs(Traits.LegacyTrees()) do
            local spent = t.legacy and t.legacy[tree.treeID]
            if spent then
                local name = t.legacyTemplate and t.legacyTemplate[tree.treeID]
                legacy[#legacy + 1] = L["LEGACY_TREE_" .. tree.key] .. " " .. spent .. (name and (" (" .. name .. ")") or "")
            end
        end
        local scope = c.class and Templates.ClassScope(c.class)
        local specs, now = Roster.SpecRows(t, scope), nil
        for _, s in ipairs(specs) do if s.active then now = s end end
        -- ohne lesbare aktive Gruppe (der Client antwortete beim Sichern nicht): die alten Felder wie bisher
        list[#list + 1] = {
            key = entry.key, isMe = entry.isMe, name = Core.CharName(c, entry.key, nil, true), class = c.class,
            level = c.level, profs = profs,
            talents = now and now.talents or Points(t.groups),
            template = now and (now.template or now.applied) or (not now and t.template) or nil,
            specs = specs,
            legacy = legacy,
        }
    end
    return list
end

-- Kopf einer Zeile: „Stufe 60 Krieger“.
function Roster.Head(row)
    return L.ROSTER_LEVEL:format(row.level or "?") .. " "
        .. (Core.ClassName and row.class and Core.ClassName(row.class) or row.class or "?")
end

-- Einzelheiten eines Twinks als Zeilen (Talente samt Vorlage je Talentgruppe, Berufe, Vermächtnis) – für Text und
-- Seitenteil. Mit zwei Talentgruppen je Gruppe eine Zeile mit Blizzards Namen, die aktive gekennzeichnet.
function Roster.Details(row)
    local lines = {}
    for _, s in ipairs(row.specs or {}) do
        local label = L.ROSTER_TALENTS
        if s.name then
            label = L.ROSTER_TALENTS_GROUP:format(s.name .. (s.active and (", " .. L.ROSTER_ACTIVE) or ""))
        end
        local tail = s.template and (" – " .. L.ROSTER_TEMPLATE:format(s.template))
            or s.applied and (" – " .. L.ROSTER_APPLIED:format(s.applied)) or ""
        lines[#lines + 1] = label .. ": " .. (s.talents or L.ROSTER_UNKNOWN) .. tail
    end
    if #lines == 0 then lines[1] = L.ROSTER_TALENTS .. ": " .. L.ROSTER_UNKNOWN end
    lines[#lines + 1] = L.ROSTER_PROFS .. ": " .. (#row.profs > 0 and table.concat(row.profs, ", ") or L.ROSTER_NONE)
    lines[#lines + 1] = L.ROSTER_LEGACY .. ": " .. (#row.legacy > 0 and table.concat(row.legacy, ", ") or L.ROSTER_UNKNOWN)
    return lines
end

-- Mehrzeiliger Text der Übersicht (für den Dialog und den Chat).
function Roster.Text()
    local lines = {}
    for _, row in ipairs(Roster.List()) do
        lines[#lines + 1] = row.name .. " – " .. Roster.Head(row)
        for _, detail in ipairs(Roster.Details(row)) do lines[#lines + 1] = "   " .. detail end
    end
    if #lines == 0 then lines[1] = L.ROSTER_EMPTY end
    return table.concat(lines, "\n")
end

-- Sichtbarer Weg: Reiter „Twinks“ am Talentfenster, Knopf auf der Einstellungsseite und im Seitenteil „Vorlagen“
-- (/eztalent twinks zusätzlich). Öffnet das Seitenteil „Twinks“ am Talentfenster (TL-12); geht das nicht (Reiter
-- abgeschaltet, Fenster lässt sich nicht öffnen, Kampf), wie bisher als Text.
function Roster.Show()
    Roster.Save()
    local UI = ns.UI
    if UI and UI.ShowRoster and UI.ShowRoster() then return true end
    return Roster.ShowText()
end

-- Die Übersicht als Text zum Kopieren (Knopf „Als Text zeigen“ im Seitenteil; Rückfall von Roster.Show).
function Roster.ShowText()
    if Core.TextDialog then
        Core.TextDialog({ title = L.ROSTER_TITLE, hint = L.ROSTER_HINT, text = Roster.Text(), readOnly = true, owner = ADDON })
    else
        for line in Roster.Text():gmatch("[^\n]+") do ns.Print(line) end
    end
    return true
end

local saveSoon = ns.Throttle and ns.Throttle(function() Roster.Save() end, 2) or function() Roster.Save() end

ns.OnReady(function()
    ns.OnLogout(function() Roster.Save() end)
    ns.On("TRAIT_CONFIG_UPDATED", function() saveSoon() end)
    ns.On("ACTIVE_COMBAT_CONFIG_CHANGED", function() saveSoon() end)
    saveSoon()
end)

ns.API.Roster = function()
    local out = {}
    for i, row in ipairs(Roster.List()) do
        out[i] = { key = row.key, talents = row.talents, template = row.template }
    end
    return out
end
