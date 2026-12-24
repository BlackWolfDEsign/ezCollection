local _, ns = ...
local Core = ezCore

--[[
    Bossbeute laut AtlasLoot (15.12.2026, ezGear „Ausrüstungsziele“, Teil T2; Antwort des Nutzers „Wenn geladen + Knopf
    (Empfohlen)“). AtlasLoot Classic Forever (Lizenz GPL Version 2, Lizenzdatei und TOC gelesen; nichts übernommen) führt
    die Beute der Instanz-Bosse in einem nachladbaren Modul (AtlasLootClassic_DungeonsAndRaids, LoadOnDemand). Viele
    dieser Teile haben keine Zeile in ItemSparse (Kandidaten-Index, ClientData.GearCandidates) – auch klassische
    Dungeon-Beute nicht. ezCore liest das Modul nur, wenn es geladen ist; geladen wird es nur auf den Klick des Spielers
    (Knopf „AtlasLoot-Beute“ in ezGears Ausrüstungszielen, A.Load), außerhalb des Kampfes (sonst danach).

    Leseweg (am Quelltext von AtlasLoot belegt, ItemDB/ItemDB.lua; keine Funktion mit „_UNSAFE“, keine, die schreibt):
      AtlasLoot.ItemDB:GetModuleList(modul) → Schlüssel der Instanzen in AtlasLoots Reihenfolge
      AtlasLoot.ItemDB:Get(modul)[schlüssel] → Instanz { name, MapID | AreaID, InstanceID, LevelRange = { Zutritt,
          empfohlen von, bis }, items = { Boss { name, npcID, Level, [Schwierigkeit] = { { Stelle, Gegenstand } … } } } }
      Modul:GetDifficultyUName(schwierigkeit) → "alliance" | "horde" | … – gilt dann nur für die eigene Fraktion
    Gelesen werden nur Tabellen. Verweise auf andere Module (Zeichenketten), auf andere Schwierigkeiten (Zahlen) und
    link-Einträge löst ezCore nicht auf – AtlasLoots eigener Weg (ItemDB:GetItemTable) schreibt dabei in seine Tabellen
    und lädt Module. Leitlinie 10: Der Umkehr-Index Gegenstand » Bosse liegt nur im Arbeitsspeicher der Sitzung; nichts
    wird gespeichert, nichts in AtlasLoots Tabellen geschrieben.

      Core.Sources.AtlasLoot.MODULE        Ordner des Moduls mit der Bossbeute
      Core.Sources.AtlasLoot.State() → "ready" | "unloaded" (installiert, nicht geladen – der Knopf kann es laden) |
                                       "loading" (nach dem Klick, bis es geladen ist) | "missing" (AtlasLoot oder das
                                       Modul fehlt) | "shape" (AtlasLoot antwortet nicht wie erwartet)
      Core.Sources.AtlasLoot.Load(fertig) → true (lädt bzw. schon geladen; fertig(stand) danach) | false, Grund – nur auf
                                       Klick des Spielers; im Kampf erst danach (Core.AfterCombat)
      Core.Sources.AtlasLoot.BossesFor(gegenstand) → { { instance, boss, npc, instanceID, areaID, lo, hi, key } … } | nil
                                       (Kopien; lo/hi: empfohlener Stufenbereich der Instanz, sonst die Stufe des Bosses)
      Core.Sources.AtlasLoot.GearCandidates(plätze, von, bis) → { { id, invType, classID, subclassID, level, lo, hi,
                                       levelGuessed = true, unknownLevel = true, instance, boss, source = "AtlasLoot",
                                       sourceKey = "AtlasLoot" } … } nach Stufe absteigend | nil, Stand. Plätze als
                                       Enum.InventoryType (Core.EquipSlots.SlotInvTypes); der Platz kommt sofort vom Client
                                       (Core.ItemClass). Im Fenster ist ein Teil, dessen Instanz-Bereich von–bis berührt;
                                       die echte Stufe nennt erst der Server (Laden über Core.ItemLoad, ezGear)
      Core.Sources.AtlasLoot.Count() → Zahl der Gegenstände im Index (0 ohne Index)
      Core.Sources.AtlasLoot.Forget()      Index vergessen (von selbst, wenn ein AtlasLoot-Modul lädt)
    Nachricht ATLASLOOT_LOOT (Stand) über Core.Fire, sobald das Modul nach dem Klick geladen ist bzw. das Laden scheitert.
]]

local Sources = Core.Sources
local A = {}
Sources.AtlasLoot = A

A.MODULE = "AtlasLootClassic_DungeonsAndRaids"
A.SOURCE, A.SOURCE_KEY = "AtlasLoot", "AtlasLoot"

if Core.RegisterMessage then
    Core.RegisterMessage("ATLASLOOT_LOOT", "SourcesAtlasLoot.lua", "Bossbeute laut AtlasLoot (Sources.AtlasLoot): das Modul "
        .. "ist nach dem Klick geladen (\"ready\") oder nicht zu laden (\"missing\", \"shape\").", "stand")
