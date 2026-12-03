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
      - Fehlchance gegen Gegner der eigenen Stufe bis +3: Nahkampf { 5,0; 5,2; 5,4; 9,0 }, Zauber { 4; 5; 6; 17 }
        (meleeMissChances, spellMissChances in CharacterHitFrame_OnEnter)
    Blizzards Tabellen BASE_MISS_CHANCE_PHYSICAL und _SPELL (Mainline/PaperDollFrame.lua) sind Reste aus Retail: Auf Forever
    stehen dort −4,5 … 0 bzw. −9 … 0 (Probe A18), Forevers Charakterfenster liest sie nicht. ezGear rechnete bis zum
    01.12.2026 mit ihnen und bewertete Treffer darum überall mit 0.

    Modell (Nahkampf und Fernkampf): Abstand d = Verteidigung des Gegners − eigene Fertigkeit = 5 · Stufenabstand − Bonus,
    wenn die Fertigkeit geübt ist (Höchstwert der Linie = 5 · eigene Stufe; Nutzer am 01.12.2026: „Geübt zählen
    (Empfohlen)“). Bonus = Zuschlag des Clients auf die Linie (modifier: Gegenstände, Setboni).
      d ≤ 10:  5 + 0,04 · d      (die Gerade durch Blizzards Werte bei 0, 5 und 10; darunter – Bonus über der
                                  Verteidigung – dieselbe Gerade). 0,04 ist WS.PER_POINT: Blizzards Regel „0,04 % je
                                  Punkt Abstand zwischen Waffenfertigkeit und Verteidigung“, die Steigung zwischen 5,0,
                                  5,2 und 5,4. Seit Paket S3 der SSOT/DRY-Prüfung (03.12.2026, Fund F8) steht sie nur
                                  hier; ezGear (Parts.Defense, Value.ENEMY_AVOID_LEVEL = PER_LEVEL × PER_POINT) und
                                  ezTalent (Advice.SURVIVAL_FLAT) lesen sie.
      d > 10:  6 + 0,2 · d       (durch Blizzards 9,0 bei 15; der Anstieg 0,2 je Punkt ist eine Annahme)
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
      WS.Lines()                    → alle Linien der Waffen, aufsteigend: je Unterart aus Core.WEAPON_SUBCLASS die Linie
                                      laut Client-Tabellen (473 bleibt 473), dazu 162 und 3014 (Daten-Probe A18)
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
WS.MISS_MELEE = { [0] = 5.0, [1] = 5.2, [2] = 5.4, [3] = 9.0 }
WS.MISS_SPELL = { [0] = 4, [1] = 5, [2] = 6, [3] = 17 }
WS.NEAR = 10              -- bis hierhin PER_POINT je Punkt, darüber 0,2 je Punkt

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
    local miss = d <= WS.NEAR and 5 + WS.PER_POINT * d or 6 + 0.2 * d
    return math.max(0, miss), d <= WS.NEAR or d == 15
end

function WS.MissSpell(diff)
    return WS.MISS_SPELL[Clamp(diff)]
end
