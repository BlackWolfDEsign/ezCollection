local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Ausrüstungsziele (15.12.2026; Wunsch des Spielers „kann daneben laufen aber ezgear kann dessen funktion
    übernehmen“ – GearQuest Forever als Ideengeber, nichts übernommen): die beste erreichbare Ausrüstung je Platz für
    die eigene Stufe und wenige Stufen voraus, mit Fundort. Diese Datei rechnet; GoalsPanel.lua zeigt.

    Kandidaten je Platz (Enum.InventoryType über Core.EquipSlots.SlotInvTypes), Stufenfenster eigene Stufe − BEHIND bis
    eigene Stufe + Vorausschau (Einstellung goalsAhead, ab Werk 3, 0–10):
      client   Kandidaten-Index aus den Client-Tabellen (Core.ClientData.GearCandidates; Stufe = nötige Stufe, ohne
               sie Itemlevel − 5, geschätzt)
      questie  Ausrüstung laut QuestieDB (Core.Sources.Questie.GearCandidates; nur mit Schalter goalsQuestie, der Index
               wird erst auf Wunsch gebaut – beim ersten Öffnen der Liste)
      atlas    Bossbeute laut AtlasLoot (Core.Sources.AtlasLoot.GearCandidates; nur mit Schalter goalsAtlas und nur,
               wenn AtlasLoots Modul „Instanzen und Raids“ geladen ist – sonst lädt es der Knopf „Bossbeute laut
               AtlasLoot“ im Seitenteil auf Klick; Antwort des Spielers „Wenn geladen + Knopf“). Im Fenster ist ein Teil,
               dessen Instanz-Bereich es berührt; die echte Stufe nach dem Laden (ATLAS_LOAD_MAX je Platz)
      suffix   Gegenstände mit Zufallssuffix ohne Zeile im Index: Platz über GetItemInfoInstant, Stufe erst nach dem
               Laden (SUFFIX_LOAD_MAX je Platz)
    Gefiltert wird vor dem Laden nach Klasse und Volk (Masken des Index), Fertigkeit (Core.Proficiency „never“ fällt weg,
    „erst lernen“ bleibt) und Beruf (RequiredSkill, nur mit diesem Beruf). Ruf- und PvP-Rang-Bedingungen (ezCores
    Knowledge.Requirement aus den Client-Tabellen, ohne Tooltip): ist eine sicher nicht erfüllt, bleibt die Zeile, trägt
    den Stand „req“ (gelb) und zählt nicht unter „Jetzt“, nicht für „Empfohlen“ und die Platzmarke. Geladen wird über
    ezCores einen Lader (Core.ItemLoad, je Platz höchstens LOAD_MAX, nach Itemlevel und Qualität); im Kampf pausiert er.

    Bewertet wird mit ezGears einer Bewertung: Score.Of („item:ID“, linear) für alle, Score.Compare für die besten EXACT
    (Stand, Gewinn am ganzen Charakter). Zufallssuffixe: „bester Wurf, geschätzt“ – je möglichem Wurf
    (Core.ClientData.SuffixRolls: ItemXBonusTree → ItemBonusTreeNode → ItemBonus, Budget aus RandPropPoints) die
    gewichtete Summe, der beste zählt; die Zeile sagt „geschätzt“. Benutzen-, Auslöse- und Treffer-Effekte zählen
    gemittelt dazu (Score.Averaged; row.averaged, row.effect – die Zeile sagt „gemittelt“), auch beim Angelegten.

    Rücksicht (Leitlinie 9; Antwort des Spielers „ezGear blendet aus“): Läuft GearQuest Forever, Forever Leveling BiS
    oder Pathwise: Gear (ezCores Schlüssel gearGoals), rechnet ezGear keine Liste und keine Platzmarken
    (Goals.HeldBack). Die Jagdliste (Hunt.lua) bleibt – sie ist die eigene Wahl des Spielers.

    Bester Dungeon jetzt (Recherche R-GearQuest, T6.1; Idee aus Zygor und Gear Journey): nach dem Durchgang über alle Plätze
    zählt Goals.BestDungeon je Dungeon die Plätze, an denen ein jetzt tragbares besseres Teil dort zu holen ist – Dungeon
    laut AtlasLoot (Boss der Instanz) oder laut „woher?“ (Gebiet des Gegners, über Core.Dungeons; Vermutung, im Spiel
    zu prüfen). Schlachtzüge zählen nicht.

    Schnittstelle: ns.API.BestFor(platz, stufe, opts) → Zeilen, Stand (Goals.BestFor).
]]

local Goals = {}
ns.Goals = Goals

Goals.BEHIND = 10           -- so viele Stufen unter der eigenen zählen noch
Goals.AHEAD_DEFAULT = 3
Goals.AHEAD_MAX = 10
Goals.LOAD_MAX = 60         -- je Platz höchstens so viele Kandidaten aus Index und Questie laden
Goals.SUFFIX_LOAD_MAX = 150 -- je Platz höchstens so viele Gegenstände mit Zufallssuffix ohne Index-Zeile laden
Goals.ATLAS_LOAD_MAX = 80   -- je Platz höchstens so viele Teile der Bossbeute laut AtlasLoot laden
Goals.SCAN_LOAD_MAX = 30    -- beim Durchgang über alle Plätze (Platzmarken, „Empfohlen“) je Platz
Goals.TOP = 15              -- Zeilen je Platz
Goals.EXACT = 10            -- für die besten n kommt Score.Compare dazu
Goals.RECOMMEND = 3         -- „Empfohlen“: so viele Plätze
Goals.SCAN_RESTARTS = 2     -- so oft läuft der Durchgang nach einer Änderung währenddessen neu
-- Plätze in der Reihenfolge von Blizzards Charakterfenster (links, rechts, Waffen) ohne Hemd und Wappenrock
Goals.SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
Goals.BIND_EQUIP = 2        -- ItemSparse.Bonding / GetItemInfo bindType: beim Anlegen gebunden (handelbar)

