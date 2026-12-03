local _, ns = ...
local Core = ezCore

--[[
    Blizzards blaue Questflächen laut Client (Spielbefund des Nutzers vom 03.12.2026, wörtlich „ezquest -> leitet zu dem
    quest-punkt-marker anstatt korrekt zu den blauen bereichen, allerdings funktioniert es bei den meisten korrekt“; bei
    „Die Volksmiliz“ in Westfall liegt Blizzards Questpunkt neben den drei blauen Flächen).
    Die Umrisse nennt der Client nicht als Zahlen: C_QuestLog.GetQuestsOnMap nennt einen Punkt je Quest, und die
    Client-Tabellen QuestPOIBlob/QuestPOIPoint enthalten nur einen Teil (docs/roadmap/ezQuest.md). Beantworten kann es
    aber ein Rahmen derselben Art, mit der Blizzard die Flächen zeichnet: QuestPOIFrame (Vorlage QuestBlobPinTemplate in
    Blizzard_SharedMapDataProviders/QuestBlobDataProvider.xml; Methoden laut Blizzards Doku FrameAPIBlob und
    FrameAPIQuestPOI; Zweig forever von Gethe/wow-ui-source). SetMapID, DrawNone und DrawBlob(questID, true) wählen Karte
    und Quest, UpdateMouseOverTooltip(x, y) nennt die Quest, wenn der Kartenpunkt (0–1) in einer ihrer Flächen liegt.
    ezQuest legt dafür einen eigenen Rahmen ohne Elternrahmen an, der verborgen bleibt und nichts zeichnet (Leitlinie 1:
    kein eigenes Fenster; Leitlinie 5: nichts an Blizzards Rahmen und Tabellen).
      Blobs.Test(questID, uiMapID, punkte) → { [i] = true … } für die Punkte in einer Fläche; nil ohne Rahmen
      Blobs.Cells(questID, uiMapID, tick)  → Rasterpunkte { { map, x, y, i, j } … } in den Flächen (Blobs.GRID je
                                             Kartenseite); nil ohne Treffer (keine Fläche oder keine Antwort)
      Blobs.Regions(zellen)                → zusammenhängende Flächen { { cells, spot } … }; spot ist der Rasterpunkt
                                             nahe ihrer Mitte (liegt immer in der Fläche, nie an ihrem Rand allein)
    Ungeprüft im Spiel, ob Forever das an einem verborgenen Rahmen beantwortet. Ohne Antwort wählt die Route ohne die
    Flächen (RouteAreas.lua, LR.AreaPart: Blizzards Punkt bzw. das günstigste Gebiet laut Questie). Antwortet der Rahmen
    nie (Blobs.SILENT_AFTER Raster ohne einen einzigen Treffer seit dem Laden), ruht das Raster bis /reload – sonst
    kostete jede Rechnung je Quest Blobs.GRID² Abfragen (Review vom 03.12.2026); einzelne Punkte fragt Blobs.Test weiter,
    und ein Treffer dort weckt das Raster wieder. Ein Fehler im Aufruf schaltet die Abfrage bis /reload ab. Welches
    Teilziel eine Fläche hat (GetNumTooltips, GetTooltipIndex), liest ezQuest nicht: die Flächen gelten für die ganze Quest.
]]

local B = {}
ns.Blobs = B

B.GRID = 48           -- Rasterpunkte je Kartenseite für die Suche nach Flächen (Westfall: etwa 70 Yards Abstand)
B.SILENT_AFTER = 5    -- so viele Raster ohne einen Treffer seit dem Laden: der Rahmen antwortet nicht, das Raster ruht
B.METHODS = { "SetMapID", "DrawNone", "DrawBlob", "UpdateMouseOverTooltip" }
B.answered = false    -- hat der Rahmen seit dem Laden einmal einen Punkt in einer Fläche gemeldet?
B.misses = 0          -- Raster ohne Treffer, solange noch keiner kam

local Num = Core.Num

