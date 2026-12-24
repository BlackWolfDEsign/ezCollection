local _, ns = ...
local Core = ezCore

--[[
    Lexikon: Fundort (Gebiet) und Herkunft je Eintrag für alle Kategorien – ein Baustein statt einer Fassung je Kategorie
    (Leitlinie 2; Frage des Nutzers vom 23.12.2026: „zu den reittieren warum nicht die gleichen filter?“). Zuerst für
    „Gegenstände“ gebaut (ezLexicon/Transmog.lua, Entscheidungen „filter & fundort“ und „Nur Vorhandene (Empfohlen)“),
    hierher verlegt am 23.12.2026.

    Core.Lexicon.Zones.New(o) → z, o = {
        key       Kategorie (Core.Lexicon.Add),
        host      Gastfenster der Kategorie ("book" | "collections"),
        owner     Addon (Fehlerliste, Ticker),
        items(e)  → { itemID … } Gegenstände des Eintrags, deren Herkunft zählt (das Aussehen, das Spielzeug, der
                    Gegenstand, der ein Reittier lehrt),
        list()    → Einträge (freiwillig; ab Werk Core.Lexicon.Entries(key)) }
    z.zoneFilter, z.originFilter  Filter für Core.Lexicon.Add (Gebiet bzw. Herkunft laut Core.Sources, mit valueOf)
    z.OnRender                    für Core.Lexicon.Add(…, { onRender = … }): setzt den Lauf fort
    z:Zone(e) → Schlüssel | false (bekannt, ohne Gebiet) | nil (offen); z:Origin(e) → Art | false | nil
    z:Again(entries)              diese Einträge neu einordnen (etwa nachdem ihre Gegenstände geladen sind)
    z:Name(key) → Name eines Gebietsschlüssels

    Einträge mit eigenem Ort (NPCs: zähmbare Tiere, seltene Gegner; SSOT Teil 2, 23.12.2026 – Nutzer: „aka lexikon soweit
    wie möglich ssot“):
    Zones.OfMap(map) → Zone, Name      Karte auf die Zone hochgerechnet (wie bei Gegenständen)
    Zones.ZoneNames(spots) → { Gebietsname … }   spots = { { map, name } … }: je Ort der Name seiner Zone (über
                                       OfMap), ohne Karte der mitgegebene Name; doppelte nur einmal
    Zones.PlaceFilter(o) → Filter      o = { zones(e) → { Gebietsname … }, key (Kategorie: der gewählte Wert bleibt in
                                       der Liste), list() → Einträge (freiwillig, sonst die des Rahmens), keep(e) → wahr:
                                       in den Werten, single (ein Gebiet je Eintrag: valueOf fürs Zählen), main } – Werte
                                       nach Namen, dazu „Fundort unbekannt“, wenn ein Eintrag keinen hat
    Zones.PlaceLines(add, e, head, unknown)   Ortszeile der Infos: Kopf, „Ort (x, y)“ (e.zone ist der Name von e.map,
                                       zu dem die Koordinaten gehören) oder „unbekannt“
    Zones.FirstBrief(items) → brief, item   erste Kurzherkunft der Gegenstände
    Zones.Place(e, name) → { name, map, x, y } | nil   „Auf Karte“ für einen Eintrag mit map, x, y
    Zones.ItemPlace(items, name) → dasselbe für Gegenstände: der Herkunftsort (brief.place) des ersten Gegenstands mit
                                   Kurzherkunft, als „Ort (Eintrag)“

    Regeln (Reviews vom 23.12.2026):
    - Nie eine Anfrage beim Server: nur Gegenstände, deren Daten der Client schon hat (C_Item.IsItemDataCachedByID);
      die übrigen bleiben offen („Noch nicht ermittelt“). Entscheidung des Nutzers: „Nur Vorhandene (Empfohlen)“.
    - In Scheiben (Zones.SLICE Einträge, Zones.BUDGET ms je Takt, das Budget je Gegenstand geprüft, an der Stelle
      weiter), nur bei offenem Lexikon auf dieser Kategorie, nie im Kampf.
    - Gebiet: die Instanz des Bosses laut AtlasLoot, sonst die erste Fundstelle mit Karte in fester Reihenfolge
      (Core.Sources.Brief, spots; nie der Ort nahe dir), auf die Zone hochgerechnet; der erste Gegenstand mit Gebiet.
      Schätze (Objekte) und verborgene Fundorte nur mit Entdecker-Wissen (Leitlinie 11).
    - Neue Herkunft (SOURCES_BRIEFS_RESET) wiederholt einen fertigen Durchgang frühestens nach Zones.REFRESH Sekunden,
      ohne die Ergebnisse zu leeren; der Schalter „Entdecker-Wissen“ leert sie sofort.
    - Ergebnisse je Eintrags-ID: sie überleben einen Neuaufbau der Liste (Reittiere bauen sie bei jeder Änderung neu).
]]

