local _, ns = ...
local Core = ezCore
local L = ns.L

--[[
    Bewertung aus der Wirkung auf dich (29.11.2026). Anlass: Spieltest des Nutzers mit einem Paladin (Schutz, Stufe 16–18,
    „Schutz – Leveln“): für die „Treter des Golembeschützers“ (122 Rüstung, +50 Rüstung, +5 Stärke) gegen angelegte
    „Brünierte Stiefel“ (117 Rüstung, +2 Stärke, +4 Ausdauer) stand „−2,1 %“, darunter „Gesundheit −4,6 %, erlittener
    Nahkampfschaden −1,6 %, eigener Nahkampfschaden +1,4 %“. Wörtlich: „das sieht falsch aus (charakter paladin)“, „die
    ezgear logik scheint unvollständig zu sein“, „für alle klassen... volständig“. Gewählt: Prozentzahl „Wirkung auf dich
    (Empfohlen)“, ohne ezTalent unter Stufe 60 „Leveln“ (Wortlaut im ROADMAP-Index). Herleitung: docs/ezgear-bewertung.md.

    Grundsatz: Das Urteil ist die gewichtete Summe der Wirkung auf dich – dieselben Bestandteile wie die Zeile „Für dich“.
      1. Aus den eigenen, offen gelesenen Werten (ezCore.PlayerStats) rechnet Value.Partials je Wert-Schlüssel, um wie
         viel Prozent ein Punkt die Bestandteile ändert: health (Gesundheit), taken (erlittener Schaden), melee, ranged,
         spell (eigener Schaden nach Art), heal (Heilung), mana (Mana für einen Kampf).
      2. Die Prioritäten der Spielweise (Value.Goals) kommen aus ezTalents Rechenmodell (GearAdvice().goals), sonst aus
         Weights.GOALS je Rolle. Beim Leveln (solo) zählt die Kampfdauer: Sie ist 1 ÷ eigener Schaden, also sinkt der
         erlittene Schaden je Kampf um den Schadensgewinn, und ein Manavorrat reicht für mehr Kämpfe.
      3. Value.Combine macht daraus ein Gewicht je Schlüssel: w = Σ ĝ · s · p (ĝ normiert über die Bestandteile, die es
         gibt und die mindestens Value.MIN_GOAL wiegen; s = −1 beim erlittenen Schaden). Score.Of bleibt Σ w × Wert – die
         Zahl im Tooltip ist damit die gewichtete Wirkung in Prozent.
    Werte ohne eigene Formel (Gesundheitsregeneration, Widerstände …) kommen über eine Brücke aus der Tabelle der Stufe
    (Level.Adapt), umgerechnet über einen gemeinsamen Grundwert. Ohne lesbare Grundlage, mit einer Pawn-Skala oder ohne
    Gesundheit gilt der bisherige Weg (Level.Adapt) – nichts davon ist entfernt.

    Quelle je Formel (Leitlinie 11): der Client über ezCore.PlayerStats (Gesundheit, Gesundheit je Ausdauer, Rüstung,
    C_PaperDollInfo.GetArmorEffectiveness über Level.Mitigation, Waffenschaden, Angriffskraft je Stärke bzw.
    Beweglichkeit, Krit je Beweglichkeit bzw. Intelligenz, Ausweichen, Parieren, Blocken, Blockwert, Treffer, Tempo, Mana,
    Regeneration aus Willenskraft, Blizzards Konstanten) und ezCore.SpellValue (Koeffizient und Schaden je Sekunde der
    eigenen Hauptzauber). ANNAHMEN (geschätzt, nur wo der Client nichts sagt; die Grundlage merkt sie in assumed, die
    Umschalt-Zeile nennt sie über Value.ASSUME): unten in den Konstanten. Der Faktor der Rüstung der Gegenstände
    (Gestalt, Talente wie Zähigkeit) ist gemessen: Rüstung laut UnitArmor ohne den Anteil der Beweglichkeit, geteilt
    durch die Rüstung der angelegten Teile (Value.ArmorTimes; sonst die Gestalt laut Level.FormTimes).

      Value.Refresh()                    liest die eigenen Werte neu (nie im Kampf, nie gesperrt) und meldet ns.Changed nur,
                                         wenn sich ein Teilwert um mehr als Value.EPS geändert hat → true, wenn neu
      Value.Basis()                      → Grundlage { stamp, partials, has, level, class, at, source ("live" | "saved") }
                                         | nil (noch nie gelesen und nichts gespeichert; neu versucht höchstens alle
                                         Value.RETRY Sekunden, die Ereignisse in Core.lua lesen sofort)
      Value.Partials(snap, ctx)          → partials { [Schlüssel] = { [Bestandteil] = % je Punkt } }, has { [Bestandteil]
                                         = true }, assumed { Name = true }
      Value.Goals(key, level, class, talent) → Prioritäten { health, taken, melee, ranged, spell, heal, mana }, solo?
      Value.Combine(partials, has, goals, solo, adapted) → Gewichte, meta | nil
      Value.WeightsFor(key, adapted)     → Gewichte des Spielers (dieselbe Tabelle, solange sich nichts ändert) | nil
      Value.ForChar(own, key, class, level, goals, adapted) → Gewichte eines Twinks aus seiner gespeicherten Grundlage | nil
      Value.Saved(own, class, level, held) → gespeicherte Grundlage, wenn Version, Klasse und Stufe passen | nil; held
                                         (Kampf, Sperre): auch bis zu Value.HOLD_LEVELS Stufen darunter
      Value.Meta(weights)                → meta { goals (normiert), solo, partials, bridged, source, at } | nil
      Value.EffectOf(diff, meta)         → { [Bestandteil] = % } wie im Urteil (beim Leveln je Kampf; "bridge" = die
                                         übrigen Werte aus der Tabelle der Stufe, schon gewichtet), Reihenfolge, Summe
      Value.SourceText(meta)             → Umschalt-Zeile: Gewichtung, Leveln, Grundlage, Annahmen
      Value.Forget()                     vergisst Grundlage und Zwischenspeicher (Prüfungen)
]]

