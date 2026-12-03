local Core = ezCore

--[[
    Schlüsselverzeichnis der Wirkungen: Core.EffectKeys (Paket S1 der SSOT/DRY-Prüfung vom 02.12.2026, Funde F1 und F2
    in docs/roadmap/uebergreifend.md). Eine Stelle für jeden Wirkungs-Schlüssel, den ezCore liest (Talenttexte
    EffectText.STATS, Völker-Passiva, Anlegen- und Benutzen-Zauber, Talente laut Auren) und die Werkzeuge aus Auren
    erzeugen (tools/wago.lua W.AURA_STATS): welcher Gegenstandswert zu ihm gehört und bei den fünf Grundwerten Kurzname,
    UnitStat-Nummer und EffectMiscValue der Auren 29 und 137. Vorher standen diese Tatsachen in rund zehn Tabellen von Hand
    (ItemEffects.ITEM_KEYS, CHANCE_KEYS, PERCENT_KEYS, SCHOOL_KEYS; ezGear Value.PRIMARY, STAT_INDEX, TEXT_SHORT; ezTalent
    Effects.CHARACTER; tools/wago.lua W.STAT_MISC, W.STAT_SHORT; tools/talent_sim.lua M.AURA_KEYS); sie werden jetzt hieraus
    gebaut und behalten ihre Namen (Leitlinie 8). Beim Laden braucht die Datei nur die Zauberschulen (Core.Schools,
    Kern/Schools.lua, davor in ezCore.toc; die Widerstände je Schule kommen von dort, Paket S2); die Werkzeuge laden beide
    über tools/kern.lua.

    Was ein Modul mit einem Schlüssel tut, bleibt im Modul (eigene Bedeutung, keine Doppelung): ezGear Value.EFFECTS (was
    ezGear rechnet) und Value.KEYS, talent_sim M.AURA_KEYS (Art im Rechenmodell), ezTalent Advice.SURVIVAL_STATS und
    DAMAGE_STATS (Gruppen der Empfehlung), EffectText.STATS (Wörter), W.AURA_STATS (Aura → Schlüssel), W.COND_KEYS.
    Prüfungen stellen sicher, dass diese Listen nur Schlüssel von hier nennen und Value.EFFECTS bzw. M.AURA_KEYS jeden
    kennen.

    Namen (Paket S5 der SSOT/DRY-Prüfung, Funde F5 und F6; Entscheidung des Nutzers vom 02.12.2026 „Ja, ein Name“): ein
    Name je Wert, deutsch und englisch, als Text STATNAME_<key> in ezCores Locale (Kern/Locale.lua), Erklärungen dazu als
    STATNAME_<key>_TIP. Ein Gegenstandswert derselben Größe (sameItem, unten) trägt denselben Namen: ezCore.Knowledge.StatName
    nimmt ihn von hier, KnowledgeData.STAT_NAMES führt nur die Gegenstandswerte ohne solche Wirkung. Vorher hatte derselbe
    Wert bis zu drei Texte (ezTalent STAT_<key>, ezGear STAT_<GROSS>, KnowledgeData.STAT_NAMES); die alten Text-Schlüssel
    der Module leiten hierher weiter (Leitlinie 8).

    Felder je Eintrag:
      key          Wirkungs-Schlüssel
      item         Gegenstandswert eines festen Werts (ezCore.Knowledge, KnowledgeData.STAT_ORDER) → ItemEffects.ITEM_KEYS
      chance       Gegenstandswert für Prozentpunkte (Krit, Treffer …) → ItemEffects.CHANCE_KEYS
      percentItem  Gegenstandswert eines Prozentwerts ohne Schule → ItemEffects.PERCENT_KEYS
      schoolItem   { [Schulmaske] = Gegenstandswert } für feste Werte nur einer Schule → ItemEffects.SCHOOL_KEYS
      short, unitStat, misc
                   nur die fünf Grundwerte: Kurzname (ezGear, ezTalents Messung, EffectText.CONV_FROM), Nummer für
                   UnitStat (1 Stärke … 5 Willenskraft) und EffectMiscValue_0 der Auren 29 und 137 (0 … 4)
      textOnly     nur der Text-Erkenner liefert ihn, keine Aura (darum keine Art im Rechenmodell, M.AURA_KEYS)
      sameItem     nur für den Namen: der Gegenstandswert derselben Größe, wo er nicht item, chance bzw. percentItem ist
                   (ohne Angabe gilt einer von diesen; Rüstung: item ist BONUSARMOR, dieselbe Größe hat aber ARMOR – ein
                   Talent „Rüstung +10 %“ hieße sonst „Bonusrüstung“). Ändert nichts an ItemEffects.

      EffectKeys.LIST              Einträge, die fünf Grundwerte zuerst in der Reihenfolge von UnitStat
      EffectKeys.PRIMARY           die fünf Grundwerte (Einträge, Reihenfolge von UnitStat)
      EffectKeys.Get(key)          → Eintrag | nil
      EffectKeys.Map(von, nach)    → neue Tabelle Feld „von“ → Feld „nach“ über alle Einträge mit beiden Feldern;
                                     etwa Map("key", "item") = ItemEffects.ITEM_KEYS, Map("misc", "key") = W.STAT_MISC
      EffectKeys.Name(key)         → Name des Werts (STATNAME_<key>) | nil, wenn key nicht im Verzeichnis steht oder ezCore
                                     keine Texte hat (Werkzeuge über tools/kern.lua)
      EffectKeys.Tip(key)          → Erklärung zum Namen (STATNAME_<key>_TIP) | nil
      EffectKeys.SameItem(key)     → Gegenstandswert derselben Größe (trägt denselben Namen) | nil
      EffectKeys.ByItem(item)      → Wirkungs-Schlüssel, dessen Namen der Gegenstandswert trägt | nil
    Ein neuer Wert: hier ein Eintrag samt STATNAME_<key> (deutsch und englisch), dazu seine Erkennung (EffectText.STATS bzw.
    W.AURA_STATS) und was die Module mit ihm tun (Value.EFFECTS, M.AURA_KEYS); die Prüfungen nennen jede fehlende Stelle
    (ezCore/Tests/wirkungsschluessel_test.lua, ezCore/Tests/wertnamen_test.lua, tools/Tests/wirkungsschluessel_test.lua,
    ezGear/Tests/wirkungen0212_test.lua, ezTalent/Tests/tabelle0212.lua).
    Bedeutung und Belege der Auren: tools/wago.lua (W.AURA_STATS). Quellen der Nummern: misc laut den Zauber-Effekten der
    Auren 29 und 137 im Build 1.60.1.71037 (wago.tools, wowf; dort geprüft an Talenten und Völker-Passiva, W.StatsOfEffect);
    unitStat ist statIndex von Blizzards UnitStat (1 Stärke … 5 Willenskraft, LE_UNIT_STAT_STRENGTH … _SPIRIT), wie ihn
    ezCore.PlayerStats und ezGears Messung lesen.
]]

