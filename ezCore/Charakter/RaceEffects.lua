local Core = ezCore

--[[
    Wirkungen der Völker-Passiva an einer Stelle: Core.RaceEffects (30.11.2026, Plan „Wirkung auf dich vollständig“,
    Paket 3; Nutzer: „ja bitte vollständig... nicht immer nur einzelteile sondern vorher komplett überlegt...“). ezGear
    rechnet damit die Wirkung eines Gegenstands auf den eigenen Charakter (Mensch +10 % Willenskraft, Tauren +5 %
    Gesundheit, Gnom +5 % Mana, Wut bzw. Energie, Troll-Regeneration …).

    Quelle (Leitlinie 11): die Client-Tabellen (ClientData.RaceSpells, erzeugt aus ChrRaces, SkillRaceClassInfo,
    SkillLine, SkillLineAbility, SpellMisc und SpellEffect des Builds; tools/wago.lua, W.BuildRaceSpells). Ob der Charakter
    einen Volkszauber hat, sagt zuerst der Client (Core.KnowsSpell); weiß er es nicht (nil), zählt der Zauber nach den
    Tabellen und unknown nennt die Zahl solcher Zauber. Völker-Waffenboni gibt es im Build nicht (geprüft am 30.11.2026).

      RaceEffects.Of(volk, klasse, kennt)   → { { spell, key, percent, value, power } … } – die dauerhaften Wirkungen der
                                              Volkszauber, die für die Klasse gelten (classMask, Bit = Klassen-ID minus 1)
                                              und die der Charakter hat (kennt(zauber) → true/false/nil, Vorgabe
                                              Core.KnowsSpell; ohne Klasse zählen Zauber nur für bestimmte Klassen nur,
                                              wenn kennt true sagt), dazu other = { { spell, aura, value, misc } } (nicht als
                                              Wert lesbar: Schaden gegen Wesenarten, Zauber-Modifikatoren) und unknown
                                              (Zahl der Zauber, die der Client nicht bestätigen konnte) | nil (keine Tabelle)
      RaceEffects.Totals(volk, klasse, kennt)
                                            → { percent = { [Schlüssel] = Summe in Prozent }, flat = { [Schlüssel] = Summe },
                                              power = { [Kraft] = Prozent } (1 Wut, 3 Energie; Mana steht als
                                              percent.mana), spells = { Zauber
                                              mit Wirkung … }, other, unknown, source (Quelle als Text), from = { percent,
                                              flat, power = { [Schlüssel bzw. Kraft] = { Zauber … } } } (welcher
                                              Volkszauber beiträgt; ezGear nennt ihn, wenn es den Wert nicht rechnet –
                                              Paket 5 des Plans „Eine Zielverteilung, jede Wirkungsart“, 02.12.2026) } | nil
      RaceEffects.Player()                  → Totals für den eigenen Charakter (ClientData.PlayerRace, UnitClass) | nil
    Schlüssel wie ezCore.EffectText (strength … spirit, health, crit, spellCrit, hit, spellHit, dodge …), dazu healthRegen
    (Gesundheitsregeneration in Prozent), combatRegen (Anteil der Regeneration, der im Kampf weiterläuft), haste,
    spellHaste, speed (Laufgeschwindigkeit) und power (mit power = Kraft: Wut, Energie; Mana heißt mana wie bei Talenten).
]]

local RaceEffects = {}
Core.RaceEffects = RaceEffects

local Num = Core.Num

-- Gilt ein Volkszauber für die Klasse? classMask 0: für alle; ohne Klasse: ja
local function ClassFits(mask, class)
    mask, class = Num(mask) or 0, Num(class)
    if mask == 0 or not class or class < 1 then return true end
    return math.floor(mask / 2 ^ (class - 1)) % 2 == 1   -- ohne bit-Bibliothek (Tests ohne bit)
end
RaceEffects.ClassFits = ClassFits

function RaceEffects.Of(race, class, knows)
    local list = Core.ClientData and Core.ClientData.RaceSpells and Core.ClientData.RaceSpells(race)
    if not list then return nil end
    knows = knows or Core.KnowsSpell
    local out = { other = {}, unknown = 0 }
    local noClass = Num(class) == nil or Num(class) < 1
    for _, entry in ipairs(list) do
        if ClassFits(entry.classMask, class) then
            local known = knows and knows(entry.spell)
            if Core.IsSecret(known) then known = nil end
            -- ohne Klasse zählt ein Zauber nur für bestimmte Klassen nur, wenn der Client ihn bestätigt – sonst kämen beim
            -- Gnom Mana, Wut und Energie zusammen (Review Paket 3); unbestätigt steht er in unknown
            if noClass and (Num(entry.classMask) or 0) ~= 0 and known ~= true then
                if known == nil then out.unknown = out.unknown + 1 end
            elseif known ~= false then
                if known == nil and (#entry.effects > 0 or #entry.other > 0) then out.unknown = out.unknown + 1 end
                for _, e in ipairs(entry.effects) do
                    out[#out + 1] = { spell = entry.spell, key = e.key, percent = e.percent, value = e.value, power = e.power }
                end
                for _, x in ipairs(entry.other) do
                    out.other[#out.other + 1] = { spell = entry.spell, aura = x.aura, value = x.value, misc = x.misc }
                end
            end
        end
    end
    return out
end

function RaceEffects.Totals(race, class, knows)
    local list = RaceEffects.Of(race, class, knows)
    if not list then return nil end
    local out = { percent = {}, flat = {}, power = {}, spells = {}, other = list.other, unknown = list.unknown,
        from = { percent = {}, flat = {}, power = {} },
        source = Core.ClientData.SourceText and Core.ClientData.SourceText("raceSpells") or nil }
    local function From(kind, key, spell)
        local spells = out.from[kind][key] or {}
        out.from[kind][key] = spells
        for _, s in ipairs(spells) do
            if s == spell then return end
        end
        spells[#spells + 1] = spell
    end
    local seen = {}
    for _, e in ipairs(list) do
        local v = Num(e.value)
        if v then
            if e.key == "power" then
                local p = Num(e.power) or 0
                out.power[p] = (out.power[p] or 0) + v
                From("power", p, e.spell)
            elseif e.percent then
                out.percent[e.key] = (out.percent[e.key] or 0) + v
                From("percent", e.key, e.spell)
            else
                out.flat[e.key] = (out.flat[e.key] or 0) + v
                From("flat", e.key, e.spell)
            end
            if not seen[e.spell] then
                seen[e.spell] = true
                out.spells[#out.spells + 1] = e.spell
            end
        end
    end
    return out
end

function RaceEffects.Player()
    local race = Core.ClientData and Core.ClientData.PlayerRace and Core.ClientData.PlayerRace()
    if not race then return nil end
    local class = select(3, Core.Call(rawget(_G, "UnitClass"), "player"))
    if Core.IsSecret(class) then class = nil end
    return RaceEffects.Totals(race, class)
end
