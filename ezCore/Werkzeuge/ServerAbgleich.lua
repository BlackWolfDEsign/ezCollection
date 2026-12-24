local _, ns = ...
local Core = ezCore

--[[
    Server-Abgleich (22.12.2026; Wunsch des Nutzers, wörtlich: „bevor ich das für alle befehle mache: kannst du mir nicht
    einen befehl erstellen womit ich ALLES interessante für ez von den servern abfragen kann?“ und „ggf. noch andere
    module für die ich informationen so abfragen soolll?“). EIN Lauf für alles, was Module vom Forever-Server wissen
    wollen und der Client nicht hat: Module melden Teile an, jeder Teil hat eine Art (SC.KINDS: „npc“ – Tooltip-Abfrage je
    NPC-ID über Core.NpcInfo, „item“ – Gegenstandsdaten, „quest“ – Questdaten).

      Core.ServerCheck.Register(key, {
          owner = "ezLexicon", title = "Zähmbare Tiere des Lexikons", kind = "npc", tag = "EZLEX1",
          ids = function(peek) → { id, … } [, info] | nil, "pending" | "later"   info[id] = Zusatz für die Zeile; peek: nur
                                                   die Übersicht (nichts laden – „later“ = wird beim Start geladen)
          line = function(id, answer, info) → Zeile     answer = Antwort der Art oder nil (nach allen Abrufen keine)
      })
      Core.ServerCheck.Start(out, { label = "alles" | "familie 27", parts = { "lexikon", … } | { { key, ids, info } } })

    Befehl: /ez debug pruefe server [alles | <Teil>,<Teil> | offen | neu | pause | weiter | stopp | zeigen [n] |
      zeigen voll [n] | verwerfen]
      ohne Zusatz: die Teile mit Zahl der IDs und geschätzter Dauer; „alles“ öffnet das Startfenster für alle Teile.
      „offen“ (24.12.2026, Nutzer: „Ja, Nachlauf (Empfohlen)“): fragt im fertigen Lauf nur die Zeilen ohne Antwort („?“)
      noch einmal; alle anderen Zeilen bleiben. Danach zeigt „zeigen“ den Kurzbericht (SC.Brief), „zeigen voll“ alles.
    Eine ID wird je Art nur einmal gefragt (der erste Teil, der sie nennt, bekommt die Zeile). Ein Lauf zur Zeit; je ID
    ein Abruf alle SC.GAP Sekunden, ohne Antwort bis zu #SC.RETRIES weitere; im Kampf wartet er. Der Stand liegt in
    ezCoreDB.serverCheck: Nach /reload oder Logout geht ein nicht angehaltener Lauf nach SC.RESUME_DELAY Sekunden von
    selbst weiter (ohne Tastaturfokus) – ein vom Spieler pausierter oder wegen Schweigens angehaltener nicht; ein
    beendeter mit „alles“ (bzw. „neu“ verwirft ihn).
    Fenster: ezCores Kopierfeld (Core.TextDialog) zeigt oben den Stand („Teil n von m: x von y – gesamt …, Restzeit …“,
    oder warum er wartet); Knöpfe „Pause“/„Weiter“, „Stopp“ (beendet, zeigt den Bericht des Geprüften), „Schließen“
    (nur das Fenster – der Lauf geht weiter, „zeigen“ holt es). Am Ende der Bericht in Teilen zu höchstens
    SC.PART_CHARS Zeichen (das Kopierfeld bleibt flüssig, eine Nachricht im Chat nicht zu lang), jeder mit Kopfzeile
    „<Tag>;<Build>;<Sprache>;<Teil>;<Zeilen>[;Teil k/m]“; Knopf „Nächster Teil“. tools/familien_abgleich.lua setzt die
    Teile wieder zusammen und nennt fehlende. Ein offenes Fenster eines anderen Moduls wird nie ersetzt.
    Schonend für den Server (Nutzer am 22.12.2026: „Alles in einem lauf gerne, so dass Blizzard nicht Rum heult“): nur
    die gewöhnlichen Abfragen, die jedes Addon nutzt (Tooltip eines NPC-Links, Gegenstands- und Questdaten anfordern),
    keine geschützten Aufrufe. Ruhiges Tempo: eine Abfrage alle SC.GAP Sekunden (2,5 je Sekunde), nach je SC.BLOCK
    Abfragen SC.BLOCK_PAUSE Sekunden Pause. Bleiben Antworten aus (von den letzten SC.WINDOW mehr als SC.SLOW_SHARE), wird
    der Takt langsamer (bis SC.GAP_MAX; NPCs bis SC.GAP_MAX_NPC), danach wieder ruhig schneller. Nur Gegenstände und
    Quests kennen eine ausdrückliche Absage – SC.FAIL_STOP Mal Schweigen in Folge halten dort den Lauf an (Hinweis im
    Fenster, „Weiter“ fragt die schweigenden IDs noch einmal, je ID höchstens einmal). Er wartet im Kampf, in Instanzen, Schlachtfeldern und Arenen,
    beim Laden, bei offenem Auktionshaus, solange ezCores Tooltip-Abfragen anstehen und bei einer Bildrate unter
    SC.FPS_MIN. Vor dem Start nennt das Fenster die geschätzte Dauer, der Knopf „Starten“ beginnt; im Lauf „Pause“/
    „Weiter“, „Stopp“ und „Schließen“.
    Nur lesen – bis auf eines: die Art „npc“ sichert eine Antwort „Wildtier“ wie der Abgleich des Lexikons
    (Core.NpcInfo.Save, Tabelle npc, nur wenn ezCores Datenbank sammelt; seit 23.12.2026, damit ein Lauf Tiere fürs
    Lexikon bestätigt). Ausgabe nur deutsch (Leitlinie 7, Ausnahme für Diagnose).
]]

local SC = {}
Core.ServerCheck = SC
SC.GAP = 0.4             -- Sekunden zwischen zwei Abfragen (2,5 je Sekunde; der Abgleich des Lexikons nimmt 0,25)
SC.GAP_MAX = 2.0         -- so langsam höchstens, wenn Antworten ausbleiben (Gegenstände, Quests)
SC.GAP_MAX_NPC = 1.0     -- bei NPCs höchstens so langsam (eine unbekannte ID bleibt leer – das ist kein Zeichen)
SC.BLOCK = 100           -- nach so vielen Abfragen …
SC.BLOCK_PAUSE = 8       -- … so viele Sekunden Pause
SC.WINDOW = 20           -- über so viele fertige IDs wird die Ausfallquote gemessen
SC.SLOW_SHARE = 0.5      -- mehr Ausfälle als dieser Anteil: Takt langsamer
SC.FAIL_STOP = 40        -- so oft in Folge Schweigen des Servers (Gegenstände, Quests): Lauf hält an (Drosselung?)
SC.FPS_MIN = 20          -- darunter wartet der Lauf
SC.BLOCKED_WAIT = 2      -- Sekunden bis zum nächsten Blick, solange etwas den Lauf aufhält
SC.SLICE, SC.SLICE_BUDGET = 300, 4   -- Listen der Teile: höchstens so viele IDs bzw. Millisekunden je Bild
SC.RETRIES = { 2, 4 }    -- weitere Abrufe nach so vielen Sekunden, nur für IDs ohne Antwort
SC.PART_CHARS = 20000    -- höchstens so viele Zeichen je Teil des Berichts
SC.STATUS_EVERY = 10     -- der Stand im Fenster alle so viele IDs neu
SC.RESUME_DELAY = 10     -- Sekunden nach dem Anmelden, bis ein Lauf weitergeht
SC.KEEP = 500            -- ein Lauf mit mehr IDs, angehalten oder fertig, (oder „alles“) wird nur mit „neu“/„verwerfen“ ersetzt
SC.TITLE = "Server-Abgleich"
SC.parts, SC.order = {}, {}
SC.run = nil             -- laufender Lauf (Zustand, Warteschlangen)
SC.state = nil           -- Zustand des letzten Laufs (ezCoreDB.serverCheck, sonst nur für die Sitzung)

