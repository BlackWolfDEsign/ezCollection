local _, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Gewichtung: wie viel ein Punkt jedes Werts für den Charakter wert ist.

    Standard je Klasse und Rolle (Schaden, Nahkampf, Zauberschaden, Tank, Heilung). „Automatisch“ wählt die Rolle
    aus dem Talentbaum mit den meisten bestätigten Punkten (Core.Talents, Weights.TreeProfile), ohne Punkte die
    Leveling-Rolle der Klasse. Bis zum 24.11.2026 fragte es die Spezialisierung des Clients über eine Globale, die es auf
    Forever nicht gibt – es galt immer die Leveling-Rolle.
    Werte für Treffer und kritische Treffer gelten je Prozentpunkt („+1 % Trefferchance“ wie auf Forever-Gegenständen).
    Die Tabellen gelten für Stufe 60; für die Stufe des Charakters rechnet Level.lua sie um (Prozent-Werte, Rüstung aus der
    Formel des Clients). Rüstung steht darum in keiner Tabelle als eigener Wert, außer als Rückfall ohne Client-Tabelle.
    Eigene Werte: Pawn-Skalen als Text einfügen, z. B.
      ( Pawn: v1: "Verstärkung": Class=Shaman, Strength=1, Agility=0.6, Stamina=0.3, MeleeDps=4 )
    Pawn-Skalen gelten für alle Charaktere, gewählt wird je Charakter (ezGearDB.chars[charKey].scale).

    HERKUNFT der Standardwerte (Weights.DEFAULTS; Leitlinien 10 und 11, Gesamtreview 18.11.2026, T5-9): eigene,
    von Hand geschätzte Startwerte, angelegt mit dem Modulgerüst von ezGear (git log -S: 67554cb0, 13.11.2026) – keine
    Simulation und nicht aus Pawn oder einem anderen Addon übernommen. Tank-Tabellen seit 25.11.2026 aus ezTalents
    Rechenmodell (tools/talent_sim.lua, Sim.Gear für den Tank ohne Talente), damit beide Quellen dasselbe sagen; von Hand bleiben
    darin Blockwert, Zaubermacht, Intelligenz, Distanzwaffe und Gesundheitsregeneration. Im Spiel nennt Weights.Source() die Quelle der
    aktiven Gewichtung („ezGears Standardwerte“ bzw. die eingefügte Pawn-Skala; Texte WEIGHTS_SOURCE_DEFAULT und
    WEIGHTS_SOURCE_PAWN).
    HUNTER_MELEE (Jäger Überleben, Nahkampf; Prüfung aller Module vom 05.12.2026, P3-ezGear-01) ebenso aus ezTalents
    Rechenmodell: Sim.Gear für die Spielweise „sv“ des Jägers (Sim.SPECS, Profil melee) ohne Talente; Build 1.60.1.71309,
    Stand 05.12.2026. Nicht übernommen ist Tempo (keine Standardtabelle führt es, wie bei den Tanks – es zählt über die Wirkung
    auf dich). Von Hand: Distanzwaffe 1,06 (ein Zehntel des Nahkampf-Waffenschadens, wie umgekehrt bei HUNTER_DPS – die
    Distanzwaffe eröffnet den Kampf) und Rüstung 0,01 (wie HUNTER_DPS).
    Zauberer und Heiler (Prüfung aller Module vom 05.12.2026, P3-ezGear-07, gebaut 14.12.2026): Krit (CRIT) und Treffer (HIT)
    mit dem Wert von Zauberkrit bzw. Zaubertreffer derselben Tabelle, Heiler nur Krit. Laut ItemSparse 1.60.1.71309 trägt kein
    Gegenstand Zauber-Treffer- oder Zauber-Krit-Wertung (Typen 18–21), Krit- und Trefferwertung (32, 31) gelten auch für Zauber
    (Spieltabelle combatratings: „Crit - Spell“ = „Crit - Melee“, „Hit - Spell“ = „Hit - Melee“; Blizzards
    Camelot/PaperDollFrameStats.lua:527 rechnet den Zaubertreffer aus CR_HIT_SPELL).

    Dritte Quelle (Paket ezgear/talent-empfehlung; Wunsch des Nutzers vom 20.11.2026: „anhand eztalent dem
    ausgewählten talentbaum/spielstil ausrüstung und waffen empfehlung geben … genau da mit einfließen lassen“): Läuft
    ezTalent, nimmt „Automatisch“ die Gewichte seines Rechenmodells für die Verteilung, die zu deinem Fragebogen bzw.
    deinen Talenten passt (ezCore.API("ezTalent").GearAdvice; Werte aus tools/talent_sim.lua, computed.gear). Ohne
    ezTalent oder ohne passende Verteilung bleibt es bei den Standardwerten je Rolle. Text WEIGHTS_SOURCE_TALENT.
]]

local Weights = {}
ns.Weights = Weights

local EMPTY = {}

---------------------------------------------------------------------------
-- Standardwerte (Klasse → Profile; das erste ist die Leveling-Wahl ohne Talentpunkte)
---------------------------------------------------------------------------

local W = {}

W.WARRIOR_DPS = { STRENGTH = 1, AGILITY = 0.65, STAMINA = 0.3, AP = 0.5, CRIT = 10, HIT = 10, MELEEDPS = 4,
    RANGEDDPS = 0.5, ARMOR = 0.02, DEFENSE = 0.1, DODGE = 4, PARRY = 3, HP5 = 0.5, SPIRIT = 0.05 }
W.WARRIOR_TANK = { STAMINA = 1, STRENGTH = 0.16, AGILITY = 0.33, ARMOR = 0.05, DEFENSE = 0.83, DODGE = 5.27, PARRY = 5.27,
    BLOCK = 1.76, BLOCKVALUE = 0.4, HIT = 2.2, CRIT = 1.32, AP = 0.08, MELEEDPS = 1.1, RANGEDDPS = 0.2, HP5 = 0.5 }