local K = {}
Core.EffectKeys = K

K.LIST = {
    -- Grundwerte (Auren 29 und 137 mit EffectMiscValue_0 bzw. Bitmaske in EffectMiscValue_1, W.StatsOfEffect)
    { key = "strength", short = "str", unitStat = 1, misc = 0, item = "STRENGTH" },
    { key = "agility", short = "agi", unitStat = 2, misc = 1, item = "AGILITY" },
    { key = "stamina", short = "sta", unitStat = 3, misc = 2, item = "STAMINA" },
    { key = "intellect", short = "int", unitStat = 4, misc = 3, item = "INTELLECT" },
    { key = "spirit", short = "spi", unitStat = 5, misc = 4, item = "SPIRIT" },

    -- Gesundheit, Mana und Kräfte. Gesundheit je 5 Sekunden seit Paket 4 des Plans „Eine Zielverteilung, jede
    -- Wirkungsart“ (Aura 161, vorher nur „Nicht bewertet“); Mana beim Zaubern seit Paket 5 (Aura 134). Nur Auren kennen
    -- healthRegen und combatRegen (Troll „Regeneration“), power, maxPower und powerRegen (andere Kräfte als Mana).
    { key = "health", sameItem = "HEALTH" }, { key = "mana", sameItem = "MANA" },
    { key = "hp5", item = "HP5" }, { key = "mp5", item = "MP5" },
    { key = "healthRegen" }, { key = "combatRegen" },
    { key = "castRegen", percentItem = "CASTREGEN" },
    { key = "maxPower" }, { key = "power" }, { key = "powerRegen" },

    -- Angriff. Ignorierte Rüstung des Ziels fest seit Paket 5 (Aura 123 mit Schule 1, „Bonereaver's Edge“ 21153), in
    -- Prozent (Aura 280) ohne Gegenstandswert; Tempo je Bereich seit Paket 5 (319, 140/557, 342). weaponDamage liest nur
    -- der Text (Schaden mit einer Waffenart, EffectText.TalentEffects).
    { key = "attackPower", item = "AP" }, { key = "rangedAttackPower", item = "RAP" },
    { key = "damage" }, { key = "offhand" }, { key = "weaponDamage", textOnly = true },
    { key = "armorPen", item = "IGNOREARMOR" }, { key = "expertise" }, { key = "weaponSkill" },
    { key = "crit", chance = "CRIT" }, { key = "hit", chance = "HIT" },
    { key = "attackSpeed", percentItem = "ATTACKSPEED" }, { key = "rangedSpeed", percentItem = "RANGEDSPEED" },
    { key = "haste", percentItem = "HASTE" },

    -- Zauber (Zaubertempo seit Paket 5, Aura 65)
    { key = "spellDamage", item = "SPELL" }, { key = "healing", item = "HEAL" },
    { key = "spellCrit", chance = "SPELLCRIT" }, { key = "spellHit", chance = "SPELLHIT" },
    { key = "spellHaste", percentItem = "SPELLHASTE" }, { key = "spellPen", item = "SPELLPEN" },

    -- Verteidigung. Blockwert fest seit Paket 4 (Aura 274); weniger erlittener Schaden in Prozent (87) und je Treffer
    -- (14) seit Paket 5: körperlich je Treffer nur mit Schule 1 (5102), Zauberschaden je Treffer mit Zauberschulen
    -- (27518).
    { key = "armor", item = "BONUSARMOR", sameItem = "ARMOR" }, { key = "defense", item = "DEFENSE" },
    { key = "dodge", chance = "DODGE" }, { key = "parry", chance = "PARRY" }, { key = "block", chance = "BLOCK" },
    { key = "blockValue", item = "BLOCKVALUE" },
    { key = "damageReduction", percentItem = "DAMAGEREDUCTION" },
    { key = "spellDamageReduction", percentItem = "SPELLREDUCTION" },
    { key = "takenFlat", schoolItem = { [1] = "TAKENFLAT" }, sameItem = "TAKENFLAT" }, { key = "spellTakenFlat", item = "SPELLTAKENFLAT" },
    { key = "avoidRanged" }, { key = "avoidSpell" },

    -- Widerstände (allRes nur im Text: „alle Widerstände“, EffectText.RES_ALL; Name wie ALLRES); die Widerstände je
    -- Schule folgen unten aus Core.Schools
    { key = "allRes", textOnly = true, sameItem = "ALLRES" },
}
-- Widerstand je Schule: Schlüssel und Gegenstandswert aus den Zauberschulen (Core.Schools, Kern/Schools.lua; Paket S2 der
-- SSOT/DRY-Prüfung vom 03.12.2026 – vorher hier von Hand). Heilig-Widerstand kennen nur Auren.
for _, s in ipairs(Core.Schools.LIST) do K.LIST[#K.LIST + 1] = { key = s.resKey, item = s.resItem } end
-- Laufgeschwindigkeit (Auren 129 und 31)
K.LIST[#K.LIST + 1] = { key = "speed" }

local BY_KEY = {}
K.PRIMARY = {}
for _, e in ipairs(K.LIST) do
    BY_KEY[e.key] = e
    if e.unitStat then K.PRIMARY[#K.PRIMARY + 1] = e end
end
table.sort(K.PRIMARY, function(a, b) return a.unitStat < b.unitStat end)

function K.Get(key)
    return type(key) == "string" and BY_KEY[key] or nil
end

-- Namen (Paket S5): Text STATNAME_<key> bzw. STATNAME_<key>_TIP aus ezCores Locale, erst beim Aufruf gelesen (die Datei
-- lädt ohne Abhängigkeiten; Core.L fehlt in den Werkzeugen)
local function Text(name)
    local L = Core.L
    if type(L) ~= "table" then return nil end
    local text = L[name]
    return (type(text) == "string" and text ~= "" and text ~= name) and text or nil
end

function K.Name(key)
    return K.Get(key) and Text("STATNAME_" .. key) or nil
end

function K.Tip(key)
    return K.Get(key) and Text("STATNAME_" .. key .. "_TIP") or nil
end

-- Gegenstandswert derselben Größe: sameItem, sonst item, chance bzw. percentItem (schoolItem gilt nur für eine Schule)
local BY_ITEM = {}
local function SameOf(e)
    return e.sameItem or e.item or e.chance or e.percentItem
end
for _, e in ipairs(K.LIST) do
    local item = SameOf(e)
    if item and BY_ITEM[item] == nil then BY_ITEM[item] = e.key end
end

function K.SameItem(key)
    local e = K.Get(key)
    return e and SameOf(e) or nil
end

function K.ByItem(item)
    return type(item) == "string" and BY_ITEM[item] or nil
end

function K.Map(from, to)
    local out = {}
    for _, e in ipairs(K.LIST) do
        local a, b = e[from], e[to]
        if a ~= nil and b ~= nil and out[a] == nil then
            if type(b) == "table" then   -- schoolItem: eigene Kopie, das Verzeichnis bleibt unberührt
                local copy = {}
                for k, v in pairs(b) do copy[k] = v end
                b = copy
            end
            out[a] = b
        end
    end
    return out
end
