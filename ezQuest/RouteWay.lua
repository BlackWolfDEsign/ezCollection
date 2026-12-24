local _, ns = ...
local Core = ezCore

--[[
    Leveling-Route nach „Quests je Weg“ und Pfeil zu Blizzards blauen Flächen (Wunsch des Nutzers vom 05.12.2026,
    wörtlich „Quest annehmen / abgeben muss ezQuest Route (nach x Sekunden) aktualisieren, das mit den blauen Bereichen
    klappt, doch sollte der Pfeil immer in den Mittelpunkt des blauen Bereiches zeigen --> immer die kürzeste Route mit
    größter anzahl an quests? korrekt oder bessere Möglichkeit?“; Entscheidungen vom 05.12.2026 im ROADMAP-Index: Pfeil
    „Nächster Rand, innen Mitte (Empfohlen)“, Route „Quests je Weg > kürzeste Strecke“, dazu wörtlich „ggf. braucht die
    größe der fläche zu den andern flächen der quest eine "ratio", andererseits muss auch berücksichtigt werden ob eine
    fläche auf der route liegt, es muss abgewogen werden“).

    Vorbild: die Wegpunkt-Optimierung von Navis (mehrere Ziele, Reihenfolge frei) – erst eine Reihenfolge durch Einfügen
    an der günstigsten Stelle (LR.Insertion, die fernste Station zuerst), dann 2-opt (ezCores Route.TwoOpt). Eine
    Navi-Rundreise sucht nur die kürzeste Strecke; die Route bewertet dazu den Gewinn unterwegs.

    Bewertung (LevelRoute.lua, Walk; kleiner ist besser):
        Kosten        = Σ über die Halte k: Gewinn_k × Ankunft_k  (+ LR.GREY_PENALTY je Quest, die bis zur Abgabe grau würde)
        Ankunft_k     = Σ bis k: Weg / LR.SPEED + Arbeit
        Gewinn_Abgabe = Zahl der dort abgegebenen Quests × Gewicht (LR.Weight: Farbe laut Client, allein; Folgequest
                        LR.NEXT_BONUS, Zeitlimit LR.TIMED_BONUS)
        Gewinn_Ziel   = LR.OBJ_GAIN × Zahl der offenen Teilziele dort × Gewicht
    Warum das „Quests je Weg“ ist: Bei zwei Halten hintereinander (Wege davor und danach gleich) kommt der mit mehr Gewinn
    je Zeit zuerst – dann sinken die Kosten (Smiths Regel der Reihenfolgeplanung). Die beste Reihenfolge steht also nach
    Gewinn je Weg geordnet; die kürzeste Strecke (Summe der Wege, die Navi-Rundreise) ist der Anfang und entscheidet bei
    gleichem Gewinn. Die bisherige Bewertung nach Erfahrung je Zeit (Gewinn der Abgabe = ihre EP, kein Gewinn am Ziel,
    Anfang über den nächsten Nachbarn, kein Mitnehmen) bleibt wählbar: Einstellung „Reihenfolge der Route“
    (routeOrder = "xp"). Dieselbe Regel belohnt jede Abgabe dafür, dass sie früh kommt – auch mit einem Rückweg in die
    Stadt zwischen den Zielen. Seit dem zweiten Spieltest vom 15.12.2026 sammelt die Route darum danach die Abgaben je Ort
    (beide Reihenfolgen, Abschnitt „Abgaben je Ort sammeln“ unten, LR.Collect).

    Weg zu einer blauen Fläche (laut Client, QuestBlobs.lua; Leitlinie 11) – damit eine riesige Fläche nicht „nah“ wirkt:
        Reichweite(p, F) = Rand(p, F) + LR.BLUE_DEPTH × (Mitte(p, F) − Rand(p, F))
    Rand = Weg bis zum nächsten Punkt der Fläche (in ihr 0), Mitte = Weg bis zu ihrer Mitte: die Arbeit beginnt am Rand,
    gesucht wird bis etwa zur halben Tiefe. So zählt der Weg zu einem Ziel ohne Fundorte laut Questie (LR.LegDist).
    Wahl unter den Flächen einer Quest ohne Fundorte laut Questie (LR.PickRegion) – Größe im Verhältnis und Lage am Weg
    abgewogen:
        Umweg(F)  = Reichweite(von, F) + Reichweite(nach, F) − Weg(von, nach)   (von, nach: Nachbarn auf der Route)
        Anteil(F) = Rasterpunkte von F / Rasterpunkte aller Flächen der Quest auf dieser Karte
        Wert(F)   = max(0, Umweg(F)) / Anteil(F) ^ LR.BLUE_RATIO                (kleiner ist besser; Gleichstand: die größere)
    Eine Fläche auf dem Weg (Umweg 0) gewinnt; sonst muss eine Fläche mit einem Viertel der Größe halb so weit vom Weg
    liegen wie die große. Liegt „von“ schon in einer Fläche (du stehst darin), gilt sie ohne Abwägen, und LR.Tours wählt
    für einen Schritt, in dessen Fläche du stehst, keine andere (Review vom 05.12.2026: sonst sprangen Ort, Markierung
    und Pfeil beim Neurechnen nach einem Teilziel in eine Fläche am Weg zur Abgabe). Mit Fundorten laut Questie wählt
    LR.PickArea wie bisher (Spawn-Punkte und Wartezeit).

    Mitnehmen (LR.Pickup): Liegt ein späterer Halt auf dem Weg – sein Umweg an einer früheren Stelle höchstens LR.PICKUP
    Yards und dort mindestens LR.PICKUP_GAIN Yards kleiner als an seiner geplanten Stelle –, kommt er an die früheste
    solche Stelle mit dem kleinsten Umweg. Der Vorrang bleibt (kein Ziel nach seiner Abgabe), zurückgestellte Quests
    (LR.Held: later) bleiben, wo sie sind, und keine Quest wird dadurch grau. Gezählt wird der Weg, nicht die Arbeit dort
    („Quests je Weg“): wer vorbeikommt, erledigt es, statt später noch einmal hinzulaufen. Der Tooltip nennt es.

    Pfeil auf der Minikarte (LR.ArrowSpot; gezeichnet von ezMap): Hat der nächste Schritt eine blaue Fläche, zeigt er
    außerhalb auf ihren nächsten Punkt (den Randpunkt des Rasters, eine halbe Rasterweite zu dir hin – er wandert mit dir)
    und in ihr auf ihre Mitte (QuestBlobs.Regions: der Rasterpunkt nahe ihrem Mittel, immer in der Fläche). Die Fläche
    eines Ziels mit Nestern laut Questie fragt ezQuest erst für den Pfeil ab, nur um die Nester herum (QuestBlobs.Flood),
    einmal je Schritt und Rechnung bzw. nach einem erfüllten Teilziel – nicht in Scheiben, sondern in einem Bild, daher
    höchstens LR.FLOOD_MAX Abfragen je Karte; ist die Fläche größer, zeigt der Pfeil auf das Nest. Ort des Schritts in
    Liste und Linie bleibt die Mitte bzw. das Nest (sonst wanderte er mit jeder Neurechnung; Review vom 03.12.2026); die
    Markierung läuft die Nester wie bisher ab. Gesprungen (Aufleuchten) ist der Pfeil nur beim Wechsel von Rand zu Mitte
    bzw. zu einem anderen Schritt, nicht beim Mitwandern.

    Annahmeorte von Quests, die noch nicht im Log stehen, plant die Route nicht ein (offen in docs/roadmap/ezQuest.md;
    der Prüfschritt „route“ fragt, ob der Client sie nennt: C_QuestLine.GetAvailableQuestLines).

    Schätzwerte (Vermutungen, im Spiel zu prüfen): LR.OBJ_GAIN, LR.BLUE_DEPTH, LR.BLUE_RATIO, LR.PICKUP, LR.PICKUP_GAIN,
    LR.FLOOD_MAX.
    Rechenaufwand: Anfang n Einfügungen zu je O(n) Abständen (n ≤ LR.MAX_STATIONS), Mitnehmen O(n²) Abstände; Flächen
    zählen nur über ihre Randpunkte; die Routenrechnung zählt mit tick für die Rechnung in Scheiben. Außerhalb davon
    läuft nur die Suche der Fläche für den Pfeil (LR.AreaRegions, in einem Bild, durch LR.FLOOD_MAX begrenzt).
]]

local LR = ns.LevelRoute

LR.OBJ_GAIN = 0.25      -- Gewinn je offenem Teilziel im Verhältnis zur Abgabe einer Quest (Vermutung)
LR.BLUE_DEPTH = 0.5     -- Anteil des Wegs vom Rand zur Mitte einer blauen Fläche, der zum Weg dorthin zählt (Vermutung)
LR.BLUE_RATIO = 0.5     -- Hochzahl des Größenanteils bei der Wahl unter den Flächen einer Quest (Vermutung)
LR.PICKUP = 80          -- Yards: so viel Umweg darf ein Halt haben, den die Route unterwegs mitnimmt (Vermutung)
LR.PICKUP_GAIN = 50     -- Yards: so viel Weg muss das Mitnehmen gegenüber der geplanten Stelle mindestens sparen
LR.FLOOD_MAX = 600      -- höchstens so viele Abfragen je Karte, wenn der Pfeil eine Fläche um Nester sucht (ein Viertel
                        -- des Rasters; größere Flächen: Pfeil zum Nest; Vermutung)

local function R() return Core.Route end
local function WD(a, b) return R().WorldDistance(a, b) end

local function World(p)
    local Route = R()
    return Route and Route.World(p) or false
end

local function Grid()
    return ns.Blobs and ns.Blobs.GRID or 48
end

---------------------------------------------------------------------------
-- Blaue Flächen: Rand, Mitte, Reichweite, Wahl
---------------------------------------------------------------------------

