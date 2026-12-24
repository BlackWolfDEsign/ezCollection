local _, ns = ...
local Core = ezCore

--[[
    Lexikon: gemeinsame Bausteine für alle Kategorien (23.12.2026; Nutzer: „aka lexikon soweit wie möglich ssot“ und
    „dry“ – Bestandsaufnahme und Plan in docs/roadmap/lexikon.md, „SSOT“). Was mehrere Kategorien gleich brauchen, steht
    hier einmal; die Kategorien liefern nur ihre Daten und echten Unterschiede (Leitlinie 2).

      Lex.ByName(a, b)             Sortierung „nach Namen, ohne Namen ans Ende, dort nach Nummer“ (e.named == false:
                                   ohne Namen; Nummer: e.id oder e.npc) – für table.sort und die Liste SORTS
      Lex.SortByName(list) → list
      Lex.NameOr(name, id) → Name | „#id“
      Lex.OWNED_MARK, Lex.OwnedMark(e)  Haken „gesammelt“ (e.owned == true) für marks (Lex.Mark ist „Auf Karte“)
      Lex.SourceLine(fmt, key)     fmt mit der Quellangabe der Client-Tabelle key (Core.ClientData.SourceText, sonst „?“)
      Lex.ItemTip(tooltip, item, name)   Tooltip eines Gegenstands (SetItemByID), sonst der Name als Titel
      Lex.LinesTip(tooltip, title, lines, paint)   Titel und die Infozeilen ohne „header“ (paint(text, rolle) → Text)
      Lex.Recount(key)             Zählungen der Filter vergessen und neu zeichnen (ohne die Liste neu zu bauen; das tut
                                   Lex.Changed)
      Lex.Explorer() → bool        Schalter „Entdecker-Wissen zeigen“ (Core.DB.Explorer)
      Lex.Budget(ms) → over()      Zeitbudget eines Takts (debugprofilestop); over() → true, sobald es verbraucht ist
      Lex.LoadNames(key, ids, opts) → Zahl neu angefragt   Namen über Core.ItemLoad nachladen: je Gegenstand einmal je
                                   Sitzung, je Kategorie ein Auftrag zur Zeit (ohne Antwort des Servers kein Kreislauf),
                                   opts = { owner, bundle = Sekunden (sammeln), onItem(id, ok), onDone(ids) } – ohne onDone
                                   baut Lex.Changed(key) die Kategorie neu; Lex.NameTried(id) → schon angefragt
      Lex.OwnedFilter(opts)        Filter „Besitz“ (gesammelt, fehlt, „Unklar“, wenn der Client es nicht sagt);
                                   opts.collectable(e) → false: nie sammelbar, nicht unter „fehlt“
]]

local Lex = Core.Lexicon

local L = Core.NewLocale({
    LEXICON_ALL_OWNED = "Gesammelt und fehlend", LEXICON_OWNED = "Gesammelt", LEXICON_MISSING = "Fehlt",
    LEXICON_OWNED_UNCLEAR = "Unklar (der Client sagt es nicht)",
}, {
    LEXICON_ALL_OWNED = "Collected and missing", LEXICON_OWNED = "Collected", LEXICON_MISSING = "Missing",
    LEXICON_OWNED_UNCLEAR = "Unclear (the client does not say)",
})
Lex.KitL = L

local function G(name) return rawget(_G, name) end

-- Sortierung
local function Num(e) return Core.Num(e.id or e.npc) or 0 end
function Lex.NameOr(name, id)
    if type(name) == "string" and name ~= "" and not Core.IsSecret(name) then return name end
    return "#" .. tostring(id)
end
function Lex.ByName(a, b)
    local na, nb = a.named ~= false, b.named ~= false
    if na ~= nb then return na end
    if na then
        local sa, sb = tostring(a.name or Lex.NameOr(nil, a.id or a.npc)), tostring(b.name or Lex.NameOr(nil, b.id or b.npc))
        if sa ~= sb then return sa < sb end
    end
    return Num(a) < Num(b)
end
function Lex.SortByName(list) table.sort(list, Lex.ByName) return list end

-- Anzeige
Lex.OWNED_MARK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t"
function Lex.OwnedMark(e) return e and e.owned == true and Lex.OWNED_MARK or "" end
function Lex.SourceLine(fmt, key)
    local CD = Core.ClientData
    local text = CD and CD.SourceText and CD.SourceText(key) or nil
    return fmt:format(text or "?")
