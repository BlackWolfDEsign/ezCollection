local _, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Flug-Halt der Leveling-Route (Spieltest vom 24.12.2026 im Dämmerwald: der letzte Schritt lag in einer anderen Zone,
    1214 Yards zu Fuß; Entscheidung des Nutzers „Ja, Flug-Halt (Empfohlen)“). Liegt ein Schritt in einer anderen Zone,
    rechnet die Route nach der Reihenfolge, ob Fliegen schneller ist: zu Fuß zum nächsten entdeckten Flugpunkt, die
    Flugzeit, vom Landeplatz zu Fuß weiter. Spart das mindestens LR.FLIGHT_SAVE Sekunden, steht davor ein Halt
    „Fliegen von A nach B“ am Flugmeister; die Strecke danach rechnet ab dem Landeplatz (LR.Exit).

    Quellen (Leitlinie 11):
      Flugpunkte, Lage, Strecken  Client-Tabellen (Core.ClientData.TaxiNodes, Core.Route.FlightPath; nur Punkte deiner
                                  Fraktion)
      entdeckt                    Blizzards Weltkarte (Core.Route.DiscoveredFlightNodes: C_TaxiMap.GetTaxiNodesForMap
                                  der Karte und ihres Kontinents) – ein Punkt ohne Antwort zählt nicht
      Flugzeit                    gemessen bei dir (Core.Flights.Time), sonst geschätzt aus der Länge der Strecke und
                                  deinen gemessenen Flügen (Core.Flights.Estimate). Ohne gemessenen Flug schätzt ezCore
                                  nichts – dann kein Halt, nur ein Hinweis am Schritt („ohne Messung Fußweg mit Hinweis“).

    Regeln:
      - nur der erste feste Schritt in einer anderen Zone desselben Kontinents, ein Flug je Route; danach geht die Route
        wie gerechnet weiter (die Schritte dort stehen schon zusammen am Ende, LR.WayTiers Stufe 4)
      - Abflug und Ziel verschieden, beide entdeckt und mit Strecke laut Tabelle
      - Zeit = Weg / LR.SPEED + Flugzeit + LR.FLIGHT_OVERHEAD (Ansprechen, Start, Landung; Vermutung)
      - Schalter routeFlight (ab Werk an, Unterseite „Feinheiten“), Halt per Klick überspringbar wie Händler und Lehrer
      - Erledigt ist der Halt, sobald du fliegst (LevelRoute.lua, LR.DropFlights: Abheben, Ortswechsel auf dem Flug,
        spätestens nach der Landung); mit „Route automatisch berechnen“ rechnet die Route nach der Landung neu.
      - Die Ersparnis zählt vor den Rundgängen (LR.Tours); der Tooltip kann darum leicht von der Summe der Route abweichen.
      - Offen: ezMaps Linie geht vom Flugmeister gerade zum Ziel, der Landeplatz ist kein eigener Punkt der Linie.

      LR.FlightPlan(from, target, zone) → Plan { fromNode, toNode, walk, fly, flight, src, flights, landing } oder nil, Grund
      LR.AddFlight(steps, from, ctx)    → true, Halt | false, Grund
]]

local LR = ns.LevelRoute

LR.FLIGHT_SAVE = 60         -- Sekunden: so viel muss Fliegen gegenüber dem Fußweg mindestens sparen
LR.FLIGHT_OVERHEAD = 20     -- Sekunden für Ansprechen, Start und Landung (Vermutung)

local Num = Core.Num

local function R() return Core.Route end

local function Faction()
    local fn = rawget(_G, "UnitFactionGroup")
    local f = type(fn) == "function" and Core.Plain((Core.Call(fn, "player"))) or nil
    return (f == "Alliance" or f == "Horde") and f or nil
end

-- Lage eines Flugpunkts: Welt laut Tabelle, dazu die Karte, auf der er liegt (Blizzards Weltkarte über Map.FromWorld
-- wie ezMaps Flugpunkte und ezCores Dungeoneingänge; Review vom 24.12.2026 – vorher immer die Zone des Schritts, ein
-- Flugpunkt in der Nachbarzone lag dann außerhalb der Karte), ersatzweise die Karte map über ihre Ecken
local function NodePlace(node, map)
    local M = Core.Map
    local at, x, y
    if M and type(M.FromWorld) == "function" then at, x, y = M.FromWorld(node.continent, node.x, node.y) end
    if not (at and x and y) and M and type(M.PosFromCorners) == "function" and map then
        at, x, y = map, M.PosFromCorners(map, node.continent, node.x, node.y)
    end
    if not (x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1) then x, y = nil, nil end
    return { map = at or map, x = x, y = y, continent = node.continent, wx = node.x, wy = node.y, node = node.id }