-- Zusatzwissen einer Fläche, einmal angelegt: Nachschlage-Tabelle der Rasterpunkte (set), Randpunkte (edge: ein Nachbar
-- liegt nicht in der Fläche), Karte, Größe (n Rasterpunkte), Rasterweite in Yards (pitch; nil ohne Weltlage) → Fläche
function LR.RegionInfo(region)
    if type(region) ~= "table" or region.edge then return region end
    local set, edge = {}, {}
    for _, c in ipairs(region.cells or {}) do set[c.i * 1000 + c.j] = c end
    for _, c in ipairs(region.cells or {}) do
        if not (set[(c.i + 1) * 1000 + c.j] and set[(c.i - 1) * 1000 + c.j] and set[c.i * 1000 + c.j + 1]
            and set[c.i * 1000 + c.j - 1]) then
            edge[#edge + 1] = c
        end
    end
    local first = region.cells and region.cells[1]
    region.set, region.edge, region.n = set, edge, #(region.cells or {})
    region.map = first and first.map or nil
    if first and first.wx then
        local nb = { map = first.map, x = first.x + 1 / Grid(), y = first.y }
        if World(nb) then
            local d = WD(first, nb)
            if d < math.huge then region.pitch = d end
        end
    end
    return region
end

-- Liegt p (Ort mit Karte) in der Fläche? Über den Rasterpunkt auf der Karte der Fläche
function LR.InRegion(region, p)
    LR.RegionInfo(region)
    if type(p) ~= "table" or not (region and region.map and p.map) then return false end
    local x, y = p.x, p.y
    if p.map ~= region.map then
        local M = Core.Map
        if not (M and type(M.PosOn) == "function") then return false end
        x, y = M.PosOn(region.map, p.map, p.x, p.y)
    end
    if not (x and y) or x < 0 or x > 1 or y < 0 or y > 1 then return false end
    local i, j = ns.Blobs.GridOf(x, y, Grid())
    return region.set[i * 1000 + j] ~= nil
end

-- Nächster Punkt der Fläche zu p: in ihr p selbst (0 Yards); sonst der nächste Randpunkt des Rasters, um eine halbe
-- Rasterweite zu p hin geschoben (die Fläche endet zwischen zwei Rasterpunkten) → Punkt, Yards (math.huge: nicht
-- erreichbar, etwa ein anderer Kontinent)
function LR.RegionNearest(region, p)
    LR.RegionInfo(region)
    if not (region and region.edge and type(p) == "table") then return nil, math.huge end
    if LR.InRegion(region, p) then return p, 0 end
    local best, bestD
    for _, c in ipairs(region.edge) do
        local d = WD(p, c)
        if d < (bestD or math.huge) then best, bestD = c, d end
    end
    if not best then return nil, math.huge end
    local half = (region.pitch or 0) / 2
    if bestD <= half then return p, 0 end
    local f = half / bestD
    local point = { map = best.map, x = best.x, y = best.y, continent = best.continent,
        wx = best.wx + (p.wx - best.wx) * f, wy = best.wy + (p.wy - best.wy) * f }
    if p.map == best.map and p.x and p.y then
        point.x, point.y = best.x + (p.x - best.x) * f, best.y + (p.y - best.y) * f
    end
    return point, bestD - half
end

-- Reichweite (Kopf der Datei): Rand + LR.BLUE_DEPTH × (Mitte − Rand) → Yards
function LR.RegionReach(region, p)
    local _, edge = LR.RegionNearest(region, p)
    local center = region and region.spot and WD(p, region.spot) or math.huge
    if edge == math.huge or center == math.huge then return math.huge end
    return edge + LR.BLUE_DEPTH * math.max(0, center - edge)
end

-- Wahl unter den Flächen einer Quest (Kopf der Datei) zwischen from und to (freiwillig) → Fläche, Wert
function LR.PickRegion(regions, from, to)
    local total = 0
    for _, r in ipairs(regions or {}) do total = total + #(r.cells or {}) end
    if total == 0 or type(from) ~= "table" then return nil end
    -- from liegt schon in einer Fläche: sie, ohne Abwägen (Review vom 05.12.2026 – vorher gewann eine Fläche auf dem Weg
    -- zur Abgabe, weil auch in der eigenen die halbe Tiefe zählt; nach jedem erfüllten Teilziel sprangen Ort, Markierung
    -- und Pfeil in die andere Fläche)
    for _, r in ipairs(regions) do
        if #(r.cells or {}) > 0 and LR.InRegion(r, from) then return r, 0 end
    end
    local direct = to and WD(from, to) or math.huge
    if direct == math.huge then to = nil end
    local best, bestV, bestN
    for _, r in ipairs(regions) do
        local a = LR.RegionReach(r, from)
        local b = to and LR.RegionReach(r, to) or 0
        if a < math.huge and b < math.huge then
            local detour = math.max(0, a + b - (to and direct or 0))
            local n = #r.cells
            local value = detour / (n / total) ^ LR.BLUE_RATIO
            if not bestV or value < bestV - 1e-6 or (value <= bestV + 1e-6 and n > bestN) then
                best, bestV, bestN = r, value, n
            end
        end
    end
    return best, bestV
end

-- Flächen um die Nester eines Teils mit Nestern laut Questie in Blizzards blauer Fläche (part.blue): je Karte einmal
-- QuestBlobs.Flood um die Nester, höchstens LR.FLOOD_MAX Abfragen (läuft im Takt des Pfeils, auch im Kampf, nicht in
-- Scheiben – Review vom 05.12.2026). Hat die Grenze die Suche abgeschnitten, zählt die Karte nicht (ein Teil der Fläche
-- hätte einen falschen Rand und eine falsche Mitte): der Pfeil zeigt dann wie bisher auf das Nest → Flächen (mit
-- Weltlage) oder nil
function LR.AreaRegions(part)
    local B = ns.Blobs
    if not (B and type(B.Flood) == "function" and part and part.blue and part.area and part.quest) then return nil end
    local byMap, maps = {}, {}
    for _, nest in ipairs(part.area.nests or {}) do
        if nest.map and nest.x and nest.y then
            if not byMap[nest.map] then
                byMap[nest.map] = {}
                maps[#maps + 1] = nest.map
            end
            local list = byMap[nest.map]
            list[#list + 1] = { x = nest.x, y = nest.y }
        end
    end
    local out = {}
    for _, map in ipairs(maps) do
        local cells = {}
        local found, cut = B.Flood(part.quest.id, map, byMap[map], LR.FLOOD_MAX)
        for _, c in ipairs(not cut and found or {}) do
            if World(c) then cells[#cells + 1] = c end
        end
        if #cells > 0 then
            for _, r in ipairs(B.Regions(cells)) do out[#out + 1] = LR.RegionInfo(r) end
        end
    end
    return #out > 0 and out or nil
end

-- Blaue Flächen eines Ziel-Schritts (offene Teile), einmal je Schritt gemerkt (s.blueRegions; LR.ForgetRegions nach
-- einem erfüllten Teilziel): die gewählte Fläche eines Schritts ohne Fundorte laut Questie (s.region, part.region), sonst
-- die Flächen um die Nester der Teile in einer blauen Fläche → Liste oder nil
function LR.StepRegions(s)
    if type(s) ~= "table" or s.kind ~= "obj" then return nil end
    if s.blueRegions ~= nil then return s.blueRegions or nil end
    local list, seen = {}, {}
    local function Add(r)
        if r and not seen[r] then
            seen[r] = true
            list[#list + 1] = LR.RegionInfo(r)
        end
    end
    for _, part in ipairs(s.parts or {}) do
        if not (part.obj and part.obj.done) then
            if part.region then
                Add(part.region)
            elseif part.blue and part.area then
                for _, r in ipairs(LR.AreaRegions(part) or {}) do Add(r) end
            end
        end
    end
    if #list == 0 and s.region then Add(s.region) end
    s.blueRegions = #list > 0 and list or false
    return s.blueRegions or nil
end

function LR.ForgetRegions(s)
    if type(s) == "table" then s.blueRegions = nil end
end

-- Gewählte Fläche eines Schritts ohne Fundorte laut Questie setzen: Ort ist ihre Mitte
function LR.SetRegion(s, region)
    if not (s and region and region.spot) then return false end
    local c = region.spot
    s.region = region
    s.map, s.x, s.y, s.continent, s.wx, s.wy = c.map, c.x, c.y, c.continent, c.wx, c.wy
    for _, part in ipairs(s.parts or {}) do
        if part.region then part.region = region end
    end
    s.blueRegions = nil
    -- ein Schritt der laufenden Route (etwa nach dem Einfügen einer neuen Quest, LR.Insert): die Markierung zieht mit,
    -- solange sie der Route gehört (wie LR.RetourStep) – sonst bliebe sie an der alten Mitte stehen
    local state = LR.State()
    if state and state.marked == s and LR.OwnsMark() then LR.SetMark(s, true) end
    return true
end

-- Ein Schritt ohne Fundorte laut Questie wählt seine Fläche neu zwischen seinen Nachbarn (LR.Tours) → true, wenn neu.
-- here (freiwillig, dein Ort): stehst du in seiner Fläche, bleibt sie – wie ein begonnener Rundgang (walked); sonst
-- wechselten Ort, Markierung und Pfeil beim Neurechnen mitten in der Arbeit (Review vom 05.12.2026)
function LR.RepickRegion(s, from, to, here)
    if not (s and s.region and s.regions and #s.regions > 1 and from) then return false end
    if here and LR.InRegion(s.region, here) then return false end
    local r = LR.PickRegion(s.regions, from, to)
    if not r or r == s.region then return false end
    return LR.SetRegion(s, r)
end

---------------------------------------------------------------------------
-- Pfeil: nächster Rand, innen Mitte
---------------------------------------------------------------------------

-- Wohin der Pfeil auf der Minikarte zeigt (Kopf der Datei) → Punkt, Art ("edge" | "center" | nil ohne Fläche), Fläche,
-- Yards bis zum Rand (0 in der Fläche)
function LR.ArrowSpot(s, here)
    local regions = here and LR.StepRegions(s) or nil
    if not regions then return LR.Spot(s), nil end
    local bestR, bestP, bestD
    for _, r in ipairs(regions) do
        local p, d = LR.RegionNearest(r, here)
        if p and d < (bestD or math.huge) then bestR, bestP, bestD = r, p, d end
    end
    if not bestR then return LR.Spot(s), nil end
    if bestD <= 0 then return bestR.spot, "center", bestR, 0 end
    return bestP, "edge", bestR, bestD
end

-- Führt der Pfeil gerade zu einer blauen Fläche (dann wandert er mit dir: ezCores Takt, LR.CheckNest)?
function LR.BlueArrowWanted()
    local state = LR.State()
    return LR.ArrowWanted() and state ~= nil and LR.StepRegions((LR.Next(state.steps))) ~= nil
end

-- Pfeil nachziehen, wenn sich sein Punkt merklich bewegt hat (LR.SamePlace) bzw. die Art wechselt → true, wenn neu gesetzt
function LR.UpdateBlueArrow()
    if not LR.BlueArrowWanted() then return false end
    local s = LR.Next(LR.State().steps)
    local spot, mode = LR.ArrowSpot(s, LR.Here())
    local last = LR.arrowTarget
    if last and last.mode == mode and LR.SamePlace(last, spot) then return false end
    return LR.DrawArrow() == true
end

---------------------------------------------------------------------------
-- Reihenfolge: Anfang durch Einfügen, Mitnehmen am Weg
---------------------------------------------------------------------------

-- Anfang (Kopf der Datei): alle Stationen nach ihrem Weg von dir, die fernste zuerst, je an die Stelle mit dem kleinsten
-- Umweg (ezCores Route.Insert; der Vorrang bleibt) → Reihenfolge der Indizes (1 = Anfang)
function LR.Insertion(stations, opts, tick)
    local start, dist = stations[1], opts.dist
    local idx, far = {}, {}
    for i = 2, #stations do
        idx[#idx + 1] = i
        local d = dist(start, stations[i])
        far[i] = d == d and d or math.huge
    end
    table.sort(idx, function(a, b)
        if far[a] ~= far[b] then return far[a] > far[b] end
        return a < b
    end)
    local order = { 1 }
    for _, i in ipairs(idx) do
        R().Insert(stations, order, { i }, { dist = dist, after = opts.after })
        if tick then tick(#order) end
    end
    return order
end

-- Wird im Gang walk eine Quest grau, die in before nicht grau war? (Menge, nicht Anzahl: ein Zug, der eine Quest grau
-- und eine andere wieder farbig macht, zählt auch – Review vom 05.12.2026)
local function NewGrey(walk, before)
    for id in pairs(walk.grey or {}) do
        if not before[id] then return true end
    end
    return false
end

local function HeldLater(s, ctx)
    for _, q in ipairs(LR.QuestsOf(s)) do
        if LR.Held(q, ctx).later then return true end
    end
    return false
end

-- Umweg von s zwischen a und b (b fehlt: am Ende) → Yards (NaN bzw. math.huge: nicht vergleichbar)
local function Detour(dist, a, s, b)
    if not b then return dist(a, s) end
    return dist(a, s) + dist(s, b) - dist(a, b)
end

-- Mitnehmen (Kopf der Datei) → Zahl der mitgenommenen Halte; s.pickup = Umweg in Yards (für den Tooltip)
function LR.Pickup(stations, order, dist, ctx, after, tick)
    for _, s in ipairs(stations) do s.pickup = nil end
    if #order < 4 then return 0 end
    local moved = 0
    local greys = LR.Walk(stations, order, dist, ctx).grey or {}
    for p = 3, #order do
        local idx = order[p]
        local s = stations[idx]
        if (s.kind == "obj" or s.kind == "turnin") and not HeldLater(s, ctx) then
            local nxt = order[p + 1] and stations[order[p + 1]] or nil
            local here = Detour(dist, stations[order[p - 1]], s, nxt)
            local pos = {}
            for k, v in ipairs(order) do pos[v] = k end
            local lo = 2
            for _, a in ipairs(after and after[idx] or {}) do
                if pos[a] then lo = math.max(lo, pos[a] + 1) end
            end
            local bestI, bestD
            for i = lo, p - 1 do
                local d = Detour(dist, stations[order[i - 1]], s, stations[order[i]])
                if d <= LR.PICKUP and here - d >= LR.PICKUP_GAIN and (not bestD or d < bestD - 1e-6) then
                    bestI, bestD = i, d
                end
            end
            if tick then tick(p) end
            if bestI then
                table.remove(order, p)
                table.insert(order, bestI, idx)
                local w = LR.Walk(stations, order, dist, ctx)
                if NewGrey(w, greys) then
                    table.remove(order, bestI)
                    table.insert(order, p, idx)
                else
                    -- der Stand nach dem Zug gilt für die nächsten: was er wieder farbig gemacht hat, darf kein späterer
                    -- Zug grau machen
                    greys = w.grey or {}
                    s.pickup = math.max(0, bestD)
                    moved = moved + 1
                end
            end
        end
    end
    return moved
end

---------------------------------------------------------------------------
-- Abgaben je Ort sammeln (Spieltest vom 15.12.2026)
---------------------------------------------------------------------------

--[[
    Spieltest vom 15.12.2026 (Weltkarte Sumpfland, Hafen von Menethil; Nutzer, wörtlich „wieso sollte ich quest machen,
    diese abgeben, die nächste machen und die abgeben wenn mich das viel mehr zeit kostet anstatt quest 1-4 zu machen dann
    alle zusammen abgeben (weil an "einem ort") und dann weiter --> meistens nehme ich in einer stadt mehrere quests an,
    erledige diese auf einer sinnvollen route und gebe diese wieder ab“): Die Route lief zwischen den Zielen in die Stadt
    zurück, um einzeln abzugeben.
    Ursache: die Bewertung Σ Gewinn × Ankunft (LevelRoute.lua, Walk; seit der ersten Route vom 17.11.2026 mit EP, seit dem
    05.12.2026 mit 1 je Abgabe und LR.OBJ_GAIN je Teilziel) belohnt jede Abgabe dafür, dass sie früh kommt (Smiths Regel,
    Kopf der Datei). Ein Rückweg in die Stadt kostet die übrigen Halte nur ihre Verspätung, die Abgaben dort gewinnen ihre
    ganze Vorziehzeit – bei wenigen Halten danach siegt der Rückweg, obwohl die Route insgesamt länger wird. Eine Folgequest
    zählt mit LR.NEXT_BONUS dazu, egal wo ihr Ziel liegt. Die Sperre gegen das Hin und Her (LR.Smooth) verschiebt nur
    einzelne Stationen und nur, wenn die Route in LR.AREA Yards um eine Station zurückkommt – mehrere Abgaben bei
    verschiedenen NPCs einer Stadt fängt sie nicht. Und dieselbe Bewertung legt die Ziele so, dass die Abgaben früh kommen:
    liegt die Stadt danach zufällig am Weg zum letzten Ziel, wirkt der Zwischenhalt „am Weg“, obwohl erst er das letzte Ziel
    hinter die Stadt gebracht hat.
    Regel (wie ein Spieler): Abgaben direkt hintereinander, je höchstens LR.COLLECT_NEAR Yards von der vorigen, sind ein
    Besuch eines Orts (Stadt, Lager, Questgeber-Gruppe). Kommt die Route nach einem Besuch noch einmal an diesen Ort (eine
    Abgabe höchstens LR.COLLECT_NEAR Yards von einer des Besuchs), ist er ein Zwischenhalt. Gesammelt wird auf eine von zwei
    Arten, die mit dem kürzeren Weg:
      a) der Zwischenhalt als Ganzes zum späteren Besuch (direkt vor oder hinter eine Abgabe dort),
      b) was zwischen den beiden Besuchen liegt, als Stück vor den Zwischenhalt (an die Stelle mit dem kleinsten Umweg, auch
         umgedreht) – die Ziele kommen dann alle vor die eine Abgabe am Ort; nur ohne zurückgestellte Quest (LR.Held:
         later) und ohne eine Abgabe vor ihr Ziel zu ziehen,
    wenn das mindestens LR.COLLECT_GAIN Yards Weg spart. Sonst bleibt die Reihenfolge der Rechnung (Quests je Weg,
    Entscheidung des Nutzers vom 05.12.2026). Der Zwischenhalt bleibt (Grund in s.stop.why), wenn
      chain   eine seiner Abgaben laut Questie eine Folgequest freischaltet (noch nicht im Log, laut Client nicht
              erledigt), von der ein Zielort höchstens LR.COLLECT_CHAIN Yards vom Weg bis zum nächsten Besuch dieses Orts
              liegt – die holst du unterwegs mit. Nicht, wenn das Ziel am Ort selbst liegt (bis LR.COLLECT_NEAR Yards von
              einer Abgabe dort) oder erst hinter dem späteren Besuch: die Folgequest bekommst du dort genauso (Review vom
              15.12.2026, Befund 1),
      timed   eine Abgabe mit Zeitlimit sonst später ankäme – eine des Halts selbst (die Rechnung zieht sie bewusst vor,
              LR.TIMED_BONUS) oder eine andere, vor die das Sammeln Schritte setzt (LR.TimedLater wie beim Glätten und
              Entkreuzen; Review vom 15.12.2026, Befund 2),
      way     Sammeln weniger als LR.COLLECT_GAIN Yards spart und der Umweg des Halts höchstens LR.COLLECT_WAY Yards ist –
              er liegt ohnehin am Weg (dieselbe Grenze wie das Mitnehmen),
      nogain  Sammeln weniger als LR.COLLECT_GAIN Yards spart, der Halt aber mehr Umweg hat,
      grey    eine Quest bis zur späteren Abgabe grau würde (LR.GREY_PENALTY),
      zone    das Sammeln „Zone zuerst“ bräche (LR.ZoneOk),
      held    vor dem späteren Besuch eine zurückgestellte Quest kommt (LR.Held: later) – vor der gibst du ab (Name und
              kurzer Grund in s.stop.next und s.stop.later; Review vom 15.12.2026, Befund 4).
    Gründe stehen nur an einem Zwischenhalt (die Route kommt später wieder an diesen Ort); ein verschobener Besuch trägt
    s.collected (gesparte Yards). Der Tooltip nennt beides (LR.WhyHere), der Prüfschritt „abgaben“ dazu den Weg mit und
    ohne Sammeln (ctx.collect). Ohne den Haken „Abgaben je Ort sammeln“ (routeCollect) ordnet die Route wie vorher; der
    Prüfschritt nennt dann, was das Sammeln sparen würde, und ein Zwischenhalt heißt nur dann „Sammeln aus“, wenn er mit
    dem Haken gesammelt würde – sonst steht sein Grund wie mit dem Haken an (Review vom 15.12.2026, Befund 5).
    Schätzwerte (Vermutungen, im Spiel zu prüfen): LR.COLLECT_NEAR, LR.COLLECT_WAY, LR.COLLECT_GAIN, LR.COLLECT_CHAIN.
]]
LR.COLLECT_NEAR = 150   -- Yards: Abgaben direkt hintereinander, so nah an der vorigen, sind ein Besuch desselben Orts (Vermutung)
LR.COLLECT_WAY = LR.PICKUP       -- Yards: so wenig Umweg heißt „liegt am Weg“ – der Zwischenhalt bleibt
LR.COLLECT_GAIN = LR.PICKUP_GAIN -- Yards: so viel Weg muss das spätere Abgeben mindestens sparen
LR.COLLECT_CHAIN = LR.PICKUP     -- Yards: so nah am restlichen Weg gilt ein Zielort einer Folgequest als „am Weg“
LR.COLLECT_ROUNDS = 40  -- höchstens so viele verschobene Besuche je Rechnung

-- Besuche in order: Abgaben direkt hintereinander, je höchstens LR.COLLECT_NEAR von der vorigen → { { from, to } … }
function LR.Visits(stations, order)
    local out, p = {}, 2
    while p <= #order do
        if stations[order[p]].kind == "turnin" then
            local q = p
            while q < #order do
                local t = stations[order[q + 1]]
                if t.kind == "turnin" and WD(stations[order[q]], t) <= LR.COLLECT_NEAR then q = q + 1 else break end
            end
            out[#out + 1] = { from = p, to = q }
            p = q + 1
        else
            p = p + 1
        end
    end
    return out
end

-- Länge einer Reihenfolge in Yards (dieselben Abstände wie die Rechnung; nicht vergleichbare zählen nicht)
function LR.OrderYards(stations, order, dist)
    local yards = 0
    for k = 2, #order do
        local d = dist(stations[order[k - 1]], stations[order[k]])
        if d == d and d < math.huge then yards = yards + d end
    end
    return yards
end

-- Umweg eines Besuchs (Stellen a..b in order) zwischen seinen Nachbarn; ohne Nachfolger: der Weg hin → Yards
local function VisitDetour(stations, order, a, b, dist)
    local prev, first, last = stations[order[a - 1]], stations[order[a]], stations[order[b]]
    local nxt = order[b + 1] and stations[order[b + 1]] or nil
    local d = dist(prev, first)
    if nxt then d = d + dist(last, nxt) - dist(prev, nxt) end
    return d == d and d or math.huge
end

-- Kommt die Route nach Stelle b noch einmal an diesen Ort (eine Abgabe höchstens LR.COLLECT_NEAR von einer des Besuchs)?
local function Returns(stations, order, a, b)
    for k = b + 1, #order do
        local t = stations[order[k]]
        if t.kind == "turnin" then
            for m = a, b do
                if WD(stations[order[m]], t) <= LR.COLLECT_NEAR then return true end
            end
        end
    end
    return false
end

-- Abstand eines Punkts (Weltlage) zur Strecke a–b in Yards
local function SegDist(p, a, b)
    local dx, dy = b.wx - a.wx, b.wy - a.wy
    local len2 = dx * dx + dy * dy
    local t = 0
    if len2 > 0 then t = math.max(0, math.min(1, ((p.wx - a.wx) * dx + (p.wy - a.wy) * dy) / len2)) end
    local x, y = a.wx + t * dx - p.wx, a.wy + t * dy - p.wy
    return math.sqrt(x * x + y * y)
end

-- Punkte des Wegs von Stelle k bis Stelle last (ohne: bis zum Ende; Rundgänge mit ihren Nestern), mit Weltlage
local function WayPoints(stations, order, k, last)
    local pts = {}
    for m = k, last or #order do
        local s = stations[order[m]]
        for _, p in ipairs(s.tour or { s }) do
            if p.wx and p.wy then pts[#pts + 1] = p end
        end
    end
    return pts
end

-- Schaltet die Abgabe s eine Folgequest frei, deren Zielort am Weg von Stelle k bis Stelle last liegt (der Zwischenhalt
-- und der nächste Besuch desselben Orts)? → Name laut Questie (ohne Namen die Quest-ID) oder nil. Ein Zielort höchstens
-- LR.COLLECT_NEAR Yards von einer Station in place (die Abgaben des Orts) liegt am Ort selbst und zählt nicht: die
-- Folgequest holst du beim späteren Besuch genauso (Review vom 15.12.2026, Befund 1). Folgequest laut Questie (s.next),
-- nicht schon im Log (inLog: die Quests der Rechnung; dazu laut Client, QuestId.InLog – auch eine Quest unter „Nicht in
-- der Route“) und laut Client nicht erledigt (Core.QuestDone); ihre Orte fragt die Route einmal je Rechnung
-- (ctx.followUps, nur im Arbeitsspeicher)
local function ChainOnWay(s, stations, order, k, last, ctx, inLog, tick, place)
    local id = s.kind == "turnin" and Core.Num(s.next)
    if not id or inLog[id] or Core.QuestDone(id) == true then return nil end
    if ns.QuestId and ns.QuestId.InLog(id) == true then return nil end
    ctx.followUps = ctx.followUps or {}
    local qp = ctx.followUps[id]
    if qp == nil then
        qp = LR.QuestiePlaces and LR.QuestiePlaces(id, ctx.zone) or false
        ctx.followUps[id] = qp
    end
    if not qp then return nil end
    local pts = WayPoints(stations, order, k, last)
    if #pts == 0 then return nil end
    local function AtPlace(p)
        for _, x in ipairs(place or {}) do
            if WD(x, p) <= LR.COLLECT_NEAR then return true end
        end
        return false
    end
    for _, o in ipairs(type(qp.objectives) == "table" and qp.objectives or {}) do
        for _, spot in ipairs(type(o.places) == "table" and o.places or {}) do
            if type(spot) == "table" and (spot.wx or World(spot)) and not AtPlace(spot) then
                local best = math.huge
                for m = 1, #pts do
                    if pts[m].continent == spot.continent then
                        best = math.min(best, m > 1 and pts[m - 1].continent == spot.continent
                            and SegDist(spot, pts[m - 1], pts[m]) or WD(spot, pts[m]))
                    end
                end
                if tick then tick(#pts + #(place or {})) end
                if best <= LR.COLLECT_CHAIN then
                    local name = Core.Plain(qp.name)
                    return type(name) == "string" and name ~= "" and name or tostring(id)
                end
            end
        end
    end
    return nil
end

-- Quest-IDs aller Stationen (die Quests der Rechnung, also deines Logs)
local function InLog(stations)
    local out = {}
    for _, s in ipairs(stations) do
        for _, q in ipairs(LR.QuestsOf(s)) do if q.id then out[q.id] = true end end
    end
    return out
end

-- Kopie von order ohne die Stellen a..b, das Stück (in seiner Folge oder umgedreht) an Stelle at der übrigen eingesetzt
local function Spliced(order, a, b, at, reversed)
    local rest, piece = {}, {}
    for k, v in ipairs(order) do
        if k >= a and k <= b then piece[#piece + 1] = v else rest[#rest + 1] = v end
    end
    local out = {}
    for k = 1, at - 1 do out[#out + 1] = rest[k] end
    for k = 1, #piece do out[#out + 1] = piece[reversed and (#piece + 1 - k) or k] end
    for k = at, #rest do out[#out + 1] = rest[k] end
    return out
end

-- Weg a → b, nicht vergleichbar (anderer Kontinent, NaN) als math.huge
local function Leg(dist, a, b)
    if not (a and b) then return 0 end
    local d = dist(a, b)
    return (d == d and d < math.huge) and d or math.huge
end

LR.COLLECT_TRIES = 6    -- so viele der kürzesten Möglichkeiten prüft das Sammeln je Zwischenhalt auf Grau und Zone

--[[
    Ein Zwischenhalt (Besuch an den Stellen v.from..v.to in work, nach dem die Route wieder an diesen Ort kommt): kann er
    gesammelt werden (Kopf dieses Abschnitts, Arten a und b)? Je Stelle zählt nur der Unterschied des Wegs (Wegnehmen und
    Einsetzen, O(1)); a nur direkt vor oder hinter einer späteren Abgabe am selben Ort, b nur vor dem Zwischenhalt und nie
    vor ein Ziel einer Abgabe aus dem Stück. Andere Stellen nicht: gesammelt wird nur an einem Ort, den die Route ohnehin
    noch einmal besucht. Die kürzesten (höchstens LR.COLLECT_TRIES) werden der Reihe nach auf Grau, Zeitlimit und „Zone
    zuerst“ geprüft (c: { stations, dist, ctx, after, inLog, greys, timed, zoneOk, tick }); genommen wird die erste, die
    hält und mindestens LR.COLLECT_GAIN Yards spart. Ohne apply bleibt work, wie es war. → true, gesparte Yards, Art
    ("visit" | "between") | false, Grund (s. Kopf), Umweg hier, Name (der Folgequest bzw. der zurückgestellten Quest),
    kurzer Grund der zurückgestellten Quest (LR.LaterText)
]]
local function TryVisit(c, work, v, apply)
    local stations, dist = c.stations, c.dist
    local f, t = v.from, v.to
    local function S(k) return work[k] and stations[work[k]] or nil end
    local members = {}
    for m = f, t do members[#members + 1] = S(m) end
    local function SamePlace(x)
        if not (x and x.kind == "turnin") then return false end
        for _, s in ipairs(members) do
            if WD(s, x) <= LR.COLLECT_NEAR then return true end
        end
        return false
    end
    local here = VisitDetour(stations, work, f, t, dist)
    for m = f, t do
        for _, q in ipairs(LR.QuestsOf(S(m))) do
            if q.timed then return false, "timed", here end
        end
    end
    -- der nächste Besuch desselben Orts (Stelle w; Returns sorgt dafür, dass es ihn gibt)
    local w
    for k = t + 1, #work do
        if SamePlace(S(k)) then w = k break end
    end
    -- Folgequest: nur ihr Ziel am Weg bis zum nächsten Besuch zählt, nicht am Ort selbst (Befund 1 des Reviews)
    local place = {}
    for _, s in ipairs(members) do place[#place + 1] = s end
    if w then place[#place + 1] = S(w) end
    for m = f, t do
        local name = ChainOnWay(S(m), stations, work, t, w or #work, c.ctx, c.inLog, c.tick, place)
        -- Kürzester Rundweg (Antwort 3 vom 19.12.2026): die Folgequest hält den Zwischenhalt nur bei kleinem Umweg; in den
        -- anderen Reihenfolgen wie bisher (dort legen die Prüfungen vom 15.12.2026 den Halt fest)
        if name and (c.ctx.order ~= "way" or here <= LR.COLLECT_WAY) then return false, "chain", here, name end
    end
    local cands = {}
    -- a) der Zwischenhalt zum späteren Besuch: Wegnehmen spart out, Einsetzen zwischen x und y kostet den Umweg dort.
    -- Nie hinter das Ziel einer zurückgestellten Quest (LR.Held: later – schwer, allein, grau): die gibst du ab, bevor du
    -- dich an sie wagst
    local first, last, prev, nxt = S(f), S(t), S(f - 1), S(t + 1)
    local out = Leg(dist, prev, first) + (nxt and (Leg(dist, last, nxt) - Leg(dist, prev, nxt)) or 0)
    -- die erste zurückgestellte Quest eines Schritts oder nil
    local function HeldQuest(s)
        for _, q in ipairs(LR.QuestsOf(s)) do
            if LR.Held(q, c.ctx).later then return q end
        end
        return nil
    end
    -- sperrt eine zurückgestellte Quest vor dem nächsten Besuch das Sammeln? (Grund „held“, Befund 4 des Reviews)
    local heldQ
    for k = t + 1, #work do
        -- zwischen work[k] und work[k + 1] (k + 1 > #work: am Ende); prev/nxt des Besuchs stehen dort direkt nebeneinander
        local x, y = S(k), S(k + 1)
        if x.kind == "obj" and HeldQuest(x) then
            if not w or k < w then heldQ = heldQ or HeldQuest(x) end
            break
        end
        if SamePlace(x) or SamePlace(y) then
            local add = Leg(dist, x, first) + (y and (Leg(dist, last, y) - Leg(dist, x, y)) or 0)
            local delta = add - out
            if delta == delta and delta < math.huge then
                cands[#cands + 1] = { delta = delta, a = f, b = t, at = k - (t - f + 1) + 1, kind = "visit" }
            end
        end
    end
    -- b) was zwischen den beiden Besuchen liegt (Stellen t + 1 .. w - 1), als Stück vor den Zwischenhalt
    if w and w > t + 1 then
        local s1, s2 = t + 1, w - 1
        local held, lo, revOk = false, 2, true
        local pos = {}
        for p, idx in ipairs(work) do pos[idx] = p end
        local inF, inR = 0, 0
        for k = s1, s2 do
            local s = S(k)
            local hq = HeldQuest(s)
            if hq then held, heldQ = true, heldQ or hq end
            -- eine Abgabe aus dem Stück nie vor ein Ziel ihrer Quest: davor nicht vor dieses Ziel, im Stück nicht umgedreht
            for _, o in ipairs(c.after and c.after[work[k]] or {}) do
                if pos[o] and pos[o] < s1 then lo = math.max(lo, pos[o] + 1) end
                if pos[o] and pos[o] >= s1 and pos[o] <= s2 then revOk = false end
            end
            if k < s2 then
                inF = inF + Leg(dist, s, S(k + 1))
                inR = inR + Leg(dist, S(k + 1), s)
            end
        end
        if not held then
            local A, Z = S(s1), S(s2)
            local cut = Leg(dist, last, A) + inF + Leg(dist, Z, S(w)) - Leg(dist, last, S(w))
            for at = lo, f do
                local x, y = S(at - 1), S(at)
                local base = Leg(dist, x, y)
                local fwd = Leg(dist, x, A) + inF + Leg(dist, Z, y) - base
                local rev = Leg(dist, x, Z) + inR + Leg(dist, A, y) - base
                for _, e in ipairs(revOk and { { fwd, false }, { rev, true } } or { { fwd, false } }) do
                    local delta = e[1] - cut
                    if delta == delta and delta < math.huge then
                        cands[#cands + 1] = { delta = delta, a = s1, b = s2, at = at, rev = e[2], kind = "between" }
                    end
                end
            end
        end
    end
    if c.tick then c.tick(#work) end
    table.sort(cands, function(x, y) return x.delta < y.delta end)
    local why
    local baseY = LR.OrderYards(stations, work, dist)
    for n, cand in ipairs(cands) do
        if n > LR.COLLECT_TRIES or cand.delta > -LR.COLLECT_GAIN then break end
        local order = Spliced(work, cand.a, cand.b, cand.at, cand.rev)
        local saved = baseY - LR.OrderYards(stations, order, dist)
        local walk = LR.Walk(stations, order, dist, c.ctx)
        if c.tick then c.tick(3 * #order) end
        if saved < LR.COLLECT_GAIN then
            why = why or "nogain"
        elseif NewGrey(walk, c.greys) then
            why = why or "grey"
        elseif LR.TimedLater(order, walk, c.timed) then
            -- eine andere Abgabe mit Zeitlimit käme später an (Art b setzt das Stück vor sie; Befund 2 des Reviews)
            why = why or "timed"
        elseif c.zoneOk and not LR.ZoneOk(stations, order, c.ctx.zone) then
            why = why or "zone"
        else
            if apply then
                for k = 1, #work do work[k] = order[k] end
            end
            return true, saved, cand.kind
        end
    end
    -- geprüfte Gründe zuerst, dann die zurückgestellte Quest, sonst der Weg
    if (not why or why == "nogain") and heldQ then
        return false, "held", here, heldQ.title or ("#" .. tostring(heldQ.id)), LR.LaterText(heldQ, c.ctx)
    end
    if not why or why == "nogain" then why = here <= LR.COLLECT_WAY and "way" or "nogain" end
    return false, why, here
end

-- Stand für TryVisit: graue Quests und Ankunft der Abgaben mit Zeitlimit der jetzigen Reihenfolge (LR.TimedArrivals)
local function CollectState(stations, work, dist, ctx, after, tick)
    local walk = LR.Walk(stations, work, dist, ctx)
    return { stations = stations, dist = dist, ctx = ctx, after = after, inLog = InLog(stations), tick = tick,
        greys = walk.grey or {}, timed = LR.TimedArrivals(stations, work, walk),
        zoneOk = ctx.zone and LR.ZoneOk(stations, work, ctx.zone) or false }
end

--[[
    Sammeln (Kopf dieses Abschnitts) → Zahl der gesammelten Zwischenhalte. after: Vorrang wie bei LR.Stations. dry: nur
    rechnen, order und die Stationen bleiben (Haken aus: der Prüfschritt nennt, was das Sammeln sparen würde). Legt
    ctx.collect an: before/after (Yards der Reihenfolge ohne bzw. mit Sammeln), beforeT/afterT (Sekunden laut LR.Cost),
    moved, off (Haken aus). Die Abgaben eines gesammelten Zwischenhalts tragen s.collected (gesparte Yards, über mehrere
    Aufrufe derselben Rechnung zusammengezählt; die Stationen sind je Rechnung neu, LR.Stations).
]]
function LR.Collect(stations, order, dist, ctx, after, tick, dry)
    local work = order
    if dry then
        work = {}
        for k, v in ipairs(order) do work[k] = v end
    end
    local info = { before = LR.OrderYards(stations, work, dist), beforeT = select(2, LR.Cost(stations, work, dist, ctx)),
        moved = 0, off = dry or nil }
    ctx.collect = info
    -- Nachbarn vorher: wer danach andere Nachbarn hat, ist nicht mehr „mitgenommen“ (s.pickup aus LR.Pickup nennt den
    -- Umweg an der alten Stelle; wie bei LR.ZoneLast)
    local prevOf, nextOf = {}, {}
    for k = 2, #work do prevOf[work[k]], nextOf[work[k]] = work[k - 1], work[k + 1] or false end
    local c = CollectState(stations, work, dist, ctx, after, tick)
    for _ = 1, LR.COLLECT_ROUNDS do
        local movedOne = false
        for _, v in ipairs(LR.Visits(stations, work)) do
            if Returns(stations, work, v.from, v.to) then
                local block = {}
                for k = v.from, v.to do block[#block + 1] = work[k] end
                local ok, saved = TryVisit(c, work, v, true)
                if ok then
                    if not dry then
                        for _, idx in ipairs(block) do
                            local s = stations[idx]
                            s.collected = (s.collected or 0) + saved
                        end
                    end
                    info.moved, movedOne = info.moved + 1, true
                    break
                end
            end
        end
        if not movedOne then break end
        -- der Stand nach dem Zug gilt für die nächsten (wie beim Glätten: keine Abgabe mit Zeitlimit kam später an)
        local walk = LR.Walk(stations, work, dist, ctx)
        c.greys, c.timed = walk.grey or {}, LR.TimedArrivals(stations, work, walk)
    end
    if not dry and info.moved > 0 then
        for k = 2, #work do
            local idx = work[k]
            if stations[idx].pickup and (prevOf[idx] ~= work[k - 1] or nextOf[idx] ~= (work[k + 1] or false)) then
                stations[idx].pickup = nil
            end
        end
    end
    info.after = LR.OrderYards(stations, work, dist)
    info.afterT = select(2, LR.Cost(stations, work, dist, ctx))
    return info.moved
end

--[[
    Grund je Zwischenhalt (Kopf dieses Abschnitts) für Tooltip und Prüfschritt, auf der fertigen Reihenfolge (nach dem
    Sammeln und dem Entkreuzen, damit Umweg und Nachbarn stimmen): je Besuch, nach dem die Route noch einmal an diesen Ort
    kommt, s.stop = { why, detour (Yards), next (Name der Folgequest laut Questie bzw. der zurückgestellten Quest), later
    (kurzer Grund der zurückgestellten Quest) } an jeder seiner Abgaben. Mit dem Haken aus why = "off" nur, wenn der Halt
    mit dem Haken gesammelt würde; sonst sein Grund wie mit dem Haken an (Befund 5 des Reviews). → Zahl der Zwischenhalte
]]
function LR.CollectReasons(stations, order, dist, ctx, after, tick)
    for _, s in ipairs(stations) do s.stop = nil end
    local c = CollectState(stations, order, dist, ctx, after, tick)
    local on = ns.Enabled("routeCollect")
    local n = 0
    for _, v in ipairs(LR.Visits(stations, order)) do
        if Returns(stations, order, v.from, v.to) then
            local ok, why, here, name, later = TryVisit(c, order, v, false)
            local stop = ok and { why = on and "open" or "off", detour = VisitDetour(stations, order, v.from, v.to, dist) }
                or { why = why, detour = here, next = name, later = later }
            if stop.detour and stop.detour >= math.huge then stop.detour = nil end
            for m = v.from, v.to do stations[order[m]].stop = stop end
            n = n + 1
        end
    end
    return n
end

local STOP_TEXT = { chain = "ROUTE_HERE_STOP_CHAIN", way = "ROUTE_HERE_STOP_WAY", timed = "ROUTE_HERE_STOP_TIMED",
    grey = "ROUTE_HERE_STOP_GREY", zone = "ROUTE_HERE_STOP_ZONE", nogain = "ROUTE_HERE_STOP_NOGAIN",
    off = "ROUTE_HERE_STOP_OFF", held = "ROUTE_HERE_STOP_HELD" }

-- Zeilen für den Tooltip einer Abgabe (LR.WhyHere): gesammelt (gesparte Yards) und Grund eines Zwischenhalts → Liste
function LR.StopLines(s)
    local out, L = {}, ns.L
    if type(s) ~= "table" or s.kind ~= "turnin" then return out end
    if s.collected and s.collected > 0 then out[#out + 1] = L.ROUTE_HERE_COLLECTED:format(math.floor(s.collected + 0.5)) end
    -- Kürzester Rundweg: der Grund der frühen Abgabe (LR.EarlyReasons) statt des Grunds vom Sammeln – einer genügt
    local early = LR.EarlyLine(s)
    if early then
        out[#out + 1] = early
        return out
    end
    local stop = s.stop
    local key = stop and STOP_TEXT[stop.why]
    if key == "ROUTE_HERE_STOP_CHAIN" then
        out[#out + 1] = L[key]:format(tostring(stop.next or "?"))
    elseif key == "ROUTE_HERE_STOP_HELD" then
        out[#out + 1] = L[key]:format(tostring(stop.next or "?"), tostring(stop.later or L.ROUTE_HERE_STOP_HELD_LATER))
    elseif key == "ROUTE_HERE_STOP_WAY" then
        out[#out + 1] = L[key]:format(math.floor((stop.detour or 0) + 0.5))
    elseif key then
        out[#out + 1] = L[key]
    end
    return out
end

-- Grund eines Zwischenhalts für den Prüfschritt (deutsch wie alle Diagnosen)
local STOP_CHECK = { chain = "schaltet „%s“ frei, Ziel am Weg bis zum nächsten Besuch", way = "liegt am Weg (Umweg %s Yd)",
    timed = "Zeitlimit (eine Abgabe käme sonst später an)", grey = "später grau", zone = "später erst nach einer anderen Zone",
    nogain = "später abgeben spart unter " .. LR.COLLECT_GAIN .. " Yd", off = "Sammeln aus (mit dem Haken an würde er gesammelt)",
    open = "ohne Grund – könnte später kommen", held = "vor der zurückgestellten Quest „%s“ (%s)" }

function LR.StopCheckText(s)
    local parts = {}
    if s.collected and s.collected > 0 then parts[#parts + 1] = ("gesammelt (spart %d Yd)"):format(math.floor(s.collected + 0.5)) end
    local stop = s.stop
    if stop then
        local text = STOP_CHECK[stop.why] or tostring(stop.why)
        if stop.why == "chain" then text = text:format(tostring(stop.next or "?"))
        elseif stop.why == "held" then text = text:format(tostring(stop.next or "?"), tostring(stop.later or "zurückgestellt"))
        elseif stop.why == "way" then text = text:format(tostring(stop.detour and math.floor(stop.detour + 0.5) or "?")) end
        parts[#parts + 1] = "Zwischenhalt: " .. text
    end
    local early = LR.EarlyCheckText(s)      -- Kürzester Rundweg: Grund einer Abgabe vor dem letzten Ziel
    if early then parts[#parts + 1] = early end
    return #parts > 0 and table.concat(parts, "; ") or nil
end

--[[
    Prüfschritt „abgaben“ (/ez debug pruefe abgaben; nur mit Entwicklerschalter, Ausgabe deutsch; Spieltest vom
    15.12.2026): Haken, Weg der Rechnung ohne und mit Sammeln (Yards und geschätzte Zeit), Zahl der verschobenen Besuche,
    je Halt Art, Ort und Grund (gesammelt, Zwischenhalt mit Grund, letzter Besuch des Orts)
]]
function LR.CheckCollect(out)
    out("Reihenfolge der Route", LR.OrderCheckText())
    out("Abgaben je Ort sammeln", ns.Enabled("routeCollect") and "an" or "aus (gerechnet nur, was es sparen würde)")
    local state = LR.State()
    if not state then return out("Route", "keine – erst „Route berechnen“ (Zahnrad am Questlog)") end
    local info = state.ctx and state.ctx.collect
    if not info then return out("Weg", "nicht gerechnet (Route aus einer älteren Rechnung)") end
    -- gerechnet mit (die Einstellung kann seitdem geändert sein)
    local way = state.ctx.order == "way"
    out("Diese Route gerechnet mit", LR.OrderCheckText(state.ctx.order))
    local function Way(y, t)
        return ("%d Yd, etwa %s"):format(math.floor((y or 0) + 0.5), Core.Seconds(math.floor((t or 0) + 0.5)))
    end
    out("Weg ohne Sammeln", Way(info.before, info.beforeT))
    out("Weg mit Sammeln", Way(info.after, info.afterT) .. (info.off and " (nur gerechnet)" or ""))
    out("Gespart", ("%d Yd"):format(math.floor((info.before or 0) - (info.after or 0) + 0.5)))
    out("Verschobene Besuche", info.moved or 0)
    local stops, visits = 0, 0
    local steps = state.steps
    for n, s in ipairs(steps) do
        if s.kind == "turnin" then
            local prevTurnin = steps[n - 1] and steps[n - 1].kind == "turnin"
                and WD(steps[n - 1], s) <= LR.COLLECT_NEAR
            if not prevTurnin then visits = visits + 1 end
            if s.stop and not prevTurnin then stops = stops + 1 end
        end
    end
    out("Besuche zum Abgeben", visits)
    out("Davon Zwischenhalte (die Route kommt wieder an den Ort)", stops)
    if way then
        -- Kürzester Rundweg: Abgaben vor dem letzten Ziel der ersten Runde (je mit Grund unten), zweite Runde
        local early, camp, second, rescued = 0, 0, 0, 0
        for _, s in ipairs(steps) do
            if s.kind == "turnin" and s.early then early = early + 1 end
            if s.kind == "turnin" and s.early and s.early.why == "camp" then camp = camp + 1 end
            if s.tier == 3 then second = second + 1 end
            if s.rescue and s.tier ~= 3 then rescued = rescued + 1 end
        end
        out("Frühe Abgaben (vor dem letzten Ziel der ersten Runde)", early)
        out("Davon ganze Besuche vor den übrigen Zielen (alle Quests des Orts fertig, Strecke kürzer)", camp)
        out("Schritte schwerer Quests in der ersten Runde (würden in der zweiten grau)", rescued)
        out("Schritte der zweiten Runde (schwere Quests allein, graue abseits)", second)
    end
    for n, s in ipairs(steps) do
        local what = s.kind == "turnin" and "Abgabe" or s.kind == "obj" and "Ziel" or "Halt"
        local text = what
        if way and s.tier == 3 then text = text .. " (zweite Runde)" end
        if way and s.rescue and s.tier ~= 3 then text = text .. " (erste Runde: würde in der zweiten grau)" end
        if s.kind == "turnin" then
            text = text .. ": " .. (LR.StopCheckText(s) or "letzter Besuch dieses Orts")
        end
        out(n .. ". " .. LR.StepText(s), text)
    end
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("abgaben", {
        owner = "ezQuest",
        title = "Leveling-Route: Abgaben je Ort gesammelt – Weg mit und ohne Sammeln, je Halt der Grund",
        run = function(out) LR.CheckCollect(out) end,
    })
end

---------------------------------------------------------------------------
-- Kürzester Rundweg (routeOrder "way"; ab Werk seit dem 19.12.2026)
---------------------------------------------------------------------------

--[[
    Dritte Reihenfolge „Kürzester Rundweg“ (Antworten des Nutzers vom 19.12.2026, wörtlich „Ja, und ab Werk (Empfohlen)“,
    „Ja, zweite Runde (Empfohlen)“ und „Nur bei kleinem Umweg (Empfohlen)“; Wortlaut der Fragen in docs/roadmap/ezQuest.md).
    Anlass: die Bewertung Σ Gewinn × Ankunft („Quests je Weg“, Kopf der Datei) zieht Abgaben nach vorn und lässt die Route
    Orte doppelt anlaufen; hier zählt nur die Strecke.
    Stufen (LR.WayTiers, s.tier): 1 = Ziele der ersten Runde, 2 = ihre Abgaben, 3 = zweite Runde (schwere Quests allein –
    LR.Held: first, also orange, rot, Elite, Gruppe, Dungeon – mit Zielen und Abgaben; dazu graue Quests, deren Ziel nicht
    am Weg liegt), 4 = Schritte in einer anderen Zone (Zone zuerst, Spieltest vom 06.12.2026; eine Abgabe mit Zeitlimit
    anderswo bleibt in ihrer Runde, das Zeitlimit geht vor). Eine Abgabe steht nie in einer früheren Stufe als ihre Ziele.
    Vorrang (LR.WayAfter): jede Station nach allen Stationen der Stufen davor und nach den Zielen ihrer Quest; die Ziele
    der ersten Runde sind untereinander frei. Reihenfolge (LR.Loop): Einfügen an der Stelle mit dem kleinsten Umweg
    (LR.Insertion), dann 2-opt und Verschieben einzelner Stationen (ezCores Route.TwoOpt und Route.Relocate) und Versetzen
    von Stücken aus zwei und drei Stationen ohne Umdrehen (LR.OrOpt) – alle nur nach der Länge der Strecke
    (LR.OrderYards), nicht nach Gewinn × Ankunft. Weil die Abgaben dabei mitzählen, endet der Weg durch die Ziele dort, von
    wo es zu den Abgaben am kürzesten ist, und die Abgaben eines Orts stehen beisammen. Kürzer als „Quests je Weg“ ist das
    nicht immer: steht ein Questgeber draußen bei den Zielen und sind dort noch Quests offen, läuft die Route nach dem
    letzten Ziel noch einmal dorthin (sind alle fertig: Grund camp unten).
    Ein graues Ziel am Weg (Umweg höchstens LR.PICKUP Yards zwischen zwei Halten der ersten Runde) kommt in die erste
    Runde (s.pickup, „mitgenommen“).
    Eine Abgabe der ersten Runde steht nur dann vor dem letzten Ziel (s.early = { why, detour, next }), wenn
      timed   ihr Zeitlimit knapp ist: laut Schätzung käme sie erst nach LR.TIMED_SAFE der Restzeit an (die Schätzung
              beruht auf Vermutungen wie LR.WORK, darum die Reserve) – dann an die kürzeste Stelle in der Reserve, sonst
              so früh wie möglich; ist ihre Restzeit unbekannt, kommen Ziel und Abgabe so früh wie möglich,
      grey    ihre Quest sonst bis zur Abgabe grau würde (LR.Walk: grey; Entscheidung des Nutzers vom 17.11.2026) – reicht
              die Abgabe allein nicht, rücken ihre Ziele mit nach vorn; reichen die Plätze vor dem Stufenaufstieg nur
              knapp, weichen die normalen Abgaben (GreyTogether: die gefährdeten zusammen vor alle anderen). Eine schwere
              Quest der zweiten Runde, die dort grau würde, zählt zur ersten Runde (LR.WayTiers: rescue),
      chain   sie laut Questie eine Folgequest freischaltet (noch nicht im Log, laut Client nicht erledigt), von der ein
              Zielort höchstens LR.COLLECT_CHAIN Yards am weiteren Weg der ersten Runde liegt, UND der Zwischenhalt
              höchstens LR.COLLECT_WAY Yards Umweg kostet (Antwort 3),
      way     ihr Ort am Weg liegt: die Abgaben eines Besuchs (direkt hintereinander, je höchstens LR.COLLECT_NEAR Yards),
              deren Ziele an der Stelle schon hinter dir liegen, kosten dort – auch gleich am Anfang, neben dir – höchstens
              LR.COLLECT_WAY Yards Umweg, und die Strecke wird dadurch höchstens um so viel länger. Fertige Quests am Ort
              gehen so im Vorbeigehen weg, auch wenn dort noch Abgaben offener Quests warten (die kommen gesammelt danach;
              Gegenprüfung vom 19.12.2026 – vorher nur der ganze Besuch und nur mit LR.COLLECT_GAIN Yards Gewinn),
      camp    ihr Ort abseits liegt (mehr Umweg), aber ALLE Quests des Orts fertig sind (ihre Ziele liegen an der Stelle
              schon hinter dir) und die ganze Strecke kürzer wird, wenn der Besuch vor den übrigen Zielen kommt – nur als
              ganzer Besuch und ohne die Reihenfolge der Ziele zu ändern (EarlyCamp; Antwort des Nutzers vom 19.12.2026,
              Nr. 18: „Ja, wenn kürzer (Empfohlen)“). Ein Questgeber draußen bei den Zielen muss so nicht nach dem
              letzten Ziel noch einmal angelaufen werden.
    Das Merkmal s.early trägt nur eine Abgabe, die wirklich nach vorn gerückt ist (zweites Review vom 19.12.2026).
    Hart bleiben: nie eine Abgabe vor einem Ziel ihrer Quest, Zone zuerst, keine Quest fällt aus der Route.
    Danach laufen wie in den anderen Reihenfolgen Glätten, Entkreuzen, Zone zuerst und Sammeln (LevelRoute.lua, Finish) –
    mit dem Vorrang des Rundwegs, damit kein Zug die Stufen mischt; nach dem Zusammenlegen überschneidender Ziele
    (LR.JoinAreas) wird noch einmal entkreuzt (LR.UncrossSteps). „Quests je Weg“ und „Erfahrung je Zeit“ rechnen unverändert.
    Schätzwerte wie beim Mitnehmen und Sammeln (Vermutungen, im Spiel zu prüfen). Im Spiel ungeprüft.
]]
LR.LOOP_PIECE = 3       -- Versetzen ohne Umdrehen: Stücke aus bis zu so vielen Stationen
LR.LOOP_ROUNDS = 6      -- höchstens so viele Durchgänge des Versetzens

-- Vorrang erfüllt (after: [Station] = Stationen, die davor stehen müssen)?
local function OrderValid(order, after)
    local pos = {}
    for p, idx in ipairs(order) do pos[idx] = p end
    for idx, list in pairs(after or {}) do
        local tp = pos[idx]
        if tp then
            for _, o in ipairs(list) do
                if pos[o] and pos[o] > tp then return false end
            end
        end
    end
    return true
end

--[[
    Versetzen von Stücken ohne Umdrehen (Or-opt): je Stück aus LR.LOOP_PIECE bis 2 Stationen die Stelle, an der die Strecke
    am stärksten sinkt (je Stelle nur der Unterschied des Wegs, O(1); ohne Umdrehen stimmt er auch mit Rundgängen, deren
    Abstände nicht symmetrisch sind) – genommen nur, wenn der Vorrang after hält. tick (freiwillig) zählt den Aufwand.
    → Zahl der Züge
]]
function LR.OrOpt(stations, order, dist, after, tick)
    local moved = 0
    local function S(k) return order[k] and stations[order[k]] or nil end
    for _ = 1, LR.LOOP_ROUNDS do
        local improved = false
        for len = LR.LOOP_PIECE, 2, -1 do
            local a = 2
            while a + len - 1 <= #order do
                local b = a + len - 1
                local cut = Leg(dist, S(a - 1), S(a))
                    + (S(b + 1) and (Leg(dist, S(b), S(b + 1)) - Leg(dist, S(a - 1), S(b + 1))) or 0)
                local cands = {}
                for k = 1, #order do
                    if k < a - 1 or k > b then
                        local x, y = S(k), S(k + 1)
                        local add = Leg(dist, x, S(a)) + (y and (Leg(dist, S(b), y) - Leg(dist, x, y)) or 0)
                        local gain = cut - add
                        if gain == gain and gain > 1e-6 and gain < math.huge then
                            cands[#cands + 1] = { gain = gain, at = k < a and k + 1 or k + 1 - len }
                        end
                    end
                end
                if tick then tick(#order) end
                table.sort(cands, function(x, y)
                    if x.gain ~= y.gain then return x.gain > y.gain end
                    return x.at < y.at
                end)
                local done = false
                for n = 1, math.min(#cands, LR.COLLECT_TRIES) do
                    local cand = Spliced(order, a, b, cands[n].at, false)
                    if tick then tick(#order) end
                    if OrderValid(cand, after) then
                        for k = 1, #order do order[k] = cand[k] end
                        moved, improved, done = moved + 1, true, true
                        break
                    end
                end
                if not done then a = a + 1 end
            end
        end
        if not improved then break end
    end
    return moved
end

local function Elsewhere(s, ctx)
    local z = LR.StepZone(s)
    return ctx.zone ~= nil and z ~= nil and z ~= ctx.zone
end

local function HasTimed(s)
    for _, q in ipairs(LR.QuestsOf(s)) do
        if q.timed then return true end
    end
    return false
end

-- Stufe je Station (Kopf dieses Abschnitts) → s.tier. onWay (freiwillig): [Station] = true für ein graues Ziel am Weg;
-- rescue (freiwillig): [questID] = true für eine Quest, die in der zweiten Runde grau würde – sie zählt zur ersten
-- (s.rescue = true an ihren Stationen): eine schwere Quest, ebenso eine normale oder eine mit Zeitlimit, die nur wegen
-- eines geteilten Halts in der zweiten Runde steht (LR.Loop, Rescue, merkt jede; drittes Review vom 19.12.2026, Befund 3 –
-- vorher zählte hier nur die schwere, die andere fiel mit „wird grau“ aus der Route). Die Rettung hängt an der Quest, die
-- Stufe an der Station: eine Station mit einer geretteten Quest zählt darum ganz zur ersten Runde, auch wenn sie sie mit
-- einer nicht geretteten schweren oder einer grauen Quest teilt (Halt am Dungeon-Eingang; zweites Review vom 19.12.2026,
-- Befund 2 – vorher blieb die Station in der zweiten Runde und die Rettung ohne Wirkung). Die Abgabe einer anderen
-- schweren Quest bleibt in der zweiten Runde; die Abgabe einer grauen Quest am selben Halt wandert mit dem Halt in die
-- erste Runde (eine Abgabe ist nur so weit zurückgestellt wie ihre Ziele)
function LR.WayTiers(stations, after, ctx, onWay, rescue)
    for i = 2, #stations do
        local s = stations[i]
        local tier = s.kind == "turnin" and 2 or 1
        local held, saved = false, false
        for _, q in ipairs(LR.QuestsOf(s)) do
            local h = LR.Held(q, ctx)
            if rescue and q.id and rescue[q.id] then
                saved = true
            elseif h.first then
                held = true
            elseif h.grey and h.later and s.kind == "obj" and not (onWay and onWay[i]) then
                held = true
            end
        end
        if held and not saved then tier = 3 end
        if Elsewhere(s, ctx) and not HasTimed(s) then tier = 4 end
        s.tier, s.rescue = tier, saved or nil
    end
    for i = 2, #stations do
        local s = stations[i]
        if s.kind == "turnin" then
            for _, o in ipairs(after and after[i] or {}) do
                if stations[o] and (stations[o].tier or 1) > s.tier then s.tier = stations[o].tier end
            end
        end
    end
end

-- Vorrang des Rundwegs aus den Stufen (s.tier) und dem Vorrang der Quests (after wie bei LR.Stations): eine frühe
-- Abgabe (s.early) hängt nur an den Zielen ihrer Quest → [Station] = Stationen, die davor stehen müssen
function LR.WayAfter(stations, after)
    local byTier = { {}, {}, {}, {} }
    for i = 2, #stations do
        local list = byTier[stations[i].tier or 1]
        list[#list + 1] = i
    end
    local out = {}
    for i = 2, #stations do
        local s = stations[i]
        local list, seen = {}, {}
        for _, o in ipairs(after and after[i] or {}) do
            if o ~= i and not seen[o] then seen[o], list[#list + 1] = true, o end
        end
        if not s.early then
            for t = 1, (s.tier or 1) - 1 do
                for _, o in ipairs(byTier[t]) do
                    if not seen[o] then seen[o], list[#list + 1] = true, o end
                end
            end
        end
        if #list > 0 then out[i] = list end
    end
    return out
end

local function Positions(order)
    local pos = {}
    for p, idx in ipairs(order) do pos[idx] = p end
    return pos
end

-- Kopie von order, in der das Element von Stelle from an Stelle to steht
local function MovedTo(order, from, to)
    local out = {}
    for k, v in ipairs(order) do out[k] = v end
    table.insert(out, to, table.remove(out, from))
    return out
end

-- Erste Stelle der gesammelten Abgaben: die erste Station ab Stufe 2, die keine frühe Abgabe ist (#order + 1: keine)
local function TailStart(stations, order)
    for p = 2, #order do
        local s = stations[order[p]]
        if (s.tier or 1) >= 2 and not s.early then return p end
    end
    return #order + 1
end

local function NewKey(now, before)
    for id in pairs(now or {}) do
        if not before[id] then return true end
    end
    return false
end

-- Die Strecke kürzen: nur die Länge zählt (ezCores Züge über opts.cost, weil die Abstände mit Rundgängen nicht
-- symmetrisch sind; der Vorrang bleibt)
local function Shorten(stations, order, dist, wayAfter, tick)
    if #order < 3 then return end
    local Route = R()
    local opts = { dist = dist, after = wayAfter, rounds = LR.ROUNDS,
        cost = function(o) return LR.OrderYards(stations, o, dist) end }
    Route.TwoOpt(stations, order, nil, nil, false, tick, opts)
    Route.Relocate(stations, order, opts, tick)
    LR.OrOpt(stations, order, dist, wayAfter, tick)
end

-- Restzeit einer Quest mit Zeitlimit (Sekunden) oder nil (unbekannt)
local function TimeLeft(q, ctx)
    return q.deadline and ctx.now and (q.deadline - ctx.now) or q.timeLeft
end

LR.TIMED_SAFE = 0.5     -- Zeitlimit: die Abgabe soll laut Schätzung nach höchstens diesem Anteil der Restzeit ankommen (Vermutung)

--[[
    Kommt in cand (voller Gang w) eine Abgabe mit Zeitlimit später an als vorher (before: LR.TimedArrivals) UND damit aus
    ihrer Reserve? Mit bekannter Restzeit zählt nur eine Ankunft nach LR.TIMED_SAFE der Restzeit (in der Reserve darf sie
    einer Quest weichen, die sonst grau würde und aus der Route fiele), mit unbekannter jede spätere. Strenger als nötig
    wäre LR.TimedLater wie bei den freiwilligen frühen Abgaben (EarlyChain, EarlyWay, EarlyCamp): dort kostet ein Nein
    nichts, hier eine Quest.
]]
local function TimedWorse(c, cand, w, before)
    for pos = 2, #cand do
        local t0 = before[cand[pos]]
        local t1 = w.times[pos] or 0
        if t0 and t1 > t0 + 1e-9 then
            local left = TimeLeft(c.stations[cand[pos]].quest, c.ctx)
            if not left or t1 > LR.TIMED_SAFE * left then return true end
        end
    end
    return false
end

--[[
    Eine Abgabe der ersten Runde nach vorn, weil ihre Quest sonst grau würde oder ihr Zeitlimit knapp ist (Kopf dieses
    Abschnitts): zuerst die Abgabe allein an die kürzeste Stelle hinter ihren Zielen, an der es reicht; sonst Ziele und
    Abgabe als Block. Genommen nur, wenn dadurch keine andere Quest grau wird oder zu spät kommt. c: { stations, dist, ctx,
    after, tick }. opts (freiwillig):
      safe      es reicht erst, wenn die Abgabe laut Schätzung nach höchstens so vielen Sekunden ankommt (Zeitlimit mit
                Reserve, LR.TIMED_SAFE)
      fallback  reicht es an keiner Stelle: die Stelle mit der frühesten Ankunft, wenn sie früher ist als jetzt
      asap      Restzeit unbekannt: unter allen Stellen (allein und als Block) die mit der frühesten Ankunft
    → true, wenn verschoben
]]
local function PullEarly(c, order, t, why, walk, opts)
    opts = opts or {}
    local stations, dist = c.stations, c.dist
    local s = stations[t]
    local id = s.quest and s.quest.id
    local pos = Positions(order)
    local cur, lo = pos[t], 2
    local objs = {}
    for _, o in ipairs(c.after and c.after[t] or {}) do
        if pos[o] then
            lo = math.max(lo, pos[o] + 1)
            objs[#objs + 1] = o
        end
    end
    local now = walk.times[cur] or math.huge
    -- cand mit der Abgabe an Stelle at → Yards, Ankunft, reicht es?; nil: eine andere Quest würde grau oder käme zu spät
    local function Good(cand, at)
        local w = LR.Walk(stations, cand, dist, c.ctx)
        if c.tick then c.tick(3 * #cand) end
        if NewKey(w.grey, walk.grey) or NewKey(w.late, walk.late) then return nil end
        local arrive = w.times[at] or math.huge
        local met = not (id and (w.grey[id] or w.late[id])) and (not opts.safe or arrive <= opts.safe)
        return LR.OrderYards(stations, cand, dist), arrive, met
    end
    local best, bestV, spare, spareT
    local function Take(cand, at)
        local y, arrive, met = Good(cand, at)
        if not y then return end
        if met then
            local v = opts.asap and arrive or y
            if not bestV or v < bestV - 1e-6 then best, bestV = cand, v end
        elseif not spareT or arrive < spareT - 1e-6 then
            spare, spareT = cand, arrive
        end
    end
    for p = lo, cur - 1 do Take(MovedTo(order, cur, p), p) end
    if (not best or opts.asap) and #objs > 0 then
        table.sort(objs, function(x, y) return pos[x] < pos[y] end)
        local inBlock, rest = { [t] = true }, {}
        for _, o in ipairs(objs) do
            -- ein Ziel mehrerer Quests bleibt, wo es ist (seine übrigen Abgaben hängen daran)
            if #LR.QuestsOf(stations[o]) <= 1 then inBlock[o] = true end
        end
        local block = {}
        for _, idx in ipairs(order) do
            if inBlock[idx] then block[#block + 1] = idx else rest[#rest + 1] = idx end
        end
        local had = s.early
        s.early = { why = why }     -- für die Prüfung des Vorrangs: hängt nur an den eigenen Zielen
        local wayAfter = LR.WayAfter(stations, c.after)
        -- Aufwand von OrderValid: alle Einträge des Vorrangs (zweites Review vom 19.12.2026, Befund 5 – vorher zählte der
        -- Takt nur die Länge der Reihenfolge)
        local links = 0
        for _, list in pairs(wayAfter) do links = links + #list end
        for at = 2, #rest + 1 do
            local cand = {}
            for k = 1, at - 1 do cand[#cand + 1] = rest[k] end
            for _, idx in ipairs(block) do cand[#cand + 1] = idx end
            for k = at, #rest do cand[#cand + 1] = rest[k] end
            if c.tick then c.tick(2 * #cand + links) end
            if OrderValid(cand, wayAfter) then Take(cand, at - 1 + #block) end
        end
        s.early = had
    end
    if opts.asap and best and not (bestV < now - 1e-6) then best = nil end
    if not best and opts.fallback and spare and spareT < now - 1e-6 then best = spare end
    if not best then return false end
    for k = 1, #order do order[k] = best[k] end
    s.early = { why = why }
    return true
end

local function Count(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

--[[
    Reichen die Plätze vor dem Stufenaufstieg nur knapp, hilft das Vorziehen je Quest (PullEarly) nicht: jede vorgezogene
    Abgabe schöbe eine andere hinter den Aufstieg. Dann weichen die normalen Abgaben (Gegenprüfung vom 19.12.2026): alle
    Abgaben, deren Quest grau würde oder schon deshalb vorgezogen ist, zusammen an den Anfang der gesammelten Abgaben (die
    mit weniger EP zuerst), dazu jede Abgabe, deren Quest dadurch erst grau würde; reicht das nicht, nur die noch grauen dorthin; sonst jede direkt hinter ihr letztes Ziel.
    Genommen wird die erste Möglichkeit, mit der weniger Quests grau werden und keine andere grau wird oder zu spät kommt.
    Eine Abgabe mit Zeitlimit kommt dabei nicht aus ihrer Reserve (TimedWorse; zweites Review vom 19.12.2026, Befund 4).
    turnin: [questID] = Station der Abgabe. → Zahl der Quests, die so nicht mehr grau werden
]]
local function GreyTogether(c, order, turnin)
    local stations, dist = c.stations, c.dist
    local walk = LR.Walk(stations, order, dist, c.ctx)
    local left, leftSet = {}, {}
    for id in pairs(walk.grey) do
        local t = turnin[id]
        if t and not LR.Held(stations[t].quest, c.ctx).grey then left[#left + 1], leftSet[t] = t, true end
    end
    if #left == 0 then return 0 end
    local all, allSet = {}, {}
    for i = 2, #stations do
        local s = stations[i]
        if leftSet[i] or (s.kind == "turnin" and s.tier == 2 and s.early and s.early.why == "grey") then
            all[#all + 1], allSet[i] = i, true
        end
    end
    local function Lo(cand, t)
        local pos, lo = Positions(cand), 2
        for _, o in ipairs(c.after and c.after[t] or {}) do
            if pos[o] then lo = math.max(lo, pos[o] + 1) end
        end
        return lo, pos[t]
    end
    -- list geschlossen an den Anfang der gesammelten Abgaben, wenig EP zuerst
    local function Front(list, set)
        local sorted, rest = {}, {}
        for _, t in ipairs(list) do sorted[#sorted + 1] = t end
        table.sort(sorted, function(a, b)
            -- zuerst, was jetzt rechtzeitig steht (das darf nicht grau werden), dann die grauen mit wenig EP zuerst
            local ga, gb = leftSet[a] and 1 or 0, leftSet[b] and 1 or 0
            if ga ~= gb then return ga < gb end
            local xa, xb = stations[a].xp or 0, stations[b].xp or 0
            if xa ~= xb then return xa < xb end
            return a < b
        end)
        for _, idx in ipairs(order) do
            if not set[idx] then rest[#rest + 1] = idx end
        end
        local at = TailStart(stations, rest)
        for _, t in ipairs(sorted) do at = math.max(at, (Lo(rest, t))) end
        local cand = {}
        for k = 1, at - 1 do cand[#cand + 1] = rest[k] end
        for _, t in ipairs(sorted) do cand[#cand + 1] = t end
        for k = at, #rest do cand[#cand + 1] = rest[k] end
        return cand
    end
    -- jede Abgabe aus list direkt hinter ihr letztes Ziel
    local function Asap(list)
        local cand, pos0 = {}, Positions(order)
        for k, v in ipairs(order) do cand[k] = v end
        local sorted = {}
        for _, t in ipairs(list) do sorted[#sorted + 1] = t end
        table.sort(sorted, function(a, b) return pos0[a] < pos0[b] end)
        for _, t in ipairs(sorted) do
            local lo, cur = Lo(cand, t)
            if lo < cur then cand = MovedTo(cand, cur, lo) end
        end
        return cand
    end
    local before = Count(walk.grey)
    local timed = LR.TimedArrivals(stations, order, walk)
    local pos0 = Positions(order)
    -- wird dabei eine andere Quest grau, die vorher rechtzeitig stand, gehört auch ihre Abgabe nach vorn
    local wide, wideSet = {}, {}
    for _, t in ipairs(all) do wide[#wide + 1], wideSet[t] = t, true end
    for _ = 1, #order do
        local w = LR.Walk(stations, Front(wide, wideSet), dist, c.ctx)
        if c.tick then c.tick(6 * #order) end
        local grew = false
        for id in pairs(w.grey) do
            local t = turnin[id]
            if t and not walk.grey[id] and not wideSet[t] then
                wide[#wide + 1], wideSet[t], grew = t, true, true
            end
        end
        if not grew then break end
    end
    for _, try in ipairs({ { Front(wide, wideSet), wide }, { Front(all, allSet), all }, { Front(left, leftSet), left },
        { Asap(all), all } }) do
        local cand = try[1]
        local w = LR.Walk(stations, cand, dist, c.ctx)
        if c.tick then c.tick(6 * #cand) end
        if Count(w.grey) < before and not NewKey(w.grey, walk.grey) and not NewKey(w.late, walk.late)
            and not TimedWorse(c, cand, w, timed) then
            for k = 1, #order do order[k] = cand[k] end
            -- das Merkmal „früh“ nur, wo die Abgabe wirklich nach vorn gerückt ist (zweites Review, Befund 3)
            local pos = Positions(cand)
            for _, t in ipairs(try[2]) do
                if pos[t] < pos0[t] then stations[t].early = { why = "grey" } end
            end
            return before - Count(w.grey)
        end
    end
    return 0
end

-- Abgaben mit Zeitlimit und Quests, die grau würden (Kopf dieses Abschnitts) → Zahl der vorgezogenen Abgaben
local function EarlyUrgent(c, order)
    local stations, n = c.stations, 0
    local turnin = {}       -- [questID] = Station der Abgabe (erste Runde)
    for i = 2, #stations do
        local s = stations[i]
        if s.kind == "turnin" and s.tier == 2 and s.quest and s.quest.id then turnin[s.quest.id] = i end
    end
    -- Zeitlimit (Gegenprüfung vom 19.12.2026): mit bekannter Restzeit soll die Abgabe laut Schätzung in der Reserve
    -- ankommen (LR.TIMED_SAFE – die Schätzung beruht auf Vermutungen wie LR.WORK), sonst so früh wie möglich; ist die
    -- Restzeit unbekannt, kommen Ziel und Abgabe so früh wie möglich („Quests je Weg“ zieht beide mit LR.TIMED_BONUS vor)
    for i = 2, #stations do
        local s = stations[i]
        local q = s.kind == "turnin" and s.tier == 2 and s.quest
        if q and q.timed then
            local walk = LR.Walk(stations, order, c.dist, c.ctx)
            local left = TimeLeft(q, c.ctx)
            if not left then
                -- das Merkmal „früh“ setzt PullEarly, und nur, wenn die Abgabe wirklich nach vorn rückt (zweites Review
                -- vom 19.12.2026, Befund 3 – vorher auch, wenn sie stehen blieb)
                if PullEarly(c, order, i, "timed", walk, { asap = true }) then n = n + 1 end
            else
                local safe = LR.TIMED_SAFE * left
                local arrive = walk.times[Positions(order)[i]] or math.huge
                if (q.id and walk.late[q.id]) or arrive > safe then
                    if PullEarly(c, order, i, "timed", walk, { safe = safe, fallback = true }) then n = n + 1 end
                end
            end
        end
    end
    local tried = {}
    for _ = 1, #order do
        local walk = LR.Walk(stations, order, c.dist, c.ctx)
        local ids = {}
        for id in pairs(walk.late) do ids[#ids + 1] = { id, "timed" } end
        for id in pairs(walk.grey) do
            if not walk.late[id] then ids[#ids + 1] = { id, "grey" } end
        end
        table.sort(ids, function(x, y) return x[1] < y[1] end)     -- feste Reihenfolge (pairs ist es nicht)
        local fixed = false
        for _, e in ipairs(ids) do
            local t = turnin[e[1]]
            if t and not tried[e[1]] and not LR.Held(stations[t].quest, c.ctx).grey then
                tried[e[1]] = true
                if PullEarly(c, order, t, e[2], walk) then
                    fixed, n = true, n + 1
                    break
                end
            end
        end
        if not fixed then break end
    end
    return n + GreyTogether(c, order, turnin)
end

-- Folgequest am weiteren Weg bei kleinem Umweg (Kopf dieses Abschnitts, Antwort 3) → Zahl der vorgezogenen Abgaben
local function EarlyChain(c, order)
    local stations, dist, n = c.stations, c.dist, 0
    local inLog = InLog(stations)
    for i = 2, #stations do
        local s = stations[i]
        if s.kind == "turnin" and s.tier == 2 and not s.early and s.next then
            local pos = Positions(order)
            local cur, lo = pos[i], 2
            for _, o in ipairs(c.after and c.after[i] or {}) do
                if pos[o] then lo = math.max(lo, pos[o] + 1) end
            end
            local tail = TailStart(stations, order)
            if cur >= tail then
                -- der Ort: diese Abgabe und die gesammelten Abgaben in ihrer Nähe (ein Ziel dort zählt nicht als „am Weg“)
                local place = { s }
                for k = tail, #order do
                    local x = stations[order[k]]
                    if x ~= s and x.kind == "turnin" and x.tier == 2 and WD(s, x) <= LR.COLLECT_NEAR then
                        place[#place + 1] = x
                    end
                end
                local cands = {}
                for p = lo, tail - 1 do
                    local d = Detour(dist, stations[order[p - 1]], s, stations[order[p]])
                    if d == d and d <= LR.COLLECT_WAY then cands[#cands + 1] = { p = p, d = d } end
                end
                table.sort(cands, function(x, y)
                    if x.d ~= y.d then return x.d < y.d end
                    return x.p < y.p
                end)
                local walk = LR.Walk(stations, order, dist, c.ctx)
                local timed = LR.TimedArrivals(stations, order, walk)
                for k = 1, math.min(#cands, LR.COLLECT_TRIES) do
                    local cand = MovedTo(order, cur, cands[k].p)
                    -- der weitere Weg: von der Abgabe bis zum ersten Halt nach den Zielen (der Weg zurück zählt mit)
                    local name = ChainOnWay(s, stations, cand, cands[k].p, math.min(tail + 1, #cand), c.ctx, inLog, c.tick,
                        place)
                    if name then
                        local w = LR.Walk(stations, cand, dist, c.ctx)
                        if not NewKey(w.grey, walk.grey) and not NewKey(w.late, walk.late)
                            and not LR.TimedLater(cand, w, timed) then
                            for m = 1, #order do order[m] = cand[m] end
                            s.early = { why = "chain", next = name, detour = math.max(0, cands[k].d) }
                            n = n + 1
                            break
                        end
                    end
                end
            end
        end
    end
    return n
end

-- Ein Besuch am Weg (Kopf dieses Abschnitts, Grund way) → Zahl der vorgezogenen Besuche
local function EarlyWay(c, order)
    local stations, dist, n = c.stations, c.dist, 0
    for _ = 1, LR.COLLECT_ROUNDS do
        local movedOne = false
        local tail = TailStart(stations, order)
        local last = tail - 1
        while last < #order and (stations[order[last + 1]].tier or 1) == 2 do last = last + 1 end
        local walk = LR.Walk(stations, order, dist, c.ctx)
        local timed = LR.TimedArrivals(stations, order, walk)
        local base = LR.OrderYards(stations, order, dist)
        local p = tail
        while p <= last and not movedOne do
            local q = p
            while q < last and WD(stations[order[q]], stations[order[q + 1]]) <= LR.COLLECT_NEAR do q = q + 1 end
            local pos = Positions(order)
            -- je Abgabe des Besuchs die erste Stelle hinter ihren Zielen (eine fertige Quest: gleich nach dem Anfang)
            local los = {}
            for m = p, q do
                local lo = 2
                for _, o in ipairs(c.after and c.after[order[m]] or {}) do
                    if pos[o] then lo = math.max(lo, pos[o] + 1) end
                end
                los[m] = lo
            end
            -- je Stelle zwischen zwei Halten vor den gesammelten Abgaben: die Abgaben des Besuchs, deren Ziele dort schon
            -- hinter dir liegen. Genommen wird die Stelle mit den meisten, bei gleich vielen die mit dem kleinsten Umweg
            local best
            for at = 2, tail - 1 do
                local ready = {}
                for m = p, q do
                    if los[m] <= at then ready[#ready + 1] = m end
                end
                if #ready > 0 then
                    local x, y = stations[order[at - 1]], stations[order[at]]
                    local d = Leg(dist, x, stations[order[ready[1]]]) + Leg(dist, stations[order[ready[#ready]]], y)
                        - Leg(dist, x, y)
                    if d == d and d <= LR.COLLECT_WAY
                        and (not best or #ready > #best.list or (#ready == #best.list and d < best.d - 1e-6)) then
                        best = { at = at, d = d, list = ready }
                    end
                end
            end
            if c.tick then c.tick(#order * (q - p + 1)) end
            if best then
                -- die Abgaben aus der Reihenfolge nehmen und an der Stelle einsetzen (sie liegt vor dem Besuch)
                local take, rest, piece, cand = {}, {}, {}, {}
                for _, m in ipairs(best.list) do take[m] = true end
                for k, v in ipairs(order) do
                    if take[k] then piece[#piece + 1] = v else rest[#rest + 1] = v end
                end
                for k = 1, best.at - 1 do cand[#cand + 1] = rest[k] end
                for _, v in ipairs(piece) do cand[#cand + 1] = v end
                for k = best.at, #rest do cand[#cand + 1] = rest[k] end
                local w = LR.Walk(stations, cand, dist, c.ctx)
                if base - LR.OrderYards(stations, cand, dist) >= -LR.COLLECT_WAY and not NewKey(w.grey, walk.grey)
                    and not NewKey(w.late, walk.late) and not LR.TimedLater(cand, w, timed) then
                    for _, v in ipairs(piece) do stations[v].early = { why = "way", detour = math.max(0, best.d) } end
                    for m = 1, #order do order[m] = cand[m] end
                    n, movedOne = n + 1, true
                end
            end
            p = q + 1
        end
        if not movedOne then break end
    end
    return n
end

--[[
    Ein ganzer Besuch vor den übrigen Zielen, weil die Strecke so kürzer ist (Kopf dieses Abschnitts, Grund camp; Antwort
    des Nutzers vom 19.12.2026, Nr. 18: „Ja, wenn kürzer (Empfohlen)“). Je Besuch der gesammelten Abgaben (direkt
    hintereinander, je höchstens LR.COLLECT_NEAR Yards), zu dessen Ort keine andere Abgabe der Route gehört: die Stellen vor
    den gesammelten Abgaben, an denen die Ziele ALLER seiner Quests schon hinter dir liegen. Je Stelle zählt nur der
    Unterschied des Wegs (Wegnehmen und Einsetzen, O(1)); die kürzesten (höchstens LR.COLLECT_TRIES) werden der Reihe nach
    geprüft, genommen wird die erste, mit der die ganze Strecke kürzer wird (um mehr als LR.CAMP_GAIN Yards), keine Quest
    grau wird und keine Abgabe mit Zeitlimit später ankommt. Der Besuch rückt nur als Ganzes und in seiner Folge, nie
    mitten in einen anderen Besuch, der schon vorn steht (zwei Abgaben hintereinander, höchstens LR.COLLECT_NEAR Yards); die
    Reihenfolge der Ziele bleibt. Was am Weg liegt (Umweg bis LR.COLLECT_WAY Yards), hat EarlyWay davor schon geholt.
    → Zahl der vorgezogenen Besuche; s.early = { why = "camp", saved (Yards) }
]]
LR.CAMP_GAIN = 1        -- Yards: so viel muss die Strecke mindestens kürzer werden (nur gegen Rundungsrauschen)

local function EarlyCamp(c, order)
    local stations, dist, n = c.stations, c.dist, 0
    local function S(k) return order[k] and stations[order[k]] or nil end
    for _ = 1, LR.COLLECT_ROUNDS do
        local movedOne = false
        local tail = TailStart(stations, order)
        local last = tail - 1
        while last < #order and (S(last + 1).tier or 1) == 2 do last = last + 1 end
        local walk, timed, base
        local pos = Positions(order)
        local p = tail
        while p <= last and not movedOne do
            local q = p
            while q < last and WD(S(q), S(q + 1)) <= LR.COLLECT_NEAR do q = q + 1 end
            -- die erste Stelle, an der die Ziele aller Quests des Besuchs hinter dir liegen
            local lo = 2
            for m = p, q do
                for _, o in ipairs(c.after and c.after[order[m]] or {}) do
                    if pos[o] then lo = math.max(lo, pos[o] + 1) end
                end
            end
            -- gehört zum Ort noch eine andere Abgabe (früh geholt, zweite Runde, anderer Besuch)? Dann sind nicht alle
            -- seine Quests fertig, und die Route kommt ohnehin noch einmal dorthin
            local whole = lo < tail
            for k = 2, whole and #order or 1 do
                local x = S(k)
                if (k < p or k > q) and x.kind == "turnin" then
                    for m = p, q do
                        if WD(S(m), x) <= LR.COLLECT_NEAR then whole = false break end
                    end
                end
                if not whole then break end
            end
            if c.tick then c.tick(#order * (q - p + 1)) end
            if whole then
                local first, lastS = S(p), S(q)
                local out = Leg(dist, S(p - 1), first) + (S(q + 1) and (Leg(dist, lastS, S(q + 1)) - Leg(dist, S(p - 1), S(q + 1))) or 0)
                local cands = {}
                for at = lo, tail - 1 do
                    local x, y = S(at - 1), S(at)
                    -- nie mitten in einen Besuch, der schon vorn steht (EarlyWay, EarlyCamp in einer Runde davor): dessen
                    -- Ort stünde sonst zweimal in der Route (drittes Review vom 19.12.2026, Befund 1)
                    local inside = x.kind == "turnin" and y.kind == "turnin" and WD(x, y) <= LR.COLLECT_NEAR
                    local gain = out - (Leg(dist, x, first) + Leg(dist, lastS, y) - Leg(dist, x, y))
                    if not inside and gain == gain and gain > LR.CAMP_GAIN and gain < math.huge then
                        cands[#cands + 1] = { at = at, gain = gain }
                    end
                end
                table.sort(cands, function(x, y)
                    if x.gain ~= y.gain then return x.gain > y.gain end
                    return x.at < y.at
                end)
                for k = 1, math.min(#cands, LR.COLLECT_TRIES) do
                    if not walk then
                        walk = LR.Walk(stations, order, dist, c.ctx)
                        timed = LR.TimedArrivals(stations, order, walk)
                        base = LR.OrderYards(stations, order, dist)
                    end
                    local cand = Spliced(order, p, q, cands[k].at, false)
                    local w = LR.Walk(stations, cand, dist, c.ctx)
                    local saved = base - LR.OrderYards(stations, cand, dist)
                    if c.tick then c.tick(5 * #cand) end
                    if saved > LR.CAMP_GAIN and not NewKey(w.grey, walk.grey) and not NewKey(w.late, walk.late)
                        and not LR.TimedLater(cand, w, timed) then
                        for m = p, q do stations[order[m]].early = { why = "camp", saved = saved } end
                        for m = 1, #order do order[m] = cand[m] end
                        n, movedOne = n + 1, true
                        break
                    end
                end
            end
            p = q + 1
        end
        if not movedOne then break end
    end
    return n
end

--[[
    Kürzester Rundweg (Kopf dieses Abschnitts) → Reihenfolge der Indizes (1 = Anfang), Vorrang des Rundwegs (für Glätten,
    Entkreuzen und Sammeln danach). after: Vorrang der Quests wie bei LR.Stations. Setzt je Station s.tier, an einer
    frühen Abgabe s.early und an einem mitgenommenen Halt s.pickup.
]]
function LR.Loop(stations, after, dist, ctx, tick)
    for i = 2, #stations do
        local s = stations[i]
        s.tier, s.early, s.pickup = nil, nil, nil
    end
    local rescue, onWay
    local function Build()
        LR.WayTiers(stations, after, ctx, onWay, rescue)
        local wayAfter = LR.WayAfter(stations, after)
        local order = LR.Insertion(stations, { dist = dist, after = wayAfter }, tick)
        Shorten(stations, order, dist, wayAfter, tick)
        return order, wayAfter
    end
    local order, wayAfter = Build()
    -- zweite Runde: eine schwere Quest, die hinter allen Abgaben der ersten Runde grau würde, fiele aus der Route
    -- (LR.Prune) – sie zählt darum zur ersten Runde, und ihre Abgabe kommt wie jede andere vor den Stufenaufstieg
    -- (EarlyUrgent; Gegenprüfung vom 19.12.2026, Entscheidung des Nutzers vom 17.11.2026). Nach jedem Neubau noch einmal
    -- geprüft (zweites Review vom 19.12.2026, Befund 1): die EP einer geretteten Quest kommen jetzt früher, dadurch kann
    -- die nächste Quest der zweiten Runde grau werden – höchstens so oft, wie es Abgaben gibt (jeder Durchgang rettet
    -- mindestens eine Quest mehr; auch eine normale oder eine mit Zeitlimit, die einen Halt mit einer schweren teilt –
    -- drittes Review vom 19.12.2026, Befund 3: LR.WayTiers zählt jede Quest in rescue)
    local turnins = 0
    for i = 2, #stations do
        if stations[i].kind == "turnin" then turnins = turnins + 1 end
    end
    local function Rescue()
        for _ = 1, turnins do
            local walk = LR.Walk(stations, order, dist, ctx)
            if tick then tick(3 * #order) end
            local new = false
            for i = 2, #stations do
                local s = stations[i]
                local q = s.kind == "turnin" and s.tier == 3 and s.quest
                if q and q.id and walk.grey[q.id] and not LR.Held(q, ctx).grey and not (rescue and rescue[q.id]) then
                    rescue = rescue or {}
                    rescue[q.id], new = true, true
                end
            end
            if not new then break end
            order, wayAfter = Build()
        end
    end
    Rescue()
    -- graue Ziele am Weg der ersten Runde: mitnehmen statt in die zweite Runde
    local found, any = {}, false
    local tail = TailStart(stations, order)
    for i = 2, #stations do
        local s = stations[i]
        if s.kind == "obj" and s.tier == 3 and not Elsewhere(s, ctx) then
            local greyOnly = true
            for _, q in ipairs(LR.QuestsOf(s)) do
                if LR.Held(q, ctx).first then greyOnly = false end
            end
            if greyOnly then
                local best
                for p = 2, tail do
                    local d = Detour(dist, stations[order[p - 1]], s, order[p] and stations[order[p]] or nil)
                    if d == d and (not best or d < best) then best = d end
                end
                if best and best <= LR.PICKUP then found[i], any = math.max(0, best), true end
            end
        end
    end
    if any then
        onWay = found
        order, wayAfter = Build()
        -- ein mitgenommenes graues Ziel bringt seine Abgabe (und ihre EP) in die erste Runde: dieselbe Prüfung noch einmal
        Rescue()
    end
    -- mitnehmen, was am Weg liegt, wie bisher (LR.Pickup) – mit dem Vorrang des Rundwegs
    if #order > 2 then LR.Pickup(stations, order, dist, ctx, wayAfter, tick) end
    -- der Umweg eines mitgenommenen grauen Ziels: an seiner Stelle in der Reihenfolge, wie sie jetzt steht – found nennt
    -- den Umweg in der Reihenfolge vor dem Neubau, und nach einer weiteren Rettung (Rescue) steht das Ziel zwischen anderen
    -- Halten (drittes Review vom 19.12.2026, Befund 5)
    local pos = onWay and Positions(order)
    for i, d in pairs(onWay or {}) do
        local p = pos[i]
        if p then
            local now = Detour(dist, stations[order[p - 1]], stations[i], order[p + 1] and stations[order[p + 1]] or nil)
            if now == now and now < math.huge then d = math.max(0, now) end
        end
        stations[i].pickup = d
    end
    -- frühe Abgaben: Zeitlimit und Grau, Folgequest bei kleinem Umweg, Ort am Weg, ganzer Besuch bei kürzerer Strecke.
    -- Eine gerettete schwere Quest, deren Abgabe schon früh genug stand, bekommt kein Merkmal „früh“ (zweites Review vom
    -- 19.12.2026, Befund 3): sie steht bei den gesammelten Abgaben; ihren Grund nennt s.rescue (LR.LoopLines)
    local c = { stations = stations, dist = dist, ctx = ctx, after = after, tick = tick }
    local early = EarlyUrgent(c, order) + EarlyChain(c, order) + EarlyWay(c, order) + EarlyCamp(c, order)
    if early > 0 then wayAfter = LR.WayAfter(stations, after) end
    return order, wayAfter
end

--[[
    Grund je früher Abgabe auf der fertigen Reihenfolge: eine Abgabe der ersten Runde vor dem letzten Ziel der ersten
    Runde trägt s.early (der Grund aus LR.Loop; fehlt er, etwa nach dem Sammeln, „am Weg“ mit ihrem Umweg bzw. „order“,
    die kürzere Strecke); jede andere verliert es. → Zahl der frühen Abgaben
]]
function LR.EarlyReasons(stations, order, dist)
    local lastObj, n = 0, 0
    for p = 2, #order do
        local s = stations[order[p]]
        if s.kind == "obj" and (s.tier or 1) == 1 then lastObj = p end
    end
    for p = 2, #order do
        local s = stations[order[p]]
        if s.kind == "turnin" then
            local why = s.early and s.early.why
            if (s.tier or 2) == 2 and (why == "grey" or why == "timed") then
                -- Grau und Zeitlimit gelten auch am Anfang der gesammelten Abgaben (vor den übrigen Abgaben)
                n = n + 1
            elseif (s.tier or 2) == 2 and p < lastObj then
                if not s.early then
                    local d = s.pickup or Detour(dist, stations[order[p - 1]], s, stations[order[p + 1]])
                    s.early = (d == d and d <= LR.COLLECT_WAY) and { why = "way", detour = math.max(0, d) } or { why = "order" }
                end
                n = n + 1
            else
                s.early = nil
            end
        end
    end
    return n
end

--[[
    Nach dem Zusammenlegen überschneidender Ziele (LR.JoinAreas) noch einmal entkreuzen (Prüfung vom 19.12.2026, E2-5 und
    E3-P4): aus den Schritten wieder Stationen, Reihenfolge, Abstände und Vorrang (die Ziele mit offenem Teilziel je
    Abgabe, dazu die Stufen des Rundwegs), dann LR.Uncross. steps wird an Ort und Stelle neu geordnet. → Zahl der Züge
]]
function LR.UncrossSteps(steps, ctx, tick)
    local stations, order = { ctx.start }, { 1 }
    for _, s in ipairs(steps) do
        stations[#stations + 1] = s
        order[#order + 1] = #stations
    end
    if #order < 4 then return 0 end
    local dist = LR.DistanceTable(stations, tick)
    local after = {}
    for i = 2, #stations do
        local t = stations[i]
        if t.kind == "turnin" then
            local list = {}
            for j = 2, #stations do
                local open = LR.OpenQuestsOf(stations[j])
                for _, q in ipairs(LR.QuestsOf(t)) do
                    if q.id and open[q.id] then list[#list + 1] = j break end
                end
            end
            if #list > 0 then after[i] = list end
        end
    end
    local moved = LR.Uncross(stations, order, dist, ctx, LR.WayAfter(stations, after), tick)
    if moved > 0 then
        for pos = 2, #order do steps[pos - 1] = stations[order[pos]] end
    end
    return moved
end

local EARLY_TEXT = { way = "ROUTE_HERE_EARLY_WAY", grey = "ROUTE_HERE_EARLY_GREY", timed = "ROUTE_HERE_EARLY_TIMED",
    chain = "ROUTE_HERE_EARLY_CHAIN", camp = "ROUTE_HERE_EARLY_CAMP" }

-- Zeile für den Tooltip einer frühen Abgabe des Rundwegs (LR.StopLines) → Text oder nil
function LR.EarlyLine(s)
    local early = type(s) == "table" and s.kind == "turnin" and s.early
    local key = early and EARLY_TEXT[early.why]
    if not key then return nil end
    local L = ns.L
    if early.why == "way" then return L[key]:format(math.floor((early.detour or 0) + 0.5)) end
    if early.why == "chain" then return L[key]:format(tostring(early.next or "?")) end
    if early.why == "camp" then return L[key]:format(math.floor((early.saved or 0) + 0.5)) end
    return L[key]
end

-- Grund einer frühen Abgabe für die Prüfschritte (deutsch wie alle Diagnosen) → Text oder nil
local EARLY_CHECK = { way = "liegt am Weg (Umweg %s Yd)", grey = "Quest würde sonst grau", timed = "Zeitlimit",
    chain = "schaltet „%s“ frei, Ziel am weiteren Weg, kleiner Umweg", order = "so ist die Strecke kürzer",
    camp = "ganzer Besuch, alle Quests des Orts fertig, Strecke %s Yd kürzer" }
function LR.EarlyCheckText(s)
    local early = type(s) == "table" and s.early
    if not early then return nil end
    local text = EARLY_CHECK[early.why] or tostring(early.why)
    if early.why == "way" then text = text:format(tostring(early.detour and math.floor(early.detour + 0.5) or "?"))
    elseif early.why == "chain" then text = text:format(tostring(early.next or "?"))
    elseif early.why == "camp" then text = text:format(tostring(early.saved and math.floor(early.saved + 0.5) or "?")) end
    return "früh vor dem letzten Ziel: " .. text
end

-- Zeilen „Warum an dieser Stelle“ des Rundwegs (LR.WhyHere): gesammelte Abgabe nach den Zielen, zweite Runde → Liste
function LR.LoopLines(s, ctx)
    local out, L = {}, ns.L
    if type(s) ~= "table" or not (ctx and ctx.order == "way") then return out end
    -- eine schwere Quest, die in der zweiten Runde grau würde, zählt zur ersten (LR.WayTiers: rescue)
    if s.rescue and s.tier ~= 3 then out[#out + 1] = L.ROUTE_HERE_RESCUE end
    if s.tier == 3 then
        out[#out + 1] = L.ROUTE_HERE_ROUND2
    elseif s.kind == "turnin" and s.tier == 2 and not s.early then
        out[#out + 1] = L.ROUTE_HERE_WAY_TAIL
    end
    return out
end

-- Name der Reihenfolge für die Prüfschritte (deutsch wie alle Diagnosen)
local ORDER_CHECK = { way = "Kürzester Rundweg", quests = "Quests je Weg", xp = "Erfahrung je Zeit" }
function LR.OrderCheckText(order) return ORDER_CHECK[order or LR.Order()] or tostring(order) end

---------------------------------------------------------------------------
-- Haken „Zielverfolgung“ im Menü der Leveling-Route (Antwort des Nutzers vom 19.12.2026, Nr. 12)
---------------------------------------------------------------------------

--[[
    Derselbe Schalter wie ezMaps „Zielverfolgung einschalten“ (wayTrack, ab Werk aus) – kein eigener Wert in ezQuest.
    Gelesen über ezMaps Schnittstelle (WaypointTracking, LR.ArrowOn), gesetzt über ezCores Weg für die Schalter der Module
    (Core.Intro.Set mit { "ezMap", "wayTrack" }: Blizzards Setting-Objekt, das Kästchen auf ezMaps Seite zieht nach).
    Im Kampf lehnt ezCores Weg ab (mit einem Satz über „die Einführung“): LR.SetTrack sagt es darum selbst
    (Core.CombatNotice mit ROUTE_TRACK_WHAT, „… kommt gleich nach dem Kampf.“) und holt den Klick nach dem Kampf nach. Beim Einschalten gilt der Schalter gleich für die schon
    gesetzte Markierung der Route (LR.TrackMarked) – sonst passierte sichtbar nichts, bis die Route weiterrückt
    (Gegenprüfung vom 19.12.2026). Läuft ezMap nicht (oder fehlt ezCores Weg), ist der Haken grau, und der Tooltip nennt
    den Grund.
      LR.TrackState()  → true | false | nil (nil: nicht schaltbar), Grund ("nomap" | "nocore")
      LR.SetTrack(an)  → true, wenn danach so gesetzt (im Kampf false: wird nachgeholt)
      LR.TrackMarked() → true, wenn die Markierung der Route neu gesetzt wurde (ezMap schaltet dabei die Verfolgung ein)
      LR.AddTrackToggle(root) → der Menüeintrag
]]
LR.TRACK_ENTRY = { "ezMap", "wayTrack" }

function LR.TrackState()
    local on = LR.ArrowOn()
    if on == nil then return nil, "nomap" end
    local Intro = Core.Intro
    if not (type(Intro) == "table" and type(Intro.Set) == "function") then return nil, "nocore" end
    return on
end

function LR.TrackMarked()
    local st = LR.State()
    if not (st and st.following and st.marked) then return false end
    local api = Core.API("ezMap")
    if not (api and type(api.WaypointOwner) == "function" and api.WaypointOwner() == LR.OWNER) then return false end
    return LR.SetMark(st.marked, true) == true
end

function LR.SetTrack(on)
    if LR.TrackState() == nil then return false end
    if Core.InCombat() then
        Core.CombatNotice(ns, ns.L.ROUTE_TRACK_WHAT, "later")    -- ezCores eine Meldung (T18-1)
        ns.AfterCombat(function() ns.Try("LevelRouteTrack", LR.SetTrack, on) end, "levelRouteTrack")
        return false
    end
    local ok, done = pcall(Core.Intro.Set, LR.TRACK_ENTRY, on == true)
    if not ok then
        ns.Error(done, "LR.SetTrack")
        return false
    end
    local set = done == true and LR.ArrowOn() == (on == true)
    if set and on == true then LR.TrackMarked() end
    return set
end

function LR.AddTrackToggle(root)
    local L, Menu = ns.L, Core.Menu
    local state, why = LR.TrackState()
    local entry = Menu.Toggle(root, L.ROUTE_TRACK, function() return LR.ArrowOn() == true end, function(on)
        LR.SetTrack(on)
        return Menu.Refresh()
    end)
    local tip = L.ROUTE_TRACK_TIP
    if state == nil then
        tip = tip .. "\n\n" .. (why == "nomap" and L.ROUTE_TRACK_NOMAP or L.ROUTE_TRACK_NOCORE)
        -- ausgrauen (Blizzards SetEnabled am Menüeintrag; kennt er es nicht, bleibt er ohne Wirkung klickbar)
        if type(entry) == "table" and type(entry.SetEnabled) == "function" then pcall(entry.SetEnabled, entry, false) end
    end
    Menu.Tip(entry, L.ROUTE_TRACK, tip)
    return entry
end

-- Umstellung des alten Standards (ns.MigrateRouteOrder1912): einmal sagen, was jetzt gilt und wo es zurückgeht → true,
-- wenn gemeldet. Der Hinweis hängt am gespeicherten Merker db.routeOrder1912Was, nicht an der Sitzung der Umstellung
-- (Review und Gegenprüfung vom 19.12.2026): wer die Leveling-Route beim ersten Einloggen nach dem Update aus hat, liest
-- ihn, sobald er sie einschaltet – auch Tage später. Danach ist der Merker weg; steht inzwischen eine eigene Wahl da,
-- fällt er ohne Zeile weg.
function LR.SayOrderSwitched()
    local db = ns.db
    if not (type(db) == "table" and db.routeOrder1912Was) or not ns.Enabled("levelRoute") then return false end
    db.routeOrder1912Was = nil
    if ns.S.routeOrder ~= ns.DEFAULTS.routeOrder then return false end
    local L = ns.L
    ns.Print(L.ROUTE_ORDER_SWITCHED .. " " .. Core.SettingsPathText("ezQuest", "OPT_HEADER_ROUTE", "OPT_routeOrder", L))
    return true
end
ns.OnReady(function() LR.SayOrderSwitched() end)
ns.OnSettingChanged(function(key)
    if key == "levelRoute" then LR.SayOrderSwitched() end
end)

---------------------------------------------------------------------------
-- Prüfschritt „route“ (/ez debug pruefe route; nur mit Entwicklerschalter, Ausgabe deutsch)
---------------------------------------------------------------------------

local function Yd(d) return d and d < math.huge and math.floor(d + 0.5) or nil end

LR.CHECK_SHOWN = 12     -- so viele Halte nennt der Prüfschritt einzeln (die Prüfungen von Zone und Vorrang gelten für alle)

-- Name einer Zone für den Prüfschritt (deutsch wie alle Diagnosen; der Name kommt vom Client)
local function ZoneName(z)
    if not z then return "Zone unbekannt" end
    local name = Core.MapName and Core.MapName(z)
    return type(name) == "string" and name ~= "" and name or ("Karte " .. tostring(z))
end

--[[
    Zone und Vorrang je Halt für den Prüfschritt „route“ (Spieltest vom 06.12.2026: Zone zuerst, Abgabe nach den Zielen,
    Händler nur optional) → Text. Abgabe: „nach den Zielen (Schritt …)“, „fertig“ (keine Ziele mehr offen) oder
    „VERLETZT: Ziel in Schritt …“ bzw. „unfertig, kein Ziel in der Route“; Ziel: wo seine Abgabe steht; optionaler Halt:
    sein Umweg
]]
function LR.CheckStep(steps, n)
    local s = steps[n]
    if s.optional then
        return ("optional (fast am Weg, Umweg %s Yd); Markierung und Pfeil führen weiter"):format(tostring(Yd(s.detour) or "?"))
    end
    if s.kind == "obj" then
        local at = {}
        for id in pairs(LR.OpenQuestsOf(s)) do
            for k = 1, #steps do
                local t = steps[k]
                if t.kind == "turnin" then
                    for _, q in ipairs(LR.QuestsOf(t)) do
                        if q.id == id then at[#at + 1] = k end
                    end
                end
            end
        end
        table.sort(at)
        return #at > 0 and ("Ziel, Abgabe in Schritt " .. table.concat(at, ", ")) or "Ziel"
    end
    if s.kind ~= "turnin" then return "Abstecher" end
    local parts = {}
    for _, q in ipairs(LR.QuestsOf(s)) do
        local before, after = {}, {}
        for k = 1, #steps do
            if k ~= n and LR.OpenQuestsOf(steps[k])[q.id] then
                if k < n then before[#before + 1] = k else after[#after + 1] = k end
            end
        end
        local text
        if #after > 0 then
            text = "VERLETZT: Ziel in Schritt " .. table.concat(after, ", ")
        elseif #before > 0 then
            text = "nach den Zielen (Schritt " .. table.concat(before, ", ") .. ")"
        elseif Core.QuestReady(q.id) then
            text = "fertig"
        else
            text = "unfertig, kein Ziel in der Route"
        end
        parts[#parts + 1] = #LR.QuestsOf(s) > 1 and (tostring(q.title) .. ": " .. text) or text
    end
    return table.concat(parts, "; ")
end

-- Halte der Route mit Weg, Ankunft und Gewinn, dazu der Pfeil (Rand oder Mitte) und ob der Client Annahmeorte nennt;
-- seit dem Spieltest vom 06.12.2026 je Halt Zone und Vorrang, dazu „Zone zuerst“ und „Abgabe nach den Zielen“ über alle
function LR.CheckRoute(out)
    out("Reihenfolge der Route", LR.OrderCheckText())
    out("Neu rechnen nach Annehmen, Abgeben, Ziel erfüllt",
        ns.Enabled("routeAuto") and (LR.REFRESH_DELAY .. " s später") or "aus (Route automatisch berechnen)")
    local B = ns.Blobs
    out("Blizzards Flächen beantwortet", B and B.answered == true or false)
    local state = LR.State()
    if not state then return out("Route", "keine – erst „Route berechnen“ (Zahnrad am Questlog)") end
    local ctx = state.ctx or LR.Context()
    local here = LR.Here()
    out("Diese Route gerechnet mit", LR.OrderCheckText(state.ctx and state.ctx.order))
    out("Schritte", #state.steps)
    -- Kreuzungen der Strecke und Weg über alle Schritte (Prüfung vom 19.12.2026, E3-P4: vorher nannte sie kein Prüfschritt)
    do
        local st, ord = { here or (ctx and ctx.start) }, { 1 }
        for _, s in ipairs(state.steps) do
            if not s.optional then
                st[#st + 1] = s
                ord[#ord + 1] = #st
            end
        end
        if st[1] then
            out("Kreuzungen der Strecke", LR.Crossings(st, ord))
            local yards = 0
            for k = 2, #st do
                local d = WD(LR.Exit(st[k - 1]), LR.Spot(st[k]))
                if d < math.huge then yards = yards + d end
            end
            out("Weg über alle Schritte", math.floor(yards + 0.5) .. " Yd")
        end
    end
    -- Halte „Dungeon X“ am Eingang (P3-ezQuest-02, Schalter „Dungeon-Quests einplanen“)
    local dungeons, dungeonOut = {}, 0
    for _, st in ipairs(state.steps) do
        if st.dungeon then dungeons[#dungeons + 1] = tostring(st.name) .. " (" .. tostring(st.src) .. ")" end
    end
    for _, e in ipairs(state.outside or {}) do
        if e.reason == "dungeon" or e.reason == "noentrance" then dungeonOut = dungeonOut + 1 end
    end
    out("Dungeon-Quests einplanen", ns.Enabled("routeDungeon") and "an" or "aus")
    out("Halte am Dungeon-Eingang", #dungeons > 0 and table.concat(dungeons, ", ") or "keine")
    out("Dungeon-Quests unter „Nicht in der Route“", dungeonOut)
    -- Ziele, die ohne Angabe von Questie als im Dungeon gelten (LR.InDungeon; Befund P2-ezQuest-R1-4): liegen sie im
    -- Spiel draußen, ist das die bekannte Einschränkung ohne Questie
    local guessed, seen = {}, {}
    local function Guess(q)
        if q and not seen[q] then
            seen[q] = true
            guessed[#guessed + 1] = tostring(q.title or q.id)
        end
    end
    for _, st in ipairs(state.steps) do
        if st.dungeon then
            for _, part in ipairs(st.parts or {}) do if part.guessed then Guess(part.quest) end end
        end
    end
    for _, e in ipairs(state.outside or {}) do
        if e.quest and e.quest.dungeonGuess and (e.reason == "dungeon" or e.reason == "noentrance") then Guess(e.quest) end
    end
    out("Dungeon-Ziele ohne Ortsangabe von Questie (angenommen)", #guessed > 0 and table.concat(guessed, ", ") or "keine")
    -- Abgaben laut Spiel auf einer anderen Karte als der deiner Zone (P3-ezQuest-11: GetQuestUiMapID, LR.ClientTurnIn)
    local farTurnins, ownZone = {}, ctx and ctx.zone
    for _, st in ipairs(state.steps) do
        if st.kind == "turnin" and st.src == "client" and LR.StepZone(st) ~= ownZone then
            farTurnins[#farTurnins + 1] = ZoneName(LR.StepZone(st))
        end
    end
    out("Abgabe laut Spiel außerhalb der Zone", #farTurnins > 0 and table.concat(farTurnins, ", ") or "keine")
    -- Zone zuerst und Abgabe nach den Zielen über alle Schritte (Spieltest vom 06.12.2026)
    local zones, counts, lastZone = {}, {}, false
    for _, st in ipairs(state.steps) do
        local z = LR.StepZone(st)
        if z ~= lastZone then
            zones[#zones + 1] = z or false
            lastZone = z
        end
        counts[#zones] = (counts[#zones] or 0) + 1
    end
    local seq = {}
    for k, z in ipairs(zones) do seq[#seq + 1] = ZoneName(z or nil) .. " (" .. counts[k] .. ")" end
    out("Zonen der Route in Reihenfolge", #seq > 0 and table.concat(seq, ", dann ") or "keine")
    -- geprüft gegen die Zone, nach der zuletzt geordnet wurde: nach dem Einfügen einer Quest die, in der du dann standest
    -- (LR.Insert), nicht die der Rechnung – sonst meldete der Prüfschritt nach einem Zonenwechsel fälschlich „nein“ (Fund
    -- P1-ezQuest-R1-5 der Gegenprüfung vom 14.12.2026)
    local zone = state.orderZone or (ctx and ctx.zone)
    local computed = ctx and ctx.zone
    out("Eigene Zone der Reihenfolge", ZoneName(zone) .. ((computed and computed ~= zone)
        and (" (seit dem Einfügen einer Quest; gerechnet für " .. ZoneName(computed) .. ")") or ""))
    local zoneOk, zoneAt = LR.ZoneOk(state.steps, nil, zone)
    out("Zone zuerst, kein Hin und Her", zoneOk and "ja" or ("nein, ab Schritt " .. tostring(zoneAt)))
    local bad
    for k = 1, #state.steps do
        if state.steps[k].kind == "turnin" and LR.CheckStep(state.steps, k):find("VERLETZT", 1, true) then bad = bad or k end
    end
    out("Abgabe nach allen Zielen", bad and ("nein, Schritt " .. bad) or "ja")
    local _, nextAt = LR.Next(state.steps)
    out("Markierung und Pfeil führen zu Schritt", nextAt or "keinem")
    -- Kosten je Halt = Gewinn × Ankunft (die Bewertung der Route ist ihre Summe samt Strafen; Kopf der Datei)
    local prev, t, total = here or (ctx and ctx.start), 0, 0
    for n = 1, math.min(LR.CHECK_SHOWN, #state.steps) do
        local s = state.steps[n]
        local from = LR.Exit(prev)
        local d = s.region and LR.RegionReach(s.region, from) or WD(from, LR.Spot(s))
        if d < math.huge then t = t + d / LR.SPEED end
        t = t + (s.work or 0)
        local gain = ctx and LR.Gain(s, ctx.level, ctx) or 0
        total = total + gain * t
        local extra = s.pickup and (", mitgenommen (Umweg " .. Yd(s.pickup) .. " Yd)") or ""
        -- Kürzester Rundweg: Grund einer frühen Abgabe, zweite Runde
        local early = LR.EarlyCheckText(s)
        if early then extra = extra .. ", " .. early end
        if s.tier == 3 and ctx and ctx.order == "way" then extra = extra .. ", zweite Runde" end
        if s.rescue and s.tier ~= 3 and ctx and ctx.order == "way" then extra = extra .. ", erste Runde (würde in der zweiten grau)" end
        out(n .. ". " .. LR.StepText(s), ("Weg %s Yd, Ankunft %s, Gewinn %s, Kosten %s%s; %s; %s"):format(
            tostring(Yd(d) or "?"), Core.Seconds(math.floor(t + 0.5)), Core.Decimal(gain, 2), Core.Decimal(gain * t, 1),
            extra, ZoneName(LR.StepZone(s)), LR.CheckStep(state.steps, n)))
        prev = s
    end
    out("Kosten der ersten " .. math.min(LR.CHECK_SHOWN, #state.steps) .. " Halte (Summe Gewinn × Ankunft)",
        Core.Decimal(total, 1))
    local s = LR.Next(state.steps)
    if s then
        local regions = LR.StepRegions(s)
        local spot, mode, _, edge = LR.ArrowSpot(s, here)
        out("Pfeil", mode == "edge" and "nächster Rand der blauen Fläche" or mode == "center" and "Mitte der blauen Fläche"
            or "laufender Punkt (keine blaue Fläche)")
        if regions then
            out("Blaue Flächen des Schritts", #regions)
            if mode == "edge" then out("Bis zum Rand", (Yd(edge) or "?") .. " Yd") end
        end
        if spot and spot.map then
            out("Ziel des Pfeils", ("%s %.1f / %.1f"):format(tostring(spot.map), (spot.x or 0) * 100, (spot.y or 0) * 100))
        end
    end
    -- Annahmeorte laut Client (Vorbereitung, nicht eingeplant): nennt Forever Quests, die noch nicht im Log stehen?
    local api = rawget(_G, "C_QuestLine")
    local map = Core.PlayerPosition()
    if type(api) == "table" and type(api.GetAvailableQuestLines) == "function" and map then
        local ok, lines = pcall(api.GetAvailableQuestLines, map)
        if not ok then
            out("Angebotene Quests laut Client", "Fehler: " .. tostring(lines))
        elseif Core.IsSecret(lines) then
            out("Angebotene Quests laut Client", lines)
        else
            out("Angebotene Quests laut Client", type(lines) == "table" and #lines or "keine Antwort")
        end
    else
        out("Angebotene Quests laut Client", "keine Abfrage")
    end
end

--[[
    Spielprüfung „routeweg“ (Spieltest vom 24.12.2026, Dämmerwald: Rückweg im Süden, Luftlinie über die Hügel im Norden,
    Abgabe in einer anderen Zone am Ende): jeder Schritt mit Art, Runde, Ort auf seiner Karte, Luftlinie vom vorigen und
    offenen Quests – genug, um die Reihenfolge in einer Prüfung nachzustellen. Dazu jede Kehrtwende (der Weg knickt um
    mehr als LR.TURN_CHECK Grad zurück) und für Schritte in einer anderen Zone die Flugpunkte deiner Karte laut Blizzards
    Weltkarte (C_TaxiMap.GetTaxiNodesForMap, entdeckt oder nicht). Deutsch wie alle Diagnosen.
]]
LR.TURN_CHECK = 120     -- Grad: so scharf muss der Weg zurückknicken, damit der Prüfschritt „Kehrtwende“ meldet

local function Pct(v) return v and ("%.1f"):format(v * 100) or "?" end

function LR.CheckRouteWay(out)
    local state = LR.State()
    if not state then return out("Route", "keine – erst „Route berechnen“ (Zahnrad am Questlog)") end
    local ctx = state.ctx or LR.Context()
    out("Reihenfolge der Route", LR.OrderCheckText(ctx and ctx.order))
    local here = LR.Here() or (ctx and ctx.start)
    out("Start", here and ("Karte %s, %s / %s"):format(tostring(here.map), Pct(here.x), Pct(here.y)) or "unbekannt")
    local pts, prev, total = {}, here, 0
    local function P(spot) return spot and World(spot) and { x = spot.wx, y = spot.wy } or false end
    pts[1] = P(here)
    for n, s in ipairs(state.steps) do
        local spot = LR.Spot(s)
        local d = prev and WD(LR.Exit(prev), spot) or math.huge
        if d < math.huge then total = total + d end
        local ids = {}
        for id in pairs(LR.OpenQuestsOf(s)) do ids[#ids + 1] = id end
        table.sort(ids)
        local q = {}
        for _, x in ipairs(LR.QuestsOf(s)) do q[#q + 1] = tostring(x.id) end
        local early = LR.EarlyCheckText(s)
        out(n .. ". " .. LR.StepText(s), ("%s, Runde %s%s%s%s; Karte %s %s / %s; Luftlinie %s Yd; Quests %s; offen %s%s"):format(
            tostring(s.kind), tostring(s.tier or "-"), s.optional and ", optional" or "", early and (", " .. early) or "",
            s.pickup and (", mitgenommen " .. tostring(Yd(s.pickup)) .. " Yd") or "",
            tostring(spot and spot.map), Pct(spot and spot.x), Pct(spot and spot.y), tostring(Yd(d) or "?"),
            #q > 0 and table.concat(q, ",") or "-", #ids > 0 and table.concat(ids, ",") or "-",
            (s.region and ", blaue Fläche" or "") .. (s.tour and (", Rundgang " .. #s.tour) or "")))
        pts[#pts + 1] = P(spot)
        prev = s
    end
    out("Luftlinie über alle Schritte", math.floor(total + 0.5) .. " Yd")
    -- Kehrtwenden: Winkel zwischen dem Weg hin und dem Weg weiter
    local turns = {}
    for k = 2, #pts - 1 do
        local a, b, c = pts[k - 1], pts[k], pts[k + 1]
        if a and b and c and a.x and b.x and c.x then
            local ux, uy, vx, vy = b.x - a.x, b.y - a.y, c.x - b.x, c.y - b.y
            local lu, lv = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
            if lu > 1 and lv > 1 then
                local cos = (ux * vx + uy * vy) / (lu * lv)
                local deg = math.deg(math.acos(math.max(-1, math.min(1, cos))))
                if deg >= LR.TURN_CHECK then turns[#turns + 1] = ("Schritt %d (%d Grad)"):format(k - 1, math.floor(deg + 0.5)) end
            end
        end
    end
    out("Kehrtwenden", #turns > 0 and table.concat(turns, ", ") or "keine")
    -- Flugpunkte deiner Karte, wenn ein Schritt in einer anderen Zone liegt
    local far
    for _, s in ipairs(state.steps) do
        local z = LR.StepZone(s)
        if ctx and z and ctx.zone and z ~= ctx.zone then far = far or s end
    end
    if not far then return out("Schritt in einer anderen Zone", "keiner") end
    out("Erster Schritt in einer anderen Zone", LR.StepText(far) .. " (" .. ZoneName(LR.StepZone(far)) .. ")")
    local api = rawget(_G, "C_TaxiMap")
    for _, map in ipairs({ ctx.zone, LR.StepZone(far) }) do
        local ok, nodes = false, nil
        if type(api) == "table" and type(api.GetTaxiNodesForMap) == "function" then ok, nodes = pcall(api.GetTaxiNodesForMap, map) end
        if not ok or Core.IsSecret(nodes) or type(nodes) ~= "table" then
            out("Flugpunkte " .. ZoneName(map), "keine Antwort")
        else
            local list, hidden = {}, 0
            for _, node in ipairs(nodes) do
                local nm = type(node) == "table" and Core.Plain(node.name)
                if type(nm) == "string" and type(Core.InternalName) == "function" and Core.InternalName(nm, "taxi") then
                    hidden = hidden + 1      -- Entwickler-Einträge („zzOLD …“) wie im Lexikon weglassen
                elseif type(node) == "table" and not Core.IsSecret(node.nodeID) then
                    local pos = node.position
                    local px, py
                    if type(pos) == "table" and not Core.IsSecret(pos) then
                        px, py = Core.Num(pos.x), Core.Num(pos.y)
                        if not px and type(pos.GetXY) == "function" then px, py = pos:GetXY() end
                    end
                    local undisc = node.isUndiscovered
                    list[#list + 1] = ("%s #%s %s / %s%s"):format(tostring(Core.Plain(node.name) or "?"), tostring(node.nodeID),
                        Pct(Core.Num(px)), Pct(Core.Num(py)),
                        Core.IsSecret(undisc) and " (gesperrt)" or undisc == true and " (unentdeckt)" or "")
                end
            end
            out("Flugpunkte " .. ZoneName(map), (#list > 0 and table.concat(list, "; ") or "keine")
                .. (hidden > 0 and (" (" .. hidden .. " Entwickler-Einträge weggelassen)") or ""))
        end
    end
    local speed, flights = nil, 0
    if Core.Flights and Core.Flights.Speed then speed, flights = Core.Flights.Speed() end
    out("Fluggeschwindigkeit aus deinen Flügen", speed and (("%.1f Yd/s aus %d Flügen"):format(speed, flights)) or "noch kein Flug gemessen")
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("routeweg", {
        owner = "ezQuest",
        title = "Leveling-Route: jeder Schritt mit Ort, Luftlinie und Runde, Kehrtwenden, Flugpunkte bei Schritten in anderen Zonen",
        run = function(out) LR.CheckRouteWay(out) end,
    })
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("route", {
        owner = "ezQuest",
        title = "Leveling-Route: Halte mit Weg, Ankunft und Gewinn, Pfeil (Rand oder Mitte der blauen Fläche)",
        run = function(out) LR.CheckRoute(out) end,
    })
end