local Value = {}
ns.Value = Value

Value.VERSION = 2               -- gespeicherte Grundlage (char.own); 2 seit dem Review vom 29.11.2026 (Einträge mit 0,
                                -- gemessener Rüstungsfaktor, Talente auf Werte)
Value.EPS = 0.02                -- relative Änderung eines Teilwerts, ab der neu gewichtet wird
Value.MIN_GOAL = 0.05           -- Bestandteile mit kleinerem Gewicht zählen nicht
Value.STEP = 10                 -- Schritt für Rüstung und die Umrechnungen des Clients
Value.SPELLS = 3                -- so viele Hauptzauber je Art (die mit dem meisten Schaden bzw. der meisten Heilung je Sekunde)
Value.EFFECT_MIN = 0.05         -- darunter steht der Bestandteil nicht in der Zeile
Value.RETRY = 5                 -- Sekunden bis zum nächsten Leseversuch ohne Grundlage (sonst läse jeder Vergleich neu)
Value.ARMOR_TIMES = { min = 0.98, max = 6 }   -- glaubhafter Bereich des gemessenen Rüstungsfaktors (Terrorbär 4,6)
Value.PRIMARY = { STRENGTH = "str", AGILITY = "agi", STAMINA = "sta", INTELLECT = "int", SPIRIT = "spi" }
-- Annahme → Text in der Umschalt-Zeile (ASSUME_<Text>)
Value.ASSUME = { HIT_SHARE = "HIT", ARMOR_PER_AGI = "ARMOR_AGI", BLOCK_PER_STRENGTH = "BLOCK_STR",
    ATTACK_POWER_MAGIC_NUMBER = "AP_DPS", BASE_MISS_CHANCE_PHYSICAL = "HIT_CAP", BASE_MISS_CHANCE_SPELL = "HIT_CAP",
    MANA_PER_INTELLECT = "MANA_INT", GetAttackPowerForStat1 = "AP_STAT", GetAttackPowerForStat2 = "AP_STAT",
    GetRangedAttackPowerForStat2 = "AP_STAT", GetCritChanceFromStat2 = "CRIT_STAT", GetSpellCritChanceFromStat4 = "CRIT_STAT" }
Value.COMPONENTS = { "health", "taken", "melee", "ranged", "spell", "heal", "mana" }
Value.DEALT = { "melee", "ranged", "spell" }
-- ANNAHMEN
Value.FIGHT = { solo = 30, group = 60 }   -- Sekunden je Kampf: allein, in der Gruppe (Mana je Kampf)
Value.DOWNTIME = 10             -- Sekunden Pause zwischen zwei Kämpfen beim Leveln (Regeneration außerhalb des Kampfes)
Value.PHYSICAL = 0.8            -- Anteil körperlichen Schadens am erlittenen (wie Level.PHYSICAL)
Value.ENEMY_MISS = 5            -- Grundchance eines Gegners der eigenen Stufe, zu verfehlen
Value.HIT_SHARE = 0.05          -- Treffer eines Gegners als Anteil der eigenen Gesundheit (für Blockwert)
Value.ARMOR_PER_AGI = 2         -- Rüstung je Beweglichkeit
Value.OFFHAND = 0.5             -- Schildhand-Waffe: halber Schaden
Value.DUAL_MISS = 19            -- mehr Verfehlen weißer Schläge mit zwei Waffen
Value.WHITE_SHARE = 0.7         -- Anteil weißer Schläge am Nahkampfschaden mit zwei Waffen
Value.CRIT_PHYS, Value.CRIT_SPELL = 2, 1.5   -- Faktor eines kritischen Treffers (ohne Talente)
Value.MISS = { phys = 5, spell = 4, spellMin = 1 }   -- Rückfall, wenn BASE_MISS_CHANCE_* fehlt
Value.APM = 14                  -- Rückfall für ATTACK_POWER_MAGIC_NUMBER (Angriffskraft je Schaden pro Sekunde)
Value.MANA_PER_INT = 15         -- Rückfall für MANA_PER_INTELLECT
Value.BV_PER_STR = 0.05         -- Rückfall für BLOCK_PER_STRENGTH (Blockwert je Stärke)
Value.AP_PER_STR = { WARRIOR = 2, PALADIN = 2, SHAMAN = 2, DRUID = 2 }   -- Rückfall, sonst 1 (wie ezTalents Modell)
Value.AP_PER_AGI = { ROGUE = 1, HUNTER = 1, DRUID = 1 }                  -- Rückfall, sonst 0
Value.CRIT_PER_AGI = { ROGUE = 1 / 29, HUNTER = 1 / 53 }                 -- Rückfall, sonst 1/20
Value.CRIT_PER_INT = { PALADIN = 1 / 54 }                                -- Rückfall, sonst 1/60
Value.MANA_CLASSES = { PALADIN = true, SHAMAN = true, HUNTER = true, PRIEST = true, MAGE = true, WARLOCK = true, DRUID = true }

local Level = ns.Level
local basis, stamp, lastTry = nil, 0, nil
local cached = {}               -- [Schlüssel der Lage] = Gewichte
local metaOf = setmetatable({}, { __mode = "k" })

-- Zahl oder nil: zuerst auf geheim geprüft (Leitlinie 6), dann kein NaN
local function N(v)
    if Core.IsSecret(v) or type(v) ~= "number" or v ~= v then return nil end
    return v
end
local function Round(v, d) local m = 10 ^ (d or 4) return math.floor(v * m + 0.5) / m end

local function Dps(min, max, speed)
    min, max, speed = N(min), N(max), N(speed)
    if not (min and max and speed and speed > 0) then return nil end
    local v = (min + max) / 2 / speed
    return v > 0 and v or nil
