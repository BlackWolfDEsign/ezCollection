local _, ns = ...
local Core = ezCore
local L = ns.L

--[[
    Zähmbare Tiere auf der Weltkarte (21.12.2026, Rest der Zähm-Empfehlung, Auftrag des Nutzers „setz den offenen rest noch
    um“): ein Punkt je bekanntem Tier an seinem Fundort – bei dir gesehen bzw. laut Questie (Core.Tame.Known, ezCore) –,
    mit dem Symbol seiner Familie; Tooltip mit Name, Familie, Stufe, Pfeil (stärker oder schwächer als dein Begleiter,
    Core.Tame.Verdict) und Quelle, Klick setzt Blizzards Markierung. Nur für Jäger (für andere steht der Haken nicht im
    Baum), Schalter tamePins unter „Entdecken“ (ab Werk an: Nachschlage-Wissen; seltene Tiere liefert ezCore nur mit
    Entdecker-Wissen, Leitlinie 11). Punkteschicht über ezCores Core.MapPins (Anbieter „ezMap.tame“).
]]

local TP = {}
ns.TamePins = TP

TP.PROVIDER = "ezMap.tame"
TP.PIN_SIZE = 16

local function Pins()
    local P = Core.MapPins
    if type(P) == "table" and type(P.AddProvider) == "function" then return P end
    return nil
end

function TP.Hunter() return Core.PlayerClass() == "HUNTER" end
function TP.Wanted() return TP.Hunter() and ns.Enabled("tamePins") and Core.Tame ~= nil end

local function Zone(map)
    local name = ns.Num(map) and Core.MapName and Core.MapName(map) or nil
    return type(name) == "string" and not name:find("^#") and name or nil
end

-- Punkte der Karte mapID (Zone; eigene Orte liegen unter der Speicherkarte, Questies unter der Zone)
function TP.Points(mapID)
    mapID = ns.Num(mapID)
    local T = Core.Tame
    if not (mapID and T and TP.Wanted()) then return {} end
    local info = Core.Map and Core.Map.Info and Core.Map.Info(mapID)
    local mapType = type(info) == "table" and ns.Num(info.mapType) or nil
    if not (mapType and mapType >= 3) then return {} end
    local Keys = Core.DB and Core.DB.Keys
    local store = Keys and Keys.MapOf and Keys.MapOf(mapID) or mapID
    local out = {}
    local known = T.Known()
    for _, family in ipairs(known.order or {}) do
        for _, e in ipairs(known[family] or {}) do
            local spot, source
            for _, p in ipairs(e.places or {}) do
                local m = ns.Num(p.map)
                if (m == store or m == mapID) and ns.Num(p.x) and ns.Num(p.y)
                    and (not spot or (ns.Num(p.cnt) or 0) > (ns.Num(spot.cnt) or 0)) then
                    spot, source = p, "own"
                end
            end
            local q = e.questie
            if not spot and type(q) == "table" and (ns.Num(q.map) == mapID or ns.Num(q.map) == store)
                and ns.Num(q.x) and ns.Num(q.y) then
                spot, source = q, "questie"
            end
            if spot then
                out[#out + 1] = { x = spot.x, y = spot.y, map = ns.Num(spot.map) or store, size = TP.PIN_SIZE,
                    texture = T.FamilyIcon(family), tame = { entry = e, source = source } }
            end
        end
    end
    return out
end

local function LevelText(e)
    local lo, hi = ns.Num(e.lo), ns.Num(e.hi)
    local q = type(e.questie) == "table" and e.questie or nil
    local questie = false
    if not lo and q then lo, hi, questie = ns.Num(q.lo), ns.Num(q.hi), true end
    if not lo then return nil end
    hi = hi or lo
    local text = lo == hi and L.TAMEPIN_LEVEL:format(lo) or L.TAMEPIN_LEVELS:format(lo, hi)
    return questie and L.TAMEPIN_QUESTIE:format(text) or text
end

function TP.PinTooltip(tip, point)
    local t = type(point) == "table" and point.tame
    local e = t and t.entry
    if not e then return end
    local T = Core.Tame
    Core.TipTitle(tip, type(e.name) == "string" and e.name or ("#" .. tostring(e.npc)))
    local family = T.FamilyName(e.family)
    local level = LevelText(e)
    Core.TipLine(tip, level and (family .. " · " .. level) or family, "highlight")
    local v = T.Verdict(e)
    if v then
        local arrow = v.kind and (Core.ArrowIcon(v.kind) .. " ") or ""
        for i, r in ipairs(T.Lines(v)) do
            Core.TipLine(tip, (i == 1 and arrow or "") .. r[1], r[2], true)
        end
    end
    Core.TipLine(tip, t.source == "questie" and L.TAMEPIN_SRC_QUESTIE or (e.source == "ship" and L.TAMEPIN_SRC_SHIP)
        or L.TAMEPIN_SRC_OWN, "hint", true)
    Core.TipClick(tip, L.TAMEPIN_HINT)
end

function TP.PinClick(point, button)
    local e = type(point) == "table" and point.tame and point.tame.entry
    if not e or button == "RightButton" then return false end
    return ns.Way.Set(point.map, point.x, point.y, type(e.name) == "string" and e.name or nil, true)
end

function TP.Init()
    local P = Pins()
    if not P then return false end
    P.AddProvider(TP.PROVIDER, {
        owner = "ezMap",
        order = 46,
        punkte = TP.Points,
        sichtbar = function() return TP.Wanted() end,
        tooltip = TP.PinTooltip,
        klick = TP.PinClick,
    })
    return true
end

local refreshPins = ns.Throttle(function()
    local P = Pins()
    local R = ns.Rares
    if P and TP.Wanted() and R and R.WorldMapShown and R.WorldMapShown() then P.Refresh() end
end, 1)

ns.Tree.Add("discover", { key = "tamePins", hidden = function() return not TP.Hunter() end })
ns.OnReady(function() ns.Try("TamePins", TP.Init) end)
Core.Listen("TAME_CHANGED", function() refreshPins() end, "ezMap")
Core.Listen("PET_STRENGTH_CHANGED", function() refreshPins() end, "ezMap")
ns.OnSettingChanged(function(key)
    local P = Pins()
    if key == "tamePins" and P then P.Refresh() end
end)