end
function Lex.ItemTip(tooltip, item, name)
    if item and type(tooltip.SetItemByID) == "function" then tooltip:SetItemByID(item) else Core.TipTitle(tooltip, name) end
end
function Lex.LinesTip(tooltip, title, lines, paint)
    Core.TipTitle(tooltip, title)
    for _, line in ipairs(lines or {}) do
        if line[2] ~= "header" then
            if paint then Core.TipLine(tooltip, paint(line[1], line[2]), "highlight", true)
            else Core.TipLine(tooltip, line[1], line[2], true) end
        end
    end
end
function Lex.Recount(key)
    if Lex.ForgetFacets then Lex.ForgetFacets(key) end
    if Lex.Refresh then Lex.Refresh() end
end

-- Wissen und Takt
function Lex.Explorer()
    local D = Core.DB
    return D and D.Explorer and D.Explorer() == true or false
end
function Lex.Budget(ms)
    local clock = G("debugprofilestop")
    local t0 = type(clock) == "function" and clock() or nil
    if not t0 then return function() return false end end
    return function() return clock() - t0 > ms end
end

-- Namen nachladen: neue Gegenstände kommen in die Warteschlange der Kategorie (je Gegenstand einmal je Sitzung); ein
-- Auftrag zur Zeit, was während eines Auftrags dazukommt, schiebt dessen Ende nach (Review vom 23.12.2026: sonst hing
-- das Nachholen am nächsten Neuzeichnen)
Lex.names = { tried = {}, loading = {}, queue = {}, scheduled = {}, opts = {} }
local Flush
local function Schedule(key)
    local N, opts = Lex.names, Lex.names.opts[key] or {}
    if N.loading[key] or N.scheduled[key] then return end
    local timer = G("C_Timer")
    if (opts.bundle or 0) > 0 and timer and timer.After then
        N.scheduled[key] = true
        timer.After(opts.bundle, function() Core.Try(opts.owner or Core.name, "Lexicon names", Flush, key) end)
    else
        Flush(key)
    end
end
Flush = function(key)
    local N, opts = Lex.names, Lex.names.opts[key] or {}
    N.scheduled[key] = nil
    local list = N.queue[key] or {}
    N.queue[key] = nil
    if #list == 0 or not Core.ItemLoad then return end
    local job = {}
    N.loading[key] = job
    Core.ItemLoad(list, { owner = opts.owner, onItem = opts.onItem, onDone = function()
        if N.loading[key] == job then N.loading[key] = nil end
        if opts.onDone then Core.Try(opts.owner or Core.name, "Lexicon names", opts.onDone, list)
        else Lex.Changed(key) end
        if N.queue[key] then Schedule(key) end      -- während des Auftrags dazugekommen
    end })
end
function Lex.LoadNames(key, ids, opts)
    local N = Lex.names
    if not Core.ItemLoad then return 0 end
    N.opts[key] = opts or N.opts[key] or {}
    local q = N.queue[key] or {}
    local fresh = 0
    for _, id in ipairs(ids or {}) do
        id = Core.Num(id)
        if id and not N.tried[id] then N.tried[id] = true q[#q + 1] = id fresh = fresh + 1 end
    end
    if #q == 0 then return 0 end
    N.queue[key] = q
    Schedule(key)
    return fresh
end
function Lex.NameTried(id) return Lex.names.tried[id] == true end
function Lex.ForgetNames() Lex.names = { tried = {}, loading = {}, queue = {}, scheduled = {}, opts = {} } end

-- Filter „Besitz“
function Lex.OwnedFilter(opts)
    opts = opts or {}
    local function Collectable(e) return not (opts.collectable and opts.collectable(e) == false) end
    return { key = "owned", all = L.LEXICON_ALL_OWNED,
        values = function(entries)
            local out, unclear = { { "yes", L.LEXICON_OWNED }, { "no", L.LEXICON_MISSING } }, false
            for _, e in ipairs(entries or {}) do if e.owned == nil and Collectable(e) then unclear = true break end end
            if unclear then out[#out + 1] = { "unclear", L.LEXICON_OWNED_UNCLEAR } end
            return out
        end,
        match = function(e, v)
            if v == "yes" then return e.owned == true end
            if v == "unclear" then return e.owned == nil and Collectable(e) end
            return e.owned == false and Collectable(e)
        end }
end
