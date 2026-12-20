local Core = ezCore

--[[
    ezCore.WeaponSkill – Waffenfertigkeit und Fehlchance gegen Gegner (01.12.2026, Paket 11 des Plans „Wirkung auf dich
    vollständig“; Daten-Probe A18 vom 30.11.2026, Paladin Stufe 22: Streitkolben 105/110, Zweihandstreitkolben 99/110,
    Schwerter 1/110, Unbewaffnet 38/110; Blizzards Beschreibung der Linien: „Eine erhöhte Waffenfertigkeit steigert Eure
    Trefferchance.“).

    Linie einer Waffe: ezCore.Proficiency.LineFor (aus den Client-Tabellen SkillLine, SkillLineAbility und
    SpellEquippedItems erzeugt – eine Quelle mit der Frage „kann ich das tragen?“, Leitlinie 2). Faustwaffen tragen die
    Linie 473; ihre Trefferchance bestimmt laut SkillLine 473 („Chance to hit is determined by the Unarmed skill“) die
    Fertigkeit „Unbewaffnet“ 162 (WS.HIT_LINE) – so ordnet es auch Blizzards Charakterfenster zu.

    Quelle der Zahlen: Blizzards Forever-Quelle (Gethe/wow-ui-source, Zweig forever),
    Interface/AddOns/Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua:
      - FERAL_WEAPON_SKILL = 3014 (Druide in Gestalt), ohne Waffe in der Waffenhand 162 (Unbewaffnet),
        SKILL_RANKS_PER_SKILL_LEVEL = 5
      - Fehlchance gegen Gegner der eigenen Stufe bis +3: Nahkampf { 5,0; 5,2; 5,4; 8,0 }, Zauber { 4; 5; 6; 17 }
        (meleeMissChances, spellMissChances in CharacterHitFrame_OnEnter, :460-461)
    Widerspruch in Blizzards Quelle bei +3 im Nahkampf (Prüfung aller Module vom 05.12.2026, P3-ezGear-09): Die Liste
    meleeMissChances (:460) nennt 9,0, wird aber nirgends benutzt (beide Listen sind dort nur lokal angelegt). Was der
    Spieler sieht, ist allein der Text des Charakterfensters (format(hitCapTooltip, Stufe), :479-481):
    CR_DEFAULT/ROGUE/HUNTER/WARRIOR_HIT_CAP_TOOLTIP und STAT_PET_HIT_TOOLTIP (GlobalStrings 1.60.1.71309, IDs 60051–60054,
    60479): „To never miss Raid Bosses: 8.00% Melee/Ranged, 17.00% Spells, 27.00% Dual Wielding; Lvl %d Targets: 5.00% Melee,
    4.00% Spells, 24.00% Dual Wielding“ – in sich stimmig mit DUAL_WIELD_HIT_PENALTY 19 (27 = 8 + 19, 24 = 5 + 19). Nach
    Leitlinie 11 gilt der angezeigte Text: 8,0. Vermutung (unbelegt für Forever): 9,0 enthält Classics Treffer-Unterdrückung
    von 1 % gegen Gegner drei Stufen höher. Ob der Server sie kennt, zeigt nur eine Messung im Spiel (Kampflog zu). Bis
    05.12.2026 stand hier 9,0.
    Blizzards Tabellen BASE_MISS_CHANCE_PHYSICAL und _SPELL sind Reste aus Retail. Auf Forever stehen sie in
    Camelot/PaperDollFrame.lua:283-295 (−4,5 … 0 bzw. −9 … 0, so auch die Probe A18; die Mainline-Fassung schließt
    Blizzard_UIPanels_Game.toc:52 für camelot aus), und keine Zeile in Blizzards Forever-Quelle liest sie. Ebenso ungenutzt
    sind meleeMissChances und spellMissChances oben: lokale Listen in CharacterHitFrame_OnEnter, die das Fenster nie
    anzeigt (Prüfung aller Module vom 05.12.2026, P3-ezCore-38 – bis dahin stand hier Mainline/PaperDollFrame.lua).
    ezGear rechnete bis zum 01.12.2026 mit ihnen und bewertete Treffer darum überall mit 0.

    Modell (Nahkampf und Fernkampf): Abstand d = Verteidigung des Gegners − eigene Fertigkeit = 5 · Stufenabstand − Bonus,
    wenn die Fertigkeit geübt ist (Höchstwert der Linie = 5 · eigene Stufe; Nutzer am 01.12.2026: „Geübt zählen
    (Empfohlen)“). Bonus = Zuschlag des Clients auf die Linie (modifier: Gegenstände, Setboni).
      d ≤ 10:  5 + 0,04 · d      (die Gerade durch Blizzards Werte bei 0, 5 und 10; darunter – Bonus über der
                                  Verteidigung – dieselbe Gerade). 0,04 ist WS.PER_POINT: Blizzards Regel „0,04 % je
                                  Punkt Abstand zwischen Waffenfertigkeit und Verteidigung“, die Steigung zwischen 5,0,
                                  5,2 und 5,4. Seit Paket S3 der SSOT/DRY-Prüfung (03.12.2026, Fund F8) steht sie nur
                                  hier; ezGear (Parts.Defense) und ezTalent (Advice.SURVIVAL_FLAT) lesen sie. Das
                                  Ausweichen der Gegner je Stufe leitet ezGear seit 05.12.2026 nicht mehr daraus ab
                                  (P3-ezGear-11, P3-ezCore-38): es gilt Forevers Tabelle (WS.EnemyDodge, WS.ENEMY_DODGE
                                  unten); Value.ENEMY_AVOID_LEVEL = PER_LEVEL × PER_POINT ist nur noch der Rückfall ohne
                                  ezCore.WeaponSkill.
      d > 10:  5 + 0,2 · d       (durch Blizzards 8,0 bei 15 – Classics Regel über 10 Punkte ohne Treffer-Unterdrückung;
                                  der Anstieg 0,2 je Punkt ist eine Annahme. Bis 05.12.2026 6 + 0,2 · d durch 9,0)
    Zauber hängen nicht an der Waffenfertigkeit: nur der Stufenabstand zählt.

      WS.Line(classID, subClassID)  → Fertigkeitslinie einer Waffe | nil (keine Waffe, Unterart ohne Linie)
      WS.Info(line)                 → { line, name, rank, max, mod } laut C_SkillInfo | nil (nicht erlernt, gesperrt)
      WS.HandLine(hand)             → Linie der Waffe in "main" | "off" | "ranged" (Druide in Gestalt: 3014, leere
                                      Waffenhand: 162) | nil
      WS.Hand(hand)                 → WS.Info(WS.HandLine(hand)) | nil
      WS.Gap(diff, bonus)           → Abstand d (geübt) aus Stufenabstand 0 … 3 und Bonus
      WS.MissMelee(d)               → Fehlchance in Prozent (≥ 0), laut Blizzard? (true bis 10 Punkte und bei 15;
                                      false, wo die Annahme 0,2 je Punkt gilt)
      WS.MissSpell(diff)            → Fehlchance der Zauber in Prozent nach Stufenabstand 0 … 3
      WS.EnemyDodge(diff)           → Ausweichen eines Gegners in Prozent nach Stufenabstand 0 … 3 (für Waffenkunde),
                                      laut Client? (true: Blizzards Tabelle BASE_ENEMY_DODGE_CHANCE; false: WS.ENEMY_DODGE)
      WS.EnemyParry(diff)           → Parieren eines Gegners von vorn in Prozent, laut Blizzard? (true bei 0 und 3, wo
                                      Blizzards Text eine Zahl nennt; false bei 1 und 2, Annahme)
      WS.Lines()                    → alle Linien der Waffen, aufsteigend: je Unterart aus Core.WEAPON_SUBCLASS die Linie
                                      laut Client-Tabellen (473 bleibt 473), dazu 162 und 3014 (Daten-Probe A18)
      Gegner gegen dich (seit 14.12.2026, P3-ezGear-08; ezGear Parts.Defense):
      WS.EnemyGap(stufe, diff, verteidigung) → Waffenfertigkeit des Gegners (5 · (Stufe + Stufenabstand)) minus deine
                                      Verteidigung
      WS.EnemyMiss(stufe, diff, verteidigung) → Chance eines Gegners, dich zu verfehlen, in Prozent (0 bis 100)
      WS.EnemyCrit(stufe, diff, verteidigung) → Chance eines Gegners, dich kritisch zu treffen, in Prozent (0 bis 100)
      WS.ENEMY_CRIT_MULT            Schaden eines kritischen Treffers von Kreaturen (2 = 200 %)
      Zwei Waffen (seit 15.12.2026 hier, vorher ezGear Value.lua; Leser ezGear Parts.lua und ezTalent Advice.ForMeStats):
      WS.DUAL_MISS                  Prozentpunkte, die weiße Schläge mit zwei Waffen mehr verfehlen: 19 laut Blizzards Text
                                    oben (24 = 5 + 19, 27 = 8 + 19)
      WS.WHITE_SHARE                Anteil weißer Schläge am Nahkampfschaden mit zwei Waffen: 0,7 (Annahme, ezGear Paket 9;
                                    der Client nennt ihn nicht)
    Die Tabellen WS.MISS_MELEE und WS.MISS_SPELL liest auch tools/talent_sim.lua (M.MECH, Gegner gleicher Stufe); die
    Datei bleibt darum ohne Abhängigkeiten beim Laden.
]]

