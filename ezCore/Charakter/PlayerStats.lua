local Core = ezCore

--[[
    Werte des eigenen Charakters an einer Stelle: Core.PlayerStats (29.11.2026). Anlass: Spieltest des Nutzers mit einem
    Paladin (Schutz, Leveln), wörtlich „das sieht falsch aus (charakter paladin)“, „die ezgear logik scheint unvollständig
    zu sein“ und „für alle klassen... volständig“ – ezGear rechnet seine Bewertung künftig aus den eigenen Werten.
    Bisher lasen drei Stellen die Grundwerte je für sich (ezTalent/Measure.lua,
    ezPanel/Blocks/Stats.lua, ezGear/Level.lua); dieser Leser ist die eine Quelle (Leitlinie 2).

    Quelle (Leitlinie 11): die Werte-Schnittstelle des Clients, wie Blizzards Charakterfenster (Gethe/wow-ui-source,
    Zweig forever, Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua). Formen laut Blizzards Schnittstellenbeschreibung
    (Build 1.60.1.71037): fast alles ist mit UnitStatsRestricted sperrbar (Kampf, Instanz). Darum fragt der Leser vorab
    C_Secrets.ShouldUnitStatsBeSecret(), ruft jede Funktion geschützt (Core.Call) und prüft jeden Wert zuerst auf
    geheim (Leitlinie 6). Ein Wert, der gesperrt ist, fehlt im Abzug und zählt in snap.secret; nur ein Abzug ohne
    gesperrten Wert wird als letzte offene Lesung gemerkt.

      PlayerStats.Read()              → snap | nil, Grund ("secret": der Client sperrt die Werte gerade; "none": er
                                        liefert nichts). snap = {
                                          at, level, health, hpPerSta, secret (Zahl gesperrter Werte),
                                          stat = { [1..5] = { base, eff, pos, neg } } (Stärke, Beweglichkeit, Ausdauer,
                                            Intelligenz, Willenskraft wie UnitStat),
                                          armor = { base, eff, real, bonus } (UnitArmor),
                                          ap, rap (Grundwert + Bonus + Malus),
                                          melee = { mhMin, mhMax, ohMin, ohMax, pos, neg, pct, mhSpeed, ohSpeed },
                                          ranged = { speed, min, max, pos, neg, pct },
                                          crit, rangedCrit, spellCrit, hit, rangedHit, spellHit,
                                          haste = { melee, ranged, spell },
                                          dodge, parry, block, shieldBlock, defense = { base, mod },
                                          spellPower = { [2..7] = Zahl je Schule }, healing,
                                          powerType, mana, regen = { base, casting }, spiritRegen = { out, combat },
                                          dodgeFromAgi (Prozentpunkte Ausweichen aus Beweglichkeit: der Anteil des
                                            Clients × PlayerStats.FRACTION, seit 05.12.2026), parryFromStr (Wert des
                                            Clients ohne Umrechnung, Einheit ungeprüft),
                                          seit 30.11.2026 (Plan „Wirkung auf dich vollständig“, Paket 3):
                                          healthMod, powerMod (GetUnitMaxHealthModifier, GetUnitPowerModifier – Faktor
                                            der Höchstgesundheit bzw. Kraft durch Talente, Volk, Buffs),
                                          resist = { [2..6] = { base, real, eff, bonus } } (UnitResistance je Schule,
                                            RESISTS), expertise = { mh, oh, ranged } (GetExpertise in Prozent laut
                                            Blizzards Forever-Quelle – Camelot/PaperDollFrame.lua GetEnemyDodgeChance
                                            zieht ihn vom Ausweichen in Prozent ab, PaperDollFrameStats.lua zeigt ihn
                                            als „%.1F%%“; im Spiel ungeprüft, 05.12.2026), spellPen (GetSpellPenetration),
                                          healthRegen = { out, combat } (GetHealthRegen), healthFromSpirit = { out, combat }
                                            (GetHealthRegenFromSpirit),
                                          pet = { ap, mhMin, mhMax, speed, stat = { [1..5] = wirksam }, armor, spellBonus }
                                            (nur mit Begleiter: UnitExists("pet"); GetPetSpellBonusDamage),
                                          seit 01.12.2026 (Paket 11): skill = { main, off, ranged = { line, rank, max,
                                            mod } } (Waffenfertigkeit je Hand, ezCore.WeaponSkill; eine Hand fehlt,
                                            wenn dort keine Waffe mit Fertigkeitslinie liegt) }
      PlayerStats.Last()              → die letzte offene Lesung dieser Sitzung (Kopie) | nil
      PlayerStats.Restricted()        → true, wenn der Client die Werte gerade sperrt (C_Secrets), sonst false
      PlayerStats.Slope(fn, stat, value, step)
                                      → Anstieg je Punkt eines Grundwerts über die Umrechnungen des Clients
                                        (fn = "GetAttackPowerForStat", "GetRangedAttackPowerForStat",
                                        "GetCritChanceFromStat", "GetSpellCritChanceFromStat"; stat 1–5; value ohne
                                        Angabe: der eigene wirksame Wert; step Vorgabe 10) | nil. Krit kommt in
                                        Prozentpunkten je Punkt: Funktionen, die einen Anteil liefern, rechnet
                                        PlayerStats.FRACTION um (seit 05.12.2026); Angriffskraft bleibt, wie sie ist
      PlayerStats.FRACTION            { [Funktion] = Faktor auf Prozent } für Umrechnungen des Clients, die einen Anteil
                                        liefern (0,05 = 5 %): GetCritChanceFromStat, GetSpellCritChanceFromStat,
                                        GetDodgeChanceFromAttribute – Quelle beim Wert
      PlayerStats.Constant(name, index, fallback)
                                      → Blizzards Konstante (ATTACK_POWER_MAGIC_NUMBER, MANA_PER_INTELLECT,
                                        CR_DEFENSE_SKILL, STAMINA_BREAK, INTELLECT_BREAK – die beiden Grenzen der
                                        ersten Punkte laut Camelot/PaperDollFrameConstants.lua:24-25, Build
                                        1.60.1.71309, seit 05.12.2026; Tabellen mit index), "client" – oder
                                        fallback, "assumption". Nicht für BASE_MISS_CHANCE_PHYSICAL bzw. _SPELL: Das
                                        sind Reste aus Retail (auf Forever −4,5 … 0), die Fehlchance liefert
                                        ezCore.WeaponSkill (01.12.2026). Ebenso nicht für BLOCK_PER_STRENGTH: auf
                                        Forever ein Rest aus Retail (0,5); Blizzards Wert 1/20 steht in
                                        Core.Model.BV_PER_STR (05.12.2026)
      PlayerStats.SCHOOLS             Schulen der Zaubermacht (2 Heilig … 7 Arkan, wie Blizzards Charakterfenster)
      PlayerStats.RESISTS             Schulen der Widerstände (Enum.Damageclass FirstResist 2 Feuer … LastResist 6 Arkan;
                                        Heilig hat keinen Widerstand); beide aus Core.Schools (Kern/Schools.lua)
      PlayerStats.Rating(cr, wert)    → Prozent für einen Wertungsbetrag laut Client (GetCombatRatingBonusFor-
                                        CombatRatingValue; cr = Index oder Name der Konstante, etwa "CR_EXPERTISE") | nil
      PlayerStats.RATINGS             { [Gegenstandswert] = { [Bereich] = Name der Konstante } }: welche Werte der
                                        Gegenstände Wertungen sind (Treffer, Krit, Tempo, Waffenkunde, Ausweichen,
                                        Parieren, Blocken) und welche Wertung je Bereich (melee, ranged, spell, defense)
                                        sie füllen (seit 14.12.2026, P3-ezGear-06; Quelle beim Wert)
      PlayerStats.RATING_PER_PCT      { [Name der Konstante] = Wertung je 1 % } laut Spieltabelle combatratings des
                                        Builds – nur der Rückfall, wenn der Client nichts sagt
      PlayerStats.RatingPct(wert, bereich)
                                      → Prozent je Punkt einer Wertung, Quelle ("client" | "assumption") | nil (wert
                                        ist keine Wertung); bereich ohne Angabe: der erste der Liste melee, ranged,
                                        spell, defense
      Treffer (hit, rangedHit, spellHit) zählt seit 14.12.2026 wie Blizzards Charakterfenster die Wertung mit:
      GetCombatRatingBonus(CR_HIT_*) + Get…HitModifier (Camelot/PaperDollFrameStats.lua:524-527)
      Bausteine für Leser mit eigener Ausgabe (ezTalent Measure.Stats, ezPanel Werte; 29.11.2026, Leitlinie 2):
      PlayerStats.Returns(name, …)    → alle Rückgaben einer Client-Funktion als Liste (geschützt, Core.Call)
      PlayerStats.Pick(values, i)     → Zahl i der Liste | nil, geheim? (zuerst IsSecret)
      PlayerStats.Value(name, i, …)   → Pick(Returns(name, …), i)
      PlayerStats.AttackPower(ranged) → Grundwert + Bonus + Malus, Bonus, Malus, geheim? (wie Blizzards Charakterfenster;
                                        ein geheimer Teil: nil, nil, nil, true; ohne Grundwert: nil, nil, nil, false)
      PlayerStats.BySchool(name)      → kleinster, größter Wert über SCHOOLS (GetSpellBonusDamage, GetSpellCritChance)
                                        | nil, Zahl geheimer Schulen
      PlayerStats.Defense()           → Verteidigung (Grundwert + Bonus, UnitDefenseSkill) | nil, geheim? (wie bei der
                                        Angriffskraft: ein geheimer Teil macht sie unbekannt)
      PlayerStats.Forget()            vergisst die letzte offene Lesung (Prüfungen)
]]