end

local Field, Num = Core.Peek, Core.Num
local index            -- { byItem = { [ID] = { Boss … } }, items = { ID … }, class = { [ID] = { inv, c, s } | false } }
local loading = false

local function ID(value)
    if Core.IsSecret(value) then return nil end
    value = Num(value)
    if not value or value <= 0 or value ~= math.floor(value) then return nil end
    return value
end

local function ItemDB()
    local db = Field(rawget(_G, "AtlasLoot"), "ItemDB")
    if type(db) ~= "table" or type(Field(db, "Get")) ~= "function" or type(Field(db, "GetModuleList")) ~= "function" then
        return nil
    end
    return db
end

local function Exists(name)
    local api = rawget(_G, "C_AddOns")
    local fn = type(api) == "table" and api.DoesAddOnExist or nil
    if type(fn) ~= "function" then return true end        -- ohne die Abfrage: versuchen lässt es sich
    local ok, exists = pcall(fn, name)
    return ok and exists == true
end

function A.State()
    if type(rawget(_G, "AtlasLoot")) ~= "table" then return "missing" end
    if not ItemDB() then return "shape" end
    if Core.IsLoaded(A.MODULE) then return "ready" end
    if loading then return "loading" end
    return Exists(A.MODULE) and "unloaded" or "missing"
end

function A.Forget() index = nil end

local function Text(value)
    if Core.IsSecret(value) or type(value) ~= "string" then return nil end
    local text = Core.Trim(Core.PlainText(value))
    return text ~= "" and text or nil
end

-- Name der Instanz: der Name laut Client (Gebiets-ID), sonst AtlasLoots Name ohne Farben und Symbole
local function InstanceName(content)
    local area = ID(Field(content, "MapID")) or ID(Field(content, "AreaID"))
    local api = rawget(_G, "C_Map")
    if area and type(api) == "table" and type(api.GetAreaInfo) == "function" then
        local ok, name = pcall(api.GetAreaInfo, area)
        name = ok and Text(name) or nil
        if name then return name, area end
    end
    return Text(Field(content, "name")), area
end

local function FirstNumber(v)
    if type(v) == "table" then v = v[1] end
    return ID(v)
end

-- Schwierigkeiten, die für die eigene Fraktion nicht gelten („alliance“ bzw. „horde“ der anderen Seite) → { [Nummer] = true }
local function OtherFaction(storage)
    local skip = {}
    local uname = Field(storage, "GetDifficultyUName")
    if type(uname) ~= "function" then return skip end
    local faction = Core.Call(rawget(_G, "UnitFactionGroup"), "player")
    faction = type(faction) == "string" and not Core.IsSecret(faction) and faction:lower() or nil
    if not faction then return skip end
    for dif = 1, 16 do
        local ok, name = pcall(uname, storage, dif)
        if ok and type(name) == "string" and not Core.IsSecret(name) and (name == "alliance" or name == "horde")
            and name ~= faction then
            skip[dif] = true
        end
    end
    return skip
end

