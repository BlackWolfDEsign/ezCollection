local ADDON, ns = ...
local Core = ezCore
local L = ns.L

--[[
    Weitere Kategorien des Lexikons, rechts an Blizzards Sammlungsfenster (22.12.2026; Rahmen Core.Lexicon in
    ezCore/Bausteine/Lexicon.lua, Gastfenster „collections“ laut Entscheidung „Geteilt (Empfohlen)“; Plan
    in docs/roadmap/lexikon.md). Wunsch des Nutzers, wörtlich: „ja aber gerne durchschaltbar, plane die anderen
    kategorien/umsetzungen gerne vollständig mit ein“ (ROADMAP-Index). Grundfassung aus Blizzards Sammlungen; die
    Herkunft je Teil (Händler, Beute, Quest, Beruf) aus den Client-Tabellen folgt je Kategorie in einem eigenen PR.

      Reittiere   Blizzards Reittier-Journal: C_MountJournal.GetMountIDs, GetMountInfoByID (Name, Symbol, gesammelt,
                  Herkunftsart, nur für diesen Charakter ausgeblendet), GetMountInfoExtraByID (Anzeige für das 3D-Modell,
                  Beschreibung, Herkunftstext). Forever: 136 (Spieltest 14.11.2026).
      Spielzeuge  seit dem 22.12.2026 alle laut Client-Tabelle Toy (ClientData „toys“, 22 im Build 1.60.1.71427), Name
                  über C_ToyBox.GetToyInfo, Besitz über PlayerHasToy. Ohne die Tabelle Blizzards Spielzeugkasten:
                  C_ToyBox.GetNumFilteredToys, GetToyFromIndex, GetToyInfo, PlayerHasToy –
                  der Index hängt an Blizzards Filtern im Spielzeugkasten; ezCollection ändert sie nie (Leitlinie 5)
                  und sagt es dazu. Forever: 21 (Spieltest 14.11.2026). Modell: Symbol.
      Haustiere   seit dem 22.12.2026 aus den Client-Tabellen (ezCore, ClientData „petItems“): das Haustier-Journal ist
                  auf Forever leer (Spieltest 14.11.2026), Haustiere sind Gegenstände (Klasse 15/2), deren Zauber eine
                  Kreatur beschwört (91 im Build 1.60.1.71427). Gelernt: Beschwörungszauber bekannt (Core.KnowsSpell).
                  Name und Symbol nennt der Client (fehlende lädt Core.ItemLoad nach), Modell die Kreatur.
                  Zwei Gegenstände (282047, 286599) beschwören dieselbe Kreatur – beide stehen da, wie im Client.
      Seltene Gegner  seit dem 22.12.2026 eigene Datei (Rares.lua): laut Questie, nur mit „Entdecker-Wissen zeigen“.
    Herkunft (22.12.2026): am Gegenstand – Spielzeug und Haustier selbst, beim Reittier der lehrende Gegenstand laut
    Client-Tabellen (ClientData „mountItems“) – über ezCore, Core.Sources.Brief/BriefText; „Auf Karte“ zeigt den Ort.
    Sichtbar mit „Sammlungen im Lexikon“ (Schalter collections). Bis zum 22.12.2026 in ezMerchant (Leitlinie 13).
]]

local LC = {}
ns.LexiconCollections = LC

local function G(name) return rawget(_G, name) end
local function Plain(v) if Core.IsSecret(v) then return nil end return v end
local function Lex() return Core.Lexicon end
local function Allowed() return ns.Enabled("collections") end
local HOST = "collections"          -- Seitenteil an Blizzards Sammlungsfenster (Core.Lexicon, Lex.HOSTS)

-- Name einer Herkunftsart laut Client (BATTLE_PET_SOURCE_<n>, dieselben Namen wie in Blizzards Sammlungen)
function LC.SourceName(n)
    local text = n and G("BATTLE_PET_SOURCE_" .. tostring(n))
    return type(text) == "string" and text ~= "" and text or (n and ("#" .. tostring(n)) or nil)
end

