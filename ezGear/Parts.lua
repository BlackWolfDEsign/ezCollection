local _, ns = ...
local Core = ezCore

--[[
    Rechnungen der Bewertung aus der Wirkung auf dich je Bereich (30.11.2026, Plan „Wirkung auf dich vollständig“,
    Paket 8; Nutzer: „ja bitte vollständig... nicht immer nur einzelteile sondern vorher komplett überlegt...“). Vorher
    stand alles in einer Funktion (Value.Partials); die bleibt als Name und setzt die Bereiche zusammen (Leitlinie 8).
    Ziel: Jeder Wert eines Gegenstands wirkt mit einer Formel aus Werten des Clients auf die Zahl oder steht mit Grund
    unter „Nicht bewertet“ bzw. „Ohne Wirkung“ (Value.Unrated) – nichts fällt still weg.

    Jede Rechnung schreibt in dieselbe Umgebung env (Parts.Env):
      env.p[Schlüssel][Bestandteil] = % je Punkt (env.Add), env.has[Bestandteil] = true, env.assumed[Name] = true (eine
      Annahme; die Umschalt-Zeile nennt sie über Value.ASSUME), env.zero[Schlüssel] = Grund (env.Zero: die Formel gilt,
      bringt aber gerade nichts – der Wert kommt dann nicht über die Brücke, Value.Unrated nennt den Grund).

    Bereiche in der Reihenfolge von Value.Partials (Parts.ORDER, danach Parts.Talents und zuletzt Parts.Pet):
      Defense  Gesundheit (Ausdauer × Gesundheits-Modifikator, feste Gesundheit), Rüstung, Bonusrüstung, Ausweichen,
               Parieren, Blocken, Blockwert, Verteidigung; Schutz aus Beweglichkeit und Stärke
      Melee    Angriffskraft (auch Nahkampf- und Tiergestalt-Angriffskraft), Krit, Treffer, Waffenkunde, Tempo,
               Waffenschaden, körperlicher Schaden, Waffenfertigkeit je Hand (SKILLMH/OH, Paket 11)
      Ranged   dasselbe für den Fernkampf (ohne Waffenkunde; SKILLRANGED)
      Spell    Zaubermacht, Heilung, Zauberschaden je Schule, Zauberkrit (Heilung mit eigenem Faktor), Zaubertreffer,
               Zauberdurchschlag
      Mana     Intelligenz × Kraft-Modifikator, festes Mana, Willenskraft, Mana alle 5 Sek.
      Regen    Gesundheit alle 5 Sek. und Willenskraft → Gesundheit: nur beim Leveln, in der Gruppe 0
      Resist   Widerstände je Schule, Widerstand aller Schulen; Heilig 0
      Items    Auslöser je Sekunde, ausgelöster Schaden und Heilung, Waffenart-Talente (Paket 10, Score.Extras)
      Talents  Umrechnungen gelernter Talente, Prozente auf Werte (Talente, Volk, Gestalt)
      Pet      nur dein Anteil am Schaden neben dem Begleiter
    Formeln, Quellen und Annahmen: docs/ezgear-bewertung.md, Abschnitt „Alle Werte (Paket 8)“.

    Genau statt linear (Paket 9, 30.11.2026): Treffer (weiß und gelb mit getrennten Obergrenzen), Zaubertreffer,
    Waffenkunde, Rüstung, Blockwert und Krit sind „Größen mit Kurve“. Jede Rechnung merkt die Kurve (env.curves[Größe]
    [Bestandteil] = { kind, slope, scale, Kenngrößen }) und wie viele Einheiten der Größe ein Punkt eines Schlüssels bringt
    (env.qper[Schlüssel][Größe], env.Per). In die Teilwerte geht der Anstieg (slope, Parts.CurveSlope) ein – Score.Of bleibt
    linear. Value.EffectOf ersetzt für den Tausch diesen linearen Anteil durch den genauen (Parts.Exact), Score.Compare
    nimmt diese Summe (docs/ezgear-bewertung.md, Abschnitt „Genau statt linear (Paket 9)“).
]]

local Parts = {}
ns.Parts = Parts

Parts.ORDER = { "Defense", "Melee", "Ranged", "Spell", "Mana", "Regen", "Resist", "Items" }
-- Schulen aus ezCore (Core.Schools, Kern/Schools.lua; Paket S2 der SSOT/DRY-Prüfung vom 03.12.2026 – vorher hier von Hand,
-- SCHOOL_SPELL als Umkehrung von ezCore.ItemEffects.SCHOOL_SPELL):
-- Widerstand je Schule: Index von UnitResistance (Blizzards RESISTANCE<n>_NAME; ezCore PlayerStats.RESISTS) → Schlüssel;
-- nur Schulen mit wirksamem Widerstand (Heilig nicht)
Parts.RESIST = Core.Schools.Map("resistIndex", "resItem", "resists")
-- Zauberschaden und Durchschlag je Schule → Maske der Schule (dieselbe Maske wie SpellValue.Coef und
-- ezCore.EffectText.SCHOOLS); Durchschlag ohne Heilig
Parts.SCHOOL_SPELL = Core.Schools.Map("spellItem", "bit")
Parts.SCHOOL_PEN = Core.Schools.Map("penItem", "bit")

local Level = ns.Level

-- Zahl oder nil: zuerst auf geheim geprüft (Leitlinie 6), dann kein NaN
local function N(v)
    if Core.IsSecret(v) or type(v) ~= "number" or v ~= v then return nil end
    return v
end
Parts.N = N

local function T(v) return type(v) == "table" and v or {} end

-- Schaden je Sekunde aus kleinstem und größtem Schaden und Tempo → Zahl | nil
local function Dps(min, max, speed)
    min, max, speed = N(min), N(max), N(speed)
    if not (min and max and speed and speed > 0) then return nil end
    local v = (min + max) / 2 / speed
    return v > 0 and v or nil
end
Parts.Dps = Dps

-- Glaubhafter Faktor (0,5 bis 2) – sonst nil (ein Prozentwert wie 5 statt 1,05 verfünffachte den Wert)
function Parts.Factor(v)
    v = N(v)
    return (v and v >= 0.5 and v <= 2) and v or nil
end

-- Hat eine Schulmaske die Schule? (ezCores Bit-Helfer Core.HasBit, eine Fassung für alle)
function Parts.HasSchool(mask, school)
    mask, school = N(mask), N(school)
    if not (mask and school and school > 0) then return false end
    return Core.HasBit(mask, school)
end

local function Expected(level)
    local CD = Core.ClientData
    return level and CD and type(CD.Expected) == "function" and CD.Expected(level) or nil
end

---------------------------------------------------------------------------
-- Umgebung und Bausteine
---------------------------------------------------------------------------

function Parts.Env(snap, ctx)
    local env = { snap = snap, ctx = ctx, p = {}, has = {}, assumed = {}, zero = {}, pDodge = 0, pParry = 0, pBlock = 0,
        curves = {}, qper = {} }
    local p, zero, qper = env.p, env.zero, env.qper
    function env.Add(key, comp, v)
        v = N(v)
        if not v or v == 0 or math.abs(v) > 1e6 then return end
        p[key] = p[key] or {}
        p[key][comp] = (p[key][comp] or 0) + v
    end
    function env.Zero(key, comp, reason)
        p[key] = p[key] or {}
        p[key][comp] = p[key][comp] or 0
        if reason and not zero[key] then zero[key] = reason end
    end
    -- ein Punkt von key bringt per Einheiten der Größe q (Paket 9; auch, wenn die Kurve gerade flach ist – sinkt der
    -- Wert, zählt der Verlust genau)
    function env.Per(key, q, per)
        per = N(per)
        if not per or per == 0 then return end
        qper[key] = qper[key] or {}
        qper[key][q] = (qper[key][q] or 0) + per
    end
    env.level = N(ctx.level)
    env.attacker = N(ctx.attacker) or env.level
    env.diff = math.max(0, math.min(3, (env.attacker or env.level or 0) - (env.level or 0)))
    env.class = ctx.class or ""
    env.stat = T(snap.stat)
    -- Krit-Talente nur für Fähigkeiten (Value.CritFactors) zählen nach einem angenommenen Anteil
    if ctx.assumeAbility then env.assumed.ABILITY = true end
    if ctx.assumeTree then env.assumed.TREE = true end
    return env