W.PALADIN_DPS = { STRENGTH = 1, AGILITY = 0.5, INTELLECT = 0.35, STAMINA = 0.3, AP = 0.5, CRIT = 8, HIT = 8,
    SPELL = 0.3, MELEEDPS = 3.5, ARMOR = 0.02, MP5 = 0.5, SPIRIT = 0.1 }
W.PALADIN_HEAL = { INTELLECT = 1, HEAL = 0.6, SPELL = 0.6, MP5 = 1.5, SPELLCRIT = 8, CRIT = 8, SPIRIT = 0.2,
    STAMINA = 0.3, ARMOR = 0.005 }
W.PALADIN_TANK = { STAMINA = 1, STRENGTH = 0.16, AGILITY = 0.33, DEFENSE = 0.83, ARMOR = 0.05, DODGE = 5.27, PARRY = 5.27,
    BLOCK = 1.76, BLOCKVALUE = 0.4, SPELL = 0.2, INTELLECT = 0.1, HIT = 2.2, CRIT = 1.32, AP = 0.08, MELEEDPS = 1.1 }
W.HUNTER_DPS = { AGILITY = 1, RAP = 0.5, AP = 0.45, INTELLECT = 0.3, STAMINA = 0.3, CRIT = 10, HIT = 10,
    RANGEDDPS = 4, MELEEDPS = 0.4, STRENGTH = 0.05, SPIRIT = 0.05, MP5 = 0.5, ARMOR = 0.01 }
-- Überleben im Nahkampf (P3-ezGear-01): aus ezTalents Rechenmodell, Herkunft im Kopf
W.HUNTER_MELEE = { AGILITY = 1, STRENGTH = 0.76, AP = 0.76, INTELLECT = 0.16, STAMINA = 0.36, CRIT = 12.76, HIT = 12.76,
    MELEEDPS = 10.63, RANGEDDPS = 1.06, DEFENSE = 0.26, DODGE = 1.91, PARRY = 1.91, MP5 = 0.26, ARMOR = 0.01 }
W.ROGUE_DPS = { AGILITY = 1, STRENGTH = 0.5, AP = 0.5, STAMINA = 0.3, CRIT = 10, HIT = 12, MELEEDPS = 4,
    RANGEDDPS = 0.3, ARMOR = 0.01, DODGE = 3 }
W.PRIEST_DPS = { SPELL = 1, INTELLECT = 0.8, SPIRIT = 0.8, STAMINA = 0.4, SPELLHIT = 10, SPELLCRIT = 6, HIT = 10,
    CRIT = 6, MP5 = 1, HEAL = 0.1, RANGEDDPS = 1.5, ARMOR = 0.005 }
W.PRIEST_HEAL = { INTELLECT = 1, SPIRIT = 0.6, HEAL = 0.6, SPELL = 0.6, MP5 = 1.5, SPELLCRIT = 6, CRIT = 6,
    STAMINA = 0.3, RANGEDDPS = 0.5, ARMOR = 0.005 }
W.SHAMAN_MELEE = { STRENGTH = 1, AGILITY = 0.6, AP = 0.5, INTELLECT = 0.3, STAMINA = 0.3, CRIT = 9, HIT = 9,
    MELEEDPS = 4, SPELL = 0.2, MP5 = 0.3, ARMOR = 0.02 }
W.SHAMAN_CASTER = { SPELL = 1, INTELLECT = 1, SPELLCRIT = 8, SPELLHIT = 8, CRIT = 8, HIT = 8, MP5 = 1.2,
    STAMINA = 0.3, SPIRIT = 0.2, HEAL = 0.2, ARMOR = 0.01 }
W.SHAMAN_HEAL = { INTELLECT = 1, HEAL = 0.6, SPELL = 0.6, MP5 = 1.5, SPELLCRIT = 6, CRIT = 6, SPIRIT = 0.2,
    STAMINA = 0.3, ARMOR = 0.01 }
W.MAGE_DPS = { SPELL = 1, INTELLECT = 0.9, SPELLHIT = 10, SPELLCRIT = 8, HIT = 10, CRIT = 8, STAMINA = 0.4,
    SPIRIT = 0.3, MP5 = 0.8, RANGEDDPS = 1.5, ARMOR = 0.005 }
W.WARLOCK_DPS = { SPELL = 1, STAMINA = 0.6, INTELLECT = 0.6, SPELLHIT = 10, SPELLCRIT = 6, HIT = 10, CRIT = 6,
    SPIRIT = 0.3, MP5 = 0.5, RANGEDDPS = 1.5, ARMOR = 0.005 }
W.DRUID_MELEE = { AGILITY = 1, STRENGTH = 0.9, AP = 0.45, STAMINA = 0.3, CRIT = 9, HIT = 9, ARMOR = 0.02,
    INTELLECT = 0.1 }
W.DRUID_TANK = { STAMINA = 1, AGILITY = 0.33, ARMOR = 0.05, STRENGTH = 0.16, DEFENSE = 0.83, DODGE = 5.27, HIT = 2.2,
    CRIT = 1.32, AP = 0.08 }
W.DRUID_CASTER = { SPELL = 1, INTELLECT = 0.9, SPELLCRIT = 8, SPELLHIT = 8, CRIT = 8, HIT = 8, SPIRIT = 0.4, MP5 = 1,
    STAMINA = 0.3, HEAL = 0.2 }
W.DRUID_HEAL = { INTELLECT = 1, HEAL = 0.6, SPELL = 0.6, SPIRIT = 0.6, MP5 = 1.5, SPELLCRIT = 6, CRIT = 6, STAMINA = 0.3 }
Weights.DEFAULTS = W