-- Namen, die der Client noch nicht kennt, über ezCores Lader nachladen und danach die Kategorie einmal neu aufbauen.
-- Je Sitzung fragt jeder Gegenstand höchstens einmal an (Review vom 22.12.2026: ohne Antwort des Servers – „failed“,
-- „timeout“ – baute sonst jeder Neuaufbau einen neuen Auftrag, im Kreis, solange die Kategorie offen ist).
-- eine Fassung in ezCore (Core.Lexicon.LoadNames, je Gegenstand einmal je Sitzung, je Kategorie ein Auftrag zur Zeit)
function LC.LoadNames(key, missing)
    local Lx = Lex()
    if not (Lx and Lx.LoadNames) then return end
    Lx.LoadNames(key, missing, { owner = ADDON, onDone = function()
        Lx.Changed(key)
        -- jetzt beim Client: offene Fundorte und Herkünfte als Nachlauf (Core.Lexicon.Zones; in Scheiben, nie im Kampf)
        local z = LC.zones and LC.zones[key]
        if z then z:Again() end
    end })
end

---------------------------------------------------------------------------
-- Herkunft (22.12.2026): „Woher?“ am Gegenstand über ezCore (Core.Sources.Brief: eigene Datenbank, Questie, Beiträge,
-- AtlasLoot, Rezepte – jede Antwort nennt ihre Quelle), je Sitzung je Gegenstand einmal gefragt; neue eigene Funde
-- leeren ezCores Zwischenspeicher (Core.Sources.BriefCached). Gefragt wird für den gewählten Eintrag (Infos); bei
-- „Gegenstände“ zusätzlich im Hintergrund für den Filter nach Fundort (Transmog.lua, nur Gegenstände beim Client).
---------------------------------------------------------------------------

-- Kurzherkunft je Gegenstand: ezCores Zwischenspeicher (Core.Sources.BriefCached, eine Stelle mit ezGear)
function LC.Brief(item)
    local Z = Core.Lexicon and Core.Lexicon.Zones
    if Z and Z.Brief then return Z.Brief(item) end            -- eine Fassung in ezCore (Leitlinie 2)
    return nil
end
-- Gegenstände, die ein Reittier lehren (Client-Tabellen, ClientData „mountItems“) → Liste
function LC.MountItems(e)
    local CD = Core.ClientData
    local data = e.spell and CD and CD.Table and CD.Table("mountItems")
    return type(data) == "table" and type(data[e.spell]) == "table" and data[e.spell] or {}
end

-- … davon die, die der Server liefert (für Herkunft und Fundort)
function LC.MountSources(e)
    local items = LC.MountItems(e)
    return Core.ServerItems and Core.ServerItems.Usable(items) or items
end

-- erste bekannte Herkunft unter den Gegenständen → brief, Gegenstand | nil
function LC.FirstBrief(items) return Core.Lexicon.Zones.FirstBrief(items) end   -- eine Fassung (LexiconZones.lua)