local PlayerStats = {}
Core.PlayerStats = PlayerStats

-- Nummern der Schulen aus Core.Schools (Kern/Schools.lua; Paket S2 der SSOT/DRY-Prüfung vom 03.12.2026, vorher hier von
-- Hand): GetSpellBonusDamage zählt eins weiter als UnitResistance
PlayerStats.SCHOOLS = Core.Schools.List("spellIndex")
PlayerStats.RESISTS = Core.Schools.List("resistIndex", "resists")
PlayerStats.STEP = 10
-- Umrechnungen des Clients, die einen Anteil liefern (0,05 = 5 %) statt Prozent → Faktor auf Prozentpunkte (Prüfung aller
-- Module vom 05.12.2026, P3-ezGear-03). Quelle: Blizzards Forever-Charakterfenster (Gethe/wow-ui-source, Zweig forever,
-- Build 1.60.1.71309, Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua – lädt laut Blizzard_UIPanels_Game.toc für
-- Forever): :277 GetSpellCritChanceFromStat(…) * 100.0, :316 GetDodgeChanceFromAttribute() * 100.0 und
-- :318 GetCritChanceFromStat(…) * 100.0, ausgegeben als „%.1f%%“ (GlobalStrings DEFAULT_AGILITY_TOOLTIP,
-- DEFAULT_INTELLECT_TOOLTIP). Die Gesamtchancen (GetCritChance, :604) zeigt dieselbe Datei ohne Faktor – sie liefern
-- schon Prozent. GetParryChanceFromAttribute nutzt Forevers Charakterfenster nicht (nur Retails Fassung, dort ohne Faktor):
-- es bleibt ohne Umrechnung, bis ein Spieltest seine Einheit zeigt. GetAttackPowerForStat und
-- GetRangedAttackPowerForStat liefern Angriffskraft und stehen darum nicht hier.
PlayerStats.FRACTION = { GetCritChanceFromStat = 100, GetSpellCritChanceFromStat = 100, GetDodgeChanceFromAttribute = 100 }
-- Wertungen an Gegenständen (Prüfung aller Module vom 05.12.2026, P3-ezGear-06): Treffer, Krit, Ausweichen, Parieren,
-- Blocken, Tempo und Waffenkunde tragen die Gegenstände auf Forever als Wertung (ItemSparse 1.60.1.71309, StatModifier-
-- Typen 31, 32, 13, 14, 15, 36, 37; Blizzards Texte ITEM_MOD_*_RATING „Increases your hit by %s.“ sind für alle gleich
-- gebaut). Blizzards Forever-Charakterfenster rechnet die Wertung in Prozent um (Camelot/PaperDollFrameStats.lua:524-527:
-- GetCombatRatingBonus(CR_HIT_MELEE) + GetHitModifier()). Je Bereich die Wertung, die ein Punkt füllt; Treffer und Krit
-- gelten auch für Zauber (die Typen 18–21 für Zauber-Treffer und -Krit trägt kein Gegenstand des Builds; P3-ezGear-07).
-- Verteidigung fehlt mit Absicht: eine Wertung ist laut Spieltabelle ein Punkt Verteidigung (1 je Punkt, keine Prozent).
PlayerStats.RATINGS = {
    HIT = { melee = "CR_HIT_MELEE", ranged = "CR_HIT_RANGED", spell = "CR_HIT_SPELL" },
    CRIT = { melee = "CR_CRIT_MELEE", ranged = "CR_CRIT_RANGED", spell = "CR_CRIT_SPELL" },
    SPELLHIT = { spell = "CR_HIT_SPELL" },
    SPELLCRIT = { spell = "CR_CRIT_SPELL" },
    HASTE = { melee = "CR_HASTE_MELEE", ranged = "CR_HASTE_RANGED", spell = "CR_HASTE_SPELL" },
    EXPERTISE = { melee = "CR_EXPERTISE" },
    DODGE = { defense = "CR_DODGE" },
    PARRY = { defense = "CR_PARRY" },
    BLOCK = { defense = "CR_BLOCK" },
}
PlayerStats.RATING_AREAS = { "melee", "ranged", "spell", "defense" }
-- Wertung je 1 % laut Spieltabelle gametables/combatratings.txt (FileDataID 1391669, wago.tools wowf 1.60.1.71309,
-- tools/daten/wago/spieltabellen.lua; auf jeder Stufe 1–60 gleich): nur der Rückfall, wenn
-- GetCombatRatingBonusForCombatRatingValue nichts sagt (fehlt, gesperrt) – dann nennt ezGear die Annahme
PlayerStats.RATING_PER_PCT = { CR_HIT_MELEE = 10, CR_HIT_RANGED = 10, CR_HIT_SPELL = 10, CR_CRIT_MELEE = 14,
    CR_CRIT_RANGED = 14, CR_CRIT_SPELL = 14, CR_HASTE_MELEE = 10, CR_HASTE_RANGED = 10, CR_HASTE_SPELL = 10,
    CR_EXPERTISE = 10, CR_DODGE = 12, CR_PARRY = 15, CR_BLOCK = 5 }

