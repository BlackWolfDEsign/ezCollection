local Core = ezCore

--[[
    Wirkungen aus Texten des Clients lesen (Gesamtplan „Wirkung auf dich vollständig“ vom 30.11.2026, Paket 1; vorher in
    ezTalent/Effects.lua, dort bleiben die Namen als Weiterleitungen). Quelle (Leitlinie 11): der Text, den der Client
    liefert – Beschreibung eines Talentrangs (C_Traits.GetTraitDescription), eines Zaubers oder einer Zeile im Tooltip.
    Ein Addon kann Wirkungen nicht als Zahlen abfragen; gelesen werden nur Sätze der Form „Erhöht … um 3 %“ bzw.
    „Increases … by 3%“ (Werte) und „… um 60 % Eurer Intelligenz“ bzw. „… 60% of your Intellect“ (Umrechnungen), je in
    der Sprache des Clients. Seit Paket 6 Klausel für Klausel (E.Clauses: je Zahl hinter „um“ bzw. „by“ ein Satzstück):
    ausgelassen wird eine Klausel mit anderem Bezug (Kosten, Abklingzeit, Dauer, Bedrohung, „nachdem“, „wenn“, Begleiter,
    Procs …), ein Satz ohne Verb „erhöht“/„verbessert“ bzw. „increase“/„improve“ und eine Klausel ohne Zahl hinter „um“
    bzw. „by“. E.TalentEffects ordnet jede Klausel ein: allgemein, für einen Zauber, eine Schule oder Gruppe von
    Fähigkeiten, nur in einer Gestalt bzw. mit einer Waffenart, Krit-Schaden. Erkannt heißt nicht geprüft: die Erkennung
    prüft tools/effekt_pruefung.lua gegen die Zauber-Effekte der Client-Tabellen (docs/wago-tools.md, 3.4).
    Nicht zu verwechseln mit ezGears Score.EffectText (die Zeile „Für dich“ im Tooltip).

      EffectText.Lang()                              → "de" | "en" (Sprache des Clients)
      EffectText.Normalize(text, lang)               → Text für die Satzsuche | nil
      EffectText.StatsFromText(text, lang)           → { { key, value, percent = true|nil } } (Klauseln ohne Bedingung)
      EffectText.ConversionsFromText(text, lang, spell) → { { from, to, pct } }
      EffectText.WithoutConversions(text, lang)      → Text ohne Sätze mit Umrechnung | nil
      EffectText.TalentEffects(text, lang, opts)     → { general, conv, targeted, conditional, critDamage } (Paket 6)
      EffectText.CritDamageFromText(text, lang, opts) → { { kind, value, target, school, … } } (Paket 6)
      EffectText.Clauses(satz, lang), EffectText.ClauseStats(klausel, satz, lang), EffectText.EachClause(text, lang, fn),
      EffectText.WeaponsOf(klausel, lang), EffectText.TargetOf(text, ownName, names)
      EffectText.WeaponFits(waffenarten, facts, hand), EffectText.FormsActive(forms) → true/false,
      EffectText.ConditionHolds(eintrag, hands) → gilt die Bedingung eines conditional-Eintrags gerade? (30.11.2026)
      EffectText.HasAll(satz, wörter), EffectText.HasAny(satz, wörter)   Stichwort-Suche (Satz klein geschrieben)
    Tabellen (je Sprache): STATS, STAT_VERB, STAT_SKIP, STAT_CONDITION, STAT_NUMBER_EXTRA, NUMBER_LEAD, AND, CLAUSE_START,
    QUALIFIERS, CRIT_ALL, RES_ALL, WEAPONS, WEAPON_SUBCLASSES, SCHOOLS, SCHOOL_KEYWORDS, SPELL_WORD, CATEGORIES,
    BACK_REFERENCE, PET_GENERIC, PET_NAMES, PET_WORDS, COVERS,
    CRIT_DAMAGE, STAT_ALONE, STAT_COVERED, STAT_NUMBER, STAT_THOUSANDS, CONV_FROM, CONV_OF, CONV_TO, CONV_SKIP, MELEE_WORDS.
    ezTalent (Effects.*) nennt dieselben Tabellen, nicht Kopien.
]]

local E = {}
Core.EffectText = E

-- Werte in der Reihenfolge der Anzeige; words: alle Stichwörter müssen im Satz stehen (klein geschrieben), die
-- genaueren zuerst (Zauber-Krit. vor Krit.).
E.STATS = {
    -- Paket 6 (30.11.2026): Zauberdurchschlag steht mit „verringert“ da und zählt trotz der Ausschluss-Wörter (special)
    { key = "spellPen", special = true, de = { { "widerstände eures ziels" }, { "widerstand eures ziels" } },
        en = { { "target's resistance" }, { "resistance of your target" } },
        allow = { "reduc", "verringert", "gegen ", "against" } },
    -- Paket 4 des Plans „Eine Zielverteilung, jede Wirkungsart“ (02.12.2026): Werte, deren Sätze anders gebaut sind –
    -- eigene Verben (verbs; sonst gilt für special keins), erlaubte Ausschluss-Wörter (allow), Anteil „50% Eurer …“
    -- (percentOf), keine Bedingung trotz „während“ (plain) und eigenes Zahlenmuster (number). Bedeutung laut den Auren
    -- (tools/wago.lua M.AURA_STATS, Belege dort).
    { key = "blockValue", special = true, de = { { "schild absorbiert" }, { "blockwert" } },
        en = { { "absorbed by your shield" }, { "block value" } },
        verbs = { de = { "erhöht" }, en = { "increase" } }, allow = { "the amount of", "die menge" } },
    { key = "expertise", special = true, de = { { "pariert", "ausgewichen" } }, en = { { "dodged", "parried" } },
        verbs = { de = { "verringert" }, en = { "reduc" } }, allow = { "reduc", "verringert" } },
    { key = "spellDamageReduction", special = true, de = { { "erlittenen zauberschaden" }, { "erlittener zauberschaden" } },
        en = { { "spell damage taken" } },
        verbs = { de = { "verringert", "reduziert" }, en = { "reduc" } }, allow = { "reduc", "verringert" } },
    { key = "damageReduction", special = true, de = { { "erlittene" }, { "schaden, den ihr erleid" } },
        en = { { "damage taken" } },
        verbs = { de = { "verringert", "reduziert" }, en = { "reduc" } }, allow = { "reduc", "verringert" } },
    { key = "avoidRanged", special = true, de = { { "getroffen zu werden", "distanz" } }, en = { { "chance to be hit", "ranged" } },
        verbs = { de = { "verringert" }, en = { "reduc" } }, allow = { "reduc", "verringert" } },
    { key = "avoidSpell", special = true, de = { { "getroffen zu werden", "zauber" } }, en = { { "chance to be hit", "spell" } },
        verbs = { de = { "verringert" }, en = { "reduc" } }, allow = { "reduc", "verringert" } },
    { key = "castRegen", special = true, de = { { "manaregeneration", "zauberwirkens" } },
        en = { { "mana regeneration", "while casting" } },
        verbs = { de = { "ermöglicht", "gestattet" }, en = { "allow" } }, allow = { "regenera" }, percentOf = true, plain = true,
        number = { de = "(%d+#?%d*)(%%) eurer manaregeneration", en = "(%d+#?%d*)(%%) of your mana regeneration" } },
    { key = "armorPen", special = true, de = { { "ignorieren", "rüstung" } }, en = { { "ignore", "armor" } },
        verbs = { de = { "ignorier" }, en = { "ignore" } }, percentOf = true,
        number = { de = "ignorieren (%d+#?%d*)(%%)", en = "ignore (%d+#?%d*)(%%)" } },
    { key = "spellCrit", de = { { "kritisch", "zauber" } }, en = { { "critical", "spell" } } },
    { key = "crit", de = { { "kritisch" } }, en = { { "critical" } } },
    { key = "spellHit", de = { { "treff", "zauber" } }, en = { { "hit", "spell" } } },
    { key = "hit", de = { { "trefferchance" }, { "zu treffen" }, { "chance auf treffer" } },
        en = { { "chance to hit" }, { "hit chance" } } },
    -- alle Widerstände (allRes → E.RES_ALL) bzw. einer; Laufgeschwindigkeit (Paket 6)
    { key = "allRes", de = { { "widerstände" } }, en = { { "resistances" } } },
    { key = "fireRes", de = { { "feuerwiderstand" } }, en = { { "fire resistance" } } },
    { key = "frostRes", de = { { "frostwiderstand" } }, en = { { "frost resistance" } } },
    { key = "natureRes", de = { { "naturwiderstand" } }, en = { { "nature resistance" } } },
    { key = "shadowRes", de = { { "schattenwiderstand" } }, en = { { "shadow resistance" } } },
    { key = "arcaneRes", de = { { "arkanwiderstand" } }, en = { { "arcane resistance" } } },
    { key = "speed", de = { { "bewegungsgeschwindigkeit" } }, en = { { "movement speed" } } },
    { key = "dodge", de = { { "ausweich" } }, en = { { "dodge" } } },
    { key = "parry", de = { { "parier" } }, en = { { "parry" } } },
    { key = "block", de = { { "block" } }, en = { { "block" } } },
    -- Verteidigungsfertigkeit (Talente „Vorahnung“; Aura 30 mit Fertigkeit 95, W.AURA_STATS)
    { key = "defense", de = { { "verteidigungsfertigkeit" } }, en = { { "defense skill" } } },
    -- Paket 4 (02.12.2026): Schaden der Schildhandwaffe (Aura 122), höchste Energie bzw. Wut (35), Schaden allgemein bzw.
    -- körperlich (79 mit körperlicher Schule; „Schaden, den Ihr … zufügt“ mit Waffenart gilt nur mit dieser Waffe)
    { key = "offhand", de = { { "schildhand", "schaden" } }, en = { { "off-hand", "damage" }, { "off hand", "damage" } } },
    { key = "maxPower", de = { { "maximale energie" }, { "maximale wut" } }, en = { { "maximum energy" }, { "maximum rage" } } },
    -- („Schaden, den Ihr erleidet“ ist erlittener Schaden – deutsch darum nur mit „zufügt“ bzw. „verursacht“; Review)
    { key = "damage", de = { { "schaden, den ihr", "zufügt" }, { "schaden, den ihr", "verursacht" },
        { "sämtlichen verursachten schaden" }, { "gesamten verursachten schaden" }, { "jeglichen verursachten schaden" } },
        en = { { "damage you deal" } } },
    -- Distanz vor Nahkampf: „Distanzangriffskraft“ enthält „angriffskraft“ (Charakterwerte, 20.11.2026)
    { key = "rangedAttackPower", de = { { "distanzangriffskraft" }, { "fernkampfangriffskraft" } }, en = { { "ranged attack power" } } },
    { key = "attackPower", de = { { "angriffskraft" } }, en = { { "attack power" } } },
    { key = "spellDamage", de = { { "zauberschaden" }, { "schaden", "zauber" } }, en = { { "spell damage" }, { "damage", "spell" } } },
    { key = "healing", de = { { "heilung" }, { "heilzauber" } }, en = { { "healing" } } },
    { key = "attackSpeed", de = { { "angriffsgeschwindigkeit" }, { "angriffstempo" } }, en = { { "attack speed" } } },
    { key = "stamina", de = { { "ausdauer" } }, en = { { "stamina" } } },
    { key = "strength", de = { { "stärke" } }, en = { { "strength" } } },
    { key = "agility", de = { { "beweglichkeit" } }, en = { { "agility" } } },
    { key = "intellect", de = { { "intelligenz" } }, en = { { "intellect" } } },
    { key = "spirit", de = { { "willenskraft" } }, en = { { "spirit" } } },
    { key = "armor", de = { { "rüstung" } }, en = { { "armor" }, { "armour" } } },
    { key = "health", de = { { "gesundheit" } }, en = { { "health" } } },
    { key = "mana", de = { { "mana" } }, en = { { "mana" } } },
}

