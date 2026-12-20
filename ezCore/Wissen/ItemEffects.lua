local Core = ezCore

--[[
    Effekte anlegbarer Teile an einer Stelle: Core.ItemEffects (30.11.2026, Plan „Wirkung auf dich vollständig“, Paket 5;
    Nutzer: „ja bitte vollständig... nicht immer nur einzelteile sondern vorher komplett überlegt...“). Was ein Teil beim
    Anlegen („Anlegen:“), Benutzen („Benutzen:“) oder Treffen („Chance bei Treffer:“) tut, als Werte – ezCore.Knowledge
    nimmt die festen Werte der Anlegen-Zauber in die Werte des Teils, ezGear rechnet den Rest (Paket 10).

    Quelle (Leitlinie 11): die Client-Tabellen des Builds (ClientData.ItemEffects, erzeugt aus ItemSparse, ItemEffect,
    ItemXItemEffect, SpellEffect, SpellMisc, SpellDuration, SpellCooldowns, SpellAuraOptions und SpellProcsPerMinute;
    tools/wago.lua, W.BuildItemEffects). Wie oft ein Proc auslöst, steht dort nur als Chance je Ereignis (im Build 1, 5 oder
    50 %) – 100 heißt „bei jedem Ereignis“, 101 „laut Server“; Treffer-Effekte der Waffen haben im Build keine Rate.

      ItemEffects.Of(gegenstand)          → { equip = { Eintrag … }, use = { … }, hit = { … } } | nil (keine Tabelle); Eintrag
                                            wie ClientData.ItemEffects: { kind, spell, cd, charges, effect = { effects,
                                            other, direct, duration, rate, triggers } }
      ItemEffects.ToItemStats(wirkungen, stats?, rest?)
                                          → stats { [Schlüssel wie ezCore.Knowledge] = Zahl }, rest { Wirkung … } – feste
                                            Werte mit Gegenstück (Grundwerte, AP, RAP, SPELL, HEAL, MP5, BONUSARMOR,
                                            SPELLPEN, Widerstände, Zauberschaden einer Schule); Prozent und alles andere
                                            bleibt in rest. Zauberschaden und Heilung im selben Zauber („Schaden und Heilung
                                            um bis zu 33“, Auren 13 und 135) zählen als SPELL – Zaubermacht heilt in ezGear
                                            mit – und nur ein Überschuss der Heilung als HEAL.
      ItemEffects.EquipStats(gegenstand)  → stats, rest, Einträge | nil (die Tabelle kennt keinen Anlegen-Effekt des Teils)
      ItemEffects.ITEM_KEYS               Wirkungs-Schlüssel fester Werte » Gegenstandswert (strength → STRENGTH …)
      ItemEffects.CHANCE_KEYS             Wirkungs-Schlüssel für Chancen in Prozentpunkten » Gegenstandswert (crit → CRIT …)
      ItemEffects.PERCENT_KEYS            weitere Prozent-Wirkungen mit eigenem Gegenstandswert in ezGear (castRegen →
                                            CASTREGEN, Tempo je Bereich, weniger erlittener Schaden)
      ItemEffects.SCHOOL_KEYS             feste Wirkungen nur einer Schule » Gegenstandswert (takenFlat mit Schule 1 →
                                            TAKENFLAT)
                                          Diese vier Tabellen baut das Schlüsselverzeichnis (Core.EffectKeys, Kern/EffectKeys.lua;
                                          Paket S1 der SSOT/DRY-Prüfung vom 02.12.2026) – dort steht je Schlüssel sein
                                          Gegenstandswert mit Quelle.
      ItemEffects.Uptime(dauer, abklingzeit, kampf, pause)
                                          → Anteil der Kampfzeit (0–1), in dem ein Benutzen-Effekt wirkt (Entscheidung des
                                            Nutzers vom 30.11.2026: „Durchschnitt (Empfohlen)“): zu Kampfbeginn benutzt; ist
                                            die Abklingzeit kürzer als der Kampf, so oft es geht (Dauer ÷ Abklingzeit), sonst
                                            einmal je Kampf, sobald sie bereit ist ((Kampf + Pause) ÷ Abklingzeit)
      ItemEffects.UsesPerSecond(abklingzeit, kampf, pause)
                                          → Nutzungen je Kampfsekunde (wie Uptime: so oft es geht bzw. einmal je Kampf) |
                                            nil ohne Abklingzeit oder Kampf
      ItemEffects.ProcRate(rate, ereignisse)
                                          → Procs je Sekunde | nil, Grund ("server": Rate kennt nur der Server, "event":
                                            keine Angabe, wie oft das Ereignis kommt). ereignisse = { dealMelee, dealRanged,
                                            dealHelpful, dealHarmful, takeHit, takeSpell, kill } je Sekunde
                                            (ItemEffects.EVENTS); PPM gilt
                                            unabhängig davon, wie oft ein passendes Ereignis kommt; icd (interne
                                            Abklingzeit) begrenzt.
      ItemEffects.ProcUptime(je_sekunde, dauer) → Anteil der Zeit, in dem ein ausgelöster Effekt wirkt (1 − e^(−Rate·Dauer))
      ItemEffects.Average(gegenstand, opts) → { effects = { { key, value (gemittelt), percent, power, school, spell, kind } },
                                            stats, rest (ToItemStats der gemittelten Wirkungen), dps, hps (Schaden bzw.
                                            Heilung je Sekunde ausgelöster Effekte), unrated = { { kind, spell, reason } } }
                                            | nil – Benutzen-, Proc- und Treffer-Effekte gemittelt; opts = { fight, pause
                                            (Sekunden), events (wie ProcRate) }. reason: "server", "event" (Rate unbekannt),
                                            "effect" (nicht als Wert lesbar, auch Auren auf den Gegner oder den Begleiter),
                                            "proc" (Proc eines Benutzen-Buffs, nicht gemittelt)
]]

