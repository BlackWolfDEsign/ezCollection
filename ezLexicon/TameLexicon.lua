local ADDON, ns = ...
local Core = ezCore
local L = ns.L

--[[
    Lexikon der zähmbaren Tiere (22.12.2026): die erste Kategorie des Lexikons am Zauberbuch (Rahmen in ezCore,
    Bausteine/Lexicon.lua, Core.Lexicon; Plan aller Kategorien in docs/roadmap/lexikon.md). Wunsch des Nutzers,
    wörtlich: „mh das wird zu viel in dem reiter --> rechts vom zauberbuch eine 3d-modell anzeige der zähmbaren tiere
    mit dessen infos wäre nice, so al lexikon, nachschlagewerk, mit markierung wäre nice und mit vorausgefüllten daten
    iwie?also nicht nur die die ich selber entdecke (hat wenig sinn)“; nach dem Spieltest vom 22.12.2026: „der sinn
    ist ja direkt zu wissen wo ich welches finde“ (Wortlaut im ROADMAP-Index).

    Einträge (X.Entries): alle Tiere aus Core.Tame.Known (eigene Sichtungen, Beiträge, Questie) und alle Wildtiere, die
    die Server-Abfrage kennt (Core.NpcInfo: Name und Art „Wildtier“; mit Questie zuerst die Gegner deines Gebiets und
    der Nachbargebiete, dann alle laut Questie). Je Angabe die Quelle (Leitlinie 11):
      Familie   „bei dir gesehen“ (UnitCreatureFamily, Tabelle npc Feld pf) oder „vermutet laut Name“ (der
                Familienname laut Client steckt im Namen, etwa „Winterwolf“ → Wolf), sonst unbekannt
      Stufe     laut Questie, sonst bei dir gesehen (nur mit echter GUID; die Abfrage nach ID liefert „??“)
      Gebiet    laut Questie, sonst eigene Sichtung
      Name/Art  Server-Abfrage bzw. eigene Sichtung
    Filter Familie, Eignung, Gebiet; Modell über SetCreature (Spieltest vom 22.12.2026: kommt), Infos in den Farben
    des Zähm-Urteils (Core.Tame.Paint), kurz wie der Tooltip; Liste: ✓ gesehen, Zähmen-Symbol gezähmt (Stern
    „gemerkt“ setzt der Rahmen). Nur für Jäger mit „Zähmbare Tiere im Lexikon“ (Schalter tame). Seit dem 22.12.2026 im
    Modul ezLexicon (vorher ezMerchant, Leitlinie 13); die Kopfzeile des Urteils kommt aus ezCore (Core.Tame.Head).
]]

local X = {}
ns.TameLexicon = X
X.KEY = "tame"

local function CT() return Core.Tame end
local function NI() return Core.NpcInfo end
local function DB() return Core.DB end

---------------------------------------------------------------------------
-- Daten
---------------------------------------------------------------------------

local function Lex() return Core.Lexicon end
function X.IsFavorite(npc) return Lex() and Lex().IsFavorite(X.KEY, npc) or false end

-- Familie aus dem Namen: Familienname laut Client oder Stichwort je Familie (ezCore, Core.Tame.GuessFamily) → id | nil.
-- Nur eine Vermutung – das Lexikon sagt es dazu.
function X.GuessFamily(name) return CT().GuessFamily(name) end

-- Questie mit Fundort auch seltener Tiere: der sichtbare Schalter „Seltene Tiere zeigen“ ist der Wunsch (Leitlinie 11;
-- Nutzer am 22.12.2026: „zähmbare tierische rarmobs dabei?“) – ist er aus, blendet das Lexikon sie aus (X.Keep)
local function Questie(npc)
    local Q = Core.Sources and Core.Sources.Questie
    return Q and Q.Npc and Q.Npc(npc, { explorer = true }) or nil
end

-- Seltenheit laut Questie (Rang: 0 normal, 1 Elite, 2 rar-elite, 4 rar; 3 Boss zählt als Elite)
local RARITY = { [0] = "normal", [1] = "elite", [2] = "rareelite", [3] = "elite", [4] = "rare" }

