local _, ns = ...
local Core = ezCore

--[[
    Werte eines Gegenstands – keine festen Tabellen je Gegenstand (Forever hat die Werte überarbeitet), sondern das,
    was das Spiel liefert. Gelesen wird nur noch ezCores Item-Wissen (Knowledge.Get(link).stats): dort stehen alle Werte
    aus C_Item.GetItemStats (Schlüssel über Knowledge.StatKey, eine Liste für alle Module) und die, die nur im Tooltip
    stehen („Anlegen: Erhöht Eure Chance auf einen kritischen Treffer um 1 %“).

    Schlüssel: STAMINA STRENGTH AGILITY INTELLECT SPIRIT MP5 HP5 AP RAP SPELL HEAL HIT CRIT SPELLHIT SPELLCRIT HASTE
    EXPERTISE ARMORPEN SPELLPEN MASTERY VERSATILITY DEFENSE DODGE PARRY BLOCK BLOCKVALUE ARMOR MELEEDPS RANGEDDPS
    und die Widerstände (…RES), seit dem 30.11.2026 auch Bonusrüstung, Zauberschaden und Durchschlag je Schule,
    Nahkampf- und Tiergestalt-Angriffskraft, körperlicher Schaden, feste Gesundheit und festes Mana (Stats.ORDER, aus
    ezCores Knowledge.StatOrder). Waffenschaden zählt getrennt als Nahkampf (MELEEDPS) oder Distanz (RANGEDDPS), wie bei
    Pawn – das entscheidet ezCore nach dem Platz.
]]

local Stats = {}
ns.Stats = Stats

-- Reihenfolge für Anzeigen (Zeile „Gewichtung“ im Status, Weights.lua): eine Liste mit ezCores Item-Wissen
-- (Knowledge.StatOrder aus KnowledgeData.STAT_ORDER; Paket S1 der SSOT/DRY-Prüfung vom 02.12.2026, Fund F3 – vorher
-- dieselben Schlüssel hier noch einmal, anders geordnet: Stärke vorn, MP5 und HP5 nach Vielseitigkeit, ALLRES vor
-- Bonusrüstung, MELEEAP vor FERALAP)
Stats.ORDER = Core.Knowledge.StatOrder()

local function Knowledge(link)
    local K = Core.Knowledge
    if not (K and K.Get) then return nil end
    return K.Get(link)
end
Stats.Facts = Knowledge

-- Ausrüstungsplatz (equipLoc) eines Gegenstands, auch wenn das Item-Wissen ihn noch nicht kennt.
function Stats.EquipLoc(link, facts)
    if facts and facts.equipLoc then return facts.equipLoc end
    local _, _, loc = Core.ItemClass(link)     -- ezCore liest GetItemInfoInstant (gesperrt oder leer → nil; V-177)
    return loc
end

--[[
    Stats.Read(link) → stats, facts
      stats: { STAMINA = 12, MELEEDPS = 21.5, … } (eigene Kopie) oder nil, solange die Daten noch nicht geladen sind
      facts: Eintrag aus dem Item-Wissen
]]
function Stats.Read(link)
    if type(link) ~= "string" or ns.IsSecret(link) then return nil end
    -- Erst wenn das Spiel den Gegenstand kennt (GetItemInfo fragt sonst beim Server nach → GET_ITEM_INFO_RECEIVED).
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local itemName = ns.Plain(ns.Call(info, link))
    if type(itemName) ~= "string" then return nil end
    local facts = Knowledge(link)
    if type(facts) ~= "table" then return nil end
    local out = {}
    if type(facts.stats) == "table" then
        for key, value in pairs(facts.stats) do
            value = ns.Num(value)
            if value and value ~= 0 then out[key] = value end
        end
    end
    -- Anlegen-Effekte, die das Spiel nicht als Wert nennt (Paket 10): Chancen zählen mit (Stats.EquipEffects)
    for key, value in pairs((Stats.EquipEffects(link, facts))) do out[key] = (out[key] or 0) + value end
    return out, facts
end

-- Schlüssel der Wirkungen für Chancen in Prozentpunkten → Gegenstandswert (Paket 10): eine Stelle in ezCore
-- (Core.ItemEffects.CHANCE_KEYS, Leitlinie 2)
Stats.CHANCE_KEYS = Core.ItemEffects and Core.ItemEffects.CHANCE_KEYS or {}
-- Weitere Prozent-Wirkungen mit eigenem Gegenstandswert (Paket 5 des Plans „Eine Zielverteilung, jede Wirkungsart“,
-- 02.12.2026): Mana beim Zaubern, Tempo je Bereich, weniger erlittener Schaden – ebenfalls aus ezCore
Stats.PERCENT_KEYS = Core.ItemEffects and Core.ItemEffects.PERCENT_KEYS or {}

-- Prozentpunkte einer Chance (Anlegen-Zauber, Waffenart-Talente) in Punkten des Gegenstandswerts key: Treffer, Krit,
-- Tempo, Ausweichen, Parieren und Blocken zählt ezGear je Wertungspunkt (Prüfung aller Module vom 05.12.2026,
-- P3-ezGear-06; ezCore PlayerStats.RatingPct, erster Bereich der Liste) – „+1 % Krit“ aus einem Anlegen-Zauber steht
-- darum wie 14 Wertung da, sonst zählte es nur ein Vierzehntel. Keine Wertung bzw. ezCore ohne die Regel: unverändert.
function Stats.RatingPoints(key, pct)
    pct = ns.Num(pct)
    if not pct then return nil end
    local P = Core.PlayerStats
    local per = P and type(P.RatingPct) == "function" and ns.Num((P.RatingPct(key))) or nil
    if not (per and per > 0) then return pct end
    return pct / per