local ItemEffects = {}
Core.ItemEffects = ItemEffects

local Num = Core.Num

-- Wirkungs-Schlüssel » Gegenstandswert, gebaut aus dem Schlüsselverzeichnis (Core.EffectKeys, Kern/EffectKeys.lua;
-- Paket S1 der SSOT/DRY-Prüfung vom 02.12.2026 – vorher hier von Hand, dazu die Kurznamen in ezGear und den Werkzeugen).
-- Quelle und Paket je Schlüssel stehen dort.
local Keys = Core.EffectKeys
-- nur feste Werte (Grundwerte, AP, RAP, SPELL, HEAL, MP5, HP5, BONUSARMOR, SPELLPEN, Widerstände, Verteidigung, Blockwert,
-- ignorierte Rüstung, weniger Zauberschaden je Treffer)
ItemEffects.ITEM_KEYS = Keys.Map("key", "item")
-- Feste Wirkungen nur einer Schule (takenFlat mit Schule 1); Zauberschaden einer Schule steht in SCHOOL_SPELL
ItemEffects.SCHOOL_KEYS = Keys.Map("key", "schoolItem")
-- Chancen in Prozentpunkten (ezGear Stats.EquipEffects und Score.Extras, Paket 10 des Plans „Wirkung auf dich
-- vollständig“): ToItemStats lässt sie im Rest, ezGear zählt sie als Krit, Treffer …
ItemEffects.CHANCE_KEYS = Keys.Map("key", "chance")
-- Weitere Prozent-Wirkungen mit eigenem Gegenstandswert (Mana beim Zaubern, Tempo je Bereich, weniger erlittener
-- Schaden): ToItemStats lässt sie im Rest, ezGear zählt sie wie die Chancen – nur in Prozent und ohne Schule.
ItemEffects.PERCENT_KEYS = Keys.Map("key", "percentItem")
-- Zauberschaden einer einzelnen Schule (Schulmaske) » Gegenstandswert, aus den Zauberschulen (Core.Schools,
-- Kern/Schools.lua; Paket S2 der SSOT/DRY-Prüfung vom 03.12.2026, vorher hier von Hand)
ItemEffects.SCHOOL_SPELL = Core.Schools.Map("bit", "spellItem")
-- Ereignisklassen der Proc-Maske (SpellAuraOptions.ProcTypeMask_0, Bits laut Blizzards Proc-Flags). Im Build: 20 eigener
-- Nahkampf, 680 getroffen werden, 65536 eigene schädliche Zauber, 16384 hilfreiche Zauber, 2 Gegner getötet. Hilfreiche
-- und schädliche Zauber getrennt (Review Paket 5: die Zauberrate eines Heilers löst keine schädlichen Procs aus).
ItemEffects.EVENTS = {
    { key = "dealMelee", mask = 0x4 + 0x10 },                    -- weiße Treffer und Nahkampf-Fähigkeiten
    { key = "dealRanged", mask = 0x40 + 0x100 },                 -- Distanz: automatisch und Fähigkeiten
    { key = "takeHit", mask = 0x8 + 0x20 + 0x80 + 0x200 },       -- im Nah- oder Fernkampf getroffen werden
    { key = "dealHelpful", mask = 0x400 + 0x4000 },              -- eigene hilfreiche Fähigkeiten und Zauber
    { key = "dealHarmful", mask = 0x1000 + 0x10000 + 0x40000 },  -- eigene schädliche Fähigkeiten, Zauber, Wirkungen über Zeit
    { key = "takeSpell", mask = 0x800 + 0x2000 + 0x8000 + 0x20000 + 0x80000 + 0x100000 },
    { key = "kill", mask = 0x2 },
}