end

-- Name eines Flugpunkts: Blizzards Weltkarte (bei der letzten Abfrage gemerkt), sonst ezCores Texte (beim Fliegen
-- gemerkt, Core.DB.Text "taxi" wie ezMaps Flights.NodeLabel), sonst „#ID“
LR.flightNames = {}
local function NodeName(id)
    local name = LR.flightNames[id]
    if type(name) == "string" and name ~= "" then return name end
    local DB = Core.DB
    name = DB and type(DB.Text) == "function" and Core.Plain((DB.Text("taxi", id))) or nil
    if type(name) == "string" and name ~= "" then return name end
    return "#" .. tostring(id)
end
LR.FlightNodeName = NodeName

-- Nächster entdeckter Flugpunkt zur Weltlage p (gleicher Kontinent, deine Fraktion) → Knoten, Yards
local function Nearest(nodes, known, p)
    local best, bestD
    local WD = R().WorldDistance
    for _, node in ipairs(nodes) do
        if known[node.id] == true then
            local d = WD(p, { continent = node.continent, wx = node.x, wy = node.y })
            if d < math.huge and (not bestD or d < bestD) then best, bestD = node, d end
        end
    end
    return best, bestD
end

-- Flugzeit von from nach to: gemessen, sonst geschätzt → Sekunden, Quelle ("own" | "estimate"), Zahl der Flüge | nil
local function FlightTime(from, to, hops)
    local F = Core.Flights
    if type(F) ~= "table" then return nil end
    if type(F.Time) == "function" then
        local way = F.Time(from, to)
        local sec = type(way) == "table" and Num(way.sec)
        if sec and sec > 0 then return sec, "own", 1 end
    end
    if type(F.Estimate) == "function" then
        local est = F.Estimate(from, to, hops)
        local sec = type(est) == "table" and Num(est.sec)
        if sec and sec > 0 then return sec, "estimate", Num(est.flights) or 0 end
    end
    return nil
end

function LR.FlightPlan(from, target, zone)
    local Route = R()
    local CD = Core.ClientData
    if not (Route and type(Route.DiscoveredFlightNodes) == "function" and type(Route.FlightPath) == "function"
        and CD and type(CD.TaxiNodes) == "function") then return nil, "nocore" end
    local start, goal = LR.Exit(from), LR.Spot(target)
    if not (start and goal and Route.World(start) and Route.World(goal)) then return nil, "position" end
    if start.continent ~= goal.continent then return nil, "continent" end
    local faction = Faction()
    local nodes = CD.TaxiNodes(start.continent, faction)
    if #nodes == 0 then return nil, "nonodes" end
    local known, answers, names = Route.DiscoveredFlightNodes(zone)
    local more, more2, names2 = Route.DiscoveredFlightNodes(LR.StepZone(target))
    answers = answers + (more2 or 0)
    for id, v in pairs(more) do if known[id] ~= true then known[id] = v end end
    for id, n in pairs(names or {}) do LR.flightNames[id] = n end
    for id, n in pairs(names2 or {}) do LR.flightNames[id] = n end
    if answers == 0 and next(known) == nil then return nil, "noanswer" end
    local fromNode, toStart = Nearest(nodes, known, start)
    local toNode, toGoal = Nearest(nodes, known, goal)
    if not (fromNode and toNode) then return nil, "unknown" end
    if fromNode.id == toNode.id then return nil, "same" end
    local path = Route.FlightPath(fromNode.id, toNode.id, faction)
    if not path then return nil, "nopath" end
    local hops = {}
    for k = 2, #path.nodes - 1 do hops[#hops + 1] = path.nodes[k] end
    local landing = NodePlace(toNode, LR.StepZone(target))
    local walk = LR.LegDist(from, target) / LR.SPEED
    local after = LR.LegDist({ continent = landing.continent, wx = landing.wx, wy = landing.wy }, target)
    local plan = { fromNode = fromNode, toNode = toNode, hops = hops, landing = landing, walk = walk,
        toStart = toStart, toGoal = toGoal }
    -- Fußwege zum und vom Flugmeister samt Zuschlag: ohne sie kann kein Flug schneller sein (auch nicht der Hinweis)
    plan.ground = (toStart + after) / LR.SPEED + LR.FLIGHT_OVERHEAD
    local sec, src, flights = FlightTime(fromNode.id, toNode.id, hops)
    if not sec then return plan, "notime" end
    plan.flight, plan.src, plan.flights = sec, src, flights
    plan.fly = plan.ground + sec
    return plan
