local _, ns = ...
local Core = ezCore

--[[
    Teile des Server-Abgleichs aus ezCores Wissensquellen (22.12.2026; Nutzer: „Alles in einem lauf gerne, so dass
    Blizzard nicht Rum heult“). Die Listen kommen zur Laufzeit aus Questie bzw. AtlasLoot (nichts gespeichert,
    Leitlinie 10), den Client-Tabellen und den eigenen Handlisten. Gegenstände fragt der Lauf alle, auch die der Client
    aus seinen Tabellen kennt (23.12.2026, Nutzer: „ka wieso das übersprungen wurde,,, das war nie teil des auftrags“ –
    der frühere Filter C_Item.DoesItemExistByID ist in Forever für jede Nummer wahr, Probe vom 14.11.2026, und ließ den
    Teil leer). Nur die Antwort des Servers trennt „gibt es in Forever“ von „steht nur in den Tabellen“:
    RequestLoadItemDataByID → ITEM_DATA_LOAD_RESULT(success = false, wenn er den Gegenstand nicht liefert).

      haendler      Händler und Lehrer laut Questie (npcFlags)           → ezMerchant („Wo“), Herkunft der Sammlungen
      bosse         Boss-NPCs der Beutetabellen laut AtlasLoot           → ezLoot, ezGear (Herkunft „Bossbeute“)
      sammlungen    alle Kandidaten des Lexikons laut Client-Tabellen:    → ezLexicon (nur was der Server liefert)
                    Gegenstände mit Aussehen (Transmog), die ein Reittier
                    lehren, Spielzeuge, Haustier-Gegenstände
      gegenstaende  Gegenstände aus den Handlisten (Entzauber-Materialien
                    SalvageData, „ungeprüft“), laut Questie und AtlasLoot   → ezBag, ezAuction, ezCraft, ezLoot, ezGear
      quests        Quests laut Questie und Collections.BOOK_QUESTS       → ezQuest, Herkunft „Quest“
      quests2       nur die Quests ohne Antwort aus Lauf 1797967401-3     → zweiter Lauf vor dem Ausblenden
                    (ServerAbgleichQuests2.lua; Entscheidung vom 23.12.2026 „Erst zweiter Lauf“)

    AtlasLoots Beute-Modul lädt der Teil über Core.Sources.AtlasLoot.Load (wie der Knopf in ezGear) – der Lauf beginnt
    auf Klick des Spielers. Ohne Questie bzw. AtlasLoot bleiben die Teile leer.

    Zeilen (Kopf siehe ServerAbgleich.lua):
      EZNPC1    <ID>;<1|0>;<Art>;<Rolle>;<Name>
      EZITEM2   <ID>;<1|0|?>;<c|s|->;<Qualität>;<Stufe>;<Mindeststufe>;<Quelle>;<Name> – 1 geliefert, 0 ausdrückliche
                Absage (ITEM_DATA_LOAD_RESULT mit success = false), ? keine Antwort nach allen Versuchen; c schon im
                Zwischenspeicher des Clients (ohne Anfrage), s nachgeladen. Seit 23.12.2026 (vorher EZITEM1 ohne
                „?“ und Zwischenspeicher). Ob „0“ heißt „gibt es in Forever nicht“, ist eine Vermutung (Probe vom
                14.11.2026: Absagen kommen vor, trennen aber nicht von „Nummer unbelegt“) – vor einer Auswertung
                eine Stichprobe mit sicher vorhandenen und sicher fehlenden Gegenständen.
      EZQUEST1  <ID>;<1|0>;<Stufe>;<Name>
]]

local SC = Core.ServerCheck
if not SC then return end

local function Field(v)
    if v == nil or Core.IsSecret(v) or v == "" then return "-" end
    return (tostring(v):gsub("[;\r\n]", " "))
end
local function Q() return Core.Sources and Core.Sources.Questie end
local function A() return Core.Sources and Core.Sources.AtlasLoot end

-- Questie: Liste | {} (fehlt oder antwortet in falscher Form; „pending“ nur für einen künftigen Grund „nicht bereit“)
-- (auch für Teile anderer Module: Core.ServerCheck.FromQuestie, Leitlinie 2). Antwortet QuestieDB in falscher Form
-- („shape“) oder fehlt die Liste trotz „bereit“, gilt es als fehlend – sonst wartete jeder Start vergebens (Review).
local function FromQuestie(read)
    local QQ = Q()
    if not QQ then return {} end
    local list = read(QQ)
    if type(list) == "table" then return list end
    local ok, ready, why = pcall(QQ.Ready)
    if ok and ready ~= true and why ~= "missing" and why ~= "shape" then return nil, "pending" end
    return {}
