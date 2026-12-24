local _, ns = ...
local Core = ezCore

--[[
    Was der Server an Gegenständen liefert – Leser der lokalen Kopie „laut Server-Abgleich“ (24.12.2026). Entscheidungen des
    Nutzers (ROADMAP-Index): „ebenso sollte es wieder ebenfalls nur das anzeigen was wirklich auf dem server existiert“ und
    zu Einträgen wie „Monster -“, „Test“, „[PH]“ „Ja, ausblenden (Empfohlen)“.
    Daten: Wissen/ServerItems.lua (ns.ServerItemData, erzeugt mit tools/server_gegenstaende.lua aus den Berichten des Laufs).

      Core.ServerItems.State(item)     → "refused" (der Server lehnt den Gegenstand ausdrücklich ab) | "internal" (er liefert
                                         ihn, der Name ist einer der Entwickler) | nil (geliefert oder nie gefragt)
      Core.ServerItems.StateOf(items)  → Zustand eines Eintrags mit mehreren Gegenständen: nil, sobald einer davon normal ist
      Core.ServerItems.Usable(items)   → die normalen darunter; gibt es keine, die internen; sonst alle (Klasse, Herkunft und
                                         Fundort eines Eintrags nie von einem abgelehnten Gegenstand)
      Core.ServerItems.Unanswered(items) → true: kein Gegenstand geliefert und mindestens einer ohne Antwort („?“ im Lauf)
      Core.ServerItems.Build()         → Build der Messung („1.60.1.71619“) | nil
      Core.ServerItems.Recheck(active) neuer Build: die abgelehnten einmal erneut fragen, solange active() zutrifft
      Core.ServerItems.Pack(ids) / Unpack(text)   Nummern verdichtet: Abstand zur vorigen, „-n“ = weitere n direkt dahinter
      Core.ServerItems.gen             steigt mit jeder Änderung (für Zwischenspeicher); Nachricht SERVER_ITEMS_CHANGED
    „Abgelehnt“ heißt „derzeit nicht“: Liefert der Server einen davon doch (ITEM_DATA_LOAD_RESULT mit Erfolg, gleich wer
    gefragt hat), gilt er ab da als geliefert (ezCoreDB.serverItems.ok, bis eine Kopie aus einem neuen Lauf kommt). Eine neue Absage merkt sich der Leser nie selbst –
    ein Aussetzer des Servers soll nichts ausblenden.
]]

local SI = {}
Core.ServerItems = SI
SI.gen = 1
SI.RECHECK_GAP = 1       -- Sekunden zwischen zwei Nachfragen nach einem neuen Build (nur bei offenem Lexikon)

local function G(name) return rawget(_G, name) end