local results = {}          -- [Platz] = Ergebnis (Goals.Build)
local jobs = {}             -- [Platz] = Ladeauftrag (Core.ItemLoad)
local listeners = {}
local generation = 0        -- steigt bei Goals.Forget; alte Ladeaufträge melden dann nichts mehr
local tried = {}            -- [ID] = true: schon angefragt (je Stand) – Fehlschläge werden nicht endlos neu angefragt
local suffixByInv           -- [Enum.InventoryType] = { { id, classID, subclassID } … }: Zufallssuffixe ohne Index-Zeile
-- Durchgang über alle Plätze (Goals.Scan); dirty: während des Durchgangs hat sich etwas geändert (nachgeladene Werte,
-- Gewichtung) – danach läuft er noch einmal, höchstens SCAN_RESTARTS mal; waiters: Rückrufe für sein Ende (auch die von
-- Aufrufen, die kamen, während er schon lief); token: Nummer des laufenden Durchgangs (alte Zeitgeber laufen ins Leere)
local scan = { running = false, best = {}, rows = {}, done = false, dirty = false, restarts = 0, waiters = {}, token = 0 }

---------------------------------------------------------------------------
-- Grundlagen
---------------------------------------------------------------------------

function Goals.HeldBack()
    local label = ns.HeldBackBy("goals")
    return label
end

-- Liste an (Schalter goals) und kein fremdes Addon übernimmt sie
function Goals.Active() return ns.Active("goals") end

function Goals.Ahead()
    local n = ns.Num(ns.S and ns.S.goalsAhead) or Goals.AHEAD_DEFAULT
    n = math.floor(n)
    if n < 0 then n = 0 end
    if n > Goals.AHEAD_MAX then n = Goals.AHEAD_MAX end
    return n
end

function Goals.SetAhead(n)
    n = ns.Num(n)
    if not n then return false end
    n = math.max(0, math.min(Goals.AHEAD_MAX, math.floor(n)))
    if n == Goals.Ahead() then return false end
    ns.SetSetting("goalsAhead", n)
    return true
end

-- Stufenfenster → von, bis (level: eigene Stufe, wenn nil)
function Goals.Window(level, ahead)
    level = ns.Num(level) or ns.Level.Player() or 1
    ahead = ns.Num(ahead) or Goals.Ahead()
    local from = math.max(1, level - Goals.BEHIND)
    local to = level + ahead
    local max = ns.Num(ns.Call(rawget(_G, "GetMaxLevelForPlayerExpansion"))) or ns.Num(ns.Call(rawget(_G, "GetMaxPlayerLevel")))
    if max and max > 0 and to > max then to = max end
    return from, to, level
end

