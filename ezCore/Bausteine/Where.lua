local _, ns = ...
local Core = ezCore

--[[
    Fundort auf der Karte zeigen – EIN Weg für alle Module (15.12.2026, ezGear „Ausrüstungsziele“, Teil T2; Leitlinie 2).
    Gebaut nach dem Muster von ezCrafts Where.Show (Rezepte); ezCrafts Where.Show, Where.SetWaypoint, Where.Best und
    Data.PlayerZone leiten seit dem 15.12.2026 hierher weiter (mit ezCrafts Sätzen über opts.texts). Ein Fundort ist ein
    Eintrag wie aus Core.Sources.WhereFrom bzw. Knowledge.RecipeWhere: { name, map (uiMapID), x, y (0–1) }.

      Core.Where.PlayerZone() → Zone des Spielers (uiMapID der Zonenkarte), Karte unter ihm | nil
      Core.Where.Best(liste, zone) → der Eintrag mit Ort, der in der Zone liegt, sonst der erste mit Ort | nil
          (zone: ohne Angabe deine, Core.Where.PlayerZone)
      Core.Where.Show(e, opts) → true, { marked, later } | false, Grund ("noplace" | "nomap" | …)
          Blizzards Weltkarte am Ort (Core.OpenPanel "map"; im Kampf öffnet Blizzard sie nicht – dann gleich nach dem
          Kampf, Core.AfterCombat), auf Wunsch Blizzards Wegpunkt (opts.waypoint; über ezMap, das Titel und Verlauf
          merkt, sonst C_Map.SetUserWaypoint). opts.mns = das Modul (ns), dessen Print die Zeile schreibt; opts.texts
          ersetzt ezCores Sätze (none, ok, map, marked, fail – ein Modul kann so seinen Wortlaut behalten); opts.key = Schlüssel
          des Nachholens nach dem Kampf (Standard "WhereShow")
      Core.Where.SetWaypoint(e) → true | false   nur der Wegpunkt
    Taint (Leitlinie 5): Karte über Blizzards eigenen Weg (Core.OpenPanel), der Wegpunkt über Blizzards C_Map; nichts
    wird in Blizzards Tabellen geschrieben.
]]

local Where = {}
Core.Where = Where

local Num, Plain, Call = Core.Num, Core.Plain, Core.Call

local L = Core.NewLocale({
    WHERE_SHOW_OK = "Weltkarte bei %s (%s) geöffnet.",
    WHERE_SHOW_MAP = "Die Weltkarte bei %s (%s)",
    WHERE_SHOW_MARKED = "Wegpunkt gesetzt.",
    WHERE_SHOW_FAIL = "Die Weltkarte ließ sich nicht öffnen (%s, %s).",
    WHERE_SHOW_NONE = "Für diesen Fundort ist kein Ort bekannt.",
}, {
    WHERE_SHOW_OK = "World map opened at %s (%s).",
    WHERE_SHOW_MAP = "The world map at %s (%s)",
    WHERE_SHOW_MARKED = "Waypoint set.",
    WHERE_SHOW_FAIL = "The world map could not be opened (%s, %s).",
    WHERE_SHOW_NONE = "No location is known for this source.",
})
Where.L = L

function Where.PlayerZone()
    local api = rawget(_G, "C_Map")
    local best = type(api) == "table" and Num(Plain(Call(api.GetBestMapForUnit, "player"))) or nil
    if not best then return nil end
    local M = Core.Map
    local zone = type(M) == "table" and type(M.Parent) == "function" and Num((Call(M.Parent, best, "Zone"))) or nil
    return zone or best, best
end

local function Placed(e) return type(e) == "table" and Num(e.map) and Num(e.x) and Num(e.y) and true or false end

function Where.Best(list, zone)
    zone = Num(zone) or Where.PlayerZone()
    local first
    for _, e in ipairs(type(list) == "table" and list or {}) do
        if Placed(e) then
            if zone and e.map == zone then return e end
            first = first or e
        end
    end
    return first
end

function Where.SetWaypoint(e)
    if not Placed(e) then return false end
    local api = Core.API and Core.API("ezMap")
    if type(api) == "table" and type(api.SetWaypoint) == "function" then
        local ok, done = pcall(api.SetWaypoint, e.map, e.x, e.y, e.name)
        return ok and done == true
    end
    local M = rawget(_G, "C_Map")
    if type(M) ~= "table" or type(M.SetUserWaypoint) ~= "function" then return false end
    if type(M.CanSetUserWaypointOnMap) == "function" and not Call(M.CanSetUserWaypointOnMap, e.map) then return false end
    local point
    local P = rawget(_G, "UiMapPoint")
    if type(P) == "table" and type(P.CreateFromCoordinates) == "function" then
        point = Call(P.CreateFromCoordinates, e.map, e.x, e.y)
    end
    point = point or { uiMapID = e.map, position = { x = e.x, y = e.y } }
    local ok, wasSet = pcall(M.SetUserWaypoint, point)
    return ok and wasSet ~= false
end

local function Say(mns, text)
    if type(mns) == "table" and type(mns.Print) == "function" then mns.Print(text) else Core.Print(Core.TITLE, text) end
end

function Where.Show(e, opts)
    opts = type(opts) == "table" and opts or {}
    local texts = type(opts.texts) == "table" and opts.texts or {}
    local function T(key, fallback) return texts[key] or fallback end
    if not Placed(e) then
        Say(opts.mns, T("none", L.WHERE_SHOW_NONE))
        return false, "noplace"
    end
    local zone = Core.MapName(e.map) or "?"
    local name = e.name or "?"
    local opened, why
    if Core.InCombat() then
        why = "combat"
        Core.AfterCombat(function() Core.OpenPanel("map", e.map, true) end, opts.key or "WhereShow", opts.owner)
    else
        opened, why = Core.OpenPanel("map", e.map, true)
    end
    if not opened and why ~= "combat" then
        Say(opts.mns, T("fail", L.WHERE_SHOW_FAIL):format(name, zone))
        return false, why or "nomap"
    end
    local marked = opts.waypoint and Where.SetWaypoint(e) or false
    if why == "combat" then
        Core.CombatNotice(opts.mns, T("map", L.WHERE_SHOW_MAP):format(name, zone), "later")
        if marked then Say(opts.mns, T("marked", L.WHERE_SHOW_MARKED)) end
    else
        local text = T("ok", L.WHERE_SHOW_OK):format(name, zone)
        if marked then text = text .. " " .. T("marked", L.WHERE_SHOW_MARKED) end
        Say(opts.mns, text)
    end
    return true, { marked = marked, later = why == "combat" or nil }
end