-- Der eigene Rahmen (einmal angelegt, verborgen) → Rahmen oder nil (Rahmenart unbekannt bzw. abgeschaltet)
function B.Frame()
    if B.off then return nil end
    if B.frame then return B.frame end
    local ok, f = pcall(CreateFrame, "QuestPOIFrame")
    if not (ok and type(f) == "table") then B.off = true return nil end
    for _, name in ipairs(B.METHODS) do
        if type(f[name]) ~= "function" then B.off = true return nil end
    end
    if type(f.Hide) == "function" then f:Hide() end
    B.frame = f
    return f
end

-- Liegt (x, y) in einer Fläche der gezeichneten Quest? Geheime Antworten zählen als nein (Leitlinie 6)
local function Hit(f, questID, x, y)
    local id = f:UpdateMouseOverTooltip(x, y)
    if Core.IsSecret(id) then return false end
    if Num(id) ~= questID then return false end
    B.answered = true
    return true
end

-- Karte und Quest einstellen, run(inside) ausführen, danach nichts mehr gezeichnet → Ergebnis von run oder nil (kein
-- Rahmen, Fehler – dann bis /reload aus)
local function Session(questID, uiMapID, run)
    local f = B.Frame()
    if not f then return nil end
    local ok, result = pcall(function()
        f:SetMapID(uiMapID)
        f:DrawNone()
        f:DrawBlob(questID, true)
        local r = run(function(x, y) return Hit(f, questID, x, y) end)
        f:DrawNone()
        return r
    end)
    if not ok then
        B.off = true
        return nil
    end
    return result
end

function B.Test(questID, uiMapID, points)
    questID, uiMapID = Num(questID), Num(uiMapID)
    if not (questID and uiMapID and type(points) == "table") then return nil end
    return Session(questID, uiMapID, function(inside)
        local out = {}
        for i, p in ipairs(points) do
            local x, y = Num(type(p) == "table" and p.x), Num(type(p) == "table" and p.y)
            if x and y and inside(x, y) then out[i] = true end
        end
        return out
    end)
end

-- Ruht das Raster (der Rahmen hat seit dem Laden in Blobs.SILENT_AFTER Rastern nie geantwortet)?
function B.Silent()
    return not B.answered and B.misses >= B.SILENT_AFTER
end

-- tick (freiwillig) zählt die Rasterpunkte erst nach der Abfrage: ein Auftrag in Scheiben hält dort an, und ein
-- coroutine.yield ginge in Lua 5.1 nicht durch pcall
function B.Cells(questID, uiMapID, tick)
    questID, uiMapID = Num(questID), Num(uiMapID)
    if not (questID and uiMapID) or B.Silent() then return nil end
    local n = B.GRID
    local cells = Session(questID, uiMapID, function(inside)
        local out = {}
        for i = 1, n do
            local x = (i - 0.5) / n
            for j = 1, n do
                local y = (j - 0.5) / n
                if inside(x, y) then out[#out + 1] = { map = uiMapID, x = x, y = y, i = i, j = j } end
            end
        end
        return out
    end)
    if tick then tick(n * n) end
    if cells and #cells == 0 and not B.answered then B.misses = B.misses + 1 end
    return cells and #cells > 0 and cells or nil
end

local NEIGHBOURS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

function B.Regions(cells)
    local at = {}
    for _, c in ipairs(cells or {}) do
        if c.i and c.j then at[c.i * 1000 + c.j] = c end
    end
    local seen, out = {}, {}
    for _, c in ipairs(cells or {}) do
        if c.i and c.j and not seen[c] then
            seen[c] = true
            local region, k = { c }, 1
            while k <= #region do
                local a = region[k]
                for _, d in ipairs(NEIGHBOURS) do
                    local b = at[(a.i + d[1]) * 1000 + a.j + d[2]]
                    if b and not seen[b] then
                        seen[b] = true
                        region[#region + 1] = b
                    end
                end
                k = k + 1
            end
            local mx, my = 0, 0
            for _, m in ipairs(region) do mx, my = mx + m.x, my + m.y end
            mx, my = mx / #region, my / #region
            local spot, near
            for _, m in ipairs(region) do
                local d = (m.x - mx) ^ 2 + (m.y - my) ^ 2
                if not near or d < near then spot, near = m, d end
            end
            out[#out + 1] = { cells = region, spot = spot }
        end
    end
    return out
end