end

-- wirksamer Grundwert i (1 Stärke … 5 Willenskraft) | nil
function Parts.Eff(env, i)
    local s = env.stat[i]
    return type(s) == "table" and N(s.eff) or nil
end

-- Konstante des Clients oder Rückfall (merkt die Annahme)
function Parts.Const(env, name, index, fallback)
    local P = Core.PlayerStats
    local v, source = fallback, "assumption"
    if P and P.Constant then v, source = P.Constant(name, index, fallback) end
    if source ~= "client" then env.assumed[name] = true end
    return v
end

-- Fehlchance einer Hand ("main", "off", "ranged") gegen den Gegner nach Blizzards Forever-Werten (ezCore.WeaponSkill,
-- Paket 11, 01.12.2026): Fertigkeit geübt (Nutzer: „Geübt zählen (Empfohlen)“), Zuschlag des Clients auf die Linie
-- (snap.skill[hand].mod) senkt den Abstand. Vorher las ezGear BASE_MISS_CHANCE_PHYSICAL – Reste aus Retail, auf Forever
-- −4,5 … 0 (Probe A18): Treffer zählte überall 0. Abseits von Blizzards Stützstellen die Annahme SKILL_GAP, ohne
-- ezCore.WeaponSkill der Rückfall Value.MISS.phys (Annahme HIT_CAP).
function Parts.Miss(env, hand)
    local WS = Core.WeaponSkill
    if not (WS and type(WS.MissMelee) == "function") then
        env.assumed.HIT_CAP = true
        return ns.Value.MISS.phys
    end
    local s = T(T(env.snap.skill)[hand])
    local miss, grid = WS.MissMelee(WS.Gap(env.diff, N(s.mod) or 0))
    if not grid then env.assumed.SKILL_GAP = true end
    return miss
end

-- Fehlchance der Zauber nach Stufenabstand (Blizzards Forever-Werte; nicht an der Waffenfertigkeit)
function Parts.MissSpell(env)
    local WS = Core.WeaponSkill
    if not (WS and type(WS.MissSpell) == "function") then
        env.assumed.HIT_CAP = true
        return ns.Value.MISS.spell
    end
    return WS.MissSpell(env.diff)
end

-- Anstieg je Punkt laut Client oder Rückfall (merkt die Annahme)
function Parts.Slope(env, fn, stat, fallback)
    local P = Core.PlayerStats
    local v = P and P.Slope and P.Slope(fn, stat, nil, ns.Value.STEP) or nil
    if v == nil then
        env.assumed[fn .. stat] = true
        return fallback
    end
    return v
end

-- Faktor eines kritischen Treffers ("phys" | "spell" | "heal"): Grundfaktor (Annahme CRIT_MUL) mit dem Talent-Faktor auf
-- den Bonus (ctx.critPhys, critSpell, critHeal; 1 ohne Talente; Heilung ohne eigene Angabe wie Zauber)
function Parts.Kappa(env, kind)
    local V, ctx = ns.Value, env.ctx
    env.assumed.CRIT_MUL = true
    if kind == "heal" then return 1 + (V.CRIT_HEAL - 1) * (N(ctx.critHeal) or N(ctx.critSpell) or 1) end
    if kind == "spell" then return 1 + (V.CRIT_SPELL - 1) * (N(ctx.critSpell) or 1) end
    return 1 + (V.CRIT_PHYS - 1) * (N(ctx.critPhys) or 1)
end

-- Anteil eines Punkts Zaubermacht bzw. Heilung am Schaden bzw. an der Heilung der Hauptzauber in Prozent; mit school
-- nur über die Hauptzauber dieser Schule (geteilt durch alle) → Zahl | nil (keine Hauptzauber)
function Parts.PowerShare(list, school)
    local gain, total = 0, 0
    for _, s in ipairs(T(list)) do
        if not school or Parts.HasSchool(s.school, school) then gain = gain + s.sp / s.time end
        total = total + s.dps
    end
    if total <= 0 then return nil end
    return 100 * gain / total
end

-- Anteil einer Schule am Schaden der Hauptzauber (0 bis 1)
function Parts.SchoolShare(list, school)
    local part, total = 0, 0
    for _, s in ipairs(T(list)) do
        if Parts.HasSchool(s.school, school) then part = part + s.dps end
        total = total + s.dps
    end
    return total > 0 and part / total or 0
end

---------------------------------------------------------------------------
-- Kurven (Paket 9)
---------------------------------------------------------------------------

-- Anteil der Schläge, die treffen, in Prozent: Σ Anteil · (100 − max(Untergrenze, Obergrenze − Treffer))
local function HitShare(par, h)
    local f = 0
    for _, e in ipairs(par.caps) do f = f + e.share * (100 - math.max(e.floor or 0, e.cap - h)) end
    return f
end

-- Waffenkunde: Anteil, der nicht verfehlt, ausgewichen oder pariert wird, nach e Prozent weniger Ausweichen und Parieren.
-- dodge, parry ungekappt (negativ: so weit liegt die Waffenkunde schon über der Obergrenze); parry nil: nicht vor dem Gegner
local function ExpertiseShare(par, e)
    return 100 - par.rest - math.max(0, par.dodge - e) - (par.parry and math.max(0, par.parry - e) or 0)
end

local function BlockTaken(par, bv)
    return 1 - par.chance * math.min(1, math.max(0, bv) / par.hit)
end

--[[
    Parts.Exact(par, dq) → genaue Änderung des Bestandteils in Prozent, wenn die Größe um dq Einheiten wächst (sinkt):
      hit        100 · (H(h + dq) / H(h) − 1), H = Anteil der Schläge, die treffen (HitShare; zwei Waffen: weiße Schläge mit
                 eigener, höherer Obergrenze, gelbe mit der einfachen; Zauber mit Untergrenze Value.MISS.spellMin)
      expertise  100 · (E(dq) / E(0) − 1), E = 100 − Rest-Verfehlen − Rest-Ausweichen − Rest-Parieren (ExpertiseShare)
      armor      0,8 · ((1 − M(R + dq)) / (1 − M(R)) − 1) · 100, M = Level.Mitigation gegen die Gegnerstufe (erlittener
                 Schaden, negativ = weniger)
      block      0,8 · (B(bv + dq) / B(bv) − 1) · 100, B = 1 − Blockchance · min(1, Blockwert ÷ Treffer)
      crit       100 · ((100 + max(0, c + dq)(κ − 1)) / (100 + c(κ − 1)) − 1)
    nil, wenn es sich nicht rechnen lässt (Kurve unvollständig, Minderung des Clients gerade nicht lesbar) – dann bleibt
    es beim linearen Anteil (Value.EffectOf).
]]
function Parts.Exact(par, dq)
    if type(par) ~= "table" or not N(dq) then return nil end
    local kind = par.kind
    if kind == "hit" then
        if type(par.caps) ~= "table" or not N(par.h) then return nil end
        -- auch gespeicherte Kurven (char.own) nur mit Zahlen (Review Paket 9)
        for _, e in ipairs(par.caps) do
            if type(e) ~= "table" or not (N(e.cap) and N(e.share)) or (e.floor ~= nil and not N(e.floor)) then return nil end
        end
        local f0 = HitShare(par, par.h)
        return f0 > 0 and 100 * (HitShare(par, par.h + dq) / f0 - 1) or nil
    elseif kind == "expertise" then
        if not (N(par.rest) and N(par.dodge) and (par.parry == nil or N(par.parry))) then return nil end
        local f0 = ExpertiseShare(par, 0)
        return f0 > 0 and 100 * (ExpertiseShare(par, dq) / f0 - 1) or nil
    elseif kind == "armor" then
        if not (N(par.armor) and N(par.level) and N(par.phys)) then return nil end
        local before = Level.Mitigation(math.max(0, par.armor), par.level)
        local after = Level.Mitigation(math.max(0, par.armor + dq), par.level)
        if not (before and after) or before >= 1 then return nil end
        return par.phys * ((1 - after) / (1 - before) - 1) * 100
    elseif kind == "block" then
        if not (N(par.chance) and N(par.bv) and N(par.hit) and par.hit > 0 and N(par.phys)) then return nil end
        local f0 = BlockTaken(par, par.bv)
        return f0 > 0 and par.phys * (BlockTaken(par, par.bv + dq) / f0 - 1) * 100 or nil
    elseif kind == "crit" then
        if not (N(par.c) and N(par.kappa)) then return nil end
        local f0 = 100 + par.c * (par.kappa - 1)
        return f0 > 0 and 100 * ((100 + math.max(0, par.c + dq) * (par.kappa - 1)) / f0 - 1) or nil
    end
    return nil