local Lex = Core.Lexicon
local Zones = {}
Lex.Zones = Zones
Zones.SLICE = 40
Zones.BUDGET = 4
Zones.REFRESH = 300
Zones.TICK = 0.2
local all = {}                       -- alle Bausteine (für die Nachrichten unten)
Zones.all = all

local L = Core.NewLocale({
    LEXICON_ALL_ZONES = "Jeder Fundort", LEXICON_ZONE_UNKNOWN = "Fundort unbekannt",
    LEXICON_ZONE_PENDING = "Noch nicht ermittelt (%d; ohne Daten beim Client, erst nach dem Laden)",
    LEXICON_ALL_ORIGINS = "Jede Herkunft", LEXICON_ORIGIN_UNKNOWN = "Herkunft unbekannt",
    LEXICON_ORIGIN_PENDING = "Herkunft noch nicht ermittelt (%d)",
    LEXICON_ORIGIN_PIN = "%s (%s)",
}, {
    LEXICON_ALL_ZONES = "Any location", LEXICON_ZONE_UNKNOWN = "Location unknown",
    LEXICON_ZONE_PENDING = "Not determined yet (%d; no data in the client until loaded)",
    LEXICON_ALL_ORIGINS = "Any origin", LEXICON_ORIGIN_UNKNOWN = "Origin unknown",
    LEXICON_ORIGIN_PENDING = "Origin not determined yet (%d)",
    LEXICON_ORIGIN_PIN = "%s (%s)",
})
Zones.L = L

local function G(name) return rawget(_G, name) end
local function Explorer() return Lex.Explorer() end      -- eine Fassung (LexiconKit.lua)

-- Daten des Gegenstands schon beim Client? Nie eine Anfrage beim Server
function Zones.Cached(item)
    local api = G("C_Item")
    if api and type(api.IsItemDataCachedByID) == "function" then
        local ok, v = pcall(api.IsItemDataCachedByID, item)
        if ok and not Core.IsSecret(v) then return v == true end
    end
    return Core.ItemNameCached ~= nil and Core.ItemNameCached(item) ~= nil
end

-- Kurzherkunft eines Gegenstands (ezCores Zwischenspeicher, eine Stelle mit ezGear und den Infos des Lexikons)
function Zones.Brief(item)
    local S = Core.Sources
    if not (S and S.BriefCached) then return nil end
    local ok, brief = pcall(S.BriefCached, item)
    return ok and type(brief) == "table" and brief or nil
end

-- Gebiet aus einer Kurzherkunft → Schlüssel, Name | nil
function Zones.OfBrief(brief)
    if type(brief) ~= "table" then return nil end
    local boss = brief.boss
    if type(boss) == "table" and type(boss.instance) == "string" and boss.instance ~= "" then
        return "i:" .. boss.instance, boss.instance
    end
    local map
    for _, spot in ipairs(type(brief.spots) == "table" and brief.spots or {}) do
        local m = type(spot) == "table" and not spot.hidden and Core.Num(spot.map) or nil
        if m and m > 0 and (spot.kind ~= "object" or Explorer()) then map = m break end
    end
    if not map then return nil end
    return Zones.OfMap(map)
end

-- Karte → Zone (Blizzards Kartenbaum über Core.Map.Parent), Name | nil
function Zones.OfMap(map)
    map = Core.Num(map)
    if not map or map <= 0 then return nil end
    local M = Core.Map
    local zone = M and M.Parent and Core.Num((M.Parent(map, "Zone"))) or nil
    zone = zone or map
    return zone, Core.MapName and Core.MapName(zone) or ("#" .. zone)
end