local WS = {}
Core.WeaponSkill = WS

WS.PER_LEVEL = 5          -- SKILL_RANKS_PER_SKILL_LEVEL
WS.PER_POINT = 0.04       -- Prozent je Punkt Abstand Fertigkeit ↔ Verteidigung (Steigung von MISS_MELEE[0] bis [2], oben)
WS.FERAL = 3014           -- FERAL_WEAPON_SKILL
WS.UNARMED = 162
-- Linie zum Tragen » Linie, deren Fertigkeit den Treffer bestimmt (SkillLine 473 „Fist Weapons“)
WS.HIT_LINE = { [473] = 162 }
WS.MISS_MELEE = { [0] = 5.0, [1] = 5.2, [2] = 5.4, [3] = 8.0 }   -- [3] laut Blizzards Text (oben), nicht die Liste
WS.MISS_SPELL = { [0] = 4, [1] = 5, [2] = 6, [3] = 17 }
WS.NEAR = 10              -- bis hierhin PER_POINT je Punkt, darüber 0,2 je Punkt
WS.DUAL_MISS = 19         -- mehr Verfehlen weißer Schläge mit zwei Waffen (Blizzards Text, oben)
WS.WHITE_SHARE = 0.7      -- Anteil weißer Schläge am Nahkampfschaden mit zwei Waffen (Annahme)
-- Ausweichen und Parieren der Gegner je Stufenabstand 0 … 3 – was Waffenkunde senkt (Prüfung aller Module vom 05.12.2026,
-- P3-ezGear-11; vorher nahm ezGear 5 % + 0,2 % je Stufe an, gegen einen Raid-Boss 5,6 % statt 6,5 % bzw. 16,5 %):
--   Ausweichen: Forevers BASE_ENEMY_DODGE_CHANCE (Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua:15-20; die Datei
--     lädt laut Blizzard_UIPanels_Game.toc:58 nach Camelot/PaperDollFrame.lua (toc:53) und überschreibt dessen Retail-Reste
--     −4,5 … 0 aus :297-302). Blizzards GetEnemyDodgeChance(0 … 3) (Camelot/PaperDollFrame.lua:546-556) liefert auf Forever
--     diese Werte abzüglich GetExpertise() (P3-ezCore-38). WS.EnemyDodge liest Blizzards Tabelle, diese Zahlen sind der
--     Rückfall.
--   Parieren: Blizzards Text CR_EXPERTISE_TOOLTIP (GlobalStrings 1.60.1.71309, ID 17416): Gegner gleicher Stufe 5 %,
--     Raid-Boss (+3) 16,5 %. Für +1 und +2 nennt Blizzard nichts – angenommen wie das Ausweichen (5,5 und 6; ezGear nennt
--     die Annahme). BASE_ENEMY_PARRY_CHANCE ist auf Forever ein Rest aus Retail (−1,5 … 3) – nicht lesen.
WS.ENEMY_DODGE = { [0] = 5.0, [1] = 5.5, [2] = 6.0, [3] = 6.5 }
WS.ENEMY_PARRY = { [0] = 5.0, [1] = 5.5, [2] = 6.0, [3] = 16.5 }
WS.ENEMY_PARRY_KNOWN = { [0] = true, [3] = true }
-- Gegner gegen dich (Prüfung aller Module vom 05.12.2026, P3-ezGear-08): Blizzards Forever-Charakterfenster,
-- Camelot/PaperDollFrameStats.lua:7-8 (BASE_ENEMY_MISS_CHANCE 5, BASE_ENEMY_CRIT_CHANCE 5, dort nur lokal) und :57-72
-- (Waffenfertigkeit des Gegners = SKILL_RANKS_PER_SKILL_LEVEL · (eigene Stufe + Stufenabstand), Abstand = Fertigkeit −
-- Verteidigung; Verfehlen 5 − 0,04 · Abstand, Krit 5 + 0,04 · Abstand, je auf 0 bis 100 begrenzt). Die drei Helfer sind
-- dort lokal und werden vom Fenster nicht aufgerufen; Blizzards Tooltip an Verteidigung bestätigt die Regel
-- (GlobalStrings 1.60.1.71309, DEFAULT_STATDEFENSE_TOOLTIP: „Critical Strikes from creatures deal 200%% damage … At 440
-- Defense, cannot be Critically Hit by Raid Bosses (-5.60%% Critical Strike chance)“ – 5 + 0,04 · (5 · 63 − 300) = 5,6).
-- Schmetterschläge rechnet Blizzard mit der auf 5 · Stufe gekappten Verteidigung – sie stehen hier nicht.
WS.ENEMY_MISS = 5.0
WS.ENEMY_CRIT = 5.0
WS.ENEMY_CRIT_MULT = 2