end

-- Anstieg in Prozent je Einheit der Größe (Ableitung von Parts.Exact bei 0; Rüstung wie bisher über den Schritt par.step,
-- Value.STEP × Faktor der Rüstung) – genau das, was die Teilwerte linear einrechnen
function Parts.CurveSlope(par)
    local kind = par.kind
    if kind == "hit" then
        local f0, d = HitShare(par, par.h), 0
        for _, e in ipairs(par.caps) do
            if e.cap - par.h > (e.floor or 0) then d = d + e.share end
        end
        return f0 > 0 and 100 * d / f0 or 0
    elseif kind == "expertise" then
        local f0 = ExpertiseShare(par, 0)
        local k = (par.dodge > 0 and 1 or 0) + ((par.parry or 0) > 0 and 1 or 0)
        return f0 > 0 and 100 * k / f0 or 0
    elseif kind == "armor" then
        return (Parts.Exact(par, par.step) or 0) / par.step
    elseif kind == "block" then
        local f0 = BlockTaken(par, par.bv)
        if f0 <= 0 or par.bv >= par.hit then return 0 end
        return -par.phys * 100 * par.chance / par.hit / f0
    elseif kind == "crit" then
        return 100 * (par.kappa - 1) / (100 + par.c * (par.kappa - 1))
    end
    return 0
end

-- Kurve der Größe q für den Bestandteil comp merken → Anstieg je Einheit
function Parts.Curve(env, q, comp, par)
    par.slope, par.scale = Parts.CurveSlope(par), 1
    env.curves[q] = env.curves[q] or {}
    env.curves[q][comp] = par
    return par.slope
end

-- Faktor der Höchstgesundheit: GetUnitMaxHealthModifier, ohne lesbaren Wert die Prozente aus Talenten, Volk und Gestalt
-- (ctx.healthPct). Er wirkt auf die ganze Höchstgesundheit, also auch auf feste Gesundheit vom Gegenstand (im Spiel zu
-- prüfen, Probe A18).
function Parts.HealthFactor(env)
    return Parts.Factor(env.snap.healthMod) or (1 + (N(env.ctx.healthPct) or 0) / 100)
end

-- Gesundheit je Punkt Ausdauer: UnitHPPerStamina × Gesundheits-Faktor, außer der Client rechnet ihn schon ein – das
-- zeigt der Vergleich mit der Spieltabelle hppersta (ClientData.Expected).
function Parts.HealthPerStamina(env)
    local snap = env.snap
    local per = N(snap.hpPerSta) or Level.HEALTH_PER_STAMINA
    local m = Parts.HealthFactor(env)
    if m == 1 then return per end
    local e = Expected(env.level)
    local fromTable = e and N(e.hpPerSta)
    if fromTable and fromTable > 0 and math.abs(per - fromTable * m) < math.abs(per - fromTable) then return per end
    return per * m
end

-- Faktor des Manavorrats: GetUnitPowerModifier, nur solange Mana die Kraft ist (als Bär oder Katze gilt er für Wut bzw.
-- Energie); sonst die Prozente aus Talenten, Volk und Gestalt (ctx.manaPct). Wirkt auch auf festes Mana (Probe A18).
function Parts.ManaFactor(env)
    local snap = env.snap
    local mod = (N(snap.powerType) or 0) == 0 and Parts.Factor(snap.powerMod) or nil
    return mod or (1 + (N(env.ctx.manaPct) or 0) / 100)
end

-- Mana je Punkt Intelligenz: MANA_PER_INTELLECT × Faktor des Manavorrats
function Parts.ManaPerIntellect(env)
    local base = Parts.Const(env, "MANA_PER_INTELLECT", nil, ns.Value.MANA_PER_INT)
    return base * Parts.ManaFactor(env)
end

-- Kämpft der Charakter in Tiergestalt? Druide als Tank oder Nahkämpfer (Profil der Spielweise) oder gerade als Bär
-- (Faktor der Gestalt laut Level.FormTimes über 1 – nicht der gemessene Rüstungsfaktor, den heben auch Talente wie
-- „Dickes Fell“; Review Paket 8)
function Parts.Feral(env)
    local ctx = env.ctx
    if env.class ~= "DRUID" then return false end
    return ctx.profile == "tank" or ctx.profile == "melee" or (N(ctx.formTimes) or 1) > 1
end

-- Anteil körperlichen Schadens am erlittenen (Value.PHYSICAL), verschoben durch Talente auf erlittenen Zauberschaden und
-- seltener von Zaubern getroffen (Paket 5 des Plans „Eine Zielverteilung, jede Wirkungsart“, 02.12.2026): der magische
-- Teil schrumpft um (1 − z) · (1 − s). Weniger erlittener Schaden für alles (ctx.damageReduction) ändert den Anteil nicht.
function Parts.PhysShare(env)
    local P, ctx = ns.Value.PHYSICAL, env.ctx
    local z = math.min(99, math.max(0, N(ctx.spellDamageReduction) or 0)) / 100
    local s = math.min(99, math.max(0, N(ctx.avoidSpell) or 0)) / 100
    return P / (P + (1 - P) * (1 - z) * (1 - s))
end

-- Rüstung der Gegner ignorieren (Paket 5; IGNOREARMOR, ein Punkt ignorierte Rüstung): Rüstung eines Gegners der Stufe
-- laut Spieltabelle (ClientData.Expected creatureArmor, Annahme ENEMY_ARMOR), gesenkt um Rüstungsdurchschlag aus Talenten
-- (ctx.armorPenPct, ctx.armorPenFlat). m(A) = Level.Mitigation(A, eigene Stufe); ein Punkt bringt
-- 100 · (m(A) − m(A − 1)) / (1 − m(A)) % mehr körperlichen Schaden. comp: "melee" bzw. "ranged".
function Parts.ArmorPen(env, comp)
    local e = Expected(env.attacker)
    local armor = e and N(e.creatureArmor)
    if not (armor and armor > 0 and env.level) then return end
    local ctx = env.ctx
    armor = armor * (1 - math.min(100, math.max(0, N(ctx.armorPenPct) or 0)) / 100) - (N(ctx.armorPenFlat) or 0)
    if armor <= 0 then
        env.Zero("IGNOREARMOR", comp, "CAP")   -- die Rüstung ist schon ganz durchschlagen
        return
    end
    local m, m1 = Level.Mitigation(armor, env.level), Level.Mitigation(math.max(0, armor - 1), env.level)
    if not (N(m) and N(m1) and m < 1) then return end
    env.assumed.ENEMY_ARMOR = true
    env.Add("IGNOREARMOR", comp, 100 * (m - m1) / (1 - m))
end

---------------------------------------------------------------------------
-- Bereiche
---------------------------------------------------------------------------

