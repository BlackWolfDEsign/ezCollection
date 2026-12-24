local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Zähm-Empfehlung für Jäger (21.12.2026; Freigabe des Nutzers „ja setze voll um --> gerne mit einfachen pfeil für das
    leichte erkennen des wertes eines wildtiers (natürlich nur für jäger)“, Wortlaut im ROADMAP-Index). Wissen und
    Bewertung stehen in ezCore (Core.Tame, Wissen/Tame.lua); hier nur die Anzeige:

      * Tooltip eines Wildtiers (Blizzards Einheiten-Tooltip, Core.Tooltip.AddUnitSection, nur lesen): ezGears Pfeil
        (Core.ArrowIcon) – grün stärker als dein Begleiter, orange nach unten schwächer, gelb erst ab deiner Stufe
        (seit dem Spielbefund vom 21.12.2026; Rechnung in Core.Tame.Verdict und Core.PetStrength) – mit Gründen und
        Quelle (Leitlinie 11). Schalter tameTip (ab Werk an).
      * Tooltip des Begleiters eines anderen Jägers: Familie mit Pfeil für ein Tier dieser Familie auf deiner Stufe und
        wo Tiere dieser Familie leben (gleichnamige eigene Sichtung zuerst – die GUID des Begleiters nennt in Forever
        nicht das Tier, sondern die Vorlage 165189), sonst „noch unbekannt“.
      * Abschnitt „Zähmbare Tiere“ in „Wo kommt was“ (Where.lua, T.Lines): je Familie die bekannten Tiere mit Stufe,
        Gebiet und Quelle, ein Klick setzt die Kartenmarkierung. Schalter tameList (ab Werk an, unter „Wo kommt was“).
    Nur für Jäger; alles andere sieht nichts davon. Nichts Automatisches, nichts Geschütztes.
]]

local T = {}
ns.Tame = T

T.TOOLTIP_KEY, T.TOOLTIP_ORDER = "ezMerchant.tame", 55


local function CT() return Core.Tame end

function T.Hunter() return Core.PlayerClass() == "HUNTER" end

-- Gebiet eines Fundorts: Kartenname laut Client, sonst Gebiet laut Questie
local function ZoneOf(p)
    if type(p) ~= "table" then return nil end
    local name = ns.Num(p.map) and Core.MapName and Core.MapName(p.map) or nil
    if type(name) == "string" and name ~= "" and not name:find("^#") then return name end
    return type(p.zone) == "string" and p.zone ~= "" and p.zone or nil
end
T.ZoneOf = ZoneOf

local function Range(lo, hi)
    lo, hi = ns.Num(lo), ns.Num(hi)
    if not lo and not hi then return nil end
    lo, hi = lo or hi, hi or lo
    if lo == hi then return L.TAME_LEVEL_ONE:format(lo) end
    return L.TAME_LEVEL_RANGE:format(lo, hi)
end
T.Range = Range