-- Satz zählt nur mit diesem Verb und ohne diese Wörter (Bedingungen, andere Bezüge).
E.STAT_VERB = { de = { "erhöht", "erhöhen", "verbessert", "verbessern" }, en = { "increase", "improve" } }
E.STAT_SKIP = {
    -- (jedes Stück beginnt und endet für diese Suche mit einem Leerzeichen: „ dauer“ trifft „die Dauer“, nicht
    -- „Ausdauer“; „ range “ trifft „range“, nicht „ranged“ – Fernkampf zählt in beiden Sprachen.)
    -- Beide Sprachen schließen dasselbe aus (Gegenprüfung 19.11.2026): Schaden kritischer Treffer (ist keine
    -- Trefferchance), Begleiter und Tiere. Seit Paket 6 (30.11.2026) je Klausel (E.Clauses) statt je Satz; dazu die
    -- Dämonen des Hexenmeisters, Totems, Bedingungen am Ziel („gegen eingefrorene Ziele“, „für jeden Feuereffekt“),
    -- Procs („haben eine Chance von 10 %, … zu erhöhen“), „die Menge“ und „nach einem kritischen Treffer“. „Widerst“
    -- bzw. „resist“ nur noch als Verb – die Widerstände selbst sind Werte (allRes …). Eine Dauer in Sekunden heißt
    -- „zeitweise“ (Buff nach einem Ereignis); der „Bonus“ eines Zaubers („Angriffskraftbonus Eurer Waffe des
    -- Felsbeißers“) und Bedingungen an die Gesundheit des Ziels sind kein Wert des Charakters.
    -- Begleiter und Krit-Schaden: die Wörter von E.PET_WORDS und E.CRIT_DAMAGE, unten angehängt (Paket S6 vom
    -- 03.12.2026 – vorher standen sie hier ein drittes Mal von Hand)
    de = { "kosten", "abklingzeit", " dauer", "bedrohung", "nachdem", " wenn ", "jedes mal", "chance bei", "widersteh",
        "reichweite", "verringert", "verbündete", "gruppenmitglied", "schaden eurer kritisch", "schaden kritischer",
        "regenera", "totem", "gegen ", "für jeden", "haben eine chance", "hat eine chance", "chance von", "die menge",
        "nach einem", "eingefroren", " sec", " sek", "bonus auf", "kraftbonus", "bei zielen" },
    en = { "cost", "cooldown", "duration", "threat", " after ", " when ", "each time", "chance on", "to resist",
        "resisted", " range ", "reduc", "allies", "party member", "damage of your critical", "damage done by critical",
        "regenera", "totem", "against", "per your", " have a ", " has a ", "chance to increase", "the amount of",
        "frozen", " sec", "power bonus", "targets at or below", "or less health" },
}
-- Zahlen, die eine Klausel beenden (E.Clauses): nur hinter „um“ bzw. „by“ – „für 3 sec“, „eine Chance von 10%“ oder
-- „Ziele mit 20% oder weniger Gesundheit“ gehören zur Klausel davor bzw. danach (Paket 6)
E.NUMBER_LEAD = { de = { "um ", "zusätzliche " }, en = { "by ", "additional " } }
-- Bedingung Gestalt bzw. Haltung (Paket 6): StatsFromText lässt solche Klauseln aus, E.TalentEffects führt sie unter
-- conditional (form); vorher in STAT_SKIP
E.STAT_CONDITION = { de = { "während", "gestalt", "haltung" }, en = { " while", " form ", " form,", " form.", " stance" } }   -- „ stance“: nicht „resistance“
-- Zahl mit „zusätzlich“ (Paket 6: „um zusätzliche 6%“, „by an additional 6%“)
E.STAT_NUMBER_EXTRA = { de = "um zusätzliche (%d+#?%d*)(%s?%%?)", en = "by an additional (%d+#?%d*)(%s?%%?)" }
-- Treffer bzw. Krit ohne Bezug gilt für Nahkampf, Distanz und Zauber (im Build tragen solche Talente beide Auren: Präzision,
-- Sicherer Stand, Gezeitenfokus …; Krit für alles Aura 290). Ein Bezug grenzt ein (Paket 6).
E.QUALIFIERS = { de = { "nahkampf", "distanz", "angriff", "waffe", "schildhand", "zauber", "heil", "fähigkeit" },
    en = { "melee", "ranged", "attack", "weapon", "off-hand", "off hand", "shield", "spell", "heal", "abilit" } }
-- Krit für Angriffe und Zauber zugleich („mit allen Angriffen“, „spells and attacks“)
E.CRIT_ALL = { de = { "allen angriffen", "aller eurer angriffe", "angriffe und zauber", "zaubern und nahkampf" },
    en = { "all attacks", "spells and attacks", "spells and melee attacks" } }