end
SC.FromQuestie = FromQuestie

-- AtlasLoot: Liste aus dem geladenen Modul; ist es nicht geladen, wird es beim Start geladen (→ "pending"; in der
-- Übersicht, peek, nur „later“ – kein Laden) | {} (fehlt)
local function FromAtlasLoot(read, peek)
    local AL = A()
    if not (AL and AL.State) then return {} end
    local state = AL.State()
    if state == "ready" then return read(AL) or {} end
    if state == "unloaded" and peek then return nil, "later" end
    if state == "unloaded" and AL.Load then AL.Load() return nil, "pending" end
    if state == "loading" then return nil, "pending" end
    return {}
end

local function NpcLine(id, a, role)
    if not a then return ("%d;0;-;%s;-"):format(id, Field(role)) end
    return ("%d;1;%s;%s;%s"):format(id, Field(a.kind), Field(role), Field(a.name))
end

SC.Register("haendler", { owner = Core.name, order = 30, kind = "npc", tag = "EZNPC1",
    title = "Händler und Lehrer (Questie)",
    ids = function()
        local QQ = Q()
        if not (QQ and QQ.NpcIds and QQ.NpcTown) then return {} end
        return SC.Sliced("haendler", function() return FromQuestie(function(q) return q.NpcIds() end) end, function(id)
            local role = QQ.NpcTown(id)
            return role ~= nil, role
        end)
    end,
    line = NpcLine })

SC.Register("bosse", { owner = Core.name, order = 40, kind = "npc", tag = "EZNPC1",
    title = "Bosse der Beutetabellen (AtlasLoot)",
    ids = function(peek)
        local list, why = FromAtlasLoot(function(AL) return AL.BossIds and AL.BossIds() end, peek)
        if list == nil then return nil, why end
        local info = {}
        for _, id in ipairs(list) do info[id] = "boss" end
        return list, info
    end,
    line = NpcLine })