end

function LR.AddFlight(steps, from, ctx)
    if not ns.Enabled("routeFlight") or type(ctx) ~= "table" or not ctx.zone then return false, "off" end
    for _, s in ipairs(steps) do if s.kind == "flight" then return false, "done" end end
    local at
    for k, s in ipairs(steps) do
        local z = LR.StepZone(s)
        if not s.optional and z and z ~= ctx.zone then
            at = k
            break
        end
    end
    if not at then return false, "nofar" end
    local target = steps[at]
    -- Ausgang: der letzte feste Schritt davor; optionale Halte schon in der fernen Zone direkt davor (Händler, Lehrer)
    -- kommen hinter den Flug (Review vom 24.12.2026 – sonst rechnete der Flug ab einem solchen Halt und fiel weg)
    local base = at
    for k = at - 1, 1, -1 do
        local s = steps[k]
        if not s.optional then break end
        if LR.StepZone(s) ~= LR.StepZone(target) then break end
        base = k
    end
    local prev = base > 1 and steps[base - 1] or from
    local plan, why = LR.FlightPlan(prev, target, LR.StepZone(prev) or ctx.zone)
    if not plan then return false, why end
    if not plan.fly then
        -- ohne Flugzeit: kein Halt, ein Hinweis am Schritt (Entscheidung vom 24.12.2026) – nur, wenn schon die Fußwege
        -- zum und vom Flugmeister genug sparen (sonst wäre „Vielleicht schneller“ falsch; Review vom 24.12.2026)
        if plan.walk - plan.ground >= LR.FLIGHT_SAVE then
            target.flightHint = { from = plan.fromNode.id, to = plan.toNode.id }
        end
        return false, why
    end
    if plan.walk - plan.fly < LR.FLIGHT_SAVE then return false, "slower" end
    local halt = NodePlace(plan.fromNode, LR.StepZone(prev) or ctx.zone)
    if not (halt.x and halt.y) then return false, "position" end
    halt.kind, halt.name, halt.to = "flight", NodeName(plan.fromNode.id), NodeName(plan.toNode.id)
    halt.landing, halt.work, halt.src = plan.landing, plan.flight + LR.FLIGHT_OVERHEAD, "tables"
    halt.walkSec, halt.flySec, halt.flightSec, halt.flightSrc, halt.flights = plan.walk, plan.fly, plan.flight,
        plan.src, plan.flights
    halt.zone = LR.StepZone(prev) or ctx.zone
    table.insert(steps, base, halt)
    -- optionale Halte, die jetzt hinter dem Flug stehen: eingeplant waren sie am Fußweg; ab dem Landeplatz nur, solange
    -- ihr Umweg dort noch in die Grenze passt, sonst fallen sie weg (Gegenprüfung vom 24.12.2026 – ein Händler kurz
    -- hinter der Zonengrenze läge nach dem Flug weit zurück); die nächste Rechnung plant neu
    local limit = LR.HaltLimit and LR.HaltLimit(ctx.detour) or 0
    for k = base + (at - base), base + 1, -1 do
        local s = steps[k]
        if s and s.optional and s ~= target then
            local d = LR.HaltDetour and LR.HaltDetour(plan.landing, s, target) or math.huge
            if not (d <= limit) then table.remove(steps, k) end
        end
    end
    return true, halt
end

-- Zeilen des Tooltips: Flug-Halt und Hinweis am Schritt danach
function LR.FlightLines(s)
    local lines = {}
    if s.kind == "flight" then
        local minutes = function(sec) return Core.Duration(math.floor((Num(sec) or 0) + 0.5)) end
        lines[#lines + 1] = L.ROUTE_TIP_FLIGHT:format(minutes((s.walkSec or 0) - (s.flySec or 0)), minutes(s.walkSec),
            minutes(s.flySec))
        lines[#lines + 1] = s.flightSrc == "own" and L.ROUTE_TIP_FLIGHT_OWN:format(minutes(s.flightSec))
            or L.ROUTE_TIP_FLIGHT_EST:format(minutes(s.flightSec), Num(s.flights) or 0)
    elseif s.flightHint then
        lines[#lines + 1] = L.ROUTE_TIP_FLIGHT_HINT:format(NodeName(s.flightHint.from), NodeName(s.flightHint.to))
    end
    return lines
end