-- ein Eintrag aus allem, was bekannt ist (Known-Eintrag oder nur die NPC-ID); cand = Kandidat nur laut Questies Namen
-- (noch nicht mit dem Server abgeglichen)
function X.Entry(npc, known, cand)
    local info = NI() and NI().Info(npc) or nil
    local q = known and known.questie
    if not q or q.hidden then q = Questie(npc) or q end   -- Questie noch nicht bereit: das Gemerkte behalten
    local e = { npc = npc, known = known }
    e.name = known and known.name or info and info.name or q and q.name
    e.nameSrc = known and "own" or info and info.name and "query" or q and "questie" or nil
    local fam = known and known.family or info and info.family
    if fam then
        e.family, e.familySrc = fam, "seen"
    else
        e.family = X.GuessFamily(e.name)
        e.familySrc = e.family and "name" or nil
    end
    e.lo, e.hi = known and known.lo, known and known.hi
    e.levelSrc = e.lo and "own" or nil
    if not e.lo and q and q.lo then e.lo, e.hi, e.levelSrc = q.lo, q.hi, "questie" end
    local p = known and type(known.places) == "table" and known.places[1] or nil
    if q and q.map then
        e.map, e.x, e.y, e.zone, e.placeSrc = q.map, q.x, q.y, q.zone, "questie"
    elseif p then
        e.map, e.x, e.y, e.placeSrc = p.map, p.x, p.y, "own"
        e.zone = Core.MapName and Core.MapName(p.map) or nil      -- der Name der Karte, zu der x, y gehören
    end
    -- alle Gebiete (Gebietsfilter, Suche): Questies Fundort und jeder eigene (Fremd-Review: nur places[1])
    -- auf die Zone hochgerechnet (Core.Lexicon.Zones.ZoneNames, eine Fassung für alle Einträge mit eigenem Ort)
    local spots = {}
    if q and (q.map or q.zone) then spots[#spots + 1] = { map = q.map, name = q.zone } end
    for _, pl in ipairs(known and type(known.places) == "table" and known.places or {}) do spots[#spots + 1] = { map = pl.map } end
    if #spots == 0 and e.zone then spots[1] = { name = e.zone } end
    e.zones = Core.Lexicon.Zones.ZoneNames(spots)
    e.seen = known and known.source == "own" or false
    e.tamed = known and known.tame == "ok" or false
    e.fav = X.IsFavorite(npc)
    e.questie = q
    e.id, e.search = npc, table.concat(e.zones, " ")
    e.rarity = RARITY[Core.Num(q and q.rank) or 0] or "normal"
    e.rare = e.rarity == "rare" or e.rarity == "rareelite"
    e.unverified = cand == true and not (info and info.beast) or nil
    e.confirmed = X.ServerConfirmed(npc, e.seen, info)
    local T = CT()
    e.familyName = e.family and T.FamilyName(e.family) or nil
    e.icon = e.family and T.FamilyIcon(e.family) or T.ICON
    if e.family and T.RoleName then e.roleName, e.role = T.RoleName(e.family) end
    return e
end

-- vom Server als Wildtier bestätigt (Entscheidung des Nutzers vom 23.12.2026, wörtlich: „nur was der server als tier
-- bestätigt“): die Server-Abfrage hat „Wildtier“ geantwortet (Core.NpcInfo, Tabelle npc Feld bst = 1 – auch aus einem
-- Lauf des Server-Abgleichs) oder du hast das Tier selbst gesehen (der Client hat es vom Server; Feld pf bzw. eigene
-- Sichtung) → true | false
function X.ServerConfirmed(npc, seen, info)
    if seen then return true end
    if info == nil then info = NI() and NI().Info(npc) or nil end
    return info ~= nil and (info.beast == true or info.family ~= nil) or false
end

-- einen vorhandenen Eintrag nach einer Antwort des Servers auffrischen (NPC_INFO_CHANGED): Kandidat bestätigt,
-- „bestätigt“ neu
function X.Confirm(e)
    local info = NI() and NI().Info(e.npc) or nil
    if info and info.beast then e.unverified = nil end
    e.confirmed = X.ServerConfirmed(e.npc, e.seen, info)
    return e.confirmed
end

-- alle Einträge (zwischengespeichert bis TAME_CHANGED bzw. Questie fertig; neue Wildtiere der Server-Abfrage kommen
-- einzeln dazu, X.Add)
local cache, have, unsorted
function X.Forget() cache, have = nil, nil end

local function Sort(list)
    table.sort(list, function(a, b)
        local fa, fb = a.familyName or "~", b.familyName or "~"
        if fa ~= fb then return fa < fb end
        if (a.lo or 999) ~= (b.lo or 999) then return (a.lo or 999) < (b.lo or 999) end
        if tostring(a.name or a.npc) ~= tostring(b.name or b.npc) then return tostring(a.name or a.npc) < tostring(b.name or b.npc) end
        return (a.npc or 0) < (b.npc or 0)       -- Zwillinge gleichen Namens bleiben in fester Reihenfolge (Review)
    end)
end

function X.Entries()
    if cache then
        if unsorted then Sort(cache) unsorted = false end
        return cache
    end
    local list = {}
    have = {}
    local T = CT()
    local known = T and T.Known and T.Known() or { order = {} }
    for _, fam in ipairs(known.order or {}) do
        for _, k in ipairs(known[fam] or {}) do
            if k.npc and not have[k.npc] then
                list[#list + 1] = X.Entry(k.npc, k)
                have[k.npc] = list[#list]
            end
        end
    end
    local D = DB()
    if D and D.KeysOf then
        for _, npc in ipairs(D.KeysOf("npc") or {}) do
            npc = Core.Num(npc)
            if npc and not have[npc] then
                local row = D.Get("npc", npc)
                if type(row) == "table" and row.bst == 1 and not row.pet then
                    list[#list + 1] = X.Entry(npc)
                    have[npc] = list[#list]
                end
            end
        end
    end
    -- Wildtiere der lokalen Kopie „laut Server-Abgleich“ (ezCore, Wissen/ServerNpcs.lua; Variante B, Review vom 23.12.2026:
    -- sonst erreichten sie die Liste nur über eigene frühere Läufe)
    local N1 = NI()
    for _, npc in ipairs(N1 and N1.ShippedBeasts and N1.ShippedBeasts() or {}) do
        if not have[npc] then
            list[#list + 1] = X.Entry(npc)
            have[npc] = list[#list]
        end
    end
    -- interne Kreaturen der Entwickler ([DNT], [UNUSED], Test …) nie (Server-Lauf vom 22./23.12.2026; ezCore NpcInfo.Internal)
    local N0 = NI()
    if N0 and N0.Internal then
        for i = #list, 1, -1 do
            if N0.Internal(list[i].name) then have[list[i].npc] = nil table.remove(list, i) end
        end
    end
    -- Kandidaten laut Questies Namen (X.CandStep): gleich sichtbar, bis die Server-Abfrage sie bestätigt oder verwirft
    -- (Einträge je NPC zwischengespeichert: Questies Angaben ändern sich in der Sitzung nicht; zweites Review)
    local N = NI()
    for _, npc in ipairs(X.cand.list) do
        if not have[npc] and not (N and N.IsNotBeast and N.IsNotBeast(npc)) then
            local e = X.cand.entries[npc]
            if not e then e = X.Entry(npc, nil, true) X.cand.entries[npc] = e end
            if not (N and N.Internal and N.Internal(e.name)) then
                e.fav = X.IsFavorite(npc)
                list[#list + 1] = e
                have[npc] = e
            end
        end
    end
    X.StartCandidates()          -- erst, wenn das Lexikon die Tiere braucht (nicht bei jedem Login)
    Sort(list)
    cache, unsorted = list, false
    return list
end

-- ein neues Wildtier aus der Server-Abfrage einreihen (ohne Neuaufbau) → true, wenn neu
function X.Add(npc)
    npc = Core.Num(npc)
    if not (cache and npc) or have[npc] then return false end
    local info = NI() and NI().Info(npc)
    if not (info and info.beast) then return false end
    if NI().Internal and NI().Internal(info.name) then return false end
    cache[#cache + 1] = X.Entry(npc)
    have[npc], unsorted = cache[#cache], true
    return true
end

-- Gebiete und Familien der Einträge (für die Auswahlfelder)
local function Opt() return Lex() and Lex().State(X.KEY).opt or {} end
-- Gebiet: eine Fassung für alle Einträge mit eigenem Ort (Core.Lexicon.Zones.PlaceFilter); jedes Gebiet des Tiers
X.ZONE_FILTER = Core.Lexicon.Zones.PlaceFilter({ key = X.KEY, main = true, zones = function(e) return e.zones end,
    list = function() return X.Entries() end, keep = function(e) return X.Keep(e, Opt()) end })
function X.Zones()                      -- die Gebiete des Filters (ohne „unbekannt“)
    local list = {}
    for _, v in ipairs(X.ZONE_FILTER.values()) do if v[1] ~= "unknown" then list[#list + 1] = v[1] end end
    return list
end

-- alle Jägerfamilien des Builds (Client: PetBooks/CreatureFamily), auch ohne Einträge (Spieltest: „unvollständig“)
function X.Families()
    local list = {}
    for _, f in ipairs(CT().Families()) do list[#list + 1] = f end
    table.sort(list, function(a, b) return CT().FamilyName(a) < CT().FamilyName(b) end)
    return list
end

local function Src(key)
    if key == "seen" or key == "own" then return L.LEX_SRC_SEEN end
    if key == "name" then return L.LEX_SRC_NAME end
    if key == "questie" then return L.LEX_SRC_QUESTIE end
    if key == "query" then return L.LEX_SRC_QUERY end
    return ""
end

-- Zeilen der Infos { { text, rolle } } – gegliedert wie der Tooltip nach #1094 (Spieltest vom 22.12.2026: „fenster
-- inhalt besser formatieren“): Kopf (Stufe, Familie, Eignung, Seltenheit), Abschnitt „Fundort“, Abschnitt „Vergleich mit
-- deinem Begleiter“ (farbig, „Lernt zusätzlich“), eine kurze Quellenzeile; die langen Herkunftszeilen nur mit Umschalt.
-- detail (Standard: Umschalt bzw. „Tooltip immer ausführlich“, Core.Tooltip.Detail). Rolle "header" setzt der Rahmen
-- als Überschrift. → zeilen, mehr
function X.Detail(e, detail)
    local T = CT()
    local lines, more = {}, false
    if detail == nil then detail = Core.Tooltip and Core.Tooltip.Detail and Core.Tooltip.Detail() or false end
    local function Add(text, role) lines[#lines + 1] = { text, role or "highlight" } end
    if not e then return lines, false end
    -- Kopf
    local head = {}
    head[#head + 1] = L.LEX_HEAD_LEVEL:format(not e.lo and "?" or (e.hi and e.hi ~= e.lo) and ("%d–%d"):format(e.lo, e.hi) or tostring(e.lo))
    head[#head + 1] = e.family and T.FamilyName(e.family) or L.LEX_FAMILY_NONE
    if e.roleName then head[#head + 1] = e.roleName end
    if e.rarity and e.rarity ~= "normal" then head[#head + 1] = L["LEX_RARITY_" .. e.rarity] end
    Add(table.concat(head, " · "), "highlight")
    if e.familySrc == "name" then
        Add(L.LEX_GUESS_NOTE, "hint")
        if detail then Add(L.LEX_GUESS_WHY, "hint") else more = true end
    elseif not e.family then Add(L.LEX_FAMILY_UNKNOWN, "hint") end
    if not e.lo then Add(L.LEX_LEVEL_UNKNOWN, "hint") end
    if e.unverified and X.Unknown(e) then Add(L.LEX_UNKNOWN, "bad")
    elseif e.unverified then
        Add(L.LEX_UNVERIFIED, "hint")
        if detail then Add(L.LEX_UNVERIFIED_WHY, "hint") else more = true end
    end
    if e.tamed then Add(L.LEX_TAMED, "good") elseif e.seen then Add(L.LEX_SEEN, "highlight") end
    -- gleich unter dem Kopf: was die Familie ausmacht (Spieltest vom 22.12.2026: Name, Stufe, Familie, Eignung, darunter
    -- besondere Fähigkeit, Wirkung, Futter)
    -- Merkmale der Familie (laut Client): Wirkungen und besondere Fähigkeiten
    local tr = e.family and T.Traits and T.Traits(e.family) or nil
    if tr and (#tr.kinds > 0 or #tr.names > 0) then
        Add(L.LEX_SEC_TRAITS, "header")
        local text = T.TraitText(e.family)
        if text then Add(L.LEX_TRAIT_KINDS:format(text), "highlight") end
        if #tr.names > 0 then Add(T.L.TAME_TRAITS_SPELLS:format(table.concat(tr.names, ", ")), "normal") end
        if detail then Add(T.L.TAME_TRAITS_FROM, "hint") Add(L.LEX_TRAIT_MISSING, "hint") else more = true end
    end
    -- Futter der Familie (laut Client): „Frisst: Fleisch, Fisch“
    local food = e.family and T.FoodText and T.FoodText(e.family) or nil
    if food then
        Add(T.L.TAME_FOODS:format(food), "normal")
        if detail then Add(T.L.TAME_FOODS_FROM, "hint") else more = true end
    end
    -- Fundort
    Core.Lexicon.Zones.PlaceLines(Add, e, L.LEX_SEC_PLACE, L.LEX_ZONE_UNKNOWN)
    -- Vergleich: dasselbe Urteil wie im Tooltip (nur mit Familie)
    if e.family then
        local v = T.Verdict(X.VerdictInfo(e))
        if v and T.Head then
            Add(L.LEX_SEC_COMPARE, "header")
            local h, role = T.Head(v)
            Add(h, role)
            local all = T.Lines(v, true)
            -- Merkmal-Zeilen des Urteils (r.trait) stehen im eigenen Abschnitt „Merkmale der Familie“
            for _, r in ipairs(detail and all or T.Lines(v)) do if not r.trait then lines[#lines + 1] = { r[1], r[2] } end end
            if not detail and #all > #T.Lines(v) then more = true end
        end
    end
    -- Werte (geschätzt), mit Quelle je Wert
    local stats, src, statLevel = X.Stats(e)
    if #stats > 0 then
        Add(L.LEX_SEC_STATS:format(statLevel), "header")
        local parts = {}
        for _, st in ipairs(stats) do parts[#parts + 1] = st.label .. " " .. (st.text or tostring(math.floor(st.value + 0.5))) end
        Add(table.concat(parts, " · "), "highlight")
        local seen2, list = {}, {}
        for _, st in ipairs(stats) do
            local k = X.StatSourceName(src[st.key])
            if k and not seen2[k] then seen2[k] = true list[#list + 1] = k end
        end
        Add(L.LEX_STAT_FROM:format(table.concat(list, ", ")), "hint")
    end
    -- eine Quellenzeile: woher Familie, Stufe, Fundort und Name stammen
    local src, seen = {}, {}
    local function S(key, what)
        local t = Src(key)
        if t ~= "" then
            local part = what:format(t)
            if not seen[part] then seen[part] = true src[#src + 1] = part end
        end
    end
    if e.family then S(e.familySrc, L.LEX_SRCPART_FAMILY) end
    if e.lo then S(e.levelSrc, L.LEX_SRCPART_LEVEL) end
    if e.zone then S(e.placeSrc, L.LEX_SRCPART_PLACE) end
    if detail then S(e.nameSrc, L.LEX_SRCPART_NAME) elseif e.nameSrc then more = true end
    if #src > 0 then Add(" ", "hint") Add(L.LEX_SRC_SHORT:format(table.concat(src, ", ")), "hint") end
    return lines, more
end

-- Werte eines Tiers (Lexikon, „Vergleichen“): geschätzt aus Stufe und Familie (Core.PetStrength.Estimate) →
-- { { key, label, value } … }, quellen { [key] = "own" | "ship" | "client" } | {}, nil
local function PS() return Core.PetStrength end
-- Kurzzeichen der Quelle je Wert in der Vergleichsansicht (Leitlinie 11)
local function Tag(src)
    if src == "own" then return L.LEX_TAG_OWN end
    if src == "ship" then return L.LEX_TAG_SHIP end
    if src == "client" then return L.LEX_TAG_CLIENT end
    if src == "measured" then return L.LEX_TAG_MEASURED end
    return nil
end
local function StatList(t, src)
    local out = {}
    if not t then return out end
    local function S(k) return Tag(type(src) == "table" and src[k] or src) end
    if t.hp then out[#out + 1] = { key = "hp", label = L.LEX_STAT_HP, value = t.hp, tag = S("hp") } end
    if t.dps then out[#out + 1] = { key = "dps", label = L.LEX_STAT_DPS, value = t.dps, text = ("%.1f"):format(t.dps), tag = S("dps") } end
    if t.arm then out[#out + 1] = { key = "arm", label = L.LEX_STAT_ARM, value = t.arm, tag = S("arm") } end
    return out
end

-- Stufe der Werte: die höchste bekannte, höchstens deine, nie unter der niedrigsten (wie das Urteil, nur ohne dessen
-- Rückfall auf deine Stufe unter der niedrigsten; Pfeil und Farbe können bei gemischten Quellen abweichen)
function X.StatLevel(e)
    if not (e and e.lo) then return nil end
    local mine = Core.PlayerLevel()
    local hi = e.hi or e.lo
    if mine and hi > mine then hi = math.max(e.lo, mine) end
    return hi
end
function X.Stats(e)
    local P = PS()
    local lv = X.StatLevel(e)
    local est = e and e.family and lv and P and P.Estimate and P.Estimate(e.family, lv) or nil
    return StatList(est, est and est.src), est and est.src or {}, lv
end

-- Womit verglichen wird: dein gerufener Begleiter (gemessen) und die Begleiter im Stall (geschätzt aus Familie und Stufe;
-- Core.PetStable, falls Forever sie liefert – Prüfschritt „stall“)
function X.Refs()
    local out, P = {}, PS()
    local m = P and P.Read and P.Read("pet")
    if m then
        -- gezeigt: gemessen; gefärbt wird gegen die Schätzung deines Begleiters auf derselben Grundlage wie die Tiere
        -- (Erwartungswert mal Familie), sonst widerspräche die Farbe dem Pfeil (zweites Review)
        local est = P.Estimate and P.Estimate(m.family, m.level) or nil
        out[#out + 1] = { id = "pet", name = L.LEX_REF_PET, measured = true,
            model = { unit = "pet", key = tostring(m.family) .. ":" .. tostring(m.level) .. ":" .. tostring(m.hp) },
            stats = StatList({ hp = m.hp, dps = m.dps, arm = m.armor }, "measured"),
            basis = est and StatList(est, est.src) or nil }
    end
    local St = Core.PetStable
    for _, p in ipairs(St and St.List and St.List() or {}) do
        local est = p.family and p.level and P and P.Estimate and P.Estimate(p.family, p.level) or nil
        out[#out + 1] = { id = "stable:" .. tostring(p.slot or p.name),
            name = p.level and L.LEX_REF_STABLE:format(p.name, p.level) or L.LEX_REF_STABLE_NOLEVEL:format(p.name),
            model = p.display and { display = p.display } or (p.icon and { icon = p.icon }) or nil,
            stats = StatList(est, est and est.src) }
    end
    return out
end

X.COMPARE = { stats = function(e) return (X.Stats(e)) end, refs = X.Refs, source = function() return L.LEX_STAT_SOURCE end }

function X.StatSourceName(key)
    if key == "own" then return L.LEX_STAT_SRC_OWN end
    if key == "ship" then return L.LEX_STAT_SRC_SHIP end
    if key == "client" then return L.LEX_STAT_SRC_CLIENT end
    return nil
end

-- Angaben für das Urteil (Core.Tame.Verdict): Stufe als „bei dir gesehen“ nur aus der eigenen Sichtung, sonst laut Questie
function X.VerdictInfo(e)
    local own = e.levelSrc == "own"
    return { npc = e.npc, family = e.family, familyName = e.familyName, lo = own and e.lo or nil, hi = own and e.hi or nil,
        questie = e.levelSrc == "questie" and { lo = e.lo, hi = e.hi } or nil, familyGuess = e.familySrc == "name" or nil }
end

-- Kurzzeichen der Liste: ★ gemerkt, ✓ gesehen, Pfote gezähmt
X.RARE_MARK = "|A:nameplates-icon-elite-silver:14:14|a"     -- silberner Drache wie bei Blizzard
function X.Marks(e)
    local m = {}
    if e.rare then m[#m + 1] = X.RARE_MARK end
    if e.tamed then m[#m + 1] = "|TInterface\\Icons\\Ability_Hunter_BeastTaming:12|t"
    elseif e.seen then m[#m + 1] = Core.Lexicon.OWNED_MARK end
    return table.concat(m, "")
end

-- Fundort für „Auf Karte“ (Rahmen: Core.Where.Show mit Wegpunkt) → { name, map, x, y } | nil
function X.Place(e)
    return Core.Lexicon.Zones.Place(e)          -- eine Fassung (LexiconZones.lua)
end

---------------------------------------------------------------------------
-- Kategorie im Lexikon
---------------------------------------------------------------------------

local function Hunter() return Core.PlayerClass() == "HUNTER" end
function X.Allowed() return Hunter() and ns.Enabled("tame") end
-- Eignungen im Filter (Namen laut Core.Tame, TAME_ROLE_*)
X.ROLES = { "tank", "damage", "mixed" }

-- Zeile unter der Liste: Stand der Abfrage, ohne Questie der Hinweis darauf
function X.ProgressText()
    local N = NI()
    if not (N and N.Scanning and N.Scanning()) then return L.LEX_SCAN_OFF end
    local p = N.Progress()
    local text = p.mode == "questie" and L.LEX_SCAN_QUESTIE:format(p.pos, p.max, p.beasts) or L.LEX_SCAN:format(p.pos, p.max, p.beasts)
    -- wie viele noch offen sind (Spieltest vom 22.12.2026: „es gibt nur 4 fledermäuse?“ – der Abgleich stand bei 9
    -- von 15564) und wie viele Tiere bisher nur laut Name dastehen
    local open = math.max(0, (Core.Num(p.max) or 0) - (Core.Num(p.pos) or 0))
    if open > 0 then
        local guessed = X.UnverifiedCount()
        text = text .. "\n" .. (guessed > 0 and L.LEX_SCAN_OPEN:format(open, guessed) or L.LEX_SCAN_OPEN_ONLY:format(open))
        -- ehrliche Restzeit aus dem gemessenen Tempo (ezCore, NpcInfo.Eta; Spieltest vom 22.12.2026), im Kampf: Pause
        if Core.InCombat() then text = text .. "\n" .. L.LEX_SCAN_PAUSED
        elseif p.eta then text = text .. "\n" .. L.LEX_SCAN_ETA:format(Core.Duration(p.eta))
        else text = text .. "\n" .. L.LEX_SCAN_ETA_MEASURING end
    end
    if p.mode ~= "questie" and not p.questie then
        -- Questie installiert, sein Index noch nicht fertig: „lädt“ statt „mit Questie …“ (nach Questies Liste nicht)
        local loading = Core.OtherAddOn and Core.OtherAddOn("QuestieDB")
        text = text .. "\n" .. (loading and L.LEX_QUESTIE_LOADING or L.LEX_NO_QUESTIE)
    end
    return text
end

-- Zahl der Einträge, die noch auf die Bestätigung des Servers warten und danach in der Liste stünden (nach den
-- übrigen Filtern; ohne die, die der Server schon als „kein Wildtier“ oder „unbekannt“ kennt – X.Keep)
function X.UnverifiedCount()
    local n, opt = 0, Opt()
    for _, e in ipairs(cache or {}) do
        if e.confirmed == false then
            e.confirmed = nil
            local keep = X.Keep(e, opt)
            e.confirmed = false
            if keep then n = n + 1 end
        end
    end
    return n
end

-- Zeile der Liste: Pfeil des Urteils, Name, Stufe grau
function X.Row(e)
    local kind = X.Strength(e)
    local arrow = kind and (Core.ArrowIcon(kind) .. " ") or ""
    -- mehrere NPC-IDs mit demselben Namen (Spieltest vom 23.12.2026: „Bärthold 60“ zweimal, 233017 und 233027): die ID
    -- grau dazu, damit die Zeilen unterscheidbar sind
    local twin = e.name and X.names and (X.names[e.name] or 0) > 1
    return arrow .. tostring(e.name or ("#" .. e.npc)) .. (e.lo and (" " .. Core.Grey(e.lo)) or "")
        .. (twin and (" " .. Core.Grey("#" .. tostring(e.npc))) or "")
end

-- Tooltip einer Zeile: Name mit Pfeil, darunter die kurzen Infos (dieselben Zeilen wie rechts, X.Detail)
function X.Tip(e, tooltip)
    Core.Lexicon.LinesTip(tooltip, X.Row(e), (X.Detail(e, false)), function(text, role) return CT().Paint(text, role) end)
end

-- Stärke im Vergleich mit deinem Begleiter (Pfeil des Urteils): green stärker, yellow später, down schwächer
-- Zwischenspeicher je Eintrag bis zur nächsten Änderung an dir oder deinem Begleiter (X.StrengthChanged: Stufe,
-- Begleiter gerufen, neue Messung; Review vom 22.12.2026 – sonst widersprachen sich Liste und Infos)
local strengthGen = 0
function X.StrengthChanged()
    strengthGen = strengthGen + 1
    if Lex() then Lex().Recount(X.KEY) end      -- Filter „Stärke“ neu zählen
end
function X.Strength(e)
    if e.strengthGen ~= strengthGen then
        local v = e.family and CT().Verdict(X.VerdictInfo(e))
        e.strength, e.strengthGen = v and v.kind or false, strengthGen
    end
    return e.strength or nil
end
local STRENGTH_ORDER = { green = 1, yellow = 2, down = 3 }
local RARITY_ORDER = { rareelite = 1, rare = 2, elite = 3, normal = 4 }

-- unklar: ohne Familie, oder ohne Fundort und eigene Sichtung auf Stufe 1 (Gestalt-NPCs und Ähnliches; Spieltest vom
-- 22.12.2026: „das sind keine zähmbaren tiere“)
function X.Unclear(e)
    if not e.family then return true end
    if not e.seen and not e.zone and e.lo ~= nil and e.lo <= 1 then return true end   -- unbekannte Stufe zählt nicht
    return false
end

-- der Server kennt die ID nicht (ezCore, NpcInfo.Unknown) → true | false
function X.Unknown(e)
    local N = NI()
    return e ~= nil and N ~= nil and N.Unknown ~= nil and N.Unknown(e.npc) or false
end

-- warum kein Modell: der Server kennt das Tier nicht bzw. die Antwort steht noch aus; sonst Blizzards Standardtext
function X.NoModel(e)
    if not e then return nil end
    if X.Unknown(e) then return L.LEX_NOMODEL_UNKNOWN end
    if e.unverified then return L.LEX_NOMODEL_WAIT end
    return nil
end

-- für den Rahmen (spec.confirmed): false = der Server hat das Tier nicht bestätigt
function X.Confirmed(e) if e.confirmed == false then return false end return true end

-- ausblenden nach den Optionen: unklar, seltene, über deiner Stufe; immer: freundliche NPCs laut Questie und Kandidaten,
-- die die Server-Abfrage als „kein Wildtier“ kennt
function X.Keep(e, opt)
    opt = opt or {}
    -- nur vom Server bestätigte Wildtiere (X.ServerConfirmed; auch nicht mit „Unklare zeigen“)
    -- (die Regel steht im Rahmen: Core.Lexicon.Hidden über spec.confirmed; hier für alle, die X.Keep selbst fragen)
    if X.Confirmed(e) == false then return false end
    if e.unverified and NI() and NI().IsNotBeast and NI().IsNotBeast(e.npc) then return false end
    -- der Server kennt die ID nicht: in Forever gibt es das Tier nicht (Leitlinie 12); den Haken „Auch unbekannte“ hat
    -- der Nutzer am 23.12.2026 gestrichen („Entfernen (Empfohlen)“) – ein gespeicherter Wert opt.unknown wirkt nicht mehr
    if e.unverified and X.Unknown(e) then return false end
    if e.unverified and type(e.questie) == "table" and e.questie.sub then return false end   -- mit Titel: kein Wildtier
    if not e.seen and type(e.questie) == "table" and e.questie.friendly then return false end
    if X.Unclear(e) and not opt.unclear then return false end
    if e.rare and opt.rares == false then return false end
    local mine = opt.mylevel and Core.PlayerLevel() or nil        -- ohne Stufe laut Client: nicht filtern
    if mine and e.lo and e.lo > mine then return false end
    return true
end

local function Here() return Core.Where and Core.Where.PlayerZone and Core.Where.PlayerZone() or nil end
local function PlayerPos(zone)
    if not zone then return nil end
    local _, px, py = Core.PlayerPosition(zone)
    return px, py
end

-- vor dem Sortieren „Nähe“: Gebiet und Lage des Spielers einmal, Abstand je Eintrag (Review: nicht je Vergleich)
function X.Prepare(list, s)
    -- gleiche Namen nur unter den gezeigten Einträgen zählen (Review: sonst die ID an einer Zeile ohne sichtbaren Zwilling)
    X.names = {}
    for _, e in ipairs(list or {}) do if e.name then X.names[e.name] = (X.names[e.name] or 0) + 1 end end
    if not (s and s.sort == "near") then return end
    local zone = Here()
    local px, py = PlayerPos(zone)
    for _, e in ipairs(list) do
        e.nearHere = zone ~= nil and e.map == zone
        if e.nearHere and px and e.x and e.y then e.nearDist = (e.x - px) ^ 2 + (e.y - py) ^ 2
        else e.nearDist = math.huge end
    end
end

local function ByName(a, b) return Core.Lexicon.ByName(a, b) end   -- eine Fassung (ezCore, LexiconKit.lua)
X.SORTS = {
    { key = "family", text = L.LEX_SORT_FAMILY, less = function(a, b)
        local fa, fb = a.familyName or "~", b.familyName or "~"
        if fa ~= fb then return fa < fb end
        if (a.lo or 999) ~= (b.lo or 999) then return (a.lo or 999) < (b.lo or 999) end
        return ByName(a, b)
    end },
    { key = "strength", text = L.LEX_SORT_STRENGTH, less = function(a, b)
        local sa, sb = STRENGTH_ORDER[X.Strength(a) or ""] or 9, STRENGTH_ORDER[X.Strength(b) or ""] or 9
        if sa ~= sb then return sa < sb end
        return ByName(a, b)
    end },
    { key = "level", text = L.LEX_SORT_LEVEL, less = function(a, b)
        if (a.lo or 999) ~= (b.lo or 999) then return (a.lo or 999) < (b.lo or 999) end
        return ByName(a, b)
    end },
    { key = "name", text = L.LEX_SORT_NAME, less = ByName },
    { key = "near", text = L.LEX_SORT_NEAR, less = function(a, b)
        local ha, hb = a.nearHere == true, b.nearHere == true
        if ha ~= hb then return ha end
        if ha then
            local da, db = a.nearDist or math.huge, b.nearDist or math.huge
            if da ~= db then return da < db end
        end
        if (a.zone or "~") ~= (b.zone or "~") then return (a.zone or "~") < (b.zone or "~") end
        return ByName(a, b)
    end },
    { key = "rarity", text = L.LEX_SORT_RARITY, less = function(a, b)
        local ra, rb = RARITY_ORDER[a.rarity or "normal"] or 9, RARITY_ORDER[b.rarity or "normal"] or 9
        if ra ~= rb then return ra < rb end
        return ByName(a, b)
    end },
}

X.OPTIONS = {
    -- Wunsch des Nutzers vom 22.12.2026, wörtlich: „zähmbare tierische rarmobs dabei?“ – darum ab Werk an
    { key = "rares", text = L.LEX_OPT_RARES, tip = L.LEX_OPT_RARES_TIP, default = true },
    { key = "unclear", text = L.LEX_OPT_UNCLEAR, tip = L.LEX_OPT_UNCLEAR_TIP, default = false },
    { key = "mylevel", text = L.LEX_OPT_MYLEVEL, tip = L.LEX_OPT_MYLEVEL_TIP, default = false },
}

X.FILTERS = {
    { key = "family", all = L.LEX_ALL_FAMILIES, scroll = true, main = true,
        -- Zahl und Grau je Familie setzt der Rahmen (aufeinander aufbauende Filter, Core.Lexicon.Facets)
        values = function()
            local out = {}
            for _, f in ipairs(X.Families()) do out[#out + 1] = { f, CT().FamilyName(f) } end
            return out
        end,
        match = function(e, v) return e.family == v end },
    { key = "role", all = L.LEX_ALL_ROLES,
        values = function()
            local out = {}
            for _, f in ipairs(X.ROLES) do out[#out + 1] = { f, CT().L["TAME_ROLE_" .. f] or f } end
            return out
        end,
        match = function(e, v) return e.role == v end },
    -- Gebiet: eine Fassung für alle Einträge mit eigenem Ort (Core.Lexicon.Zones.PlaceFilter); jedes Gebiet des Tiers
    X.ZONE_FILTER,
    { key = "rarity", all = L.LEX_ALL_RARITY,
        values = function()
            return { { "normal", L.LEX_RARITY_normal }, { "elite", L.LEX_RARITY_elite }, { "rare", L.LEX_RARITY_rare },
                { "rareelite", L.LEX_RARITY_rareelite } }
        end,
        match = function(e, v) return e.rarity == v end },
    { key = "strength", all = L.LEX_ALL_STRENGTH,
        values = function()
            return { { "green", L.LEX_STRENGTH_green }, { "yellow", L.LEX_STRENGTH_yellow }, { "down", L.LEX_STRENGTH_down } }
        end,
        match = function(e, v) return X.Strength(e) == v end },
    -- Merkmale der Familie (Mehrfachauswahl; Core.Tame.Traits aus den Client-Tabellen): jedes gewählte muss passen
    { key = "trait", all = L.LEX_ALL_TRAITS, label = L.LEX_TRAITS_LABEL, chosen = L.LEX_TRAITS_CHOSEN, multi = true,
        values = function()
            local out = {}
            for _, k in ipairs(CT().TraitKindsInUse and CT().TraitKindsInUse() or {}) do out[#out + 1] = { k, CT().TraitName(k) or k } end
            return out
        end,
        match = function(e, set)
            local tr = e.family and CT().Traits(e.family)
            if not tr then return false end
            local have = {}
            for _, k in ipairs(tr.kinds) do have[k] = true end
            for k in pairs(set) do if not have[k] then return false end end
            return true
        end },
    -- Futter der Familie (Mehrfachauswahl; Core.Tame.Foods aus den Client-Tabellen): frisst jede gewählte Sorte
    { key = "food", all = L.LEX_ALL_FOODS, label = L.LEX_FOODS_LABEL, chosen = L.LEX_TRAITS_CHOSEN, multi = true,
        values = function()
            local out = {}
            for _, k in ipairs(CT().FoodsInUse and CT().FoodsInUse() or {}) do out[#out + 1] = { k, CT().FoodName(k) or tostring(k) } end
            return out
        end,
        match = function(e, set)
            local list = e.family and CT().Foods and CT().Foods(e.family)
            if not list then return false end
            local have = {}
            for _, k in ipairs(list) do have[k] = true end
            for k in pairs(set) do if not have[k] then return false end end
            return true
        end },
    { key = "status", all = L.LEX_ALL_STATUS,
        values = function()
            return { { "fav", L.LEX_STATUS_fav }, { "seen", L.LEX_STATUS_seen }, { "tamed", L.LEX_STATUS_tamed },
                { "new", L.LEX_STATUS_new } }
        end,
        match = function(e, v)
            if v == "fav" then return X.IsFavorite(e.npc) end
            if v == "seen" then return e.seen == true end
            if v == "tamed" then return e.tamed == true end
            return not e.seen
        end },
}

function X.Register()
    local Lx = Lex()
    if not (Lx and Lx.Add) then return false end
    return Lx.Add(X.KEY, {
        owner = ADDON, order = 10, title = L.LEX_CAT_TAME, icon = CT().ICON, allowed = X.Allowed,
        entries = X.Entries, filters = X.FILTERS, sorts = X.SORTS, options = X.OPTIONS, keep = X.Keep, confirmed = X.Confirmed,
        strict = true, prepare = X.Prepare,
        compare = X.COMPARE,
        row = X.Row, marks = X.Marks, detail = X.Detail,
        paint = function(text, role) return CT().Paint(text, role) end,
        always = function(e) return (e.seen or e.tamed) and true or false end,     -- Leitlinie 11
        model = function(e, peek)                 -- peek: nur nachsehen, nichts fragen (Core.Lexicon.NoModel)
            if NI() and not peek then NI().Want(e.npc) end
            return { creature = e.npc }
        end,
        noModel = X.NoModel,
        place = X.Place, tip = X.Tip, status = X.ProgressText,
    })
end

-- vom Knopf in „Wo kommt was“: das Lexikon geht auf dieser Kategorie auf
function X.Open()
    if not X.Allowed() then return false end
    return Lex() and Lex().Open(X.KEY) or false
end

-- Abgleich an bzw. aus (einmaliger Lauf, Variante B vom 23.12.2026): Kandidaten ohne Antwort zuerst (Core.NpcInfo.Prefer)
---------------------------------------------------------------------------
-- Kandidaten laut Questies Namen (Spieltest vom 22.12.2026: „katzen fehlen z.b. noch“ – die Server-Abfrage schafft
-- 4 Gegner je Sekunde; bis sie durch ist, stehen Tiere, deren Name auf eine Familie passt, schon in der Liste, als
-- „noch nicht abgeglichen“). Liest nur Namen aus QuestieDB, in Scheiben, nie im Kampf; nichts wird gespeichert.
---------------------------------------------------------------------------
X.CAND_SLICE = 300           -- höchstens so viele IDs je Takt
X.CAND_BUDGET = 4            -- und höchstens so viele Millisekunden je Takt (debugprofilestop, wie Questies Index)
X.cand = { list = {}, at = 1, entries = {} }
local candTicker
local function StopCandidates() if candTicker then candTicker:Stop() end end
function X.CandStep()
    local c = X.cand
    if c.done or Core.InCombat() then return end
    local Q = Core.Sources and Core.Sources.Questie
    if not (Q and Q.Name and Q.Ready) then StopCandidates() return end
    -- QuestieDB fehlt oder antwortet anders: anhalten (Neustart über Questies Index-Nachricht; zweites Review)
    local okReady, ready, why = pcall(Q.Ready)
    if not (okReady and ready == true) then
        if not okReady or why == "missing" or why == "shape" then StopCandidates() end
        return
    end
    if not c.ids then
        c.ids = Q.NpcIds and Q.NpcIds() or nil
        if not c.ids then StopCandidates() return end
    end
    local T = CT()
    local Over = Core.Lexicon.Budget(X.CAND_BUDGET)
    local stop = math.min(#c.ids, c.at + X.CAND_SLICE - 1)
    local i = c.at
    while i <= stop do
        local id = Core.Num(c.ids[i])
        local name = id and Q.Name("Npc", id)
        if name and T.GuessFamily(name) then c.list[#c.list + 1] = id end
        i = i + 1
        if Over() then break end
    end
    c.at = i
    if c.at > #c.ids then
        c.done = true
        StopCandidates()
        X.PreferCandidates()
        X.Forget()
        if Lex() then Lex().Changed(X.KEY) end
    end
end
-- Kandidaten ohne Antwort beim laufenden Abgleich nach vorn (Questie sagt nur „gibt es“; zweites Review vom 23.12.2026:
-- auch wenn die Suche erst nach dem Einschalten fertig wird) → Zahl eingereiht
function X.PreferCandidates()
    local N = NI()
    if not (N and N.Prefer and N.Scanning and N.Scanning()) then return 0 end
    local ids = {}
    for _, npc in ipairs(X.cand.list) do if not (N.Asked and N.Asked(npc)) then ids[#ids + 1] = npc end end
    if #ids > 0 then N.Prefer(ids) end
    return #ids
end

function X.StartCandidates()
    if X.cand.done or (candTicker and candTicker:Running()) or not X.Allowed() then return end
    candTicker = Core.Ticker(ADDON, 0.1, X.CandStep, nil, "TameLexicon.Candidates")
end

local function Scan()
    local N = NI()
    if not (N and N.SetScanning) then return end
    -- Variante B (23.12.2026): kein Vorrang für Questies Gegner mehr – was Questie kennt, fragt der Abgleich nicht
    -- (Core.NpcInfo.QuestieKnows); nur, was weder Questie noch ezCores Kopie „laut Server-Abgleich“ kennt
    local on = N.SetScanning(X.Allowed() and ns.Enabled("tameScan"))
    -- Kandidaten laut Questies Namen ohne Antwort vorn – Questie sagt nur „gibt es“, nicht „Wildtier“ (Review vom
    -- 23.12.2026: sonst blieben sie für immer ausgeblendet)
    if on then
        X.PreferCandidates()
        X.StartCandidates()             -- Suche auch ohne geöffnetes Lexikon; fertig » X.CandStep reiht nach
    end
end
X.Scan = Scan

local function Changed()
    X.Forget()
    if Lex() then Lex().Changed(X.KEY) end
end
X.RefreshSoon = Changed

ns.OnReady(function()
    X.Register()
    if X.statusTicker then X.statusTicker:Update() end
    Scan()
end)

ns.OnSettingChanged(function(key)
    if key == "tame" or key == "tameScan" then
        if X.statusTicker then X.statusTicker:Update() end
        if Lex() then Lex().Update() end
        Scan()
        if cache then X.StartCandidates() end
    end
end)
-- neues Wildtier: einreihen; der Rahmen holt die Liste neu (X.Entries sortiert sie dann)
Core.Listen("NPC_INFO_CHANGED", function(id)
    if X.Add(id) and Lex() then Lex().Changed(X.KEY) return end
    -- schon als Kandidat da: bestätigt (Wildtier) bzw. verworfen – neu zeichnen
    local e = have and have[Core.Num(id)]
    if e and (e.unverified or e.confirmed == false) then
        X.Confirm(e)
        if Lex() then
            if Lex().ReloadModel then Lex().ReloadModel(X.KEY, e.id) end   -- die Antwort bringt oft erst das Modell
            Lex().Recount(X.KEY)
        end
    end
end, ADDON)
Core.Listen("TAME_CHANGED", Changed, ADDON)
-- einmaliger Lauf (Variante B, 23.12.2026): durch – Schalter aus, ein Satz im Chat
Core.Listen("NPC_SCAN_DONE", function(asked)
    if ns.Enabled("tameScan") then
        ns.SetSetting("tameScan", false)
        Core.Print(ADDON, asked == false and L.LEX_SCAN_NOTHING or L.LEX_SCAN_DONE)
    end
end, ADDON)
-- Stärke neu (ohne Neuaufbau der Liste): neue Messung, Begleiter gerufen oder weg, Stufe von dir oder ihm
Core.Listen("PET_STRENGTH_CHANGED", function() X.StrengthChanged() end, ADDON)
ns.OnUnit("UNIT_PET", "player", function() X.StrengthChanged() end)
ns.OnUnit("UNIT_LEVEL", "pet", function() X.StrengthChanged() end)
Core.RegisterEvent(ADDON, "PLAYER_LEVEL_UP", function() X.StrengthChanged() end)
-- Questies Index fertig bzw. neues Gebiet: dessen Gegner wieder nach vorn
-- (nur auf Questies fertigen Index, nicht auf jede Karte; im Kampf erst danach – Fund des code-reviewers vom 22.12.2026)
local function Rescan()
    if not (NI() and NI().Scanning()) then return end
    if Core.InCombat() then ns.AfterCombat(Scan, "lexiconScan") else Scan() end
end
X.OnQuestieSpawns = function(map, state) if map == nil and state == "index" then Rescan() X.StartCandidates() Changed() end end
Core.Listen("QUESTIE_SPAWNS", function(map, state) X.OnQuestieSpawns(map, state) end, ADDON)
Core.RegisterEvent(ADDON, "ZONE_CHANGED_NEW_AREA", function() Rescan() end)
-- Statuszeile („Im Kampf pausiert“, Stand, Restzeit) auch ohne Klick aktuell (Review vom 22.12.2026): bei Kampfbeginn und
-- -ende sowie alle X.STATUS_EVERY Sekunden, solange das Lexikon auf dieser Kategorie offen ist und der Abgleich läuft
X.STATUS_EVERY = 3
-- nur die Statuszeile neu; die Zahlen der Filter neu zählen, sobald jemand sie braucht (der Abgleich ändert, was der
-- Server nicht kennt – ohne Nachricht)
local function StatusSoon()
    local Lx = Lex()
    if not (Lx and Lx.IsOpen and Lx.IsOpen("book") and Lx.Current() == X.KEY) then return end
    if Lx.ForgetFacets then Lx.ForgetFacets(X.KEY) end
    if Lx.RefreshStatus then Lx.RefreshStatus() else Lx.Refresh() end
end
Core.RegisterEvent(ADDON, "PLAYER_REGEN_DISABLED", StatusSoon)
Core.RegisterEvent(ADDON, "PLAYER_REGEN_ENABLED", StatusSoon)
X.statusTicker = Core.Ticker(ADDON, X.STATUS_EVERY, function()
    if NI() and NI().Scanning() then StatusSoon() end
end, function() return X.Allowed() end, "TameLexicon.Status")      -- nur für Jäger mit Lexikon
