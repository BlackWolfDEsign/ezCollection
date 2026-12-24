local ADDON, ns = ...
local Core = ezCore
local L = ns.L

--[[
    Lexikon „Gegenstände“ (Transmog, 23.12.2026; Plan in docs/roadmap/lexikon.md, Abschnitt 6). Wunsch des Nutzers,
    wörtlich: „JA aber nicht überall verteilt sondern an der passenden stelle also max. 2-3“; Entscheidungen „2 Zugänge
    (Empfohlen)“, „alle klassen alle 19051 --> filter & fundort --> default eigene klasse“ und „Ja, laden (Empfohlen)“
    (ROADMAP-Index). Forevers Sammlungsfenster zeigt im Reiter „Vorlagen“ nur gesammelte Aussehen
    (Blizzard_Collections/Camelot/Blizzard_Wardrobe.lua: SetUncollectedShown(false)) – hier stehen alle.

    Einträge: je Aussehen einer (gleiches Aussehen = gleiche ItemAppearanceID laut Client-Tabelle
    ItemModifiedAppearance, ezCore ClientData „transmog“), mit allen Gegenständen dieses Aussehens. Gezeigt wird der
    kleinste Gegenstand, den der Server liefert (TM.Shown); Name nennt der Client (nachgeladen nur für die Zeilen, die gerade zu sehen sind –
    so fragt das Lexikon den Server nicht nach tausenden Namen auf einmal).
      Besitz      laut Client (C_TransmogCollection.PlayerHasTransmog je Gegenstand des Aussehens)
      Herkunft    Art laut Client (TransmogSourceTypeEnum, Blizzards Namen TRANSMOG_SOURCE_<n>), dazu für den gewählten
                  Eintrag die Herkunft am Gegenstand (Core.Sources.Brief: eigene Datenbank, Questie, Beiträge, AtlasLoot)
      Fundort     „Auf Karte“ über diese Herkunft
      Modell      an dir über Blizzards DressUpModel:TryOn (Rahmen, model(e).item)
    Filter: Platz, Klasse (ab Werk deine; tragbar laut Waffen- und Rüstungsfertigkeiten, Core.Proficiency, und
    Klassen-Maske des Gegenstands), Herkunftsart, Besitz. Zweiter Zugang: Knopf „Noch nicht gesammelt“ in Blizzards
    Reiter „Vorlagen“ (öffnet die Kategorie auf dem dort gewählten Platz).
]]

local TM = {}
ns.Transmog = TM
TM.KEY = "transmog"
local HOST = "collections"

local function G(name) return rawget(_G, name) end
local function Plain(v) if Core.IsSecret(v) then return nil end return v end
local function Lex() return Core.Lexicon end
local function Allowed() return ns.Enabled("collections") end

-- Plätze wie in Blizzards „Vorlagen“ (Inventarplatz) » Gegenstandsarten (Enum.InventoryType), Name aus Blizzards
-- Texten (INVTYPE_*); Waffen bleiben zusammen
TM.SLOTS = {
    { 1, "INVTYPE_HEAD", { 1 } }, { 3, "INVTYPE_SHOULDER", { 3 } }, { 15, "INVTYPE_CLOAK", { 16 } },
    { 5, "INVTYPE_CHEST", { 5, 20 } }, { 4, "INVTYPE_BODY", { 4 } }, { 19, "INVTYPE_TABARD", { 19 } },
    { 9, "INVTYPE_WRIST", { 9 } }, { 10, "INVTYPE_HAND", { 10 } }, { 6, "INVTYPE_WAIST", { 6 } },
    { 7, "INVTYPE_LEGS", { 7 } }, { 8, "INVTYPE_FEET", { 8 } },
    { 16, "INVTYPE_WEAPONMAINHAND", { 13, 17, 21 } }, { 17, "INVTYPE_WEAPONOFFHAND", { 14, 22, 23 } },
    { 18, "INVTYPE_RANGED", { 15, 25, 26 } },
}
TM.SLOT_OF = {}
for _, s in ipairs(TM.SLOTS) do for _, inv in ipairs(s[3]) do TM.SLOT_OF[inv] = s[1] end end
-- Plätze je Gegenstandsart: Einhandwaffen (13) passen in beide Hände – wie bei Blizzard auch unter der Schildhand (Review)
function TM.SlotsOf(inv)
    local main = TM.SLOT_OF[inv]
    if inv == 13 then return { [16] = true, [17] = true }, main end
    return main and { [main] = true } or {}, main