-- Gegenstände: Handlisten zuerst, dann Questie und AtlasLoot (alle, auch was der Client kennt). Gegenstände, die schon
-- „sammlungen“ führt, fragt der Lauf dort (je Art eine ID einmal); ihre Quelle im Bericht ist dann die der Sammlung
function SC.ItemCandidates(peek)
    local out, from, seen = {}, {}, {}
    local function Put(id, src)
        id = Core.Num(id)
        if id and not seen[id] then seen[id] = true out[#out + 1] = id from[id] = src end
    end
    local D = ns.SalvageData
    for _, group in pairs(D and D.MATERIALS or {}) do
        for _, id in pairs(group) do Put(id, "hand") end
    end
    local qi, whyQ = FromQuestie(function(q) return q.ItemIds and q.ItemIds() end)
    if qi == nil then return nil, whyQ end
    for _, id in ipairs(qi) do Put(id, "questie") end
    local al, why = FromAtlasLoot(function(AL) return AL.ItemIds and AL.ItemIds() end, peek)
    if al == nil then return nil, why end
    for _, id in ipairs(al) do Put(id, "atlasloot") end
    return out, from
end
local function ItemLine(id, a, src)
    if a == false then return ("%d;0;-;-;-;-;%s;-"):format(id, Field(src)) end
    if not a then return ("%d;?;-;-;-;-;%s;-"):format(id, Field(src)) end
    return ("%d;1;%s;%s;%s;%s;%s;%s"):format(id, Field(a.cache), Field(a.quality), Field(a.level), Field(a.minLevel),
        Field(src), Field(a.name))
end
SC.ItemLine = ItemLine

-- Kandidaten des Lexikons laut Client-Tabellen (ClientData: transmog, mountItems, toys, petItems) → Liste (aufsteigend),
-- { [id] = Quelle } – Quelle „spielzeug“, „haustier“, „reittier“, „aussehen“ (die erste in dieser Reihenfolge zählt)
SC.COLLECTION_SOURCES = {
    { "toys", "spielzeug", function(item) return item end },
    { "petItems", "haustier", function(item) return item end },
    { "mountItems", "reittier", function(_, row) return row end },     -- [Reittier-Zauber] = { Gegenstand … }
    { "transmog", "aussehen", function(item) return item end },
}
local collectionMemo                 -- die Client-Tabellen ändern sich in der Sitzung nicht (Review: Start baut sonst je
                                     -- Sekunde neu, solange ein Teil wartet)
function SC.CollectionCandidates()
    if collectionMemo then return collectionMemo[1], collectionMemo[2] end
    local CD = Core.ClientData
    local out, from = {}, {}
    local function Put(id, src)
        id = Core.Num(id)
        if id and id > 0 and not from[id] then from[id] = src out[#out + 1] = id end
    end
    for _, def in ipairs(SC.COLLECTION_SOURCES) do
        local data = CD and CD.Table and CD.Table(def[1])
        for key, row in pairs(type(data) == "table" and data or {}) do
            local got = def[3](key, row)
            if type(got) == "table" then for _, id in ipairs(got) do Put(id, def[2]) end else Put(got, def[2]) end
        end
    end
    table.sort(out)
    if #out > 0 then collectionMemo = { out, from } end
    return out, from
end
function SC.ForgetCollections() collectionMemo = nil end

SC.Register("sammlungen", { owner = Core.name, order = 45, kind = "item", tag = "EZITEM2",
    title = "Sammlungen des Lexikons (Aussehen, Reittiere, Spielzeuge, Haustiere laut Client-Tabellen)",
    empty = function() return "keine Kandidaten (Client-Tabellen fehlen)" end,
    ids = function()
        local list, from = SC.CollectionCandidates()
        return list, from
    end,
    line = ItemLine })

local itemFrom = {}
SC.Register("gegenstaende", { owner = Core.name, order = 50, kind = "item", tag = "EZITEM2",
    title = "Gegenstände (Handlisten, Questie, AtlasLoot)",
    -- given > 0: alle stehen schon in „sammlungen“ – dann der Satz des Rahmens („alle n IDs stehen schon …“)
    empty = function(given)
        if (given or 0) > 0 then return nil end
        return "keine Kandidaten (Handlisten leer, Questie und AtlasLoot fehlen oder liefern nichts)"
    end,
    ids = function(peek)
        return SC.Sliced("gegenstaende", function()
            local list, from = SC.ItemCandidates(peek)
            if list == nil then return nil, from end
            itemFrom = from
            return list
        end, function(id)
            -- alle fragen, auch was der Client kennt (Nutzer vom 23.12.2026; DoesItemExistByID taugt nicht als Filter)
            return true, itemFrom[id]
        end)
    end,
    line = ItemLine })

local function QuestLine(id, a)
    if not a then return ("%d;0;-;-"):format(id) end
    return ("%d;1;%s;%s"):format(id, Field(a.level), Field(a.name))
end

-- zweiter Lauf: nur die Quests, die der Server im Lauf 1797967401-3 nicht kannte (eigener Teil, derselbe Takt)
SC.Register("quests2", { owner = Core.name, order = 61, kind = "quest", tag = "EZQUEST1",
    title = "Quests ohne Antwort im Lauf 1797967401-3 (zweiter Lauf)",
    ids = function()
        local D = ns.ServerCheckQuestsAgain
        local out = {}
        for i, id in ipairs(D and D.ids or {}) do out[i] = id end
        return out
    end,
    line = QuestLine })

SC.Register("quests", { owner = Core.name, order = 60, kind = "quest", tag = "EZQUEST1",
    title = "Quests (Questie, Bücherquests)",
    ids = function()
        local out, seen = {}, {}
        local function Put(id) id = Core.Num(id) if id and not seen[id] then seen[id] = true out[#out + 1] = id end end
        local C = Core.Collections
        for _, id in ipairs(C and C.BOOK_QUESTS or {}) do Put(id) end
        local qq, why = FromQuestie(function(q) return q.QuestIds and q.QuestIds() end)
        if qq == nil then return nil, why end
        for _, id in ipairs(qq) do Put(id) end
        return out
    end,
    line = function(id, a)
        if not a then return ("%d;0;-;-"):format(id) end
        return ("%d;1;%s;%s"):format(id, Field(a.level), Field(a.name))
    end })