local N = Core.Num
local HAND = { main = true, off = true, ranged = true }

local function Clamp(diff)
    diff = N(diff) or 0
    return math.max(0, math.min(3, math.floor(diff + 0.5)))
end

function WS.Line(classID, subClassID)
    classID, subClassID = N(classID), N(subClassID)
    local weapon = Core.ITEM_CLASS and Core.ITEM_CLASS.Weapon
    local P = Core.Proficiency
    if not (weapon and classID == weapon and subClassID and P and type(P.LineFor) == "function") then return nil end
    local line = P.LineFor(classID, subClassID)
    return line and (WS.HIT_LINE[line] or line) or nil
end

-- Alle Fertigkeitslinien der Waffen (01.12.2026, Abgleich nach Paket 11): je Unterart aus Core.WEAPON_SUBCLASS
-- (Kern/WeaponKinds.lua) die Linie laut ezCore.Proficiency.LineFor – ohne WS.HIT_LINE, die Probe fragt 473 und 162 –,
-- dazu Unbewaffnet und Druide in Gestalt; aufsteigend, ohne Doppelte. Vorher wiederholte die Probe die Liste von Hand.
function WS.Lines()
    local out, seen = {}, {}
    local function Add(line)
        line = N(line)
        if line and not seen[line] then
            seen[line] = true
            out[#out + 1] = line
        end
    end
    local weapon = Core.ITEM_CLASS and Core.ITEM_CLASS.Weapon
    local P = Core.Proficiency
    if weapon and P and type(P.LineFor) == "function" then
        for sub in pairs(Core.WEAPON_SUBCLASS or {}) do Add(P.LineFor(weapon, sub)) end
    end
    Add(WS.UNARMED)
    Add(WS.FERAL)
    table.sort(out)
    return out
end

function WS.Info(line)
    line = N(line)
    local api = rawget(_G, "C_SkillInfo")
    if not line or type(api) ~= "table" or type(api.GetSkillLineInfoByID) ~= "function" then return nil end
    local t = Core.Call(api.GetSkillLineInfoByID, line)
    if Core.IsSecret(t) or type(t) ~= "table" then return nil end
    -- Felder über Core.Peek: eine gesperrte Tabelle oder ein gesperrtes Feld gibt nil (Leitlinie 6)
    local rank, max, mod = N(Core.Peek(t, "rank")), N(Core.Peek(t, "maxRank")), N(Core.Peek(t, "modifier")) or 0
    if not (rank and max) then return nil end
    local name = Core.Plain(Core.Peek(t, "name"))
    return { line = line, name = type(name) == "string" and name or nil, rank = rank, max = max, mod = mod }
end

-- Druide in Gestalt: Blizzard nimmt die Fertigkeit der Gestalt (GetShapeshiftForm ~= 0)
local function Feral()
    local _, class = Core.Call(rawget(_G, "UnitClass"), "player")
    if Core.IsSecret(class) or class ~= "DRUID" then return false end
    local form = Core.Call(rawget(_G, "GetShapeshiftForm"))
    if Core.IsSecret(form) then return false end
    return (N(form) or 0) ~= 0
end

function WS.HandLine(hand)
    hand = hand or "main"
    if not HAND[hand] then return nil end
    if hand == "main" and Feral() then return WS.FERAL end
    local item, why = Core.HandItem(hand)
    if not item then
        if hand == "main" and why == "empty" then return WS.UNARMED end
        return nil
    end
    return WS.Line(Core.ItemClass(item))
end

function WS.Hand(hand)
    local line = WS.HandLine(hand)
    return line and WS.Info(line) or nil
end

function WS.Gap(diff, bonus)
    return WS.PER_LEVEL * Clamp(diff) - (N(bonus) or 0)
end

function WS.MissMelee(d)
    d = N(d) or 0
    local miss = d <= WS.NEAR and 5 + WS.PER_POINT * d or 5 + 0.2 * d
    return math.max(0, miss), d <= WS.NEAR or d == 15
end

function WS.MissSpell(diff)
    return WS.MISS_SPELL[Clamp(diff)]
end

-- Blizzards Tabelle zuerst (zuerst auf geheim geprüft, Leitlinie 6); ein Wert bis 0 hieße, dass der Retail-Rest aus
-- Camelot/PaperDollFrame.lua gilt (−4,5 … 0) – dann Forevers Zahlen von oben
function WS.EnemyDodge(diff)
    diff = Clamp(diff)
    local t = rawget(_G, "BASE_ENEMY_DODGE_CHANCE")
    local v = type(t) == "table" and not Core.IsSecret(t) and t[diff] or nil
    if not Core.IsSecret(v) and N(v) and v > 0 then return v, true end
    return WS.ENEMY_DODGE[diff], false
end

function WS.EnemyParry(diff)
    diff = Clamp(diff)
    return WS.ENEMY_PARRY[diff], WS.ENEMY_PARRY_KNOWN[diff] == true
end

local function Percent(v) return math.max(0, math.min(100, v)) end

function WS.EnemyGap(level, diff, defense)
    level, defense = N(level), N(defense)
    if not (level and defense) then return nil end
    return WS.PER_LEVEL * (level + Clamp(diff)) - math.max(0, defense)
end

function WS.EnemyMiss(level, diff, defense)
    local gap = WS.EnemyGap(level, diff, defense)
    return gap and Percent(WS.ENEMY_MISS - WS.PER_POINT * gap) or nil
end

function WS.EnemyCrit(level, diff, defense)
    local gap = WS.EnemyGap(level, diff, defense)
    return gap and Percent(WS.ENEMY_CRIT + WS.PER_POINT * gap) or nil
end