function SI.Pack(ids)
    local out, prev, i = {}, 0, 1
    while i <= #ids do
        local j = i
        while ids[j + 1] == ids[j] + 1 do j = j + 1 end
        out[#out + 1] = (ids[i] - prev) .. (j > i and ("-" .. (j - i)) or "")
        prev, i = ids[j], j + 1
    end
    return table.concat(out, ",")
end
function SI.Unpack(text)
    local out, at = {}, 0
    for step, more in tostring(text or ""):gmatch("(%d+)%-?(%d*)") do
        at = at + tonumber(step)
        out[#out + 1] = at
        for _ = 1, tonumber(more) or 0 do at = at + 1 out[#out + 1] = at end
    end
    return out
end

-- Kopie entpacken (einmal, beim ersten Fragen); stimmt die Anzahl nicht, gilt der Teil nicht (nichts fälschlich ausblenden)
local sets
local function Sets()
    if sets then return sets end
    local data = ns.ServerItemData
    sets = { list = {}, refused = {}, internal = {}, open = {} }
    for _, part in ipairs({ "refused", "internal", "open" }) do
        local p = type(data) == "table" and data[part] or nil
        local ids = type(p) == "table" and SI.Unpack(p.ids) or {}
        if type(p) == "table" and #ids == p.n then
            for _, id in ipairs(ids) do sets[part][id] = true end
            if part == "refused" then sets.list = ids end
        end
    end
    return sets
end
function SI.Forget() sets = nil SI.gen = SI.gen + 1 end

local function Store(create)
    local db = G("ezCoreDB")
    if type(db) ~= "table" then return nil end
    -- Gemerktes gilt nur für die Kopie, zu der es gehört: eine neue weiß es besser (Review vom 24.12.2026)
    local run = type(ns.ServerItemData) == "table" and ns.ServerItemData.run or nil
    if type(db.serverItems) ~= "table" or db.serverItems.run ~= run then
        if not create then return nil end
        db.serverItems = { run = run }
    end
    return db.serverItems
end
local function Learned(id)
    local st = Store()
    return st ~= nil and type(st.ok) == "table" and st.ok[id] == true
end

function SI.State(item)
    local s = Sets()
    if s.refused[item] and not Learned(item) then return "refused" end
    if s.internal[item] then return "internal" end
    return nil
end
function SI.StateOf(items)
    local worst
    for _, item in ipairs(items or {}) do
        local st = SI.State(item)
        if st == nil then return nil end
        if st == "internal" or worst == nil then worst = st end
    end
    return worst
end
function SI.Usable(items)
    local plain, internal = {}, {}
    for _, item in ipairs(items or {}) do
        local st = SI.State(item)
        if not st then plain[#plain + 1] = item elseif st == "internal" then internal[#internal + 1] = item end
    end
    return #plain > 0 and plain or #internal > 0 and internal or items or {}
end
function SI.Unanswered(items)
    local open, some = Sets().open, false
    for _, item in ipairs(items or {}) do
        if open[item] then some = true elseif not SI.State(item) then return false end
    end
    return some
end
function SI.Build() local d = ns.ServerItemData return type(d) == "table" and d.build or nil end

-- Antwort des Servers: einen abgelehnten doch geliefert → true, wenn neu
function SI.Answer(item, ok)
    item = Core.Num(item)
    if not (item and ok == true and Sets().refused[item]) or Learned(item) then return false end
    local st = Store(true)
    if not st then return false end
    if type(st.ok) ~= "table" then st.ok = {} end
    st.ok[item] = true
    SI.gen = SI.gen + 1
    Core.Fire("SERVER_ITEMS_CHANGED", item)
    return true
end

local function ClientBuild()
    local info = G("GetBuildInfo")
    if type(info) ~= "function" then return nil end
    local ok, _, build = pcall(info)
    return ok and not Core.IsSecret(build) and build ~= nil and tostring(build) or nil
end
-- neuer Build als bei der Messung: { build, pos } in ezCoreDB.serverItems, je Build ein Durchgang
local ticker, active
local function RecheckStep()
    local st, list = Store(), Sets().list
    if not (st and active and active()) or (st.pos or 0) >= #list then ticker:Stop() return end
    if Core.InCombat() then return end
    st.pos = (st.pos or 0) + 1
    local C = G("C_Item")
    local fn = type(C) == "table" and C.RequestLoadItemDataByID or nil
    if type(fn) == "function" and not Learned(list[st.pos]) then pcall(fn, list[st.pos]) end
end
function SI.Recheck(fn)
    local now, was = ClientBuild(), SI.Build()
    if not (now and was) or was:match("(%d+)$") == now then return false end
    local st = Store(true)
    if not st then return false end
    if st.build ~= now then st.build, st.pos = now, 0 end
    if (st.pos or 0) >= #Sets().list then return false end
    active = fn
    if not (ticker and ticker:Running()) then ticker = Core.Ticker(Core.name, SI.RECHECK_GAP, RecheckStep, nil, "ServerItems.Recheck") end
    return true
end

Core.RegisterEvent(Core.name, "ITEM_DATA_LOAD_RESULT", function(_, item, ok)
    if Core.IsSecret(item) or Core.IsSecret(ok) then return end
    SI.Answer(item, ok)
end)
if Core.RegisterMessage then
    Core.RegisterMessage("SERVER_ITEMS_CHANGED", "ServerItemCheck.lua", "ein bisher abgelehnter Gegenstand ist da (Gegenstand)")
end