-- Orte » Namen ihrer Zonen (eine Fassung für Questies Fundort und eigene Sichtungen: beide über die Karte, sonst
-- unterschieden sich Questies Gebietsname und Blizzards Kartenname derselben Zone im Filter – Review vom 23.12.2026)
function Zones.ZoneNames(spots)
    local out, seen = {}, {}
    for _, s in ipairs(spots or {}) do
        local name = s.map and select(2, Zones.OfMap(s.map)) or s.name
        if type(name) == "string" and name ~= "" and not seen[name] then seen[name] = true out[#out + 1] = name end
    end
    return out
end

-- Fundort-Filter für Einträge mit eigenem Ort: eine Fassung für zähmbare Tiere und seltene Gegner
local EMPTY = {}
function Zones.PlaceFilter(o)
    local function Of(e)
        local list = o.zones(e)
        return type(list) == "table" and list or EMPTY
    end
    local f = { key = "zone", all = L.LEXICON_ALL_ZONES, scroll = true, main = o.main,
        values = function(entries)
            local seen, out, unknown = {}, {}, false
            for _, e in ipairs((o.list and o.list()) or entries or {}) do
                if not o.keep or o.keep(e) then
                    local ok, zs = pcall(Of, e)
                    zs = ok and zs or EMPTY
                    if #zs == 0 then unknown = true end
                    for _, name in ipairs(zs) do
                        if not seen[name] then seen[name] = true out[#out + 1] = { name, name } end
                    end
                end
            end
            -- der gewählte Wert bleibt in der Liste (wie beim Gebiet der Gegenstände), auch wenn ihn kein Eintrag mehr hat
            local s = o.key and Lex.State and Lex.State(o.key)
            local chosen = s and s.filter and s.filter.zone
            if type(chosen) == "string" and chosen ~= "unknown" and not seen[chosen] then out[#out + 1] = { chosen, chosen } end
            table.sort(out, function(a, b) return a[2] < b[2] end)
            if unknown then out[#out + 1] = { "unknown", L.LEXICON_ZONE_UNKNOWN } end
            return out
        end,
        match = function(e, v)
            local zs = Of(e)
            if v == "unknown" then return #zs == 0 end
            for i = 1, #zs do if zs[i] == v then return true end end
            return false
        end }
    if o.single then f.valueOf = function(e) return Of(e)[1] or "unknown" end end
    return f
end

-- Ortszeile der Infos (zähmbare Tiere, seltene Gegner): e.zone ist der Name der Karte e.map (dorthin gehören x, y)
function Zones.PlaceLines(add, e, head, unknown)
    add(head, "header")
    if e.zone then
        add(e.x and e.y and ("%s (%.1f, %.1f)"):format(e.zone, e.x * 100, e.y * 100) or e.zone, "highlight")
    else
        add(unknown, "hint")
    end
end

-- erste Kurzherkunft der Gegenstände → brief, item | nil
function Zones.FirstBrief(items)
    for _, item in ipairs(items or {}) do
        local b = Zones.Brief(item)
        if b then return b, item end
    end
    return nil
end

-- „Auf Karte“ für einen Eintrag mit eigenem Ort
function Zones.Place(e, name)
    if not (e and e.map and e.x and e.y) then return nil end
    return { name = name or e.name, map = e.map, x = e.x, y = e.y }
end

-- „Auf Karte“ für Gegenstände: der Herkunftsort laut Core.Sources (erster Gegenstand mit Kurzherkunft)
function Zones.ItemPlace(items, name)
    local brief = Zones.FirstBrief(items)
    local p = brief and brief.place
    if type(p) ~= "table" or not (p.map and p.x and p.y) then return nil end
    local at = type(brief.entry) == "table" and brief.entry.name or nil
    return { name = at and name and L.LEXICON_ORIGIN_PIN:format(at, name) or at or name, map = p.map, x = p.x, y = p.y }
end

local Z = {}
Z.__index = Z

function Zones.New(o)
    local z = setmetatable({ o = o, res = {}, names = {}, run = { at = 1, done = false, steps = 0 } }, Z)
    z.OnRender = function() z:Start() end
    z.zoneFilter = z:MakeZoneFilter()
    z.originFilter = z:MakeOriginFilter()
    all[#all + 1] = z
    return z
end

-- was der Server nicht liefert und darum nicht dasteht, zählt in den Werten der Filter nicht mit (24.12.2026)
local function Skipped(z, e) return Lex.Skipped ~= nil and Lex.Skipped(z.o.key, e) end

function Z:List()
    if self.o.list then return self.o.list() or {} end
    return Lex.Entries and Lex.Entries(self.o.key) or {}
end
local function R(z, e)
    local id = e and e.id
    if id == nil then return {} end
    local r = z.res[id]
    if not r then r = {} z.res[id] = r end
    return r
end
function Z:Result(e) return R(self, e) end
function Z:Zone(e) return R(self, e).zone end
function Z:Origin(e) return R(self, e).origin end
function Z:Name(key)
    if self.names[key] then return self.names[key] end
    if type(key) == "string" and key:sub(1, 2) == "i:" then return key:sub(3) end
    if type(key) == "number" and Core.MapName then return Core.MapName(key) end
    return tostring(key)
end

-- einen Eintrag einordnen → Gebiet | false | nil | "later" (Budget aus; beim nächsten Aufruf an der Stelle weiter,
-- je Aufruf mindestens ein Gegenstand)
function Z:For(e, over)
    local r = R(self, e)
    local ok, items = pcall(self.o.items, e)
    items = ok and type(items) == "table" and items or {}
    local from = over and r.at or 1
    local waiting, origin = r.wait or false, r.originSeen
    for n = from, #items do
        local item = items[n]
        if over and n > from and over() then r.at, r.wait, r.originSeen = n, waiting, origin return "later" end
        if Zones.Cached(item) then
            local brief = Zones.Brief(item)
            if brief and brief.kind and origin == nil then origin = brief.kind end
            local key, name = Zones.OfBrief(brief)
            if key then
                -- Herkunft vom selben Gegenstand wie das Gebiet (Review: sonst passten Filter und „Auf Karte“ nicht)
                r.zone, r.name, r.origin, r.at, r.wait, r.originSeen = key, name, brief.kind or origin, nil, nil, nil
                self.names[key] = name
                return key
            end
        else
            waiting = true
        end
    end
    if waiting then r.zone = nil else r.zone = false end
    if origin ~= nil then r.origin = origin elseif waiting then r.origin = nil else r.origin = false end
    r.name, r.at, r.wait, r.originSeen = nil, nil, nil, nil
    return r.zone
end

function Z:Showing()
    local key, host = self.o.key, self.o.host
    return Lex.Current and Lex.Current() == key and (not Lex.IsOpen or Lex.IsOpen(host)) or false
end
function Z:Stop() if self.ticker then self.ticker:Stop() self.ticker = nil end end

function Z:Step()
    local run = self.run
    if run.done then self:Stop() return end
    if not self:Showing() then self:Stop() return end              -- zu: beim nächsten Zeichnen weiter (OnRender)
    if Core.InCombat and Core.InCombat() then return end
    local Over = Lex.Budget(Zones.BUDGET)
    local list = self:List()
    run.list = list
    if #list == 0 then return end                                   -- noch keine Liste: nicht „fertig“ (Review)
    local stop = math.min(#list, run.at + Zones.SLICE - 1)
    local i = run.at
    while i <= stop do
        local e = list[i]
        -- Nachlauf (neue Liste, geladene Gegenstände): nur, was noch offen ist
        local r = run.onlyOpen and self.res[e and e.id]
        if not (r and r.zone ~= nil and r.origin ~= nil) then
            if self:For(e, Over) == "later" then break end
        end
        i = i + 1
        if Over() then break end
    end
    run.at = i
    run.steps = (run.steps or 0) + 1
    local finished = run.at > #list
    if finished then
        run.done, run.finishedAt = true, Core.Uptime and Core.Uptime() or 0
        if run.again then run.stale = true end
        self:Stop()
    end
    if finished or run.steps % 25 == 0 then Lex.Recount(self.o.key) end
end

function Z:Start()
    local run = self.run
    -- fertig, aber die Liste ist neu (Lex.Changed, Ersatzweg der Spielzeuge): offene nachholen, Ergebnisse bleiben
    if run.done and not run.stale and run.list ~= nil and run.list ~= self:List() then
        self.run = { at = 1, done = false, steps = 0, onlyOpen = true }
        run = self.run
    end
    if run.done and run.stale then
        local now = Core.Uptime and Core.Uptime() or 0
        if now - (run.finishedAt or 0) >= Zones.REFRESH then
            self.run = { at = 1, done = false, steps = 0 }
            run = self.run
        end
    end
    if run.done or self.ticker or not Core.Ticker then return end
    local z = self
    self.ticker = Core.Ticker(self.o.owner or Core.name, Zones.TICK, function() z:Step() end, nil, "Lexicon.Zones." .. tostring(self.o.key))
end

-- neue Herkunft: nur vormerken (laufender Durchgang läuft weiter, ein fertiger wiederholt sich frühestens nach REFRESH)
function Z:Reset()
    if self.run.done then self.run.stale = true else self.run.again = true end
end

-- Entdecker-Wissen geändert: sofort leeren und neu (Leitlinie 11 – nichts Verborgenes stehen lassen)
function Z:Explorer()
    self:Stop()
    self.run = { at = 1, done = false, steps = 0 }
    self.res, self.names = {}, {}
    if self:Showing() then self:Start() end
    Lex.Recount(self.o.key)
end

-- offene Einträge nachholen (etwa nachdem ihre Gegenstände geladen sind): als Nachlauf in Scheiben, beim nächsten
-- Zeichnen bzw. Takt – nie sofort im Kampf oder bei geschlossener Kategorie (Review vom 23.12.2026). Mit entries: nur
-- diese, und nur, wenn die Kategorie offen ist und kein Kampf läuft (sonst ebenso als Nachlauf)
function Z:Again(entries)
    if entries and self:Showing() and not (Core.InCombat and Core.InCombat()) then
        for _, e in ipairs(entries) do if R(self, e).zone == nil then self:For(e) end end
        return
    end
    self:Stop()
    self.run = { at = 1, done = false, steps = 0, onlyOpen = true }
    if self:Showing() then self:Start() end
end

-- gewählter Wert eines Filters (bleibt in der Liste, auch bevor der Durchgang ihn wieder sieht)
local function Chosen(z, fkey)
    local s = Lex.State and Lex.State(z.o.key)
    return s and s.filter and s.filter[fkey] or nil
end

function Z:MakeZoneFilter()
    local z = self
    return { key = "zone", all = L.LEXICON_ALL_ZONES, scroll = true,
        valueOf = function(e)
            local v = z:Zone(e)
            if v == false then return "unknown" end
            return v == nil and "pending" or v
        end,
        values = function(entries)
            local names, out, pending = {}, {}, 0
            for _, e in ipairs(entries or {}) do
                local v = not Skipped(z, e) and z:Zone(e)
                if v then names[v] = R(z, e).name or z:Name(v) elseif v == nil then pending = pending + 1 end
            end
            local chosen = Chosen(z, "zone")
            if chosen ~= nil and chosen ~= "unknown" and chosen ~= "pending" and not names[chosen] then
                names[chosen] = z:Name(chosen)
            end
            for key, name in pairs(names) do out[#out + 1] = { key, name } end
            table.sort(out, function(a, b) return a[2] < b[2] end)
            out[#out + 1] = { "unknown", L.LEXICON_ZONE_UNKNOWN }
            if pending > 0 then out[#out + 1] = { "pending", L.LEXICON_ZONE_PENDING:format(pending) } end
            return out
        end,
        match = function(e, v)
            local zone = z:Zone(e)
            if v == "unknown" then return zone == false end
            if v == "pending" then return zone == nil end
            return zone == v
        end }
end

-- Herkunft laut Core.Sources (Quest, Händler, Beute, Objekt, Behälter, Boss, Handwerk) – für Kategorien, deren
-- Client-Daten keine Herkunftsart führen (Spielzeuge, Haustiere)
Zones.ORIGIN_ORDER = { "quest", "vendor", "drop", "boss", "object", "container", "craft" }
function Z:MakeOriginFilter()
    local z = self
    local CL = Core.L
    return { key = "origin", all = L.LEXICON_ALL_ORIGINS,
        valueOf = function(e)
            local v = z:Origin(e)
            if v == false then return "unknown" end
            return v == nil and "pending" or v
        end,
        values = function(entries)
            local seen, pending, out = {}, 0, {}
            for _, e in ipairs(entries or {}) do
                local v = not Skipped(z, e) and z:Origin(e)
                if v then seen[v] = true elseif v == nil then pending = pending + 1 end
            end
            for _, kind in ipairs(Zones.ORIGIN_ORDER) do
                if seen[kind] then out[#out + 1] = { kind, CL["SOURCES_KIND_" .. kind] or kind } end
            end
            out[#out + 1] = { "unknown", L.LEXICON_ORIGIN_UNKNOWN }
            if pending > 0 then out[#out + 1] = { "pending", L.LEXICON_ORIGIN_PENDING:format(pending) } end
            return out
        end,
        match = function(e, v)
            local o = z:Origin(e)
            if v == "unknown" then return o == false end
            if v == "pending" then return o == nil end
            return o == v
        end }
end

if Core.Listen then
    Core.Listen("SOURCES_BRIEFS_RESET", function() for _, z in ipairs(all) do z:Reset() end end, Core.name)
    Core.Listen(Core.OWN_SETTING_CHANGED or "OWN_SETTING_CHANGED", function(group, key)
        if group == "discovery" and key == "explorer" then for _, z in ipairs(all) do z:Explorer() end end
    end, Core.name)
end