-- Gesundheit und erlittener Schaden
function Parts.Defense(env)
    local V, snap, ctx, Add, Zero = ns.Value, env.snap, env.ctx, env.Add, env.Zero
    local level, diff = env.level, env.diff
    local health = N(snap.health)
    if health and health > 0 then
        env.has.health = true
        Add("STAMINA", "health", 100 * Parts.HealthPerStamina(env) / health)
        Add("HEALTH", "health", 100 * Parts.HealthFactor(env) / health)
    end

    local phys = Parts.PhysShare(env)
    env.phys = phys
    local armor = type(snap.armor) == "table" and N(snap.armor.eff) or nil
    local armorMul = N(ctx.armorMul) or 1
    if armor and level then
        local before = Level.Mitigation(armor, level + diff)
        if before and before < 1 then
            env.has.taken, env.assumed.PHYSICAL = true, true
            env.mitigation = before
            -- Kurve je Rüstungspunkt (Schritt wie bisher Value.STEP Punkte vom Gegenstand, also × Faktor)
            local slope = Parts.Curve(env, "armor", "taken",
                { kind = "armor", armor = armor, level = level + diff, phys = phys, step = V.STEP * armorMul })
            Add("ARMOR", "taken", slope * armorMul)
            env.Per("ARMOR", "armor", armorMul)
            -- Bonusrüstung: die Gestalt vervielfacht nur die Rüstung der Teile (Annahme bis zur Probe A18)
            Add("BONUSARMOR", "taken", slope)
            env.Per("BONUSARMOR", "armor", 1)
            if (N(ctx.formTimes) or 1) > 1 then env.assumed.BONUSARMOR = true end
        end
    end
    local dodge, parry, block = N(snap.dodge) or 0, N(snap.parry) or 0, N(snap.block) or 0
    local avoid = V.ENEMY_MISS + dodge + parry
    if avoid < 95 and snap.dodge ~= nil then
        env.has.taken, env.avoid = true, avoid
        env.assumed.PHYSICAL, env.assumed.ENEMY_MISS = true, true
        env.pDodge = -phys * 100 / (100 - avoid)
        Add("DODGE", "taken", env.pDodge)
        if parry > 0 then
            env.pParry = env.pDodge
            Add("PARRY", "taken", env.pParry)
        end
    end
    local bv = N(snap.shieldBlock)
    if block > 0 and bv and bv > 0 and health and health > 0 then
        local hit = health * V.HIT_SHARE
        env.assumed.HIT_SHARE = true
        local beta = math.min(1, bv / hit)
        env.pBlock = -phys * 100 * beta / (100 - block * beta)
        Add("BLOCK", "taken", env.pBlock)
        -- Blockwert als Kurve (Paket 9): bis zum ganzen Treffer, darüber flach
        local perPoint = Parts.Curve(env, "blockValue", "taken",
            { kind = "block", chance = block / 100, bv = bv, hit = hit, phys = phys })
        -- Blizzards Konstante: ab 1 als Stärke je Blockwert gelesen, darunter als Blockwert je Stärke
        local c = Parts.Const(env, "BLOCK_PER_STRENGTH", nil, 1 / V.BV_PER_STR)
        local perStr = c >= 1 and 1 / c or c
        -- Talente auf den Blockwert (Paket 5, ctx.blockValuePct: „Schild-Spezialisierung“): jeder Punkt vom Gegenstand
        -- bzw. aus Stärke zählt so vielfach
        local bvMul = 1 + (N(ctx.blockValuePct) or 0) / 100
        env.Per("BLOCKVALUE", "blockValue", bvMul)
        env.Per("STRENGTH", "blockValue", perStr * bvMul)
        if perPoint ~= 0 then
            Add("BLOCKVALUE", "taken", perPoint * bvMul)
            Add("STRENGTH", "taken", perPoint * perStr * bvMul)
        else
            Zero("BLOCKVALUE", "taken", "CAP")   -- blockt schon ganze Treffer: mehr bringt nichts
        end
    end
    -- Paket 5: weniger erlittener Schaden in Prozent – für alles (−100 ÷ (100 − bisher)) bzw. nur Zauber (der magische
    -- Anteil) – und fest je Treffer (Treffergröße wie beim Blockwert: Gesundheit × HIT_SHARE)
    local dr = math.min(99, math.max(0, N(ctx.damageReduction) or 0))
    Add("DAMAGEREDUCTION", "taken", -100 / (100 - dr))
    local sdr = math.min(99, math.max(0, N(ctx.spellDamageReduction) or 0))
    Add("SPELLREDUCTION", "taken", -(1 - phys) * 100 / (100 - sdr))
    if health and health > 0 then
        local hit = health * V.HIT_SHARE
        env.assumed.HIT_SHARE = true
        Add("TAKENFLAT", "taken", -phys * 100 / hit)
        Add("SPELLTAKENFLAT", "taken", -(1 - phys) * 100 / hit)
    end
    if env.pDodge ~= 0 then
        -- Verteidigung: je Punkt 0,04 % auf Verfehlen, Ausweichen und – wo es sie gibt – Parieren und Blocken (Blizzards
        -- Regel, Core.WeaponSkill.PER_POINT – Paket S3)
        Add("DEFENSE", "taken", Core.WeaponSkill.PER_POINT * (2 * env.pDodge + env.pParry + env.pBlock))
    end

    -- Beweglichkeit schützt auch: Ausweichen (Client) und Rüstung (Annahme); Stärke: Parieren (Client)
    local agi = Parts.Eff(env, 2)
    if agi and agi > 0 and env.pDodge ~= 0 and N(snap.dodgeFromAgi) then
        Add("AGILITY", "taken", snap.dodgeFromAgi / agi * env.pDodge)
    end
    local armorCurve = env.curves.armor and env.curves.armor.taken
    if armorCurve then
        env.assumed.ARMOR_PER_AGI = true
        Add("AGILITY", "taken", V.ARMOR_PER_AGI * armorCurve.slope)
        env.Per("AGILITY", "armor", V.ARMOR_PER_AGI)
    end
    local str = Parts.Eff(env, 1)
    if str and str > 0 and env.pParry ~= 0 and N(snap.parryFromStr) and snap.parryFromStr > 0 then
        Add("STRENGTH", "taken", snap.parryFromStr / str * env.pParry)
    end
end

-- Waffenkunde (nur Nahkampf): ein Punkt senkt Ausweichen – beim Tank vor dem Gegner auch Parieren – der Gegner um x %.
-- x laut Client (GetCombatRatingBonusForCombatRatingValue, CR_EXPERTISE), sonst Annahme; Ausweichen und Parieren der
-- Gegner sind eine Annahme je Stufenabstand. restMiss: Rest-Verfehlen nach Treffer.
function Parts.Expertise(env, restMiss)
    local V, snap, ctx = ns.Value, env.snap, env.ctx
    local P = Core.PlayerStats
    local r = P and P.Rating and P.Rating("CR_EXPERTISE", V.STEP) or nil
    local x = (N(r) and r > 0) and r / V.STEP or V.EXPERTISE_PCT
    -- ob der Client Prozent oder Punkte Waffenkunde liefert und was GetExpertise zählt, klärt erst die Probe A18: bis
    -- dahin immer als Annahme genannt (Review Paket 8)
    env.assumed.EXPERTISE, env.assumed.ENEMY_DODGE = true, true
    -- schon gesenkt: Waffenkunde der Waffenhand (GetExpertise) × Blizzards 0,25 % je Punkt (Annahme, Probe A18)
    local done = (N(T(snap.expertise).mh) or 0) * V.EXPERTISE_PCT
    -- Waffenkunde aus Talenten in Prozent (Paket 5, ctx.expertisePct: „Waffenkunde“ senkt Ausweichen und Parieren der
    -- Gegner): zählt der Client sie nicht schon (weniger als das Talent), kommt sie dazu – Annahme EXPERTISE wie oben
    local talent = N(ctx.expertisePct) or 0
    if talent > 0 and done < talent then done = done + talent end
    -- ungekappt: liegt die Waffenkunde schon über der Obergrenze, kostet ein kleiner Verlust nichts (Review Paket 9)
    local dodge = V.ENEMY_DODGE + V.ENEMY_AVOID_LEVEL * env.diff - done
    local parry = ctx.profile == "tank" and V.ENEMY_PARRY + V.ENEMY_AVOID_LEVEL * env.diff - done or nil
    -- Kurve je Prozent weniger Ausweichen und Parieren (Paket 9); ein Punkt bringt x Prozent
    local slope = Parts.Curve(env, "expertise", "melee", { kind = "expertise", rest = restMiss, dodge = dodge, parry = parry })
    env.Per("EXPERTISE", "expertise", x)
    if slope == 0 then
        env.Zero("EXPERTISE", "melee", "CAP")
        return
    end
    env.Add("EXPERTISE", "melee", slope * x)
