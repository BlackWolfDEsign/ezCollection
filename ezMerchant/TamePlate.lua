local ADDON, ns = ...
local Core = ezCore

--[[
    Zähm-Pfeil an der Namensplakette eines Wildtiers (21.12.2026, Rest der Zähm-Empfehlung, Auftrag des Nutzers „setz den
    offenen rest noch um“): derselbe Pfeil wie im Tooltip (Core.Tame.Verdict) – grün stärker als dein Begleiter, orange
    nach unten schwächer, gelb erst ab deiner Stufe; ohne Bewertung nichts. Nur für Jäger, Schalter tamePlate (ab Werk an).

    Leitlinie 1 und 5 (wie ezCombat/PlateDots.lua): ein eigener, für die Maus durchlässiger Rahmen als Kind von Blizzards
    Plakette (C_NamePlate.GetNamePlateForUnit ohne includeForbidden: nie eine verbotene Plakette), nichts an Blizzards
    Plakette wird geschrieben oder gehookt; der eigene Rahmen zeigt und verbirgt nur sich selbst. Gemerkt wird je Plakette in
    einer eigenen schwachen Tabelle. Leitlinie 9: Läuft ein Namensplaketten-Addon (ezCore-Merkmal plateAuras: Kui
    Nameplates, Plater), bleibt der Pfeil aus – deren Plaketten ersetzen Blizzards.
    Bild: dieselben Pfeile wie im Tooltip aus ezCore – grün Blizzards Atlas bags-greenarrow (Core.ARROW_ATLAS), schwächer
    Blizzards Pfeil nach unten (Core.ARROW_DOWN_FILE) in ezCores Orange (Core.GLOW_COLORS.orange), gelb Blizzards gelber
    Pfeil (Core.ARROW_YELLOW_FILE).
]]

local P = {}
ns.TamePlate = P

P.SIZE = 14
local marks = setmetatable({}, { __mode = "k" })   -- [Blizzards Plakette] = eigener Rahmen

local function CT() return Core.Tame end

function P.Held()
    local who = ns.OtherFor and ns.OtherFor("plateAuras")
    return who ~= nil and who ~= false
end

function P.Wanted()
    return ns.Tame and ns.Tame.Hunter() and ns.Enabled("tamePlate") and CT() ~= nil and not P.Held()
end

local function Plate(unit)
    local api = rawget(_G, "C_NamePlate")
    local fn = type(api) == "table" and api.GetNamePlateForUnit
    if type(fn) ~= "function" or ns.IsSecret(unit) then return nil end
    local ok, plate = pcall(fn, unit)
    if not ok or ns.IsSecret(plate) or type(plate) ~= "table" then return nil end
    if type(plate.IsForbidden) == "function" then
        local okF, forbidden = pcall(plate.IsForbidden, plate)
        if not okF or forbidden ~= false then return nil end
    end
    return plate
end

local function Mark(plate)
    local f = marks[plate]
    if f then return f end
    f = CreateFrame("Frame", nil, plate)
    f:SetSize(P.SIZE, P.SIZE)
    f:SetPoint("RIGHT", plate, "LEFT", 2, 0)
    if f.EnableMouse then f:EnableMouse(false) end
    f.tex = f:CreateTexture(nil, "OVERLAY")
    f.tex:SetAllPoints(f)
    marks[plate] = f
    return f
end

-- Pfeil einer Art auf den Rahmen (green | down | yellow) – Dateien und Farbe aus ezCore (wie Core.ArrowIcon)
function P.Paint(f, kind)
    local tex = f.tex
    tex:SetVertexColor(1, 1, 1)
    if kind == "down" then
        tex:SetTexture(Core.ARROW_DOWN_FILE)
        local c = type(Core.GLOW_COLORS) == "table" and Core.GLOW_COLORS.orange or nil
        if c then tex:SetVertexColor(c.r, c.g, c.b) end
    elseif kind == "yellow" then
        tex:SetTexture(Core.ARROW_YELLOW_FILE)
    elseif Core.AtlasExists(Core.ARROW_ATLAS) then
        tex:SetAtlas(Core.ARROW_ATLAS)
    else
        tex:SetTexture(Core.ARROW_FILE)
    end
    if kind ~= "green" or not Core.AtlasExists(Core.ARROW_ATLAS) then tex:SetTexCoord(0, 1, 0, 1) end   -- nach einem Atlas
    f.kind = kind
end

function P.Update(unit)
    local plate = Plate(unit)
    if not plate then return nil end
    local kind
    if P.Wanted() then
        local info = CT().Unit(unit)
        if info and not info.own and not info.pet then
            local v = CT().Verdict(info)
            kind = v and v.kind or nil
        end
    end
    local f = marks[plate]
    if not kind then
        if f then f:Hide() end
        return nil
    end
    f = Mark(plate)
    P.Paint(f, kind)
    f:Show()
    return kind
end

function P.Remove(unit)
    local plate = Plate(unit)
    local f = plate and marks[plate]
    if f then f:Hide() end
end

-- Alle sichtbaren Plaketten neu (Begleiter gewechselt, Stufe, neue Messung, Schalter)
function P.RefreshAll()
    local api = rawget(_G, "C_NamePlate")
    local fn = type(api) == "table" and api.GetNamePlates
    if type(fn) ~= "function" then return end
    local ok, list = pcall(fn)
    if not ok or ns.IsSecret(list) or type(list) ~= "table" then return end
    for _, plate in ipairs(list) do
        local unit = not ns.IsSecret(plate) and type(plate) == "table" and plate.namePlateUnitToken or nil
        if type(unit) == "string" and not ns.IsSecret(unit) then
            Core.Try(ADDON, "TamePlate", P.Update, unit)
        elseif marks[plate] then
            marks[plate]:Hide()
        end
    end
end

local refreshSoon = ns.Throttle(function() P.RefreshAll() end, 0.5)
ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit) Core.Try(ADDON, "TamePlate", P.Update, unit) end)
ns.On("NAME_PLATE_UNIT_REMOVED", function(_, unit) Core.Try(ADDON, "TamePlate", P.Remove, unit) end)
ns.OnUnit("UNIT_PET", "player", function() refreshSoon() end)
ns.On("PLAYER_LEVEL_UP", function() refreshSoon() end)
Core.Listen("TAME_CHANGED", function() refreshSoon() end, ADDON)
Core.Listen("PET_STRENGTH_CHANGED", function() refreshSoon() end, ADDON)
ns.OnSettingChanged(function(key) if key == "tamePlate" then refreshSoon() end end)