local last

-- Rückgaben einer Funktion des Clients (geschützt) als Liste
function PlayerStats.Returns(name, ...)
    return { Core.Call(type(name) == "string" and rawget(_G, name) or nil, ...) }
end
local Read = PlayerStats.Returns

-- Zahl i aus einer Liste von Rückgaben: zuerst auf geheim geprüft (Leitlinie 6) → Zahl | nil, geheim?
function PlayerStats.Pick(values, i)
    local v = type(values) == "table" and values[i] or nil
    if Core.IsSecret(v) then return nil, true end
    if type(v) ~= "number" then return nil, false end
    return v, false
end

function PlayerStats.Value(name, i, ...)
    return PlayerStats.Pick(Read(name, ...), i or 1)
end

function PlayerStats.AttackPower(ranged)
    local v = Read(ranged and "UnitRangedAttackPower" or "UnitAttackPower", "player")
    local base, s1 = PlayerStats.Pick(v, 1)
    local pos, s2 = PlayerStats.Pick(v, 2)
    local neg, s3 = PlayerStats.Pick(v, 3)
    if s1 or s2 or s3 then return nil, nil, nil, true end
    if not base then return nil, nil, nil, false end
    return base + (pos or 0) + (neg or 0), pos or 0, neg or 0, false
end