-- Überschneiden sich zwei Bitmasken? Ohne bit-Bibliothek (wie RaceEffects.ClassFits); negative Masken als 32 Bit.
local function Overlaps(mask, flags)
    mask, flags = Num(mask) or 0, Num(flags) or 0
    if mask < 0 then mask = mask + 4294967296 end
    local b = 1
    while b <= flags do
        if flags % (b * 2) >= b and mask % (b * 2) >= b then return true end
        b = b * 2
    end
    return false
end
ItemEffects.Overlaps = Overlaps

function ItemEffects.Of(item)
    local list = Core.ClientData and Core.ClientData.ItemEffects and Core.ClientData.ItemEffects(item)
    if not list then return nil end
    local out = { equip = {}, use = {}, hit = {} }
    for _, e in ipairs(list) do
        local bucket = out[e.kind]
        if bucket then bucket[#bucket + 1] = e end
    end
    return out
end

-- Heilung neben reinem Zauberschaden (19.12.2026, F2.1a/F2.1b): Zauberschaden zählt als SPELL, und SPELL heilt in der
-- Bewertung mit (Zaubermacht). Damit der Schadensanteil nicht doppelt in die Heilung eingeht, zählt als HEAL nur der
-- Überschuss der Heilung über den Schaden. Eine Regel für Anlegen-Zauber (ToItemStats), die Werte des Teils selbst
-- (Knowledge, GetItemStats: „+33 Heilung, +11 Zauberschaden“ » HEAL 22, SPELL 11) und geschätzte Zufallswürfe
-- (ClientData.SuffixRolls). Beträge ohne Vorzeichen → Anteil der Heilung, der als HEAL zählt (0 = keiner: der Schaden
-- ist mindestens so groß wie die Heilung). Nicht für Zaubermacht (ITEM_MOD_SPELL_POWER): die addiert sich wirklich.
function ItemEffects.HealSurplus(heal, damage)
    heal, damage = Num(heal) or 0, Num(damage) or 0
    if heal <= 0 then return 0 end
    if damage <= 0 then return heal end
    if heal > damage then return heal - damage end
    return 0
end

function ItemEffects.ToItemStats(effects, stats, rest)
    stats, rest = stats or {}, rest or {}
    local damage, heal = 0, 0
    for _, e in ipairs(effects or {}) do
        local v = Num(e.value)
        local key
        if v and not e.percent then
            if e.school then
                key = e.key == "spellDamage" and ItemEffects.SCHOOL_SPELL[e.school]
                    or ItemEffects.SCHOOL_KEYS[e.key] and ItemEffects.SCHOOL_KEYS[e.key][e.school] or nil
            else
                key = ItemEffects.ITEM_KEYS[e.key]
            end
        end
        if key == "SPELL" then
            damage = damage + v
        elseif key == "HEAL" then
            heal = heal + v
        elseif key then
            stats[key] = (stats[key] or 0) + v
        else
            rest[#rest + 1] = e
        end
    end
    if damage ~= 0 then stats.SPELL = (stats.SPELL or 0) + damage end
    -- mit Vorzeichen (ein Setbonus, der wegfällt): dieselbe Regel auf den Beträgen
    local sign = (damage < 0 or (damage == 0 and heal < 0)) and -1 or 1
    local d, h = damage * sign, heal * sign
    local part = ItemEffects.HealSurplus(h, d)
    if part ~= 0 then stats.HEAL = (stats.HEAL or 0) + sign * part end
    return stats, rest
end

function ItemEffects.EquipStats(item)
    local fx = ItemEffects.Of(item)
    if not fx or #fx.equip == 0 then return nil end
    local stats, rest = {}, {}
    -- je Zauber für sich (die Regel Zauberschaden + Heilung gilt im selben Zauber)
    for _, e in ipairs(fx.equip) do
        if e.effect then ItemEffects.ToItemStats(e.effect.effects, stats, rest) end
    end
    return stats, rest, fx.equip
end

function ItemEffects.Uptime(duration, cooldown, fight, pause)
    duration, cooldown, fight = Num(duration) or 0, Num(cooldown) or 0, Num(fight) or 0
    pause = math.max(Num(pause) or 0, 0)
    if duration == 0 or fight <= 0 then return 0 end
    if duration < 0 or cooldown <= 0 then return 1 end   -- bis zum Abbrechen bzw. ohne Abklingzeit: immer an
    if cooldown <= fight then return math.min(1, duration / cooldown) end
    return math.min(1, math.min(duration, fight) / fight * math.min(1, (fight + pause) / cooldown))
end

function ItemEffects.UsesPerSecond(cooldown, fight, pause)
    cooldown, fight = Num(cooldown) or 0, Num(fight) or 0
    pause = math.max(Num(pause) or 0, 0)
    if cooldown <= 0 or fight <= 0 then return nil end
    if cooldown <= fight then return 1 / cooldown end
    return math.min(1, (fight + pause) / cooldown) / fight
end

function ItemEffects.ProcRate(rate, events)
    if type(rate) ~= "table" then return nil, "server" end
    events = events or {}
    local chance, ppm, icd = Num(rate.chance) or 0, Num(rate.ppm), math.max(Num(rate.icd) or 0, 0)
    local per, known = 0, false
    for _, ev in ipairs(ItemEffects.EVENTS) do
        if Overlaps(rate.mask, ev.mask) then
            local n = Num(events[ev.key])
            if n then
                known = true
                per = per + math.max(n, 0)
            end
        end
    end
    local procs
    if ppm and ppm > 0 then
        if not known then return nil, "event" end
        procs = per > 0 and ppm / 60 or 0
    elseif chance > 0 and chance <= 100 then
        if not known then return nil, "event" end
        procs = per * chance / 100
    else
        return nil, "server"
    end
    if procs > 0 and icd > 0 then procs = 1 / (icd + 1 / procs) end
    return procs
end

function ItemEffects.ProcUptime(perSecond, duration)
    perSecond, duration = Num(perSecond) or 0, Num(duration) or 0
    if perSecond <= 0 or duration == 0 then return 0 end
    if duration < 0 then return 1 end
    return 1 - math.exp(-perSecond * duration)
end

-- Wirkungen eines Zaubers mit Faktor in out.effects und – je Zauber für sich – als Gegenstandswerte in out.stats bzw.
-- out.rest; Schaden (Effect 2) und Heilung (10) je Sekunde dazu
local function AddSpell(out, kind, effect, factor, perSecond)
    local list = {}
    for _, x in ipairs(effect.effects or {}) do
        list[#list + 1] = { key = x.key, value = (Num(x.value) or 0) * factor, percent = x.percent,
            power = x.power, school = x.school, skill = x.skill, spell = effect.spell, kind = kind }
        out.effects[#out.effects + 1] = list[#list]
    end
    ItemEffects.ToItemStats(list, out.stats, out.rest)
    for _, d in ipairs(effect.direct or {}) do
        local v = (Num(d.value) or 0) * (perSecond or 0)
        if d.effect == 2 then out.dps = out.dps + v elseif d.effect == 10 then out.hps = out.hps + v end
    end
end

local function Readable(effect)
    if not effect then return false end
    if #(effect.effects or {}) > 0 then return true end
    for _, d in ipairs(effect.direct or {}) do if d.effect == 2 or d.effect == 10 then return true end end
    return false
end

function ItemEffects.Average(item, opts)
    local fx = ItemEffects.Of(item)
    if not fx then return nil end
    opts = opts or {}
    local fight, pause, events = Num(opts.fight) or 60, Num(opts.pause) or 0, opts.events or {}
    local out = { effects = {}, stats = {}, rest = {}, dps = 0, hps = 0, unrated = {} }
    local function Unrated(kind, spell, reason) out.unrated[#out.unrated + 1] = { kind = kind, spell = spell, reason = reason } end
    for _, e in ipairs(fx.use) do
        local effect = e.effect
        -- Schaden bzw. Heilung beim Benutzen je Kampfsekunde (Review Paket 5: vorher „nicht bewertet“)
        local uses = ItemEffects.UsesPerSecond(e.cd, fight, pause)
        local direct = false
        for _, d in ipairs(effect and effect.direct or {}) do
            if d.effect == 2 or d.effect == 10 then direct = true end
        end
        if effect and (#effect.effects > 0 or (direct and uses)) then
            AddSpell(out, "use", effect, ItemEffects.Uptime(effect.duration, e.cd, fight, pause), uses)
        else
            Unrated("use", e.spell, "effect")
        end
        -- ein Benutzen-Buff mit Proc-Aura: der Proc ist nicht gemittelt (nicht still weg)
        if effect and #effect.triggers > 0 then Unrated("use", e.spell, "proc") end
    end
    -- Procs der Anlegen-Zauber (Aura 42) und Treffer-Effekte
    local function Proc(kind, spell, rate, targets)
        local per, why = ItemEffects.ProcRate(rate, events)
        if not per then return Unrated(kind, spell, why) end
        local any = false
        for _, target in ipairs(targets) do
            if Readable(target) then
                any = true
                AddSpell(out, kind, target, ItemEffects.ProcUptime(per, target.duration), per)
            end
        end
        if not any then Unrated(kind, spell, "effect") end
    end
    for _, e in ipairs(fx.equip) do
        local effect = e.effect
        if effect and #effect.triggers > 0 then
            local targets = {}
            for _, id in ipairs(effect.triggers) do
                local t = Core.ClientData.ItemSpell(id)
                if t then targets[#targets + 1] = t end
            end
            Proc("proc", e.spell, effect.rate, targets)
        end
    end
    for _, e in ipairs(fx.hit) do
        if e.effect then Proc("hit", e.spell, e.effect.rate, { e.effect }) end
    end
    return out
end