local function G(name) return rawget(_G, name) end
local function Plain(v) if v == nil or Core.IsSecret(v) then return nil end return v end
local runCount = 0
-- Kennung eines Laufs: Serverzeit (sonst Sitzungszeit) und Zähler
local function RunId()
    runCount = runCount + 1
    local t = G("GetServerTime")
    local now = type(t) == "function" and Plain(t()) or math.floor(Core.Uptime())
    return ("%s-%d"):format(tostring(now), runCount)
end

---------------------------------------------------------------------------
-- Arten
---------------------------------------------------------------------------
SC.KINDS = {}
-- jeder Lauf hält den Abgleich des Lexikons an (Sperre in Core.NpcInfo, seine Einstellung bleibt unberührt): sonst
-- doppelte Last am Server – und dessen zweite Abrufe hielten NpcInfo.Busy und damit Gegenstands- und Quest-Läufe für
-- immer auf (Spieltest vom 23.12.2026: „der lauf bleibt bei 0 von 572“, quests2 bei laufendem Abgleich des Lexikons)
local function HoldScan() local NI = Core.NpcInfo if NI and NI.Hold then NI.Hold("ServerCheck", true) end end
local function FreeScan() local NI = Core.NpcInfo if NI and NI.Hold then NI.Hold("ServerCheck", false) end end
SC.KINDS.npc = {
    title = "NPCs (Tooltip)",
    Ready = function()
        local tip = G("C_TooltipInfo")
        return tip and tip.GetHyperlink and Core.NpcInfo and Core.NpcInfo.Query and true or false
    end,
    -- Antwort: Felder mit Namen (Core.NpcInfo.Fields) | nil (keine Zeilen oder nur Platzhalter)
    Ask = function(id)
        local NI = Core.NpcInfo
        local q = NI.Query(NI.Link(id))
        if not (q and type(q.lines) == "table" and #q.lines > 0 and NI.Fields) then return nil end
        local f = NI.Fields(q.lines)
        -- die Antwort sichern wie der Abgleich des Lexikons (Wildtier: Name und bst = 1) – ein Lauf bestätigt damit
        -- Tiere fürs Lexikon (Entscheidung des Nutzers vom 23.12.2026: „nur was der server als tier bestätigt“)
        if f and f.name and NI.Save then NI.Save(id, q, true) end
        return f and f.name and f or nil
    end,
    Pause = HoldScan, Resume = FreeScan,
}

-- Gegenstände: Name, Qualität, Stufe, Mindeststufe vom Client; fehlt er, fordert der Client ihn beim Server an (wie jedes
-- Addon, Antwort kommt mit GET_ITEM_INFO_RECEIVED; der Lauf fragt nach SC.RETRIES erneut)
local function ItemInfo(id)
    local I = G("C_Item")
    local fn = I and I.GetItemInfo or G("GetItemInfo")
    if type(fn) ~= "function" then return nil end
    local ok, name, _, quality, level, minLevel = pcall(fn, id)
    if not ok then return nil end
    return Plain(name), Plain(quality), Plain(level), Plain(minLevel)
end
-- ausdrückliche Antworten des Servers (auch „gibt es nicht“) je Art: replied[kind][id] = true | false – nur für IDs, die
-- der Lauf gerade anfordert (asking; sonst wüchse die Liste mit jedem Gegenstand, der irgendwo lädt – Review). Gegenstände
-- antworten über ITEM_DATA_LOAD_RESULT (laut Probe vom 14.11.2026 kommen dort auch die Absagen, docs/datenkatalog-client.md),
-- GET_ITEM_INFO_RECEIVED zusätzlich; Quests über QUEST_DATA_LOAD_RESULT.
SC.replied = { item = {}, quest = {} }
SC.asking = { item = {}, quest = {} }
local function Heard(kind, id, success)
    id = Core.Num(Plain(id))
    -- eine Absage gewinnt (ein späteres Ereignis ohne Angabe macht sie nicht zur Antwort)
    if id and SC.asking[kind][id] and SC.replied[kind][id] ~= false then SC.replied[kind][id] = Plain(success) ~= false end
end
local function ForgetAsking() for kind in pairs(SC.asking) do SC.asking[kind], SC.replied[kind] = {}, {} end end
function SC.Done(kind, id)
    if SC.asking[kind] then SC.asking[kind][id], SC.replied[kind][id] = nil, nil end
end
if ns.On then
    ns.On("ITEM_DATA_LOAD_RESULT", function(_, id, success) Heard("item", id, success) end)
    ns.On("GET_ITEM_INFO_RECEIVED", function(_, id, success) Heard("item", id, success) end)
    ns.On("QUEST_DATA_LOAD_RESULT", function(_, id, success) Heard("quest", id, success) end)
end
SC.KINDS.item = {
    title = "Gegenstände", signals = true,
    Ready = function()
        local I = G("C_Item")
        return I and type(I.RequestLoadItemDataByID) == "function" and (I.GetItemInfo or G("GetItemInfo")) and true or false
    end,
    -- → Antwort | false (der Server sagt „gibt es nicht“) | nil, geantwortet? (letzter Versuch: nur lesen)
    Ask = function(id, last)
        -- schon beim Client (Zwischenspeicher)? Dann ohne Anfrage – die Zeile vermerkt es (cached), damit „sofort aus dem
        -- Client“ und „nachgeladen“ im Bericht getrennt bleiben (Review vom 23.12.2026)
        local I = G("C_Item")
        local cached
        if I and type(I.IsItemDataCachedByID) == "function" then
            local okC, c = pcall(I.IsItemDataCachedByID, id)
            cached = okC and Plain(c) == true or false
        end
        local name, quality, level, minLevel = ItemInfo(id)
        if type(name) == "string" and name ~= "" then
            local was = SC.asking.item[id] and "s" or (cached and "c" or "-")
            return { name = name, quality = quality, level = level, minLevel = minLevel, cache = was }
        end
        local r = SC.replied.item[id]
        if r == false then return false end
        if not last then SC.asking.item[id] = true pcall(G("C_Item").RequestLoadItemDataByID, id) end
        return nil, r ~= nil
    end,
    Pause = HoldScan, Resume = FreeScan,
}
-- Quests: Titel vom Client; fehlt er, fordert der Client die Quest beim Server an (QUEST_DATA_LOAD_RESULT)
SC.KINDS.quest = {
    title = "Quests", signals = true,
    Ready = function()
        local QL = G("C_QuestLog")
        return QL and type(QL.RequestLoadQuestByID) == "function" and type(QL.GetTitleForQuestID) == "function" or false
    end,
    Ask = function(id, last)
        local QL = G("C_QuestLog")
        local ok, title = pcall(QL.GetTitleForQuestID, id)
        title = ok and Plain(title) or nil
        if type(title) == "string" and title ~= "" then
            local level
            if type(QL.GetQuestDifficultyLevel) == "function" then
                local okL, l = pcall(QL.GetQuestDifficultyLevel, id)
                level = okL and Plain(l) or nil
            end
            return { name = title, level = level }
        end
        local r = SC.replied.quest[id]
        if r == false then return false end
        if not last then SC.asking.quest[id] = true pcall(QL.RequestLoadQuestByID, id) end
        return nil, r ~= nil
    end,
    Pause = HoldScan, Resume = FreeScan,
}

-- def.order: Reihenfolge im Lauf „alles“ (kleiner zuerst; ohne: hinten, in der Reihenfolge der Anmeldung)
local registered = 0
function SC.Register(key, def)
    if type(key) ~= "string" or type(def) ~= "table" or type(def.ids) ~= "function" or type(def.line) ~= "function" then
        return false
    end
    def.kind = def.kind or "npc"
    if not SC.KINDS[def.kind] then return false end
    def.key, def.tag, def.title = key, def.tag or "EZSRV1", def.title or key
    if not SC.parts[key] then
        registered = registered + 1
        def.seq = registered
        SC.order[#SC.order + 1] = key
    else
        def.seq = SC.parts[key].seq
    end
    SC.parts[key] = def
    table.sort(SC.order, function(a, b)
        local x, y = SC.parts[a], SC.parts[b]
        local ox, oy = tonumber(x.order) or 1000, tonumber(y.order) or 1000
        if ox ~= oy then return ox < oy end
        return x.seq < y.seq
    end)
    return true
end

-- Liste in Scheiben bauen (für Teile, die viele IDs durchsehen): SC.Sliced(key, all, test) → Liste, info | nil,
-- "pending". all = Liste aller Kandidaten oder fn → Liste | nil, "pending"; test(id) → behalten?, Zusatz. Je Bild höchstens
-- SC.SLICE IDs bzw. SC.SLICE_BUDGET ms; das Ergebnis bleibt für die Sitzung (SC.Forget(key) verwirft es).
SC.slices = {}
function SC.Forget(key) SC.slices[key] = nil end
local function SliceStep(key)
    local s = SC.slices[key]
    if not s or s.done then return end
    local clock = G("debugprofilestop")
    local t0 = type(clock) == "function" and clock() or nil
    local n = 0
    while s.at <= #s.all do
        local id = s.all[s.at]
        s.at = s.at + 1
        local ok, keep, extra = pcall(s.test, id)
        if ok and keep then s.found[#s.found + 1] = id if extra ~= nil then s.info[id] = extra end end
        n = n + 1
        if n >= SC.SLICE or (t0 and clock() - t0 >= SC.SLICE_BUDGET) then break end
    end
    if s.at > #s.all then s.done = true return end
    local timer = G("C_Timer")
    if timer and timer.After then timer.After(0, function() Core.Try(Core.name, "ServerCheck slice", SliceStep, key) end)
    else SliceStep(key) end
end
function SC.Sliced(key, all, test)
    local s = SC.slices[key]
    if not s then
        if type(all) == "function" then
            local list, why = all()
            if list == nil and (why == "pending" or why == "later") then return nil, why end
            all = list
        end
        s = { all = type(all) == "table" and all or {}, at = 1, found = {}, info = {}, test = test }
        SC.slices[key] = s
        SliceStep(key)
    end
    if not s.done then return nil, "pending" end
    return s.found, s.info
end

---------------------------------------------------------------------------
-- Zustand
---------------------------------------------------------------------------
local function Saved()
    local db = G("ezCoreDB")
    return type(db) == "table" and db or nil
end
function SC.Load()
    local db = Saved()
    local st = db and db.serverCheck
    if type(st) == "table" and type(st.ids) == "table" and type(st.lines) == "table" and type(st.parts) == "table"
        and type(st.kinds) == "table" and type(st.info) == "table" then
        SC.state = st
    end
    return SC.state
end
local function Keep(st)
    SC.state = st
    local db = Saved()
    if db then db.serverCheck = st end
end

local function Done(st) local n = 0 for _ in pairs(st.lines) do n = n + 1 end return n end
local function PartOf(st, i)
    for k, p in ipairs(st.parts) do if i >= p.first and i <= p.last then return p, k end end
end
-- Sekunden mit einer Nachkommastelle (Takt)
function SC.Secs(seconds) return Core.Seconds and Core.Seconds(seconds, 1) or tostring(seconds) end
function SC.Time(seconds)
    seconds = math.max(0, math.ceil(seconds or 0))
    if seconds >= 60 and Core.Duration then return Core.Duration(seconds) end
    return Core.Seconds and Core.Seconds(seconds) or tostring(seconds)
end
-- geschätzte Dauer für n IDs (ein Teil der IDs braucht Wiederholungen: grob ein Viertel mehr); asks: Abrufe je ID, wenn
-- fast jede mehrere braucht (Nachlauf: eine Absage liest erst der zweite Abruf)
SC.AGAIN_ASKS = 2
function SC.Estimate(n, gap, asks)
    if n <= 0 then return 0 end
    return n * (gap or SC.GAP) * (asks or 1.25) + math.floor(n * (asks or 1) / SC.BLOCK) * SC.BLOCK_PAUSE
        + (SC.RETRIES[#SC.RETRIES] or 0)
end
local function Left(st, n, gap) return SC.Estimate(n, gap, st.again and SC.AGAIN_ASKS or nil) end

-- Teile einer Auswahl → Zustand (IDs je Art nur einmal)
local function Build(sel, peek)
    local st = { label = sel.label or "alles", ids = {}, info = {}, lines = {}, parts = {}, kinds = {},
        build = SC.Build(), locale = SC.Locale(), run = RunId() }
    local pending = {}
    local seen = {}
    -- benannte Teile in der Reihenfolge von SC.order (die Lexikon-Teile vorn; das Werkzeug zählt darauf – Review)
    local list = {}
    for _, p in ipairs(sel.parts or {}) do list[#list + 1] = p end
    -- nicht fertig gezählte Teile (SC.Start nach SC.WAIT_TRIES) an ihrem Platz in SC.order, leer mit Grund (Review:
    -- hinten angehängt hielte das Werkzeug die Teile dazwischen für fehlend)
    for _, key in ipairs(sel.skipped or {}) do list[#list + 1] = { key = key, skipped = true } end
    local rank = {}
    for i, k in ipairs(SC.order) do rank[k] = i end
    table.sort(list, function(x, y)
        local kx, ky = type(x) == "table" and x.key or x, type(y) == "table" and y.key or y
        return (rank[kx] or 0) < (rank[ky] or 0)
    end)
    for _, p in ipairs(list) do
        local spec = type(p) == "table" and p or { key = p }
        local def = SC.parts[spec.key]
        if def and spec.skipped then
            st.parts[#st.parts + 1] = { key = spec.key, what = spec.what or spec.key, first = #st.ids + 1, last = #st.ids,
                empty = "nicht fertig gezählt, übersprungen" }
        elseif def then
            local ids, info = spec.ids, spec.info
            if not ids then
                local ok, a, b = pcall(def.ids, peek)
                if ok then ids, info = a, b else Core.Error(def.owner or Core.name, a, "ServerCheck ids " .. spec.key) end
                -- ids() → nil, "pending": die Liste wird noch (in Scheiben) gebaut
                if ok and a == nil and (b == "pending" or b == "later") then pending[#pending + 1] = spec.key end
                if ok and a == nil and b == "later" then st.later = st.later or {} st.later[spec.key] = true end
            end
            local first = #st.ids + 1
            local given = 0
            for _, id in ipairs(type(ids) == "table" and ids or {}) do
                given = given + 1
                id = Core.Num(id)
                local k = id and (def.kind .. ":" .. id)
                if k and not seen[k] then
                    seen[k] = true
                    st.ids[#st.ids + 1] = id
                    if type(info) == "table" and info[id] ~= nil then st.info[#st.ids] = info[id] end
                end
            end
            if #st.ids >= first then
                st.parts[#st.parts + 1] = { key = spec.key, what = spec.what or spec.key, first = first, last = #st.ids }
                st.kinds[def.kind] = true
            elseif type(ids) == "table" then
                -- leerer Teil: im Bericht mit 0 Zeilen und Grund (Server-Lauf vom 22./23.12.2026: Gegenstände und
                -- Windnattern fehlten stumm – Orchestrator: „Der Bericht sollte einen leeren Teil ausdrücklich nennen“)
                local why
                if type(def.empty) == "function" then
                    local ok, text = pcall(def.empty, given)
                    why = ok and type(text) == "string" and text or nil
                end
                if not why then
                    why = given > 0 and ("alle %d IDs stehen schon in einem früheren Teil"):format(given) or "keine IDs"
                end
                st.parts[#st.parts + 1] = { key = spec.key, what = spec.what or spec.key, first = first, last = first - 1,
                    empty = why }
            end
        end
    end
    return st, pending
end

-- Teile eines Zustands, die (nach /reload) niemand mehr anmeldet → Liste der Namen
local function MissingParts(st)
    local out = {}
    -- leere Teile haben keine IDs: fehlt ihr Modul nach /reload, hält das den Lauf nicht auf (Review)
    for _, p in ipairs(st.parts) do if not p.empty and not SC.parts[p.key] then out[#out + 1] = p.key end end
    return out
end

---------------------------------------------------------------------------
-- Bericht in Teilen
---------------------------------------------------------------------------
local function Clean(v) return (tostring(v == nil and "?" or v):gsub("[;\r\n]", " ")) end
function SC.Build()
    local info = G("GetBuildInfo")
    local build = type(info) == "function" and select(2, info()) or nil
    return Plain(build) or "?"
end
function SC.Locale() local f = G("GetLocale") return f and Plain(f()) or "?" end
-- Kopfzeile: Build und Sprache der Messung (st), sonst die jetzigen; Teil k/m nur bei mehreren; Lauf-Kennung, damit das
-- Werkzeug zwei Läufe mit gleicher Kopfzeile auseinanderhält und doppelt eingefügte Teile erkennt
function SC.Header(tag, what, n, k, m, st)
    local head = ("%s;%s;%s;%s;%d"):format(tag, Clean(st and st.build or SC.Build()), Clean(st and st.locale or SC.Locale()),
        Clean(what), n)
    if m and m > 1 then head = head .. (";Teil %d/%d"):format(k, m) end
    if st and st.run then head = head .. ";Lauf " .. Clean(st.run) end
    return head
end

-- Kurzbericht eines Nachlaufs (Orchestrator am 24.12.2026: „Der Nutzer will nicht wieder 67 Seiten kopieren“): nur die
-- nachgefragten IDs, verdichtet. Kopf „EZOFFEN1;<Build>;<Sprache>;<Lauf> offen;<IDs>…;Lauf <Kennung>“, Zeilen mit #
-- (Zahlen für Menschen) und „<Status>;<Anzahl>;<Summe der IDs>;<Nummern>“, Status 0 Absage, 1 geliefert, ? ohne Antwort,
-- - nicht mehr gefragt. Nummern aufsteigend, je Zeile von 0 an: Abstand zur vorigen, „-n“ = weitere n direkt dahinter
-- („17,5-2“ = 17, 22, 23, 24). Anzahl und Summe decken eine abgeschnittene Einfügung auf.
SC.BRIEF_IDS = 2000      -- höchstens so viele IDs je Zeile
SC.Pack = Core.ServerItems.Pack      -- eine Fassung (Wissen/ServerItemCheck.lua, dort auch Unpack)
local BRIEF_ORDER = { "0", "?", "1", "-" }
local function StatusOf(line) return type(line) == "string" and line:match("^%d+;([01?])") or "-" end
function SC.Brief(st)
    local by = { ["0"] = {}, ["?"] = {}, ["1"] = {}, ["-"] = {} }
    for _, i in ipairs(st.again.list) do
        local list = by[StatusOf(st.lines[i])]
        list[#list + 1] = st.ids[i]
    end
    local whole = { ["0"] = 0, ["?"] = 0, ["1"] = 0, ["-"] = 0 }
    for i = 1, #st.ids do local s = StatusOf(st.lines[i]) whole[s] = whole[s] + 1 end
    local rows = { ("# nachgefragt %d: Absage %d, ohne Antwort %d, geliefert %d, nicht mehr gefragt %d"):format(#st.again.list,
            #by["0"], #by["?"], #by["1"], #by["-"]),
        ("# ganzer Lauf %d: geliefert %d, nicht geliefert %d, ohne Antwort %d, offen %d"):format(#st.ids, whole["1"], whole["0"],
            whole["?"], whole["-"]) }
    if st.again.before then rows[#rows + 1] = "# ein Teil stammt aus einem Nachlauf mit Build " .. Clean(st.again.before) end
    for _, s in ipairs(BRIEF_ORDER) do
        table.sort(by[s])
        for from = 1, #by[s], SC.BRIEF_IDS do
            local part, sum = {}, 0
            for k = from, math.min(#by[s], from + SC.BRIEF_IDS - 1) do part[#part + 1] = by[s][k] sum = sum + by[s][k] end
            rows[#rows + 1] = ("%s;%d;%.0f;%s"):format(s, #part, sum, SC.Pack(part))
        end
    end
    local bodies, size = { {} }, 0
    for _, row in ipairs(rows) do
        if size + #row + 1 > SC.PART_CHARS and #bodies[#bodies] > 0 then bodies[#bodies + 1], size = {}, 0 end
        table.insert(bodies[#bodies], row)
        size = size + #row + 1
    end
    local out, head = {}, { build = st.again.build, locale = st.locale, run = st.again.run }
    for k, b in ipairs(bodies) do
        out[k] = SC.Header("EZOFFEN1", tostring(st.label) .. " offen", #st.again.list, k, #bodies, head) .. "\n" .. table.concat(b, "\n")
    end
    return out, #by["1"], #st.again.list
end

-- Zustand → Liste der Teile (Texte), bekannt (Zeilen mit Antwort), Zeilen gesamt; nach einem Nachlauf der Kurzbericht,
-- mit full der ganze
function SC.Chunks(st, full)
    if st.again and not full then return SC.Brief(st) end
    local bodies, known, total = {}, 0, 0
    for _, p in ipairs(st.parts) do
        local def = SC.parts[p.key]
        -- leerer Teil: Kopf mit 0 und eine Zeile „# leer: Grund“ (das Werkzeug überliest Zeilen mit #)
        if p.empty then bodies[#bodies + 1] = { tag = def and def.tag or "EZSRV1", what = p.what, lines = {}, note = p.empty } end
        local cur, size = {}, 0
        local function Flush()
            if #cur > 0 then bodies[#bodies + 1] = { tag = def and def.tag or "EZSRV1", what = p.what, lines = cur } end
            cur, size = {}, 0
        end
        for i = p.first, p.last do
            local line = st.lines[i]
            if line then
                if line:match("^%d+;1;") then known = known + 1 end
                total = total + 1
                if size + #line + 1 > SC.PART_CHARS and #cur > 0 then Flush() end
                cur[#cur + 1] = line
                size = size + #line + 1
            end
        end
        Flush()
    end
    local m, out = #bodies, {}
    for k, b in ipairs(bodies) do
        if b.note then out[k] = SC.Header(b.tag, b.what, 0, k, m, st) .. "\n# leer: " .. Clean(b.note)
        else out[k] = SC.Header(b.tag, b.what, #b.lines, k, m, st) .. "\n" .. table.concat(b.lines, "\n") end
    end
    if m == 0 then out[1] = SC.Header("EZSRV1", st.label, 0, 1, 1, st) end
    if st.again then
        out[1] = out[1] .. ("\n# mit Nachlauf %s (Build %s, %d IDs)"):format(Clean(st.again.run), Clean(st.again.build), #st.again.list)
    end
    return out, known, total
end

---------------------------------------------------------------------------
-- Fenster
---------------------------------------------------------------------------
local mine = setmetatable({}, { __mode = "k" })   -- opts der Fenster des Server-Abgleichs
local function Current() return Core.TextDialogCurrent and Core.TextDialogCurrent() end
-- frei: keins offen, ein eigenes oder ein Bericht der Diagnose (report = true, den zeigt „/ez debug bericht“ wieder)
local function Free() local c = Current() return c == nil or mine[c] == true or c.report == true end
local function Open(opts)
    if not Core.TextDialog then return nil end
    mine[opts] = true
    return Core.TextDialog(opts)
end

-- Ladebildschirm: zwischen PLAYER_LEAVING_WORLD und kurz nach PLAYER_ENTERING_WORLD
SC.loading, SC.loadedAt = false, nil
if ns.On then
    ns.On("PLAYER_LEAVING_WORLD", function() SC.loading = true end)
    ns.On("PLAYER_ENTERING_WORLD", function() SC.loading, SC.loadedAt = false, Core.Uptime() end)
end
local function Framerate()
    local fn = G("GetFramerate")
    if type(fn) ~= "function" then return nil end
    local ok, fps = pcall(fn)
    return ok and Core.Num(Plain(fps)) or nil
end

-- Hält etwas den Lauf auf? → Grund (Text fürs Fenster) | nil
function SC.Blocked(run)
    if run and run.failStop then
        return ("angehalten: %d IDs in Folge ohne Antwort – drosselt der Server? „Weiter“ %s"):format(run.failRow,
            run.reopened == false and "geht weiter (diese IDs bleiben ohne Antwort)" or "fragt sie noch einmal")
    end
    if run and run.userPause then return "von dir pausiert – „Weiter“ setzt fort" end
    if Core.InCombat() then return "im Kampf pausiert, geht danach weiter" end
    if SC.loading or (SC.loadedAt and Core.Uptime() - SC.loadedAt < 5) then return "beim Laden pausiert" end
    local inside, kind = Core.InInstance()
    if inside then
        local where = kind == "pvp" and "auf einem Schlachtfeld" or kind == "arena" and "in einer Arena" or "in einer Instanz"
        return where .. " pausiert, geht draußen weiter"
    end
    if Core.AuctionHouseOpen and Core.AuctionHouseOpen() then return "bei offenem Auktionshaus pausiert" end
    local NI = Core.NpcInfo
    if NI and NI.Busy and NI.Busy() then return "pausiert, solange ezCores Tooltip-Abfragen anstehen" end
    local fps = Framerate()
    if fps and fps < SC.FPS_MIN then return ("bei niedriger Bildrate pausiert (%d)"):format(math.floor(fps)) end
    return nil
end

function SC.Status(run)
    local st = run.state
    local done, all = Done(st), #st.ids
    local p, k = PartOf(st, run.at or 1)
    local def = p and SC.parts[p.key]
    local partDone = 0
    if p then for i = p.first, p.last do if st.lines[i] then partDone = partDone + 1 end end end
    local where = p and ("Teil %d von %d (%s): %d von %d – gesamt "):format(k, #st.parts, def and def.title or p.key,
        partDone, p.last - p.first + 1) or ""
    local why = SC.Blocked(run)
    if why then return ("läuft: %s%d von %d – %s"):format(where, done, all, why) end
    local left = Left(st, #run.todo + #run.later, run.gap)
    local slow = run.gap > SC.GAP + 0.01 and (" – Server antwortet zögerlich, Takt %s"):format(SC.Secs(run.gap)) or ""
    return ("läuft: %s%d von %d, Restzeit etwa %s%s – „Pause“, „Stopp“ zeigt das Geprüfte, „Schließen“ nur das Fenster")
        :format(where, done, all, SC.Time(left), slow)
end
local function ShowStatus(run)
    local frame = Core.TextDialogFrame and Core.TextDialogFrame()
    if frame and frame.SetHint and run.dialog and Current() == run.dialog then frame:SetHint(SC.Status(run)) end
end
local OpenStatusIfMine
local function OpenStatus(run, focus)
    local paused = run.userPause or run.failStop
    run.dialog = { title = SC.TITLE .. ": " .. tostring(run.state.label), owner = Core.name, readOnly = true,
        noFocus = not focus, text = run.note or "", hint = SC.Status(run), accept = paused and "Weiter" or "Pause",
        acceptTip = paused and "Setzt den Lauf fort." or "Hält den Lauf an, ohne ihn zu beenden; „Weiter“ setzt fort.",
        onAccept = function() SC.Pause(not paused) return false end,
        extra = { text = "Stopp", tip = "Beendet den Lauf und zeigt den Bericht der bis dahin geprüften IDs. Weiter mit „/ez debug pruefe server weiter“.",
            onClick = function() SC.Stop() end },
        cancel = "Schließen",
        cancelTip = "Schließt nur das Fenster – der Lauf geht weiter. Zurück holt es „/ez debug pruefe server zeigen“.",
        onCancel = function()
            if SC.run == run then Core.Print(Core.name, "Server-Abgleich läuft weiter – /ez debug pruefe server zeigen | stopp") end
        end }
    Open(run.dialog)
end

-- Fenster neu zeichnen (Knopf „Weiter“ nach dem Halt), nur wenn es unseres ist
OpenStatusIfMine = function(run)
    if run.dialog and Current() == run.dialog and not run.redrawn then
        run.redrawn = true
        OpenStatus(run, false)
    end
end

-- Teil k des Berichts zeigen (asked: auf Klick oder Befehl – dann mit Tastaturfokus; full: nach einem Nachlauf alles)
function SC.Show(k, asked, full)
    local st = SC.state or SC.Load()
    if not st then return false end
    local chunks, known, total = SC.Chunks(st, full)
    k = math.max(1, math.min(#chunks, tonumber(k) or 1))
    local m = #chunks
    local word = st.finished and "Fertig" or (st.stopped and "Angehalten" or "Stand")
    local hint = ("%s: der Server nennt %d von %d IDs mit Namen. Teil %d/%d – „Alles markieren“, Strg+C, in den Chat einfügen%s")
        :format(word, known, total, k, m, m > 1 and (k < m and "; dann „Nächster Teil“" or " – das war der letzte") or "")
    if st.note then hint = hint .. " – " .. st.note end
    local opts = { title = SC.TITLE .. ": " .. tostring(st.label), owner = Core.name, text = chunks[k], readOnly = true,
        select = true, noFocus = not asked, hint = hint }
    if m > 1 then
        opts.accept = "Nächster Teil"
        opts.acceptTip = ("Zeigt Teil %d von %d."):format(k % m + 1, m)
        opts.onAccept = function() SC.Show(k % m + 1, true, full) return false end
    end
    Open(opts)
    return true, k, m
end

---------------------------------------------------------------------------
-- Lauf
---------------------------------------------------------------------------
local function After(seconds, fn)
    local timer = G("C_Timer")
    if not (timer and timer.After) then return fn() end
    timer.After(seconds, function() Core.Try(Core.name, "ServerCheck", fn) end)
end

local function Line(st, i, answer)
    local p = PartOf(st, i)
    local def = p and SC.parts[p.key]
    local id = st.ids[i]
    if not def then return ("%d;%d"):format(id, answer and 1 or 0) end
    local ok, line = pcall(def.line, id, answer, st.info[i])
    if ok and type(line) == "string" then return line end
    if not ok then Core.Error(def.owner or Core.name, line, "ServerCheck line") end
    return ("%d;%d"):format(id, answer and 1 or 0)
end

-- Ende (fertig oder „Stopp“): Arten wie vorher, Bericht ins Fenster, wenn es frei ist
local function Finish(run, stopped, out)
    if SC.run ~= run then return end
    SC.run = nil
    ForgetAsking()
    local st = run.state
    for kind in pairs(st.kinds) do SC.KINDS[kind].Resume() end
    st.finished, st.stopped = not stopped, stopped or nil
    Keep(st)
    if Free() then
        SC.Show(1, stopped)
    else
        local say = out or run.out or function(a, b) Core.Print(Core.name, a .. ": " .. b) end
        say("Server-Abgleich", (stopped and "angehalten" or "fertig") .. " – Bericht mit „/ez debug pruefe server zeigen“")
    end
end

-- eine ID ist fertig: hat der Server geantwortet? Gegenstände und Quests sagen es ausdrücklich (auch „gibt es nicht“,
-- GET_ITEM_INFO_RECEIVED/QUEST_DATA_LOAD_RESULT mit false) – Schweigen ist dort das Zeichen für Drosselung: langsamer,
-- nach SC.FAIL_STOP Mal Schweigen in Folge Halt, die schweigenden IDs werden wieder geöffnet. NPCs haben kein solches
-- Zeichen (eine unbekannte ID bleibt einfach leer): dort nur langsamer, höchstens bis SC.GAP_MAX_NPC, kein Halt (Review).
local function Outcome(run, i, responded, kind)
    local signals = SC.KINDS[kind] and SC.KINDS[kind].signals
    run.window[#run.window + 1] = responded and 1 or 0
    if #run.window > SC.WINDOW then table.remove(run.window, 1) end
    local miss = 0
    for _, v in ipairs(run.window) do if v == 0 then miss = miss + 1 end end
    local top = signals and SC.GAP_MAX or SC.GAP_MAX_NPC
    if #run.window >= SC.WINDOW and miss / #run.window > SC.SLOW_SHARE then
        run.gap = math.min(top, run.gap * 1.5)
        run.window = {}
    elseif #run.window >= SC.WINDOW and miss == 0 then
        run.gap = math.max(SC.GAP, run.gap / 1.2)
    end
    if not signals then return end
    if responded then run.failRow, run.silent = 0, {} return end
    run.failRow = run.failRow + 1
    run.silent[#run.silent + 1] = i
    if run.failRow >= SC.FAIL_STOP then
        -- Halt: die schweigenden IDs gelten nicht als „gibt es nicht“ – sie kommen nach „Weiter“ wieder dran
        local st = run.state
        st.haltCount = st.haltCount or {}
        for k = #run.silent, 1, -1 do
            local j = run.silent[k]
            -- schon einmal zu einem Halt gehört: bleibt „ohne Antwort“ (sonst hielte der Lauf immer wieder an – Review)
            if not st.haltCount[j] then
                st.haltCount[j] = 1
                st.lines[j] = nil
                table.insert(run.todo, 1, { i = j, try = 1 })
            end
        end
        run.reopened = false
        for _, j in ipairs(run.silent) do if st.lines[j] == nil then run.reopened = true end end
        run.silent = {}
        run.failStop = true
        st.halted = true
        Core.Print(Core.name, "Server-Abgleich angehalten: der Server antwortet nicht (Drosselung?) – /ez debug pruefe server zeigen | weiter")
    end
end

local function Step(run)
    if SC.run ~= run then return end
    local why = SC.Blocked(run)
    if why then
        ShowStatus(run)
        run.wasBlocked = true
        return After(SC.BLOCKED_WAIT, function() Step(run) end)
    end
    if run.wasBlocked then run.wasBlocked = nil ShowStatus(run) end
    local st = run.state
    local job = table.remove(run.todo, 1)
    if not job then
        -- nur noch Wiederholungen offen: auf die nächste fällige warten (nicht beenden – Review)
        if #run.later > 0 then
            local now, wait = Core.Uptime(), math.huge
            for _, l in ipairs(run.later) do wait = math.min(wait, l.at - now) end
            return After(math.max(run.gap, wait), function()
                local t = Core.Uptime()
                for k = #run.later, 1, -1 do
                    if run.later[k].at <= t then table.insert(run.todo, 1, table.remove(run.later, k)) end
                end
                Step(run)
            end)
        end
        return Finish(run)
    end
    run.at = job.i
    local p = PartOf(st, job.i)
    local def = p and SC.parts[p.key]
    local kindKey = def and def.kind or "npc"
    local kind = SC.KINDS[kindKey]
    -- beim letzten Versuch nur lesen, nicht mehr anfordern (die Antwort würde nie gelesen – Review)
    local last = job.try > #SC.RETRIES
    local ok, answer, replied = pcall(kind.Ask, st.ids[job.i], last)
    if not ok then answer, replied = nil, nil end
    if answer then
        st.lines[job.i] = Line(st, job.i, answer)
        SC.Done(kindKey, st.ids[job.i])
        Outcome(run, job.i, true, kindKey)
    elseif answer == nil and not last then
        run.later[#run.later + 1] = { i = job.i, try = job.try + 1, at = Core.Uptime() + SC.RETRIES[job.try] }
    else
        -- false: ausdrückliche Absage, nil: keine Antwort – die Zeile trennt beides (Review vom 23.12.2026: sonst blendete
        -- eine Kopie „nur was der Server liefert“ auch nur Gedrosseltes aus)
        st.lines[job.i] = Line(st, job.i, answer)
        SC.Done(kindKey, st.ids[job.i])
        -- answer == false: der Server sagt ausdrücklich „gibt es nicht“ – er hat geantwortet
        Outcome(run, job.i, answer == false or replied == true, kindKey)
    end
    run.asked = run.asked + 1
    if run.failStop then
        ShowStatus(run)
        OpenStatusIfMine(run)
        return After(SC.BLOCKED_WAIT, function() Step(run) end)
    end
    if run.asked % SC.STATUS_EVERY == 0 or #run.todo == 0 then ShowStatus(run) end
    -- Pause nach jedem Block
    local gap = run.gap
    if run.asked % SC.BLOCK == 0 then gap = SC.BLOCK_PAUSE end
    local now = Core.Uptime()
    for k = #run.later, 1, -1 do
        if run.later[k].at <= now then table.insert(run.todo, 1, table.remove(run.later, k)) end
    end
    if #run.todo == 0 and #run.later > 0 then
        local wait = math.huge
        for _, l in ipairs(run.later) do wait = math.min(wait, l.at - now) end
        return After(math.max(gap, wait), function()
            local t = Core.Uptime()
            for k = #run.later, 1, -1 do
                if run.later[k].at <= t then table.insert(run.todo, 1, table.remove(run.later, k)) end
            end
            Step(run)
        end)
    end
    After(gap, function() Step(run) end)
end

-- Lauf über einem Zustand starten oder fortsetzen (offene IDs: ohne Zeile)
local function Go(st, out, focus)
    local run = { state = st, todo = {}, later = {}, asked = 0, out = out, note = st.note, gap = SC.GAP, window = {},
        failRow = 0, silent = {} }
    for i = 1, #st.ids do if not st.lines[i] then run.todo[#run.todo + 1] = { i = i, try = 1 } end end
    for kind in pairs(st.kinds) do SC.KINDS[kind].Pause() end
    st.finished, st.stopped, st.halted, st.paused = nil, nil, nil, nil
    Keep(st)
    SC.run = run
    if Free() then OpenStatus(run, focus) end
    Step(run)
    return run
end

local function Ready(st)
    for kind in pairs(st.kinds) do if not SC.KINDS[kind].Ready() then return false, kind end end
    return true
end

-- Neuer Lauf: sel = { label, parts, note } → true | false, Grund
SC.WAIT_TRIES = 120     -- so viele Sekunden wartet ein Start höchstens auf Teile, die ihre Liste noch bauen
function SC.Start(out, sel, tries)
    out = out or function() end
    if SC.run then return false, "läuft schon – „Stopp“ im Fenster oder „/ez debug pruefe server stopp“" end
    local old = SC.state or SC.Load()
    -- ein großer Lauf wird nicht nebenbei verworfen, egal ob angehalten, voll oder fertig: der Nachlauf „offen“ baut auf ihm
    -- auf (Reviews vom 24.12.2026; kleine Läufe ersetzt ein neuer)
    if old and not sel.replace and (#old.ids > SC.KEEP or (old.label == "alles" and not old.finished and #old.ids > Done(old))) then
        if old.finished then
            return false, ("der fertige Bericht „%s“ (%d IDs) ginge verloren – ansehen mit „/ez debug pruefe server zeigen“, löschen mit „… verwerfen“, dann neu starten")
                :format(tostring(old.label), #old.ids)
        end
        return false, ("ein angehaltener Lauf „%s“ (%d von %d) – weiter mit „/ez debug pruefe server weiter“, verwerfen mit „… verwerfen“")
            :format(tostring(old.label), Done(old), #old.ids)
    end
    local st, pending = Build(sel)
    if #pending > 0 then
        tries = (tries or 0) + 1
        if tries == 1 then out("Server-Abgleich", ("„%s“ wird noch gezählt – der Lauf beginnt danach von selbst"):format(table.concat(pending, ", "))) end
        if tries > SC.WAIT_TRIES then
            -- nicht fertig: ohne diese Teile beginnen, im Fenster vermerkt
            local keep = {}
            local skip = {}
            for _, k in ipairs(pending) do skip[k] = true end
            for _, p in ipairs(sel.parts or {}) do
                local key = type(p) == "table" and p.key or p
                if not skip[key] then keep[#keep + 1] = p end
            end
            local note = ("übersprungen, nicht fertig gezählt: %s"):format(table.concat(pending, ", "))
            return SC.Start(out, { label = sel.label, parts = keep, skipped = pending,
                note = sel.note and (sel.note .. "; " .. note) or note, replace = sel.replace })
        end
        After(1, function()
            local ok, why = SC.Start(out, sel, tries)
            if not ok and why then out("Server-Abgleich", why) end
        end)
        return true
    end
    st.note = sel.note
    if #st.ids == 0 then return false, "keine IDs in der Auswahl" end
    local ok, kind = Ready(st)
    if not ok then return false, ("Abfrage für „%s“ fehlt in diesem Client – kein Lauf"):format(tostring(kind)) end
    if not Free() then return false, "ein anderes Fenster ist offen – erst schließen" end
    SC.Offer(st, out)
    out("Server-Abgleich", ("%d IDs – dauert etwa %s; „Starten“ im Fenster"):format(#st.ids, SC.Time(SC.Estimate(#st.ids))))
    return true
end

-- Vor dem Start: Fenster mit Teilen, Dauer und „Starten“ (SC.offer bis zum Klick, nicht gespeichert)
function SC.Offer(st, out)
    SC.offer = st
    local rows = {}
    for _, p in ipairs(st.parts) do
        local def = SC.parts[p.key]
        local n = p.last - p.first + 1
        rows[#rows + 1] = ("%-14s %5d IDs  %s (%s), etwa %s"):format(p.key, n, def and def.title or p.key,
            def and SC.KINDS[def.kind].title or "?", SC.Time(SC.Estimate(n)))
    end
    local opts = { title = SC.TITLE .. ": " .. tostring(st.label), owner = Core.name, readOnly = true, noFocus = false,
        text = table.concat(rows, "\n") .. (st.note and ("\n" .. st.note) or ""),
        hint = ("Bereit: %d IDs in %d Teilen – dauert in ruhigem Tempo (eine Abfrage je %s, nach je %d eine Pause von %s) etwa %s. Er wartet im Kampf, in Instanzen, beim Laden, bei offenem Auktionshaus und bei niedriger Bildrate; nach /reload geht er weiter.")
            :format(#st.ids, #st.parts, SC.Secs(SC.GAP), SC.BLOCK, SC.Secs(SC.BLOCK_PAUSE), SC.Time(SC.Estimate(#st.ids))),
        accept = "Starten", acceptTip = "Beginnt den Lauf.",
        onAccept = function()
            if SC.offer ~= st or SC.run then return false end
            SC.offer = nil
            Go(st, out, true)
            return false
        end,
        cancel = "Schließen", cancelTip = "Schließt das Fenster, ohne zu starten.",
        onCancel = function() if SC.offer == st then SC.offer = nil end end }
    Open(opts)
    return opts
end

-- Pause des Spielers (Knopf „Pause“/„Weiter“, Befehl „pause“): der Lauf bleibt, fragt aber nicht; „Weiter“ löst auch
-- den Halt nach anhaltenden Ausfällen
function SC.Pause(on)
    local run = SC.run
    if not run then return false end
    run.userPause = on and true or nil
    run.state.paused = run.userPause
    if not on then run.failStop, run.failRow, run.redrawn, run.state.halted = nil, 0, nil, nil end
    if Current() == run.dialog then OpenStatus(run, true) end
    return true
end

-- Angehaltenen oder unterbrochenen Lauf fortsetzen
function SC.Continue(out, focus)
    if SC.run then return false, "läuft schon" end
    local st = SC.state or SC.Load()
    if not st or st.finished then return false, "kein angehaltener Lauf" end
    local missing = MissingParts(st)
    if #missing > 0 then
        -- im Nachlauf nie „verwerfen“ raten: das löschte auch die beantworteten Zeilen
        return false, ("Teil „%s“ fehlt (Modul aus?) – Modul einschalten%s"):format(table.concat(missing, ", "),
            st.again and "" or " oder „/ez debug pruefe server verwerfen“")
    end
    local ok, kind = Ready(st)
    if not ok then return false, ("Abfrage für „%s“ fehlt in diesem Client"):format(tostring(kind)) end
    local open = #st.ids - Done(st)
    if out then out("Server-Abgleich", ("weiter: %d von %d offen – etwa %s"):format(open, #st.ids, SC.Time(Left(st, open)))) end
    Go(st, out, focus)
    return true
end

-- Nachlauf: im fertigen Lauf nur die Zeilen ohne Antwort („?“) noch einmal fragen. Der Stand bleibt derselbe (alle
-- anderen Zeilen unverändert); erst „Starten“ öffnet die Zeilen. st.again = { list = Stellen, build, run } für den
-- Kurzbericht und die Restzeit; unterbrochen geht er weiter wie jeder Lauf.
function SC.Again(out)
    out = out or function() end
    if SC.run then return false, "läuft schon – „Stopp“ im Fenster oder „/ez debug pruefe server stopp“" end
    local st = SC.state or SC.Load()
    if not st then return false, "kein Bericht – erst ein Lauf, dann „offen“" end
    if not st.finished then return false, "der Lauf ist noch nicht fertig – erst „/ez debug pruefe server weiter“" end
    local list = {}
    for i = 1, #st.ids do if StatusOf(st.lines[i]) == "?" then list[#list + 1] = i end end
    if #list == 0 then return false, "nichts offen – keine Zeile ohne Antwort" end
    local missing = MissingParts(st)
    if #missing > 0 then return false, ("Teil „%s“ fehlt (Modul aus?) – Modul einschalten"):format(table.concat(missing, ", ")) end
    local ok, kind = Ready(st)
    if not ok then return false, ("Abfrage für „%s“ fehlt in diesem Client"):format(tostring(kind)) end
    if not Free() then return false, "ein anderes Fenster ist offen – erst schließen" end
    local token = {}
    SC.offer = token
    local time = SC.Time(SC.Estimate(#list, nil, SC.AGAIN_ASKS))
    Open({ title = SC.TITLE .. ": offene Zeilen", owner = Core.name, readOnly = true, noFocus = false,
        text = ("%d von %d IDs ohne Antwort, etwa %s\nAlle anderen Zeilen bleiben, wie sie sind."):format(#list, #st.ids, time),
        hint = ("Bereit: %d IDs – dauert in ruhigem Tempo etwa %s. Er wartet im Kampf, in Instanzen, beim Laden, bei offenem Auktionshaus und bei niedriger Bildrate; nach /reload geht er weiter. Am Ende ein Kurzbericht.")
            :format(#list, time),
        accept = "Starten", acceptTip = "Beginnt den Nachlauf.",
        onAccept = function()
            if SC.offer ~= token or SC.run or SC.state ~= st then return false end
            SC.offer = nil
            for _, i in ipairs(list) do st.lines[i] = nil end
            -- ein weiterer Nachlauf: der Kurzbericht nennt alle bisher nachgefragten IDs, nicht nur die letzten
            local had = {}
            for _, i in ipairs(list) do had[i] = true end
            for _, i in ipairs(st.again and st.again.list or {}) do if not had[i] then list[#list + 1] = i end end
            table.sort(list)
            local before = st.again and (st.again.before or st.again.build) or nil
            st.again, st.haltCount = { list = list, build = SC.Build(), run = RunId() }, nil
            if before ~= st.again.build then st.again.before = before end
            Go(st, out, true)
            return false
        end,
        cancel = "Schließen", cancelTip = "Schließt das Fenster, ohne zu starten.",
        onCancel = function() if SC.offer == token then SC.offer = nil end end })
    out("Server-Abgleich", ("%d offene IDs – dauert etwa %s; „Starten“ im Fenster"):format(#list, time))
    return true
end

function SC.Stop(out)
    local run = SC.run
    if not run then return false end
    Finish(run, true, out)
    return true
end

function SC.Discard()
    if SC.run then return false end
    ForgetAsking()
    SC.state = nil
    local db = Saved()
    if db then db.serverCheck = nil end
    return true
end

-- Übersicht: Teile mit Zahl der IDs (je Art einmal) und Dauer
function SC.Overview()
    local rows = {}
    local all, pending = Build({ parts = SC.order }, true)
    for _, p in ipairs(all.parts) do
        local def = SC.parts[p.key]
        local n = p.last - p.first + 1
        rows[#rows + 1] = { key = p.key, title = def.title, owner = def.owner, kind = def.kind, n = n, empty = p.empty }
    end
    for _, key in ipairs(pending) do
        local def = SC.parts[key]
        rows[#rows + 1] = { key = key, title = def.title, owner = def.owner, kind = def.kind, pending = true,
            later = all.later and all.later[key] or nil }
    end
    return rows, #all.ids, #pending > 0
end

---------------------------------------------------------------------------
-- Befehl und Fortsetzen nach dem Anmelden
---------------------------------------------------------------------------
function SC.Command(out, args)
    args = Core.Trim(type(args) == "string" and args or ""):lower()
    local function Fail(ok, why) if not ok and why then out("Server-Abgleich", why) end end
    if args == "" then
        local rows, n, waiting = SC.Overview()
        for _, r in ipairs(rows) do
            if r.pending then
                out(r.key, ("%s – %s (%s, %s)"):format(r.title, r.later and "wird beim Start geladen" or "wird gezählt",
                    SC.KINDS[r.kind].title, tostring(r.owner)))
            else
                out(r.key, ("%s – %d IDs (%s, %s), etwa %s%s"):format(r.title, r.n, SC.KINDS[r.kind].title, tostring(r.owner),
                    SC.Time(SC.Estimate(r.n)), r.empty and (" – leer: " .. r.empty) or ""))
            end
        end
        out("alles", ("%d IDs%s, etwa %s"):format(n, waiting and " (ohne die noch gezählten)" or "", SC.Time(SC.Estimate(n))))
        return out("Aufruf", "/ez debug pruefe server alles | <Teil>,<Teil> | offen | neu | pause | weiter | stopp | zeigen [n] | zeigen voll [n] | warum | verwerfen")
    end
    if args == "stopp" or args == "stop" then
        if not SC.Stop(out) then return out("Server-Abgleich", "läuft keiner") end
        return
    end
    if args == "offen" then return Fail(SC.Again(out)) end
    local full = args:match("^zeigen%s+voll%s*(%d*)$")
    local show = full or args:match("^zeigen%s*(%d*)$")
    if show then
        if SC.run then OpenStatus(SC.run, true) return out("Server-Abgleich", "läuft – Stand im Fenster") end
        if not SC.Show(tonumber(show) or 1, true, full ~= nil) then return out("Server-Abgleich", "noch kein Bericht") end
        return out("Bericht", "im Fenster")
    end
    if args == "warum" then return SC.Why(out) end
    if args == "verwerfen" then
        if not SC.Discard() then return out("Server-Abgleich", "läuft – erst „stopp“") end
        return out("Server-Abgleich", "Stand verworfen")
    end
    if args == "alles" then
        local st = SC.state or SC.Load()
        if st and not st.finished and st.label == "alles" and not SC.run then return Fail(SC.Continue(out, true)) end
        return Fail(SC.Start(out, { label = "alles", parts = SC.order }))
    end
    if args == "weiter" then
        if SC.run then SC.Pause(false) return out("Server-Abgleich", "geht weiter") end
        return Fail(SC.Continue(out, true))
    end
    if args == "pause" then
        if not SC.Pause(true) then return out("Server-Abgleich", "läuft keiner") end
        return out("Server-Abgleich", "pausiert – „Weiter“ im Fenster oder „… weiter“")
    end
    if args == "neu" or args == "alles neu" then
        if SC.run then return out("Server-Abgleich", "läuft – erst „stopp“") end
        return Fail(SC.Start(out, { label = "alles", parts = SC.order, replace = true }))
    end
    local parts = {}
    for key in args:gmatch("[^,%s]+") do
        if not SC.parts[key] then return out("Server-Abgleich", ("Teil „%s“ gibt es nicht – ohne Zusatz stehen alle"):format(key)) end
        parts[#parts + 1] = key
    end
    return Fail(SC.Start(out, { label = table.concat(parts, ","), parts = parts }))
end

-- „/ez debug pruefe server warum“: warum der Lauf wartet und wie weit er ist (Spieltest vom 23.12.2026: Stand 0 von 572)
function SC.Why(out)
    local run = SC.run
    local st = run and run.state or SC.state or SC.Load()
    if not st then return out("Server-Abgleich", "kein Lauf und kein Stand") end
    out("Lauf", ("„%s“: %d von %d fertig%s"):format(tostring(st.label), Done(st), #st.ids,
        run and "" or (st.finished and " (beendet)" or st.halted and " (angehalten)" or st.paused and " (pausiert)" or " (läuft nicht)")))
    if run then
        out("Warteschlange", ("%d offen, %d Wiederholungen, %d Abfragen, Takt %s"):format(#run.todo, #run.later, run.asked,
            SC.Secs(run.gap)))
        out("Wartet", SC.Blocked(run) or "auf nichts")
    end
    for kind in pairs(st.kinds) do
        local k = SC.KINDS[kind]
        local okR, ready = pcall(k.Ready)
        out("Art " .. kind, ("%s, %s"):format(k.title, okR and ready and "bereit" or "nicht bereit"))
    end
    local NI = Core.NpcInfo
    if NI and NI.Waiting then
        local q, p = NI.Waiting()
        out("Tooltip-Abfragen", ("%d bei Bedarf, %d zweite Abrufe; Abgleich des Lexikons %s%s"):format(q, p,
            NI.Scanning and NI.Scanning() and "an" or "aus", NI.Held and NI.Held() and ", angehalten" or ""))
    end
end

-- nach dem Anmelden (auch nach /reload): ein unterbrochener, nicht angehaltener Lauf geht weiter
function SC.Resume()
    local st = SC.Load()
    if not (st and not st.finished and not st.stopped and not SC.run) then return false end
    if st.paused or st.halted then
        Core.Print(Core.name, ("Server-Abgleich „%s“ ist %s (%d von %d) – weiter mit /ez debug pruefe server weiter")
            :format(tostring(st.label), st.halted and "wegen ausbleibender Antworten angehalten" or "pausiert", Done(st), #st.ids))
        return false
    end
    local done, open = Done(st), #st.ids - Done(st)
    local ok, why = SC.Continue(nil, false)
    if not ok then
        if why then Core.Print(Core.name, "Server-Abgleich: " .. why) end
        return false
    end
    -- eine Chatzeile, ein anderer Build steht mit darin
    local text = ("Server-Abgleich „%s“ geht weiter (%d von %d, noch etwa %s) – /ez debug pruefe server zeigen | stopp")
        :format(tostring(st.label), done, #st.ids, SC.Time(Left(st, open)))
    if (st.again and st.again.build or st.build) ~= SC.Build() then
        -- im Nachlauf nie „neu“ raten: das ersetzte den ganzen Stand
        if st.again then
            text = text .. ("; Nachlauf begonnen mit Build %s, jetzt %s – der Kurzbericht nennt den alten")
                :format(tostring(st.again.build), tostring(SC.Build()))
        else
            text = text .. ("; begonnen mit Build %s, jetzt %s – der Bericht nennt den alten; neu mit „… neu“")
                :format(tostring(st.build), tostring(SC.Build()))
        end
    end
    Core.Print(Core.name, text)
    return true
end
if ns.On then ns.On("PLAYER_LOGIN", function() After(SC.RESUME_DELAY, SC.Resume) end) end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("server", {
        owner = Core.name,
        title = "Server-Abgleich: alles, was die Module vom Server wissen wollen, in einem Lauf (fortsetzbar, Bericht in Teilen)",
        run = function(out, args) SC.Command(out, args) end,
    })
end