function PlayerStats.BySchool(name)
    local low, high, secret = nil, nil, 0
    for _, school in ipairs(PlayerStats.SCHOOLS) do
        local v, s = PlayerStats.Value(name, 1, school)
        if s then
            secret = secret + 1
        elseif v then
            if not low or v < low then low = v end
            if not high or v > high then high = v end
        end
    end
    return low, high, secret
end

function PlayerStats.Defense()
    local v = Read("UnitDefenseSkill", "player")
    local base, s1 = PlayerStats.Pick(v, 1)
    local mod, s2 = PlayerStats.Pick(v, 2)
    if s1 or s2 then return nil, true end
    return base and base + (mod or 0) or nil, false
end

-- Tiefe Kopie einer Tabelle aus Zahlen und Tabellen
local function Copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = type(v) == "table" and Copy(v) or v end
    return out
end

function PlayerStats.Restricted()
    local secrets = rawget(_G, "C_Secrets")
    local fn = type(secrets) == "table" and secrets.ShouldUnitStatsBeSecret or nil
    if type(fn) ~= "function" then return false end
    local restricted = Core.Call(fn)
    if Core.IsSecret(restricted) then return true end
    return restricted == true
end

function PlayerStats.Read()
    if PlayerStats.Restricted() then return nil, "secret" end
    local snap, secret = { secret = 0 }, 0
    -- Zahl i aus einer Liste: geheim zählt, alles andere als Zahl ist nil
    local function Pick(values, i)
        local v, isSecret = PlayerStats.Pick(values, i)
        if isSecret then secret = secret + 1 end
        return v
    end
    local function One(name, ...) return Pick(Read(name, ...), 1) end

    snap.level = One("UnitLevel", "player")
    snap.health = One("UnitHealthMax", "player")
    snap.hpPerSta = One("UnitHPPerStamina", "player")
    snap.stat = {}
    for i = 1, 5 do
        local v = Read("UnitStat", "player", i)
        snap.stat[i] = { base = Pick(v, 1), eff = Pick(v, 2), pos = Pick(v, 3), neg = Pick(v, 4) }
    end
    local armor = Read("UnitArmor", "player")
    snap.armor = { base = Pick(armor, 1), eff = Pick(armor, 2), real = Pick(armor, 3), bonus = Pick(armor, 4) }
    -- Angriffskraft wie überall (PlayerStats.AttackPower): ein geheimer Teil macht sie unbekannt und zählt als geheim
    for key, ranged in pairs({ ap = false, rap = true }) do
        local total, _, _, hidden = PlayerStats.AttackPower(ranged)
        if hidden then secret = secret + 1 end
        snap[key] = total
    end
    local dmg = Read("UnitDamage", "player")
    local speed = Read("UnitAttackSpeed", "player")
    snap.melee = { mhMin = Pick(dmg, 1), mhMax = Pick(dmg, 2), ohMin = Pick(dmg, 3), ohMax = Pick(dmg, 4),
        pos = Pick(dmg, 5), neg = Pick(dmg, 6), pct = Pick(dmg, 7), mhSpeed = Pick(speed, 1), ohSpeed = Pick(speed, 2) }
    local ranged = Read("UnitRangedDamage", "player")
    snap.ranged = { speed = Pick(ranged, 1), min = Pick(ranged, 2), max = Pick(ranged, 3), pos = Pick(ranged, 4),
        neg = Pick(ranged, 5), pct = Pick(ranged, 6) }
    snap.crit = One("GetCritChance")
    snap.rangedCrit = One("GetRangedCritChance")
    snap.spellCrit = One("GetSpellCritChance")
    -- Treffer wie Blizzards Charakterfenster: Zuschlag (Get…HitModifier) plus Wertung (GetCombatRatingBonus(CR_HIT_*),
    -- Camelot/PaperDollFrameStats.lua:524-527; P3-ezGear-06 – vorher nur der Zuschlag, die Treffer-Kurve setzte mit
    -- Trefferwertung an Gegenständen zu niedrig an). Ohne die Konstante oder die Funktion bleibt es beim Zuschlag; eine
    -- gesperrte Wertung zählt als geheim (dann gilt der Abzug ohnehin nicht als offene Lesung)
    local function Hit(modifier, cr)
        local mod = One(modifier)
        local index = PlayerStats.Constant(cr)
        if mod == nil or type(index) ~= "number" or type(rawget(_G, "GetCombatRatingBonus")) ~= "function" then
            return mod
        end
        local bonus = One("GetCombatRatingBonus", index)
        return bonus and mod + bonus or mod
    end
    snap.hit = Hit("GetHitModifier", "CR_HIT_MELEE")
    snap.rangedHit = Hit("GetRangedHitModifier", "CR_HIT_RANGED")
    snap.spellHit = Hit("GetSpellHitModifier", "CR_HIT_SPELL")
    snap.haste = { melee = One("GetMeleeHaste"), ranged = One("GetRangedHaste"), spell = One("UnitSpellHaste", "player") }
    snap.dodge = One("GetDodgeChance")
    snap.parry = One("GetParryChance")
    snap.block = One("GetBlockChance")
    snap.shieldBlock = One("GetShieldBlock")
    local defense = Read("UnitDefenseSkill", "player")
    snap.defense = { base = Pick(defense, 1), mod = Pick(defense, 2) }
    snap.spellPower = {}
    for _, school in ipairs(PlayerStats.SCHOOLS) do snap.spellPower[school] = One("GetSpellBonusDamage", school) end
    snap.healing = One("GetSpellBonusHealing")
    snap.powerType = One("UnitPowerType", "player")
    local enum = rawget(_G, "Enum")
    local manaType = type(enum) == "table" and type(enum.PowerType) == "table" and enum.PowerType.Mana or 0
    snap.mana = One("UnitPowerMax", "player", manaType)
    local regen = Read("GetManaRegen")
    snap.regen = { base = Pick(regen, 1), casting = Pick(regen, 2) }
    local spirit = Read("GetManaRegenFromSpirit")
    snap.spiritRegen = { out = Pick(spirit, 1), combat = Pick(spirit, 2) }
    -- Anteil des Clients in Prozentpunkten (PlayerStats.FRACTION, P3-ezGear-03)
    local dodgeFromAgi = One("GetDodgeChanceFromAttribute")
    snap.dodgeFromAgi = dodgeFromAgi and dodgeFromAgi * PlayerStats.FRACTION.GetDodgeChanceFromAttribute or nil
    snap.parryFromStr = One("GetParryChanceFromAttribute")
    -- Paket 3 des Plans „Wirkung auf dich vollständig“ (30.11.2026): was ezGear für Widerstände, Waffenkunde,
    -- Zauberdurchschlag, Regeneration, Gesundheit und Kraft in Prozent und Begleiter braucht
    snap.healthMod = One("GetUnitMaxHealthModifier", "player")
    snap.powerMod = One("GetUnitPowerModifier", "player")
    snap.resist = {}
    for _, school in ipairs(PlayerStats.RESISTS) do
        local v = Read("UnitResistance", "player", school)
        snap.resist[school] = { base = Pick(v, 1), real = Pick(v, 2), eff = Pick(v, 3), bonus = Pick(v, 4) }
    end
    local expertise = Read("GetExpertise")
    snap.expertise = { mh = Pick(expertise, 1), oh = Pick(expertise, 2), ranged = Pick(expertise, 3) }
    snap.spellPen = One("GetSpellPenetration")
    local hr = Read("GetHealthRegen")
    snap.healthRegen = { out = Pick(hr, 1), combat = Pick(hr, 2) }
    local hs = Read("GetHealthRegenFromSpirit")
    snap.healthFromSpirit = { out = Pick(hs, 1), combat = Pick(hs, 2) }
    local exists = Read("UnitExists", "pet")[1]
    if Core.IsSecret(exists) then
        secret = secret + 1
    elseif exists then
        -- Angriffskraft wie beim Spieler (PlayerStats.AttackPower): ein geheimer Teil macht sie unbekannt und zählt einmal
        local ap = Read("UnitAttackPower", "pet")
        local base, s1 = PlayerStats.Pick(ap, 1)
        local pos, s2 = PlayerStats.Pick(ap, 2)
        local neg, s3 = PlayerStats.Pick(ap, 3)
        local petAp = base and base + (pos or 0) + (neg or 0) or nil
        if s1 or s2 or s3 then
            secret, petAp = secret + 1, nil
        end
        local dmg, speed, armor = Read("UnitDamage", "pet"), Read("UnitAttackSpeed", "pet"), Read("UnitArmor", "pet")
        snap.pet = { ap = petAp, mhMin = Pick(dmg, 1), mhMax = Pick(dmg, 2),
            speed = Pick(speed, 1), armor = Pick(armor, 2), spellBonus = One("GetPetSpellBonusDamage"), stat = {} }
        for i = 1, 5 do snap.pet.stat[i] = Pick(Read("UnitStat", "pet", i), 2) end
    end
    -- seit 01.12.2026 (Paket 11): Waffenfertigkeit je Hand (ezCore.WeaponSkill: Linie, Rang, Höchstwert, Zuschlag)
    local WS = Core.WeaponSkill
    if WS then
        snap.skill = {}
        for _, hand in ipairs({ "main", "off", "ranged" }) do
            local info = WS.Hand(hand)
            if info then snap.skill[hand] = { line = info.line, rank = info.rank, max = info.max, mod = info.mod } end
        end
    end

    snap.secret = secret
    if not snap.health and secret > 0 then return nil, "secret" end
    if not snap.health and not snap.level then return nil, "none" end
    snap.at = Core.Uptime()
    if secret == 0 then last = Copy(snap) end
    return snap