end

-- eigener Nahkampfschaden
function Parts.Melee(env)
    local V, snap, ctx, Add, Zero = ns.Value, env.snap, env.ctx, env.Add, env.Zero
    local class = env.class
    env.apm = Parts.Const(env, "ATTACK_POWER_MAGIC_NUMBER", nil, V.APM)
    -- Rückfälle je Klasse aus ezCore (Core.Model.Rate, Paket S3; dieselben Zahlen wie ezTalents Rechenmodell)
    env.critPerAgi = Parts.Slope(env, "GetCritChanceFromStat", 2, Core.Model.Rate("CRIT_PER_AGI", class))
    local m = T(snap.melee)
    local mh = Dps(m.mhMin, m.mhMax, m.mhSpeed)
    local oh = (N(m.ohMax) or 0) > 0 and Dps(m.ohMin, m.ohMax, m.ohSpeed) or nil
    if not mh then return end
    local dps = mh + (oh or 0)
    env.meleeDps, env.mhDps, env.ohDps = dps, mh, oh
    env.has.melee = true
    -- Angriffskraft (Prozente auf Angriffskraft aus Talenten bzw. Gestalt: ein Punkt zählt so vielfach)
    local apMul = 1 + (N(ctx.apPct) or 0) / 100
    -- Schildhand: halber Schaden, mehr mit Talenten auf ihren Schaden (Value.OffhandFactor, ctx.offhandPct; Paket 5)
    local ohF = V.OffhandFactor(ctx.offhandPct)
    local pAP = apMul * 100 * (1 + (oh and ohF or 0)) / env.apm / dps
    Add("AP", "melee", pAP)
    Add("MELEEAP", "melee", pAP)
    if Parts.Feral(env) then Add("FERALAP", "melee", pAP) else Zero("FERALAP", "melee", "FORM") end
    Add("STRENGTH", "melee", Parts.Slope(env, "GetAttackPowerForStat", 1, Core.Model.Rate("AP_PER_STR", class)) * pAP)
    Add("AGILITY", "melee", Parts.Slope(env, "GetAttackPowerForStat", 2, Core.Model.Rate("AP_PER_AGI", class)) * pAP)
    local pCrit = Parts.Curve(env, "critMelee", "melee", { kind = "crit", c = N(snap.crit) or 0, kappa = Parts.Kappa(env, "phys") })
    Add("CRIT", "melee", pCrit)
    Add("AGILITY", "melee", env.critPerAgi * pCrit)
    env.Per("CRIT", "critMelee", 1)
    env.Per("AGILITY", "critMelee", env.critPerAgi)
    -- Treffer: mit zwei Waffen getrennte Obergrenzen (Paket 9) – weiße Schläge (Anteil Value.WHITE_SHARE) verfehlen um
    -- Value.DUAL_MISS mehr, gelbe wie mit einer Waffe; vorher eine gemischte Obergrenze. Fehlchance je Hand nach ihrer
    -- Waffenfertigkeit (Paket 11), mit zwei Waffen nach dem Anteil der Hand am Nahkampfschaden gemittelt
    local missMh = Parts.Miss(env, "main")
    local miss, shareMh = missMh, 1
    if oh then
        shareMh = mh / dps
        miss = shareMh * missMh + (1 - shareMh) * Parts.Miss(env, "off")
    end
    local caps = { { cap = miss, share = 1 } }
    if oh then
        caps = { { cap = miss + V.DUAL_MISS, share = V.WHITE_SHARE }, { cap = miss, share = 1 - V.WHITE_SHARE } }
        env.assumed.DUAL = true
    end
    local hit = N(snap.hit) or 0
    local hitCurve = { kind = "hit", caps = caps, h = hit }
    local pHit = Parts.Curve(env, "hitMelee", "melee", hitCurve)
    env.Per("HIT", "hitMelee", 1)
    if pHit > 0 then Add("HIT", "melee", pHit) else Zero("HIT", "melee", "CAP") end
    -- Waffenfertigkeit (Paket 11): ein Prozentpunkt weniger Fehlchance einer Hand wirkt wie Treffer auf ihre Schläge, nach
    -- ihrem Anteil am Nahkampfschaden. Score.Extras rechnet aus Bonus und Waffenart, wie viele Punkte der Tausch bringt.
    local skill = T(snap.skill)
    for _, h in ipairs({ { "main", "SKILLMH", shareMh }, { "off", "SKILLOH", oh and 1 - shareMh or 0 } }) do
        local hand, key, share = h[1], h[2], h[3]
        if skill[hand] and share > 0 then
            env.Per(key, "hitMelee", share)
            if pHit > 0 then Add(key, "melee", pHit * share) else Zero(key, "melee", "CAP") end
        end
    end
    -- Rest-Verfehlen (gewichtet über weiße und gelbe Schläge) = 100 − Anteil, der trifft
    Parts.Expertise(env, 100 - HitShare(hitCurve, hit))
    local haste = N(T(snap.haste).melee) or 0
    Add("HASTE", "melee", 100 / (100 + haste))
    Add("ATTACKSPEED", "melee", 100 / (100 + haste))   -- Paket 5: Nahkampftempo in Prozent (Anlegen, Benutzen)
    Add("MELEEDPS", "melee", 100 / dps)
    -- körperlicher Schaden: ein Punkt mehr je Schlag (Schildhand halb)
    local perSwing = 1 / m.mhSpeed + (oh and ohF / m.ohSpeed or 0)
    Add("PHYSDMG", "melee", 100 * perSwing / dps)
    Parts.ArmorPen(env, "melee")
end

-- eigener Fernkampfschaden
function Parts.Ranged(env)
    local V, snap, ctx, Add, Zero = ns.Value, env.snap, env.ctx, env.Add, env.Zero
    local r = T(snap.ranged)
    local rdps = Dps(r.min, r.max, r.speed)
    if not rdps then return end
    env.rangedDps = rdps
    env.has.ranged = true
    local apm = env.apm or Parts.Const(env, "ATTACK_POWER_MAGIC_NUMBER", nil, V.APM)
    local pRAP = (1 + (N(ctx.rapPct) or 0) / 100) * 100 / apm / rdps
    Add("RAP", "ranged", pRAP)
    Add("AGILITY", "ranged", Parts.Slope(env, "GetRangedAttackPowerForStat", 2, Core.Model.Rate("RAP_PER_AGI", env.class)) * pRAP)
    local pCrit = Parts.Curve(env, "critRanged", "ranged",
        { kind = "crit", c = N(snap.rangedCrit) or 0, kappa = Parts.Kappa(env, "phys") })
    Add("CRIT", "ranged", pCrit)
    Add("AGILITY", "ranged", (env.critPerAgi or 0) * pCrit)
    env.Per("CRIT", "critRanged", 1)
    env.Per("AGILITY", "critRanged", env.critPerAgi)
    local miss = Parts.Miss(env, "ranged")
    local pHit = Parts.Curve(env, "hitRanged", "ranged", { kind = "hit", caps = { { cap = miss, share = 1 } }, h = N(snap.rangedHit) or 0 })
    env.Per("HIT", "hitRanged", 1)
    if pHit > 0 then Add("HIT", "ranged", pHit) else Zero("HIT", "ranged", "CAP") end
    if T(snap.skill).ranged then
        env.Per("SKILLRANGED", "hitRanged", 1)
        if pHit > 0 then Add("SKILLRANGED", "ranged", pHit) else Zero("SKILLRANGED", "ranged", "CAP") end
    end
    local haste = N(T(snap.haste).ranged) or 0
    Add("HASTE", "ranged", 100 / (100 + haste))
    Add("RANGEDSPEED", "ranged", 100 / (100 + haste))   -- Paket 5: Distanztempo in Prozent (Köcher, Munitionsbeutel)
    Add("RANGEDDPS", "ranged", 100 / rdps)
    Add("PHYSDMG", "ranged", 100 / r.speed / rdps)
    Parts.ArmorPen(env, "ranged")