--[[
    Prioritäten je Rolle für die Bewertung aus der Wirkung auf dich (Value.lua, 29.11.2026), wenn ezTalent keine nennt:
    Wert je 1 % Änderung eines Bestandteils (Gesundheit, erlittener Schaden, eigener Schaden nach Art, Heilung, Mana).
    HERKUNFT: ezTalents Rechenmodell (tools/talent_sim.lua, M.PROFILES samt M.PROFILE_ADD, Grundverteilung ohne
    Abweichung; solo = Abweichung „Leveln“ aus M.VARIANTS: Gesundheit +0,3, erlittener Schaden +0,6, Ausdauer +0,2,
    Kosten × 1,5) nach derselben Regel wie die Gewichte (Gesundheit = größere von health und stat.sta × 0,6; Schaden
    dmg.phys bzw. dmg.spell; Heilung dmg.heal; Mana cost.manapct). Abgleich: tools/Tests/gewichtung_talente_test.lua.
    Tank beim Leveln (seit 16.12.2026, M.VARIANTS.leveling.profiles.tank; Spieltest: Schutz-Paladin Stufe 26, eine Axt mit
    „Nahkampfschaden +10 %, Gesundheit −3 %“ stand bei „± 0 %“; Entscheidung des Nutzers „Schaden voll zählen
    (Empfohlen)“): eigener Schaden 1 wie beim Nahkämpfer, Gesundheit 0,6, erlittener Schaden 1,2 – in Gruppen und
    Instanzen (base) bleibt das Tank-Profil.
]]
Weights.GOALS = {
    melee = { base = { health = 0.1, taken = 0.2, melee = 1, mana = 0.05 },
        solo = { health = 0.4, taken = 0.8, melee = 1, mana = 0.075 } },
    ranged = { base = { health = 0.1, taken = 0.2, ranged = 1, mana = 0.15 },
        solo = { health = 0.4, taken = 0.8, ranged = 1, mana = 0.225 } },
    caster = { base = { health = 0.1, taken = 0.2, spell = 1, mana = 0.4 },
        solo = { health = 0.4, taken = 0.8, spell = 1, mana = 0.6 } },
    healer = { base = { health = 0.15, taken = 0.3, heal = 1, spell = 0.05, mana = 0.8 },
        solo = { health = 0.45, taken = 0.9, heal = 1, spell = 0.05, mana = 1.2 } },
    tank = { base = { health = 0.8, taken = 1.5, melee = 0.3, mana = 0.05 },
        solo = { health = 0.6, taken = 1.2, melee = 1, mana = 0.075 } },
}

-- Klasse → Profile (Rolle); das erste gilt, solange keine Talentpunkte vergeben sind.
Weights.CLASS_PROFILES = {
    WARRIOR = { "DPS", "TANK" },
    PALADIN = { "DPS", "HEAL", "TANK" },
    HUNTER = { "DPS", "MELEE" },   -- MELEE: Überleben im Nahkampf (P3-ezGear-01)
    ROGUE = { "DPS" },
    PRIEST = { "DPS", "HEAL" },
    SHAMAN = { "MELEE", "CASTER", "HEAL" },
    MAGE = { "DPS" },
    WARLOCK = { "DPS" },
    DRUID = { "MELEE", "CASTER", "TANK", "HEAL" },
}

-- Profil eines Talentbaums | nil: Rolle und Reichweite aus ezCore (Core.Talents.Role, die eine Zuordnung mit Quelle). Zuerst
-- das Profil, das genau zur Reichweite passt (Nahkampf MELEE, Zauberschaden CASTER, Fernkampf DPS) – so bekommt der Jäger
-- für Überleben „Nahkampf“ (P3-ezGear-01; vorher gewann „DPS“ als erster Eintrag); hat die Klasse keines, heißt Schaden DPS.
-- Druide „Wilder Kampf“ ist Katze (wie ohne Talentpunkte), den Bären wählt der Spieler im Menü „Gewichtung“.
local ROLE_PROFILE = { TANK = "TANK", HEALER = "HEAL" }
local RANGE_PROFILE = { melee = "MELEE", caster = "CASTER", ranged = "DPS" }
function Weights.TreeProfile(class, n)
    local profiles = Weights.CLASS_PROFILES[class or ""]
    local role, range = Core.Talents.Role(class, n)
    if not (profiles and role) then return nil end
    local want = ROLE_PROFILE[role] or RANGE_PROFILE[range or ""] or "DPS"
    for _, profile in ipairs(profiles) do
        if profile == want then return profile end
    end
    if role == "DAMAGER" then
        for _, profile in ipairs(profiles) do
            if profile == "DPS" then return profile end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- „Gut für“ im Item-Wissen von ezCore (Knowledge.SetStatGoodFor): ein Wert ist gut für die Klassen, in deren
-- Standard-Gewichtung er zählt – mindestens GOOD_FOR_SHARE des höchsten Gewichts, das irgendeine Klasse ihm gibt
-- (die Schlüssel zählen je Punkt bzw. je Prozent, nur so sind sie vergleichbar). Zählt er für jede Klasse (Ausdauer,
-- Rüstung) oder für keine (Widerstände), ist er gut für alle (nil). Eingefügte Pawn-Skalen zählen hier nicht: sie
-- rechnen in Pawns eigenem Maßstab und gelten für einen Charakter, „Gut für“ für alle.
---------------------------------------------------------------------------

Weights.GOOD_FOR_SHARE = 0.3

-- Werte, die das Item-Wissen anders schneidet als ezGear
local GOOD_FOR_ALIAS = { DPS = { "MELEEDPS", "RANGEDDPS" } }

local goodFor   -- [Wert] = { [Klasse] = true } oder false (gut für alle)

local function BuildGoodFor()
    local best, top, stats = {}, {}, {}
    for class, roles in pairs(Weights.CLASS_PROFILES) do
        best[class] = {}
        for _, role in ipairs(roles) do
            for stat, value in pairs(W[class .. "_" .. role] or EMPTY) do
                if type(value) == "number" and value > 0 then
                    stats[stat] = true
                    if value > (best[class][stat] or 0) then best[class][stat] = value end
                    if value > (top[stat] or 0) then top[stat] = value end
                end
            end
        end
    end
    local result = {}
    for stat in pairs(stats) do
        local set, all = {}, true
        for class in pairs(Weights.CLASS_PROFILES) do
            local value = best[class][stat]
            if not value then all = false end
            if value and value >= top[stat] * Weights.GOOD_FOR_SHARE then set[class] = true end
        end
        result[stat] = not all and set or false
    end
    return result