-- Index einmal je Stand bauen: alle Gegenstände aller Bosse aller Instanzen des Moduls → index | nil, "shape"
local function Build()
    if index then return index end
    local db = ItemDB()
    if not db then return nil, "shape" end
    local okList, list = pcall(db.GetModuleList, db, A.MODULE)
    local okGet, storage = pcall(db.Get, db, A.MODULE)
    if not (okList and okGet) or type(list) ~= "table" or type(storage) ~= "table" then return nil, "shape" end
    local skip = OtherFaction(storage)
    local out = { byItem = {}, items = {}, class = {} }
    for i = 1, #list do
        local key = list[i]
        local content = type(key) == "string" and Field(storage, key) or nil
        local items = Field(content, "items")
        if type(items) == "table" then
            local instance, area = InstanceName(content)
            local range = Field(content, "LevelRange")
            local minEnter = type(range) == "table" and ID(range[1]) or nil
            local lo = type(range) == "table" and ID(range[2]) or minEnter
            local hi = type(range) == "table" and ID(range[3]) or nil
            local instanceID = ID(Field(content, "InstanceID"))
            for b = 1, #items do
                local boss = items[b]
                if type(boss) == "table" and Field(boss, "link") == nil then
                    local level = FirstNumber(Field(boss, "Level"))
                    local rec = { instance = instance, boss = Text(Field(boss, "name")), npc = FirstNumber(Field(boss, "npcID")),
                        instanceID = instanceID, areaID = area, lo = lo or level, hi = hi or level, key = key }
                    for dif, entries in pairs(boss) do
                        if type(dif) == "number" and type(entries) == "table" and not skip[dif] then
                            for e = 1, #entries do
                                local id = ID(Field(entries[e], 2))
                                if id then
                                    local at = out.byItem[id]
                                    if not at then
                                        at = {}
                                        out.byItem[id] = at
                                        out.items[#out.items + 1] = id
                                    end
                                    if at[#at] ~= rec then at[#at + 1] = rec end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(out.items)
    index = out
    return index
end

local function Copy(rec)
    local c = {}
    for k, v in pairs(rec) do c[k] = v end
    return c
end

function A.BossesFor(item)
    item = ID(item)
    if not item or A.State() ~= "ready" then return nil end
    local idx = Build()
    local at = idx and idx.byItem[item]
    if not at then return nil end
    local out = {}
    for i, rec in ipairs(at) do out[i] = Copy(rec) end
    return out
end

-- Alle Boss-NPCs bzw. Gegenstände des geladenen Moduls (Server-Abgleich, 22.12.2026) → Liste (aufsteigend) | nil
function A.BossIds()
    if A.State() ~= "ready" then return nil end
    local idx = Build()
    if not idx then return nil end
    local out, seen = {}, {}
    for _, at in pairs(idx.byItem) do
        for _, rec in ipairs(at) do
            if rec.npc and not seen[rec.npc] then seen[rec.npc] = true out[#out + 1] = rec.npc end
        end
    end
    table.sort(out)
    return out
end
function A.ItemIds()
    if A.State() ~= "ready" then return nil end
    local idx = Build()
    if not idx then return nil end
    local out = {}
    for i, id in ipairs(idx.items) do out[i] = id end
    return out
end

function A.Count()
    if A.State() ~= "ready" then return 0 end
    local idx = Build()
    return idx and #idx.items or 0
end

-- Platz und Art je Gegenstand (sofort vom Client; je Sitzung gemerkt) → { inv, classID, subclassID } | false
local function ClassOf(idx, id)
    local hit = idx.class[id]
    if hit ~= nil then return hit end
    local ES = Core.EquipSlots
    local classID, subclassID, loc = Core.ItemClass(id)
    local inv = loc and ES and ES.InvType and ES.InvType(loc)
    if (classID == 2 or classID == 4) and inv and inv > 0 and ES.ForLoc(loc) and not ES.IsCosmetic(loc) then
        hit = { inv = inv, classID = classID, subclassID = subclassID or 0 }
    else
        hit = false
    end
    idx.class[id] = hit
    return hit
end

function A.GearCandidates(invTypes, fromLevel, toLevel)
    local state = A.State()
    if state ~= "ready" then return nil, state end
    local idx, why = Build()
    if not idx then return nil, why end
    if type(invTypes) ~= "table" then invTypes = { invTypes } end
    local wanted = {}
    for _, inv in ipairs(invTypes) do
        inv = ID(inv)
        if inv then wanted[inv] = true end
    end
    fromLevel, toLevel = Num(fromLevel) or 1, Num(toLevel) or 1000
    local out = {}
    for _, id in ipairs(idx.items) do
        local c = ClassOf(idx, id)
        if c and wanted[c.inv] then
            -- der Boss, dessen Bereich am besten ins Fenster passt (der höchste darin)
            local best
            for _, rec in ipairs(idx.byItem[id]) do
                local lo, hi = rec.lo or rec.hi, rec.hi or rec.lo
                local fits = not lo or (lo <= toLevel and hi >= fromLevel)
                if fits and (not best or (hi or 0) > (best.hi or 0)) then best = rec end
            end
            if best then
                local level = best.hi and math.min(best.hi, toLevel) or toLevel
                out[#out + 1] = { id = id, invType = c.inv, classID = c.classID, subclassID = c.subclassID, level = level,
                    lo = best.lo, hi = best.hi, levelGuessed = true, unknownLevel = true, instance = best.instance,
                    boss = best.boss, source = A.SOURCE, sourceKey = A.SOURCE_KEY }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return a.id < b.id
    end)
    return out
end

-- Auf Klick des Spielers: das Modul laden (außerhalb des Kampfes; sonst danach). → true | false, Grund
function A.Load(onDone)
    local state = A.State()
    if state == "ready" then
        if type(onDone) == "function" then onDone("ready") end
        return true
    end
    if state ~= "unloaded" and state ~= "loading" then return false, state end
    local function Finish()
        loading = false
        index = nil
        local now = A.State()
        Core.Fire("ATLASLOOT_LOOT", now)
        if type(onDone) == "function" then onDone(now) end
    end
    loading = true
    if Core.InCombat() then
        Core.AfterCombat(function()
            Core.LoadAddOn(A.MODULE)
            Finish()
        end, "AtlasLootLoad")
        return true
    end
    Core.LoadAddOn(A.MODULE)
    Finish()
    return true
end

-- Lädt ein AtlasLoot-Modul (vom Spieler in AtlasLoots Fenster oder über den Knopf), gilt der Index nicht mehr
ns.On("ADDON_LOADED", function(_, name)
    if type(name) == "string" and not Core.IsSecret(name) and name:find("^AtlasLoot") then index = nil end
end)
