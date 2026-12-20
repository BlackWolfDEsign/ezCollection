local Core = ezCore

--[[
    ezCore.Model – Annahmen und Rückfälle des Rechenmodells an einer Stelle (03.12.2026, Paket S3 der SSOT/DRY-Prüfung
    vom 02.12.2026, Fund F8 in docs/roadmap/uebergreifend.md). Vorher führten ezGear (Value.lua, Level.lua) und das
    Werkzeug (tools/talent_sim.lua: M.PHYSICAL, M.MECH, M.GEAR, M.MANA_PER_INT) dieselben Zahlen je von Hand; geprüft war
    nur der körperliche Anteil, und das über ein Suchmuster im Quelltext von ezGear. Jetzt lesen beide hier: ezGear im
    Spiel, das Werkzeug über den Lader tools/kern.lua (Paket S0). Die alten Namen bleiben als Weiterleitungen
    (Leitlinie 8): Value.PHYSICAL, FIGHT, APM, MANA_PER_INT, AP_PER_STR, AP_PER_AGI, CRIT_PER_AGI, CRIT_PER_INT,
    CRIT_PHYS, CRIT_SPELL, CRIT_HEAL; Level.PHYSICAL, HEALTH_PER_STAMINA, AP_PER_DPS; im Werkzeug M.PHYSICAL,
    M.MANA_PER_INT, M.MECH.apPerDps, meleeCritMult, spellCritMult, M.GEAR.manaPerInt, healthPerSta, apPerDps, apPerStr,
    apPerAgi, rapPerAgi, critPerAgi, critPerAgiDefault, spellCritPerInt, spellCritPerIntDefault.

    Zwei Arten (Leitlinie 11):
      RÜCKFALL  Blizzard nennt die Zahl im Spiel (Konstante oder Funktion des Clients). ezGear liest dort zuerst und
                nimmt die Zahl hier nur, wenn der Client nichts liefert (die Umschalt-Zeile nennt dann die Annahme,
                Value.ASSUME). Das Werkzeug rechnet außerhalb des Spiels immer mit ihr (Stufe 60).
      ANNAHME   Der Client sagt nichts; geschätzt, im Spiel zu prüfen.
    Die Regelzahl „0,04 % je Fertigkeitspunkt“ steht bei der Waffenfertigkeit (ezCore.WeaponSkill.PER_POINT), die
    Begleiter-Anteile je Spielweise bei der Spielweise (tools/talent_sim.lua M.SPECS, an ezGear als goals.petShare).

    Ohne Abhängigkeiten beim Laden: das Werkzeug lädt die Datei allein (tools/kern.lua, Kern.FILES).

      Model.Rate(name, class) → Wert je Punkt eines Grundwerts für die Klasse: Model[name][class], sonst
                                Model.DEFAULT[name] (name: "AP_PER_STR", "AP_PER_AGI", "RAP_PER_AGI", "CRIT_PER_AGI",
                                "CRIT_PER_INT") | nil (unbekannter Name)
    Prüfungen: ezCore/Tests/modell0312_test.lua (Werte, Rate), ezGear/Tests/annahmen0312_test.lua und ezTalent (ezGear
    und ezTalent lesen hier), tools/Tests/talent_sim_test.lua (das Werkzeug liest hier).
]]

local Model = {}
Core.Model = Model