end

-- Klassen-Menge eines Werts (Schlüssel wie im Item-Wissen) oder nil = gut für alle
function Weights.GoodFor(stat)
    if type(stat) ~= "string" then return nil end
    goodFor = goodFor or BuildGoodFor()
    local alias = GOOD_FOR_ALIAS[stat]
    if alias then
        local union
        for _, key in ipairs(alias) do
            local set = goodFor[key]
            if set == false then return nil end
            if set then
                union = union or {}
                for class in pairs(set) do union[class] = true end
            end
        end
        return union
    end
    return goodFor[stat] or nil
end

do
    local K = Core.Knowledge
    if K and type(K.SetStatGoodFor) == "function" then K.SetStatGoodFor(Weights.GoodFor) end
end

---------------------------------------------------------------------------
-- Gewählte Gewichtung des Charakters
---------------------------------------------------------------------------

-- Talentbaum → Rolle des Profils, Name des Baums | nil (keine Punkte oder unbekannt: dann gilt die Leveling-Rolle)
function Weights.SpecRole(class)
    local tree = Core.Talents.MainTree()
    local role = tree and Weights.TreeProfile(class, tree)
    if not role then return nil end
    return role, Core.Talents.TreeName(tree)
end

-- Liefert der Client die Talente (noch) nicht? Dann ist die Leveling-Rolle unter „Automatisch“ nur ein Platzhalter.
function Weights.RoleUnknown()
    local _, known = Core.Talents.MainTree()
    return known == false
end

local function ClassOf()
    if ns.playerClass then return ns.playerClass end
    return Core.PlayerClass()
end

-- Schlüssel der gewählten Gewichtung: "auto", "DEF:WARRIOR_TANK" oder "PAWN:<Name>"
function Weights.Choice()
    local choice = ns.Char().scale
    if type(choice) ~= "string" or choice == "" then return "auto" end
    if choice:sub(1, 5) == "PAWN:" and not (ns.db and ns.db.scales[choice:sub(6)]) then return "auto" end
    if choice:sub(1, 4) == "DEF:" and not W[choice:sub(5)] then return "auto" end
    return choice
end

function Weights.SetChoice(choice)
    ns.Char().scale = (choice ~= "auto") and choice or nil
    ns.Changed()
    if ns.RefreshOwn then ns.RefreshOwn() end
end

-- Ausrüstungswerte aus ezTalent (Rechenmodell) → { weights, weapon, weapons, name, reason, pct, source } | nil.
-- Ein Fehler in ezTalent landet in ezCores Fehlerliste unter ezTalent (Core.Try); dann gelten die Standardwerte.
-- Zwischengespeichert bis ezTalent eine neue Wahl meldet (EZTALENT_GEAR_CHANGED, Zuhörer in Core.lua):
-- Score.Of vergleicht die Gewichte über die Tabelle – eine neue Tabelle je Frage leerte seinen Speicher jedes Mal
-- (Review vor dem Merge). ezTalent sagt false für „sicher keine“ (gemerkt) und nil für „noch nicht bereit“ (nicht
-- gemerkt, die nächste Frage versucht es wieder).
local talentCache
function Weights.Talent()
    if talentCache ~= nil then return talentCache or nil end
    local api = Core.API and Core.API("ezTalent")
    if type(api) ~= "table" or type(api.GearAdvice) ~= "function" then return nil end
    local ok, advice = Core.Try("ezTalent", "GearAdvice (ezGear)", api.GearAdvice)
    if not ok then
        talentCache = false
        return nil
    end
    if advice == nil then return nil end
    if type(advice) ~= "table" or type(advice.weights) ~= "table" or next(advice.weights) == nil then advice = false end
    talentCache = advice
    return advice or nil
end

function Weights.ForgetTalent()
    talentCache = nil
end

--[[
    Waffenschaden je Sekunde zählt an jedem Waffenplatz (Nutzer am 24.11.2026 zum Schurken mit dem besseren Bogen: „stimmt
    die ezgear aussage (schurke mit bogen)?“). ezTalents Rechenmodell gibt nur der Waffe der Spielweise ein Gewicht
    (Nahkämpfer: kein Distanzschaden, Zauberer: auch kein Zauberstab) – der Bogen hatte dann „keine Werte, die zählen“.
    Fehlt MELEEDPS oder RANGEDDPS, gilt der Wert der Standardtabelle deiner Klasse und Rolle, umgerechnet auf den Maßstab
    der Gewichtung (Verhältnis des stärksten Grundwerts der Tabelle); hat auch die Tabelle keinen (Zauberer im Nahkampf),
    gilt WEAPON_FLOOR – so entscheidet der Schaden zwischen sonst gleichen Teilen. Ein eigenes Gewicht, auch 0, bleibt; Pawn-Skalen
    bleiben, wie der Spieler sie eingefügt hat.
]]
Weights.WEAPON_KEYS = { "MELEEDPS", "RANGEDDPS" }
Weights.WEAPON_FLOOR = 0.05
local PRIMARY = { "STRENGTH", "AGILITY", "INTELLECT", "STAMINA" }

-- Verhältnis der Maßstäbe: Gewicht des stärksten Grundwerts der Standardtabelle in weights geteilt durch das dortige
local function ScaleOf(weights, base)
    local best
    for _, key in ipairs(PRIMARY) do
        if (base[key] or 0) > (best and base[best] or 0) then best = key end
    end
    local value = best and weights[best]
    if type(value) ~= "number" or value <= 0 then return 1 end
    return value / base[best]
end

local filled = setmetatable({}, { __mode = "k" })     -- [weights] = { [Schlüssel der Standardtabelle] = Tabelle }

