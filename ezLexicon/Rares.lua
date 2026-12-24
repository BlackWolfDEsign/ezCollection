local ADDON, ns = ...
local Core = ezCore
local L = ns.L

--[[
    Kategorie „Seltene Gegner“ des Lexikons (22.12.2026; Plan in docs/roadmap/lexikon.md, Abschnitt 5). Entscheidung des
    Nutzers, wörtlich: „JA, datenquelle kann auch rarescanner sein, als idee“ (ROADMAP-Index). Gebaut mit Questie als
    Quelle zur Laufzeit (Leitlinie 11: Client zuerst – der Client kennt seltene Gegner erst, wenn man sie sieht –, dann
    die Datenbank eines installierten Addons); RareScanner ist als weitere Quelle vorgemerkt (docs/fremd-addons.md,
    vorher Lizenz lesen, Leitlinie 10).

    Eigene Sichtungen (Core.Rares.Mine) stehen immer da – Entscheidung des Nutzers „eigene Sichtungen immer“ (22.12.2026).
    Seltene Gegner laut Questie sind Entdecker-Wissen (Leitlinie 11): diese Einträge nur mit „Entdecker-Wissen zeigen“ (ezCore, Seite
    „ezCollection“); ohne den Schalter steht die Kategorie mit einem Satz, wie man sie einschaltet. Die Liste entsteht
    in Scheiben aus Questies NPC-IDs (R.SLICE IDs, höchstens R.BUDGET Millisekunden je Takt, nie im Kampf; Rang 2
    „Selten-Elite“ und 4 „Selten“ laut QuestieDB, Q.RARE_RANKS) und nur im Arbeitsspeicher – nichts gespeichert,
    nichts kopiert (Leitlinie 10). Jede Angabe nennt „laut Questie“.
]]

local R = {}
ns.Rares = R
R.KEY = "rares"
R.SLICE = 300           -- höchstens so viele IDs je Takt
R.BUDGET = 4            -- und höchstens so viele Millisekunden je Takt (debugprofilestop)

local function Q() return Core.Sources and Core.Sources.Questie end
local function Lex() return Core.Lexicon end
local function X() return ns.TameLexicon end
function R.Explorer() return Core.Lexicon.Explorer() end       -- eine Fassung (ezCore, LexiconKit.lua)
function R.Allowed() return ns.Enabled("collections") end

---------------------------------------------------------------------------
-- Liste aus Questie (in Scheiben)
---------------------------------------------------------------------------

R.scan = { list = {}, at = 1 }
local ticker
local function Stop() if ticker then ticker:Stop() end end

-- Fraktion des Spielers als Questies Kürzel („A“, „H“) | nil
local function MyFaction()
    local ok, group = pcall(rawget(_G, "UnitFactionGroup") or function() return nil end, "player")
    if not ok or Core.IsSecret(group) then return nil end
    return group == "Alliance" and "A" or group == "Horde" and "H" or nil
end
-- freundlich laut Questie (friendlyToFaction: „A“, „H“, „AH“): für beide Seiten, oder für die eigene Fraktion
function R.Friendly(friendly, mine)
    if type(friendly) ~= "string" or friendly == "" then return false end
    if friendly:find("A", 1, true) and friendly:find("H", 1, true) then return true end
    return mine ~= nil and friendly:find(mine, 1, true) ~= nil
end

-- Eintrag aus Questies Antwort (Q.Npc) → { id, npc, name, lo, hi, rarity, zone, map, x, y, search }
function R.Entry(id, q)
    local rarity = (Core.Num(q.rank) == 2) and "rareelite" or "rare"
    return { id = id, npc = id, name = Core.Lexicon.NameOr(q.name, id), lo = q.lo, hi = q.hi, rarity = rarity,
        zone = q.zone, map = q.map, x = q.x, y = q.y, search = q.zone }
end

-- Liste vergessen (Schalter aus: keine Fundorte im Arbeitsspeicher; nächster Lauf von vorn)
function R.Forget()
    Stop()
    R.scan = { list = {}, at = 1 }
end