end

-- Zauberdurchschlag: senkt den Widerstand des Ziels. Gegner im PvE haben laut Blizzards Formel keinen Widerstand, der
-- Durchschlag lohnt (ausdrücklich 0, Grund PVE); im PvP gegen einen angenommenen Widerstand (Annahme PVP_RESIST).
-- Minderung durch Widerstand: m(R) = 0,75 · R / (5 · Stufe des Zaubernden), höchstens 0,75 (Value.RESIST_CAP).
function Parts.Penetration(env, list)
    local V, ctx, Add, Zero = ns.Value, env.ctx, env.Add, env.Zero
    local level = env.level
    -- PvP: der Zweck laut ezTalent (Antwort „Wofür?“, sonst der Verteilung; Value.ContentOf), sonst die Spielweise
    if (ctx.content or ctx.style) ~= "pvp" or not (level and level > 0) then
        Zero("SPELLPEN", "spell", "PVE")
        for key in pairs(Parts.SCHOOL_PEN) do Zero(key, "spell", "PVE") end
        return
    end
    env.assumed.PVP_RESIST, env.assumed.RESIST = true, true
    local m = math.min(V.RESIST_CAP, V.RESIST_CAP * V.PVP_RESIST / (5 * level))
    if m >= V.RESIST_CAP then
        -- der angenommene Widerstand mindert schon das Höchste; ein Punkt Durchschlag senkt ihn, ohne dass es zählt
        Zero("SPELLPEN", "spell", "CAP")
        for key in pairs(Parts.SCHOOL_PEN) do Zero(key, "spell", "CAP") end
        return
    end
    local per = 100 * V.RESIST_CAP / (5 * level) / (1 - m)
    Add("SPELLPEN", "spell", per)
    for key, school in pairs(Parts.SCHOOL_PEN) do
        local share = Parts.SchoolShare(list, school)
        if share > 0 then Add(key, "spell", per * share) else Zero(key, "spell", "SCHOOL") end
    end
end

-- eigener Zauberschaden und Heilung (über die Hauptzauber, Value.MainSpells)
function Parts.Spell(env)
    local V, snap, Add, Zero = ns.Value, env.snap, env.Add, env.Zero
    local spellCrit = N(snap.spellCrit) or 0
    -- Zauberkrit als Kurve je Bestandteil (Schaden und Heilung mit eigenem Faktor); Einheiten je Punkt einmal
    local function CritGain(kappa, comp)
        local first = env.curves.critSpell == nil
        local slope = Parts.Curve(env, "critSpell", comp, { kind = "crit", c = spellCrit, kappa = kappa })
        if first then
            env.Per("SPELLCRIT", "critSpell", 1)
            env.Per("INTELLECT", "critSpell", env.critPerInt)
        end
        return slope
    end
    local critPerInt = Parts.Slope(env, "GetSpellCritChanceFromStat", 4, Core.Model.Rate("CRIT_PER_INT", env.class))
    env.critPerInt = critPerInt
    local haste = N(T(snap.haste).spell) or 0
    local damage = V.MainSpells("damage")
    env.damageSpells = damage
    local spellShare = Parts.PowerShare(damage)
    env.spellShare = spellShare
    if spellShare then
        env.has.spell = true
        Add("SPELL", "spell", spellShare)
        -- Zauberschaden einer Schule: nur über die Hauptzauber dieser Schule; ohne solche ausdrücklich 0
        for key, school in pairs(Parts.SCHOOL_SPELL) do
            local share = Parts.PowerShare(damage, school)
            if share and share > 0 then Add(key, "spell", share) else Zero(key, "spell", "SCHOOL") end
        end
        local pCrit = CritGain(Parts.Kappa(env, "spell"), "spell")
        Add("SPELLCRIT", "spell", pCrit)
        Add("INTELLECT", "spell", critPerInt * pCrit)
        -- Zaubertreffer als Kurve: Untergrenze Value.MISS.spellMin (ein Rest verfehlt immer)
        local miss = Parts.MissSpell(env)
        local pHit = Parts.Curve(env, "hitSpell", "spell",
            { kind = "hit", caps = { { cap = miss, share = 1, floor = V.MISS.spellMin } }, h = N(snap.spellHit) or 0 })
        env.Per("SPELLHIT", "hitSpell", 1)
        if pHit > 0 then Add("SPELLHIT", "spell", pHit) else Zero("SPELLHIT", "spell", "CAP") end
        Add("HASTE", "spell", 100 / (100 + haste))
        Add("SPELLHASTE", "spell", 100 / (100 + haste))   -- Paket 5: Zaubertempo in Prozent
        Parts.Penetration(env, damage)
    end
    local heals = V.MainSpells("heal")
    env.healSpells = heals
    local healShare = Parts.PowerShare(heals)
    env.healShare = healShare
    if healShare then
        env.has.heal = true
        Add("HEAL", "heal", healShare)
        Add("SPELL", "heal", healShare)          -- Zaubermacht heilt mit (wie ezTalents Modell für Heiler)
        -- kritische Heilung mit eigenem Faktor (Paket 6: Talente auf kritische Heilung getrennt vom Zauberschaden)
        local pCrit = CritGain(Parts.Kappa(env, "heal"), "heal")
        Add("SPELLCRIT", "heal", pCrit)
        Add("INTELLECT", "heal", critPerInt * pCrit)
        Add("HASTE", "heal", 100 / (100 + haste))
        Add("SPELLHASTE", "heal", 100 / (100 + haste))
    end
end

-- Mana für einen Kampf (beim Leveln samt Pause davor)
function Parts.Mana(env)
    local V, snap, ctx, Add, Zero = ns.Value, env.snap, env.ctx, env.Add, env.Zero
    local mana = N(snap.mana)
    if not (ctx.manaUser and mana and mana > 0) then return end
    env.has.mana, env.assumed.FIGHT = true, true
    local fight = ctx.solo and V.FIGHT.solo or V.FIGHT.group
    local pause = ctx.solo and V.DOWNTIME or 0
    local regen = T(snap.regen)
    local spirit, fromSpirit = Parts.Eff(env, 5), T(snap.spiritRegen)
    local combat, out = N(fromSpirit.combat) or 0, N(fromSpirit.out) or 0
    -- Mana beim Zaubern aus Talenten (Paket 5, ctx.castRegen: „Meditation“, „Arkane Meditation“): meldet der Client
    -- keine Regeneration aus Willenskraft beim Zaubern, gilt der Anteil der Talente (wie Trolls combatRegen in
    -- Parts.Regen; Annahme CAST_REGEN). Im Vorrat des Kampfes nur, was die Regeneration beim Zaubern des Clients
    -- (GetManaRegen, zweiter Wert) erkennbar nicht schon enthält – sonst zählte der Anteil doppelt (Review Paket 5)
    local cast = math.min(100, math.max(0, N(ctx.castRegen) or 0))
    local casting = N(regen.casting) or 0
    if combat == 0 and cast > 0 and out > 0 then
        combat = out * cast / 100
        env.assumed.CAST_REGEN = true
        casting = math.max(casting, combat)
    end
    local pool = mana + casting * fight + (ctx.solo and (N(regen.base) or 0) * pause or 0)
    Add("INTELLECT", "mana", 100 * Parts.ManaPerIntellect(env) / pool)
    Add("MANA", "mana", 100 * Parts.ManaFactor(env) / pool)
    if spirit and spirit > 0 then
        Add("SPIRIT", "mana", 100 * (combat / spirit * fight + out / spirit * pause) / pool)
    end
    Add("MP5", "mana", 100 * (fight + pause) / 5 / pool)
    -- je Prozent Regeneration beim Zaubern (CASTREGEN, Gegenstände): ein Hundertstel der Regeneration aus Willenskraft
    -- außerhalb des Zauberns, solange beim Zaubern noch nicht alles weiterläuft
    if out > 0 then
        if combat >= out then Zero("CASTREGEN", "mana", "CAP") else Add("CASTREGEN", "mana", out / 100 * fight * 100 / pool) end
    end