function Goals.OnChange(fn) listeners[#listeners + 1] = fn end
local function Notify(slot)
    for _, fn in ipairs(listeners) do ns.Try("Goals", fn, slot) end
end

-- Alles vergessen (Gewichtung, Stufe, Ausrüstung, Questie-Index geändert)
function Goals.Forget()
    generation = generation + 1
    for slot, job in pairs(jobs) do
        if type(job) == "table" and job.Cancel then job.Cancel() end
        jobs[slot] = nil
    end
    results, tried, suffixByInv = {}, {}, nil
    if scan.running then scan.dirty = true end
    Notify(nil)
end

local function Info(id)
    local api = rawget(_G, "C_Item")
    local fn = (type(api) == "table" and api.GetItemInfo) or rawget(_G, "GetItemInfo")
    if type(fn) ~= "function" then return nil end
    local ok, name, link, quality, ilvl, req, _, _, _, equipLoc, icon, _, classID, subclassID, bind = pcall(fn, id)
    if not ok or type(name) ~= "string" or ns.IsSecret(name) then return nil end
    return { name = name, link = link, quality = ns.Num(quality), itemLevel = ns.Num(ilvl), reqLevel = ns.Num(req),
        equipLoc = equipLoc, icon = icon, classID = ns.Num(classID), subclassID = ns.Num(subclassID), bind = ns.Num(bind) }
end
Goals.Info = Info

local function Instant(id)
    local _, _, _, equipLoc, icon, classID, subclassID = Core.ItemInstant(id)
    return equipLoc, icon, ns.Num(classID), ns.Num(subclassID)
end

local function PlayerClassID()
    local P = Core.Proficiency
    return P and type(P.ClassID) == "function" and P.ClassID(Core.PlayerClass()) or nil
end

-- Fertigkeit, Klasse, Volk und Beruf → true (bleibt) | false. to (Ende des Stufenfensters, Goals.Window): lernt die
-- Klasse die Art erst danach (Kette für Jäger ab Stufe 40), fällt das Teil weg – dieselbe Regel wie in Goals.Rank
-- (Score.Compare mit dem Fensterende; Spieltest vom 15.12.2026)
function Goals.Fits(e, classID, race, to)
    local CD = Core.ClientData
    if CD and CD.GearFits and not CD.GearFits(e, classID, race) then return false end
    local P = Core.Proficiency
    if P and type(P.ForItem) == "function" and e.classID and e.subclassID then
        local ok, state, way = pcall(P.ForItem, e.classID, e.subclassID)
        if ok and state == "never" then return false end
        local from = ok and state == "learn" and type(way) == "table" and ns.Num(way.from) or nil
        if from and ns.Num(to) and from > to then return false end
    end
    local skill = ns.Num(e.skill)
    if skill and skill > 0 then
        local Prof = Core.Professions
        if Prof and type(Prof.HasLine) == "function" and Prof.HasLine(skill) == false then return false end
    end
    return true
end

---------------------------------------------------------------------------
-- Kandidaten
---------------------------------------------------------------------------

Goals.SOURCES = { "client", "questie", "atlas", "suffix" }
local function NewCount()
    local count = {}
    for _, key in ipairs(Goals.SOURCES) do count[key] = 0 end
    return count
end

-- Zufallssuffixe ohne Zeile im Index nach Platz: Platz und Art sofort vom Client (GetItemInfoInstant), einmal je Stand
-- statt bei jedem Neuaufbau einer Liste (rund 1 700 Gegenstände)
local function SuffixByInv()
    if suffixByInv then return suffixByInv end
    local CD, ES = Core.ClientData, Core.EquipSlots
    local out = {}
    for _, id in ipairs(CD and CD.SuffixItems and CD.SuffixItems() or {}) do
        if CD.GearItem(id) == false then
            local equipLoc, _, c, s = Instant(id)
            local inv = equipLoc and ES and ES.InvType(equipLoc)
            if inv then
                out[inv] = out[inv] or {}
                local at = out[inv]
                at[#at + 1] = { id = id, classID = c, subclassID = s }
            end
        end
    end
    suffixByInv = out
    return out
end

-- Kandidaten eines Platzes vor dem Laden → Liste, Zählung { client, questie, atlas, suffix }, von, bis
function Goals.Candidates(slot, opts)
    opts = type(opts) == "table" and opts or {}
    local ES, CD = Core.EquipSlots, Core.ClientData
    local invTypes = ES and ES.SlotInvTypes and ES.SlotInvTypes(slot) or {}
    local count = NewCount()
    if #invTypes == 0 then return {}, count end
    local from, to, level = Goals.Window(opts.level, opts.ahead)
    local classID, race = PlayerClassID(), CD and CD.PlayerRace and CD.PlayerRace() or nil
    local list, byId = {}, {}
    local function Add(e, from)
        if byId[e.id] or not Goals.Fits(e, classID, race, to) then return end
        e.from = from
        byId[e.id] = e
        list[#list + 1] = e
        count[from] = count[from] + 1
    end
    for _, e in ipairs(CD and CD.GearCandidates and CD.GearCandidates(invTypes, from, to) or {}) do Add(e, "client") end
    local Q = Core.Sources and Core.Sources.Questie
    if ns.Enabled("goalsQuestie") and Q and type(Q.GearCandidates) == "function" then
        for _, e in ipairs(Q.GearCandidates(invTypes, from, to) or {}) do
            if not e.classID then
                local _, _, c, s = Instant(e.id)
                e.classID, e.subclassID = c, s
            end
            Add(e, "questie")
        end
    end
    -- Bossbeute laut AtlasLoot (nur mit geladenem Modul; Teile mit Index-Zeile sind oben schon dabei)
    local A = Core.Sources and Core.Sources.AtlasLoot
    if ns.Enabled("goalsAtlas") and A and type(A.GearCandidates) == "function" then
        for _, e in ipairs(A.GearCandidates(invTypes, from, to) or {}) do Add(e, "atlas") end
    end
    -- Zufallssuffixe ohne Zeile im Index: Stufe erst nach dem Laden
    if not opts.noSuffix then
        local byInv = SuffixByInv()
        for _, inv in ipairs(invTypes) do
            for _, e in ipairs(byInv[inv] or {}) do
                if not byId[e.id] then
                    Add({ id = e.id, invType = inv, classID = e.classID, subclassID = e.subclassID, classMask = 0, raceMask = 0,
                        unknownLevel = true }, "suffix")
                end
            end
        end
    end
    return list, count, from, to, level
end

-- Welche Kandidaten geladen werden: aus Index und Questie die mit höchstem Itemlevel und bester Qualität (LOAD_MAX),
-- die Bossbeute laut AtlasLoot nach der Stufe ihrer Instanz (ATLAS_LOAD_MAX) und Zufallssuffixe ohne Stufe
-- (SUFFIX_LOAD_MAX) → { ID … }
function Goals.LoadOrder(list, max, suffixMax, atlasMax)
    local known, atlas, unknown = {}, {}, {}
    for _, e in ipairs(list) do
        if e.from == "atlas" then atlas[#atlas + 1] = e
        elseif e.unknownLevel then unknown[#unknown + 1] = e
        else known[#known + 1] = e end
    end
    table.sort(known, function(a, b)
        local ia, ib = a.itemLevel or 0, b.itemLevel or 0
        if ia ~= ib then return ia > ib end
        if (a.quality or 0) ~= (b.quality or 0) then return (a.quality or 0) > (b.quality or 0) end
        return a.id < b.id
    end)
    table.sort(atlas, function(a, b)
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
        return a.id < b.id
    end)
    table.sort(unknown, function(a, b) return a.id < b.id end)
    local ids = {}
    for i = 1, math.min(#known, max or Goals.LOAD_MAX) do ids[#ids + 1] = known[i].id end
    for i = 1, math.min(#atlas, atlasMax or Goals.ATLAS_LOAD_MAX) do ids[#ids + 1] = atlas[i].id end
    for i = 1, math.min(#unknown, suffixMax or Goals.SUFFIX_LOAD_MAX) do ids[#ids + 1] = unknown[i].id end
    return ids
end

---------------------------------------------------------------------------
-- Bewertung
---------------------------------------------------------------------------

-- Anlegen-Effekte eines Wurfs (roll.effects, etwa „+1 % Ausweichen“ der Würfe „of Eluding“) in Punkten des Werts →
-- { [Schlüssel] = Punkte } – derselbe Weg wie Anlegen-Effekte im Vergleich (Stats.EquipEffects: Chancen und Prozent-Werte,
-- Wertungen über Stats.RatingPoints). Was ezGear nicht bewertet, bleibt draußen wie dort unter „Nicht bewertet“.
-- Anders als im Vergleich gilt kein fester Wert des Wurfs als „schon genannt“: Dort nennt GetItemStats den Effekt des
-- Anlegen-Zaubers oft selbst als Wert (Stats.lua, EQUIP_EFFECT); im Wurf stammen die festen Werte aus den Anteilen der
-- Liste, und feste Werte des Zaubers stehen schon in roll.stats statt in roll.effects (ItemEffects.ToItemStats).
-- Wertung aus der Liste und Prozent aus dem Zauber wirken also beide.
function Goals.RollEffects(roll)
    if type(roll) ~= "table" or type(roll.effects) ~= "table" or #roll.effects == 0 then return {} end
    local added = ns.Stats.EquipEffects(nil, { equipEffects = roll.effects, stats = {} })
    return type(added) == "table" and added or {}
end

-- Gewichtete Summe eines Wurfs → Summe, Anteil der Anlegen-Effekte (Goals.RollEffects) – mit denselben Gewichten
function Goals.RollSum(roll, weights)
    local sum, effects = 0, 0
    if type(roll) ~= "table" then return 0, 0 end
    weights = weights or ns.Weights.Active()
    for key, v in pairs(roll.stats or {}) do sum = sum + (ns.Num(weights[key]) or 0) * v end
    for key, v in pairs(Goals.RollEffects(roll)) do effects = effects + (ns.Num(weights[key]) or 0) * v end
    return sum + effects, effects
end

-- Bester Wurf eines Gegenstands mit Zufallssuffix → Wurf { list, stats, effects }, gewichtete Summe | nil. Die Summe zählt
-- feste Werte und die Anlegen-Effekte des Wurfs (Goals.RollEffects) mit denselben Gewichten.
function Goals.BestRoll(id, itemLevel, quality, invType, weights)
    local CD = Core.ClientData
    local rolls = CD and CD.SuffixRolls and CD.SuffixRolls(id, itemLevel, quality, invType)
    if type(rolls) ~= "table" or #rolls == 0 then return nil end
    weights = weights or ns.Weights.Active()
    local best, bestSum
    for _, roll in ipairs(rolls) do
        local sum = Goals.RollSum(roll, weights)
        if not bestSum or sum > bestSum then best, bestSum = roll, sum end
    end
    return best, math.floor((bestSum or 0) * 100 + 0.5) / 100
end

-- Benutzen-, Auslöse- und Treffer-Effekte eines Teils gemittelt, mit den Gewichten (Score.Averaged; F2.3c) → Zahl über 0 | nil
local function Averaged(link)
    local fn = ns.Score.Averaged
    local sum = type(fn) == "function" and ns.Num((fn(link))) or nil
    return sum and sum > 0 and sum or nil
end

-- Wert des Angelegten: feste Werte und gemittelte Effekte – dieselbe Summe wie die Zeilen (Goals.Row), sonst stünde
-- jedes Teil mit festen Werten gegen ein angelegtes Benutzen-Schmuckstück als Gewinn da
local function Worn(slot)
    local link = ns.Plain(ns.Call(GetInventoryItemLink, "player", slot))
    if type(link) ~= "string" then return 0, nil end
    return (ns.Score.Of(link) or 0) + (Averaged(link) or 0), link
end

-- Stand einer geschätzten Zeile (ohne Score.Compare): Gewinn und Stufe
local function EstimatedVerdict(row, level)
    if row.gain > 0 then return (row.level > level) and "level" or "better" end
    if row.gain < 0 then return "worse" end
    return "same"
end

-- Eine Zeile aus einem Kandidaten (Daten geladen) → Zeile | nil (Werte fehlen, außerhalb des Fensters, ohne Wert)
function Goals.Row(e, slot, from, to, weights)
    local info = Info(e.id)
    if not info then return nil end
    local row = { id = e.id, from = e.from, name = info.name, quality = info.quality or e.quality,
        itemLevel = info.itemLevel or e.itemLevel, icon = info.icon, bind = info.bind or e.bind, link = "item:" .. e.id,
        invType = e.invType, sourceKey = e.sourceKey, source = e.source, instance = e.instance, boss = e.boss }
    local req = info.reqLevel or e.reqLevel or 0
    if req > 0 then
        row.level, row.levelGuessed = req, false
    else
        local CD = Core.ClientData
        row.level, row.levelGuessed = math.max(1, (row.itemLevel or 1) - (CD and CD.GEAR_LEVEL_GAP or 5)), true
    end
    if row.level < from or row.level > to then return nil end
    local base = ns.Score.Of(row.link)
    if base == nil then return nil end
    row.score = base
    local CD = Core.ClientData
    if CD and CD.SuffixLists and CD.SuffixLists(e.id) then
        local roll, add = Goals.BestRoll(e.id, row.itemLevel, row.quality, e.invType, weights)
        if roll then
            row.roll, row.estimated = roll, true
            row.score = base + add
        else
            row.rollUnknown = true
        end
    end
    -- Benutzen-, Auslöse- und Treffer-Effekte gemittelt dazu, mit Vermerk an der Zeile (F2.3c, Prüfung vom 19.12.2026:
    -- Score.Of zählt nur feste Werte – Teile, deren Wert nur im Effekt liegt, fielen hier als „ohne Wert“ aus der Liste,
    -- mehr als die Hälfte der Schmuckstücke des Builds; im Vergleich zählen die Effekte seit dem 30.11.2026 gemittelt)
    local effect = Averaged(row.link)
    if effect then
        row.averaged, row.effect = true, effect
        row.score = row.score + effect
    end
    if row.score <= 0 then return nil end
    return row
end

-- Ruf- bzw. PvP-Rang-Bedingung eines Gegenstands (Core.Knowledge.Requirement, ohne Tooltip) → Bedingung | nil
local function Requirement(id)
    local K = Core.Knowledge
    if not (K and type(K.Requirement) == "function") then return nil end
    local ok, req = pcall(K.Requirement, id, true)
    return ok and type(req) == "table" and req or nil
end
Goals.Requirement = Requirement

-- „Ruf Thoriumbruderschaft – Wohlwollend nötig (du: Neutral)“, „PvP-Rang Ritter nötig“ – nur, was sicher fehlt | nil
function Goals.ReqText(req)
    if type(req) ~= "table" then return nil end
    local parts = {}
    if (req.faction or req.noFaction) and req.repMet == false then
        parts[#parts + 1] = L.GOALS_REQ_REP:format(req.factionName or L.GOALS_REQ_FACTION, req.standingName or "?",
            req.reactionName or "?")
    end
    if req.pvpRank and req.pvpMet == false then
        parts[#parts + 1] = L.GOALS_REQ_PVP:format(req.pvpRankName or tostring(req.pvpRank))
    end
    if #parts == 0 then return nil end
    return table.concat(parts, ", ")
end

-- Trägt der Link die Bonus-ID list? (Forever schreibt das Zufallssuffix als Bonus-ID in den Link, das Suffix-Feld
-- bleibt leer; Spielprobe vom 14.11.2026 – gelesen über ezCores Keys.Variant)
local function HasBonus(link, list)
    link = ns.Plain(link)
    local Keys = Core.DB and Core.DB.Keys
    if type(link) ~= "string" or not (Keys and type(Keys.Variant) == "function") then return false end
    local _, parts = Keys.Variant(link)
    for _, bonus in ipairs(type(parts) == "table" and type(parts.bon) == "table" and parts.bon or {}) do
        if bonus == list then return true end
    end
    return false
end

-- Hast du das Teil schon (Tasche, Bank, angelegt)? Mit list (Bonus-ID des geschätzten besten Wurfs, row.roll.list) nur,
-- wenn ein eigenes Exemplar genau diesen Wurf trägt (F.1-2g, Prüfung vom 19.12.2026: vorher galt jedes Suffix desselben
-- Teils als „hast du“, und das Ziel „bester Wurf“ verschwand aus „jetzt besser“). Gelesen wird dafür, was der Client
-- gerade zeigt: Ausrüstung, Taschen und die Bank, solange sie offen ist.
local function Have(id, list)
    id, list = ns.Num(id), ns.Num(list)
    if not id then return false end
    if not list then
        if Core.ItemCount(id, true) > 0 then return true end
        local api = rawget(_G, "C_Item")
        return type(api) == "table" and ns.Call(api.IsEquippedItem, id) == true
    end
    if Core.ItemCount(id, true) <= 0 then
        local api = rawget(_G, "C_Item")
        if not (type(api) == "table" and ns.Call(api.IsEquippedItem, id) == true) then return false end
    end
    for _, e in ipairs(Core.EquipSlots.LIST) do
        local link = ns.Plain(ns.Call(GetInventoryItemLink, "player", e.slot))
        if type(link) == "string" and Core.ItemID(link) == id and HasBonus(link, list) then return true end
    end
    local found = false
    local function Look(_, _, info)
        if found or type(info) ~= "table" or info.itemID ~= id then return end
        local link = info.hyperlink
        if not ns.IsSecret(link) and HasBonus(link, list) then found = true end
    end
    Core.ForEachBagItem(Look, "bags")
    if not found then Core.ForEachBagItem(Look, "bank") end
    return found
end
Goals.Have = Have

-- Rangfolge aus den Kandidaten (nur geladene) → Zeilen (höchstens TOP), Zahl der wartenden
function Goals.Rank(slot, list, from, to, level, opts)
    opts = type(opts) == "table" and opts or {}
    local weights = ns.Weights.Active()
    local worn = Worn(slot)
    local rows, waiting = {}, 0
    for _, e in ipairs(list) do
        if not e.skip then
            local row = Goals.Row(e, slot, from, to, weights)
            if row then
                row.gain = math.floor((row.score - worn) * 100 + 0.5) / 100
                rows[#rows + 1] = row
            elseif not Info(e.id) then
                waiting = waiting + 1
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.id < b.id
    end)
    local out, best = {}, rows[1] and rows[1].score or 0
    for _, row in ipairs(rows) do
        if #out >= Goals.TOP then break end
        local keep = true
        if not row.estimated and #out < Goals.EXACT then
            -- verglichen bis zum Ende des eigenen Stufenfensters (to), nicht bis zur Grenze des gelben Pfeils
            -- (Score.Ahead): „far“ heißt hier erst nach dem Fenster tragbar – wie nie tragbar kein Ziel (Review 15.12.2026)
            local info = ns.Score.Compare(row.link, to)
            local verdict = ns.Score.Verdict(info)
            if verdict == "unusable" or verdict == "far" then keep = false end
            row.info, row.verdict = info, verdict
            row.share = info and info.share or nil
        end
        if keep then
            row.verdict = row.verdict or EstimatedVerdict(row, level)
            -- Ruf oder PvP-Rang fehlt sicher: bleibt sichtbar, gilt aber nicht als „jetzt besser“
            local req = Requirement(row.id)
            if req and req.met == false then
                row.req, row.reqUnmet = req, true
                if row.verdict == "better" then row.verdict = "req" end
            end
            row.pctBest = best > 0 and math.floor(row.score / best * 100 + 0.5) or 0
            row.have = Have(row.id, row.roll and row.roll.list)
            if opts.now and (row.level > level or row.reqUnmet) then keep = false end
            if opts.tradeable and row.bind ~= Goals.BIND_EQUIP then keep = false end
            if opts.placed and not Goals.Place(row.id) then keep = false end
        end
        if keep then out[#out + 1] = row end
    end
    return out, waiting, worn
end

---------------------------------------------------------------------------
-- Fundort (Core.Sources.Brief, je Sitzung gemerkt)
---------------------------------------------------------------------------

local briefs = {}
function Goals.Brief(id)
    id = ns.Num(id)
    if not id then return nil end
    local hit = briefs[id]
    if hit ~= nil then return hit or nil end
    local S = Core.Sources
    local ok, brief = pcall(S and S.Brief or function() return nil end, id)
    brief = ok and brief or nil
    briefs[id] = brief or false
    return brief
end
function Goals.Place(id)
    local brief = Goals.Brief(id)
    return brief and brief.place or nil
end
function Goals.ForgetBriefs() briefs = {} end

---------------------------------------------------------------------------
-- Ein Platz: Kandidaten, Laden, Rangfolge
---------------------------------------------------------------------------

local function Filters()
    local ui = ns.db and ns.db.ui
    local f = type(ui) == "table" and type(ui.goalsFilter) == "table" and ui.goalsFilter or {}
    return { now = f.now == true, tradeable = f.tradeable == true, placed = f.placed == true }
end
Goals.Filters = Filters

function Goals.SetFilter(key, on)
    local ui = ns.db and ns.db.ui
    if type(ui) ~= "table" then return false end
    ui.goalsFilter = type(ui.goalsFilter) == "table" and ui.goalsFilter or {}
    ui.goalsFilter[key] = on and true or nil
    results = {}
    Notify(nil)
    return true
end

-- Stand der Bossbeute laut AtlasLoot (Core.Sources.AtlasLoot.State) | nil (Schalter goalsAtlas aus, kein ezCore-Teil)
function Goals.AtlasState()
    if not ns.Enabled("goalsAtlas") then return nil end
    local A = Core.Sources and Core.Sources.AtlasLoot
    if not (A and type(A.State) == "function") then return nil end
    return A.State()
end

-- Auf Klick („AtlasLoot-Beute“): AtlasLoots Modul laden, danach neu rechnen → true | false, Grund
function Goals.LoadAtlas(onDone)
    local A = Core.Sources and Core.Sources.AtlasLoot
    if not (A and type(A.Load) == "function") then return false, "missing" end
    return A.Load(function(state)
        Goals.ForgetBriefs()
        Goals.ForgetAll()
        if onDone then ns.Try("GoalsAtlas", onDone, state) end
    end)
end

-- Questie-Index anstoßen (nur auf Wunsch: beim ersten Bau einer Liste im Seitenteil; der Durchgang für Platzmarken
-- und „Empfohlen“ fragt nur den Stand, start = false)
local function WantQuestie(start)
    if not ns.Enabled("goalsQuestie") then return nil end
    local Q = Core.Sources and Core.Sources.Questie
    if not (Q and type(Q.Gear) == "function") then return nil end
    return Q.Gear(start)
end

--[[
    Goals.Build(platz, opts) → Ergebnis { slot, rows, state, count, from, to, level, worn, loading = { done, total } }
      state  "ready" | "loading" | "held" (fremdes Addon, Goals.HeldBack) | "off" (Schalter goals aus) | "none" (kein Platz)
      opts   level, ahead (sonst eigene Stufe bzw. Einstellung), max/suffixMax/atlasMax (Ladegrenzen), noSuffix, filters,
             noQuestieStart (Questie-Index nicht anstoßen – Durchgang ohne Klick)
    Lädt fehlende Daten nach (Core.ItemLoad) und meldet danach über Goals.OnChange(fn(platz)).
]]
function Goals.Build(slot, opts)
    opts = type(opts) == "table" and opts or {}
    slot = ns.Num(slot)
    local result = { slot = slot, rows = {}, count = NewCount() }
    if not slot then result.state = "none" return result end
    if Goals.HeldBack() then result.state = "held" return result end
    if not ns.Enabled("goals") and not opts.force then result.state = "off" return result end
    result.questie = WantQuestie(not opts.noQuestieStart)
    result.atlas = Goals.AtlasState()
    local list, count, from, to, level = Goals.Candidates(slot, opts)
    result.count, result.from, result.to, result.level = count, from, to, level
    if not from then result.state = "none" return result end
    local ids = Goals.LoadOrder(list, opts.max, opts.suffixMax, opts.atlasMax)
    local chosen = {}
    for _, id in ipairs(ids) do chosen[id] = true end
    for _, e in ipairs(list) do e.skip = not chosen[e.id] end
    local job = jobs[slot]
    local loading = job and not job.Done()
    if not loading then
        local missing = {}
        for _, id in ipairs(ids) do
            if not Info(id) and not tried[id] then
                missing[#missing + 1] = id
                tried[id] = true
            end
        end
        if #missing > 0 and Core.ItemLoad then
            local gen = generation
            jobs[slot] = Core.ItemLoad(missing, { owner = ADDON, onDone = function()
                if gen ~= generation then return end
                results[slot] = nil
                Notify(slot)
            end })
            loading = jobs[slot] and not jobs[slot].Done()
        end
    end
    local filters = opts.filters or Filters()
    result.rows, result.waiting, result.worn = Goals.Rank(slot, list, from, to, level, filters)
    result.filters = filters
    if loading then
        local stats = jobs[slot].Stats and jobs[slot].Stats() or {}
        result.state, result.loading = "loading", { done = stats.done or 0, total = stats.total or #ids }
    else
        result.state = "ready"
    end
    return result
end

-- Ergebnis eines Platzes mit Zwischenspeicher (für die Anzeige) → Ergebnis
function Goals.For(slot, opts)
    local hit = results[slot]
    if hit and hit.state == "ready" and not opts then return hit end
    local result = Goals.Build(slot, opts)
    if not opts then results[slot] = result end
    return result
end

-- Schnittstelle für andere Module: BestFor(platz, stufe, opts) → Zeilen, Stand. Zeilen: { id, name, level,
-- levelGuessed, itemLevel, quality, score, gain, pctBest, verdict, estimated, roll, from, have, reqUnmet, averaged,
-- effect } (Kopien)
function Goals.BestFor(slot, level, opts)
    opts = type(opts) == "table" and Core.CopyTable(opts) or {}
    opts.level = level or opts.level
    local result = Goals.Build(slot, opts)
    local out = {}
    for i, row in ipairs(result.rows) do
        out[i] = { id = row.id, name = row.name, level = row.level, levelGuessed = row.levelGuessed,
            itemLevel = row.itemLevel, quality = row.quality, score = row.score, gain = row.gain, pctBest = row.pctBest,
            verdict = row.verdict, estimated = row.estimated == true, roll = row.roll, from = row.from, have = row.have,
            reqUnmet = row.reqUnmet == true, averaged = row.averaged == true, effect = row.effect }
    end
    return out, result.state
end

-- in ezGears Schnittstelle (Score.lua legt ns.API an, die TOC lädt sie vorher)
if type(ns.API) == "table" then
    ns.API.BestFor = function(slot, level, opts) return Goals.BestFor(slot, level, opts) end
end

---------------------------------------------------------------------------
-- Alle Plätze: Platzmarken und „Empfohlen“
---------------------------------------------------------------------------

-- Bestes jetzt tragbares Teil eines Platzes mit Gewinn → Zeile | nil (aus dem Ergebnis)
function Goals.BetterNow(result)
    for _, row in ipairs(type(result) == "table" and result.rows or {}) do
        if row.verdict == "better" and row.gain > 0 and not row.have then return row end
    end
    return nil
end

function Goals.ScanResult(slot) return scan.best[slot] end
function Goals.Scanning() return scan.running end

-- Lädt gerade ein Platz nach?
function Goals.Loading()
    for _, job in pairs(jobs) do
        if type(job) == "table" and job.Done and not job.Done() then return true end
    end
    return false
end

-- Ein Durchgang über alle Plätze (im Kampf pausiert): erst für alle Plätze das Laden anstoßen, warten, bis der Lader
-- fertig ist (höchstens SCAN_PASSES Runden), dann je Platz das beste jetzt tragbare Teil mit Gewinn merken. Ändert
-- sich währenddessen etwas (dirty), läuft er noch einmal (höchstens SCAN_RESTARTS mal). Läuft schon einer, wartet onDone
-- auf dessen Ende (sonst blieb „Empfohlen“ ohne Antwort, wenn gerade der Durchgang beim Öffnen des Charakterfensters lief).
-- → true (läuft, onDone kommt an seinem Ende) | false (Ausrüstungsziele aus oder von einem fremden Addon übernommen)
Goals.SCAN_PASSES = 4
Goals.SCAN_WAIT = 0.5
function Goals.Scan(onDone)
    if Goals.HeldBack() or not ns.Enabled("goals") then return false end
    if scan.running then
        if type(onDone) == "function" then scan.waiters[#scan.waiters + 1] = onDone end
        return true
    end
    scan.running, scan.dirty, scan.restarts = true, false, 0
    scan.waiters = {}
    if type(onDone) == "function" then scan.waiters[1] = onDone end
    scan.token = scan.token + 1
    local token = scan.token
    local passes = 0
    local function Collect()
        local waiting, best, rows = false, {}, {}
        for _, slot in ipairs(Goals.SLOTS) do
            local result = Goals.Build(slot, { max = Goals.SCAN_LOAD_MAX, atlasMax = Goals.SCAN_LOAD_MAX, noSuffix = true,
                filters = {}, noQuestieStart = true })
            if result.state == "loading" then waiting = true end
            best[slot] = Goals.BetterNow(result)
            rows[slot] = result.rows
        end
        scan.best, scan.rows, scan.dungeon = best, rows, nil
        return waiting
    end
    local Step
    local function Later() C_Timer.After(Goals.SCAN_WAIT, function() ns.AfterCombat(Step, "goalsScan") end) end
    Step = function()
        if not scan.running or scan.token ~= token then return end
        if Goals.HeldBack() or not ns.Enabled("goals") then
            scan.running, scan.waiters = false, {}
            return
        end
        if Goals.Loading() then Later() return end
        local waiting = Collect()
        if waiting and passes < Goals.SCAN_PASSES then
            passes = passes + 1
            Later()
            return
        end
        if scan.dirty and scan.restarts < Goals.SCAN_RESTARTS then
            scan.dirty, scan.restarts, passes = false, scan.restarts + 1, 0
            Later()
            return
        end
        scan.running, scan.done, scan.dirty = false, true, false
        local waiters = scan.waiters
        scan.waiters = {}
        Notify(nil)
        for _, fn in ipairs(waiters) do ns.Try("GoalsScan", fn) end
    end
    ns.AfterCombat(Step, "goalsScan")
    return true
end

-- Bis zu RECOMMEND Plätze mit dem größten Gewinn → { { slot, row } … }
function Goals.Recommended()
    local list = {}
    for slot, row in pairs(scan.best) do
        if row then list[#list + 1] = { slot = slot, row = row } end
    end
    table.sort(list, function(a, b)
        local ga, gb = a.row.share or a.row.gain, b.row.share or b.row.gain
        if ga ~= gb then return ga > gb end
        return a.slot < b.slot
    end)
    while #list > Goals.RECOMMEND do table.remove(list) end
    return list
end

-- Ergebnis vergessen; läuft gerade ein Durchgang, läuft er danach noch einmal
function Goals.ForgetScan()
    if scan.running then scan.dirty = true return end
    scan.best, scan.rows, scan.dungeon, scan.done = {}, {}, nil, false
end

-- Alles vergessen samt Durchgang (Ausrüstung, Stufe, Gewichtung, Quellen geändert): erst das Ergebnis des Durchgangs,
-- dann Goals.Forget mit seiner Meldung – die Zuhörer sehen so schon den neuen Stand (keine veralteten Platzmarken; das
-- Seitenteil startet bei offenem Charakterfenster einen neuen Durchgang)
function Goals.ForgetAll()
    Goals.ForgetScan()
    Goals.Forget()
end

---------------------------------------------------------------------------
-- Bester Dungeon jetzt (T6.1)
---------------------------------------------------------------------------

-- Dungeon, in dem ein Teil zu holen ist → { key, name, lo, hi, source, sourceKey } | nil. Zuerst AtlasLoot (Boss einer Instanz), sonst
-- „woher?“: Beute eines Gegners, dessen Gebiet ein Dungeon ist (Core.Dungeons.Get über den Namen bzw. die Instanz).
-- Schlachtzüge: nil.
function Goals.DungeonOf(id)
    local D = Core.Dungeons
    local function FromEntry(entry, source, sourceKey)
        if type(entry) ~= "table" or entry.kind == "raid" then return nil end
        return { key = entry.key or entry.name, name = entry.name, lo = entry.minLevel, hi = entry.maxLevel, source = source,
            sourceKey = sourceKey }
    end
    local A = Core.Sources and Core.Sources.AtlasLoot
    local bosses = A and type(A.BossesFor) == "function" and A.BossesFor(id) or nil
    local first = bosses and bosses[1]
    if first then
        local entry = D and type(D.Get) == "function" and (first.instanceID and D.Get(first.instanceID) or D.Get(first.instance))
        if entry then return FromEntry(entry, A.SOURCE, A.SOURCE_KEY) end
        if first.instance then
            return { key = first.instance, name = first.instance, lo = first.lo, hi = first.hi, source = A.SOURCE,
                sourceKey = A.SOURCE_KEY }
        end
    end
    local brief = Goals.Brief(id)
    local e = brief and brief.kind == "drop" and brief.entry
    if not (e and D and type(D.Get) == "function") then return nil end
    local zone = e.zone
    if not zone and ns.Num(e.area) then
        local api = rawget(_G, "C_Map")
        zone = type(api) == "table" and ns.Call(api.GetAreaInfo, e.area) or nil
    end
    if type(zone) ~= "string" or ns.IsSecret(zone) then return nil end
    return FromEntry(D.Get(zone), brief.source, brief.sourceKey)
end

-- Nach dem Durchgang: der Dungeon mit den meisten Plätzen, an denen dort ein jetzt tragbares besseres Teil liegt (bei
-- Gleichstand der größere Gewinn) → { key, name, lo, hi, source, sourceKey, slots = { { slot, row } … }, gain } | nil
function Goals.BestDungeon()
    if not scan.done then return nil end
    if scan.dungeon ~= nil then return scan.dungeon or nil end
    local own = ns.Level.Player() or 1
    local by, order = {}, {}
    for _, slot in ipairs(Goals.SLOTS) do
        local seen = {}
        for _, row in ipairs(scan.rows[slot] or {}) do
            if row.verdict == "better" and row.gain > 0 and not row.have and row.level <= own then
                local d = Goals.DungeonOf(row.id)
                if d and not seen[d.key] then
                    seen[d.key] = true
                    local e = by[d.key]
                    if not e then
                        e = d
                        e.slots, e.gain = {}, 0
                        by[d.key] = e
                        order[#order + 1] = e
                    end
                    e.slots[#e.slots + 1] = { slot = slot, row = row }
                    e.gain = e.gain + (row.share or row.gain or 0)
                end
            end
        end
    end
    table.sort(order, function(a, b)
        if #a.slots ~= #b.slots then return #a.slots > #b.slots end
        if a.gain ~= b.gain then return a.gain > b.gain end
        return tostring(a.name) < tostring(b.name)
    end)
    scan.dungeon = order[1] or false
    return order[1]
end
function Goals.Scanned() return scan.done end

---------------------------------------------------------------------------
-- Texte für Zeilen und Tooltip
---------------------------------------------------------------------------

-- „Quest“, „Beute (Elite)“, „Händler“ … mit „laut …“ | nil
function Goals.SourceText(id, long)
    local brief = Goals.Brief(id)
    if not brief then return nil end
    local kind = L["GOALS_KIND_" .. tostring(brief.kind)] or tostring(brief.kind)
    if brief.elite then kind = L.GOALS_KIND_ELITE:format(kind) end
    if not long then return kind end
    local where = brief.entry and brief.entry.name
    local text = where and L.GOALS_SOURCE_AT:format(kind, where) or kind
    -- beim Boss laut AtlasLoot die Instanz statt des Gebiets mit ihrem Eingang
    local zone = brief.entry and brief.entry.instance or (brief.place and Core.MapName and Core.MapName(brief.place.map))
    if zone then text = text .. " – " .. zone end
    if brief.label then text = text .. " (" .. brief.label .. ")" end
    return text
end

-- Bester Wurf als Text: „+8 Beweglichkeit, +5 Ausdauer“
function Goals.RollText(roll)
    if type(roll) ~= "table" or type(roll.stats) ~= "table" then return nil end
    local parts, keys = {}, {}
    for key in pairs(roll.stats) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        parts[#parts + 1] = ("+%d %s"):format(roll.stats[key], ns.L["STAT_" .. key] or key)
    end
    -- Anlegen-Effekte des Wurfs, die zählen (Goals.RollEffects), in Prozent wie im Spiel: „+1 % Ausweichen“
    local counted = Goals.RollEffects(roll)
    for _, e in ipairs(type(roll.effects) == "table" and roll.effects or {}) do
        local key = ns.Stats.RestKey(e)
        local v = ns.Num(e.value)
        if key and v and counted[key] then
            parts[#parts + 1] = ns.Score.Signed(v) .. " " .. ns.Stats.Name(key)
        end
    end
    return table.concat(parts, ", ")
end

-- „jetzt“ / „in 3 Stufen“
function Goals.WhenText(level)
    local own = ns.Level.Player() or 1
    level = ns.Num(level) or own
    if level <= own then return L.GOALS_NOW end
    return L.GOALS_IN_LEVELS:format(level - own)
end

---------------------------------------------------------------------------
-- Neu rechnen
---------------------------------------------------------------------------

ns.OnReady(function()
    local forget = ns.Throttle(function() Goals.ForgetAll() end, 0.5)
    ns.Listen("SCORES_CHANGED", forget)
    ns.On("PLAYER_LEVEL_UP", forget)
    ns.On("PLAYER_EQUIPMENT_CHANGED", forget)
    ns.On("BAG_UPDATE_DELAYED", function() results = {} Notify(nil) end)
    Core.Listen("QUESTIE_GEAR", function() Goals.ForgetBriefs() forget() end, ADDON)
    Core.Listen("ATLASLOOT_LOOT", function() Goals.ForgetBriefs() forget() end, ADDON)
    Core.Listen("OTHER_ADDONS_CHANGED", function() forget() end, ADDON)
    ns.OnSettingChanged(function(key)
        if key == "goalsAhead" or key == "goalsQuestie" or key == "goalsAtlas" or key == "goals" then forget() end
    end)
end)