end
-- nie sammelbar laut Client (Enum.TransmogSource 6 CantCollect, 9 NotValidForTransmog; Review vom 23.12.2026)
TM.NOT_COLLECTABLE = { [6] = true, [9] = true }
function TM.SlotName(slot)
    for _, s in ipairs(TM.SLOTS) do
        if s[1] == slot then
            local text = G(s[2])
            return type(text) == "string" and text ~= "" and text or s[2]
        end
    end
    return "#" .. tostring(slot)
end

-- Name einer Herkunftsart laut Client (Blizzards TRANSMOG_SOURCE_<n>, wie im Filter der Sammlungen)
function TM.SourceName(n)
    local text = n and G("TRANSMOG_SOURCE_" .. tostring(n))
    return type(text) == "string" and text ~= "" and text or (n and n > 0 and ("#" .. tostring(n))) or L.LEX_TM_SRC_NONE
end

-- "Aussehen:Herkunft:Platz:Klasse:Unterklasse:Qualität:Klassen-Maske" (ClientData „transmog“) → Felder
function TM.Parse(row)
    if type(row) ~= "string" then return nil end
    local f = {}
    for part in row:gmatch("[^:]+") do f[#f + 1] = tonumber(part) or 0 end
    return { app = f[1] or 0, src = f[2] or 0, inv = f[3] or 0, class = f[4] or 0, sub = f[5] or 0, quality = f[6] or 0,
        allow = f[7] or 0 }
end

-- Klassen (Kürzel) in Blizzards Reihenfolge mit Klassen-ID (einmal gelesen; der Filter fragt je Eintrag)
function TM.Classes()
    if TM.classList and #TM.classList > 0 then return TM.classList end
    local out = {}
    for id = 1, 13 do
        local info = Core.Call(G("C_CreatureInfo") and G("C_CreatureInfo").GetClassInfo, id)
        if type(info) == "table" and info.classFile then out[#out + 1] = { file = info.classFile, id = id, name = info.className } end
    end
    TM.classList = out
    TM.classID = {}
    for _, c in ipairs(out) do TM.classID[c.file] = c.id end
    return out
end

-- Fertigkeiten je Klasse und Unterklasse laut Client (Core.Proficiency.ClassLevels), einmal je Paar gelesen (Review:
-- sonst rund 78 000 Aufrufe je Zählung der Filter) → Tabelle | false (keine Fertigkeit nötig)
TM.levels = {}
local function Levels(class, sub)
    local key = (class or 0) * 1000 + (sub or 0)
    local v = TM.levels[key]
    if v == nil then
        local P = Core.Proficiency
        v = P and P.ClassLevels and P.ClassLevels(class, sub) or false
        TM.levels[key] = v
    end
    return v
end

-- kann die Klasse (Kürzel, Klassen-ID) einen Gegenstand dieser Art tragen? Klassen-Maske und Fertigkeit laut Client
local function WearOne(f, classFile, classID)
    if (f.allow or 0) ~= 0 and classID and bit.band(f.allow, bit.lshift(1, classID - 1)) == 0 then return false end
    local levels = Levels(f.class, f.sub)
    if not levels then return true end                    -- keine Fertigkeit nötig (Umhang, Hemd, Wappenrock …)
    return levels[classFile] ~= nil
end
-- … das Aussehen: irgendein Gegenstand davon (e.kinds, verschiedene Arten; Review vom 23.12.2026), gemerkt je Klasse
function TM.Wearable(e, classFile, classID)
    if not (e and classFile) then return true end
    e.wear = e.wear or {}
    local memo = e.wear[classFile]
    if memo ~= nil then return memo end
    local ok = false
    for _, f in ipairs(e.kinds or { e }) do if WearOne(f, classFile, classID) then ok = true break end end
    if classID then e.wear[classFile] = ok end        -- ohne Klassen-ID (Maske übergangen) nicht merken (zweites Review)
    return ok
end

-- im Besitz: irgendein Gegenstand des Aussehens laut Client → true | false | nil (der Client antwortet nicht)
function TM.Owned(items)
    local api = G("C_TransmogCollection")
    local fn = api and api.PlayerHasTransmog
    if type(fn) ~= "function" then return nil end
    for _, item in ipairs(items) do
        local ok, has = pcall(fn, item)
        if ok and Plain(has) == true then return true end
    end
    return false
end

-- Besitz eines Aussehens neu (nach TRANSMOG_COLLECTION_UPDATED; nie sammelbare: nil)
-- sammelbar, sobald irgendein Gegenstand des Aussehens es ist; Besitz über diese (zweites Review vom 23.12.2026)
local function SetOwned(e)
    local list = e.collectItems or e.items
    if #list == 0 then e.owned, e.collectable = nil, false return end
    e.owned = TM.Owned(list)
    -- sammelbar nur über einen abgelehnten Gegenstand: nicht sammelbar, außer du hast es schon
    e.collectable = e.canCollect ~= false or e.owned == true
    if not e.collectable then e.owned = nil end
end

-- Gegenstände, nach denen sich ein Aussehen richtet: nur, was der Server liefert (Core.ServerItems.Usable; 24.12.2026)
local function Usable(items) return Core.ServerItems and Core.ServerItems.Usable(items) or items end
function TM.Shown(items) return Usable(items)[1] end          -- gezeigt: der kleinste davon

-- Felder eines Aussehens aus seinen Gegenständen (e.items, aufsteigend; data: ClientData „transmog“). Platz, Art, Klasse und
-- Herkunft nur aus den gelieferten (e.use; Review vom 24.12.2026: sonst galt ein Aussehen als tragbar, weil ein
-- abgelehnter Gegenstand es wäre); Besitz über alle – was du hast, hast du
function TM.Fill(e, data)
    e.use = Usable(e.items)
    e.id = e.use[1]
    local first = TM.Parse(data[e.id])
    e.src, e.inv, e.class, e.sub, e.allow = first.src, first.inv, first.class, first.sub, first.allow
    e.quality = first.quality
    e.kinds, e.collectItems, e.wear = {}, {}, nil
    local seen, slots, can = {}, {}, false
    for _, item in ipairs(e.use) do
        local f = TM.Parse(data[item])
        local key = f.class .. ":" .. f.sub .. ":" .. f.allow
        if not seen[key] then seen[key] = true e.kinds[#e.kinds + 1] = { class = f.class, sub = f.sub, allow = f.allow } end
        for s in pairs((TM.SlotsOf(f.inv))) do slots[s] = true end
        if e.src == 0 and f.src > 0 then e.src = f.src end
        if not TM.NOT_COLLECTABLE[f.src] then can = true end
    end
    for _, item in ipairs(e.items) do
        if not TM.NOT_COLLECTABLE[TM.Parse(data[item]).src] then e.collectItems[#e.collectItems + 1] = item end
    end
    e.canCollect = can
    e.slots = slots
    e.slot = select(2, TM.SlotsOf(e.inv))
    local name = Core.ItemNameCached and Core.ItemNameCached(e.id) or nil   -- nie beim Server (Review)
    e.named = name ~= nil
    e.name = Core.Lexicon.NameOr(name, e.id)
    e.icon = Core.ItemIcon and Core.ItemIcon(e.id) or nil
    SetOwned(e)
    Core.Lexicon.MoveFavorite(TM.KEY, e.items, e.id)
end

-- gesammelt, während das Lexikon zu war oder eine andere Kategorie zeigte: jetzt nachrechnen → true, wenn nötig gewesen.
-- Auch bei jedem Zeichnen (TM.OnRender): Core.Lexicon.Entries merkt sich die Liste und fragt TM.Entries nicht noch einmal
function TM.CatchUp()
    if not (TM.cache and TM.ownedDirty) then return false end
    TM.ownedDirty = false
    for _, e in ipairs(TM.cache) do SetOwned(e) end
    return true
end

-- der Server liefert einen bisher abgelehnten Gegenstand doch: sein Aussehen neu ausfüllen → Eintrag | nil
function TM.Delivered(item)
    local CD = Core.ClientData
    local data = TM.cache and CD and CD.Table and CD.Table("transmog")
    local f = type(data) == "table" and TM.Parse(data[item])
    if not f then return nil end
    for _, e in ipairs(TM.cache) do
        if e.app == f.app then
            TM.Fill(e, data)
            TM.zones:Again({ e })
            return e
        end
    end
end

-- alle Aussehen (einmal gebaut; danach ändert sich nur der Besitz – TM.UpdateOwned; Review vom 23.12.2026)
function TM.Entries()
    if TM.cache then
        TM.StartZones()
        TM.CatchUp()
        return TM.cache
    end
    local CD = Core.ClientData
    local data = CD and CD.Table and CD.Table("transmog")
    local byApp, out = {}, {}
    for item, row in pairs(type(data) == "table" and data or {}) do
        local f = TM.Parse(row)
        if f and f.app > 0 then
            local e = byApp[f.app]
            if not e then
                e = { app = f.app, items = {} }
                byApp[f.app] = e
                out[#out + 1] = e
            end
            e.items[#e.items + 1] = item
        end
    end
    for _, e in ipairs(out) do
        table.sort(e.items)
        TM.Fill(e, data)
    end
    table.sort(out, function(a, b)
        if (a.slot or 99) ~= (b.slot or 99) then return (a.slot or 99) < (b.slot or 99) end
        return a.id < b.id
    end)
    TM.cache = out
    TM.StartZones()
    return out
end

-- Besitz aller Aussehen neu (gebündelt, nie im Kampf) und neu zeichnen – statt alles neu zu bauen
function TM.UpdateOwned()
    if not TM.cache then return end
    -- Lexikon nicht auf „Gegenstände“: nur merken, gerechnet wird beim nächsten Zeigen (zweites Review)
    local Lx0 = Lex()
    if not (Lx0 and Lx0.Current and Lx0.Current() == TM.KEY) then TM.ownedDirty = true return end
    if Core.InCombat and Core.InCombat() then
        if ns.AfterCombat then ns.AfterCombat(TM.UpdateOwned, "transmogOwned") end
        return
    end
    for _, e in ipairs(TM.cache) do SetOwned(e) end
    if Lex() then Lex().Recount(TM.KEY) end
end

-- Namen nur für die Zeilen, die zu sehen sind, nachladen – gebündelt, je Gegenstand einmal je Sitzung (eine Fassung in
-- ezCore, Core.Lexicon.LoadNames); die Einträge bekommen ihren Namen an Ort und Stelle (kein Neubau der 8 616)
TM.waiting = {}          -- [Gegenstand] = { [Eintrag] = true }, nur solange der Name angefragt ist
function TM.WantName(e)
    if e.named then return end
    local Lx = Lex()
    if not (Lx and Lx.LoadNames) then return end
    -- schon angefragt und fertig (auch ohne Antwort des Servers): nichts mehr merken (Review vom 23.12.2026)
    if Lx.NameTried(e.id) and not TM.waiting[e.id] then return end
    local w = TM.waiting[e.id] or {}
    TM.waiting[e.id] = w
    w[e] = true
    Lx.LoadNames(TM.KEY, { e.id }, { owner = ADDON, bundle = 0.2, onItem = function(id, ok)
        if not ok then return end
        for x in pairs(TM.waiting[id] or {}) do
            local name = Core.ItemNameCached and Core.ItemNameCached(id) or nil
            if type(name) == "string" and name ~= "" then x.name, x.named = name, true end
            x.icon = Core.ItemIcon and Core.ItemIcon(id) or x.icon
        end
    end, onDone = function(ids)
        local list = {}
        for _, id in ipairs(ids) do
            for x in pairs(TM.waiting[id] or {}) do list[#list + 1] = x end
            TM.waiting[id] = nil
        end
        -- jetzt beim Client: auch das Gebiet dieser Zeilen (TM.ZoneFor fragt nur Gegenstände aus dem Zwischenspeicher)
        if TM.cache then TM.zones:Again(list) end
        Lx.Recount(TM.KEY)                -- Zählungen der Suche mit den neuen Namen
    end })
end

function TM.Row(e)
    TM.WantName(e)
    local Q = G("ITEM_QUALITY_COLORS")
    local color = type(Q) == "table" and Q[e.quality] and Q[e.quality].hex or nil
    local text = e.name or Core.Lexicon.NameOr(nil, e.id)
    if color and e.named then text = color .. text .. "|r" end
    return text
end

function TM.Marks(e) return Core.Lexicon.OwnedMark(e) end

function TM.Detail(e)
    local lines = {}
    lines[#lines + 1] = { TM.SlotName(e.slot), "highlight" }
    if e.collectable == false then lines[#lines + 1] = { L.LEX_TM_NOT_COLLECTABLE, "hint" }
    elseif e.owned == true then lines[#lines + 1] = { L.LEX_TM_OWNED, "good" }
    elseif e.owned == false then lines[#lines + 1] = { L.LEX_TM_MISSING, "normal" }
    else lines[#lines + 1] = { L.LEX_TM_OWNED_UNKNOWN, "hint" } end
    lines[#lines + 1] = { L.LEX_TM_SOURCE_KIND:format(TM.SourceName(e.src)), "highlight" }
    if #e.use > 1 then lines[#lines + 1] = { L.LEX_TM_SHARED:format(#e.use), "hint" } end
    local LC = ns.LexiconCollections
    if LC and LC.AddOrigin then LC.AddOrigin(lines, e.use, nil, (e.src or 0) > 0) end
    lines[#lines + 1] = { Core.Lexicon.SourceLine(L.LEX_TM_SRC, "transmog"), "hint" }
    return lines, false
end

function TM.Tip(e, tooltip) Core.Lexicon.ItemTip(tooltip, e.id, e.name) end

function TM.Place(e)
    local LC = ns.LexiconCollections
    return LC and LC.OriginPlace and LC.OriginPlace(e.use, e.name) or nil
end

local function PlayerClass()
    local file = Core.PlayerClass and Core.PlayerClass() or nil
    TM.Classes()
    return file, TM.classID and TM.classID[file]
end

---------------------------------------------------------------------------
-- Fundort (Gebiet) je Aussehen: ezCores Baustein Core.Lexicon.Zones (seit 23.12.2026 für alle Kategorien, Leitlinie 2;
-- Entscheidungen „filter & fundort“ und „Nur Vorhandene (Empfohlen)“). Die Funktionen hier bleiben als Weiterleitung
-- (Leitlinie 8: beim Zusammenlegen bleibt jede Funktion erhalten).
---------------------------------------------------------------------------
TM.zones = Core.Lexicon.Zones.New({ key = TM.KEY, host = HOST, owner = ADDON,
    items = function(e) return e.use or e.items end, list = function() return TM.cache or {} end })
TM.Cached = Core.Lexicon.Zones.Cached
TM.ZoneOfBrief = Core.Lexicon.Zones.OfBrief
function TM.ZoneFor(e, over) return TM.zones:For(e, over) end
function TM.ZoneStep() return TM.zones:Step() end
function TM.StartZones() return TM.zones:Start() end
function TM.OnRender()
    if TM.CatchUp() then Lex().ForgetFacets(TM.KEY) end
    TM.zones.OnRender()
end
function TM.ResetZones() return TM.zones:Reset() end
function TM.ZoneName(key) return TM.zones:Name(key) end
function TM.StopZones() return TM.zones:Stop() end
function TM.ExplorerChanged() return TM.zones:Explorer() end

TM.FILTERS = {
    { key = "slot", all = L.LEX_TM_ALL_SLOTS, main = true, scroll = true,
        values = function()
            local out = {}
            for _, s in ipairs(TM.SLOTS) do out[#out + 1] = { s[1], TM.SlotName(s[1]) } end
            return out
        end,
        match = function(e, v) return (e.slots or {})[v] == true or e.slot == v end },
    { key = "class", all = L.LEX_TM_ALL_CLASSES, main = true, scroll = true,
        default = function() return (PlayerClass()) end,
        values = function()
            local out = {}
            for _, c in ipairs(TM.Classes()) do out[#out + 1] = { c.file, c.name or c.file } end
            return out
        end,
        match = function(e, v)
            TM.Classes()
            return TM.Wearable(e, v, TM.classID and TM.classID[v])
        end },
    { key = "source", all = L.LEX_TM_ALL_SOURCES, scroll = true,
        values = function()
            local out = {}
            for n = 0, 10 do out[#out + 1] = { n, TM.SourceName(n) } end
            return out
        end,
        match = function(e, v) return e.src == v end },
    TM.zones.zoneFilter,
    -- „fehlt“ nur, was man sammeln kann (Herkunftsart 6 und 9 sind nie sammelbar); gemeinsame Fassung in LexiconCollections
    ns.LexiconCollections.OwnedFilter({ collectable = function(e) return e.collectable end }),
}

TM.SORTS = {
    { key = "slot", text = L.LEX_TM_SORT_SLOT, less = function(a, b)
        if (a.slot or 99) ~= (b.slot or 99) then return (a.slot or 99) < (b.slot or 99) end
        return a.id < b.id
    end },
    { key = "quality", text = L.LEX_TM_SORT_QUALITY, less = function(a, b)
        if a.quality ~= b.quality then return a.quality > b.quality end
        return a.id < b.id
    end },
    { key = "name", text = L.LEX_TM_SORT_NAME, less = function(a, b)
        if a.named ~= b.named then return a.named end
        if a.name ~= b.name then return tostring(a.name) < tostring(b.name) end
        return a.id < b.id
    end },
}

function TM.Register()
    local Lx = Lex()
    if not (Lx and Lx.Add) then return false end
    return Lx.Add(TM.KEY, { owner = ADDON, order = 25, host = HOST, title = L.LEX_CAT_TRANSMOG, onRender = TM.OnRender,
        icon = "Interface\\Icons\\INV_Chest_Cloth_17", allowed = Allowed, entries = TM.Entries,
        items = function(e) return e.items end, filters = TM.FILTERS,
        sorts = TM.SORTS, row = TM.Row, marks = TM.Marks, detail = TM.Detail, tip = TM.Tip, place = TM.Place,
        modelRule = false,                        -- Anprobe an dir: Einträge ohne sind nicht bekannt, kein Haken „ohne Modell“
        model = function(e) return { item = e.id } end })
end

---------------------------------------------------------------------------
-- Zweiter Zugang: Knopf in Blizzards Reiter „Vorlagen“ (Kind von Blizzards ItemsCollectionFrame, Blizzards Vorlage
-- UIPanelButtonTemplate, links neben Blizzards Suche; geht mit dem Reiter auf und zu)
---------------------------------------------------------------------------

-- gewählter Platz in Blizzards „Vorlagen“ (transmogLocation:GetSlotID) → Inventarplatz | nil
function TM.ActiveSlot()
    local wf = G("WardrobeCollectionFrame")
    local items = wf and Core.Peek(wf, "ItemsCollectionFrame")
    local loc = type(items) == "table" and Core.Peek(items, "transmogLocation") or nil
    if type(loc) ~= "table" or type(loc.GetSlotID) ~= "function" then return nil end
    local ok, slot = pcall(loc.GetSlotID, loc)
    return ok and Plain(slot) or nil
end

function TM.OpenMissing()
    local Lx = Lex()
    if not Lx then return false end
    local slot = TM.ActiveSlot()
    if slot and TM.SLOT_OF then
        local known = false
        for _, s in ipairs(TM.SLOTS) do if s[1] == slot then known = true end end
        if not known then slot = nil end
    end
    Lx.SetFilter(TM.KEY, "slot", slot)
    Lx.SetFilter(TM.KEY, "owned", "no")
    return Lx.Open(TM.KEY)
end

function TM.BuildButton()
    local wf = G("WardrobeCollectionFrame")
    local items = wf and Core.Peek(wf, "ItemsCollectionFrame")
    local search = wf and Core.Peek(wf, "SearchBox")
    if TM.button or type(items) ~= "table" or type(search) ~= "table" then return TM.button end
    local b = CreateFrame("Button", nil, items, "UIPanelButtonTemplate")
    b:SetText(L.LEX_TM_BUTTON)
    b:SetSize(math.max(120, (b:GetFontString() and b:GetFontString():GetStringWidth() or 100) + 24), 22)
    b:SetPoint("RIGHT", search, "LEFT", -12, 0)
    b:SetScript("OnClick", function()
        Core.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        TM.OpenMissing()
    end)
    b:SetScript("OnEnter", Core.TipScript(L.LEX_TM_BUTTON, L.LEX_TM_BUTTON_TIP))
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetShown(Allowed())
    TM.button = b
    return b
end

ns.OnReady(function()
    TM.Register()
    if Core.WhenAddOnLoaded then Core.WhenAddOnLoaded("Blizzard_Collections", function() TM.BuildButton() end, ADDON) end
end)
ns.OnSettingChanged(function(key) if key == "collections" and TM.button then TM.button:SetShown(Allowed()) end end)
Core.Listen("SERVER_ITEMS_CHANGED", function(item) TM.Delivered(item) end, ADDON)
-- gesammelt: nur den Besitz neu, gebündelt (eine Sekunde), nie die 8 616 Einträge neu bauen (Review vom 23.12.2026)
Core.RegisterEvent(ADDON, "TRANSMOG_COLLECTION_UPDATED", function()
    if TM.ownedSoon then return end
    TM.ownedSoon = true
    local timer = G("C_Timer")
    local function Run() TM.ownedSoon = false Core.Try(ADDON, "Transmog Besitz", TM.UpdateOwned) end
    if timer and timer.After then timer.After(1, Run) else Run() end
end)