-- ANNAHME: Anteil körperlichen Schadens am erlittenen; der Rest ist Zauberschaden (ezGear: Rüstung, Widerstände,
-- Verteidigung; Werkzeug: Talente auf erlittenen Schaden je Schule)
Model.PHYSICAL = 0.8
-- ANNAHME: Sekunden je Kampf – allein (Leveln) und in der Gruppe (Mana je Kampf; im Werkzeug Mana und Gesundheit je
-- 5 Sekunden mal FIGHT.group / 5)
Model.FIGHT = { solo = 30, group = 60 }
-- RÜCKFALL für ATTACK_POWER_MAGIC_NUMBER: Angriffskraft je Schaden pro Sekunde (Blizzards Forever-Quelle,
-- Gethe/wow-ui-source Zweig forever, Camelot/PaperDollFrameStats.lua:11; Tooltip der Angriffskraft :393)
Model.AP_PER_DPS = 14
-- RÜCKFALL für MANA_PER_INTELLECT: Mana je Intelligenz (klassische Regel; im Werkzeug an den gemessenen Stufen gegen
-- basemp der Spieltabellen geprüft, Sim.BaseModel)
Model.MANA_PER_INT = 15
-- RÜCKFALL für UnitHPPerStamina: Gesundheit je Ausdauer (hppersta laut Client-Tabellen, auf jeder Stufe 10)
Model.HEALTH_PER_STA = 10
-- RÜCKFALL für STAMINA_BREAK und INTELLECT_BREAK: die ersten so vielen Punkte Ausdauer bzw. Intelligenz geben je 1
-- Gesundheit bzw. Mana, erst darüber gilt der Wert je Punkt (Blizzards Globale aus Camelot/PaperDollFrameConstants.lua:24-25,
-- gerechnet in Camelot/PaperDollFrameStats.lua:282-283 und :288-290; Prüfung aller Module vom 05.12.2026, P3-ezGear-12)
Model.STAMINA_BREAK = 20
Model.INTELLECT_BREAK = 20
-- Blockwert je Stärke – Blizzards Forever-Wert, keine Annahme (Prüfung aller Module vom 05.12.2026, P3-ezGear-02):
-- Forevers Charakterfenster rechnet mit der dateilokalen Zahl BLOCK_VALUE_PER_STRENGTH = 20 (Gethe/wow-ui-source, Zweig
-- forever, Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua:1) und zeigt floor(Stärke ÷ 20) als „Increases Block
-- Value by %d“ (:313; GlobalStrings WARRIOR/PALADIN/SHAMAN_STRENGTH_TOOLTIP). Die Globale BLOCK_PER_STRENGTH = 0.5 aus
-- Camelot/PaperDollFrame.lua:36 ist ein Rest aus Retail (wortgleich mit Mainline, keine spätere Datei setzt sie neu) –
-- nicht lesen. Für Addons ist die 20 nicht lesbar, darum steht sie hier.
Model.BV_PER_STR = 1 / 20
-- RÜCKFALL für GetAttackPowerForStat, GetRangedAttackPowerForStat, GetCritChanceFromStat und
-- GetSpellCritChanceFromStat: je Punkt Stärke bzw. Beweglichkeit Angriffskraft (Nahkampf, Fernkampf), je Punkt
-- Beweglichkeit bzw. Intelligenz Prozent Krit – je Klasse, sonst DEFAULT (Stufe 60; im Spiel über die Tooltips im
-- Charakterfenster zu prüfen, „Erhöht Angriffskraft um …“ bzw. „Kritische Trefferchance …“)
Model.AP_PER_STR = { WARRIOR = 2, PALADIN = 2, SHAMAN = 2, DRUID = 2 }
Model.AP_PER_AGI = { ROGUE = 1, HUNTER = 1, DRUID = 1 }   -- Druide nur in Katzengestalt
-- Fernkampf: Jäger 2, sonst 1 (wie ezGear bisher; das Werkzeug hatte sonst 0, zählt Fernkampf-Angriffskraft aber nur in
-- der Spielweise „Fernkampf“ des Jägers – sein Rückfall wirkte nie, Computed.lua bleibt gleich)
Model.RAP_PER_AGI = { HUNTER = 2 }
Model.CRIT_PER_AGI = { ROGUE = 1 / 29, HUNTER = 1 / 53 }
Model.CRIT_PER_INT = { PALADIN = 1 / 54 }
Model.DEFAULT = { AP_PER_STR = 1, AP_PER_AGI = 0, RAP_PER_AGI = 1, CRIT_PER_AGI = 1 / 20, CRIT_PER_INT = 1 / 60 }
-- ANNAHME: Faktor eines kritischen Treffers ohne Talente – körperlich (Nahkampf, Fernkampf), Zauber, Heilung
Model.CRIT_MULT = { phys = 2, spell = 1.5, heal = 1.5 }

function Model.Rate(name, class)
    local t, d = Model[name], Model.DEFAULT[name]
    if type(t) ~= "table" or d == nil then return nil end
    return t[class] or d
end