-- Weights.WithWeapons(weights, key) → Gewichte mit beiden Waffen-Schlüsseln (dieselbe Tabelle, wenn nichts fehlt), ergänzt?
-- key: Schlüssel der Standardtabelle („ROGUE_DPS“). Dieselbe Ergebnis-Tabelle je Eingabe (Score.Of vergleicht sie).
function Weights.WithWeapons(weights, key)
    if type(weights) ~= "table" then return weights, false end
    if weights.MELEEDPS ~= nil and weights.RANGEDDPS ~= nil then return weights, false end
    local per = filled[weights]
    if not per then
        per = {}
        filled[weights] = per
    end
    local out = per[key or "?"]
    if not out then
        local base = W[key or ""] or EMPTY
        local scale = ScaleOf(weights, base)
        out = {}
        for k, v in pairs(weights) do out[k] = v end
        for _, k in ipairs(Weights.WEAPON_KEYS) do
            if out[k] == nil then
                out[k] = base[k] and math.max(Core.Round(base[k] * scale, 2), 0.01) or Weights.WEAPON_FLOOR
            end
        end
        per[key or "?"] = out
    end
    return out, true
end

-- Schlüssel der Standardtabelle für den Charakter (Rolle des Talentbaums, sonst die Leveling-Rolle) oder nil
local function DefaultKey(class)
    local profiles = Weights.CLASS_PROFILES[class or ""]
    if not profiles then return nil end
    return class .. "_" .. (Weights.SpecRole(class) or profiles[1])
end

-- Gewichtung einer Wahl auflösen → weights, label, key ("DEF:<Klasse>_<Rolle>", "PAWN:<Name>" oder "TALENT" für
-- ezTalents Werte unter „Automatisch“; "TALENT" ist keine eigene Wahl und wird nie zurückgeschrieben)
function Weights.Resolve(choice)
    local class = ClassOf()
    if choice:sub(1, 5) == "PAWN:" then
        local name = choice:sub(6)
        return ns.db.scales[name].weights, name, choice
    end
    if choice:sub(1, 4) == "DEF:" then
        local key = choice:sub(5)
        return (Weights.WithWeapons(W[key], key)), Weights.ProfileLabel(key), choice
    end
    -- automatisch: zuerst ezTalents Rechenmodell für deine Spielweise, sonst die Standardwerte je Rolle
    local talent = Weights.Talent()
    if talent then
        return (Weights.WithWeapons(talent.weights, DefaultKey(class))),
            type(talent.name) == "string" and talent.name or L.WEIGHTS_TALENT_NAME, "TALENT"
    end
    local profiles = Weights.CLASS_PROFILES[class or ""]
    if not profiles then return EMPTY, L.WEIGHTS_NONE, "auto" end
    local specRole, specName = Weights.SpecRole(class)
    local key = class .. "_" .. (specRole or profiles[1])
    local label = (specRole and specName and specName ~= "") and specName or Weights.ProfileLabel(key)
    return W[key] and (Weights.WithWeapons(W[key], key)) or EMPTY, label, "DEF:" .. key
end

-- Tank? Nahkämpfer (samt Tank)? – für die gelösten Gewichte (key wie Weights.Resolve). Pawn-Skalen: weder noch.
-- Nahkampf-Profile der Standardtabellen; HUNTER_DPS ist Fernkampf, HUNTER_MELEE (Überleben, P3-ezGear-01) Nahkampf.
Weights.MELEE_KEYS = { WARRIOR_DPS = true, PALADIN_DPS = true, ROGUE_DPS = true, SHAMAN_MELEE = true, DRUID_MELEE = true,
    HUNTER_MELEE = true }
function Weights.RoleOf(key)
    if type(key) ~= "string" then return false, false end
    if key == "TALENT" then
        local talent = Weights.Talent()
        local tank = talent ~= nil and talent.role == "tank"
        return tank, tank or (talent ~= nil and talent.role == "damage" and talent.range == "melee")
    end
    local name = key:match("^DEF:(.+)$")
    if not name then return false, false end
    local tank = name:match("_TANK$") ~= nil
    return tank, tank or Weights.MELEE_KEYS[name] == true
end

-- Gewählte Gewichtung des Charakters → weights, label, key. Seit dem 29.11.2026 aus der Wirkung auf dich (Value.lua:
-- eigene Werte, Prioritäten der Spielweise); ohne lesbare Grundlage wie bisher umgerechnet auf die Stufe (Level.Adapt).
-- Pawn-Skalen bleiben, wie der Spieler sie eingefügt hat.
function Weights.Active()
    local weights, label, key = Weights.Resolve(Weights.Choice())
    if key:sub(1, 5) ~= "PAWN:" then
        weights = ns.Level.Adapt(weights, ns.Level.Player(), (Weights.RoleOf(key)), ns.playerClass, ns.Level.KnownForm)
        local own = ns.Value and ns.Value.WeightsFor(key, weights)
        if own then weights = own end
    end
    return weights, label, key
end

-- „Krieger: Tank“
function Weights.ProfileLabel(key)
    local class, role = key:match("^(%u+)_(%u+)$")
    if not class then return key end
    return ("%s: %s"):format(Core.ClassName(class) or class, L["ROLE_" .. role] or role)
end

-- Kurzer Name für Tooltip und Menüs („für Verstärkung“)
function Weights.Label()
    local _, label = Weights.Active()
    return label
end

-- Kurzer Name für den Tooltip ohne Umschalt (Entscheidung des Nutzers vom 01.12.2026, „Kurz, je Modul 1 Zeile“):
-- „Schutz – Leveln (berechnet)“ » „Schutz“; ohne Gedankenstrich der Name ohne Klammerzusatz am Ende.
function Weights.Short(name)
    if type(name) ~= "string" or Core.IsSecret(name) then return name end
    local short = name:match("^(.-)%s+–%s+") or name:match("^(.-)%s+%-%s+") or name
    short = short:gsub("%s*%b()%s*$", "")
    if short == "" then return name end
    return short
end