end

-- Konstante des Clients oder Rückfall (merkt die Annahme)
local function Const(assumed, name, index, fallback)
    local P = Core.PlayerStats
    local v, source = fallback, "assumption"
    if P and P.Constant then v, source = P.Constant(name, index, fallback) end
    if source ~= "client" then assumed[name] = true end
    return v
end

-- Anstieg je Punkt laut Client oder Rückfall (merkt die Annahme)
local function Slope(assumed, fn, stat, fallback)
    local P = Core.PlayerStats
    local v = P and P.Slope and P.Slope(fn, stat, nil, Value.STEP) or nil
    if v == nil then
        assumed[fn .. stat] = true
        return fallback
    end
    return v
end

-- Hauptzauber einer Art ("damage" | "heal"): die bis zu Value.SPELLS bekannten Zauber (höchster Rang) mit dem meisten
-- Schaden bzw. der meisten Heilung je Sekunde → Liste { { id, sp, time, dps } }
function Value.MainSpells(kind)
    local S, V = Core.Spells, Core.SpellValue
    local list = {}
    if not (S and S.ForEachKnown and V and V.Coef and V.Of) then return list end
    S.ForEachKnown(function(entry)
        local id = type(entry) == "table" and entry.maxID or nil
        local coef = id and V.Coef(id)
        if coef and coef.kind == kind and (coef.sp or 0) > 0 and N(coef.time) and coef.time > 0 then
            local row = V.Of(id)
            if row and N(row.dps) and row.dps > 0 then
                list[#list + 1] = { id = id, sp = coef.sp, time = coef.time, dps = row.dps }
            end
        end
    end)
    table.sort(list, function(a, b) return a.dps > b.dps end)
    for i = #list, Value.SPELLS + 1, -1 do list[i] = nil end
    return list
end

-- Anteil eines Punkts Zaubermacht bzw. Heilung am Schaden bzw. an der Heilung der Hauptzauber in Prozent → Zahl oder nil
local function PowerShare(kind)
    local spells = Value.MainSpells(kind)
    local gain, total = 0, 0
    for _, s in ipairs(spells) do
        gain = gain + s.sp / s.time
        total = total + s.dps
    end
    if total <= 0 then return nil end
    return 100 * gain / total
end

--[[
    Value.Partials(snap, ctx): je Schlüssel die Änderung in Prozent je +1.
    ctx = { level, attacker (Stufe des Gegners), class, armorMul (Rüstung der Gegenstände zählt so vielfach: Bär, Talente),
            critPhys, critSpell (Talent-Faktor auf kritischen Schaden, 1 ohne), mul = { str, agi, sta, int, spi } (Talente
            auf Werte, ein Punkt vom Gegenstand zählt so vielfach), manaUser, solo }
    Ein Wert, dessen Formel gilt, aber gerade nichts bringt (Treffer über der Obergrenze), steht mit 0 da – er kommt dann
    nicht über die Brücke.
]]
function Value.Partials(snap, ctx)
    local p, has, assumed = {}, {}, {}
    local function Add(key, comp, v)
        v = N(v)
        if not v or v == 0 or math.abs(v) > 1e6 then return end
        p[key] = p[key] or {}
        p[key][comp] = (p[key][comp] or 0) + v
    end
    local function Zero(key, comp)
        p[key] = p[key] or {}
        p[key][comp] = p[key][comp] or 0
    end
    local level = N(ctx.level)
    local diff = math.max(0, math.min(3, (N(ctx.attacker) or level or 0) - (level or 0)))
    local stat = type(snap.stat) == "table" and snap.stat or {}
    local function Eff(i) return type(stat[i]) == "table" and N(stat[i].eff) or nil end

    -- Gesundheit
    local health = N(snap.health)
    local perSta = N(snap.hpPerSta) or Level.HEALTH_PER_STAMINA
    if health and health > 0 then
        has.health = true
        Add("STAMINA", "health", 100 * perSta / health)
    end

    -- erlittener Schaden: Rüstung, Ausweichen, Parieren, Blocken, Blockwert, Verteidigung
    local phys = Value.PHYSICAL
    local armor = type(snap.armor) == "table" and N(snap.armor.eff) or nil
    local pDodge, pParry, pBlock = 0, 0, 0
    if armor and level then
        local before = Level.Mitigation(armor, level + diff)
        local after = Level.Mitigation(armor + Value.STEP * (ctx.armorMul or 1), level + diff)
        if before and after and before < 1 then
            has.taken = true
            Add("ARMOR", "taken", phys * ((1 - after) / (1 - before) - 1) * 100 / Value.STEP)
        end
    end
    local dodge, parry, block = N(snap.dodge) or 0, N(snap.parry) or 0, N(snap.block) or 0
    local avoid = Value.ENEMY_MISS + dodge + parry
    if avoid < 95 and (snap.dodge ~= nil) then
        has.taken = true
        pDodge = -phys * 100 / (100 - avoid)
        Add("DODGE", "taken", pDodge)
        if parry > 0 then
            pParry = pDodge
            Add("PARRY", "taken", pParry)
        end
    end
    local bv = N(snap.shieldBlock)
    if block > 0 and bv and bv > 0 and health and health > 0 then
        local hit = health * Value.HIT_SHARE
        assumed.HIT_SHARE = true
        local beta = math.min(1, bv / hit)
        pBlock = -phys * 100 * beta / (100 - block * beta)
        Add("BLOCK", "taken", pBlock)
        if bv < hit then
            local perPoint = -phys * (block / 100) / hit * 100 / (1 - block / 100 * beta)
            Add("BLOCKVALUE", "taken", perPoint)
            -- Blizzards Konstante: ab 1 als Stärke je Blockwert gelesen, darunter als Blockwert je Stärke
            local c = Const(assumed, "BLOCK_PER_STRENGTH", nil, 1 / Value.BV_PER_STR)
            Add("STRENGTH", "taken", perPoint * (c >= 1 and 1 / c or c))
        else
            Zero("BLOCKVALUE", "taken")   -- blockt schon ganze Treffer: mehr bringt nichts (nicht über die Brücke)
        end
    end
    if pDodge ~= 0 then
        -- Verteidigung: je Punkt 0,04 % auf Verfehlen, Ausweichen und – wo es sie gibt – Parieren und Blocken
        Add("DEFENSE", "taken", 0.04 * (2 * pDodge + pParry + pBlock))
    end

    -- eigener Nahkampfschaden
    local apm = Const(assumed, "ATTACK_POWER_MAGIC_NUMBER", nil, Value.APM)
    local m = type(snap.melee) == "table" and snap.melee or {}
    local mh = Dps(m.mhMin, m.mhMax, m.mhSpeed)
    local oh = (N(m.ohMax) or 0) > 0 and Dps(m.ohMin, m.ohMax, m.ohSpeed) or nil
    local class = ctx.class or ""
    local critPerAgi = Slope(assumed, "GetCritChanceFromStat", 2, Value.CRIT_PER_AGI[class] or 1 / 20)
    if mh then
        local dps = mh + (oh or 0)
        has.melee = true
        local pAP = 100 * (1 + (oh and Value.OFFHAND or 0)) / apm / dps
        Add("AP", "melee", pAP)
        Add("STRENGTH", "melee", Slope(assumed, "GetAttackPowerForStat", 1, Value.AP_PER_STR[class] or 1) * pAP)
        Add("AGILITY", "melee", Slope(assumed, "GetAttackPowerForStat", 2, Value.AP_PER_AGI[class] or 0) * pAP)
        local kappa = 1 + (Value.CRIT_PHYS - 1) * (ctx.critPhys or 1)
        local crit = N(snap.crit) or 0
        local pCrit = 100 * (kappa - 1) / (100 + crit * (kappa - 1))
        Add("CRIT", "melee", pCrit)
        Add("AGILITY", "melee", critPerAgi * pCrit)
        local miss = Const(assumed, "BASE_MISS_CHANCE_PHYSICAL", diff, Value.MISS.phys)
            + (oh and Value.DUAL_MISS * Value.WHITE_SHARE or 0)
        local hit = N(snap.hit) or 0
        if hit < miss then Add("HIT", "melee", 100 / (100 - (miss - hit))) else Zero("HIT", "melee") end
        local haste = type(snap.haste) == "table" and N(snap.haste.melee) or 0
        Add("HASTE", "melee", 100 / (100 + haste))
        Add("MELEEDPS", "melee", 100 / dps)
    end

    -- eigener Fernkampfschaden
    local r = type(snap.ranged) == "table" and snap.ranged or {}
    local rdps = Dps(r.min, r.max, r.speed)
    if rdps then
        has.ranged = true
        local pRAP = 100 / apm / rdps
        Add("RAP", "ranged", pRAP)
        Add("AGILITY", "ranged", Slope(assumed, "GetRangedAttackPowerForStat", 2, class == "HUNTER" and 2 or 1) * pRAP)
        local kappa = 1 + (Value.CRIT_PHYS - 1) * (ctx.critPhys or 1)
        local crit = N(snap.rangedCrit) or 0
        local pCrit = 100 * (kappa - 1) / (100 + crit * (kappa - 1))
        Add("CRIT", "ranged", pCrit)
        Add("AGILITY", "ranged", critPerAgi * pCrit)
        local miss = Const(assumed, "BASE_MISS_CHANCE_PHYSICAL", diff, Value.MISS.phys)
        local hit = N(snap.rangedHit) or 0
        if hit < miss then Add("HIT", "ranged", 100 / (100 - (miss - hit))) else Zero("HIT", "ranged") end
        local haste = type(snap.haste) == "table" and N(snap.haste.ranged) or 0
        Add("HASTE", "ranged", 100 / (100 + haste))
        Add("RANGEDDPS", "ranged", 100 / rdps)
    end

    -- eigener Zauberschaden und Heilung (über die Hauptzauber)
    local kappaS = 1 + (Value.CRIT_SPELL - 1) * (ctx.critSpell or 1)
    local spellCrit = N(snap.spellCrit) or 0
    local pSpellCrit = 100 * (kappaS - 1) / (100 + spellCrit * (kappaS - 1))
    local critPerInt = Slope(assumed, "GetSpellCritChanceFromStat", 4, Value.CRIT_PER_INT[class] or 1 / 60)
    local spellHaste = type(snap.haste) == "table" and N(snap.haste.spell) or 0
    local spellShare = PowerShare("damage")
    if spellShare then
        has.spell = true
        Add("SPELL", "spell", spellShare)
        Add("SPELLCRIT", "spell", pSpellCrit)
        Add("INTELLECT", "spell", critPerInt * pSpellCrit)
        local miss = Const(assumed, "BASE_MISS_CHANCE_SPELL", diff, Value.MISS.spell)
        local hit = N(snap.spellHit) or 0
        if miss - hit > Value.MISS.spellMin then Add("SPELLHIT", "spell", 100 / (100 - (miss - hit)))
        else Zero("SPELLHIT", "spell") end
        Add("HASTE", "spell", 100 / (100 + spellHaste))
    end
    local healShare = PowerShare("heal")
    if healShare then
        has.heal = true
        Add("HEAL", "heal", healShare)
        Add("SPELL", "heal", healShare)          -- Zaubermacht heilt mit (wie ezTalents Modell für Heiler)
        Add("SPELLCRIT", "heal", pSpellCrit)
        Add("INTELLECT", "heal", critPerInt * pSpellCrit)
        Add("HASTE", "heal", 100 / (100 + spellHaste))
    end

    -- Mana für einen Kampf (beim Leveln samt Pause davor)
    local mana = N(snap.mana)
    if ctx.manaUser and mana and mana > 0 then
        has.mana = true
        local fight = ctx.solo and Value.FIGHT.solo or Value.FIGHT.group
        local pause = ctx.solo and Value.DOWNTIME or 0
        local regen = type(snap.regen) == "table" and snap.regen or {}
        local pool = mana + (N(regen.casting) or 0) * fight + (ctx.solo and (N(regen.base) or 0) * pause or 0)
        Add("INTELLECT", "mana", 100 * Const(assumed, "MANA_PER_INTELLECT", nil, Value.MANA_PER_INT) / pool)
        local spirit, fromSpirit = Eff(5), type(snap.spiritRegen) == "table" and snap.spiritRegen or {}
        if spirit and spirit > 0 then
            local combat, out = (N(fromSpirit.combat) or 0) / spirit, (N(fromSpirit.out) or 0) / spirit
            Add("SPIRIT", "mana", 100 * (combat * fight + out * pause) / pool)
        end
        Add("MP5", "mana", 100 * (fight + pause) / 5 / pool)
    end

    -- Beweglichkeit schützt auch: Ausweichen (Client) und Rüstung (Annahme)
    local agi = Eff(2)
    if agi and agi > 0 and pDodge ~= 0 and N(snap.dodgeFromAgi) then Add("AGILITY", "taken", snap.dodgeFromAgi / agi * pDodge) end
    if p.ARMOR and p.ARMOR.taken then
        assumed.ARMOR_PER_AGI = true
        Add("AGILITY", "taken", Value.ARMOR_PER_AGI * p.ARMOR.taken / (ctx.armorMul or 1))
    end
    local str = Eff(1)
    if str and str > 0 and pParry ~= 0 and N(snap.parryFromStr) and snap.parryFromStr > 0 then
        Add("STRENGTH", "taken", snap.parryFromStr / str * pParry)
    end
    -- Talente auf Werte (+10 % Stärke …): ein Punkt vom Gegenstand zählt so vielfach
    for key, short in pairs(Value.PRIMARY) do
        local m = type(ctx.mul) == "table" and N(ctx.mul[short]) or nil
        if m and m ~= 1 and p[key] then
            for c, v in pairs(p[key]) do p[key][c] = v * m end
        end
    end
    return p, has, assumed
end

-- Schlüssel, die Value.Partials kennt (alle anderen kommen über die Brücke)
Value.KEYS = { STAMINA = true, ARMOR = true, DODGE = true, PARRY = true, BLOCK = true, BLOCKVALUE = true, DEFENSE = true,
    AP = true, RAP = true, STRENGTH = true, AGILITY = true, CRIT = true, HIT = true, HASTE = true, MELEEDPS = true,
    RANGEDDPS = true, SPELL = true, HEAL = true, SPELLCRIT = true, SPELLHIT = true, INTELLECT = true, SPIRIT = true, MP5 = true }

---------------------------------------------------------------------------
-- Prioritäten
---------------------------------------------------------------------------

-- Profil der Rolle: Schlüssel der Standardtabelle („PALADIN_TANK“) bzw. Rolle und Reichweite aus ezTalent
local DPS_PROFILE = { PRIEST = "caster", MAGE = "caster", WARLOCK = "caster", HUNTER = "ranged" }
function Value.Profile(defKey, talent)
    if type(talent) == "table" then
        if talent.role == "tank" then return "tank" end
        if talent.role == "healer" then return "healer" end
        if talent.range == "caster" then return "caster" end
        if talent.range == "ranged" then return "ranged" end
        return "melee"
    end
    local class, role = tostring(defKey or ""):match("^(%u+)_(%u+)$")
    if not class then return nil end
    if role == "TANK" then return "tank" end
    if role == "HEAL" then return "healer" end
    if role == "CASTER" then return "caster" end
    if role == "MELEE" then return "melee" end
    return DPS_PROFILE[class] or "melee"
end

-- Bestandteile einer Prioritäten-Tabelle (ezTalent: dealt = { melee | ranged | spell }; GOALS: flach)
local function Flat(g)
    local out = {}
    if type(g) ~= "table" then return out end
    for _, c in ipairs(Value.COMPONENTS) do
        if N(g[c]) then out[c] = g[c] end
    end
    if type(g.dealt) == "table" then
        for _, c in ipairs(Value.DEALT) do
            if N(g.dealt[c]) then out[c] = g.dealt[c] end
        end
    end
    return out
end

--[[
    Value.Goals(key, level, class, talent) → Prioritäten (flach), solo?, profil
      key = "TALENT" (ezTalent: talent.goals, sonst nach Rolle) oder "DEF:<Klasse>_<Rolle>"; PAWN: nil.
      solo: ezTalent sagt es (goals.solo bzw. styleKey "solo"); ohne diese Angabe gilt unter Stufe 60 „Leveln“
      (Entscheidung des Nutzers vom 29.11.2026).
]]
function Value.Goals(key, level, class, talent)
    if type(key) ~= "string" or key:sub(1, 5) == "PAWN:" then return nil end
    local defKey = key:match("^DEF:(.+)$")
    local useTalent = key == "TALENT" and type(talent) == "table"
    local profile = Value.Profile(defKey, useTalent and talent or nil)
    if not profile then return nil end
    local solo
    if useTalent and type(talent.goals) == "table" then
        solo = talent.goals.solo == true or talent.styleKey == "solo"
        if not solo and talent.styleKey == nil and talent.goals.solo == nil then solo = (level or 60) < Level.TOP end
        local g = Flat(talent.goals)
        if next(g) then return Value.WithMana(g, class, profile), solo, profile end
    end
    if useTalent and talent.styleKey ~= nil then solo = talent.styleKey == "solo" end
    if solo == nil then solo = (level or 60) < Level.TOP end
    local row = ns.Weights.GOALS[profile]
    if not row then return nil end
    return Value.WithMana(Flat(solo and row.solo or row.base), class, profile), solo, profile
end

-- Mana zählt nur für Klassen mit Mana (Druide als Bär oder Katze nicht; wie ezTalents Modell)
function Value.WithMana(g, class, profile)
    if not Value.MANA_CLASSES[class or ""] or (class == "DRUID" and (profile == "tank" or profile == "melee")) then
        g.mana = nil
    end
    return g
end

---------------------------------------------------------------------------
-- Gewichte
---------------------------------------------------------------------------

-- Brücke: Gewicht aus der Tabelle der Stufe, umgerechnet über den Grundwert, den beide am stärksten führen
local BRIDGE_REF = { "STAMINA", "STRENGTH", "AGILITY", "INTELLECT" }
local function BridgeScale(weights, adapted)
    local best, scale
    for _, k in ipairs(BRIDGE_REF) do
        local a, w = N(adapted[k]), N(weights[k])
        if a and w and a > 0 and w > 0 and (not best or a > adapted[best]) then best, scale = k, w / a end
    end
    return scale
end

-- Bringt ein Teilwert etwas für die gewichteten Bestandteile (auch 0 laut Formel)? Sonst kommt er über die Brücke –
-- etwa der Zauberstab beim Zauberer (Fernkampf zählt dort nicht), die Nahkampfwaffe beim Jäger, Zaubermacht beim Tank
-- (Review 29.11.2026: sonst hätten sie gar kein Gewicht, wie vor dem 24.11.2026 der Bogen des Schurken)
local function Covered(row, norm)
    if type(row) ~= "table" then return false end
    for c in pairs(norm) do
        if row[c] ~= nil then return true end
    end
    return false
end

function Value.Combine(partials, has, goals, solo, adapted)
    if type(partials) ~= "table" or type(goals) ~= "table" or type(has) ~= "table" or not has.health then return nil end
    local comps, sum = {}, 0
    for _, c in ipairs(Value.COMPONENTS) do
        local g = N(goals[c])
        if g and g >= Value.MIN_GOAL and has[c] then
            comps[c] = g
            sum = sum + g
        end
    end
    if sum <= 0 then return nil end
    local norm = {}
    for c, g in pairs(comps) do norm[c] = g / sum end
    local dealtSum = 0
    for _, c in ipairs(Value.DEALT) do dealtSum = dealtSum + (comps[c] or 0) end
    local shares = {}
    for _, c in ipairs(Value.DEALT) do
        if comps[c] and dealtSum > 0 then shares[c] = comps[c] / dealtSum end
    end
    solo = solo == true and dealtSum > 0
    local weights = {}
    for key, row in pairs(partials) do
        local d = 0
        if solo then
            for c, share in pairs(shares) do d = d + share * (row[c] or 0) end
        end
        local w = 0
        for c, g in pairs(norm) do
            local v = row[c] or 0
            if solo and c == "taken" then v = v - d end
            if solo and c == "mana" then v = v + d end
            w = w + g * (c == "taken" and -v or v)
        end
        if w ~= 0 then weights[key] = Round(w, 5) end
    end
    local bridged, bridge = {}, {}
    if type(adapted) == "table" then
        local scale = BridgeScale(weights, adapted)
        if scale then
            for key, a in pairs(adapted) do
                if N(a) and a ~= 0 and weights[key] == nil and not Covered(partials[key], norm) then
                    weights[key] = Round(a * scale, 5)
                    bridged[#bridged + 1] = key
                    bridge[key] = weights[key]
                end
            end
        end
    end
    table.sort(bridged)
    metaOf[weights] = { goals = norm, solo = solo, shares = shares, partials = partials, bridged = bridged, bridge = bridge }
    return weights, metaOf[weights]
end

function Value.Meta(weights)
    return type(weights) == "table" and metaOf[weights] or nil
end

---------------------------------------------------------------------------
-- Grundlage des Spielers
---------------------------------------------------------------------------

-- Lage für die Teilwerte: Stufe, Klasse, Gegner, Rüstungs-Vielfaches, Talent-Faktoren, Mana, Leveln
function Value.Context(key, talent)
    local level = Level.Player()
    local class = ns.playerClass
    local _, solo, profile = Value.Goals(key, level, class, talent)
    local ctx = { level = level, attacker = level, class = class, solo = solo, profile = profile, mul = {},
        critPhys = 1, critSpell = 1, armorMul = Level.FormTimes() }
    -- Mana immer rechnen, wo die Klasse Mana hat: ob es zählt, sagen die Prioritäten (Value.WithMana)
    ctx.manaUser = Value.MANA_CLASSES[class or ""] == true
    -- Talente laut ezTalent (computed.gear.goals): Faktoren auf kritischen Schaden und auf Werte (1,1 = +10 %)
    local g = type(talent) == "table" and key == "TALENT" and type(talent.goals) == "table" and talent.goals or nil
    if g then
        if type(g.crit) == "table" then ctx.critPhys, ctx.critSpell = N(g.crit.phys) or 1, N(g.crit.spell) or 1 end
        if type(g.stat) == "table" then
            -- nur glaubhafte Faktoren (0,5 bis 2): ein Prozentwert (10 statt 1,1) verzehnfachte sonst den Wert
            for _, short in pairs(Value.PRIMARY) do
                local m = N(g.stat[short])
                if m and m >= 0.5 and m <= 2 then ctx.mul[short] = m end
            end
        end
    end
    return ctx
end

-- Rüstung der angelegten Teile laut Gegenstandswerten → Zahl | nil (ein Teil noch nicht gelesen)
function Value.ItemArmor()
    local sum = 0
    for _, slot in ipairs(ns.Score and ns.Score.WORN or {}) do
        local link = ns.Plain(ns.Call(GetInventoryItemLink, "player", slot))
        if type(link) == "string" then
            local stats = ns.Stats.Read(link)
            if type(stats) ~= "table" then return nil end
            sum = sum + (N(stats.ARMOR) or 0)
        end
    end
    return sum
end

-- Gemessener Faktor der Rüstung der Gegenstände (Gestalt, Zähigkeit, Pelzpanzer …): UnitArmor ohne den Anteil der
-- Beweglichkeit durch die Rüstung der angelegten Teile → Zahl | nil (nicht messbar oder unglaubhaft)
function Value.ArmorTimes(snap, assumed)
    local armor = type(snap.armor) == "table" and N(snap.armor.base) or nil
    local agi = type(snap.stat) == "table" and type(snap.stat[2]) == "table" and N(snap.stat[2].eff) or 0
    local items = Value.ItemArmor()
    if not (armor and items and items > 0) then return nil end
    local times = (armor - Value.ARMOR_PER_AGI * agi) / items
    if times < Value.ARMOR_TIMES.min or times > Value.ARMOR_TIMES.max then return nil end
    if assumed then assumed.ARMOR_PER_AGI = true end
    return math.max(1, times)
end

local function SameTable(a, b)
    for key, row in pairs(a) do
        local other = b[key]
        if type(other) ~= "table" then return false end
        for c, v in pairs(row) do
            local o = other[c]
            if not o or math.abs(v - o) > Value.EPS * math.max(math.abs(v), math.abs(o)) then return false end
        end
    end
    return true
end

local function Same(a, b)
    return type(a) == "table" and type(b) == "table" and SameTable(a, b) and SameTable(b, a)
end

local function Save(b)
    local char = ns.Char and ns.Char()
    if type(char) ~= "table" then return end
    char.own = { v = Value.VERSION, level = b.level, class = b.class, at = b.at, partials = b.partials, has = b.has,
        assumed = b.assumed }
end

-- Gespeicherte Grundlage eines Charakters, wenn sie zu Version, Klasse und Stufe passt → Tabelle | nil. held: der
-- eigene Charakter kann gerade nicht lesen (Kampf, Sperre) – dann gilt auch eine Grundlage bis zu HOLD_LEVELS Stufen
-- darunter (Stufenaufstieg in der Instanz; für Twinks bleibt es bei derselben Stufe)
Value.HOLD_LEVELS = 3
local function LevelFits(have, level, held)
    local lv, hv = N(level), N(have)
    if lv == hv then return true end                -- auch beide unbekannt, wie bisher
    if not held then return false end
    if not lv then return true end                  -- eigene Stufe gerade unlesbar: die Grundlage gilt weiter
    return (hv and hv < lv and lv - hv <= Value.HOLD_LEVELS) and true or false
end
function Value.Saved(own, class, level, held)
    if type(own) ~= "table" or own.v ~= Value.VERSION or type(own.partials) ~= "table" or type(own.has) ~= "table" then
        return nil
    end
    if own.class ~= class or not LevelFits(own.level, level, held) then return nil end
    return own
end

function Value.Refresh()
    local P = Core.PlayerStats
    if not (P and P.Read) or ns.InCombat() then return false end
    local snap = P.Read()
    if not snap or (snap.secret or 0) > 0 then return false end
    local _, _, key = ns.Weights.Resolve(ns.Weights.Choice())
    local ctx = Value.Context(key, key == "TALENT" and ns.Weights.Talent() or nil)
    local measured = {}
    ctx.armorMul = Value.ArmorTimes(snap, measured) or ctx.armorMul
    local partials, has, assumed = Value.Partials(snap, ctx)
    if not has.health then return false end
    for name in pairs(measured) do assumed[name] = true end
    if basis and basis.level == ctx.level and basis.class == ctx.class and basis.source == "live"
        and Same(basis.partials, partials) then
        return false
    end
    stamp = stamp + 1
    basis = { stamp = stamp, partials = partials, has = has, assumed = assumed, level = ctx.level, class = ctx.class,
        at = ns.Call(rawget(_G, "time")) or 0, uptime = Core.Uptime and Core.Uptime() or 0, source = "live" }
    cached = {}
    Save(basis)
    if ns.Changed then ns.Changed() end
    return true
end

-- Kann der eigene Charakter gerade nicht lesen? (Kampf; Sperre, etwa in Instanzen) → true | false
local function Held()
    if ns.InCombat() then return true end
    local P = Core.PlayerStats
    return (P and P.Restricted and P.Restricted()) and true or false
end

function Value.Basis()
    -- im Kampf und unter Sperre (Instanz) gilt die Grundlage weiter, auch nach einem Stufenaufstieg (gelesen wird erst
    -- danach; Reviews vom 29.11.2026)
    local held = Held()
    if basis and LevelFits(basis.level, Level.Player(), held) then return basis end
    local now = Core.Uptime and Core.Uptime() or 0
    if not held and Core.PlayerStats and (not lastTry or now - lastTry >= Value.RETRY) then
        lastTry = now
        Value.Refresh()
        if basis and basis.level == Level.Player() then return basis end
    end
    local char = ns.Char and ns.Char()
    local own = Value.Saved(type(char) == "table" and char.own or nil, ns.playerClass, Level.Player(), held)
    if own then
        stamp = stamp + 1
        basis = { stamp = stamp, partials = own.partials, has = own.has, assumed = own.assumed or {}, level = own.level,
            class = own.class, at = own.at, source = "saved" }
        cached = {}
        return basis
    end
    return nil
end

function Value.WeightsFor(key, adapted)
    if type(key) ~= "string" or key:sub(1, 5) == "PAWN:" then return nil end
    local b = Value.Basis()
    if not b then return nil end
    local talent = key == "TALENT" and ns.Weights.Talent() or nil
    local id = table.concat({ b.stamp, key, tostring(talent), tostring(adapted) }, "|")
    if cached[id] ~= nil then return cached[id] or nil end
    local goals, solo = Value.Goals(key, b.level, b.class, talent)
    local weights, meta = Value.Combine(b.partials, b.has, goals or {}, solo, adapted)
    if meta then
        meta.source, meta.at, meta.uptime, meta.assumed = b.source, b.at, b.uptime, b.assumed
        meta.level = b.level
    end
    cached[id] = weights or false
    return weights
end

-- Gewichte eines Twinks aus seiner gespeicherten Grundlage (char.own) und seinen Prioritäten → Gewichte | nil
function Value.ForChar(own, key, class, level, talentGoals, adapted)
    own = Value.Saved(own, class, level)
    if not own then return nil end
    local talent = key == "TALENT" and type(talentGoals) == "table" and { goals = talentGoals.goals,
        styleKey = talentGoals.styleKey, role = talentGoals.role, range = talentGoals.range } or nil
    local goals, solo = Value.Goals(key, level, class, talent)
    if not goals then return nil end
    local weights, meta = Value.Combine(own.partials, own.has, goals, solo, adapted)
    if meta then meta.source, meta.at, meta.assumed = "saved", own.at, own.assumed end
    return weights
end

function Value.Forget()
    basis, cached, lastTry = nil, {}, nil
end

---------------------------------------------------------------------------
-- Wirkung und Texte
---------------------------------------------------------------------------

-- diff: { [Schlüssel] = neu − alt } → { [Bestandteil] = % (gerundet), … }, Reihenfolge, Summe (= Urteil ohne Brücke)
function Value.EffectOf(diff, meta)
    if type(diff) ~= "table" or type(meta) ~= "table" then return nil end
    local raw = {}
    for c in pairs(meta.goals) do raw[c] = 0 end
    for key, d in pairs(diff) do
        local row = meta.partials[key]
        if row and d ~= 0 then
            for c in pairs(raw) do raw[c] = raw[c] + (row[c] or 0) * d end
        end
    end
    if meta.solo then
        local dealt = 0
        for c, share in pairs(meta.shares) do dealt = dealt + share * (raw[c] or 0) end
        if raw.taken then raw.taken = raw.taken - dealt end
        if raw.mana then raw.mana = raw.mana + dealt end
    end
    local out, order, total = {}, {}, 0
    for _, c in ipairs(Value.COMPONENTS) do
        local v = raw[c]
        if v then
            total = total + meta.goals[c] * (c == "taken" and -v or v)
            if math.abs(v) >= Value.EFFECT_MIN then
                out[c] = Round(v, 1)
                order[#order + 1] = c
            end
        end
    end
    -- übrige Werte aus der Tabelle der Stufe (Brücke): schon gewichtet, zählen 1:1 ins Urteil
    local rest = 0
    for key, w in pairs(type(meta.bridge) == "table" and meta.bridge or {}) do rest = rest + w * (diff[key] or 0) end
    if rest ~= 0 then
        total = total + rest
        if math.abs(rest) >= Value.EFFECT_MIN then
            out.bridge = Round(rest, 1)
            order[#order + 1] = "bridge"
        end
    end
    return out, order, total
end

-- Name eines Bestandteils in der Zeile („erlittener Schaden je Kampf“) mit Platzhalter für die Zahl
function Value.Label(comp, solo)
    if comp == "health" then return L.EFFECT_health end
    if comp == "taken" then return solo and L.EFFECT_takenFight or L.EFFECT_takenAll end
    if comp == "melee" then return L.EFFECT_dealt end
    if comp == "mana" then return solo and L.EFFECT_manaFight or L.EFFECT_mana end
    return L["EFFECT_" .. comp]
end

-- Annahmen der Grundlage als Text („Treffergröße der Gegner, Rüstung je Beweglichkeit“) → Text | nil
local function AssumedText(assumed)
    if type(assumed) ~= "table" then return nil end
    local seen, list = {}, {}
    for name in pairs(assumed) do
        local key = Value.ASSUME[name]
        local text = key and L["ASSUME_" .. key]
        if text and not seen[text] then seen[text], list[#list + 1] = true, text end
    end
    table.sort(list)
    return #list > 0 and table.concat(list, ", ") or nil
end

-- Umschalt-Zeile: „Gewichtet: Gesundheit 31 %, erlittener Schaden 60 %, eigener Nahkampfschaden 9 % · Leveln: … ·
-- Grundlage: deine Werte (gelesen vor 4 Min.) · geschätzt: …“
function Value.SourceText(meta)
    if type(meta) ~= "table" then return nil end
    local parts = {}
    for _, c in ipairs(Value.COMPONENTS) do
        local g = meta.goals[c]
        if g then
            local name = (Value.Label(c, meta.solo) or c):gsub("%s*%%s%s*", "")
            parts[#parts + 1] = L.TIP_OWN_GOAL:format(name, Core.Percent(math.floor(g * 100 + 0.5)))
        end
    end
    local text = L.TIP_OWN_GOALS:format(table.concat(parts, ", "))
    if meta.solo then text = text .. " · " .. L.TIP_OWN_SOLO end
    if meta.source == "saved" then
        text = text .. " · " .. L.TIP_OWN_SAVED
    else
        text = text .. " · " .. L.TIP_OWN_LIVE
    end
    local have, now = N(meta.level), N(Level.Player())
    if have and now and have ~= now then text = text .. " " .. L.TIP_OWN_LEVEL:format(have) end
    if type(meta.bridged) == "table" and #meta.bridged > 0 then
        local names = {}
        for i, key in ipairs(meta.bridged) do names[i] = ns.Stats.Name(key) end
        text = text .. " · " .. L.TIP_OWN_BRIDGE:format(table.concat(names, ", "))
    end
    local assumed = AssumedText(meta.assumed)
    if assumed then text = text .. " · " .. L.TIP_OWN_ASSUMED:format(assumed) end
    return text
end