-- Wo das Tier lebt: { text, source, target } … (bei dir gesehen zuerst, dann laut Questie); target für die Markierung
function T.Places(e)
    local out = {}
    local own = e.places and e.places[1]
    if own then
        local zone = ZoneOf(own)
        out[#out + 1] = { text = zone or "?", source = L.TAME_SRC_OWN,
            target = { name = e.name, map = own.map, x = own.x, y = own.y, zone = zone } }
    end
    local q = e.questie
    if type(q) == "table" then
        local zone = ZoneOf(q)
        if zone or q.hidden then
            local target = ns.Num(q.map) and ns.Num(q.x) and ns.Num(q.y)
                and { name = e.name, map = q.map, x = q.x, y = q.y, zone = zone } or nil
            out[#out + 1] = { text = zone or L.TAME_RARE_HIDDEN, source = L.TAME_SRC_QUESTIE, target = target }
        end
    end
    return out
end

-- Stufe eines Eintrags: gesehen, sonst laut Questie (mit Quelle)
function T.LevelText(e)
    local own = Range(e.lo, e.hi)
    if own then return own end
    local q = type(e.questie) == "table" and e.questie or nil
    local text = q and Range(q.lo, q.hi)
    return text and L.TAME_LEVEL_QUESTIE:format(text) or nil
end

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------

-- Kopfzeile: grün = stärker als dein Begleiter, orange nach unten = schwächer, gelb = erst ab deiner Stufe (seit dem
-- Spielbefund vom 21.12.2026: „ob ein tier stärker ist … (wie die pfeile grün-orange)“)
-- (seit dem 22.12.2026 in ezCore, Core.Tame.Head: eine Stelle für Tooltip und Lexikon)
function T.Head(verdict) return CT().Head(verdict) end

-- Wo Tiere dieser Familie leben, für den Begleiter eines anderen Jägers: zuerst gleichnamige eigene Sichtungen (ein
-- frisch gezähmtes Tier trägt seinen Namen), sonst die Tiere der Familie mit Fundort → { eintrag … }, gleichnamig
function T.FamilyPlaces(family, name, max)
    local known = CT().Known()
    local list = known[family] or {}
    local same, other = {}, {}
    for _, e in ipairs(list) do
        if #T.Places(e) > 0 then
            if name and e.name == name then same[#same + 1] = e else other[#other + 1] = e end
        end
    end
    if #same > 0 then
        local cut = {}
        for i = 1, math.min(#same, max or 2) do cut[i] = same[i] end
        return cut, true
    end
    local out = {}
    for i = 1, math.min(#other, max or 2) do out[i] = other[i] end
    return out, false
end

-- Ein Eintrag wie aus Core.Tame.Known für ein Tier aus dem Tooltip (gemerkter Satz und Questie)
-- Zuerst der Zwischenspeicher von ezCore (Core.Tame.Entry): Blizzard baut den Tooltip an Einheitenrahmen alle 0,2 s neu
local function EntryOf(info)
    local CTe = CT().Entry and info.npc and CT().Entry(info.npc)   -- nur Wildtiere (fremde Begleiter haben keine NPC-ID)
    if CTe then return CTe end
    local e = { npc = info.npc, family = info.family, places = {}, source = "own" }
    local row = info.npc and CT().Row(info.npc)
    if type(row) == "table" then
        local lv = type(row.lvls) == "table" and row.lvls or nil
        e.lo, e.hi = lv and ns.Num(lv.lo), lv and ns.Num(lv.hi)
        local P = Core.Places
        for _, p in ipairs(P and P.Of and P.Of("npc", info.npc) or {}) do
            if ns.Num(p.map) then e.places[#e.places + 1] = p end
        end
    end
    local Q = Core.Sources and Core.Sources.Questie
    if info.npc and Q and type(Q.Npc) == "function" then
        local ok, q = pcall(Q.Npc, info.npc)
        e.questie = ok and type(q) == "table" and q or nil
    end
    return e
end
T.EntryOf = EntryOf

-- Ausführlich (Umschalt oder „Tooltips ausführlich“, ezCores Muster Core.Tooltip.Detail/More): auch die langen
-- Erklärungen des Urteils; sonst nur die kurze Quellzeile und der Hinweis, dass es mehr gibt
local function Detail(tooltip)
    local Tip = Core.Tooltip
    local detail = Tip and Tip.Detail and Tip.Detail(tooltip) or false
    if not detail and Tip and Tip.More then Tip.More(tooltip) end
    return detail
end

function T.AddTooltip(tooltip, unit)
    if not (T.Hunter() and ns.Enabled("tameTip") and CT()) then return 0 end
    local info = CT().Unit(unit)
    if not info or info.own then return 0 end
    local Tip = Core.Tooltip
    if info.pet then
        -- Begleiter eines anderen Jägers: Familie, wie stark sie auf deiner Stufe gegen deinen Begleiter ist, und wo
        -- Tiere dieser Familie leben (die GUID nennt in Forever nicht das gezähmte Tier – Spieltest vom 21.12.2026)
        if Tip and Tip.Gap then Tip.Gap(tooltip) end
        local familyName = info.familyName or CT().FamilyName(info.family)
        local verdict = CT().Verdict({ family = info.family, familyName = familyName, level = Core.PlayerLevel(),
            atYourLevel = true })
        local head = L.TAME_PET_HEAD:format(familyName)
        if verdict and verdict.kind and verdict.kind ~= "yellow" then head = Core.ArrowIcon(verdict.kind) .. " " .. head end
        Core.TipLine(tooltip, head, "normal")
        local n = 1
        for _, r in ipairs(CT().Lines(verdict, Detail(tooltip))) do
            if r[1] ~= CT().L.TAME_FAMILY:format(familyName) then
                Core.TipLine(tooltip, r[1], r[2], true)
                n = n + 1
            end
        end
        local list, same = T.FamilyPlaces(info.family, info.name, 2)
        for _, e in ipairs(list) do
            local p = T.Places(e)[1]
            local level = T.LevelText(e)
            Core.TipLine(tooltip, (same and L.TAME_PET_WHERE or L.TAME_PET_FAMILY_AT):format(p.text, e.name or "?")
                .. (level and (" · " .. level) or ""), "highlight")
            Core.TipLine(tooltip, p.source, "hint")
            n = n + 2
        end
        if #list == 0 then
            Core.TipLine(tooltip, L.TAME_PET_NOWHERE, "hint", true)
            n = n + 1
        end
        return n
    end
    local verdict = CT().Verdict(info)
    if not verdict then return 0 end
    if Tip and Tip.Gap then Tip.Gap(tooltip) end
    local head, role = T.Head(verdict)
    Core.TipLine(tooltip, head, role)
    local lines = CT().Lines(verdict, Detail(tooltip))
    for _, r in ipairs(lines) do Core.TipLine(tooltip, r[1], r[2], true) end
    return #lines + 1
end

if Core.Tooltip and Core.Tooltip.AddUnitSection then
    Core.Tooltip.AddUnitSection(T.TOOLTIP_KEY, T.TOOLTIP_ORDER, function(tooltip, unit) T.AddTooltip(tooltip, unit) end, ADDON)
end

---------------------------------------------------------------------------
-- Abschnitt „Zähmbare Tiere“ in „Wo kommt was“
---------------------------------------------------------------------------


-- Abschnitt im Reiter (seit 22.12.2026 entlastet; Nutzer: „mh das wird zu viel in dem reiter --> rechts vom
-- zauberbuch … lexikon“): Überschrift, je Familie eine Zeile mit Zahl und Eignung, darunter der Knopf, der das Lexikon
-- am Zauberbuch öffnet. Die Liste der Tiere, Filter und Suche stehen dort – seit dem 22.12.2026 im Modul ezLexicon
-- (Core.Lexicon, Kategorie „tame“); ohne ezLexicon fehlen Zahl und Knopf, der Abschnitt bleibt.
function T.Lines(lines, withMap)
    lines = lines or {}
    if not (T.Hunter() and ns.Enabled("tameList") and CT()) then return lines end
    lines[#lines + 1] = { kind = "header", left = L.TAME_LIST_HEAD, where = "tame" }
    local Lx = Core.Lexicon
    local hasLex = false
    for _, key in ipairs(Lx and Lx.Categories and Lx.Categories("all") or {}) do if key == "tame" then hasLex = true end end
    local entries = hasLex and Lx.Entries("tame") or nil
    if entries then
        -- nur, was das Lexikon zeigt: vom Server bestätigte Tiere (Entscheidung des Nutzers vom 23.12.2026, wörtlich:
        -- „nur was der server als tier bestätigt“; Review – sonst nannten die Zahlen Unbestätigte)
        local shown = {}
        for _, e in ipairs(entries) do if e.confirmed ~= false then shown[#shown + 1] = e end end
        entries = shown
    end
    if not entries then
        -- ohne ezLexicon: die Tiere, die ezCore kennt (eigene Sichtungen, Beiträge, Questie; Core.Tame.Known)
        entries = {}
        local known = CT().Known and CT().Known() or nil
        for _, fam in ipairs(type(known) == "table" and known.order or {}) do
            for _, e in ipairs(type(known[fam]) == "table" and known[fam] or {}) do entries[#entries + 1] = e end
        end
    end
    if #entries == 0 then
        lines[#lines + 1] = { kind = "text", left = L.TAME_LIST_EMPTY, where = "tame" }
    else
        local count, order = {}, {}
        for _, e in ipairs(entries) do
            local key = e.family or 0
            if not count[key] then count[key] = 0 order[#order + 1] = key end
            count[key] = count[key] + 1
        end
        for _, family in ipairs(order) do
            local roleName = family ~= 0 and CT().RoleName and CT().RoleName(family) or nil
            local name = family ~= 0 and CT().FamilyName(family) or L.TAME_FAMILY_NONE
            lines[#lines + 1] = { kind = "text", where = "tame", left = roleName and L.TAME_FAMILY_ROLE:format(name, count[family],
                roleName) or L.TAME_FAMILY_LINE:format(name, count[family]) }
        end
    end
    if hasLex then
        lines[#lines + 1] = { kind = "text", left = L.TAME_LEXICON_OPEN:format(#entries), where = "tame", action = "tameLexicon",
            tip = L.TAME_LEXICON_OPEN_TIP }
    end
    lines[#lines + 1] = { kind = "text", left = L.TAME_LIST_FOOT, where = "tame" }
    return lines
end

-- Merker aus #1096 (ezMerchants Speicher, ns.db.lexicon.fav) einmal ins Lexikon übernehmen (Core.Lexicon, Kategorie
-- „tame“). Seit dem Umzug des Lexikons nach ezLexicon (22.12.2026) hier, wo der alte Speicher liegt; erst gelöscht, wenn
-- alles übernommen ist.
function T.AdoptLexiconFavorites()
    local Lx = Core.Lexicon
    local old = type(ns.db) == "table" and type(ns.db.lexicon) == "table" and ns.db.lexicon.fav or nil
    if not (Lx and Lx.IsFavorite and type(old) == "table") then return false end
    local all = true
    for npc in pairs(old) do
        if not Lx.IsFavorite("tame", npc) then Lx.ToggleFavorite("tame", npc) end
        if not Lx.IsFavorite("tame", npc) then all = false end
    end
    if all then ns.db.lexicon = nil end
    return all
end
ns.OnReady(function() T.AdoptLexiconFavorites() end)