end

-- Gesundheitsregeneration: nur beim Leveln (allein heilt dich niemand, die Pause zwischen den Kämpfen zählt); in der
-- Gruppe heilt der Heiler – ausdrücklich 0 (Grund GROUP). Erlittener Schaden je Kampf aus den Erwartungswerten des
-- Clients für einen Gegner der Stufe (ExpectedStat CreatureAutoAttackDps über ClientData.Expected):
--   T = Schaden je Sek. · Kampf · (1 − Minderung durch Rüstung) · (1 − Vermeiden) / Anteil körperlichen Schadens
--   HP5: −(Kampf + Pause) / 5 · 100 / T;  Willenskraft: −100 · (im Kampf · Kampf + außerhalb · Pause) / Willenskraft / T
--   (GetHealthRegenFromSpirit je Sekunde; Troll: läuft laut Volkszauber ein Teil im Kampf weiter, ctx.combatRegen)
function Parts.Regen(env)
    local V, snap, ctx, Add, Zero = ns.Value, env.snap, env.ctx, env.Add, env.Zero
    if not env.has.taken then return end
    if not ctx.solo then
        Zero("HP5", "taken", "GROUP")
        Zero("SPIRIT", "taken", "GROUP")
        return
    end
    local e = Expected(env.attacker)
    local dps = e and N(e.creatureDps)
    if not (dps and dps > 0) then return end
    env.assumed.FIGHT, env.assumed.PHYSICAL = true, true
    local fight, pause = V.FIGHT.solo, V.DOWNTIME
    local avoid = math.min(95, env.avoid or V.ENEMY_MISS) / 100
    env.assumed.ENEMY_MISS = true
    -- erlittener Schaden je Kampf: körperlicher Teil ÷ körperlicher Anteil (Parts.PhysShare), weniger um Talente auf
    -- erlittenen Schaden für alles (ctx.damageReduction; Paket 5)
    local dr = math.min(99, math.max(0, N(ctx.damageReduction) or 0)) / 100
    local taken = dps * fight * (1 - (env.mitigation or 0)) * (1 - avoid) * (1 - dr) / Parts.PhysShare(env)
    if taken <= 0 then return end
    env.takenPerFight = taken
    Add("HP5", "taken", -(fight + pause) / 5 * 100 / taken)
    local spirit, fromSpirit = Parts.Eff(env, 5), T(snap.healthFromSpirit)
    local out, combat = N(fromSpirit.out), N(fromSpirit.combat) or 0
    if spirit and spirit > 0 and out then
        local share = N(ctx.combatRegen)
        if combat == 0 and share and share > 0 then combat = out * share / 100 end
        Add("SPIRIT", "taken", -100 * (combat * fight + out * pause) / spirit / taken)
    end
end

-- Widerstände: Minderung m(R) = 0,75 · R / (5 · Gegnerstufe), höchstens 0,75 (Blizzards Formel für den mittleren
-- Widerstand; ExpectedSpellResistance ist geschützt – Annahme RESIST). Der magische Anteil (1 − PHYSICAL) verteilt sich
-- gleich auf die fünf Schulen: p = −(1 − PHYSICAL) / 5 · 100 · (m(R+1) − m(R)) / (1 − m(R)). Heilig hat keinen
-- Widerstand (Blizzards Enum.Damageclass: FirstResist = 2 Feuer) – ausdrücklich 0, Grund HOLY.
function Parts.Resist(env)
    local V, snap, Add, Zero = ns.Value, env.snap, env.Add, env.Zero
    local level = env.attacker
    if not (env.has.taken and level and level > 0) then return end
    env.assumed.RESIST, env.assumed.PHYSICAL = true, true
    local cap = V.RESIST_CAP
    local count = 0
    for _ in pairs(Parts.RESIST) do count = count + 1 end
    local share = (1 - Parts.PhysShare(env)) / count   -- Paket 5: verschoben durch Talente auf Zauberschaden
    local function M(r) return math.min(cap, cap * math.max(0, r) / (5 * level)) end
    -- ohne Wert des Clients für eine Schule (UnitResistance liefert nichts) fehlt die Schule – sie steht dann unter
    -- „Nicht bewertet“, statt still mit 0 Widerstand zu rechnen (Review Paket 8)
    local resist, all, read = T(snap.resist), 0, 0
    for school, key in pairs(Parts.RESIST) do
        local r = N(T(resist[school]).eff)
        if r then
            read = read + 1
            local m = M(r)
            if m >= cap then
                Zero(key, "taken", "CAP")
            else
                local v = -share * 100 * (M(r + 1) - m) / (1 - m)
                Add(key, "taken", v)
                all = all + v
            end
        end
    end
    if read == count then
        if all ~= 0 then Add("ALLRES", "taken", all) else Zero("ALLRES", "taken", "CAP") end
    end
    Zero("HOLYRES", "taken", "HOLY")
end

-- Umrechnungen gelernter Talente („60 % deiner Intelligenz als Zauberschaden“): Ein Punkt des Werts bringt pct % eines
-- Punkts des Ziels, mit dessen Wirkung (Zaubermacht, Heilung, Rüstung ohne den Faktor der Gegenstände, Angriffskraft).
-- Vor den Prozenten auf Werte: Umgerechnet wird der ganze Wert, also auch der Talent-Anteil. Danach die Prozente auf
-- Werte (Talente, Volk, Gestalt: ctx.mul, +10 % Stärke = 1,1): ein Punkt vom Gegenstand zählt so vielfach.
function Parts.Talents(env)
    local V, ctx, Add, p = ns.Value, env.ctx, env.Add, env.p
    for _, c in ipairs(T(ctx.conv)) do
        local key, share = V.CONV_KEY[type(c) == "table" and c.from or ""], type(c) == "table" and N(c.pct) or nil
        if key and share and share > 0 then
            share = share / 100
            if c.to == "spellDamage" and env.spellShare then
                Add(key, "spell", share * env.spellShare)
            elseif c.to == "healing" and env.healShare then
                Add(key, "heal", share * env.healShare)
            elseif c.to == "armor" and env.curves.armor and env.curves.armor.taken then
                Add(key, "taken", share * env.curves.armor.taken.slope)
                env.Per(key, "armor", share)
            elseif c.to == "attackPower" and p.AP and p.AP.melee then
                Add(key, "melee", share * p.AP.melee)
            elseif c.to == "rangedAttackPower" and p.RAP and p.RAP.ranged then
                Add(key, "ranged", share * p.RAP.ranged)
            end
        end
    end
    for key, short in pairs(V.PRIMARY) do
        local m = type(ctx.mul) == "table" and N(ctx.mul[short]) or nil
        if m and m ~= 1 and p[key] then
            for c, v in pairs(p[key]) do p[key][c] = v * m end
        end
        -- die Einheiten je Punkt wachsen mit (Paket 9: der genaue Wert rechnet mit denselben Einheiten wie der Anstieg)
        if m and m ~= 1 and env.qper[key] then
            for q, v in pairs(env.qper[key]) do env.qper[key][q] = v * m end
        end
    end