-- Gekürzt wird nur ezTalents Name unter „Automatisch“ (key "TALENT"); Pawn-Skalen heißen, wie der Spieler sie
-- genannt hat (Klammern und Striche können dort zum Namen gehören), die Standardprofile sind schon kurz.
function Weights.ShortLabel()
    local _, label, key = Weights.Active()
    if key == "TALENT" then return Weights.Short(label) end
    return label
end

-- Gelten Gewichte aus der Wirkung auf dich (Value.lua), sagt der Text das dazu; ohne ezTalent stammen dann nur die
-- Prioritäten aus ezGear (Weights.GOALS), nicht mehr die Gewichte selbst (anderer Text)
local function Own(text, goalsText)
    if ns.Value and ns.Value.Meta((Weights.Active())) then return (goalsText or text) .. ". " .. L.WEIGHTS_SOURCE_OWN end
    return text
end

-- Woher die aktive Gewichtung stammt (Regel „Datenquellen“ des Nutzers: jede Angabe nennt ihre Quelle)
-- → "pawn" (eingefügte Skala) | "talent" (ezTalents Rechenmodell) | "default" (ezGears Standardwerte je Klasse und
-- Rolle), Text für Status und Anzeigen
function Weights.Source()
    local choice = Weights.Choice()
    if choice:sub(1, 5) == "PAWN:" then return "pawn", L.WEIGHTS_SOURCE_PAWN end
    if choice == "auto" then
        local talent = Weights.Talent()
        if talent then
            -- Herkunft der Zielverteilung (ezTalent Plan.Target, 02.12.2026): Vorschau, übernommen, Empfehlung, Talente;
            -- hat sie keine eigenen Werte, nennt der Text die berechnete Verteilung, deren Werte gelten (weightsFrom)
            local source = talent.targetSource or talent.reason
            local why = L.WEIGHTS_WHY_TALENTS:format(Core.Percent(math.floor((tonumber(talent.pct) or 0) + 0.5)))
            if source == "advice" then why = L.WEIGHTS_WHY_ADVICE
            elseif source == "preview" or source == "remembered" then why = L.WEIGHTS_WHY_PREVIEW
            elseif source == "applied" then why = L.WEIGHTS_WHY_APPLIED end
            local name = tostring(talent.name or L.WEIGHTS_TALENT_NAME)
            if type(talent.weightsFrom) == "string" and source ~= "talents" then
                why, name = L.WEIGHTS_WHY_FROM:format(why, name), talent.weightsFrom
            end
            local text = L.WEIGHTS_SOURCE_TALENT:format(name, why)
            local _, added = Weights.WithWeapons(talent.weights, DefaultKey(ClassOf()))
            return "talent", Own(added and text .. ". " .. L.WEIGHTS_SOURCE_WEAPON or text)
        end
    end
    return "default", Own(L.WEIGHTS_SOURCE_DEFAULT, L.WEIGHTS_SOURCE_GOALS)
end

-- Passt eine Waffe zur Spielweise aus ezTalent? Nur, solange „Automatisch“ ezTalents Werte nimmt. Bedingungen aus
-- computed.gear: Art (weapon und die Arten in weapons: Schwert, Dolch …) und Hand (weapons bzw. weapon: "2h", "1h",
-- "dualwield", "shield"); „passt“ nur, wenn beide erfüllt sind (Waffen-Arms: Zweihand UND Axt).
-- → "match" | "other", Beschreibung des Gewünschten (Text), Name der Verteilung, shield (true bei einem Schild) – oder
-- nil (keine Aussage: kein Nahkampf-Gegenstand der Hände, Fernkampf, keine Vorgabe der Spielweise)
Weights.MELEE_KINDS = { sword = true, dagger = true, mace = true, axe = true, fist = true, polearm = true, staff = true }
Weights.HAND_RULES = { ["2h"] = true, ["1h"] = true, dualwield = true, shield = true }