end

function PlayerStats.Last()
    return last and Copy(last) or nil
end

function PlayerStats.Slope(fn, stat, value, step)
    local f = type(fn) == "string" and rawget(_G, fn) or nil
    stat = Core.Num(stat)
    if type(f) ~= "function" or not stat or stat < 1 or stat > 5 then return nil end
    step = Core.Num(step) or PlayerStats.STEP
    value = Core.Num(value)
    if not value then
        local v = { Core.Call(rawget(_G, "UnitStat"), "player", stat) }
        if Core.IsSecret(v[2]) then return nil end
        value = Core.Num(v[2])
    end
    if not value or step <= 0 then return nil end
    local a, b = Core.Call(f, stat, value), Core.Call(f, stat, value + step)
    if Core.IsSecret(a) or Core.IsSecret(b) or type(a) ~= "number" or type(b) ~= "number" then return nil end
    return (b - a) / step * (PlayerStats.FRACTION[fn] or 1)
end

function PlayerStats.Constant(name, index, fallback)
    local v = type(name) == "string" and rawget(_G, name) or nil
    if Core.IsSecret(v) then return fallback, "assumption" end
    if type(v) == "table" then
        local i = Core.Num(index)
        v = i and v[i] or nil
        if Core.IsSecret(v) then return fallback, "assumption" end
    end
    if type(v) == "number" then return v, "client" end
    return fallback, "assumption"
end

function PlayerStats.Rating(cr, value)
    if type(cr) == "string" then cr = PlayerStats.Constant(cr) end
    cr, value = Core.Num(cr), Core.Num(value)
    if not cr or not value then return nil end
    local r = Core.Call(rawget(_G, "GetCombatRatingBonusForCombatRatingValue"), cr, value)
    if Core.IsSecret(r) or type(r) ~= "number" then return nil end
    return r
end

function PlayerStats.RatingPct(key, area)
    local areas = type(key) == "string" and PlayerStats.RATINGS[key] or nil
    if not areas then return nil end
    local name = area and areas[area] or nil
    if not name then
        for _, a in ipairs(PlayerStats.RATING_AREAS) do
            if areas[a] then
                name = areas[a]
                break
            end
        end
    end
    local r = PlayerStats.Rating(name, PlayerStats.STEP)
    if r and r > 0 then return r / PlayerStats.STEP, "client" end
    local per = PlayerStats.RATING_PER_PCT[name]
    if not per then return nil end
    return 1 / per, "assumption"
end

function PlayerStats.Forget()
    last = nil
end