function R.Step()
    local s = R.scan
    if s.done then Stop() return end
    -- Schalter mitten im Lauf aus: anhalten und vergessen (Leitlinie 11)
    if not (R.Allowed() and R.Explorer()) then R.Forget() return end
    if Core.InCombat() then return end
    local q = Q()
    if not (q and q.Ready and q.Npc and q.NpcIds and q.NpcRank) then Stop() return end
    -- QuestieDB fehlt oder antwortet anders: anhalten (Neustart beim nächsten Zeigen der Kategorie)
    local okReady, ready, why = pcall(q.Ready)
    if not (okReady and ready == true) then
        if not okReady or why == "missing" or why == "shape" then Stop() end
        return
    end
    if not s.ids then
        s.ids = q.NpcIds()
        if not s.ids then Stop() return end
        s.total = #s.ids
    end
    local Over = Core.Lexicon.Budget(R.BUDGET)
    local stop = math.min(#s.ids, s.at + R.SLICE - 1)
    local i, found, mine = s.at, false, MyFaction()
    while i <= stop do
        local id = Core.Num(s.ids[i])
        -- erst nur der Rang (ein Feld), den Rest nur für seltene (Review vom 22.12.2026)
        local rank = id and q.NpcRank(id)
        if rank == 2 or rank == 4 then
            local e = q.Npc(id, { explorer = true })
            if type(e) == "table" and e.rare and not R.Friendly(e.friendly, mine) and type(e.name) == "string" then
                s.list[#s.list + 1] = R.Entry(id, e)
                found = true
            end
        end
        i = i + 1
        if Over() then break end
    end
    s.at = i
    if s.at > #s.ids then
        s.done, s.ids = true, nil          -- die ID-Liste nicht behalten
        Stop()
    end
    if (found or s.done) and Lex() then Lex().Changed(R.KEY) end
end

-- Durchlauf nur, wenn die Kategorie gezeigt wird (aus R.Entries): nichts im Hintergrund, solange das Lexikon zu ist
function R.Start()
    if R.scan.done or (ticker and ticker:Running()) or not (R.Allowed() and R.Explorer()) then return end
    ticker = Core.Ticker(ADDON, 0.1, R.Step, nil, "Rares.Scan")
end

-- entsteht die Liste gerade? (Prüfschritt „lexmodell“: er sähe sonst nur die eigenen Sichtungen)
function R.Loading() return not R.scan.done and ticker ~= nil and ticker:Running() == true end

-- Eigene Sichtungen (ezCore, Core.Rares.Mine) – laut Entscheidung des Nutzers „eigene Sichtungen immer“, auch ohne
-- „Entdecker-Wissen zeigen“ (ROADMAP-Index, 22.12.2026). Gebiet laut Client (C_Map). Zwischengespeichert: neu bei
-- DB_CHANGED („rare“, „npc“, „spot“, „text“), DB_READY und den Schaltern (Review vom 22.12.2026: sonst je Bild mehrmals).
-- Bewusst anders als die Liste laut Questie: eigene Sichtungen fallen nicht nach Fraktion heraus (ezCore merkt die Seite
-- nicht) – was du selbst als selten gesehen hast, steht da.
local mineCache
function R.ForgetMine() mineCache = nil end
function R.Mine()
    if mineCache then return mineCache end
    local CR = Core.Rares
    local out = {}
    for _, m in ipairs(CR and CR.Mine and CR.Mine() or {}) do
        local map = Core.Num(m.map)
        if map and map <= 0 then map = nil end
        local info = map and Core.Map and Core.Map.Info and Core.Map.Info(map)
        local zone = type(info) == "table" and type(info.name) == "string" and info.name or nil
        out[#out + 1] = { id = m.npc, npc = m.npc, name = m.name, lo = m.lo, hi = m.hi,
            rarity = m.tier == "rareelite" and "rareelite" or "rare", zone = zone, map = map, x = m.x, y = m.y,
            search = zone, seen = { cnt = m.cnt, last = m.last, dead = m.dead } }
    end
    mineCache = out
    return out
end

-- Eintrag für die Liste (Kopie: der Zwischenspeicher bleibt unverändert); ohne Namen „#NPC“
local function OwnEntry(m)
    local e = {}
    for k, v in pairs(m) do e[k] = v end
    e.name = e.name or Core.Lexicon.NameOr(nil, e.npc)
    return e
end

-- eigene Sichtung und Questie zu einem Eintrag: Name, Stufe und Seltenheit laut Questie (den eigenen Namen nur, wenn
-- Questie keinen hat); der Ort als Block – nur wenn Questie Karte und Koordinaten hat, sonst der eigene ganz
function R.Merge(own, q)
    local e = OwnEntry(own)
    e.name = q.name or own.name or e.name
    e.lo, e.hi, e.rarity = q.lo or own.lo, q.hi or own.hi, q.rarity or own.rarity
    if q.map and q.x and q.y then e.zone, e.map, e.x, e.y, e.search = q.zone, q.map, q.x, q.y, q.zone end
    e.questie = true
    return e
end

function R.Entries()
    if not R.Allowed() then return {} end
    local out, at = {}, {}
    for _, m in ipairs(R.Mine()) do at[m.npc] = m end
    local merged = {}
    if R.Explorer() then
        R.Start()
        for _, q in ipairs(R.scan.list) do
            local own = at[q.npc]
            if own then merged[q.npc] = R.Merge(own, q) else out[#out + 1] = q end
        end
    end
    for _, m in ipairs(R.Mine()) do out[#out + 1] = merged[m.npc] or OwnEntry(m) end
    return out
end

---------------------------------------------------------------------------
-- Anzeige
---------------------------------------------------------------------------

-- Gebiet für den Filter: die Zone des Orts (Core.Lexicon.Zones.ZoneNames, eine Fassung für alle Einträge mit eigenem
-- Ort; je Karte einmal gerechnet, Questies Fundort und eigene Sichtungen gleich benannt)
function R.ZoneOf(e)
    if e.zonesFor ~= (e.map or false) or not e.zones then
        e.zones = Core.Lexicon.Zones.ZoneNames((e.map or e.zone) and { { map = e.map, name = e.zone } } or {})
        e.zonesFor = e.map or false
    end
    return e.zones
end
R.ZONE_FILTER = Core.Lexicon.Zones.PlaceFilter({ key = R.KEY, single = true, zones = R.ZoneOf,
    keep = function(e) return not Core.Lexicon.Skipped(R.KEY, e) end })      -- ausgeblendete zählen nicht mit
-- Gebiete aus den fertigen Einträgen (die der Filter bekommt): ein Gebiet trifft immer einen Eintrag
function R.Zones(entries)
    local out = {}
    for _, v in ipairs(R.ZONE_FILTER.values(entries or R.Entries())) do if v[1] ~= "unknown" then out[#out + 1] = v[1] end end
    return out
end

local function LevelText(e)
    if not e.lo then return nil end
    if e.hi and e.hi ~= e.lo then return ("%d–%d"):format(e.lo, e.hi) end
    return tostring(e.lo)
end

function R.Row(e)
    local level = LevelText(e)
    return tostring(e.name) .. (level and (" " .. Core.Grey(level)) or "")
end

function R.Detail(e, detail)
    local lines = {}
    local function Add(text, role) lines[#lines + 1] = { text, role } end
    local level = LevelText(e)
    local head = L["LEX_RARITY_" .. (e.rarity or "rare")] or ""
    if level then head = L.LEX_HEAD_LEVEL:format(level) .. " · " .. head end
    Add(head, "highlight")
    Core.Lexicon.Zones.PlaceLines(Add, e, L.LEX_SEC_PLACE, L.LEX_ZONE_UNKNOWN)
    if e.seen then
        local when = e.seen.last and Core.DateText and Core.DateText(e.seen.last, "full", "server") or nil
        Add(when and L.LEX_RARES_SEEN:format(e.seen.cnt or 1, when) or L.LEX_RARES_SEEN_N:format(e.seen.cnt or 1), "good")
    end
    if detail then
        if e.questie and e.seen then Add(L.LEX_RARES_SRC_BOTH, "hint")
        elseif e.seen then Add(L.LEX_RARES_SRC_OWN, "hint")
        else Add(L.LEX_RARES_SRC, "hint") end
    end
    return lines, not detail
end

function R.Tip(e, tooltip) Core.Lexicon.LinesTip(tooltip, R.Row(e), (R.Detail(e, false))) end

function R.Status()
    if not R.Allowed() then return "" end
    if not R.Explorer() then
        local n = #R.Mine()
        return n > 0 and L.LEX_RARES_OWN_ONLY:format(n) or ""
    end
    local s = R.scan
    local own = #R.Mine()
    local function Own(text) return own > 0 and (text .. L.LEX_RARES_PLUS_OWN:format(own)) or text end
    if s.done then return Own(L.LEX_RARES_DONE:format(#s.list)) end
    if s.ids then return Own(L.LEX_RARES_SCAN:format(#s.list, math.min(s.at - 1, s.total or #s.ids), s.total or #s.ids)) end
    local loading = Core.OtherAddOn and Core.OtherAddOn("QuestieDB")
    return Own(loading and L.LEX_RARES_LOADING or L.LEX_RARES_NO_QUESTIE)
end

R.FILTERS = {
    R.ZONE_FILTER,
    { key = "rarity", all = L.LEX_ALL_RARITY,
        values = function() return { { "rare", L.LEX_RARITY_rare }, { "rareelite", L.LEX_RARITY_rareelite } } end,
        match = function(e, v) return e.rarity == v end },
}

-- Sortieren wie bei den zähmbaren Tieren (ns.TameLexicon, eine Stelle), in dieser Reihenfolge: Nähe zuerst
R.SORT_KEYS = { "near", "level", "name", "rarity" }
local function Sorts()
    local by, out = {}, {}
    for _, so in ipairs(X() and X().SORTS or {}) do by[so.key] = so end
    for _, key in ipairs(R.SORT_KEYS) do if by[key] then out[#out + 1] = by[key] end end
    return out
end
-- Kreaturen kennt der Server-Abgleich nur als „geantwortet“ (Core.NpcInfo.Shipped, eigene Abfragen); Schweigen ist keine
-- Absage – der Eintrag bleibt stehen, mit Hinweis (Orchestrator am 24.12.2026: „ein echtes ? bleibt sichtbar“)
function R.Unanswered(e)
    local N = Core.NpcInfo
    if e.seen or not N then return false end
    return not ((N.Shipped and N.Shipped(e.npc)) or (N.Info and N.Info(e.npc)))
end
function R.Internal(e) return not e.seen and Core.InternalName(e.name, "npc") end

function R.Register()
    local Lx = Lex()
    if not (Lx and Lx.Add) then return false end
    return Lx.Add(R.KEY, { owner = ADDON, order = 50, host = "collections", title = L.LEX_CAT_RARES,
        icon = "Interface\\Icons\\Ability_Hunter_MasterMarksman", allowed = R.Allowed,
        -- „folgt“-Satz nur ohne Schalter und ohne eigene Sichtung (sonst stehen die eigenen da)
        soon = function() return not R.Explorer() and #R.Mine() == 0 and L.LEX_SOON_RARES_EXPLORER or nil end,
        entries = R.Entries, loading = R.Loading, filters = R.FILTERS, sorts = Sorts(), unanswered = R.Unanswered, internal = R.Internal,
        prepare = X() and X().Prepare or nil,
        row = R.Row, marks = function() return X() and X().RARE_MARK or "" end, detail = R.Detail, tip = R.Tip, status = R.Status,
        always = function(e) return e.seen ~= nil end,      -- selbst Gesehenes steht immer da (Leitlinie 11)
        model = function(e, peek)                 -- peek: nur nachsehen, nichts fragen (Core.Lexicon.NoModel)
            if not peek and Core.NpcInfo and Core.NpcInfo.Want then Core.NpcInfo.Want(e.npc) end
            return { creature = e.npc }
        end,
        place = function(e) return Core.Lexicon.Zones.Place(e) end })
end

ns.OnReady(function() R.Register() end)
-- Schalter: aus vergisst die Liste, an zeigt sie neu (der Durchlauf beginnt, sobald die Kategorie gezeigt wird)
local function Toggled()
    R.ForgetMine()
    if not (R.Allowed() and R.Explorer()) then R.Forget() end
    if Lex() then Lex().Changed(R.KEY) Lex().Update() end
end
ns.OnSettingChanged(function(key) if key == "collections" then Toggled() end end)
Core.Listen(Core.OWN_SETTING_CHANGED, function(group, key)
    if group == "discovery" and key == "explorer" then Toggled() end
end, ADDON)
-- neue eigene Sichtung (ezCore, Datenbank „rare“): Kategorie neu zeigen
R.MINE_TABLES = { rare = true, npc = true, spot = true, text = true }
Core.Listen("DB_CHANGED", function(name)
    if R.MINE_TABLES[name] then
        R.ForgetMine()
        if Lex() then Lex().Changed(R.KEY) end
    end
end, ADDON)
Core.Listen("DB_READY", function() R.ForgetMine() if Lex() then Lex().Changed(R.KEY) end end, ADDON)
-- Questies Index fertig: Kategorie neu zeigen (ruft R.Entries und damit den Durchlauf, wenn das Lexikon offen ist)
Core.Listen("QUESTIE_SPAWNS", function(map, state)
    if map == nil and state == "index" and not R.scan.done and Lex() then Lex().Changed(R.KEY) end
end, ADDON)