end

-- Eigener Schaden je Sekunde und sein Bestandteil → dps, "melee" | "ranged" | "spell" | nil: Jäger die Fernkampfwaffe,
-- Zauberer der stärkste Hauptzauber (dps gilt für Dauerwirken genau dieses Zaubers; die Summe der drei überschätzte ihn
-- etwa dreifach – Review Paket 8), sonst die Waffen (UnitDamage). Für den Anteil des Begleiters und für ausgelösten
-- Schaden von Gegenständen (Parts.Items, Paket 10).
function Parts.OwnDps(env)
    if env.class == "HUNTER" and env.rangedDps then return env.rangedDps, "ranged" end
    local first = env.damageSpells and env.damageSpells[1]
    if env.ctx.profile == "caster" and first then return N(first.dps), "spell" end
    if env.meleeDps then return env.meleeDps, "melee" end
    if env.rangedDps then return env.rangedDps, "ranged" end
    return nil
end

-- Gegenstandswirkungen (Paket 10, 30.11.2026; Nutzer: „Benutzen und Procs: Durchschnitt (Empfohlen)“):
--   env.events     Auslöser je Sekunde für ezCore.ItemEffects.ProcRate: weiße Schläge (1 ÷ Waffentempo je Hand; Fähigkeiten
--                  zählen nicht), Fernkampf (1 ÷ Tempo), schädliche bzw. hilfreiche Zauber (1 ÷ Zauberzeit des stärksten
--                  Hauptzaubers), getroffen werden (1 ÷ Value.ENEMY_SWING) und Gegner getötet (beim Leveln
--                  1 ÷ (Kampf + Pause)) – Annahme PROC_EVENTS, sobald ein Proc damit gerechnet wird (Score.Extras)
--   PROCDPS        +1 Schaden je Sekunde ausgelöster Effekte → 100 ÷ eigener Schaden je Sekunde (Parts.OwnDps)
--   PROCHPS        +1 Heilung je Sekunde → 100 ÷ Heilung je Sekunde des stärksten Heilzaubers
--   WEAPONMH/OH/RANGED  +1 Prozentpunkt Schaden mit der Waffe dieser Hand (Waffenart-Talente, ctx.weaponPct: was jetzt
--                  schon gilt) → Anteil der Hand am Nahkampfschaden · 100 ÷ (100 + jetzt)
function Parts.Items(env)
    local V, snap, ctx, Add = ns.Value, env.snap, env.ctx, env.Add
    local ev = {}
    local m = T(snap.melee)
    if env.has.melee then
        local s = N(m.mhSpeed)
        local o = (N(m.ohMax) or 0) > 0 and N(m.ohSpeed) or nil
        local n = (s and s > 0 and 1 / s or 0) + (o and o > 0 and 1 / o or 0)
        if n > 0 then ev.dealMelee = n end
    end
    local r = N(T(snap.ranged).speed)
    if env.has.ranged and r and r > 0 then ev.dealRanged = 1 / r end
    local function Rate(list)
        local first = type(list) == "table" and list[1]
        local t = type(first) == "table" and N(first.time)
        return t and t > 0 and 1 / t or nil
    end
    if env.has.spell then ev.dealHarmful = Rate(env.damageSpells) end
    if env.has.heal then ev.dealHelpful = Rate(env.healSpells) end
    if env.has.taken and (N(V.ENEMY_SWING) or 0) > 0 then ev.takeHit = 1 / V.ENEMY_SWING end
    if ctx.solo then ev.kill = 1 / (V.FIGHT.solo + V.DOWNTIME) end
    env.events = ev
    local own, comp = Parts.OwnDps(env)
    if own and own > 0 and comp and env.has[comp] then Add("PROCDPS", comp, 100 / own) end
    local heal = type(env.healSpells) == "table" and env.healSpells[1]
    local hps = type(heal) == "table" and N(heal.dps)
    if env.has.heal and hps and hps > 0 then Add("PROCHPS", "heal", 100 / hps) end
    -- Waffenart-Talente: nur, wenn eines gelernt ist (sonst blieben die Schlüssel ohne Gegenstück in den Gewichten)
    local any = false
    for _, e in ipairs(T(ctx.weaponTalents)) do
        if e.key == "weaponDamage" then any = true end
    end
    if not any then return end
    local wp = T(ctx.weaponPct)
    if env.mhDps and env.meleeDps and env.meleeDps > 0 then
        Add("WEAPONMH", "melee", 100 * env.mhDps / env.meleeDps / (100 + (N(wp.mh) or 0)))
        if env.ohDps and env.ohDps > 0 then
            Add("WEAPONOH", "melee", 100 * env.ohDps / env.meleeDps / (100 + (N(wp.oh) or 0)))
        end
    end
    if env.rangedDps then Add("WEAPONRANGED", "ranged", 100 / (100 + (N(wp.ranged) or 0))) end
end

-- Anteil des Begleiters am Schaden (0 bis Value.PET_MAX) → Anteil, Quelle ("talent" | "measured" | "assumed") | nil.
-- Quelle der Reihe nach: ezTalent (goals.petShare der Spielweise), gemessen aus den automatischen Angriffen des
-- Begleiters gegen deine (UnitDamage "pet"; der stärkste Hauptzauber beim Zauberer), angenommen (Value.PET_SHARE, nur wenn die
-- Spielweise einen Begleiter hat). Ork: Begleiter macht laut Volkszauber mehr Schaden (ctx.petRace, nicht beim
-- gemessenen Anteil – den rechnet der Client schon ein).
-- Anteil 0 laut ezTalent (seit Paket S3, 03.12.2026: Zerstörung, der Begleiter ist geopfert – wie das Werkzeug rechnet)
-- heißt „kein Schaden des Begleiters angenommen“: Ist doch einer draußen (vor Dämonische Opferung), gilt die Messung;
-- sonst bleibt es bei 0 statt des Rückfalls Value.PET_SHARE.
function Parts.PetShare(env)
    local V, snap, ctx = ns.Value, env.snap, env.ctx
    if ctx.petStyle == "none" then return nil end
    local s, source = N(ctx.petShare), "talent"
    if s == nil or s == 0 then
        local pet = snap.pet
        local petDps = type(pet) == "table" and Dps(pet.mhMin, pet.mhMax, pet.speed) or nil
        local own = Parts.OwnDps(env)
        if petDps and own and own > 0 then s, source = petDps / (petDps + own), "measured" end
    end
    if s == nil and type(ctx.petStyle) == "string" then
        s, source = V.PET_SHARE[env.class], "assumed"
        if s then env.assumed.PET = true end
    end
    if not s or s <= 0 then return nil end
    s = math.min(V.PET_MAX, s)
    local race = N(ctx.petRace)
    if source ~= "measured" and race and race ~= 1 then s = s * race / (s * race + 1 - s) end
    return s, source
end

-- Begleiter: Werte vom Gegenstand bringen nur deinem Teil des Schadens etwas (p_eigen = (1 − s) · p); ob der Begleiter
-- mit dir wächst, klärt die Daten-Probe (Paket 11)
function Parts.Pet(env)
    local s, source = Parts.PetShare(env)
    if not s then return end
    env.petShare, env.petSource = s, source
    for _, row in pairs(env.p) do
        for _, c in ipairs(ns.Value.DEALT) do
            if row[c] then row[c] = row[c] * (1 - s) end
        end
    end
    -- die genauen Kurven gelten ebenso nur für deinen Teil (Paket 9)
    for _, byComp in pairs(env.curves) do
        for _, c in ipairs(ns.Value.DEALT) do
            if byComp[c] then byComp[c].scale = byComp[c].scale * (1 - s) end
        end
    end
end