end

-- Gegenstandswert einer Wirkung, die ezCore nicht als festen Wert liest (Rest von ToItemStats): Chancen
-- (Stats.CHANCE_KEYS) und – nur in Prozent – Stats.PERCENT_KEYS; mit Schule keiner → Schlüssel | nil
function Stats.RestKey(e)
    if type(e) ~= "table" or e.school then return nil end
    return Stats.CHANCE_KEYS[e.key] or (e.percent and Stats.PERCENT_KEYS[e.key]) or nil
end

--[[
    Stats.EquipEffects(link, facts?) → added, unreadable, name, covered, skills: Anlegen-Effekte, die GetItemStats nicht als Wert nennt
    (Knowledge facts.equipEffects: der Rest der Anlegen-Zauber aus den Client-Tabellen, Paket 5 des Plans „Wirkung auf dich
    vollständig“). added = { [Schlüssel] = Punkte des Werts – Prozentpunkte, bei Wertungen seit 14.12.2026 umgerechnet
    (Stats.RatingPoints) } für Chancen und Prozent-Werte (Stats.RestKey: CHANCE_KEYS,
    seit Paket 5 vom 02.12.2026 auch PERCENT_KEYS) – nur, wenn das Spiel denselben
    Wert nicht schon nennt (sonst zählte er doppelt; Annahme EQUIP_EFFECT bis zur Probe A18); unreadable = { Wirkung … }
    (Prozente auf andere Werte, einzelne Schulen …) für „Nicht bewertet“; name = Name des Gegenstands; covered = Zahl der
    Chancen, die nicht zählen, weil das Spiel denselben Wert schon nennt (Annahme EQUIP_EFFECT: derselbe Effekt; Review
    Paket 10 – nicht still weg). Fünfte Rückgabe seit Paket 11 (01.12.2026): skills = { [Fertigkeitslinie] = N } aus
    „+N <Waffenart>“ (Schlüssel weaponSkill) – Score.SkillExtras rechnet sie je Hand in Fehlchance um, sie stehen nicht in
    unreadable.
]]
function Stats.EquipEffects(link, facts)
    local added, unreadable, covered, skills = {}, {}, 0, {}
    facts = facts or (type(link) == "string" and not ns.IsSecret(link) and Knowledge(link)) or nil
    if type(facts) ~= "table" or type(facts.equipEffects) ~= "table" then return added, unreadable, nil, 0, skills end
    local game = type(facts.stats) == "table" and facts.stats or {}
    for _, e in ipairs(facts.equipEffects) do
        local key = Stats.RestKey(e)
        local value = key and ns.Num(e.value)
        -- „+N <Waffenart>“ (Paket 11): Score.Extras rechnet es je Hand in Fehlchance um
        local line = type(e) == "table" and e.key == "weaponSkill" and ns.Num(e.skill) or nil
        if line then
            skills[line] = (skills[line] or 0) + (ns.Num(e.value) or 0)
        elseif value then
            if value ~= 0 and game[key] == nil then
                -- in Punkten des Werts (Wertung, P3-ezGear-06), damit Prozent und Wertung dieselbe Einheit haben
                added[key] = (added[key] or 0) + Stats.RatingPoints(key, value)
            elseif value ~= 0 then
                covered = covered + 1
            end
        elseif type(e) == "table" then
            unreadable[#unreadable + 1] = e
        end
    end
    local name = type(facts.name) == "string" and facts.name or nil
    return added, unreadable, name, covered, skills
end

-- Händlerpreis (Kupfer je Stück): ezCore.VendorPrice (Item-Wissen, sonst Client)
function Stats.SellPrice(link)
    return ns.Num(ns.Call(Core.VendorPrice, link))
end

-- Qualität aus dem Item-Wissen (dort einmal aus GetItemInfo gelesen)
function Stats.Quality(link)
    if ns.IsSecret(link) or link == nil then return nil end
    local facts = Knowledge(link)
    return type(facts) == "table" and ns.Num(facts.quality) or nil
end

-- Anzeigename eines Werts: einer je Wert aus ezCore (Knowledge.StatName; Paket S5 der SSOT/DRY-Prüfung, 03.12.2026,
-- Entscheidung des Nutzers vom 02.12.2026 „Ja, ein Name“), eigene Texte STAT_<Wert> nur für Werte, die ezGear selbst
-- bildet (PROCDPS, WEAPON*, SKILL* …). Vorher standen ezGears Texte für 18 Werte vor ezCores Namen.
function Stats.Name(key)
    local K = Core.Knowledge
    if K and K.StatName then
        local name = K.StatName(key)
        if type(name) == "string" and name ~= key then return name end
    end
    local own = ns.L["STAT_" .. tostring(key)]
    if type(own) == "string" and own ~= "STAT_" .. tostring(key) then return own end
    return key
end
