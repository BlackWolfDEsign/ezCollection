local Core = ezCore

--[[
    Setboni an einer Stelle: Core.ItemSets (30.11.2026, Plan „Wirkung auf dich vollständig“, Paket 5; Nutzer: „ja bitte
    vollständig... nicht immer nur einzelteile sondern vorher komplett überlegt...“). Welche Set-Stufen ein Tausch an- bzw.
    ausschaltet und was sie als Werte bringen – ezGear zeigt damit „Setbonus (3)“ beim Vergleich (Paket 10).

    Quelle (Leitlinie 11): die Client-Tabellen des Builds (ClientData.ItemSet, erzeugt aus ItemSparse.ItemSet und
    ItemSetSpell; Wirkungen der Bonuszauber über dieselbe Aura-Zuordnung wie Völker und Gegenstände, tools/wago.lua). Im
    Build 164 Sets mit 899 Teilen und 463 Boni; lesbar als Wert sind vor allem Grundwerte, Zauberschaden, Heilung,
    Angriffskraft, Rüstung, Widerstände, Mana je 5 Sekunden, Krit und Treffer. Zauber-Modifikatoren („verringert die Kosten
    von …“) und Procs bleiben „nicht bewertet“.

      ItemSets.SetOf(gegenstand)       → Set | nil (Client-Tabelle, sonst C_Item.GetItemInfo, Rückgabe 16)
      ItemSets.Bonuses(set)            → { { threshold, spell, effect } … } (aufsteigend) | nil
      ItemSets.Count(teile)            → { [Set] = Zahl } – teile: Liste von Gegenstands-IDs (jedes angelegte Teil zählt)
      ItemSets.Active(set, zahl)       → { Bonus … } mit threshold ≤ zahl
      ItemSets.Delta(teile, raus, rein)
                                       → { gained = { Bonus … }, lost = { Bonus … }, effects = { { key, value (mit
                                         Vorzeichen), percent, power, school, spell, set } }, stats, rest (wie
                                         ItemEffects.ToItemStats, je Bonus für sich), unrated = { { set, spell, threshold,
                                         sign, reason ("proc" oder "effect") } }, sets = { [Set] = { before, after } } } –
                                         raus/rein: ein Teil oder eine Liste (Zweihand gegen Haupt- und Nebenhand), nil =
                                         leerer Platz bzw. nichts; ein raus, das nicht in teile steht, zählt nicht
      ItemSets.Equipped()              → { Gegenstands-ID … } der angelegten Teile (Plätze 1–19), gesperrte ausgelassen
]]

local ItemSets = {}
Core.ItemSets = ItemSets

local Num = Core.Num

local function ClientData() return Core.ClientData end

function ItemSets.SetOf(item)
    local CD = ClientData()
    local set = CD and CD.ItemSetOf and CD.ItemSetOf(item)
    if set then return set end
    item = Num(Core.Plain(item))
    if not item then return nil end
    local fn = C_Item and C_Item.GetItemInfo or GetItemInfo
    local id = select(16, Core.Call(fn, item))
    id = Num(id)
    return id and id > 0 and id or nil
end

function ItemSets.Bonuses(set)
    local CD = ClientData()
    local s = CD and CD.ItemSet and CD.ItemSet(set)
    return s and s.bonuses or nil
end

local function List(v)
    if type(v) == "table" then return v end
    if v == nil then return {} end
    return { v }
end

function ItemSets.Count(items)
    local out = {}
    for _, item in ipairs(List(items)) do
        local set = Num(Core.Plain(item)) and ItemSets.SetOf(item)
        if set then out[set] = (out[set] or 0) + 1 end
    end
    return out
end

function ItemSets.Active(set, count)
    local out = {}
    count = Num(count) or 0
    for _, b in ipairs(ItemSets.Bonuses(set) or {}) do
        if b.threshold <= count then out[#out + 1] = b end
    end
    return out
end

-- Wirkungen eines Bonus mit Vorzeichen in out; als Gegenstandswerte je Bonus für sich (die Regel Zauberschaden + Heilung
-- gilt im selben Zauber)
local function AddBonus(out, set, b, sign)
    local effect = b.effect
    local list = {}
    for _, x in ipairs(effect and effect.effects or {}) do
        local e = { key = x.key, value = (Num(x.value) or 0) * sign, percent = x.percent, power = x.power,
            school = x.school, skill = x.skill, spell = b.spell, set = set }
        list[#list + 1] = e
        out.effects[#out.effects + 1] = e
    end
    if Core.ItemEffects then Core.ItemEffects.ToItemStats(list, out.stats, out.rest) end
    -- nicht (ganz) als Wert lesbar: Proc, Zauber-Modifikatoren, Platzhalter
    local reason = effect and #(effect.triggers or {}) > 0 and "proc" or ((not effect or #(effect.other or {}) > 0
        or #list == 0) and "effect" or nil)
    if reason then
        out.unrated[#out.unrated + 1] = { set = set, spell = b.spell, threshold = b.threshold, sign = sign, reason = reason }
    end
end

function ItemSets.Delta(items, out, into)
    local before = ItemSets.Count(items)
    local after = {}
    for set, n in pairs(before) do after[set] = n end
    -- raus zählt nur, wenn das Teil angelegt ist (je Teil einmal)
    local left = {}
    for _, item in ipairs(List(items)) do
        local id = Num(Core.Plain(item))
        if id then left[id] = (left[id] or 0) + 1 end
    end
    for _, item in ipairs(List(out)) do
        local id = Num(Core.Plain(item))
        local set = id and (left[id] or 0) > 0 and ItemSets.SetOf(id)
        if id and (left[id] or 0) > 0 then left[id] = left[id] - 1 end
        if set then after[set] = (after[set] or 0) - 1 end
    end
    for _, item in ipairs(List(into)) do
        local set = Num(Core.Plain(item)) and ItemSets.SetOf(item)
        if set then after[set] = (after[set] or 0) + 1 end
    end
    local res = { gained = {}, lost = {}, effects = {}, stats = {}, rest = {}, unrated = {}, sets = {} }
    local sets = {}
    for set in pairs(before) do sets[#sets + 1] = set end
    for set in pairs(after) do if before[set] == nil then sets[#sets + 1] = set end end
    table.sort(sets)
    for _, set in ipairs(sets) do
        local a, b = before[set] or 0, after[set] or 0
        if a ~= b then
            res.sets[set] = { before = a, after = b }
            for _, bonus in ipairs(ItemSets.Bonuses(set) or {}) do
                local was, is = bonus.threshold <= a, bonus.threshold <= b
                if is and not was then
                    res.gained[#res.gained + 1] = bonus
                    AddBonus(res, set, bonus, 1)
                elseif was and not is then
                    res.lost[#res.lost + 1] = bonus
                    AddBonus(res, set, bonus, -1)
                end
            end
        end
    end
    return res
end

function ItemSets.Equipped()
    local out = {}
    if type(GetInventoryItemID) ~= "function" then return out end
    for slot = 1, 19 do
        local id = Core.Call(GetInventoryItemID, "player", slot)
        id = Num(id)
        if id then out[#out + 1] = id end
    end
    return out
end