-- Zeilen „Herkunft: …“ für die Infos (lines: Liste { Text, Rolle }), immer mit Ort und Quelle (Leitlinie 11).
-- kindKnown: die Herkunftsart steht schon darüber (Gegenstände, laut Client) – dann fehlt nur der Fundort (Spieltest 24.12.2026).
-- taught: beim Reittier „Gelehrt von“ – der Gegenstand, von dem die Herkunft stammt, ohne Treffer alle
function LC.AddOrigin(lines, items, taught, kindKnown)
    if #(items or {}) == 0 then return end
    local S = Core.Sources
    local brief, item = LC.FirstBrief(items)
    if taught then
        local names = {}
        for _, id in ipairs(item and { item } or items) do
            local name = Core.ItemNameByID and Core.ItemNameByID(id) or nil
            if name then names[#names + 1] = name end
        end
        if #names > 0 then lines[#lines + 1] = { L.LEX_TAUGHT_BY:format(table.concat(names, ", ")), "highlight" } end
    end
    if brief and S and S.BriefText then
        lines[#lines + 1] = { L.LEX_ORIGIN:format(S.BriefText(brief, true) or "?"), "highlight" }
    else
        lines[#lines + 1] = { kindKnown and L.LEX_ORIGIN_NO_PLACE or L.LEX_ORIGIN_UNKNOWN, "hint" }
    end
end

-- „Auf Karte“: Ort der Herkunft (Core.Where.Best über Brief) | nil
-- eine Fassung in ezCore (Core.Lexicon.Zones.ItemPlace, „Auf Karte“ für alle Kategorien; SSOT Teil 2)
function LC.OriginPlace(items, name) return Core.Lexicon.Zones.ItemPlace(items, name) end

-- Filter „Besitz“: eine Fassung in ezCore (Core.Lexicon.OwnedFilter; Frage des Nutzers vom 23.12.2026: „zu den
-- reittieren warum nicht die gleichen filter?“)
function LC.OwnedFilter(opts) return Core.Lexicon.OwnedFilter(opts) end
local OWNED = { LC.OwnedFilter() }

-- Fundort und Herkunft je Eintrag (ezCores Baustein Core.Lexicon.Zones; dieselben Regeln wie bei „Gegenstände“: nie
-- beim Server, in Scheiben, nie im Kampf, Entdecker-Wissen)
local Zones = Core.Lexicon and Core.Lexicon.Zones
LC.zones = {}
local function NewZones(key, items)
    if not Zones then return nil end
    LC.zones[key] = Zones.New({ key = key, host = HOST, owner = ADDON, items = items })
    return LC.zones[key]
end

---------------------------------------------------------------------------
-- Reittiere
---------------------------------------------------------------------------

function LC.Mounts()
    local api = G("C_MountJournal")
    if not (api and type(api.GetMountIDs) == "function" and type(api.GetMountInfoByID) == "function") then return {} end
    local okIds, ids = pcall(api.GetMountIDs)
    local out = {}
    for _, id in ipairs(okIds and type(ids) == "table" and ids or {}) do
        local ok, name, spellID, icon, _, _, sourceType, _, factionSpecific, faction, hide, collected =
            pcall(api.GetMountInfoByID, id)
        name, hide = Plain(name), Plain(hide)
        if ok and type(name) == "string" and name ~= "" and not hide then
            -- Fraktion laut Client (Blizzards Journal: 0 Horde, 1 Allianz; ohne Bindung beide)
            local side = "both"
            if Plain(factionSpecific) == true then
                local f = Core.Num(Plain(faction))
                side = f == 0 and "H" or f == 1 and "A" or "both"
            end
            out[#out + 1] = { id = id, name = name, icon = Plain(icon), spell = Plain(spellID), owned = Plain(collected) == true,
                sourceType = Plain(sourceType), faction = side }
        end
    end
    Core.Lexicon.SortByName(out)
    return out
end

local function MountExtra(e)
    if e.extra ~= nil then return e.extra end
    local api = G("C_MountJournal")
    e.extra = false
    if api and type(api.GetMountInfoExtraByID) == "function" then
        local ok, display, description, source = pcall(api.GetMountInfoExtraByID, e.id)
        if ok then e.extra = { display = Plain(display), description = Plain(description), source = Plain(source) } end
    end
    return e.extra
end

function LC.MountDetail(e, detail)
    local lines = {}
    local function Add(text, role) lines[#lines + 1] = { text, role or "highlight" } end
    Add(e.owned and L.LEX_OWNED_LONG or L.LEX_MISSING_LONG, e.owned and "good" or "normal")
    local extra = MountExtra(e)
    local source = extra and type(extra.source) == "string" and extra.source ~= "" and extra.source or nil
    if source then Add(source, "highlight")
    elseif e.sourceType then Add(L.LEX_SOURCE_JOURNAL:format(LC.SourceName(e.sourceType)), "highlight") end
    local more = false
    if extra and type(extra.description) == "string" and extra.description ~= "" then
        if detail then Add(extra.description, "hint") else more = true end
    end
    -- Herkunft über den Gegenstand, der das Reittier lehrt (Client-Tabellen); der Text des Journals oben bleibt
    local items = LC.MountSources(e)
    LC.AddOrigin(lines, items, true)
    local CD = Core.ClientData
    if #items > 0 and CD and CD.SourceText then Add(Core.Lexicon.SourceLine(L.LEX_SRC_MOUNTS_TABLE, "mountItems"), "hint")
    else Add(L.LEX_SRC_MOUNTS, "hint") end
    return lines, more
end

LC.mountZones = NewZones("mounts", function(e) return LC.MountSources(e) end)
LC.toyZones = NewZones("toys", function(e) return { e.id } end)
LC.petZones = NewZones("pets", function(e) return { e.id } end)

local function FactionName(v)
    if v == "A" then return G("FACTION_ALLIANCE") or "Alliance" end
    if v == "H" then return G("FACTION_HORDE") or "Horde" end
    return L.LEX_FACTION_BOTH
end
LC.FactionName = FactionName

local MOUNT_FILTERS = {
    OWNED[1],
    -- Fraktion laut Client (nur bei Reittieren gebunden)
    { key = "faction", all = L.LEX_ALL_FACTIONS,
        -- nur vorhandene Werte (Reittiere der anderen Fraktion blendet der Client aus – Review)
        values = function(entries)
            local seen, out = {}, {}
            for _, e in ipairs(entries or {}) do if e.faction then seen[e.faction] = true end end
            for _, v in ipairs({ "A", "H", "both" }) do if seen[v] then out[#out + 1] = { v, FactionName(v) } end end
            return out
        end,
        match = function(e, v) return e.faction == v end },
    { key = "source", all = L.LEX_ALL_SOURCES,
        values = function(entries)
            local set, out = {}, {}
            for _, e in ipairs(entries) do
                if e.sourceType and not set[e.sourceType] then set[e.sourceType] = true out[#out + 1] = { e.sourceType, LC.SourceName(e.sourceType) } end
            end
            table.sort(out, function(a, b) return a[2] < b[2] end)
            return out
        end,
        match = function(e, v) return e.sourceType == v end },
    LC.mountZones and LC.mountZones.zoneFilter or nil,
}
-- Spielzeuge und Haustiere: der Client nennt keine Herkunftsart – Herkunft und Fundort laut Core.Sources
local TOY_FILTERS = { OWNED[1], LC.toyZones and LC.toyZones.originFilter or nil, LC.toyZones and LC.toyZones.zoneFilter or nil }
local PET_FILTERS = { OWNED[1], LC.petZones and LC.petZones.originFilter or nil, LC.petZones and LC.petZones.zoneFilter or nil }

---------------------------------------------------------------------------
-- Spielzeuge
---------------------------------------------------------------------------

LC.toyNote = nil      -- Hinweis, wenn Blizzards Filter im Spielzeugkasten weniger zeigen

-- Alle Spielzeuge laut Client-Tabelle Toy (ezCore, ClientData „toys“; 22.12.2026) – unabhängig von Blizzards Filtern im
-- Spielzeugkasten; ohne die Tabelle wie bisher Blizzards gefilterte Liste (C_ToyBox, dann mit Hinweis).
function LC.Toys()
    local api = G("C_ToyBox")
    local CD = Core.ClientData
    local data = CD and CD.Table and CD.Table("toys")
    local out = {}
    LC.toyNote = nil
    if type(data) == "table" and next(data) then
        local missing = {}
        for item, row in pairs(data) do
            -- Modell laut Client-Tabellen (23.12.2026): { Toy.ID, Kreatur, Art } – Art 1 beschwört, 2 verwandelt;
            -- 3: es erzeugt einen tragbaren Gegenstand (24.12.2026, Ironforge-Luftgewehr), an dir gezeigt
            local npc, look = type(row) == "table" and Core.Num(row[2]) or nil, type(row) == "table" and Core.Num(row[3]) or nil
            local made
            if look == 3 then npc, made = nil, npc end
            local name, icon
            if api and type(api.GetToyInfo) == "function" then
                local ok, _, n, ic = pcall(api.GetToyInfo, item)
                if ok then name, icon = Plain(n), Plain(ic) end
            end
            if type(name) ~= "string" or name == "" then name = Core.ItemNameByID and Core.ItemNameByID(item, true) or nil end
            if type(name) ~= "string" or name == "" then name = nil missing[#missing + 1] = item end
            local has = Plain(Core.Call(G("PlayerHasToy"), item))
            out[#out + 1] = { id = item, name = Core.Lexicon.NameOr(name, item), named = name ~= nil,
                icon = icon or (Core.ItemIcon and Core.ItemIcon(item)) or nil, owned = has == true, npc = npc, look = look, made = made }
        end
        LC.LoadNames("toys", missing)
        return Core.Lexicon.SortByName(out)
    end
    if not (api and type(api.GetNumFilteredToys) == "function" and type(api.GetToyFromIndex) == "function") then return {} end
    local okN, n = pcall(api.GetNumFilteredToys)
    n = okN and Core.Num(Plain(n)) or 0
    for i = 1, n do
        local ok, item = pcall(api.GetToyFromIndex, i)
        item = ok and Core.Num(Plain(item)) or nil
        if item and item > 0 then
            local okInfo, _, name, icon = pcall(api.GetToyInfo, item)
            name = okInfo and Plain(name) or nil
            if type(name) ~= "string" or name == "" then name = Core.Lexicon.NameOr(Core.ItemNameByID and Core.ItemNameByID(item), item) end
            local has = Core.Call(G("PlayerHasToy"), item)
            out[#out + 1] = { id = item, name = name, icon = okInfo and Plain(icon) or nil, owned = Plain(has) == true, named = true }
        end
    end
    local okTotal, total = pcall(api.GetNumTotalDisplayedToys or function() return n end)
    total = okTotal and Core.Num(Plain(total)) or n
    LC.toyNote = (total and total > n) and L.LEX_TOY_FILTERED:format(n, total) or nil
    Core.Lexicon.SortByName(out)
    return out
end

function LC.ToyDetail(e)
    local CD = Core.ClientData
    local fromTable = CD and CD.Table and type(CD.Table("toys")) == "table" and next(CD.Table("toys")) ~= nil
    local src = fromTable and Core.Lexicon.SourceLine(L.LEX_SRC_TOYS_TABLE, "toys") or L.LEX_SRC_TOYS
    local lines = { { e.owned and L.LEX_OWNED_LONG or L.LEX_MISSING_LONG, e.owned and "good" or "normal" } }
    LC.AddOrigin(lines, { e.id })
    -- Modell: was das Spielzeug beschwört bzw. in was es verwandelt (Nutzer: „spielzeuge sollte das beschworen 3d modell
    -- zeigen wenn möglich“); ohne Kreatur in den Client-Tabellen das Symbol, darunter der Grund (noModel)
    if e.npc then lines[#lines + 1] = { e.look == 2 and L.LEX_TOY_MODEL_TRANSFORM or L.LEX_TOY_MODEL_SUMMON, "hint" }
    elseif e.made then lines[#lines + 1] = { L.LEX_TOY_MODEL_ITEM, "hint" } end
    lines[#lines + 1] = { src, "hint" }
    return lines, false
end

function LC.ToyTip(e, tooltip)
    if type(tooltip.SetToyByItemID) == "function" then
        tooltip:SetToyByItemID(e.id)
    else
        Core.Lexicon.ItemTip(tooltip, e.id, e.name)
    end
end

---------------------------------------------------------------------------
-- Haustiere (Gegenstände mit Beschwörungszauber, Client-Tabellen)
---------------------------------------------------------------------------

-- gelernt? zuerst der Beschwörungszauber (Core.KnowsSpell), sonst „Bereits bekannt“ aus dem Tooltip des Servers
-- (Core.Knowledge, belegt für Bauplan-Begleiter); keine Antwort → nil („unbekannt“, nie „fehlt“ ohne Grundlage)
function LC.PetKnown(item, spell)
    local known = Core.KnowsSpell and Core.KnowsSpell(spell)
    if known == true then return true, "spell" end
    local K = Core.Knowledge
    local facts = K and K.Get and K.Get(item)
    if type(facts) == "table" and facts.known ~= nil then return facts.known == true, "tooltip" end
    if known == false then return false, "spell" end
    return nil
end

function LC.Pets()
    local CD = Core.ClientData
    local data = CD and CD.Table and CD.Table("petItems")
    local out, missing = {}, {}
    for item, row in pairs(type(data) == "table" and data or {}) do
        local spell, creature = row[1], row[2]
        local name = Core.ItemNameByID and Core.ItemNameByID(item, true) or nil
        if type(name) ~= "string" or name == "" then name = nil missing[#missing + 1] = item end
        local owned, how = LC.PetKnown(item, spell)
        out[#out + 1] = { id = item, name = Core.Lexicon.NameOr(name, item), named = name ~= nil,
            icon = Core.ItemIcon and Core.ItemIcon(item) or nil, spell = spell, npc = creature, owned = owned, knownBy = how }
    end
    LC.LoadNames("pets", missing)
    return Core.Lexicon.SortByName(out)          -- ohne Namen ans Ende, dort nach Nummer
end

function LC.PetDetail(e)
    local state
    if e.owned == true then state = { e.knownBy == "tooltip" and L.LEX_PET_KNOWN_TIP or L.LEX_PET_KNOWN, "good" }
    elseif e.owned == false then state = { L.LEX_PET_UNKNOWN, "normal" }
    else state = { L.LEX_PET_UNCLEAR, "hint" } end
    local lines = { state }
    LC.AddOrigin(lines, { e.id })
    lines[#lines + 1] = { Core.Lexicon.SourceLine(L.LEX_SRC_PETS, "petItems"), "hint" }
    return lines, false
end

function LC.PetTip(e, tooltip) Core.Lexicon.ItemTip(tooltip, e.id, e.name) end

function LC.MountTip(e, tooltip)
    if e.spell and type(tooltip.SetSpellByID) == "function" then tooltip:SetSpellByID(e.spell) else Core.TipTitle(tooltip, e.name) end
end

---------------------------------------------------------------------------
-- Anmelden
---------------------------------------------------------------------------

local function Owned(e) return Core.Lexicon.OwnedMark(e) end

function LC.Register()
    local Lx = Lex()
    if not (Lx and Lx.Add) then return false end
    Lx.Add("mounts", { owner = ADDON, order = 20, host = HOST, title = L.LEX_CAT_MOUNTS, icon = "Interface\\Icons\\Ability_Mount_RidingHorse",
        allowed = Allowed, entries = LC.Mounts, items = LC.MountItems, filters = MOUNT_FILTERS, marks = Owned, detail = LC.MountDetail,
        onRender = LC.mountZones and LC.mountZones.OnRender or nil,
        model = function(e)
            local extra = MountExtra(e)
            if extra and extra.display then return { display = extra.display } end
            return { icon = e.icon }
        end,
        noModel = function(e)
            local extra = MountExtra(e)
            return not (extra and extra.display) and L.LEX_MOUNT_NO_MODEL or nil
        end,
        tip = LC.MountTip, place = function(e) return LC.OriginPlace(LC.MountSources(e), e.name) end })
    Lx.Add("toys", { owner = ADDON, order = 30, host = HOST, title = L.LEX_CAT_TOYS, icon = "Interface\\Icons\\INV_Misc_Toy_10",
        allowed = Allowed, entries = LC.Toys, items = function(e) return { e.id } end, filters = TOY_FILTERS, marks = Owned, detail = LC.ToyDetail,
        onRender = LC.toyZones and LC.toyZones.OnRender or nil,
        model = function(e)
            if e.npc then return { creature = e.npc } end
            return e.made and { item = e.made } or { icon = e.icon }
        end, tip = LC.ToyTip,
        noModel = function(e) return not (e.npc or e.made) and L.LEX_TOY_MODEL_NONE or nil end,
        place = function(e) return LC.OriginPlace({ e.id }, e.name) end,
        status = function() return LC.toyNote or "" end })
    Lx.Add("pets", { owner = ADDON, order = 40, host = HOST, title = L.LEX_CAT_PETS, icon = "Interface\\Icons\\INV_Box_PetCarrier_01",
        allowed = Allowed, entries = LC.Pets, items = function(e) return { e.id } end, filters = PET_FILTERS, marks = Owned, detail = LC.PetDetail, tip = LC.PetTip,
        onRender = LC.petZones and LC.petZones.OnRender or nil,
        model = function(e) return { creature = e.npc } end, place = function(e) return LC.OriginPlace({ e.id }, e.name) end })
    return true
end

ns.OnReady(LC.Register)
ns.OnSettingChanged(function(key) if key == "collections" and Lex() then Lex().Update() end end)
local function Changed(key) return function() if Lex() then Lex().Changed(key) end end end
Core.RegisterEvent(ADDON, "NEW_MOUNT_ADDED", Changed("mounts"))
-- ezCores Kurzherkunft neu (Funde, Questie, AtlasLoot, Entdecker-Schalter): Infos neu zeichnen
Core.Listen("SOURCES_BRIEFS_RESET", function() if Lex() and Lex().Refresh then Lex().Refresh() end end, ADDON)
Core.RegisterEvent(ADDON, "NEW_TOY_ADDED", Changed("toys"))
Core.RegisterEvent(ADDON, "TOYS_UPDATED", Changed("toys"))
-- Haustiere: gelernt ändert sich mit dem Zauberbuch (wie ezCore/Wissen/Knowledge.lua, K.LEARN_EVENTS)
for _, ev in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "COMPANION_LEARNED", "NEW_PET_ADDED" }) do
    Core.RegisterEvent(ADDON, ev, Changed("pets"))
end