-- die fünf Widerstände, die für Spieler wirken (Heilig nicht): aus den Zauberschulen (Core.Schools, Kern/Schools.lua;
-- Paket S2 der SSOT/DRY-Prüfung vom 03.12.2026, vorher hier von Hand)
E.RES_ALL = Core.Schools.List("resKey", "resists")
-- Waffenarten (Paket 6): Stichwort im Satz (klein geschrieben; deutsche Hauptwörter mit Umlaut vorn bleiben groß, weil
-- string.lower nur ASCII kennt; „äxt“ für Zusammensetzungen wie „Zweihandäxte“ und für tools/talent_sim.lua, das Umlaute
-- klein schreibt) → Schlüssel. Eine Klausel mit Waffenart gilt nur mit dieser Waffe (E.TalentEffects:
-- conditional) und grenzt Krit bzw. Treffer auf Angriffe ein. Unterklassen laut Blizzards Enum.ItemWeaponSubclass in
-- E.WEAPON_SUBCLASSES; "shield" ist Rüstung (Unterklasse 6 der Klasse 4), "offhand" die Schildhand („while dual
-- wielding“ heißt: mit Waffe in der Schildhand; seit Paket S6 vom 03.12.2026, vorher kannte das nur tools/talent_sim.lua).
-- Eine Liste für die Laufzeit und das Rechenmodell der Verteilungen (tools/talent_sim.lua liest sie über E.WeaponsOf).
E.WEAPONS = {
    de = { { "zweihand", "twohand" }, { "einhand", "onehand" }, { "Äxt", "axe" }, { "äxt", "axe" }, { "axt", "axe" }, { "streitkolben", "mace" },
        { "schwert", "sword" }, { "stangenwaffe", "polearm" }, { "dolch", "dagger" }, { "faustwaffe", "fist" },
        { "zauberstab", "wand" }, { "zauberstäb", "wand" }, { "bogen", "bow" }, { "bögen", "bow" }, { "schusswaffe", "gun" },
        { "armbrust", "crossbow" }, { "armbrüst", "crossbow" }, { "wurfwaffe", "thrown" }, { "kampfstab", "staff" },
        { "kampfstäb", "staff" }, { "schildhand", "offhand" }, { "schild ", "shield" }, { "schild,", "shield" },
        { "schilde", "shield" } },
    en = { { "two-hand", "twohand" }, { "two handed", "twohand" }, { "one-hand", "onehand" }, { " axe", "axe" }, { " mace", "mace" }, { " sword", "sword" },
        { "polearm", "polearm" }, { "dagger", "dagger" }, { "fist weapon", "fist" }, { " wand", "wand" }, { " bow", "bow" },
        { " gun", "gun" }, { "crossbow", "crossbow" }, { "thrown", "thrown" }, { " staff", "staff" }, { " staves", "staff" },
        { "off-hand", "offhand" }, { "off hand", "offhand" }, { "offhand", "offhand" }, { "dual wield", "offhand" }, { "dual-wield", "offhand" },
        { "shield", "shield" } },
}
-- Art → Unterklassen, dazu "twohand" und "onehand" → Unterklassen, aufsteigend: gebaut aus Core.WEAPON_SUBCLASS
-- (Kern/WeaponKinds.lua, eine Stelle seit 01.12.2026; vorher stand die Umkehrung hier von Hand). Die Werkzeuge laden
-- jene Datei vor dieser.
E.WEAPON_SUBCLASSES = {}
do
    local subs = {}
    for sub in pairs(Core.WEAPON_SUBCLASS or {}) do subs[#subs + 1] = sub end
    table.sort(subs)
    local function Add(key, sub)
        local list = E.WEAPON_SUBCLASSES[key] or {}
        list[#list + 1] = sub
        E.WEAPON_SUBCLASSES[key] = list
    end
    for _, sub in ipairs(subs) do
        local w = Core.WEAPON_SUBCLASS[sub]
        Add(w.kind, sub)
        if w.hands == 2 then Add("twohand", sub) elseif w.hands == 1 then Add("onehand", sub) end
    end
end
-- Treffen mehrere Werte im selben Satz zusammen, gilt nur der gemeinte: „kritische Trefferchance“ ist Krit., nicht
-- Treffer; Zauber-Krit. ersetzt Krit. (Schlüssel: verdrängter Wert, Liste: Werte, die ihn verdrängen).
-- Verdrängt nur, wo das kurze Wort ausschließlich im längeren steht (E.StatsFromText).
E.STAT_ALONE = {
    attackPower = { de = { word = "angriffskraft", longer = { "distanzangriffskraft", "fernkampfangriffskraft" } },
        en = { word = "attack power", longer = { "ranged attack power" } } },
}
-- Ein Wert mit Bezug, der andere Werte eingrenzt: Schaden mit einer Waffenart (weaponDamage; „all damage you deal …
-- while a shield is equipped“, Paket 4) nennt Schaden allgemein und der Schildhand. Wer prüft, ob der Text einen Wert
-- nennt, nimmt diese mit: ezTalent Effects.TableExtra (die Tabelle zählt den Wert dann nicht doppelt) und
-- tools/effekt_pruefung.lua M.Compare (der Wert fehlt dann nicht). Eine Stelle seit Paket S6 der SSOT/DRY-Prüfung vom
-- 03.12.2026 (Fund F10; vorher in beiden von Hand).
E.COVERS = { weaponDamage = { "damage", "offhand" } }
-- Umkehrung: Wert → Wirkung mit Waffenart, die ihn abdeckt (damage, offhand → weaponDamage), beim Laden aus E.COVERS
-- gebaut. Leser: E.EachClause (der Wert fällt mit einer Waffenart weg) und E.TalentEffects (er wird Schaden mit dieser
-- Waffe) – vorher stand die Regel dort ein drittes und viertes Mal von Hand (Review S6).
E.COVERED_BY = {}
for key, list in pairs(E.COVERS) do
    for _, covered in ipairs(list) do E.COVERED_BY[covered] = key end
end
E.STAT_COVERED = {
    attackPower = { "rangedAttackPower" },
    crit = { "spellCrit" },
    hit = { "spellHit", "crit", "spellCrit" },
    spellHit = { "crit", "spellCrit" },
    -- „kritische Effektchance Eurer Heilzauber“: „Heilzauber“ nennt den Bezug, nicht den Wert Heilung (Paket 6)
    healing = { "crit", "spellCrit" },
    -- Paket 4 (02.12.2026): der genauere Wert gilt – Schaden der Schildhand bzw. der Zauber ist nicht aller Schaden,
    -- erlittener Zauberschaden nicht aller erlittene Schaden
    damage = { "offhand", "spellDamage" },
    damageReduction = { "spellDamageReduction" },
}
-- Zahl hinter „um“ bzw. „by“, mit Prozent oder ohne
-- (die Dezimalstelle ist vorher zu „#“ geworden, siehe E.StatsFromText)
E.STAT_NUMBER = { de = "um (%d+#?%d*)(%s?%%?)", en = "by (%d+#?%d*)(%s?%%?)" }
-- Tausendertrenner je Sprache (de „1.000“, en „1,000“): genau drei Ziffern, danach keine weitere
E.STAT_THOUSANDS = { de = "(%d)%.(%d%d%d)%f[^%d]", en = "(%d),(%d%d%d)%f[^%d]" }

function E.Lang() return Core.IsGerman() and "de" or "en" end
local Lang = E.Lang

-- Stehen alle Wörter (bzw. eines davon) im Satz? sentence klein geschrieben, words klein geschrieben, ohne Muster
function E.HasAll(sentence, words)
    for _, word in ipairs(words) do
        if not sentence:find(word, 1, true) then return false end
    end
    return true
end
local HasAll = E.HasAll

function E.HasAny(sentence, words)
    for _, word in ipairs(words or {}) do
        if sentence:find(word, 1, true) then return true end
    end
    return false
end
local HasAny = E.HasAny

-- Text für die Satzsuche (Werte, Umrechnungen) → Text | nil (gesperrt, fehlt, leer; zuerst IsSecret). Ohne Farbcodes und
-- Tausendertrenner („1.000.000“ braucht zwei Durchgänge), dann die Dezimalstelle als „#“: Sätze werden an Punkt,
-- Semikolon und Zeilenumbruch getrennt, ohne eine Zahl zu zerreißen. Ein zweiter Durchgang ändert nichts mehr.
function E.Normalize(text, lang)
    if Core.IsSecret(text) or type(text) ~= "string" or text == "" then return nil end
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local thousands = E.STAT_THOUSANDS[lang or Lang()] or E.STAT_THOUSANDS.en
    for _ = 1, 4 do
        local changed
        plain, changed = plain:gsub(thousands, "%1%2")
        if changed == 0 then break end
    end
    return (plain:gsub("(%d)[%.,](%d)", "%1#%2"))
end

-- Waffenarten einer Klausel (klein geschrieben) → { Schlüssel … } (E.WEAPONS) | nil
function E.WeaponsOf(low, lang)
    local out, seen
    -- „Axt/Schwert:“, „Axe/Sword:“: der Schrägstrich trennt Wörter wie ein Leerzeichen (Wörter mit Leerzeichen davor,
    -- etwa „ sword“; Paket S6 vom 03.12.2026 – vorher galt hier nur die erste Waffe, das Werkzeug fand beide)
    low = type(low) == "string" and low:gsub("/", " ") or ""
    for _, w in ipairs(E.WEAPONS[lang] or {}) do
        if not (seen and seen[w[2]]) and low:find(w[1], 1, true) then
            out, seen = out or {}, seen or {}
            seen[w[2]] = true
            out[#out + 1] = w[2]
        end
    end
    return out
end

-- Passt eine Waffe zu einer Waffenart aus einem Talenttext (E.WEAPONS, Unterklassen in E.WEAPON_SUBCLASSES)? weapons:
-- { "twohand", "mace", … }; Zweihand/Einhand und die Art gelten zusammen („Zweihandstreitkolben“), mehrere Arten jede
-- für sich („Äxte und Schwerter“); "offhand": jede Waffe in der Schildhand; "shield": ein Schild. facts: { classID,
-- subClassID } des Teils; hand: "mh" | "oh" | "ranged". Eine Stelle für ezGear (Value.WeaponFits, Paket 10) und ezTalent.
local function InList(list, v)
    for _, x in ipairs(type(list) == "table" and list or {}) do
        if x == v then return true end
    end
    return false
end
function E.WeaponFits(weapons, facts, hand)
    if type(weapons) ~= "table" or type(facts) ~= "table" then return false end
    local class, sub = Core.Num(facts.classID), Core.Num(facts.subClassID)
    local weapon = class == 2
    local needHand, handOk, needType, typeOk = false, false, false, false
    for _, w in ipairs(weapons) do
        if w == "shield" then
            needType = true
            if class == 4 and sub == 6 then typeOk = true end
        elseif w == "offhand" then
            needHand = true
            if weapon and hand == "oh" then handOk = true end
        elseif w == "twohand" or w == "onehand" then
            needHand = true
            if weapon and InList(E.WEAPON_SUBCLASSES[w], sub) then handOk = true end
        else
            needType = true
            if weapon and InList(E.WEAPON_SUBCLASSES[w], sub) then typeOk = true end
        end
    end
    return (needHand or needType) and (not needHand or handOk) and (not needType or typeOk)
end

-- Ist eine der Gestalten { { name, spell } } (E.TalentEffects: forms) gerade aktiv? Laut Core.Spells.FormActive; unbekannt
-- heißt nein. Eine Stelle für ezGear (Value.Applies) und ezTalent.
function E.FormsActive(forms)
    local S = Core.Spells
    if type(forms) ~= "table" or not (S and type(S.FormActive) == "function") then return false end
    for _, f in ipairs(forms) do
        if type(f) == "table" and S.FormActive(f.spell) == true then return true end
    end
    return false
end

-- Gilt die Bedingung eines Eintrags aus E.TalentEffects (conditional) gerade (Nutzer am 30.11.2026: „Ja, umsetzen“ –
-- ein Talent nur mit Schild oder in einer Gestalt zählt, solange die Bedingung erfüllt ist)? forms: eine davon ist aktiv;
-- weapons: die Waffenhand bzw. der Fernkampf passt, bei "shield" und "offhand" die Schildhand (wie ezGears Chancen, die
-- für Waffenhand und Fernkampf gelten); beides genannt: beides. Eine Bedingung ohne erkannte Gestalt und ohne Waffenart
-- (etwa „verstohlen“) gilt nie. Geprüft wird nur, was erkannt ist: „mit Dolchen, solange Ihr verstohlen seid“ gilt mit
-- Dolch, auch ohne Verstohlenheit (Review 30.11.2026). hands: { mh, oh, ranged = { classID, subClassID } } der angelegten
-- Teile
function E.ConditionHolds(entry, hands)
    if type(entry) ~= "table" then return false end
    local forms = type(entry.forms) == "table" and #entry.forms > 0 and entry.forms or nil
    local weapons = type(entry.weapons) == "table" and #entry.weapons > 0 and entry.weapons or nil
    if not (forms or weapons) then return not entry.condition end
    if forms and not E.FormsActive(forms) then return false end
    if weapons then
        hands = type(hands) == "table" and hands or {}
        local offhand = InList(weapons, "shield") or InList(weapons, "offhand")
        if not (E.WeaponFits(weapons, hands.mh, "mh") or E.WeaponFits(weapons, hands.ranged, "ranged")
            or (offhand and E.WeaponFits(weapons, hands.oh, "oh"))) then
            return false
        end
    end
    return true
end

-- Klauseln eines Satzes (Paket 6, 30.11.2026): je Zahl hinter „um“ bzw. „by“ (E.NUMBER_LEAD) ein Stück vom Ende des
-- vorigen bis hinter die Zahl samt Einheit,
-- dazu der Rest bis zum nächsten „und“ bzw. „and“ vor der nächsten Zahl – hinter der letzten Zahl bis zum Satzende
-- (deutsche Nachsätze: „um 30%, während Ihr in Katzengestalt seid, und erhöht …“; „by 30% for 3 sec after …“), außer
-- ein „und“ bzw. „and“ beginnt mit einem neuen Verb (E.CLAUSE_START) einen neuen Satzteil („… um 5% und gewährt Euch
-- eine Chance von 100% …“) – der steht dann als eigenes Stück ohne Zahl dahinter. Ein solcher Satzteil vor einer Zahl
-- steht ebenso für sich (Paket 4, 02.12.2026: „… as if you were 3 levels higher and reduces your chance … by 4%“, „… to
-- ignore 9% of your target's Armor and increases the damage dealt by your Rupture ability by 30%“ – sonst gälte die Zahl
-- dem Zauber im ersten Teil); nicht mit einer Bedingung bzw. einem Auslöser im ersten Teil (E.SHARED_SKIP,
-- E.STAT_CONDITION; „während des Zauberwirkens“ ist dort keine Bedingung, E.CONDITION_NOT). Ohne Zahl: der ganze Satz.
-- low: Satz klein geschrieben → { Stück … } (je mit Leerzeichen am Rand)
E.AND = { de = { " und " }, en = { " and " } }
-- Wörter mit „während“ bzw. „while“, die keine Bedingung sind (Mana beim Zaubern, castRegen mit plain; zweites Review
-- Paket 4)
E.CONDITION_NOT = { de = { "während des zauberwirkens" }, en = { " while casting" } }
E.CLAUSE_START = {
    de = { "gewährt", "verursacht", "verringert", "erhöht", "verbessert", "ermöglicht", "gestattet", "stellt", "erzeugt",
        "lässt", "verleiht", "macht" },
    en = { "grants", "gives", "causes", "reduces", "increases", "improves", "allows", "makes", "restores",
        "generates", "lets" },
}
local function NewPart(low, from, lang)
    local best
    for _, word in ipairs(E.AND[lang] or E.AND.en) do
        local at = from
        while true do
            local p = low:find(word, at, true)
            if not p or (best and p >= best) then break end
            local after = low:sub(p + #word)
            for _, verb in ipairs(E.CLAUSE_START[lang] or {}) do
                if after:sub(1, #verb) == verb then best = p break end
            end
            if best == p then break end
            at = p + 1
        end
    end
    return best
end
function E.Clauses(low, lang)
    local nums = {}
    local leads = E.NUMBER_LEAD[lang] or E.NUMBER_LEAD.en
    for s, e in low:gmatch("()%d+#?%d*%s?%%?()") do
        for _, lead in ipairs(leads) do
            if s > #lead and low:sub(s - #lead, s - 1) == lead then nums[#nums + 1] = { s, e } break end
        end
    end
    if #nums == 0 then return { low } end
    local out, start = {}, 1
    for i, n in ipairs(nums) do
        local before = NewPart(low, start, lang)
        if before and before > start and before < n[1] then
            -- nicht, wenn der erste Teil eine Bedingung oder einen Auslöser trägt (sie gälte sonst nicht mehr für die
            -- Zahl: „While in Bear Form, … and increases your armor by 10%“; Review Paket 4)
            local head = low:sub(start, before - 1)
            for _, w in ipairs(E.CONDITION_NOT[lang] or {}) do head = head:gsub((w:gsub("%p", "%%%0")), " ") end
            if not HasAny(head, E.SHARED_SKIP[lang]) and not HasAny(head, E.STAT_CONDITION[lang]) then
                head = low:sub(start, before - 1)
                out[#out + 1] = " " .. head .. " "
                start = before
            end
        end
        local stop = n[2] - 1
        local nextNum = nums[i + 1]
        if not nextNum then
            local part = NewPart(low, n[1], lang)   -- ab der Zahl: das Muster nimmt das Leerzeichen dahinter mit
            stop = part and part - 1 or #low
        else
            local best
            for _, word in ipairs(E.AND[lang] or E.AND.en) do
                local p = low:find(word, n[1], true)
                if p and p < nextNum[1] and (not best or p < best) then best = p end
            end
            if best then stop = best - 1 end
        end
        out[#out + 1] = " " .. low:sub(start, stop) .. " "
        start = stop + 1
    end
    if start <= #low then out[#out + 1] = " " .. low:sub(start) .. " " end
    return out
end

-- Zahl als Anteil an etwas („150% Eurer Stufe“, „50% of your level“): kein Prozent auf einen Wert
E.PERCENT_OF = { de = { "% eurer", "% eures", "% des ", "% der ", "% deiner", "% deines", "% ihrer", "% seiner", "% seines" },
    en = { "% of " } }
-- Werte einer Klausel (low wie E.Clauses) → { { key, value, percent } }, Bedingung (Gestalt) erkannt?
-- Die Ausschluss-Wörter gelten je Klausel, das Verb je Satz (sentence).
-- Werte mit special (Zauberdurchschlag, seit Paket 4 vom 02.12.2026 auch Blockwert, Waffenkunde, erlittener Schaden …):
-- trifft eine Klausel einen davon, zählen nur sie. Ihre Sätze sind anders gebaut („verringert … gegen“, „ermöglicht, dass
-- 50% Eurer Manaregeneration …“): erlaubte Ausschluss-Wörter (allow), eigene Verben (verbs), ein Anteil mit „% Eurer“
-- (percentOf), keine Bedingung trotz „während“ (plain), eigenes Zahlenmuster (number).
-- Passt das Verb eines Sonderwerts (def.verbs)? Steht es in der Klausel, ja; trägt die Klausel ein anderes Verb
-- (E.STAT_VERB, E.CLAUSE_START – „… and increases damage taken by 10%“ ist kein Abzug), nein; sonst zählt der Satz (die
-- deutsche Wortstellung trennt Verb und Zahl). Ohne verbs gilt kein Verb (Zauberdurchschlag). Review Paket 4.
local function VerbFits(def, low, sentence, lang)
    local verbs = def.verbs and def.verbs[lang]
    if not verbs then return true end
    if HasAny(low, verbs) then return true end
    if HasAny(low, E.STAT_VERB[lang]) or HasAny(low, E.CLAUSE_START[lang]) then return false end
    return HasAny(sentence, verbs)
end

local function ClauseStats(low, sentence, lang)
    local out = {}
    local skip, number = E.STAT_SKIP[lang], E.STAT_NUMBER[lang]
    -- Sonderwerte, deren Wörter und Verb passen. Treffen nur die Wörter (ohne ihr Verb), bleibt die Klausel leer: „Increases
    -- spell damage taken by 5%“ ist ein Nachteil, kein Zauberschaden (zweites Review Paket 4)
    local specials, wordsOnly = {}, false
    for _, def in ipairs(E.STATS) do
        if def.special then
            for _, words in ipairs(def[lang] or {}) do
                if HasAll(low, words) then
                    if VerbFits(def, low, sentence, lang) then specials[#specials + 1] = def else wordsOnly = true end
                    break
                end
            end
        end
    end
    if wordsOnly and #specials == 0 then return out, false end
    local percentOf, plain = false, false
    if #specials > 0 then
        -- (das erste eigene Zahlenmuster gilt für alle; im Build trifft keine Klausel zwei Sonderwerte mit eigenem Muster)
        local allowed = {}
        for _, def in ipairs(specials) do
            for _, word in ipairs(def.allow or {}) do allowed[word] = true end
            percentOf = percentOf or def.percentOf == true
            plain = plain or def.plain == true
            if def.number and def.number[lang] and number == E.STAT_NUMBER[lang] then number = def.number[lang] end
        end
        local list = {}
        for _, word in ipairs(skip or {}) do
            if not allowed[word] then list[#list + 1] = word end
        end
        if HasAny(low, list) then return out, false end
    elseif not HasAny(sentence, E.STAT_VERB[lang]) or HasAny(low, skip) then
        return out, false
    end
    -- „um 150% Eurer Stufe“: ein Anteil an etwas anderem, kein Prozent auf einen Wert (Umrechnungen liest
    -- E.ConversionsFromText; Review Paket 6)
    if not percentOf and HasAny(low, E.PERCENT_OF[lang]) then return out, false end
    local condition = not plain and HasAny(low, E.STAT_CONDITION[lang])
    -- „Schaden mit Zauberstäben“ ist kein Zauberschaden (die Waffenart bleibt in E.WeaponsOf)
    if lang == "de" then low = low:gsub("zauberstäb", "stäb"):gsub("zauberstab", "stab") end
    local found, hit = {}, {}
    if #specials > 0 then
        for _, def in ipairs(specials) do
            found[#found + 1], hit[def.key] = def.key, true
        end
    else
        for _, def in ipairs(E.STATS) do
            if not def.special then
                for _, words in ipairs(def[lang] or {}) do
                    if HasAll(low, words) then
                        found[#found + 1] = def.key
                        hit[def.key] = true
                        break
                    end
                end
            end
        end
    end
    local keys = {}
    for _, key in ipairs(found) do
        local covered = false
        for _, by in ipairs(E.STAT_COVERED[key] or {}) do
            if hit[by] then covered = true break end
        end
        -- „attack power and ranged attack power“: steht das kurze Wort öfter da als im längeren, zählt es auch selbst
        -- (Review 20.11.2026)
        local alone = E.STAT_ALONE[key] and E.STAT_ALONE[key][lang]
        if covered and alone then
            local function Count(word)
                local n, at = 0, 1
                while true do
                    local i = low:find(word, at, true)
                    if not i then return n end
                    n, at = n + 1, i + #word
                end
            end
            local inside = 0
            for _, longer in ipairs(alone.longer) do inside = inside + Count(longer) end
            if Count(alone.word) > inside then covered = false end
        end
        if not covered then keys[#keys + 1] = key end
    end
    -- Krit und Treffer ohne Bezug gelten auch für Zauber, Krit „mit Zaubern und Angriffen“ für beide (E.QUALIFIERS,
    -- E.CRIT_ALL); alle Widerstände sind fünf Werte
    local expanded, seen = {}, {}
    local function Add(key) if not seen[key] then seen[key] = true expanded[#expanded + 1] = key end end
    local qualified = HasAny(low, E.QUALIFIERS[lang]) or E.WeaponsOf(low, lang) ~= nil
    for _, key in ipairs(keys) do
        if key == "allRes" then
            for _, r in ipairs(E.RES_ALL) do Add(r) end
        else
            Add(key)
            if key == "hit" and not qualified then Add("spellHit") end
            if key == "crit" and (not qualified or HasAny(low, E.CRIT_ALL[lang])) then Add("spellCrit") end
            if key == "spellCrit" and (HasAny(low, E.CRIT_ALL[lang]) or low:find(lang == "de" and "angriff" or "attack", 1, true)) then
                Add("crit")
            end
        end
    end
    local digits, unit = low:match(number)
    if not digits then digits, unit = low:match(E.STAT_NUMBER_EXTRA[lang] or "^$") end
    if #expanded > 0 and digits then
        local value = tonumber((digits:gsub("#", ".")))
        if value and value > 0 then
            local percent = unit:find("%", 1, true) ~= nil or nil
            for _, key in ipairs(expanded) do out[#out + 1] = { key = key, value = value, percent = percent } end
        end
    end
    return out, condition
end
E.ClauseStats = ClauseStats

-- Bedingungen, die für alle Klauseln eines Satzteils gelten, wenn sie vor der ersten bzw. hinter der letzten Zahl stehen
-- („Nachdem Ihr geblockt habt, erhöht sich Eure Rüstung um 10% und Eure Stärke um 5%“, „… by 5% and … by 3% for 10 sec
-- after …“; Review Paket 6): Zeit, Auslöser, Procs – dazu E.STAT_CONDITION (Gestalt, „während“). Andere Ausschluss-Wörter
-- (Reichweite, Kosten …) gelten nur für ihre Klausel.
E.SHARED_SKIP = {
    de = { "nachdem", " wenn ", "jedes mal", " sec", " sek", "chance bei", "haben eine chance", "hat eine chance",
        "chance von", "nach einem" },
    en = { " after ", " when ", "each time", " sec", "chance on", " have a ", " has a ", "chance to increase" },
}
-- „aber“ bzw. „but“ beginnt einen neuen Satzteil (wie „und“ mit Verb, E.CLAUSE_START)
E.BUT = { de = { "aber " }, en = { "but " } }

local function NumberSpan(clause, lang)
    local s, e = clause:find(E.STAT_NUMBER[lang])
    if not s then s, e = clause:find(E.STAT_NUMBER_EXTRA[lang] or "^$") end
    return s, e
end

-- Beginnt die Klausel einen neuen Satzteil („und gewährt …“, „but …“)?
local function StartsPart(clause, lang)
    local text = clause:match("^[%s,]*(.*)$") or clause
    for _, word in ipairs(E.AND[lang] or E.AND.en) do
        local w = (word:match("^%s*(.-)%s*$") or word) .. " "
        if text:sub(1, #w) == w then
            local after = text:sub(#w + 1)
            for _, verb in ipairs(E.CLAUSE_START[lang] or {}) do
                if after:sub(1, #verb) == verb then return true end
            end
        end
    end
    for _, word in ipairs(E.BUT[lang] or {}) do
        if text:sub(1, #word) == word then return true end
    end
    return false
end

-- Klauseln eines Satzes mit dem, was ihr Satzteil teilt → { { clause, skip, cond, shared } }; shared: der Text vor der
-- ersten und hinter der letzten Zahl des Satzteils (nur bei mehr als einer Klausel)
function E.Parts(low, lang)
    local groups, cur = {}, nil
    for _, c in ipairs(E.Clauses(low, lang)) do
        local s = NumberSpan(c, lang)
        if not cur or not s or cur.noNumber or StartsPart(c, lang) then
            cur = { noNumber = not s }
            groups[#groups + 1] = cur
        end
        cur[#cur + 1] = c
    end
    local out = {}
    for _, g in ipairs(groups) do
        local shared, skip, cond
        if #g > 1 then
            local s = NumberSpan(g[1], lang)
            local _, e = NumberSpan(g[#g], lang)
            shared = g[1]:sub(1, (s or 1) - 1) .. " " .. g[#g]:sub((e or #g[#g]) + 1)
            skip = HasAny(shared, E.SHARED_SKIP[lang])
            cond = HasAny(shared, E.STAT_CONDITION[lang])
        end
        for _, c in ipairs(g) do out[#out + 1] = { clause = c, skip = skip, cond = cond, shared = shared } end
    end
    return out
end

-- Satz für Satz, Klausel für Klausel: fn(klausel, werte, bedingung) für jede Klausel mit Werten
function E.EachClause(text, lang, fn)
    lang = lang or Lang()
    local plain = E.Normalize(text, lang)
    if not plain then return end
    for sentence in (plain .. "."):gmatch("([^%.;\n]+)") do
        local low = " " .. sentence:lower() .. " "
        for _, part in ipairs(E.Parts(low, lang)) do
            local stats, condition = ClauseStats(part.clause, low, lang)
            if part.skip then stats = {} end
            -- Schaden allgemein bzw. der Schildhand mit einer Waffenart gilt nur mit dieser Waffe (E.TalentEffects:
            -- weaponDamage); hier fällt er weg wie vor Paket 4 (zweites Review)
            if #stats > 0 and E.WeaponsOf(part.clause, lang) then
                local kept = {}
                for _, s in ipairs(stats) do
                    if E.COVERED_BY[s.key] ~= "weaponDamage" then kept[#kept + 1] = s end
                end
                stats = kept
            end
            condition = condition or part.cond
            if #stats > 0 then fn(part.clause, stats, condition) end
        end
    end
end

-- Werte aus einem Text: { { key, value, percent = true|nil } } (leer, wenn nichts erkannt). lang: "de" | "en" (ohne
-- Angabe die Sprache des Clients). Je Klausel (E.Clauses) mit Verb im Satz und ohne Ausschluss-Wort; eine Klausel mit
-- Bedingung (Gestalt, Haltung, „während“) zählt nicht. Einen Bezug auf einen Zauber, eine Schule oder eine Waffenart
-- prüft erst E.TalentEffects.
function E.StatsFromText(text, lang)
    local out = {}
    E.EachClause(text, lang, function(_, stats, condition)
        if not condition then
            for _, s in ipairs(stats) do out[#out + 1] = s end
        end
    end)
    return out
end

---------------------------------------------------------------------------
-- Bezug einer Klausel (Paket 6)
---------------------------------------------------------------------------

-- Zauberschulen – zählen nur zusammen mit „Zauber“ bzw. „spell“ („Eure Feuerzauber“, „your Fire spells“, „Arkan- und
-- Naturzauber“), sonst wäre „Frostwiderstand“ eine Schule. Die Wörter je Schule stehen hier (Sprache), die Maske kommt aus
-- den Zauberschulen (Core.Schools, Kern/Schools.lua: 2 Heilig … 64 Arkan; Paket S2 der SSOT/DRY-Prüfung vom 03.12.2026).
-- E.SCHOOLS[Sprache] = { { Wort, Maske } … } in der Reihenfolge von Core.Schools.LIST.
E.SCHOOL_KEYWORDS = { de = { holy = "heilig", fire = "feuer", nature = "natur", frost = "frost", shadow = "schatten",
    arcane = "arkan" }, en = { holy = "holy", fire = "fire", nature = "nature", frost = "frost", shadow = "shadow",
    arcane = "arcane" } }
E.SCHOOLS = {}
for lang, words in pairs(E.SCHOOL_KEYWORDS) do
    local list = {}
    for _, s in ipairs(Core.Schools.LIST) do list[#list + 1] = { words[s.key], s.bit } end
    E.SCHOOLS[lang] = list
end
E.SPELL_WORD = { de = "zauber", en = " spell" }
-- Schaden durch Schulen „effects“ bzw. „-effekte“ („damage taken from Fire, Frost, and Nature effects“; Paket 4; Mehrzahl,
-- damit „Effektchance“ und „critical effect chance“ keine Schule sind – Review) – nur für den Bezug einer Klausel
-- (SchoolOf), nicht für Krit-Schaden
E.SCHOOL_WORDS = { de = { "zauber", "effekte" }, en = { " spell", " effects" } }
-- Gruppen von Fähigkeiten (Stichwort → Schlüssel)
E.CATEGORIES = {
    de = { { "heilzauber", "healingSpells" }, { "nahkampffähigkeit", "meleeAbilities" }, { "sofortzauber", "instant" },
        { "spontanzauber", "instant" }, { "regelmäßig", "periodic" }, { "zerstörungszauber", "tree" },
        { "gebrechenszauber", "tree" }, { "dämonologiezauber", "tree" } },
    en = { { "healing spell", "healingSpells" }, { "melee abilit", "meleeAbilities" }, { "instant cast", "instant" },
        { "periodic", "periodic" }, { "destruction spell", "tree" }, { "affliction spell", "tree" },
        { "demonology spell", "tree" } },
}
-- Rückbezug auf den Gegenstand der vorigen Klausel („… Eures Feuerballs um 10% und seine kritische Trefferchance um 2%“)
E.BACK_REFERENCE = { de = { " sein", " ihre ", " ihren ", " ihrer ", " dessen ", " deren " },
    en = { " its ", " their ", " it ", " them " } }
-- Begleiter: allgemeine Wörter (E.PET_GENERIC) und Namen mit ihrem Begleiter (E.PET_NAMES; „sayaad“ heißt die Sukkubus
-- auf Forever). Eine Stelle für die Laufzeit und tools/talent_sim.lua, das einen genannten Begleiter als Bedingung liest
-- (Paket S6 der SSOT/DRY-Prüfung vom 03.12.2026, Fund F9 – vorher dort eigene Listen; von dort dazugekommen: „Imp's“,
-- „Imp.“, „Imp:“, „Imps“, „Sayaad“, „Felguard“). Nicht hier: „demon“ bzw. „Dämon“ – das Wort steht auch in Zaubernamen
-- („Demon Armor“, „Dämonenrüstung“) und bei Kreaturentypen („while tracking … Demons“) und verwürfe dort Werte des
-- Charakters (Vergleich aller Talenttexte, S6); das Werkzeug nimmt es nur für seine Begleiter-Bedingung.
E.PET_GENERIC = { de = { "begleiter", " tier", "tiere" }, en = { " pet" } }
E.PET_NAMES = {
    de = { { "wichtel", "imp" }, { "leerwandler", "voidwalker" }, { "sukkubus", "succubus" }, { "inkubus", "succubus" },
        { "teufelsjäger", "felhunter" }, { "teufelswache", "felguard" } },
    en = { { " imp,", "imp" }, { " imp ", "imp" }, { " imp's", "imp" }, { " imp.", "imp" }, { " imp:", "imp" },
        { " imps", "imp" },
        { "voidwalker", "voidwalker" }, { "succubus", "succubus" }, { "incubus", "succubus" }, { "sayaad", "succubus" },
        { "felhunter", "felhunter" }, { "felguard", "felguard" } },
}
-- alle Wörter für einen Begleiter (allgemein und Namen): Krit-Schaden des Begleiters zählt nicht (E.CritDamageFromText),
-- Sätze über Begleiter nennen keinen Wert des Charakters (E.STAT_SKIP, unten)
E.PET_WORDS = {}
for lang, generic in pairs(E.PET_GENERIC) do
    local list = {}
    for _, w in ipairs(generic) do list[#list + 1] = w end
    for _, n in ipairs(E.PET_NAMES[lang] or {}) do list[#list + 1] = n[1] end
    E.PET_WORDS[lang] = list
end
-- Krit-Schaden: „Schadensbonus Eurer kritischen Treffer“, „critical strike damage bonus“, „kritischer Heilungsbonus“.
-- Zählt nur zusammen mit „kritisch“ bzw. „critical“ in derselben Klausel (CritDamageOf). Eine Liste für die Laufzeit und
-- das Rechenmodell der Verteilungen (tools/talent_sim.lua; Paket S6 der SSOT/DRY-Prüfung vom 03.12.2026, Fund F9 –
-- vorher führte das Werkzeug eine eigene Liste): dazu gekommen sind die Wendungen, die nur das Werkzeug kannte
-- („critical strike bonus“, „critical healing“, „critical heal bonus“, „critical effect bonus“, „critical strike
-- healing“, „critical strikes deal“, „critical hits deal“, „kritische heilung“).
E.CRIT_DAMAGE = { de = { "schadensbonus", "trefferschaden", "kritischen schaden", "kritischer schaden", "heilungsbonus",
        "kritische heilung" },
    en = { "critical strike damage", "critical damage", "damage bonus", "healing bonus", "critical strike bonus",
        "critical healing", "critical strike healing", "critical heal bonus", "critical effect bonus",
        "critical strikes deal", "critical hits deal" } }
-- E.STAT_SKIP nimmt beide Listen mit: Sätze über Begleiter und über Krit-Schaden nennen keinen Wert des Charakters
for lang, skip in pairs(E.STAT_SKIP) do
    for _, list in ipairs({ E.PET_WORDS[lang] or {}, E.CRIT_DAMAGE[lang] or {} }) do
        for _, w in ipairs(list) do skip[#skip + 1] = w end
    end
end

local function SchoolOf(low, lang)
    if not HasAny(low, E.SCHOOL_WORDS[lang] or E.SCHOOL_WORDS.en) then return nil end
    local mask = 0
    for _, s in ipairs(E.SCHOOLS[lang] or {}) do
        if low:find(s[1], 1, true) then mask = mask + s[2] end
    end
    return mask > 0 and mask or nil
end

local function Pick(low, list)
    for _, x in ipairs(list or {}) do
        if low:find(x[1], 1, true) then return x[2] end
    end
    return nil
end

-- Ist ein Zaubername eigentlich ein Wert? Die Grundfähigkeiten im Zauberbuch heißen wie der Wert („Block“, „Parry“,
-- „Blocken“, „Ausweichen“) – sie sind kein Zauberbezug (Review Paket 6). Ein Wort, das mit einem Stichwort aus E.STATS
-- beginnt und höchstens drei Zeichen länger ist. lowName: klein geschrieben.
local statWords
function E.IsStatName(lowName)
    if type(lowName) ~= "string" or lowName:find(" ", 1, true) then return false end
    if not statWords then
        statWords = {}
        for _, def in ipairs(E.STATS) do
            for _, lang in ipairs({ "de", "en" }) do
                for _, words in ipairs(def[lang] or {}) do
                    if #words == 1 and not words[1]:find(" ", 1, true) then statWords[#statWords + 1] = words[1] end
                end
            end
        end
    end
    for _, w in ipairs(statWords) do
        if lowName:sub(1, #w) == w and #lowName <= #w + 3 then return true end
    end
    return false
end

-- Namen klein geschrieben, längste zuerst wie die Eingabe (je Liste einmal) → { { low, name } }; ohne Namen, die ein
-- Wert sind (E.IsStatName), und ohne gesperrte
local lowerNames = setmetatable({}, { __mode = "k" })
local function LowerNames(names)
    if type(names) ~= "table" then return {} end
    local hit = lowerNames[names]
    if hit then return hit end
    hit = {}
    for _, name in ipairs(names) do
        if not Core.IsSecret(name) and type(name) == "string" and #name >= 3 and not E.IsStatName(name:lower()) then
            hit[#hit + 1] = { name:lower(), name }
        end
    end
    lowerNames[names] = hit
    return hit
end

-- Gestalten: Namen aus opts.forms ({ Name } oder { { name, spell } }), längste zuerst → { { low, name, spell } }, dazu
-- die Menge der kleinen Namen (eine Gestalt ist kein Zauberbezug)
local function LowerForms(forms)
    local list, set = {}, {}
    for _, f in ipairs(type(forms) == "table" and forms or {}) do
        local name, spell = f, nil
        if type(f) == "table" then name, spell = f.name, f.spell end
        if not Core.IsSecret(name) and type(name) == "string" and name ~= "" then
            list[#list + 1] = { name:lower(), name, spell }
            set[name:lower()] = true
        end
    end
    table.sort(list, function(a, b) return #a[1] > #b[1] end)
    return list, set
end

-- Text ohne jedes Vorkommen von word (ohne Muster)
local function Without(text, word)
    local out, at = {}, 1
    while true do
        local i = text:find(word, at, true)
        if not i then break end
        out[#out + 1] = text:sub(at, i - 1)
        at = i + #word
    end
    out[#out + 1] = text:sub(at)
    return table.concat(out, " ")
end

-- Stichwörter der Werte (E.STATS) einer Sprache, für OnlyInStatPhrase
local statPhrases = {}
local function StatPhrases(lang)
    local list = statPhrases[lang]
    if list then return list end
    list = {}
    for _, def in ipairs(E.STATS) do
        for _, words in ipairs(def[lang] or {}) do
            for _, w in ipairs(words) do list[#list + 1] = w end
        end
    end
    statPhrases[lang] = list
    return list
end

-- Steht ein Zaubername nur als Teil eines längeren Stichworts eines Werts da („Regeneration“ in „mana regeneration“ bzw.
-- „Manaregeneration“; Paket 4, 02.12.2026)? Dann ist er kein Bezug. text, name: klein geschrieben → true, wenn kein
-- Vorkommen für sich steht
local function OnlyInStatPhrase(text, name, lang)
    local at = 1
    while true do
        local p = text:find(name, at, true)
        if not p then return true end
        local q, inside = p + #name - 1, false
        for _, w in ipairs(StatPhrases(lang)) do
            if #w > #name then
                local a = text:find(w, math.max(1, q - #w + 1), true)
                if a and a <= p then inside = true break end
            end
        end
        if not inside then return false end
        at = p + 1
    end
end

-- Gestalten in einem Text; deutsch auch verkürzt vor einem Bindestrich („Bären-, Terrorbären- oder Katzengestalt“)
local function FormsIn(text, ctx)
    local found
    for _, f in ipairs(ctx.forms) do
        local hit = text:find(f[1], 1, true)
        if not hit and ctx.lang == "de" then
            local stem = f[1]:match("^(.-)gestalt$") or f[1]:match("^(.-)haltung$")
            hit = stem and stem ~= "" and text:find(stem .. "-", 1, true)
        end
        if hit then
            found = found or {}
            found[#found + 1] = { name = f[2], spell = f[3] }
        end
    end
    return found
end

-- Bezug einer Klausel → { target, targets, school, category, condition, forms = { { name, spell } }, weapons = { … } };
-- ctx = { lang, names (LowerNames), own (eigener Name, klein), forms und formSet (LowerForms), prev (Bezug der vorigen
-- Klausel) }; shared: was der Satzteil teilt (E.Parts). Zaubernamen werden vor Schule, Gruppe und Waffenart aus der
-- Klausel genommen („Power Word: Shield“ ist kein Schild, „Frostbolt“ keine Frostschule; Review Paket 6).
local function ScopeOf(clause, condition, ctx, shared)
    local lang = ctx.lang
    local scope, rest, around = {}, clause, shared
    for _, n in ipairs(ctx.names) do
        if n[1] ~= ctx.own and not ctx.formSet[n[1]] then
            if rest:find(n[1], 1, true) and not OnlyInStatPhrase(rest, n[1], lang) then
                scope.targets = scope.targets or {}
                scope.targets[#scope.targets + 1] = n[2]
                rest = Without(rest, n[1])
            end
            if around and around:find(n[1], 1, true) then around = Without(around, n[1]) end
        end
    end
    scope.target = scope.targets and scope.targets[1]
    scope.school, scope.category = SchoolOf(rest, lang), Pick(rest, E.CATEGORIES[lang])
    scope.weapons = E.WeaponsOf(around and (rest .. " " .. around) or rest, lang)
    if condition then
        scope.condition = true
        scope.forms = FormsIn(around and (clause .. " " .. around) or clause, ctx)
    end
    -- Rückbezug: ohne eigenen Bezug gilt der der vorigen Klausel
    local prev = ctx.prev
    if prev and not (scope.target or scope.school or scope.category) and HasAny(clause, E.BACK_REFERENCE[lang]) then
        scope.target, scope.targets, scope.school, scope.category = prev.target, prev.targets, prev.school, prev.category
        scope.weapons = scope.weapons or prev.weapons
        if prev.condition and not scope.condition then scope.condition, scope.forms = true, prev.forms end
    end
    return scope
end

local function Copy(entry, scope)
    entry.target, entry.targets, entry.school, entry.category = scope.target, scope.targets, scope.school, scope.category
    entry.condition, entry.forms, entry.weapons = scope.condition, scope.forms, scope.weapons
    return entry
end

-- Krit-Schaden einer Klausel (klein geschrieben) → { kind, value } | nil. kind: "heal" (Heilung), "spell" (Zauber),
-- "phys" (Angriffe, Fähigkeiten, Waffen), "any" (ohne Bezug)
local function CritDamageOf(clause, lang)
    if not clause:find(lang == "de" and "kritisch" or "critical", 1, true) then return nil end
    if not HasAny(clause, E.CRIT_DAMAGE[lang]) or HasAny(clause, E.PET_WORDS[lang]) then return nil end
    if HasAny(clause, E.PERCENT_OF[lang]) then return nil end
    local digits = clause:match(E.STAT_NUMBER[lang]) or clause:match(E.STAT_NUMBER_EXTRA[lang] or "^$")
    local value = digits and tonumber((digits:gsub("#", ".")))
    if not (value and value > 0) then return nil end
    local kind = "any"
    if clause:find("heil", 1, true) or clause:find("heal", 1, true) then
        kind = "heal"
    elseif clause:find(E.SPELL_WORD[lang] or " spell", 1, true) then
        kind = "spell"
    elseif HasAny(clause, E.QUALIFIERS[lang]) or E.WeaponsOf(clause, lang) then
        kind = "phys"
    end
    return { kind = kind, value = value }
end

-- Satz für Satz, Klausel für Klausel mit Bezug: fn(klausel, werte (ClauseStats), bedingung, bezug (ScopeOf), krit (Krit-
-- Schaden oder nil)) für jede Klausel mit Werten oder Krit-Schaden. opts wie E.TalentEffects.
local function EachScoped(text, lang, opts, fn)
    local plain = E.Normalize(text, lang)
    if not plain then return end
    local forms, formSet = LowerForms(opts.forms)
    local ctx = { lang = lang, names = LowerNames(opts.names), forms = forms, formSet = formSet,
        own = not Core.IsSecret(opts.ownName) and type(opts.ownName) == "string" and opts.ownName:lower() or nil }
    for sentence in (plain .. "."):gmatch("([^%.;\n]+)") do
        local low = " " .. sentence:lower() .. " "
        ctx.prev = nil
        for _, part in ipairs(E.Parts(low, lang)) do
            local clause = part.clause
            local stats, condition = ClauseStats(clause, low, lang)
            local crit = CritDamageOf(clause, lang)
            if part.skip then stats, crit = {}, nil end
            if crit and not condition then condition = HasAny(clause, E.STAT_CONDITION[lang]) end
            condition = condition or part.cond
            local scope = ScopeOf(clause, condition, ctx, part.shared)
            -- Schaden allgemein bzw. der Schildhand mit einer Waffenart („damage you deal with two-handed melee weapons“,
            -- „… while a shield is equipped“, „off-hand weapon“) ist Schaden mit dieser Waffe wie bisher (weaponDamage;
            -- ezGear Value.WeaponRated) – Review Paket 4
            if scope.weapons and not scope.target and not part.skip then
                for _, s in ipairs(stats) do
                    if E.COVERED_BY[s.key] == "weaponDamage" then s.key = "weaponDamage" end
                end
            end
            -- Schaden mit einer Waffenart („Schaden mit Zauberstäben um 25%“, „damage with two-handed weapons by 5%“):
            -- weaponDamage, nur mit dieser Waffe (E.TalentEffects: conditional) – nicht, wenn die Klausel einen Zauber
            -- nennt (dessen Schaden ist gemeint)
            if #stats == 0 and not part.skip and scope.weapons and not scope.target
                and clause:find(lang == "de" and "schaden" or "damage", 1, true) and HasAny(low, E.STAT_VERB[lang])
                and not HasAny(clause, E.STAT_SKIP[lang]) and not HasAny(clause, E.PERCENT_OF[lang]) then
                local digits, unit = clause:match(E.STAT_NUMBER[lang])
                local value = digits and tonumber((digits:gsub("#", ".")))
                if value and value > 0 then
                    stats = { { key = "weaponDamage", value = value, percent = unit:find("%", 1, true) ~= nil or nil } }
                    condition = condition or HasAny(clause, E.STAT_CONDITION[lang])
                end
            end
            if #stats > 0 or crit then fn(clause, stats, condition, scope, crit) end
            ctx.prev = scope
        end
    end
end

-- Krit-Schaden aus einem Text (Paket 6): „Erhöht den Schadensbonus Eurer kritischen Treffer mit Frostzaubern um 100%“,
-- „Increases the critical strike healing bonus of your Holy spells by 50%“ → { { kind ("phys" | "spell" | "heal" |
-- "any"), value (Prozent), target, school, category, condition, forms, weapons } }; Krit-Schaden von Begleitern zählt
-- nicht. opts wie E.TalentEffects (names, ownName, forms).
function E.CritDamageFromText(text, lang, opts)
    local out = {}
    lang = lang or Lang()
    if Core.IsSecret(text) or type(text) ~= "string" or text == "" then return out end
    EachScoped(text, lang, opts or {}, function(_, _, _, scope, crit)
        if crit then out[#out + 1] = Copy(crit, scope) end
    end)
    return out
end

-- Was der Text eines gelernten Talents für den Charakter bedeutet (Paket 6) – eine Stelle für ezTalent
-- (Effects.Learned, Effects.StatTotals) und die Gegenprüfung tools/effekt_pruefung.lua.
-- opts = { names (Zaubernamen, längste zuerst – nennt eine Klausel einen davon, gilt sie nur für ihn), ownName (Name des
-- Talents; zählt nicht als Bezug), target (Name: jede Klausel gilt nur für diesen Zauber, etwa ein ersetzter Zauber),
-- active (aktive Fähigkeit: ihre Auren wirken nur zeitweise – nichts zählt), forms (Gestalten: { Name } oder
-- { { name, spell } }, z. B. Spells.FormNames()) }
-- → { general = { { key, value, percent } } (gilt immer),
--     conv = { { from, to, pct } } (E.ConversionsFromText; nennt der Text einen Zauber, zählt nur eine Umrechnung, deren
--       Satzstück ihn nicht nennt),
--     targeted = { { key, value, percent, target, targets, school, category } } (nur für einen Zauber, eine Zauberschule
--       oder eine Gruppe von Fähigkeiten). Vorrang: trägt ein Eintrag school bzw. category, gilt er für die ganze Schule
--       bzw. Gruppe (targets nennt dann nur Zauber, die der Satz dazu aufzählt); sonst für die Zauber in targets (target =
--       der erste),
--     conditional = { { key, value, percent, condition = true, forms, weapons, target, school, category } } (nur in einer
--       Gestalt, Haltung oder mit einer Waffenart; forms: die genannten Gestalten aus opts.forms, nil = unbekannt;
--       key "weaponDamage": Schaden mit der Waffenart in weapons, etwa Zauberstab- oder Zweihand-Spezialisierung),
--     critDamage = E.CritDamageFromText (kind "any" mit target: die Art ergibt der genannte Zauber) }
-- Heilung „Eurer Heilzauber“ zählt allgemein (die Heilzauber der Klasse sind alle ihre Heilungen). Eine Bedingung vor der
-- ersten bzw. hinter der letzten Zahl eines Satzteils gilt für alle seine Klauseln (E.Parts, E.SHARED_SKIP).
function E.TalentEffects(text, lang, opts)
    opts = opts or {}
    lang = lang or Lang()
    local out = { general = {}, conv = {}, targeted = {}, conditional = {}, critDamage = {} }
    if opts.active or Core.IsSecret(text) or type(text) ~= "string" or text == "" then return out end
    local forced = not Core.IsSecret(opts.target) and type(opts.target) == "string" and opts.target ~= "" and opts.target
        or nil
    out.conv = E.ConversionsFromText(text, lang, forced or E.TargetOf(text, opts.ownName, opts.names))
    local rest = E.WithoutConversions(text, lang)
    EachScoped(rest, lang, opts, function(_, stats, condition, scope, crit)
        if forced then scope.target, scope.targets = forced, { forced } end
        if crit then out.critDamage[#out.critDamage + 1] = Copy(crit, scope) end
        for _, s in ipairs(stats) do
            local entry = Copy({ key = s.key, value = s.value, percent = s.percent }, scope)
            if condition or scope.weapons then
                entry.condition = true
                out.conditional[#out.conditional + 1] = entry
            elseif scope.target or scope.school or (scope.category and not (s.key == "healing" and scope.category == "healingSpells")) then
                -- Heilung „Eurer Heilzauber“ ist Heilung allgemein
                out.targeted[#out.targeted + 1] = entry
            else
                entry.target, entry.targets, entry.school, entry.category, entry.condition, entry.forms, entry.weapons = nil
                out.general[#out.general + 1] = entry
            end
        end
    end)
    return out
end


-- Woraus umgerechnet wird: Stichwort → Kurzname wie in ezGear (Value.PRIMARY) und in ezTalents Effects.CHARACTER
E.CONV_FROM = {
    de = { { "intelligenz", "int" }, { "willenskraft", "spi" }, { "stärke", "str" }, { "beweglichkeit", "agi" },
        { "ausdauer", "sta" } },
    en = { { "intellect", "int" }, { "spirit", "spi" }, { "strength", "str" }, { "agility", "agi" }, { "stamina", "sta" } },
}
-- Bezug hinter der Prozentzahl („60% Eurer Intelligenz“, „8% of your total Spirit“); ein Beiwort dazwischen ist erlaubt
E.CONV_OF = { de = { "eurer ", "deiner ", "eures ", "deines " }, en = { "of your " } }
-- Wohin umgerechnet wird: Stichwörter im Satzstück vor der Zahl (seit der vorigen Zahl); je Gruppe müssen alle Wörter
-- darin stehen (wie E.STATS). Distanz vor Nahkampf wie oben. „Zaubermacht“ bzw. „spell power“ zählt für
-- Zauberschaden und Heilung (Review 30.11.2026: der Wortschatz war enger als der von E.STATS).
E.CONV_TO = {
    de = { { "rangedAttackPower", { { "distanzangriffskraft" }, { "fernkampfangriffskraft" } } },
        { "attackPower", { { "angriffskraft" } } },
        { "spellDamage", { { "zauberschaden" }, { "zaubermacht" }, { "schaden", "zauber" } } },
        { "healing", { { "heilung" }, { "heilzauber" }, { "zaubermacht" } } },
        { "armor", { { "rüstung" } } } },
    en = { { "rangedAttackPower", { { "ranged attack power" } } }, { "attackPower", { { "attack power" } } },
        { "spellDamage", { { "spell damage" }, { "spell power" }, { "damage", "spell" } } },
        { "healing", { { "healing" }, { "spell power" } } }, { "armor", { { "armor" }, { "armour" } } } },
}
-- Nahkampf ausdrücklich (E.ConversionsFromText: Angriffskraft ohne dieses Wort gilt auch für Distanz)
E.MELEE_WORDS = { de = { "nahkampf" }, en = { "melee" } }
-- Umrechnungen für Begleiter oder andere zählen nicht
E.CONV_SKIP = {
    de = { "begleiter", " tier", "tiere", "verbündete", "gruppenmitglied" },
    en = { " pet", "allies", "party member" },
}

-- Steht hinter der Zahl ein Bezug „% Eurer Intelligenz“? low: Satz (klein, mit Leerzeichen am Rand), after: Stelle
-- hinter der Zahl → Kurzname des Werts | nil
local function ConvFrom(low, after, lang)
    local tail = low:sub(after, after + 48):match("^%s?%%%s*(.*)$")
    if not tail then return nil end
    for _, of in ipairs(E.CONV_OF[lang] or {}) do
        if tail:sub(1, #of) == of then
            local rest = tail:sub(#of + 1)
            for _, f in ipairs(E.CONV_FROM[lang] or {}) do
                if rest:find("^" .. f[1]) or rest:find("^[%a\128-\255]+%s+" .. f[1]) then return f[2] end
            end
            return nil
        end
    end
    return nil
end

-- Hat der Satz eine Umrechnung, gleich ob ihr Ziel erkannt wird?
local function HasConversion(low, lang)
    for after in low:gmatch("%d+#?%d*()") do
        if ConvFrom(low, after, lang) then return true end
    end
    return false
end

-- Umrechnungen aus einem Text: { { from ("int" | "spi" | "str" | "agi" | "sta"), to ("spellDamage" | "healing" |
-- "armor" | "attackPower" | "rangedAttackPower"), pct } } (leer, wenn nichts erkannt). lang wie StatsFromText.
-- spell (frei): Name des Zaubers, den das Talent verändert – eine Umrechnung, deren Satzstück ihn nennt, wirkt nur auf
-- ihn und zählt nicht („Euer Heiliges Licht heilt zusätzlich um 20% Eurer Intelligenz“).
function E.ConversionsFromText(text, lang, spell)
    local out = {}
    lang = lang or Lang()
    local plain, tos = E.Normalize(text, lang), E.CONV_TO[lang]
    if not (plain and tos) then return out end
    local skip = E.CONV_SKIP[lang]
    spell = not Core.IsSecret(spell) and type(spell) == "string" and spell ~= "" and spell:lower() or nil
    for sentence in (plain .. "."):gmatch("([^%.;\n]+)") do
        local low = " " .. sentence:lower() .. " "
        if not HasAny(low, skip) then
            local last = 1
            for at, digits, after in low:gmatch("()(%d+#?%d*)()") do
                local from = ConvFrom(low, after, lang)
                local value = from and tonumber((digits:gsub("#", ".")))
                local window = low:sub(last, at - 1)
                if value and value > 0 and not (spell and window:find(spell, 1, true)) then
                    local seen = {}
                    for _, def in ipairs(tos) do
                        local key, groups = def[1], def[2]
                        for _, words in ipairs(groups) do
                            if not seen[key] and HasAll(window, words) then
                                seen[key] = true
                                out[#out + 1] = { from = from, to = key, pct = value }
                            end
                        end
                        -- „ranged attack power“ enthält „attack power“: das kurze Wort zählt nur außerhalb des längeren
                        if key == "rangedAttackPower" and seen[key] then
                            for _, words in ipairs(groups) do
                                for _, word in ipairs(words) do window = window:gsub(word:gsub("%p", "%%%0"), " ") end
                            end
                        end
                    end
                    -- „Angriffskraft“ ohne „Nahkampf“ gilt auch für Distanz (Paket 6: Sorgfältiges Zielen trägt im Build
                    -- 1.60.1.71037 beide Auren, Nahkampf- und Distanzangriffskraft aus Intelligenz)
                    if seen.attackPower and not seen.rangedAttackPower and not HasAny(window, E.MELEE_WORDS[lang]) then
                        out[#out + 1] = { from = from, to = "rangedAttackPower", pct = value }
                    end
                end
                last = after
            end
        end
    end
    return out
end

-- Text ohne die Sätze mit Umrechnung (Review 30.11.2026: sonst läse StatsFromText „um 60% Eurer Intelligenz“ als
-- Intelligenz +60 %, wenn das Ziel unbekannt ist) → Text (vorbereitet wie E.Normalize) | nil
function E.WithoutConversions(text, lang)
    lang = lang or Lang()
    local plain = E.Normalize(text, lang)
    if not plain then return nil end
    local keep = {}
    for sentence in (plain .. "."):gmatch("([^%.;\n]+)") do
        if not HasConversion(" " .. sentence:lower() .. " ", lang) then keep[#keep + 1] = sentence end
    end
    return table.concat(keep, ".")
end

-- Welchen Zauber verändert der Text? names: Zaubernamen, längste zuerst (ezTalent: Effects.KnownNames aus dem
-- Zauberbuch; tools/effekt_pruefung.lua: die Fähigkeiten der Klasse laut Client-Tabellen). Der eigene Name und Namen
-- unter drei Zeichen zählen nicht, ebenso Namen, die ein Wert sind (E.IsStatName: „Block“, „Parieren“). → Name oder nil
function E.TargetOf(text, ownName, names)
    if Core.IsSecret(text) or type(text) ~= "string" or text == "" then return nil end
    for _, name in ipairs(names or {}) do
        if not Core.IsSecret(name) and type(name) == "string" and name ~= ownName and #name >= 3
            and text:find(name, 1, true) and not E.IsStatName(name:lower()) then
            return name
        end
    end
    return nil
end