-- Bedingungen der Spielweise → { [Art] = true } (leer: jede), Hand | nil
function Weights.WeaponWants(talent)
    local kinds, hand, list = {}, nil, { talent.weapon }
    for _, w in ipairs(type(talent.weapons) == "table" and talent.weapons or {}) do list[#list + 1] = w end
    for _, w in ipairs(list) do
        if Weights.MELEE_KINDS[w] then kinds[w] = true
        elseif Weights.HAND_RULES[w] and not hand then hand = w end
    end
    return kinds, hand
end

-- Text des Gewünschten: „Schwerter“, „Äxte (zweihändig)“, „Zweihandwaffen“, „einen Schild“
function Weights.WeaponWantText(kinds, hand)
    local names = {}
    for _, k in ipairs({ "sword", "dagger", "mace", "axe", "fist", "polearm", "staff" }) do
        if kinds[k] then names[#names + 1] = L["WEAPON_" .. k] end
    end
    local kindText = #names > 0 and table.concat(names, L.WEAPON_OR) or nil
    if kindText and hand then return L.WEAPON_WITH_HAND:format(kindText, L["HAND_" .. hand]) end
    if kindText then return kindText end
    return hand and L["WEAPON_" .. hand] or nil
end

function Weights.WeaponFit(link)
    if type(link) ~= "string" or Core.IsSecret(link) or Weights.Choice() ~= "auto" then return nil end
    local talent = Weights.Talent()
    if not talent or type(Core.ItemWeaponKind) ~= "function" then return nil end
    local kinds, hand = Weights.WeaponWants(talent)
    if next(kinds) == nil and not hand then return nil end
    local kind, isWeapon, twoHand = Core.ItemWeaponKind(link)
    if not kind then return nil end
    local text = Weights.WeaponWantText(kinds, hand)
    if kind == "shield" then
        if hand == "shield" then return "match", text, talent.weightsFrom or talent.name, true end
        return nil
    end
    if not (isWeapon and Weights.MELEE_KINDS[kind]) then return nil end
    local kindOk = next(kinds) == nil or kinds[kind] == true
    local handOk = true
    if hand == "2h" then handOk = twoHand == true
    elseif hand then handOk = twoHand ~= true end      -- Einhand, zwei Waffen, Schild: kein Zweihänder
    -- Schild als einzige Vorgabe: Einhandwaffen ohne Aussage (die Waffe daneben ist frei)
    if hand == "shield" and next(kinds) == nil and handOk then return nil end
    -- Name: die Verteilung, deren Waffen gelten (bei einer Zielverteilung ohne eigene Werte die berechnete, weightsFrom)
    return (kindOk and handOk) and "match" or "other", text, talent.weightsFrom or talent.name
end

---------------------------------------------------------------------------
-- Pawn-Skalen
---------------------------------------------------------------------------

-- Pawn-Wertname → ezGear-Schlüssel (mehrere Ziele möglich)
Weights.FROM_PAWN = {
    Strength = { "STRENGTH" }, Agility = { "AGILITY" }, Stamina = { "STAMINA" }, Intellect = { "INTELLECT" },
    Spirit = { "SPIRIT" }, Armor = { "ARMOR" }, BonusArmor = { "ARMOR" },
    Dps = { "MELEEDPS", "RANGEDDPS" }, MeleeDps = { "MELEEDPS" }, RangedDps = { "RANGEDDPS" },
    Ap = { "AP" }, Rap = { "RAP" }, SpellPower = { "SPELL" }, SpellDamage = { "SPELL" }, Healing = { "HEAL" },
    Mp5 = { "MP5" }, Hp5 = { "HP5" }, HitRating = { "HIT" }, CritRating = { "CRIT" },
    SpellHitRating = { "SPELLHIT" }, SpellCritRating = { "SPELLCRIT" }, DefenseRating = { "DEFENSE" },
    DodgeRating = { "DODGE" }, ParryRating = { "PARRY" }, BlockRating = { "BLOCK" }, BlockValue = { "BLOCKVALUE" },
    HasteRating = { "HASTE" }, SpellHasteRating = { "HASTE" }, ExpertiseRating = { "EXPERTISE" },
    ArmorPenetration = { "ARMORPEN" }, SpellPenetration = { "SPELLPEN" }, MasteryRating = { "MASTERY" },
    Versatility = { "VERSATILITY" },
    FireResist = { "FIRERES" }, FrostResist = { "FROSTRES" }, NatureResist = { "NATURERES" },
    ShadowResist = { "SHADOWRES" }, ArcaneResist = { "ARCANERES" },
    -- alle wirksamen Widerstände (Heilig nicht) aus ezCore (Core.Schools, Paket S2 vom 03.12.2026)
    AllResist = Core.Schools.List("resItem", "resists"),
}

-- Pawn-Klassennamen (englisch, ohne Leerzeichen) → Klassen-Token
local PAWN_CLASS = {
    warrior = "WARRIOR", paladin = "PALADIN", hunter = "HUNTER", rogue = "ROGUE", priest = "PRIEST",
    shaman = "SHAMAN", mage = "MAGE", warlock = "WARLOCK", druid = "DRUID",
}

--[[
    Weights.ParsePawn(text) → name, weights, class, unknown, invalid | nil, Fehlertext
      text: '( Pawn: v1: "Name": Stat=Wert, … )'; Class und Spec werden gelesen bzw. übersprungen,
      unbekannte Werte landen in unknown (Liste), „X“ (bei Pawn: nicht tragbar) wird übersprungen.
      Gesamtreview 18.11.2026: Der Name kommt ohne „|“-Codes und Steuerzeichen, auf PAWN_NAME_MAX Zeichen gekürzt
      (Core.CleanImportName, T6-5); ein Gewicht muss endlich sein und zwischen -PAWN_MAX_WEIGHT und PAWN_MAX_WEIGHT
      liegen (Core.FiniteNumber, T6-8: „1e999“ wurde sonst unendlich, jede Bewertung inf, Vergleiche NaN) – sonst
      landet der Wert in invalid (Liste „Stat=Wert“).
]]
Weights.PAWN_NAME_MAX = 60
Weights.PAWN_MAX_WEIGHT = 1000

function Weights.ParsePawn(text)
    if type(text) ~= "string" or Core.IsSecret(text) then return nil, L.PAWN_BAD end
    local version, name, values = text:match("^%s*%(%s*[Pp]awn%s*:%s*v(%d+)%s*:%s*\"([^\"]+)\"%s*:%s*(.-)%s*%)%s*$")
    if not version then return nil, L.PAWN_BAD end
    name = Core.CleanImportName(name, Weights.PAWN_NAME_MAX)
    if not name then return nil, L.PAWN_BAD end
    local weights, unknown, invalid, class, count = {}, {}, {}, nil, 0
    for pair in (values .. ","):gmatch("([^,]*),") do
        local stat, value = pair:match("^%s*([%a%d_]+)%s*=%s*([^%s]+)%s*$")
        if stat then
            if stat == "Class" then
                class = PAWN_CLASS[value:lower()]
            elseif stat == "Spec" then
                -- Pawn-Spezialisierung: für ezGear ohne Bedeutung
            else
                local number = tonumber(value)
                local targets = Weights.FROM_PAWN[stat]
                local valid = Core.FiniteNumber(number, -Weights.PAWN_MAX_WEIGHT, Weights.PAWN_MAX_WEIGHT)
                if number and targets and not valid then
                    invalid[#invalid + 1] = stat .. "=" .. Core.Literal(value)
                elseif number and targets then
                    for _, key in ipairs(targets) do weights[key] = valid end
                    count = count + 1
                elseif number then
                    unknown[#unknown + 1] = stat
                end
            end
        end
    end
    if count == 0 then return nil, #invalid > 0 and L.PAWN_INVALID:format(table.concat(invalid, ", ")) or L.PAWN_EMPTY end
    return name, weights, class, unknown, invalid
end

-- Skala speichern; ohne Klasse in der Skala gilt die des aktuellen Charakters. Danach für ihn gewählt.
-- Eine Skala gleichen Namens wird ersetzt – die Rückfrage dazu stellt ns.ImportPawnScale.
-- → name, unknown, invalid | nil, Fehlertext
function Weights.AddPawn(text)
    local name, weights, class, unknown, invalid = Weights.ParsePawn(text)
    if not name then return nil, weights end
    ns.db.scales[name] = { class = class or ClassOf(), weights = weights }
    Weights.SetChoice("PAWN:" .. name)
    return name, unknown, invalid
end

function Weights.RemovePawn(name)
    if not (ns.db and ns.db.scales[name]) then return false end
    ns.db.scales[name] = nil
    for _, c in pairs(ns.db.chars) do
        if type(c) == "table" and c.scale == "PAWN:" .. name then c.scale = nil end
    end
    ns.Changed()
    return true
end

-- Pawn-Skalen sortiert; eigene Klasse zuerst
function Weights.PawnList()
    local class = ClassOf()
    local list = {}
    for name, scale in pairs(ns.db and ns.db.scales or {}) do
        list[#list + 1] = { name = name, class = scale.class, own = scale.class == class }
    end
    table.sort(list, function(a, b)
        if a.own ~= b.own then return a.own end
        return a.name < b.name
    end)
    return list
end

-- Mit Rückmeldung im Chat (Knopf, Slash-Befehl). Gibt es schon eine Skala dieses Namens, wird sie erst nach einer
-- Rückfrage ersetzt (Gesamtreview 18.11.2026: Vorschau vor dem Überschreiben). → false bei einem ungültigen Text.
function ns.ImportPawnScale(text)
    local name, info = Weights.ParsePawn(text)
    if not name then
        ns.Print(info or L.PAWN_BAD)
        return false
    end
    local function Add()
        local added, unknown, invalid = Weights.AddPawn(text)
        if not added then return ns.Print(unknown or L.PAWN_BAD) end
        ns.Print(L.PAWN_ADDED:format(added))
        if type(unknown) == "table" and #unknown > 0 then ns.Print(L.PAWN_UNKNOWN:format(table.concat(unknown, ", "))) end
        if type(invalid) == "table" and #invalid > 0 then ns.Print(L.PAWN_INVALID:format(table.concat(invalid, ", "))) end
    end
    if ns.db and type(ns.db.scales) == "table" and ns.db.scales[name] ~= nil then
        Core.Confirm(L.PAWN_REPLACE_ASK:format(name), Add)
    else
        Add()
    end
    return true
end

function ns.AskPawnScale()
    Core.AskText(L.PAWN_ASK, "", function(text) ns.ImportPawnScale(text) end, 2000)
end

---------------------------------------------------------------------------
-- Menü „Gewichtung“ (Knopf in den Einstellungen, im Menü „Sets“ am Charakterfenster, Rechtsklick am Addon-Knopf)
---------------------------------------------------------------------------

function ns.AddWeightMenu(root)
    local Menu = Core.Menu
    local class = ClassOf()
    local function Radio(text, key, tip)
        return ns.MenuTip(Menu.Radio(root, text, Weights.Choice, Weights.SetChoice, key), text, tip)
    end
    local _, autoLabel = Weights.Resolve("auto")
    Radio(L.WEIGHTS_AUTO:format(autoLabel), "auto", L.MTIP_WEIGHTS_AUTO)
    for _, role in ipairs(Weights.CLASS_PROFILES[class or ""] or {}) do
        local key = class .. "_" .. role
        Radio(Weights.ProfileLabel(key), "DEF:" .. key, L.MTIP_WEIGHTS_ROLE)
    end
    local pawns = Weights.PawnList()
    if #pawns > 0 then
        Menu.Divider(root)
        Menu.Title(root, L.WEIGHTS_PAWN_TITLE)
        for _, entry in ipairs(pawns) do
            local text = entry.name
            if not entry.own and entry.class then text = ("%s (%s)"):format(text, Core.ClassName(entry.class) or entry.class) end
            Radio(text, "PAWN:" .. entry.name, L.MTIP_WEIGHTS_PAWN)
        end
    end
    Menu.Divider(root)
    ns.MenuTip(Menu.Button(root, L.WEIGHTS_COMPARE, function() ns.PrintCompare() end), L.WEIGHTS_COMPARE, L.MTIP_WEIGHTS_COMPARE)
    ns.MenuTip(Menu.Button(root, L.WEIGHTS_PAWN_ADD, function() ns.AskPawnScale() end), L.WEIGHTS_PAWN_ADD, L.MTIP_PAWN_ADD)
    if #pawns > 0 then
        local remove = ns.MenuTip(Menu.Button(root, L.WEIGHTS_PAWN_REMOVE), L.WEIGHTS_PAWN_REMOVE, L.MTIP_PAWN_REMOVE)
        for _, entry in ipairs(pawns) do
            if remove and remove.CreateButton then
                ns.MenuTip(Menu.Button(remove, entry.name, function()
                    Core.Confirm(L.WEIGHTS_PAWN_REMOVE_ASK:format(entry.name), function() Weights.RemovePawn(entry.name) end)
                end), entry.name, L.MTIP_PAWN_REMOVE_ONE)
            end
        end
    end
end

function ns.OpenWeightMenu(owner)
    return Core.Menu.Open(owner or UIParent, function(root)
        Core.Menu.Title(root, L.WEIGHTS_TITLE)
        ns.AddWeightMenu(root)
    end)
end

ns.AddStatusLine(function()
    local weights, label = Weights.Active()
    local parts = {}
    for _, key in ipairs(ns.Stats.ORDER) do
        if weights[key] and weights[key] ~= 0 then
            parts[#parts + 1] = ("%s %s"):format(ns.Stats.Name(key), Core.Round and Core.Round(weights[key], 2) or weights[key])
        end
    end
    local _, source = Weights.Source()
    return { L.STATUS_WEIGHTS:format(label, table.concat(parts, ", ")), source }
end)
