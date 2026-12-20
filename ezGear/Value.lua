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
    Talente (30.11.2026, Nutzer: „jede klasse brauch andere attribute und attribute können je klasse andere auswirkung
    haben“ und „Ja, beide schließen“): Was du gelernt hast, liest ezTalent aus den Texten der bestätigten Ränge
    (ezCore.API("ezTalent").LearnedEffects, Value.Learned) – Prozente auf Werte („+10 % Stärke“: ein Punkt vom
    Gegenstand zählt 1,1-fach) und Umrechnungen („60 % deiner Intelligenz als Zauberschaden“: ein Punkt Intelligenz
    bringt 0,6 Zauberschaden mit dessen Wirkung). Ohne ezTalent oder solange der Baum nicht lesbar ist, gelten die
    Prozente der Verteilung (GearAdvice().goals.stat); liefert der Client für ein gelerntes Talent keinen Text, gilt die
    Verteilung für die Werte, die sonst kein Talent nennt.
    Alle Werte (30.11.2026, Plan „Wirkung auf dich vollständig“, Paket 8; Nutzer: „ja bitte vollständig... nicht immer nur
    einzelteile sondern vorher komplett überlegt...“): Die Rechnungen je Bereich stehen in Parts.lua (Defense, Melee,
    Ranged, Spell, Mana, Regen, Resist, Talents, Pet); Value.Partials setzt sie zusammen. Neu: Widerstände je Schule,
    Waffenkunde, Zauberdurchschlag, Gesundheitsregeneration und Willenskraft → Gesundheit beim Leveln, Zauberschaden je
    Schule, Bonusrüstung, feste Gesundheit und festes Mana, Gesundheit % und Mana % (GetUnitMaxHealthModifier,
    GetUnitPowerModifier), Völker-Passiva (ezCore.RaceEffects), kritische Heilung getrennt und Prozente in Gestalten
    (gelernte Talente, Paket 6), Gegnerstufe nach Spielweise (Value.ENEMY_LEVEL), Anteil des Begleiters. Was keine
    Formel hat, nennt Value.Unrated („Nicht bewertet: …“); was laut Formel gerade nichts bringt, mit Grund („Ohne
    Wirkung: …“).

      Value.Refresh()                  liest die eigenen Werte neu (nie im Kampf, nie gesperrt) und meldet ns.Changed nur,
                                         wenn sich ein Teilwert um mehr als Value.EPS geändert hat → true, wenn neu
      Value.Basis()                      → Grundlage { stamp, partials, has, level, class, at, source ("live" | "saved") }
                                         | nil (noch nie gelesen und nichts gespeichert; neu versucht höchstens alle
                                         Value.RETRY Sekunden, die Ereignisse in Core.lua lesen sofort)
      Value.Partials(snap, ctx)          → partials { [Schlüssel] = { [Bestandteil] = % je Punkt } }, has { [Bestandteil]
                                         = true }, assumed { Name = true }, zero { [Schlüssel] = Grund } (Parts.lua)
      Value.Unrated(diff, meta, other)   → „Nicht bewertet: …“ | nil, „Ohne Wirkung: …“ | nil – Werte des Tauschs ohne
                                         Formel und ohne Brücke (other: unbekannte Werte des Clients) bzw. mit Formel,
                                         die gerade nichts bringt, je mit Grund
      Value.Goals(key, level, class, talent) → Prioritäten { health, taken, melee, ranged, spell, heal, mana }, solo?,
                                         profil, „Leveln“ angenommen? (ohne Antwort „Wofür?“ unter Stufe 60)
      Value.ContentFor(talent, level)    → Zweck, mit dem ezGear rechnet, angenommen? (Value.AssumesLeveling)
      Value.Learned()                    → gelernte Talente laut ezTalent { stat, conv, names, unread, pct, flat, targeted,
                                         conditional, critDamage, legacy } | nil (jedes Feld seit Paket 6 kann fehlen)
      Value.CritFactors(list)            → Faktoren auf den Bonus kritischer Treffer phys, spell, heal aus critDamage
      Value.Combine(partials, has, goals, solo, adapted) → Gewichte, meta | nil
      Value.WeightsFor(key, adapted)     → Gewichte des Spielers (dieselbe Tabelle, solange sich nichts ändert) | nil
      Value.ForChar(own, key, class, level, goals, adapted) → Gewichte eines Twinks aus seiner gespeicherten Grundlage | nil
      Value.Saved(own, class, level, held) → gespeicherte Grundlage, wenn Version, Klasse und Stufe passen | nil; held
                                         (Kampf, Sperre): auch bis zu Value.HOLD_LEVELS Stufen darunter
      Value.Meta(weights)                → meta { goals (normiert), solo, partials, bridged, source, at } | nil
      Value.EffectOf(diff, meta)         → { [Bestandteil] = % } wie im Urteil (beim Leveln je Kampf; "bridge" = die
                                         übrigen Werte aus der Tabelle der Stufe, schon gewichtet), Reihenfolge, Summe
      Value.SourceText(meta)             → Umschalt-Zeile: Gewichtung, Leveln, Grundlage, Annahmen
      Value.MainSpells(art)              → Hauptzauber ("damage" | "heal"), Herkunft – aus den Rotationen laut
                                           Value.Rotations (seit 14.12.2026 die zur Talentvorlage, seit 15.12.2026 sonst
                                           ezCombats gewählte), sonst aus den gelernten, nach Dauerrate (P3-ezCore-16);
                                           Value.SpellsText (Herkunft je Art) und Value.FormulaText bilden daraus und aus
                                           der Formel der Klasse (env.formula) je eine Zeile der Umschalt-Anzeige
      Value.Rotations()                  → { { ids, info } … }: Rotation zur Talentvorlage, dann ezCombats gewählte (wenn
                                           eine andere); Value.RotationSpells() → Zauber und Herkunft der ersten davon
      Value.Forget()                     vergisst Grundlage und Zwischenspeicher (Prüfungen)
]]

local Value = {}
ns.Value = Value

Value.VERSION = 7               -- gespeicherte Grundlage (char.own); 2 seit dem Review vom 29.11.2026 (Einträge mit 0,
                                -- gemessener Rüstungsfaktor, Talente auf Werte); 3 seit Paket 8 (alle Werte, Gegnerstufe,
                                -- Gründe für 0); 4 seit Paket 11 (Treffer nach Blizzards Forever-Werten statt 0,
                                -- Waffenfertigkeit); 5 seit Paket 5 des Plans „Eine Zielverteilung, jede Wirkungsart“
                                -- (02.12.2026: neue Werte, Talente ohne Bewertung); 6 seit der Prüfung aller Module vom
                                -- 05.12.2026 (P3-ezGear-02, -03, -09, -11, -12: Einheiten und Regeln der Grundwerte); 7 seit
                                -- 14.12.2026 (P3-ezGear-06, -07, -08, P3-ezCore-16: Wertungen je Punkt, Treffer und Krit für
                                -- Zauber, Schutz vor kritischen Treffern, Hauptzauber nach Dauerrate) – Twinks fallen bis zum
                                -- nächsten Anmelden auf den bisherigen Weg
Value.EPS = 0.02                -- relative Änderung eines Teilwerts, ab der neu gewichtet wird
Value.MIN_GOAL = 0.05           -- Bestandteile mit kleinerem Gewicht zählen nicht
Value.STEP = 10                 -- Schritt für Rüstung und die Umrechnungen des Clients
Value.SPELLS = 3                -- so viele Hauptzauber je Art (die mit dem meisten Schaden bzw. der meisten Heilung je Sekunde)
Value.EFFECT_MIN = 0.05         -- darunter steht der Bestandteil nicht in der Zeile
Value.RETRY = 5                 -- Sekunden bis zum nächsten Leseversuch ohne Grundlage (sonst läse jeder Vergleich neu)
Value.ARMOR_TIMES = { min = 0.98, max = 6 }   -- glaubhafter Bereich des gemessenen Rüstungsfaktors (Terrorbär 4,6)
-- Die fünf Grundwerte aus ezCores Schlüsselverzeichnis (Core.EffectKeys; Paket S1 der SSOT/DRY-Prüfung vom 02.12.2026,
-- vorher hier von Hand): Gegenstandswert → Kurzname, Kurzname → Nummer für UnitStat (snap.stat)
Value.PRIMARY = Core.EffectKeys.Map("item", "short")
Value.CONV_KEY = {}             -- Kurzname → Schlüssel (Umkehrung von PRIMARY, für die Umrechnungen gelernter Talente)
for key, short in pairs(Value.PRIMARY) do Value.CONV_KEY[short] = key end
Value.STAT_INDEX = Core.EffectKeys.Map("short", "unitStat")
Value.TALENT_RETRY = 5          -- Sekunden bis zum nächsten Lesen, solange ein gelerntes Talent keinen Text hat …
Value.TALENT_TRIES = 3          -- … höchstens so oft (manche Talente haben dauerhaft keinen Text)
-- Annahme → Text in der Umschalt-Zeile (ASSUME_<Text>); seit Paket 8 jede Annahme, die eine Rechnung nimmt (Leitlinie 11)
Value.ASSUME = { HIT_SHARE = "HIT", ARMOR_PER_AGI = "ARMOR_AGI", BLOCK_PER_STRENGTH = "BLOCK_STR",
    ATTACK_POWER_MAGIC_NUMBER = "AP_DPS", HIT_CAP = "HIT_CAP", SKILL_GAP = "SKILL_GAP",
    MANA_PER_INTELLECT = "MANA_INT", GetAttackPowerForStat1 = "AP_STAT", GetAttackPowerForStat2 = "AP_STAT",
    GetRangedAttackPowerForStat2 = "AP_STAT", GetCritChanceFromStat2 = "CRIT_STAT", GetSpellCritChanceFromStat4 = "CRIT_STAT",
    PHYSICAL = "PHYSICAL", ENEMY_MISS = "ENEMY_MISS", FIGHT = "FIGHT", DUAL = "DUAL", CRIT_MUL = "CRIT_MUL",
    ENEMY_DODGE = "ENEMY_DODGE", EXPERTISE = "EXPERTISE", RESIST = "RESIST", PVP_RESIST = "PVP_RESIST", PET = "PET",
    ABILITY = "ABILITY", BONUSARMOR = "BONUSARMOR", TREE = "TREE",
    -- Prüfung vom 19.12.2026 (F2-4c): Rüstung in Prozent aus Talenten gerechnet statt gemessen
    ARMOR_TALENT = "ARMOR_TALENT",
    -- Paket 10 (Score.Extras; nur in der Umschalt-Zeile, wenn ein Gegenstand sie braucht)
    AVERAGE = "AVERAGE", PROC_EVENTS = "PROC_EVENTS", PROC_OWN = "PROC_OWN", EQUIP_EFFECT = "EQUIP_EFFECT",
    -- Paket 5 des Plans „Eine Zielverteilung, jede Wirkungsart“ (02.12.2026)
    ENEMY_ARMOR = "ENEMY_ARMOR", CAST_REGEN = "CAST_REGEN",
    -- Prüfung aller Module vom 05.12.2026 (P3-ezGear-12): Grenze der ersten Punkte ohne Wert des Clients, Pause im Stehen
    STAT_BREAK = "STAT_BREAK", STANDING = "STANDING",
    -- Prüfung aller Module vom 05.12.2026 (P3-ezGear-06, 14.12.2026): Wertung je Punkt ohne Wert des Clients
    RATING = "RATING" }
-- Angriffstempo der Gegner in Sekunden (Auslöser „getroffen werden“ für Procs, Paket 10; der Client nennt es für Gegner
-- nicht – Annahme PROC_EVENTS)
Value.ENEMY_SWING = 2
-- Gegnerstufe nach Zweck (Entscheidung des Nutzers vom 30.11.2026 „Nach Spielweise (Empfohlen)“): so viele Stufen über
-- deiner; ohne ezTalent oder bei anderen Spielweisen deine eigene Stufe. Seit 02.12.2026 (Plan „Eine Zielverteilung“,
-- Teil A4) zählt ezTalents content – die Antwort „Wofür?“, sonst der Zweck der Verteilung; dieselben Schlüssel wie
-- ezTalents Advice.QUESTIONS.content –, styleKey nur als Rückfall (vorher kam „Dungeon“ nie an: Gegner +0 statt +1).
-- Die Zwecke selbst stehen in ezCore (Core.Content, Paket S4 vom 03.12.2026); die Prüfung zweck0312 stellt sicher, dass
-- hier jeder steht – sonst fiele ein neuer Zweck still auf die eigene Stufe zurück (Value.ContentOf gäbe nil). Seit
-- 15.12.2026 stehen die Stufen selbst in ezCore (Core.Content.EnemyLevels; ezTalent liest sie für die Trefferobergrenze –
-- eine Stelle, Leitlinie 2). Mit einem älteren ezCore ohne EnemyLevels leer: ezGear meldet das über needs (Core.lua)
-- und bricht beim Laden nicht ab.
Value.ENEMY_LEVEL = Core.Content.EnemyLevels and Core.Content.EnemyLevels() or {}
-- Zwecke, bei denen „Leveln“ gilt (allein, mehr Schaden heißt kürzere Kämpfe): die Gruppe „allein“ laut ezCore
-- (Core.Content, Paket S4; vorher hier von Hand)
Value.SOLO_CONTENT = Core.Content.InGroup("alone")

-- Zweck laut ezTalent: content, sonst styleKey, wenn er ein Zweck ist → Schlüssel von Value.ENEMY_LEVEL | nil
function Value.ContentOf(talent)
    if type(talent) ~= "table" then return nil end
    if type(talent.content) == "string" and Value.ENEMY_LEVEL[talent.content] then return talent.content end
    if type(talent.styleKey) == "string" and Value.ENEMY_LEVEL[talent.styleKey] then return talent.styleKey end
    return nil
end
-- Schlüssel der Texte von Talenten und Völkern (ezCore.EffectText, RaceEffects) → Kurzname wie Value.PRIMARY (aus dem
-- Schlüsselverzeichnis, Paket S1)
Value.TEXT_SHORT = Core.EffectKeys.Map("key", "short")

-- Jede Wirkung, die ezCore liest (EffectText.STATS aus Talenttexten, Völker-Passiva, Anlegen- und Benutzen-Zauber), und
-- was ezGear mit einem gelernten Wert tut (Paket 5 des Plans „Eine Zielverteilung, jede Wirkungsart“ vom 02.12.2026;
-- Nutzer: „nur blockwert? wieso immer nur stückchenweise?“ – vorher fiel alles außer Gesundheit, Mana und Angriffskraft
-- still weg). pct: Prozent, flat: fester Wert (ohne Angabe "client"):
--   "stat"            einer der fünf Werte (ctx.mul)
--   "ctx:<Feld>"      Summe in ctx[Feld], Formel in Parts.lua
--   "client"          steckt im Wert, den ezGear vom Client liest (Krit, Ausweichen, Tempo …)
--   "none"            ändert nicht, was ein Gegenstand bringt: wirkt auf alles seiner Art gleich (Schaden, Heilung) bzw.
--                     ist keine Kampfgröße (Laufgeschwindigkeit)
--   "unrated:<Grund>" steht mit Grund in der Umschalt-Zeile („Talente und Volk nicht bewertet“, Text UNRATED_<Grund>)
-- Ein Schlüssel, der hier fehlt, gilt als „unrated:UNKNOWN“ – nichts fällt still weg. Was ein Gegenstand mit dem
-- Schlüssel bringt, sagen ezCores ItemEffects.ITEM_KEYS (fest), CHANCE_KEYS und PERCENT_KEYS (Prozent). Prüfung:
-- ezGear/Tests/wirkungen0212_test.lua (hier stehen genau die Schlüssel von ezCores Schlüsselverzeichnis Core.EffectKeys;
-- dass Text, Auren und ausgelieferte Daten nur solche liefern, prüfen ezCore und die Werkzeuge, Paket S1).
Value.EFFECTS = {
    strength = { pct = "stat" }, agility = { pct = "stat" }, stamina = { pct = "stat" }, intellect = { pct = "stat" },
    spirit = { pct = "stat" },
    health = { pct = "ctx:healthPct" }, mana = { pct = "ctx:manaPct" },
    attackPower = { pct = "ctx:apPct" }, rangedAttackPower = { pct = "ctx:rapPct" },
    -- Paket 5: Blockwert × Faktor, Waffenkunde senkt Ausweichen und Parieren der Gegner, Mana beim Zaubern, erlittener
    -- Schaden verschiebt den körperlichen Anteil bzw. den Schaden je Kampf, Rüstungsdurchschlag senkt die Rüstung der
    -- Gegner
    blockValue = { pct = "ctx:blockValuePct" }, expertise = { pct = "ctx:expertisePct" },
    offhand = { pct = "ctx:offhandPct" },
    castRegen = { pct = "ctx:castRegen" }, combatRegen = { pct = "ctx:combatRegen" },
    damageReduction = { pct = "ctx:damageReduction" }, spellDamageReduction = { pct = "ctx:spellDamageReduction" },
    avoidSpell = { pct = "ctx:avoidSpell" }, armorPen = { pct = "ctx:armorPenPct", flat = "ctx:armorPenFlat" },
    avoidRanged = { pct = "unrated:RANGED" },
    maxPower = { pct = "unrated:MODEL", flat = "unrated:MODEL" },
    powerRegen = { pct = "unrated:MODEL", flat = "unrated:MODEL" },
    power = { pct = "unrated:MODEL", flat = "unrated:MODEL" },
    crit = { pct = "client" }, spellCrit = { pct = "client" }, hit = { pct = "client" }, spellHit = { pct = "client" },
    dodge = { pct = "client" }, parry = { pct = "client" }, block = { pct = "client" }, defense = { pct = "client" },
    -- Rüstung in Prozent (Zähigkeit, Dickes Fell): ctx.armorPct, die Rüstung der Teile zählt so vielfach. Bis zur Prüfung vom
    -- 19.12.2026 (F2-4c) „client“ – gemeint war der gemessene Faktor Value.ArmorTimes, und der misst auf Forever nichts
    -- (Daten-Probe A18: „base“ von UnitArmor enthält die Teile nicht); das Prozent fiel still weg
    -- (Formel: Parts.ArmorTimes)
    armor = { pct = "ctx:armorPct" }, attackSpeed = { pct = "client" }, rangedSpeed = { pct = "client" },
    spellHaste = { pct = "client" }, haste = { pct = "client" }, healthRegen = { pct = "client" },
    spellPen = { pct = "client" }, weaponSkill = { pct = "client" },
    holyRes = { pct = "client" }, fireRes = { pct = "client" }, natureRes = { pct = "client" },
    frostRes = { pct = "client" }, shadowRes = { pct = "client" }, arcaneRes = { pct = "client" },
    allRes = { pct = "client" },
    damage = { pct = "none" }, spellDamage = { pct = "none" }, healing = { pct = "none" }, weaponDamage = { pct = "none" },
    speed = { pct = "none", flat = "none" }, mp5 = { pct = "none", flat = "none" }, hp5 = { pct = "none", flat = "none" }, takenFlat = { pct = "none", flat = "none" },
    spellTakenFlat = { pct = "none", flat = "none" },
}

-- Was ezGear mit einem gelernten Wert tut (Value.EFFECTS) → Art ("stat", "ctx", "client", "none", "unrated"), Feld bzw.
-- Grund
function Value.EffectHandling(key, percent)
    local e = type(key) == "string" and Value.EFFECTS[key] or nil
    local h
    if e then h = percent and e.pct or (not percent and (e.flat or "client")) or nil end
    if type(h) ~= "string" then return "unrated", "UNKNOWN" end
    local kind, arg = h:match("^(%a+):(.+)$")
    if kind then return kind, arg end
    return h, nil
end
-- Orc „Befehlsgewalt“: Volkszauber, der den Schaden des Begleiters erhöht (Client-Tabellen Build 1.60.1.71037,
-- ClientData.RaceSpells: 20575 Hexenmeister, 20576 Jäger, SpellEffect Aura 107 mit Wert 5)
Value.PET_RACE_SPELLS = { [20575] = true, [20576] = true }
Value.COMPONENTS = { "health", "taken", "melee", "ranged", "spell", "heal", "mana" }
Value.DEALT = { "melee", "ranged", "spell" }
-- ANNAHMEN. Was ezGear mit ezTalents Rechenmodell teilt, steht seit Paket S3 der SSOT/DRY-Prüfung (03.12.2026, Fund F8)
-- in ezCore (Core.Model, Kern/Model.lua; Regelzahl je Fertigkeitspunkt: Core.WeaponSkill.PER_POINT); die Namen hier
-- bleiben als Weiterleitungen (Leitlinie 8). Prüfung: ezGear/Tests/annahmen0312_test.lua.
local Model, WS = Core.Model, Core.WeaponSkill
Value.FIGHT = Model.FIGHT       -- Sekunden je Kampf: allein, in der Gruppe (Mana je Kampf)
Value.DOWNTIME = 10             -- Sekunden Pause zwischen zwei Kämpfen beim Leveln (Regeneration außerhalb des Kampfes)
-- Gesundheit aus Willenskraft im Stehen: Blizzards Charakterfenster nimmt GetHealthRegenFromSpirit × 0,75 („Assume player
-- is standing“, Camelot/PaperDollFrameStats.lua:296-298; GlobalStrings SPIRIT_STANDING_WARNING: „+33 % im Sitzen“). Blizzards
-- Zahl ist dort nur lokal, darum hier (P3-ezGear-12 vom 05.12.2026; die Pause beim Leveln verbringt man laufend – Annahme
-- STANDING)
Value.SPIRIT_STANDING = 0.75
Value.PHYSICAL = Model.PHYSICAL -- Anteil körperlichen Schadens am erlittenen (wie Level.PHYSICAL)
Value.ENEMY_MISS = 5            -- Grundchance eines Gegners der eigenen Stufe, zu verfehlen
Value.HIT_SHARE = 0.05          -- Treffer eines Gegners als Anteil der eigenen Gesundheit (für Blockwert)
Value.ARMOR_PER_AGI = 2         -- Rüstung je Beweglichkeit
Value.OFFHAND = 0.5             -- Schildhand-Waffe: halber Schaden
-- Zwei Waffen: Weiterleitungen auf ezCore (seit 15.12.2026; ezTalent rechnet seine Treffer-Talente mit denselben Zahlen)
Value.DUAL_MISS = WS.DUAL_MISS          -- mehr Verfehlen weißer Schläge mit zwei Waffen (19)
Value.WHITE_SHARE = WS.WHITE_SHARE      -- Anteil weißer Schläge am Nahkampfschaden mit zwei Waffen (0,7, Annahme)
Value.CRIT_PHYS, Value.CRIT_SPELL = Model.CRIT_MULT.phys, Model.CRIT_MULT.spell   -- Faktor eines kritischen Treffers (ohne Talente)
Value.CRIT_HEAL = Model.CRIT_MULT.heal   -- Faktor einer kritischen Heilung (ohne Talente)
-- Ausweichen und Parieren (von vorn, Tank) eines Gegners der eigenen Stufe in Prozent (für Waffenkunde): Weiterleitungen
-- auf ezCore (Core.WeaponSkill.ENEMY_DODGE, ENEMY_PARRY je Stufenabstand, Blizzards Forever-Werte; P3-ezGear-11 vom
-- 05.12.2026). Je Stufe darüber gilt seitdem ezCores Tabelle (Parts.Expertise); ENEMY_AVOID_LEVEL ist dort nur noch der
-- Rückfall ohne WS.EnemyDodge (0,04 % je Punkt Verteidigung, 5 Punkte je Stufe)
Value.ENEMY_DODGE = WS.ENEMY_DODGE[0]
Value.ENEMY_PARRY = WS.ENEMY_PARRY[0]
Value.ENEMY_AVOID_LEVEL = WS.PER_LEVEL * WS.PER_POINT
-- Rückfall ohne ezCores Regel für Wertungen: Prozent weniger Ausweichen und Parieren je Punkt Waffenkunde – laut
-- Spieltabelle combatratings des Builds 10 Wertung je 1 % (ezCore PlayerStats.RATING_PER_PCT; P3-ezGear-06, vorher 0,25
-- ohne Quelle)
Value.EXPERTISE_PCT = Core.PlayerStats and Core.PlayerStats.RATING_PER_PCT
    and 1 / Core.PlayerStats.RATING_PER_PCT.CR_EXPERTISE or 0.1
Value.RESIST_CAP = 0.75         -- höchste mittlere Minderung durch Widerstand (Blizzards Formel)
Value.PVP_RESIST = 30           -- Widerstand eines Spielers im PvP (für Zauberdurchschlag)
-- Anteil des Begleiters am Schaden, wenn ezTalents Spielweise einen Begleiter nennt, aber keinen Anteil liefert und nichts
-- gemessen ist. Seit Paket S3 (03.12.2026) liefert ezTalents Rechenmodell den Anteil jeder Spielweise mit Begleiter, auch 0
-- (Zerstörung: Wichtel bzw. Sukkubus geopfert; eine Prüfung verlangt den Anteil bei jeder solchen Spielweise). Über
-- ezTalent greift dieser Rückfall darum nur noch bei älteren Daten oder Verteilungen ohne goals (Parts.PetShare).
Value.PET_SHARE = { HUNTER = 0.3, WARLOCK = 0.1 }
Value.PET_MAX = 0.9             -- höchstens so viel des Schadens macht der Begleiter (gemessen ist sonst alles möglich)
Value.ABILITY_SHARE = 0.3       -- Anteil von Fähigkeiten einer Gruppe am Schaden (Krit-Talente nur für Fähigkeiten)
-- Rückfall, wenn ezCore.WeaponSkill keine Fehlchance rechnet (Annahme HIT_CAP): Blizzards Werte gegen einen Gegner gleicher
-- Stufe aus ezCore (wie das Werkzeug, M.MECH; vorher hier eine Kopie). spellMin: Untergrenze der Fehlchance der Zauber –
-- 0 laut Blizzards Text im Charakterfenster („To never miss … 4.00% Spells“ bzw. „17.00%“ gegen Raid-Bosse,
-- CR_*_HIT_CAP_TOOLTIP, GlobalStrings 1.60.1.71309): Zaubertreffer zählt bis zur ganzen Fehlchance. Bis 05.12.2026 stand
-- hier ohne Quelle 1 (Classics „1 % verfehlt immer“; P3-ezGear-09)
Value.MISS = { phys = WS.MISS_MELEE[0], spell = WS.MISS_SPELL[0], spellMin = 0 }
-- Zeile „bis geübt …“ beim Waffenvergleich erst ab so vielen Prozentpunkten mehr Fehlchance (Paket 11; ein Rückstand
-- von wenigen Punkten beim Leveln ist normal und kostet unter 0,5)
Value.SKILL_NOTE_MIN = 1
Value.APM = Model.AP_PER_DPS    -- Rückfall für ATTACK_POWER_MAGIC_NUMBER (Angriffskraft je Schaden pro Sekunde)
Value.MANA_PER_INT = Model.MANA_PER_INT   -- Rückfall für MANA_PER_INTELLECT
-- Blockwert je Stärke: Blizzards Forever-Wert 1/20 aus ezCore (Core.Model.BV_PER_STR; P3-ezGear-02 vom 05.12.2026, bis
-- dahin Rückfall für die Globale BLOCK_PER_STRENGTH, auf Forever ein Rest aus Retail mit 0,5) – Weiterleitung
Value.BV_PER_STR = Model.BV_PER_STR
-- Rückfälle je Klasse (wie ezTalents Modell); ohne Eintrag gilt Model.DEFAULT – gelesen über Core.Model.Rate
Value.AP_PER_STR = Model.AP_PER_STR       -- sonst 1
Value.AP_PER_AGI = Model.AP_PER_AGI       -- sonst 0
Value.CRIT_PER_AGI = Model.CRIT_PER_AGI   -- sonst 1/20
Value.CRIT_PER_INT = Model.CRIT_PER_INT   -- sonst 1/60
-- Klassen mit Mana: Weiterleitung auf ezCores Menge aus den Client-Tabellen (Core.ClientData.MANA_CLASSES,
-- ChrClasses.DisplayPower; P3-ezGear-10 vom 05.12.2026 – vorher eine Handliste hier und eine in ezCore). Die Ausnahme für
-- den Druiden als Bär oder Katze bleibt in Value.WithMana: eine Regel der Gestalt, keine Tatsache je Klasse.
-- (ezGear verlangt ClientData.MANA_CLASSES über needs in Core.lua; mit einem älteren ezCore bleibt das Modul still)
Value.MANA_CLASSES = Core.ClientData and Core.ClientData.MANA_CLASSES or {}

local Level = ns.Level
local Parts = ns.Parts
local basis, stamp, lastTry = nil, 0, nil
local talentTries = 0           -- geplante Leseversuche wegen eines Talents ohne Text (Value.TALENT_TRIES)
local cached = {}               -- [Schlüssel der Lage] = Gewichte
local metaOf = setmetatable({}, { __mode = "k" })

-- Zahl oder nil: zuerst auf geheim geprüft (Leitlinie 6), dann kein NaN (eine Fassung: Parts.N)
local N = Parts.N
local function Round(v, d) local m = 10 ^ (d or 4) return math.floor(v * m + 0.5) / m end

-- Anteil der Schildhand-Waffe am Schaden: halber Schaden (Value.OFFHAND), mehr mit Talenten auf ihren Schaden (Paket 5 des
-- Plans „Eine Zielverteilung, jede Wirkungsart“, 02.12.2026: „Beidhändigkeit“ +25 % → 0,625; ctx.offhandPct bzw.
-- meta.offhandPct), höchstens 1. Für Angriffskraft und Schaden je Schlag (Parts.Melee) und den Paarwert (Score.lua).
function Value.OffhandFactor(pct)
    return math.min(1, Value.OFFHAND * (1 + math.max(0, N(pct) or 0) / 100))
end

--[[
    Hauptzauber einer Art ("damage" | "heal") – daraus rechnet ezGear den Wert von Zaubermacht, Heilung und Zauberschaden
    je Schule (Parts.PowerShare). Seit 14.12.2026 (Prüfung aller Module vom 05.12.2026, P3-ezCore-16; Entscheidung des
    Nutzers vom 14.12.2026 „Aus der Rotation (Empfohlen)“ – vorher die drei gelernten Zauber mit dem meisten Schaden je
    Wurf und Sekunde: Omen der Verdammnis, Verzweifeltes Gebet oder Wucherwurzeln standen vor Schattenblitz, Großer
    Heilung bzw. Zorn, Feuerzauberschaden zählte beim Hexenmeister 0):
      1. die Zauber der Rotation zur gewählten Talentvorlage (Value.Rotations: ezTalents Zielverteilung →
         Core.RotationBuilds → ezCore.API("ezCombat")), soweit gelernt (höchster Rang);
      2. seit 15.12.2026 (Entscheidung des Nutzers vom 14.12.2026 „Ja (Empfohlen)“) sonst – ohne ezTalent, ohne Rotation
         zur Vorlage oder wenn sie keinen gelernten Zauber dieser Art nennt – die in ezCombat gewählte Rotation („Nach
         Talentbaum“ oder die des Spielers; ezCombats SelectedRotation), wenn sie eine andere ist;
      3. sonst – ohne ezCombat, oder keine Rotation nennt einen gelernten Zauber dieser Art – die gelernten Zauber, davon
         die Value.SPELLS stärksten (Rückfall).
    Je Zauber zählt die Dauerrate (ezCore SpellValue.Of: Menge ÷ Zyklus aus Zauberzeit, Abklingzeit und Dauer der
    Wirkung über Zeit – oder, wenn das mehr bringt, der Sofortteil je Zauberzeit bzw. Abklingzeit), nicht der Wert je
    Wurf. Körperliche Fähigkeiten (Grund "physical") und bedingte Zauber (SpellValue.Conditional: unter einer Lebensgrenze
    des Ziels, nur gegen manche Wesenarten, Kontrolle) zählen nicht; Zauber nur auf dich selbst oder als Fläche (Grund
    "self") und Heilung, die nicht auf dich geht (Grund "notself", seit 15.12.2026), nur, wenn die Rotation sie nennt
    (Weihe im Schutz, nie aus den gelernten). Von einer Ausschlussgruppe (SpellValue.Family: „nur ein Omen je Ziel“)
    nur der stärkste.
    → Liste { { id, sp, time (Zyklus), cast (Zauberzeit), dps (Dauerrate), school (Maske), name, part } } nach
    Dauerrate, Herkunft { source = "rotation" | "learned", key, name (Name der Rotation), selected (die Rotation ist
    ezCombats gewählte, nicht die zur Talentvorlage), missed (es gibt eine Rotation, sie nennt aber keinen gelernten Zauber
    dieser Art), also (Name einer zweiten solchen Rotation), dropped = { { id, name, why } } }
]]
Value.ROTATION_SECTIONS = { opener = true, combat = true, cooldown = true }
-- Gründe aus SpellValue.Conditional, die eine Rotation aufheben kann (sie nennt den Zauber ausdrücklich)
Value.ROTATION_ALLOWS = { self = true, notself = true }

-- Zauber einer Rotation (Schlüssel) über ezCombats Schnittstelle → { Zauber-ID … } (Reihenfolge der Rotation, ohne
-- Doppelte) | nil. Schritte der Abschnitte Eröffnung, Im Kampf und Abklingzeiten, die eingeschaltet und nicht wahlweise
-- sind (Vorbereitung, Fläche und „Situativ“ sind keine Dauerrotation).
local function RotationIds(api, key, class)
    local okS, sections = Core.Try("ezCombat", "Sections (ezGear)", api.Sections, key, class)
    if not (okS and type(sections) == "table") then return nil end
    local ids, seen = {}, {}
    for _, section in ipairs(sections) do
        if type(section) == "table" and Value.ROTATION_SECTIONS[section.key] then
            for _, step in ipairs(type(section.steps) == "table" and section.steps or {}) do
                local id = type(step) == "table" and N(step.id) or nil
                if id and step.enabled ~= false and not step.optional and not seen[id] then
                    seen[id] = true
                    ids[#ids + 1] = id
                end
            end
        end
    end
    return #ids > 0 and ids or nil
end

-- Rotationen, aus denen die Hauptzauber kommen können, in dieser Reihenfolge → { { ids = { Zauber-ID … }, info = { key,
-- name, build (Talentvorlage) | selected = true } } … } – leer ohne ezCombat oder wenn es keine Rotation nennt. Erst die
-- Rotation zur gewählten Talentvorlage (ezTalent: zuerst die Zielverteilung, sonst die Vorlage mit seinen Werten), dann
-- ezCombats gewählte (SelectedRotation), wenn sie eine andere ist. Kopien über ezCombats Schnittstelle.
function Value.Rotations()
    local api = Core.API and Core.API("ezCombat")
    if type(api) ~= "table" or type(api.Sections) ~= "function" then return {} end
    local class = ns.playerClass
    local list, have = {}, {}
    local function Add(summary, extra)
        if type(summary) ~= "table" or type(summary.key) ~= "string" or have[summary.key] then return end
        have[summary.key] = true
        local ids = RotationIds(api, summary.key, class)
        if not ids then return end
        local name = summary.name
        if Core.IsSecret(name) or type(name) ~= "string" then name = summary.key end
        local info = { key = summary.key, name = name }
        for k, v in pairs(extra) do info[k] = v end
        list[#list + 1] = { ids = ids, info = info }
    end
    local talent = ns.Weights and ns.Weights.Talent and ns.Weights.Talent() or nil
    if type(talent) == "table" and type(api.RotationForBuild) == "function" then
        -- false statt nil: ohne Vorauswahl der Zielverteilung (eigene Verteilung, targetKey nil) hörte ipairs vor der
        -- Vorlage auf, die Rotation zur Vorlage wurde nie gefragt (so bis 14.12.2026 in Value.RotationSpells)
        for _, key in ipairs({ talent.targetKey or false, talent.key or false }) do
            if type(key) == "string" then
                local ok, found = Core.Try("ezCombat", "RotationForBuild (ezGear)", api.RotationForBuild, key, class)
                if ok and type(found) == "table" and type(found.key) == "string" then
                    Add(found, { build = key })
                    break
                end
            end
        end
    end
    if type(api.SelectedRotation) == "function" then
        local ok, found = Core.Try("ezCombat", "SelectedRotation (ezGear)", api.SelectedRotation)
        if ok then Add(found, { selected = true }) end
    end
    return list
end

-- Zauber der ersten Rotation aus Value.Rotations (zur Talentvorlage, sonst ezCombats gewählte) → { Zauber-ID … }, { key,
-- name, build | selected } | nil – Kurzform für Leser, die nur eine Rotation brauchen.
function Value.RotationSpells()
    local first = Value.Rotations()[1]
    if not first then return nil end
    return first.ids, first.info
end

-- Zeile eines Zaubers für die Hauptzauber oder nil, Grund ("kind" andere Art, "unknown" nicht lesbar, "physical"
-- körperliche Fähigkeit, "execute" | "health" | "creature" | "cc" | "self" | "notself" bedingt). fromRotation: Zauber nur
-- auf dich bzw. als Fläche und Heilung nicht auf dich zählen (die Rotation nennt sie; Value.ROTATION_ALLOWS). Körperlicher
-- Schaden (Schulmaske 1: Wilder Biss, Prankenhieb, Ausweiden, Blutdurst …) zieht nichts aus Zaubermacht, auch wenn die
-- Client-Tabelle ihm den Koeffizienten 1 gibt (Review vom 14.12.2026); er zählt über Value.ABILITY_SHARE. Zaubermacht je
-- Zyklus passend zur Dauerrate: zählt nur der Sofortteil (SpellValue.Of, part "direct": Feuerball immer wieder), dann nur
-- dessen Koeffizient.
Value.SPELL_DROP = { execute = true, health = true, creature = true, cc = true, self = true, notself = true, physical = true }
local function SpellRow(id, kind, name, fromRotation)
    local V = Core.SpellValue
    local coef = V.Coef(id)
    -- körperlich zuerst: seit 15.12.2026 (P3-ezCore-55) liefert ezCore dort Zaubermacht-Faktor 0, der Grund bleibt „physical“
    if coef and coef.kind == kind and kind == "damage" and N(coef.school) == Core.Schools.PHYSICAL.bit then
        return nil, "physical"
    end
    if not (coef and coef.kind == kind and (coef.sp or 0) > 0) then return nil, "kind" end
    local why = V.Conditional and V.Conditional(id)
    if why and not (fromRotation and Value.ROTATION_ALLOWS[why]) then return nil, why end
    local row = V.Of(id)
    local rate = row and (N(row.rate) or N(row.dps))
    local cycle = row and (N(row.cycle) or N(row.time))
    if not (rate and rate > 0 and cycle and cycle > 0) then return nil, "unknown" end
    local sp = coef.sp
    if row.part == "direct" and N(coef.spDirect) then sp = coef.spDirect end
    if Core.IsSecret(name) or type(name) ~= "string" then name = Core.SpellName and Core.SpellName(id) or nil end
    if Core.IsSecret(name) or type(name) ~= "string" then name = nil end
    return { id = id, sp = sp, time = cycle, cast = N(row.time), dps = rate, school = N(coef.school), name = name,
        family = V.Family and V.Family(id) or nil, part = row.part }
end

-- je Ausschlussgruppe der stärkste (Liste schon nach Dauerrate sortiert); Verdrängte in dropped
local function OnePerFamily(list, dropped)
    local out, have = {}, {}
    for _, s in ipairs(list) do
        if s.family and have[s.family] then
            dropped[#dropped + 1] = { id = s.id, name = s.name, why = "family" }
        else
            if s.family then have[s.family] = true end
            out[#out + 1] = s
        end
    end
    return out
end

function Value.MainSpells(kind)
    local S, V = Core.Spells, Core.SpellValue
    local list, info = {}, { source = "learned", dropped = {} }
    if not (S and S.ForEachKnown and V and V.Coef and V.Of) then return list, info end
    local function ByRate(a, b)
        if a.dps ~= b.dps then return a.dps > b.dps end
        return a.id < b.id
    end
    -- 1. aus der Rotation der Talentvorlage, 2. aus ezCombats gewählter Rotation (Value.Rotations)
    local rotations, missed = Value.Rotations(), {}
    for _, rotation in ipairs(rotations) do
        local seen = {}
        for _, id in ipairs(rotation.ids) do
            local learned = S.Highest and S.Highest(id) or nil
            if learned and not seen[learned] then
                seen[learned] = true
                local row, why = SpellRow(learned, kind, nil, true)
                if row then
                    list[#list + 1] = row
                elseif Value.SPELL_DROP[why] then
                    info.dropped[#info.dropped + 1] = { id = learned, name = Core.SpellName and Core.SpellName(learned), why = why }
                end
            end
        end
        if #list > 0 then
            table.sort(list, ByRate)
            list = OnePerFamily(list, info.dropped)
            info.source, info.key, info.name = "rotation", rotation.info.key, rotation.info.name
            info.selected = rotation.info.selected or nil
            return list, info
        end
        info.dropped = {}
        missed[#missed + 1] = rotation.info
    end
    -- 3. Rückfall: alle gelernten Zauber dieser Art
    S.ForEachKnown(function(entry)
        local id = type(entry) == "table" and entry.maxID or nil
        if not id then return end
        local row, why = SpellRow(id, kind, entry.name)
        if row then
            list[#list + 1] = row
        elseif Value.SPELL_DROP[why] then
            info.dropped[#info.dropped + 1] = { id = id, name = entry.name, why = why }
        end
    end)
    table.sort(list, ByRate)
    list = OnePerFamily(list, info.dropped)
    for i = #list, Value.SPELLS + 1, -1 do list[i] = nil end
    if missed[1] then
        info.key, info.name, info.missed = missed[1].key, missed[1].name, true
        info.also = missed[2] and missed[2].name or nil
    end
    return list, info
end

--[[
    Value.Partials(snap, ctx): je Schlüssel die Änderung in Prozent je +1 – die Rechnungen je Bereich in Parts.lua.
    ctx = { level, attacker (Stufe des Gegners), class, profile, style (Spielweise laut ezTalent), content (Zweck laut
            ezTalent: Antwort „Wofür?“, sonst der Verteilung; Value.ContentOf), armorMul (Rüstung der
            Gegenstände zählt so vielfach: Bär, Talente), critPhys, critSpell, critHeal (Talent-Faktor auf den Bonus
            kritischer Treffer, 1 ohne), mul = { str, agi, sta, int, spi } (Talente, Volk und Gestalt auf Werte, ein Punkt
            vom Gegenstand zählt so vielfach), conv = { { from, to, pct } } (Umrechnungen gelernter Talente,
            Value.Learned), apPct, rapPct (Prozent auf Angriffskraft), healthPct, manaPct (Prozent auf Gesundheit bzw.
            Mana, nur wenn der Client keinen Modifikator liefert), combatRegen (Troll), petShare, petStyle, petRace,
            formTimes (Faktor der Gestalt laut Level.FormTimes, ungemessen), manaUser, solo; seit Paket 5 (02.12.2026,
            Value.EFFECTS) blockValuePct, expertisePct, offhandPct, castRegen, damageReduction, spellDamageReduction,
            avoidSpell (Prozent aus Talenten und Volk), armorPenPct, armorPenFlat, talentUnrated (Talente ohne Bewertung
            mit Grund); seit dem 19.12.2026 (F2-4c) armorPct (Rüstung in Prozent aus Talenten und Volk) und
            armorMeasured (armorMul ist gemessen und enthält das Prozent schon; sonst rechnet Parts.ArmorTimes es dazu –
            Annahme ARMOR_TALENT) }
    Ein Wert, dessen Formel gilt, aber gerade nichts bringt (Treffer über der Obergrenze), steht mit 0 da – er kommt dann
    nicht über die Brücke; den Grund nennt zero.
]]
function Value.Partials(snap, ctx)
    local env = Parts.Env(snap, ctx)
    for _, name in ipairs(Parts.ORDER) do Parts[name](env) end
    Parts.Talents(env)
    Parts.Pet(env)
    return env.p, env.has, env.assumed, env.zero, env
end

-- Schlüssel, die Value.Partials kennt (alle anderen kommen über die Brücke oder stehen unter „Nicht bewertet“)
Value.KEYS = { STAMINA = true, ARMOR = true, DODGE = true, PARRY = true, BLOCK = true, BLOCKVALUE = true, DEFENSE = true,
    AP = true, RAP = true, STRENGTH = true, AGILITY = true, CRIT = true, HIT = true, HASTE = true, MELEEDPS = true,
    RANGEDDPS = true, SPELL = true, HEAL = true, SPELLCRIT = true, SPELLHIT = true, INTELLECT = true, SPIRIT = true, MP5 = true,
    -- Paket 8
    HEALTH = true, MANA = true, BONUSARMOR = true, MELEEAP = true, FERALAP = true, EXPERTISE = true, PHYSDMG = true,
    HP5 = true, SPELLPEN = true, ALLRES = true, HOLYRES = true,
    -- Paket 10: Schaden und Heilung ausgelöster Effekte, Waffenart-Talente (nur aus Score.Extras, nie auf Gegenständen)
    PROCDPS = true, PROCHPS = true, WEAPONMH = true, WEAPONOH = true, WEAPONRANGED = true,
    -- Paket 11: Waffenfertigkeit je Hand in Prozentpunkten Fehlchance (nur aus Score.Extras, nie auf Gegenständen)
    SKILLMH = true, SKILLOH = true, SKILLRANGED = true,
    -- Paket 5 des Plans „Eine Zielverteilung, jede Wirkungsart“ (02.12.2026): Werte aus Anlegen- und Benutzen-Zaubern
    -- (ezCore ItemEffects.ITEM_KEYS, SCHOOL_KEYS, PERCENT_KEYS; Formeln in Parts.lua)
    IGNOREARMOR = true, TAKENFLAT = true, SPELLTAKENFLAT = true, CASTREGEN = true, ATTACKSPEED = true, RANGEDSPEED = true,
    SPELLHASTE = true, DAMAGEREDUCTION = true, SPELLREDUCTION = true }
for _, list in ipairs({ Parts.SCHOOL_SPELL, Parts.SCHOOL_PEN }) do
    for key in pairs(list) do Value.KEYS[key] = true end
end
for _, key in pairs(Parts.RESIST) do Value.KEYS[key] = true end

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
    Leveln ohne Antwort auf „Wofür?“ (16.12.2026; Spieltest Schutz-Paladin Stufe 26 allein, eine Axt mit „Nahkampfschaden
    +10 %, Gesundheit −3 %“ stand bei „± 0 %“): ezTalents Zielverteilung „Schutz (berechnet)“ trägt den Zweck Raid, ezGear
    rechnete darum auch allein auf Stufe 26 mit der Gewichtung für Gruppen. Jetzt gilt unter Stufe 60 „Leveln“, solange
    „Wofür?“ offen ist und die Verteilung keinen Zweck für allein trägt – wie ezTalent selbst „Leveln“ vorschlägt
    (Advice.Suggest) und wie ohne ezTalent (Entscheidung des Nutzers vom 29.11.2026). Die Antwort geht vor; nur mit dem
    Schalter levelBelowTop – ab Werk an seit der Entscheidung des Nutzers vom 16.12.2026 („Ja, ab Werk an
    (Empfohlen)“); ist er aus, gilt Teil A4 vom 02.12.2026 („Wofür?“, sonst der Zweck der Zielverteilung) für alle
    Rollen wie bisher. ezTalent sagt contentAnswered (false: Zweck der
    Verteilung); ohne die Angabe (ältere Fassung, früher gemerkter Twink) bleibt es beim Zweck der Verteilung.
    Value.AssumesLeveling(talent, level) → true | false, Grund
      Grund (nur bei false, für den Prüfschritt „tragbar“): "answered" („Wofür?“ beantwortet), "unknown" (ältere Fassung
      ohne contentAnswered), "level" (Stufe 60 oder unbekannt), "solo" (Zweck der Verteilung für allein), "switch" (alles
      übrige passt, nur der Schalter ist aus – darum zuletzt geprüft); ohne Verteilung nil.
    Value.ContentFor(talent, level)      → Zweck, mit dem ezGear rechnet (wie Value.ContentOf), angenommen?
]]
function Value.AssumesLeveling(talent, level)
    if type(talent) ~= "table" then return false end
    if talent.contentAnswered ~= false then return false, talent.contentAnswered == true and "answered" or "unknown" end
    if (N(level) or Level.TOP) >= Level.TOP then return false, "level" end
    local content = Value.ContentOf(talent)
    if content and Value.SOLO_CONTENT[content] then return false, "solo" end
    if not (ns.S and ns.S.levelBelowTop == true) then return false, "switch" end
    return true
end

function Value.ContentFor(talent, level)
    if Value.AssumesLeveling(talent, level) then return "leveling", true end
    return Value.ContentOf(talent), false
end

-- Für welchen Zweck hat ezTalent die Prioritäten einer Verteilung gerechnet? → true (allein: Abweichung „Leveln“,
-- goals.solo, bzw. Spielstil solo), false (Spielstil Dungeon, Raid, PvP), nil (anderer Spielstil, etwa „mehr
-- Überleben“ – dann gelten sie, wie sie sind). Nur für den Tank gefragt (Value.Goals).
local function GoalsAlone(talent)
    if talent.goals.solo == true then return true end
    local style = talent.styleKey
    if type(style) == "string" and Value.ENEMY_LEVEL[style] then return Value.SOLO_CONTENT[style] == true end
    return nil
end

--[[
    Value.Goals(key, level, class, talent) → Prioritäten (flach), solo?, profil, angenommen?
      key = "TALENT" (ezTalent: talent.goals, sonst nach Rolle) oder "DEF:<Klasse>_<Rolle>"; PAWN: nil.
      solo: der Zweck laut ezTalent (talent.content: leveling, solo – Teil A4, 02.12.2026); ohne ihn wie bisher
      goals.solo bzw. styleKey "solo"; ohne diese Angaben gilt unter Stufe 60 „Leveln“ (Entscheidung des Nutzers vom
      29.11.2026); ohne Antwort „Wofür?“ unter Stufe 60 ebenso, wenn der Schalter levelBelowTop an ist
      (Value.AssumesLeveling, angenommen = true).
      Prioritäten des Tanks passen zum Zweck (16.12.2026, Entscheidung des Nutzers „Schaden voll zählen“ – sie betrifft
      nur den Tank: allein beim Leveln die Abweichung „Leveln“, in Instanzen und Gruppen das Tank-Profil): Hat ezTalent die
      Prioritäten einer Tank-Verteilung für den anderen Fall gerechnet (Grundverteilung Raid, aber „Leveln“;
      Leveln-Verteilung, aber „Wofür? Dungeon“), gelten für Gesundheit, erlittenen Schaden, Schaden und Mana die des Tanks
      aus demselben Rechenmodell (Weights.GOALS.tank, solo bzw. base); was die Zeile nicht führt, bleibt aus der
      Verteilung. Sonst blieben sie beim Bären, dessen Leveln-Verteilung der Grundverteilung gleicht und darum entfällt,
      auch beim Leveln bei Schaden 0,3. Andere Rollen behalten die Prioritäten ihrer Verteilung (Review vom 16.12.2026:
      sonst fiel bei Vergeltung und Verstärkung der Zauberschaden 0,5 weg, den die Zeile „melee“ nicht führt).
]]
function Value.Goals(key, level, class, talent)
    if type(key) ~= "string" or key:sub(1, 5) == "PAWN:" then return nil end
    local defKey = key:match("^DEF:(.+)$")
    local useTalent = key == "TALENT" and type(talent) == "table"
    local profile = Value.Profile(defKey, useTalent and talent or nil)
    if not profile then return nil end
    local solo
    -- Zweck aus der Antwort „Wofür?“ bzw. der Verteilung (nicht der Rückfall styleKey: der folgt unten wie bisher);
    -- ohne Antwort unter Stufe 60 „Leveln“
    local content = useTalent and type(talent.content) == "string" and Value.ENEMY_LEVEL[talent.content] and talent.content or nil
    local assumed = useTalent and Value.AssumesLeveling(talent, level) or false
    if assumed then content = "leveling" end
    local row = ns.Weights.GOALS[profile]
    if useTalent and type(talent.goals) == "table" then
        solo = talent.goals.solo == true or talent.styleKey == "solo"
        if not solo and talent.styleKey == nil and talent.goals.solo == nil then solo = (level or 60) < Level.TOP end
        if content then solo = Value.SOLO_CONTENT[content] == true end
        local g = Flat(talent.goals)
        if next(g) then
            -- nur der Tank, nur die Schlüssel der Zeile (Kommentar oben)
            local alone
            if profile == "tank" and row then alone = GoalsAlone(talent) end
            if alone ~= nil and alone ~= solo then
                for k, v in pairs(Flat(solo and row.solo or row.base)) do g[k] = v end
            end
            return Value.WithMana(g, class, profile), solo, profile, assumed
        end
    end
    if useTalent and talent.styleKey ~= nil then solo = talent.styleKey == "solo" end
    if content then solo = Value.SOLO_CONTENT[content] == true end
    if solo == nil then solo = (level or 60) < Level.TOP end
    if not row then return nil end
    return Value.WithMana(Flat(solo and row.solo or row.base), class, profile), solo, profile, assumed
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

-- Passt eine Waffe zu einer Waffenart aus einem Talenttext? Weiterleitung auf ezCore EffectText.WeaponFits (seit
-- 30.11.2026 dort, damit ezTalent dieselbe Regel nimmt); facts: Item-Wissen (classID, subClassID); hand: "mh" | "oh" | "ranged"
function Value.WeaponFits(weapons, facts, hand)
    local E = Core.EffectText
    if not (E and type(E.WeaponFits) == "function") then return false end
    return E.WeaponFits(weapons, facts, hand)
end

-- Wertet ezGear ein Waffenart-Talent für diese Hand aus? Schaden mit der Waffe nur in Prozent (ein fester „+X Schaden mit
-- …“ ist kein Prozentpunkt), Chancen (Value.CHANCE) für Waffenhand und Fernkampf; alles andere steht beim Tausch unter
-- „Nicht bewertet“ (Score.Extras; Review Paket 10)
function Value.WeaponRated(e, hand)
    if type(e) ~= "table" then return false end
    if e.key == "weaponDamage" then return e.percent and true or false end
    local keys = Core.ItemEffects and Core.ItemEffects.CHANCE_KEYS or {}
    return keys[e.key] ~= nil and hand ~= "oh"
end

-- Summe der Werte gelernter Waffenart-Talente mit Schlüssel key, die für diese Waffe in dieser Hand gelten und
-- ausgewertet werden (Value.WeaponRated) → Zahl
function Value.WeaponPct(talents, facts, hand, key)
    local sum = 0
    for _, e in ipairs(type(talents) == "table" and talents or {}) do
        local v = type(e) == "table" and e.key == key and N(e.value)
        if v and Value.WeaponRated(e, hand) and Value.WeaponFits(e.weapons, facts, hand) then sum = sum + v end
    end
    return sum
end

-- Waffenplätze je Hand (Paket 10)
Value.WEAPON_SLOTS = { mh = 16, oh = 17, ranged = 18 }

-- Gilt ein gelernter Eintrag mit Bedingung gerade? Gestalt: eine der genannten ist an (ezCore EffectText.FormsActive);
-- Waffenart: nicht hier – sie zählt beim Waffenvergleich (Paket 10: ctx.weaponTalents, Value.WeaponPct, Score.Extras);
-- Bedingung ohne erkannte Gestalt: nicht
function Value.Applies(e)
    if type(e) ~= "table" or e.weapons ~= nil then return false end
    if type(e.forms) == "table" and #e.forms > 0 then
        local E = Core.EffectText
        return E and type(E.FormsActive) == "function" and E.FormsActive(e.forms) or false
    end
    return not e.condition
end

-- Namen der Zauber eines Eintrags (targets, sonst target), klein geschrieben
local function TargetNames(e)
    local list = {}
    for _, n in ipairs(type(e.targets) == "table" and e.targets or {}) do
        if type(n) == "string" and not Core.IsSecret(n) then list[#list + 1] = n:lower() end
    end
    if #list == 0 and type(e.target) == "string" and not Core.IsSecret(e.target) then list[1] = e.target:lower() end
    return list
end

-- Anteil der Hauptzauber mit diesen Namen am Schaden bzw. an der Heilung → Anteil, Art ("spell" | "heal") | nil
local function NamedShare(names, damage, heals)
    for _, pair in ipairs({ { damage, "spell" }, { heals, "heal" } }) do
        local total, part = 0, 0
        for _, s in ipairs(pair[1]) do
            total = total + s.dps
            local low = type(s.name) == "string" and s.name:lower() or nil
            for _, n in ipairs(names) do
                if low == n then part = part + s.dps end
            end
        end
        if part > 0 and total > 0 then return part / total, pair[2] end
    end
    return nil
end

--[[
    Value.CritFactors(list, ctx) → critPhys, critSpell, critHeal | nil (kein Eintrag gilt): Faktoren auf den Bonus
    kritischer Treffer aus dem Krit-Schaden gelernter Talente (ezTalent LearnedEffects().critDamage, Paket 6; Wert in
    Prozent des Bonus). Ein Eintrag zählt nach seinem Anteil:
      ohne Bezug           ganz (kind "any": für alle drei Arten)
      Schule (Maske)       Anteil der Hauptzauber dieser Schule am Schaden bzw. – bei kind "heal" – an der Heilung
      Gruppe               "healingSpells": ganz für Heilung; "tree" (Zauber eines Talentbaums, etwa Zerstörung): ganz,
                           solange die Zuordnung Zauber → Baum fehlt (Annahme TREE; wer das Talent hat, wirkt meist
                           diesen Baum); "meleeAbilities", "instant", "periodic": Value.ABILITY_SHARE (Annahme ABILITY)
      Zauber (targets)     Anteil dieses Hauptzaubers; kind "any" ergibt sich aus dem Zauber (Schaden bzw. Heilung).
                           Kein Hauptzauber: körperliche Fähigkeit mit Value.ABILITY_SHARE, ein Zauber zählt nicht
    Einträge mit Gestalt zählen nur in Gestalt, mit Waffenart erst mit Paket 10 (Value.Applies). ctx (frei): bekommt
    assumeAbility = true bzw. assumeTree = true, wenn die Annahme ABILITY bzw. TREE gilt.
]]
function Value.CritFactors(list, ctx)
    local add, found = { phys = 0, spell = 0, heal = 0 }, false
    local damage, heals
    for _, e in ipairs(type(list) == "table" and list or {}) do
        local v = type(e) == "table" and N(e.value) or nil
        if v and v > 0 and Value.Applies(e) then
            damage = damage or Value.MainSpells("damage")
            heals = heals or Value.MainSpells("heal")
            local kind, share = e.kind, 1
            local names = TargetNames(e)
            if N(e.school) then
                local heal = kind == "heal"
                share = Parts.SchoolShare(heal and heals or damage, e.school)
                if not heal and kind ~= "phys" then kind = "spell" end
            elseif e.category == "healingSpells" then
                kind = "heal"
            elseif e.category == "tree" then
                if ctx then ctx.assumeTree = true end
                if kind == "any" then kind = "spell" end
            elseif e.category ~= nil then
                share = Value.ABILITY_SHARE
                if ctx then ctx.assumeAbility = true end
                if kind == "any" then kind = e.category == "meleeAbilities" and "phys" or "spell" end
            elseif #names > 0 then
                local s, k = NamedShare(names, damage, heals)
                if s then
                    share = s
                    if kind == "any" then kind = k end
                elseif kind == "phys" or kind == "any" then
                    share, kind = Value.ABILITY_SHARE, "phys"
                    if ctx then ctx.assumeAbility = true end
                else
                    share = 0
                end
            end
            if kind == "any" then
                for k in pairs(add) do add[k] = add[k] + share * v / 100 end
            elseif add[kind] then
                add[kind] = add[kind] + share * v / 100
            end
            found = true
        end
    end
    if not found then return nil end
    return 1 + add.phys, 1 + add.spell, 1 + add.heal
end

-- Lage für die Teilwerte: Stufe, Klasse, Gegner, Rüstungs-Vielfaches, Talent-Faktoren, Volk, Begleiter, Mana, Leveln
function Value.Context(key, talent)
    local level = Level.Player()
    local class = ns.playerClass
    local _, solo, profile = Value.Goals(key, level, class, talent)
    local form = Level.FormTimes()
    local ctx = { level = level, attacker = level, class = class, solo = solo, profile = profile, mul = {},
        critPhys = 1, critSpell = 1, armorMul = form, formTimes = form }
    -- Mana immer rechnen, wo die Klasse Mana hat: ob es zählt, sagen die Prioritäten (Value.WithMana)
    ctx.manaUser = Value.MANA_CLASSES[class or ""] == true
    local useTalent = type(talent) == "table" and key == "TALENT"
    -- Gegnerstufe nach Zweck (Value.ENEMY_LEVEL über Value.ContentFor: content, sonst styleKey, ohne Antwort „Wofür?“
    -- unter Stufe 60 Leveln; ohne ezTalent die eigene Stufe) und Begleiter der Spielweise
    if useTalent then
        local style = type(talent.styleKey) == "string" and talent.styleKey or nil
        local content = Value.ContentFor(talent, level)
        ctx.style, ctx.content = style, content
        local up = content and Value.ENEMY_LEVEL[content]
        if level and up then ctx.attacker, ctx.enemyStyle = level + up, content end
        if type(talent.pet) == "string" then ctx.petStyle = talent.pet end
    end
    -- Talente laut ezTalent (computed.gear.goals): Faktoren auf kritischen Schaden und auf Werte (1,1 = +10 %)
    local g = useTalent and type(talent.goals) == "table" and talent.goals or nil
    if g then
        if type(g.crit) == "table" then
            ctx.critPhys, ctx.critSpell, ctx.critHeal = N(g.crit.phys) or 1, N(g.crit.spell) or 1, N(g.crit.heal)
        end
        if type(g.stat) == "table" then
            -- nur glaubhafte Faktoren (0,5 bis 2): ein Prozentwert (10 statt 1,1) verzehnfachte sonst den Wert
            for _, short in pairs(Value.PRIMARY) do
                local m = N(g.stat[short])
                if m and m >= 0.5 and m <= 2 then ctx.mul[short] = m end
            end
        end
        local share = N(g.petShare)
        if share and share >= 0 and share < 1 then ctx.petShare = share end
    end
    -- Prozente außer auf die fünf Werte (Gesundheit, Mana, Angriffskraft …) und auf die Werte aus Gestalt und Volk, feste
    -- Werte; je Schlüssel die Namen der Talente bzw. Volkszauber (für „Talente und Volk nicht bewertet“, Paket 5) und ob
    -- das Volk beiträgt (fromRace)
    local pct, extra, flat = {}, {}, {}
    local src, fromRace = { pct = {}, flat = {} }, { pct = {}, flat = {} }
    local unrated = {}
    local function Source(kind, k, names, race)
        local list = src[kind][k] or {}
        src[kind][k] = list
        if race then fromRace[kind][k] = true end
        for _, n in ipairs(type(names) == "table" and names or {}) do
            if not Core.IsSecret(n) and type(n) == "string" then
                local dup = false
                for _, m in ipairs(list) do dup = dup or m == n end
                if not dup then list[#list + 1] = n end
            end
        end
    end
    local function AddPct(k, v, names, race)
        v = N(v)
        if type(k) ~= "string" or not v then return end
        local short = Value.TEXT_SHORT[k]
        if short then
            extra[short] = (extra[short] or 0) + v
        else
            pct[k] = (pct[k] or 0) + v
            Source("pct", k, names, race)
        end
    end
    local function AddFlat(k, v, names, race)
        v = N(v)
        if type(k) ~= "string" or not v then return end
        flat[k] = (flat[k] or 0) + v
        Source("flat", k, names, race)
    end
    -- gelernte Talente (Value.Learned) gehen vor: was du hast, nicht was die nächste Verteilung hätte – für jede Wahl
    -- der Gewichtung außer Pawn (dort rechnet Value nicht)
    local learned = Value.Learned()
    if learned then
        local mul = {}
        for _, short in pairs(Value.PRIMARY) do
            local p = type(learned.stat) == "table" and N(learned.stat[short]) or nil
            local m = p and 1 + p / 100
            if m and m >= 0.5 and m <= 2 then mul[short] = m end
        end
        local unread = N(learned.unread) or 0
        -- ein gelerntes Talent ohne Text: für Werte, die kein lesbares Talent nennt, gilt die Verteilung weiter
        if unread > 0 then
            for short, m in pairs(ctx.mul) do
                if mul[short] == nil then mul[short] = m end
            end
        end
        ctx.mul = mul
        ctx.conv = {}
        for _, c in ipairs(type(learned.conv) == "table" and learned.conv or {}) do
            if type(c) == "table" and Value.CONV_KEY[c.from or ""] and N(c.pct) then
                ctx.conv[#ctx.conv + 1] = { from = c.from, to = c.to, pct = c.pct }
            end
        end
        ctx.unread = unread
        ctx.talents = {}
        for _, name in ipairs(type(learned.names) == "table" and learned.names or {}) do
            if not Core.IsSecret(name) and type(name) == "string" then ctx.talents[#ctx.talents + 1] = name end
        end
        -- Paket 6: allgemeine Prozente (Gesundheit, Mana, Angriffskraft …), Prozente in der aktiven Gestalt, Krit-Schaden
        -- Namen je Schlüssel laut ezTalent (from.pct, from.flat; Paket 5)
        local from = type(learned.from) == "table" and learned.from or {}
        local fromPct = type(from.pct) == "table" and from.pct or {}
        local fromFlat = type(from.flat) == "table" and from.flat or {}
        for k, v in pairs(type(learned.pct) == "table" and learned.pct or {}) do AddPct(k, v, fromPct[k]) end
        for _, c in ipairs(type(learned.conditional) == "table" and learned.conditional or {}) do
            if type(c) == "table" and c.percent and Value.Applies(c) then AddPct(c.key, c.value, { c.name }) end
        end
        -- feste Werte (Paket 5; vorher nie gelesen): nur, was Value.EFFECTS mit flat rechnet oder begründet
        for k, v in pairs(type(learned.flat) == "table" and learned.flat or {}) do AddFlat(k, v, fromFlat[k]) end
        -- Talentteile nur für einzelne Zauber oder Schulen (learned.targeted): ezGear rechnet je Wert für alle Zauber –
        -- „nicht bewertet“ mit Grund statt still (Paket 5). Seit Paket S5 (Fund F6) als Talent-Art „targeted“ von ezCore
        -- (Text TALENT_KIND_targeted, wie die Arten laut Client-Tabelle unten): ein Grund, ein Text
        local seenTarget = {}
        for _, t in ipairs(type(learned.targeted) == "table" and learned.targeted or {}) do
            local name = type(t) == "table" and t.name or nil
            if not Core.IsSecret(name) and type(name) == "string" and not seenTarget[name] then
                seenTarget[name] = true
                unrated[#unrated + 1] = { names = { name }, reason = "KIND", kind = "targeted" }
            end
        end
        -- Paket 6: Talente mit Wirkung ohne Wert laut Client-Tabelle (ezTalent learned.unrated: nur im Text, Auslöser, kein
        -- Wert) mit ihrer Art als Grund (Text TALENT_KIND_<Art> von ezCore), und die Talente, deren Werte ezTalent laut
        -- Client-Tabelle nimmt, weil der Text sie nicht nennt (learned.fromTable; Leitlinie 11: die Quelle steht dabei)
        local seenKind = {}
        for _, u in ipairs(type(learned.unrated) == "table" and learned.unrated or {}) do
            local name = type(u) == "table" and u.name or nil
            local kind = type(u) == "table" and u.kind or nil
            if not Core.IsSecret(name) and type(name) == "string" and type(kind) == "string"
                and not seenKind[name .. ":" .. kind] then
                seenKind[name .. ":" .. kind] = true
                unrated[#unrated + 1] = { names = { name }, reason = "KIND", kind = kind }
            end
        end
        local fromTable, seenTable = {}, {}
        for _, t in ipairs(type(learned.fromTable) == "table" and learned.fromTable or {}) do
            local name = type(t) == "table" and t.name or nil
            if not Core.IsSecret(name) and type(name) == "string" and not seenTable[name] then
                seenTable[name] = true
                fromTable[#fromTable + 1] = name
            end
        end
        table.sort(fromTable)
        ctx.fromTable = #fromTable > 0 and fromTable or nil
        -- Waffenart-Talente (Paket 10): Schaden bzw. Werte nur mit einer Waffenart; was davon mit den angelegten Waffen
        -- schon gilt (ctx.weaponPct), braucht Parts.Items für den Teilwert, der Rest zählt beim Waffenvergleich
        ctx.weaponTalents = {}
        for _, c in ipairs(type(learned.conditional) == "table" and learned.conditional or {}) do
            if type(c) == "table" and type(c.weapons) == "table" and #c.weapons > 0 and N(c.value) then
                ctx.weaponTalents[#ctx.weaponTalents + 1] = { key = c.key, value = c.value, percent = c.percent,
                    weapons = c.weapons, name = type(c.name) == "string" and not Core.IsSecret(c.name) and c.name or nil }
            end
        end
        if #ctx.weaponTalents > 0 then
            ctx.weaponPct = {}
            for hand, slot in pairs(Value.WEAPON_SLOTS) do
                local link = ns.Plain(ns.Call(GetInventoryItemLink, "player", slot))
                local facts = type(link) == "string" and ns.Stats.Facts(link) or nil
                ctx.weaponPct[hand] = Value.WeaponPct(ctx.weaponTalents, facts, hand, "weaponDamage")
            end
        end
        if type(learned.critDamage) == "table" then
            local cp, cs, ch = Value.CritFactors(learned.critDamage, ctx)
            if cp then
                ctx.critPhys, ctx.critSpell, ctx.critHeal = cp, cs, ch
            elseif unread == 0 then
                ctx.critPhys, ctx.critSpell, ctx.critHeal = 1, 1, nil
            end
        end
    end
    -- Völker-Passiva (ezCore.RaceEffects, Client-Tabellen; ob der Charakter sie hat, sagt Core.KnowsSpell)
    local R = Core.RaceEffects
    local race = R and type(R.Player) == "function" and R.Player() or nil
    if type(race) == "table" then
        local names, seen = {}, {}
        local function Named(id)
            local name = not seen[id] and Core.SpellName and Core.SpellName(id) or nil
            if name then seen[id], names[#names + 1] = true, name end
        end
        -- Namen der Volkszauber hinter einem Wert (RaceEffects.Totals from, Paket 5)
        local rf = type(race.from) == "table" and race.from or {}
        local function SpellNames(kind, key)
            local out = {}
            local ids = type(rf[kind]) == "table" and rf[kind][key] or nil
            for _, id in ipairs(type(ids) == "table" and ids or {}) do
                local name = Core.SpellName and Core.SpellName(id) or nil
                if not Core.IsSecret(name) and type(name) == "string" then out[#out + 1] = name end
            end
            return out
        end
        for k, v in pairs(type(race.percent) == "table" and race.percent or {}) do
            AddPct(k, v, SpellNames("percent", k), true)
        end
        -- feste Werte und Wut bzw. Energie (power je Kraft) – vorher nie gelesen (Review Paket 5)
        for k, v in pairs(type(race.flat) == "table" and race.flat or {}) do AddFlat(k, v, SpellNames("flat", k), true) end
        for p, v in pairs(type(race.power) == "table" and race.power or {}) do
            AddPct("power", v, SpellNames("power", p), true)
        end
        for _, id in ipairs(type(race.spells) == "table" and race.spells or {}) do Named(id) end
        -- Wirkungen, die sich nicht als Wert lesen lassen (Schaden gegen Wesenarten, Zauber-Modifikatoren …): außer dem
        -- Begleiter der Orcs „nicht bewertet“ mit Grund EFFECT, je Zauber einmal
        local seenOther = {}
        for _, x in ipairs(type(race.other) == "table" and race.other or {}) do
            if type(x) == "table" and Value.PET_RACE_SPELLS[x.spell] and N(x.value) then
                ctx.petRace = 1 + x.value / 100
                Named(x.spell)
            elseif type(x) == "table" and x.spell and not seenOther[x.spell] and not Value.PET_RACE_SPELLS[x.spell] then
                seenOther[x.spell] = true
                local name = Core.SpellName and Core.SpellName(x.spell) or nil
                local valid = not Core.IsSecret(name) and type(name) == "string"
                unrated[#unrated + 1] = { names = valid and { name } or nil, reason = "EFFECT", race = true }
            end
        end
        ctx.race = #names > 0 and names or nil
    end
    for short, v in pairs(extra) do
        local m = (ctx.mul[short] or 1) * (1 + v / 100)
        if m >= 0.5 and m <= 2 then ctx.mul[short] = m end
    end
    -- jeder Wert nach Value.EFFECTS: Formeln in ctx-Feldern (Parts.lua), Gründe in ctx.talentUnrated – nichts still
    -- (Paket 5); Gesundheit, Mana und Angriffskraft wie bisher als ctx.healthPct, manaPct, apPct, rapPct
    local function Resolve(list, percent)
        local kind0 = percent and "pct" or "flat"
        for k, v in pairs(list) do
            local kind, arg = Value.EffectHandling(k, percent)
            if kind == "ctx" then
                ctx[arg] = (N(ctx[arg]) or 0) + v
            elseif kind == "unrated" then
                local names = src[kind0][k]
                unrated[#unrated + 1] = { names = names and #names > 0 and names or nil, reason = arg,
                    race = fromRace[kind0][k] or nil }
            end
        end
    end
    Resolve(pct, true)
    Resolve(flat, false)
    table.sort(unrated, function(a, b)
        local x, y = table.concat(a.names or {}, ","), table.concat(b.names or {}, ",")
        if x ~= y then return x < y end
        if a.reason ~= b.reason then return a.reason < b.reason end
        return tostring(a.kind or "") < tostring(b.kind or "")
    end)
    ctx.talentUnrated = #unrated > 0 and unrated or nil
    return ctx
end

-- Gelernte Talente laut ezTalent (Texte der bestätigten Ränge, ezTalent/Effects.lua) → { stat = { str = 10 … } (Prozent),
-- conv = { { from, to, pct, name } }, names, unread; seit Paket 6 pct, flat, targeted, conditional, critDamage, legacy –
-- jedes kann fehlen } | nil (ezTalent fehlt, der Baum ist noch nicht lesbar, Fehler)
function Value.Learned()
    local api = Core.API and Core.API("ezTalent")
    if type(api) ~= "table" or type(api.LearnedEffects) ~= "function" then return nil end
    local ok, learned = Core.Try("ezTalent", "LearnedEffects (ezGear)", api.LearnedEffects)
    if not ok or type(learned) ~= "table" then return nil end
    return learned
end

-- Rüstung der angelegten Teile laut Gegenstandswerten → Grundrüstung, Rüstung außerhalb des Faktors | nil (ein Teil noch
-- nicht gelesen). Paket 9: Bonusrüstung (BONUSARMOR) und Rüstung aus Verzauberungen (Knowledge.EnchantStats: ARMOR,
-- BONUSARMOR) vervielfacht die Gestalt nicht (Annahme BONUSARMOR bis zur Probe A18) – sie zählt im zweiten Wert und
-- nicht als Grundrüstung. Die Verzauberung steckt nicht in den Werten von Stats.Read (Knowledge baut sie ohne
-- Verzauberung und Sockel); dass UnitArmor sie samt Bonusrüstung im ersten Wert meldet, ist bis zur Probe A18 Annahme.
function Value.ItemArmor()
    local sum, extra = 0, 0
    local K = Core.Knowledge
    for _, slot in ipairs(ns.Score and ns.Score.WORN or {}) do
        local link = ns.Plain(ns.Call(GetInventoryItemLink, "player", slot))
        if type(link) == "string" then
            local stats = ns.Stats.Read(link)
            if type(stats) ~= "table" then return nil end
            sum = sum + (N(stats.ARMOR) or 0)
            extra = extra + (N(stats.BONUSARMOR) or 0)
            local enchant = K and type(K.EnchantStats) == "function" and K.EnchantStats(link, ns.Stats.EquipLoc(link)) or nil
            if type(enchant) == "table" then
                extra = extra + (N(enchant.ARMOR) or 0) + (N(enchant.BONUSARMOR) or 0)
            end
        end
    end
    return sum, extra
end

-- Gemessener Faktor der Rüstung der Gegenstände (Gestalt, Zähigkeit, Pelzpanzer …): UnitArmor ohne den Anteil der
-- Beweglichkeit durch die Rüstung der angelegten Teile → Zahl | nil (nicht messbar oder unglaubhaft)
-- conv (frei): Umrechnungen gelernter Talente – Rüstung aus einem Wert (Arkane Widerstandsfähigkeit) stammt nicht von
-- den Teilen und zählt nicht mit (Review 30.11.2026; meldet der Client sie nicht in „base“, fällt der Faktor unter die
-- Grenze, und es gilt die Gestalt)
-- Daten-Probe A18 vom 30.11.2026 (Paladin Stufe 22, Beweglichkeit 34): UnitArmor 70, 1385, 1385, 1315; die Teile tragen
-- 1317 = 1385 − 2 · 34. „base“ enthält die Teile auf Forever nicht, der Faktor fällt darum auf die Gestalt zurück. Der
-- zweite Wert enthielte sie, vermutlich aber auch Rüstungs-Buffs (Aura, Mal) – die zählten dann als Faktor der Teile.
-- Darum bleibt es bei „base“ (docs/ezgear-bewertung.md, Abschnitt 12.4).
function Value.ArmorTimes(snap, assumed, conv)
    local armor = type(snap.armor) == "table" and N(snap.armor.base) or nil
    local stat = type(snap.stat) == "table" and snap.stat or {}
    local agi = type(stat[2]) == "table" and N(stat[2].eff) or 0
    local fromStat = 0
    for _, c in ipairs(type(conv) == "table" and conv or {}) do
        local i = type(c) == "table" and c.to == "armor" and Value.STAT_INDEX[c.from or ""]
        local v, pct = i and type(stat[i]) == "table" and N(stat[i].eff), type(c) == "table" and N(c.pct)
        if v and pct then fromStat = fromStat + v * pct / 100 end
    end
    -- Bonusrüstung und Rüstung aus Verzauberungen gehen nicht durch den Faktor (Paket 9; vorher war er damit zu groß)
    local items, extra = Value.ItemArmor()
    if not (armor and items and items > 0) then return nil end
    local times = (armor - Value.ARMOR_PER_AGI * agi - fromStat - (N(extra) or 0)) / items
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

-- Kenngrößen der Kurven und Einheiten je Punkt gleich? Über einer Obergrenze bleiben die Teilwerte gleich, der Stand
-- (Treffer, Blockwert, Waffenkunde …) aber nicht – dann gilt eine neue Grundlage (Review Paket 9). Toleranz wie bei den
-- Teilwerten (Value.EPS), mindestens Value.CURVE_TOL: kleine Schwankungen werfen die Pfeile nicht um.
Value.CURVE_TOL = 0.05
local function NearValue(x, y)
    if type(x) ~= "number" or type(y) ~= "number" then return x == y end
    return math.abs(x - y) <= math.max(Value.CURVE_TOL, Value.EPS * math.max(math.abs(x), math.abs(y)))
end
local function SameFields(a, b)
    for k, v in pairs(a) do
        local o = b[k]
        if type(v) == "table" then
            if type(o) ~= "table" or #v ~= #o then return false end
            for i, e in ipairs(v) do
                local f = o[i]
                if type(e) ~= "table" or type(f) ~= "table" or not (SameFields(e, f) and SameFields(f, e)) then return false end
            end
        elseif not NearValue(v, o) then
            return false
        end
    end
    return true
end
-- flache Tabelle { [Name] = Zahl } (Auslöser je Sekunde, Paket 10)
local function SameFlat(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not NearValue(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end
-- curves[Größe][Bestandteil] = Kurve bzw. qper[Schlüssel][Größe] = Zahl
local function SameNested(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, row in pairs(a) do
        local other = b[k]
        if type(row) ~= "table" or type(other) ~= "table" then return false end
        for k2, v in pairs(row) do
            local o = other[k2]
            if type(v) == "table" then
                if type(o) ~= "table" or not (SameFields(v, o) and SameFields(o, v)) then return false end
            elseif not NearValue(v, o) then
                return false
            end
        end
        for k2 in pairs(other) do
            if row[k2] == nil then return false end
        end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

-- Felder der Grundlage, die Speicher und Meta mittragen (Paket 8): Gründe für 0, Gegnerstufe und Spielweise dazu, Namen
-- der Volkszauber, Anteil des Begleiters und seine Quelle, Faktoren auf den Krit-Bonus { phys, spell, heal }; dazu
-- (Paket 9) die Kurven der Größen und die Einheiten je Punkt (Parts.Curve, env.Per) für die genaue Wirkung. Eine
-- Grundlage ohne Kurven (gespeichert vor Paket 9) rechnet linear wie bisher.
-- Paket 10: Auslöser je Sekunde für Procs (env.events) und die gelernten Waffenart-Talente (ctx.weaponTalents).
-- Paket 5 (02.12.2026): Talente ohne Bewertung (ctx.talentUnrated) für die Umschalt-Zeile, Schaden der Schildhand-Waffe
-- (ctx.offhandPct) für den Paarwert.
-- P3-ezCore-16 (14.12.2026): die Hauptzauber samt Herkunft (env.mainSpells) und die Formel der Klasse für die Grundwerte
-- (env.formula) für die Umschalt-Zeile.
Value.BASIS_EXTRA = { "zero", "attacker", "enemyStyle", "race", "petShare", "petSource", "crit", "curves", "qper",
    "events", "weaponTalents", "talentUnrated", "offhandPct", "fromTable", "mainSpells", "formula" }
local function CopyExtra(from, to)
    for _, k in ipairs(Value.BASIS_EXTRA) do to[k] = from[k] end
    return to
end

local function Save(b)
    local char = ns.Char and ns.Char()
    if type(char) ~= "table" then return end
    char.own = CopyExtra(b, { v = Value.VERSION, level = b.level, class = b.class, at = b.at, partials = b.partials,
        has = b.has, assumed = b.assumed, talents = b.talents })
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
    -- ein gelerntes Talent ohne Text (Zauberdaten nach dem Einloggen oft noch nicht geladen): später noch einmal lesen,
    -- höchstens Value.TALENT_TRIES-mal hintereinander (Review 30.11.2026)
    if (ctx.unread or 0) > 0 then
        if talentTries < Value.TALENT_TRIES and C_Timer and C_Timer.After and ns.RefreshOwn then
            talentTries = talentTries + 1
            C_Timer.After(Value.TALENT_RETRY, function() ns.RefreshOwn() end)
        end
    else
        talentTries = 0
    end
    local measured = {}
    -- gemessen geht vor (enthält Gestalt und Talente); auf Forever misst ArmorTimes nichts (Kommentar dort) – dann gilt
    -- die Gestalt mal dem Prozent aus Talenten (ctx.armorPct, Parts.ArmorTimes; F2-4c)
    local armorTimes = Value.ArmorTimes(snap, measured, ctx.conv)
    if armorTimes then ctx.armorMul, ctx.armorMeasured = armorTimes, true end
    local partials, has, assumed, zero, env = Value.Partials(snap, ctx)
    if not has.health then return false end
    for name in pairs(measured) do assumed[name] = true end
    local function Names(list) return type(list) == "table" and table.concat(list, "\n") or "" end
    if basis and basis.level == ctx.level and basis.class == ctx.class and basis.source == "live"
        and Same(basis.partials, partials) and Names(basis.talents) == Names(ctx.talents)
        and Names(basis.race) == Names(ctx.race) and basis.attacker == ctx.attacker and basis.enemyStyle == ctx.enemyStyle
        and SameNested(basis.curves, env.curves) and SameNested(basis.qper, env.qper)
        and SameFlat(basis.events, env.events) and SameNested(basis.weaponTalents, ctx.weaponTalents)
        and Value.UnratedSignature(basis.talentUnrated) == Value.UnratedSignature(ctx.talentUnrated)
        and basis.offhandPct == ctx.offhandPct and Names(basis.fromTable) == Names(ctx.fromTable)
        and Value.SpellsSignature(basis.mainSpells) == Value.SpellsSignature(env.mainSpells)
        and SameNested(basis.formula, env.formula) then
        return false
    end
    stamp = stamp + 1
    basis = { stamp = stamp, partials = partials, has = has, assumed = assumed, level = ctx.level, class = ctx.class,
        at = ns.Call(rawget(_G, "time")) or 0, uptime = Core.Uptime and Core.Uptime() or 0, source = "live",
        talents = ctx.talents, zero = zero, attacker = ctx.attacker, enemyStyle = ctx.enemyStyle, race = ctx.race,
        petShare = env.petShare, petSource = env.petSource, curves = env.curves, qper = env.qper,
        events = env.events, weaponTalents = ctx.weaponTalents, talentUnrated = ctx.talentUnrated, offhandPct = ctx.offhandPct,
        fromTable = ctx.fromTable, mainSpells = env.mainSpells, formula = env.formula,
        crit = { phys = ctx.critPhys or 1, spell = ctx.critSpell or 1, heal = ctx.critHeal or ctx.critSpell or 1 } }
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
        basis = CopyExtra(own, { stamp = stamp, partials = own.partials, has = own.has, assumed = own.assumed or {},
            level = own.level, class = own.class, at = own.at, source = "saved", talents = own.talents })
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
    local id = table.concat({ b.stamp, key, tostring(talent), tostring(adapted),
        tostring(ns.S and ns.S.levelBelowTop) }, "|")
    if cached[id] ~= nil then return cached[id] or nil end
    local goals, solo, _, levelAssumed = Value.Goals(key, b.level, b.class, talent)
    local weights, meta = Value.Combine(b.partials, b.has, goals or {}, solo, adapted)
    if meta then
        meta.source, meta.at, meta.uptime, meta.assumed = b.source, b.at, b.uptime, b.assumed
        meta.level, meta.talents = b.level, b.talents
        CopyExtra(b, meta)
        meta.target = Value.TargetOf(talent)
        -- „Leveln“ angenommen (Value.AssumesLeveling): die Umschalt-Zeile sagt es (Leitlinie 11)
        meta.levelAssumed = levelAssumed or nil
    end
    cached[id] = weights or false
    return weights
end

-- Woher ezTalents Zielverteilung stammt, für die Umschalt-Zeile (Teil A4, 02.12.2026): { source ("preview" |
-- "remembered" | "applied" | "advice" | "talents"), name, weightsFrom, pct } | nil
function Value.TargetOf(talent)
    if type(talent) ~= "table" then return nil end
    local source = talent.targetSource or talent.reason
    return { source = type(source) == "string" and source or nil, name = type(talent.name) == "string" and talent.name or nil,
        weightsFrom = type(talent.weightsFrom) == "string" and talent.weightsFrom or nil, pct = N(talent.pct) }
end

-- Gewichte eines Twinks aus seiner gespeicherten Grundlage (char.own) und seinen Prioritäten → Gewichte | nil
function Value.ForChar(own, key, class, level, talentGoals, adapted)
    own = Value.Saved(own, class, level)
    if not own then return nil end
    local talent = key == "TALENT" and type(talentGoals) == "table" and { goals = talentGoals.goals,
        styleKey = talentGoals.styleKey, content = talentGoals.content, contentAnswered = talentGoals.contentAnswered,
        role = talentGoals.role, range = talentGoals.range } or nil
    local goals, solo, _, levelAssumed = Value.Goals(key, level, class, talent)
    if not goals then return nil end
    local weights, meta = Value.Combine(own.partials, own.has, goals, solo, adapted)
    if meta then
        meta.source, meta.at, meta.assumed, meta.talents = "saved", own.at, own.assumed, own.talents
        CopyExtra(own, meta)
        meta.levelAssumed = levelAssumed or nil
    end
    return weights
end

function Value.Forget()
    basis, cached, lastTry, talentTries = nil, {}, nil, 0
end

---------------------------------------------------------------------------
-- Wirkung und Texte
---------------------------------------------------------------------------

-- Genaue Kurven (Paket 9): Für jede Größe mit Kurve (Treffer, Zaubertreffer, Waffenkunde, Rüstung, Blockwert, Krit;
-- seit 05.12.2026 Ausdauer und Intelligenz mit ihren ersten Punkten)
-- ändert der Tausch sie um dq = Σ Unterschied · Einheiten je Punkt (meta.qper); die Teilwerte haben dafür
-- Anstieg · dq eingerechnet, genau ist Parts.Exact(Kurve, dq) – raw bekommt den Unterschied (mal dem Anteil, der dir
-- gehört, scale). Ohne Kurven (ältere Grundlage) bleibt es linear.
-- genaue minus lineare Änderung einer Kurve für dq Einheiten (nil: nicht rechenbar, dann linear)
local function CurveRest(par, dq)
    local exact = type(par) == "table" and Parts.Exact(par, dq)
    return exact and (N(par.scale) or 1) * (exact - (N(par.slope) or 0) * dq) or nil
end

-- Bewegt ein Unterschied d von key eine Kurve, die für einen gewichteten Bestandteil zählt? (Verlust unter eine
-- Obergrenze, obwohl der Teilwert dort 0 ist – dann steht der Wert nicht unter „Ohne Wirkung“; Review Paket 9)
local function CurveMoves(key, d, meta)
    local row = type(meta.qper) == "table" and meta.qper[key]
    if type(row) ~= "table" or type(meta.curves) ~= "table" then return false end
    for q, per in pairs(row) do
        local byComp = meta.curves[q]
        for c, par in pairs(type(byComp) == "table" and byComp or {}) do
            local exact = meta.goals[c] and N(per) and type(par) == "table" and Parts.Exact(par, per * d)
            if exact and math.abs(exact) > 1e-9 then return true end
        end
    end
    return false
end

local function Curved(raw, diff, meta)
    local curves, qper = meta.curves, meta.qper
    if type(curves) ~= "table" or type(qper) ~= "table" then return end
    local dq = {}
    for key, d in pairs(diff) do
        local row = N(d) and d ~= 0 and qper[key]
        if type(row) == "table" then
            for q, per in pairs(row) do
                if N(per) then dq[q] = (dq[q] or 0) + per * d end
            end
        end
    end
    for q, amount in pairs(dq) do
        local byComp = curves[q]
        if amount ~= 0 and type(byComp) == "table" then
            for c, par in pairs(byComp) do
                local rest = raw[c] and CurveRest(par, amount)
                if rest then raw[c] = raw[c] + rest end
            end
        end
    end
end

-- diff: { [Schlüssel] = neu − alt } → { [Bestandteil] = % (gerundet), … }, Reihenfolge, Summe (= Urteil ohne Brücke);
-- mit Kurven genau (Curved), sonst linear über die Teilwerte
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
    Curved(raw, diff, meta)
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
-- Dieselben Angaben als Zeilen für den ausführlichen Tooltip (Entscheidung des Nutzers vom 01.12.2026: „Viel zu viel
-- Text und unübersichtlich“ – vorher ein einziger Absatz): Gewichtung · Grundlage und Gegner · Verteilung aus ezTalent
-- und ihre Herkunft (meta.target, 02.12.2026) · Talente, Volk, Begleiter · Tabelle deiner Stufe · Annahmen.
-- → { Zeile … } | nil
function Value.SourceLines(meta, extraAssumed)
    if type(meta) ~= "table" then return nil end
    local parts = {}
    for _, c in ipairs(Value.COMPONENTS) do
        local g = meta.goals[c]
        if g then
            local name = (Value.Label(c, meta.solo) or c):gsub("%s*%%s%s*", "")
            parts[#parts + 1] = L.TIP_OWN_GOAL:format(name, Core.Percent(math.floor(g * 100 + 0.5)))
        end
    end
    local lines = {}
    local weighted = L.TIP_OWN_GOALS:format(table.concat(parts, ", "))
    if meta.solo then
        weighted = weighted .. " · " .. L.TIP_OWN_SOLO
        -- ohne Antwort „Wofür?“ unter Stufe 60 angenommen (Value.AssumesLeveling): woher es kommt (Leitlinie 11)
        if meta.levelAssumed then weighted = weighted .. " " .. L.TIP_OWN_SOLO_ASSUMED:format(Level.TOP) end
    end
    lines[#lines + 1] = weighted
    local base = meta.source == "saved" and L.TIP_OWN_SAVED or L.TIP_OWN_LIVE
    local have, now = N(meta.level), N(Level.Player())
    if have and now and have ~= now then base = base .. " " .. L.TIP_OWN_LEVEL:format(have) end
    -- Gegnerstufe nach Spielweise („Gegner: Stufe 63 (Raid)“; Name des Zwecks aus ezCore, Paket S4)
    local attacker = N(meta.attacker)
    if attacker then
        local style = Core.Content.Name(meta.enemyStyle) or L.ENEMY_own
        base = base .. " · " .. L.TIP_OWN_ENEMY:format(attacker, style)
    end
    lines[#lines + 1] = base
    -- Zielverteilung aus ezTalent und ihre Herkunft („deine Vorschau“, „übernommen“, „Empfehlung“; Plan.Target, Teil A4)
    local target = type(meta.target) == "table" and meta.target or nil
    if target and target.name then
        local from = L["TARGET_" .. tostring(target.source)] or L.TARGET_talents
        local line = L.TIP_OWN_TARGET:format(target.name, from)
        if target.weightsFrom then line = line .. " · " .. L.TIP_OWN_WEIGHTS_FROM:format(target.weightsFrom) end
        lines[#lines + 1] = line
    end
    -- Talente und Völker-Passiva, die in die Grundlage eingehen (Leitlinie 11: jede Angabe nennt ihre Quelle)
    local who = {}
    if type(meta.talents) == "table" and #meta.talents > 0 then
        who[#who + 1] = L.TIP_OWN_TALENTS:format(table.concat(meta.talents, ", "))
    end
    -- Faktoren auf den Krit-Bonus aus Talenten, nur wenn einer nicht 1 ist (kritische Heilung getrennt, Paket 8)
    local crit = type(meta.crit) == "table" and meta.crit or nil
    if crit and (crit.phys ~= 1 or crit.spell ~= 1 or crit.heal ~= 1) then
        local function D(v) return Core.Decimal(N(v) or 1, 2) end
        who[#who + 1] = L.TIP_OWN_CRIT:format(D(crit.phys), D(crit.spell), D(crit.heal))
    end
    if type(meta.race) == "table" and #meta.race > 0 then
        who[#who + 1] = L.TIP_OWN_RACE:format(table.concat(meta.race, ", "))
    end
    local pet = N(meta.petShare)
    if pet and pet > 0 then
        local from = L["PET_SOURCE_" .. tostring(meta.petSource)] or L.PET_SOURCE_assumed
        who[#who + 1] = L.TIP_OWN_PET:format(Core.Percent(math.floor(pet * 100 + 0.5)), from)
    end
    -- Paket 6: Werte laut Client-Tabelle, weil der Text eines Talents sie nicht nennt (Leitlinie 11)
    if type(meta.fromTable) == "table" and #meta.fromTable > 0 then
        who[#who + 1] = L.TIP_OWN_FROM_TABLE:format(table.concat(meta.fromTable, ", "))
    end
    if #who > 0 then lines[#lines + 1] = table.concat(who, " · ") end
    -- Hauptzauber und ihre Herkunft, die Grundwerte nach der Formel der Klasse (P3-ezCore-16)
    local spells = Value.SpellsText(meta.mainSpells)
    if spells then lines[#lines + 1] = spells end
    local formula = Value.FormulaText(meta.formula)
    if formula then lines[#lines + 1] = formula end
    -- Talente und Völker-Passiva, deren Wert ezGear nicht rechnet, mit Grund (Paket 5: nichts still)
    local skipped = Value.TalentUnratedText(meta.talentUnrated)
    if skipped then lines[#lines + 1] = L.TIP_OWN_TALENT_UNRATED:format(skipped) end
    if type(meta.bridged) == "table" and #meta.bridged > 0 then
        local names = {}
        for i, key in ipairs(meta.bridged) do names[i] = ns.Stats.Name(key) end
        lines[#lines + 1] = L.TIP_OWN_BRIDGE:format(table.concat(names, ", "))
    end
    -- Annahmen der Grundlage und – Paket 10 – des Tauschs (Gegenstandswirkungen, Score.Extras)
    local all = {}
    for name in pairs(type(meta.assumed) == "table" and meta.assumed or {}) do all[name] = true end
    for name in pairs(type(extraAssumed) == "table" and extraAssumed or {}) do all[name] = true end
    local assumed = AssumedText(all)
    if assumed then lines[#lines + 1] = L.TIP_OWN_ASSUMED:format(assumed) end
    return lines
end

-- Talente und Volkszauber ohne Bewertung (ctx.talentUnrated) → „Geschärfte Sinne (Grund), …“ | nil; ohne Namen „ein
-- Talent“ bzw. „ein Volkszauber“
-- Seit Paket 6 nach Grund zusammengefasst („Rätsel, Wutanfall (Grund), …“, Reihenfolge der Liste); die Art eines Talents
-- ohne Wert laut Client-Tabelle (reason "KIND", kind) nennt ezCores Text TALENT_KIND_<Art>.
function Value.TalentUnratedText(list)
    if type(list) ~= "table" or #list == 0 then return nil end
    local order, byReason = {}, {}
    for _, u in ipairs(list) do
        local prefix = "UNRATED_"   -- Grund wie in Value.Unrated (L.UNRATED_RANGED, L.UNRATED_MODEL, L.UNRATED_UNKNOWN)
        local reason = u.kind and L["TALENT_KIND_" .. tostring(u.kind)] or L[prefix .. tostring(u.reason)]
            or L.UNRATED_UNKNOWN
        local group = byReason[reason]
        if not group then
            group = { reason = reason, names = {}, seen = {} }
            byReason[reason] = group
            order[#order + 1] = group
        end
        local who = type(u.names) == "table" and #u.names > 0 and u.names or { u.race and L.RACE_SOME or L.TALENT_SOME }
        for _, name in ipairs(who) do
            if not group.seen[name] then group.seen[name], group.names[#group.names + 1] = true, name end
        end
    end
    local parts = {}
    for i, group in ipairs(order) do parts[i] = L.TIP_REASON:format(table.concat(group.names, ", "), group.reason) end
    return table.concat(parts, ", ")
end

-- Herkunft der Hauptzauber einer Art (Parts.SpellsNote, from.damage bzw. from.heal) → Text
local function SpellsFrom(from)
    from = type(from) == "table" and from or {}
    local name = type(from.rotation) == "string" and from.rotation or nil
    if from.source == "rotation" and name then
        return (from.selected and L.SPELLS_SELECTED or L.SPELLS_ROTATION):format(name)
    end
    if from.missed and name then
        -- zwei Rotationen ohne gelernten Zauber dieser Art: die zur Talentvorlage und ezCombats gewählte (15.12.2026)
        if type(from.also) == "string" then return L.SPELLS_MISSED_BOTH:format(name, from.also) end
        return L.SPELLS_MISSED:format(name)
    end
    return L.SPELLS_LEARNED
end

-- Hauptzauber der Grundlage (Parts.SpellsNote) → „Hauptzauber (Rotation „Gebrechen“): Schattenblitz, Feuerbrand ·
-- Heilung: …“ | nil. Kommen Schaden und Heilung von verschiedenen Stellen (Review vom 14.12.2026), steht die Herkunft
-- hinter jedem Teil: „Hauptzauber: Schattenblitz (Rotation „Zerstörung“) · Heilung: … (gelernte Zauber, …)“.
function Value.SpellsText(note)
    if type(note) ~= "table" then return nil end
    local damage = type(note.damage) == "table" and note.damage or {}
    local heal = type(note.heal) == "table" and note.heal or {}
    if #damage == 0 and #heal == 0 then return nil end
    local from = type(note.from) == "table" and note.from or {}
    local fromDamage, fromHeal = SpellsFrom(from.damage), SpellsFrom(from.heal)
    local dText = #damage > 0 and table.concat(damage, ", ") or nil
    local hText = #heal > 0 and table.concat(heal, ", ") or nil
    if dText and hText and fromDamage ~= fromHeal then
        return L.TIP_OWN_SPELLS_SPLIT:format(L.SPELLS_PART:format(dText, fromDamage) .. " · "
            .. L.SPELLS_HEAL:format(L.SPELLS_PART:format(hText, fromHeal)))
    end
    local parts = {}
    if dText then parts[#parts + 1] = dText end
    if hText then parts[#parts + 1] = dText and L.SPELLS_HEAL:format(hText) or hText end
    return L.TIP_OWN_SPELLS:format(dText and fromDamage or fromHeal, table.concat(parts, " · "))
end

-- Kennung der Hauptzauber für den Vergleich zweier Grundlagen
function Value.SpellsSignature(note)
    if type(note) ~= "table" then return "" end
    local function Join(list) return type(list) == "table" and table.concat(list, ",") or "" end
    local function From(f)
        f = type(f) == "table" and f or {}
        return tostring(f.source) .. "/" .. tostring(f.rotation) .. "/" .. tostring(f.missed) .. "/" .. tostring(f.selected)
            .. "/" .. tostring(f.also)
    end
    local from = type(note.from) == "table" and note.from or {}
    return From(from.damage) .. ":" .. From(from.heal) .. ":" .. Join(note.damage) .. "|" .. Join(note.heal)
end

-- Formel der Klasse für die Grundwerte (env.formula, Parts.Formula) → „Grundwerte nach der Formel deiner Klasse, je
-- Punkt: Stärke 2 Angriffskraft; Beweglichkeit 0,05 % Krit, 2 Rüstung; …“ | nil. Reihenfolge der Grundwerte wie im
-- Charakterfenster, je Wert die Arten in Value.FORMULA_ORDER.
Value.FORMULA_STATS = { "STRENGTH", "AGILITY", "STAMINA", "INTELLECT", "SPIRIT" }
Value.FORMULA_ORDER = { "ap", "rap", "crit", "dodge", "parry", "block", "armor", "health", "mana", "spellCrit", "mp5", "hp5" }
Value.FORMULA_DIGITS = { crit = 3, dodge = 3, parry = 3, spellCrit = 3, block = 2, mp5 = 2, hp5 = 2 }
function Value.FormulaText(formula)
    if type(formula) ~= "table" then return nil end
    local stats = {}
    for _, key in ipairs(Value.FORMULA_STATS) do
        local row = formula[key]
        if type(row) == "table" then
            local parts = {}
            for _, what in ipairs(Value.FORMULA_ORDER) do
                local v = N(row[what])
                local text = L["FORMULA_" .. what]
                if v and v ~= 0 and text then
                    local digits = Value.FORMULA_DIGITS[what] or 1
                    local shown = Core.Decimal(v, digits):gsub("0+$", ""):gsub("[%.,]$", "")
                    parts[#parts + 1] = text:format(shown)
                end
            end
            if #parts > 0 then stats[#stats + 1] = (ns.Stats.Name(key) or key) .. " " .. table.concat(parts, ", ") end
        end
    end
    if #stats == 0 then return nil end
    return L.TIP_OWN_FORMULA:format(table.concat(stats, "; "))
end

-- Kennung der Talente ohne Bewertung für den Vergleich zweier Grundlagen (Value.Refresh)
function Value.UnratedSignature(list)
    local out = {}
    for _, u in ipairs(type(list) == "table" and list or {}) do
        out[#out + 1] = table.concat(type(u.names) == "table" and u.names or {}, ",") .. ":" .. tostring(u.reason)
            .. (u.kind and (":" .. tostring(u.kind)) or "")
    end
    return table.concat(out, "|")
end

-- Alles in einer Zeile (für /ezg status und die Schnittstelle; der Tooltip nimmt Value.SourceLines)
function Value.SourceText(meta, extraAssumed)
    local lines = Value.SourceLines(meta, extraAssumed)
    return lines and table.concat(lines, " · ") or nil
end

--[[
    Value.Unrated(diff, meta, other, extra) → unrated, zero (Texte | nil): was der Tausch ändert und nicht in die Zahl eingeht
    (Plan „Wirkung auf dich vollständig“, Ziel: nichts fällt still weg).
      unrated  „Nicht bewertet: Name (Grund), …“ – Werte ohne Brücke, die keine Formel haben (Grund NONE) oder deren
               Formel nur auf etwas wirkt, das bei dir nicht zählt bzw. fehlt (Value.KEYS; Grund OTHER: Fernkampf ohne
               Fernkampfwaffe, Zauberschaden beim Heiler, Mana ohne Mana), sowie Werte, die der Client nennt, ezCore aber
               nicht kennt (other, Grund UNKNOWN)
      zero     „Ohne Wirkung: Name (Grund), …“ – Werte mit Formel, die gerade nichts bringt (Grund aus Parts.lua:
               HOLY, PVE, GROUP, SCHOOL, FORM, CAP)
    diff: { [Schlüssel] = neu − alt } wie Value.EffectOf; other: { [Name des Clients] = neu − alt } (Knowledge otherStats);
    extra (Paket 10): { { Name, Grund } … } aus Score.Extras – Setboni, Anlegen-, Benutzen- und Auslöse-Effekte, die sich
    nicht als Wert lesen lassen (Gründe EFFECT, SERVER, EVENT, PROC, SET_PROC)
]]
local function ClientName(key)
    local name = rawget(_G, key)
    if Core.IsSecret(name) or type(name) ~= "string" or name == "" or name:find("%", 1, true) then return key end
    return name
end

function Value.Unrated(diff, meta, other, extra)
    if type(meta) ~= "table" or type(meta.goals) ~= "table" or type(meta.partials) ~= "table" then return nil end
    local unrated, zero = {}, {}
    local reasons = type(meta.zero) == "table" and meta.zero or {}
    local bridge = type(meta.bridge) == "table" and meta.bridge or {}
    for key, d in pairs(type(diff) == "table" and diff or {}) do
        if N(d) and d ~= 0 and bridge[key] == nil then
            local row = meta.partials[key]
            if Covered(row, meta.goals) then
                local any = false
                for c in pairs(meta.goals) do
                    if (row[c] or 0) ~= 0 then any = true end
                end
                if not any and not CurveMoves(key, d, meta) then zero[#zero + 1] = { ns.Stats.Name(key), reasons[key] or "CAP" } end
            else
                unrated[#unrated + 1] = { ns.Stats.Name(key), Value.KEYS[key] and "OTHER" or "NONE" }
            end
        end
    end
    for key, d in pairs(type(other) == "table" and other or {}) do
        if type(key) == "string" and N(d) and d ~= 0 then unrated[#unrated + 1] = { ClientName(key), "UNKNOWN" } end
    end
    -- je Name und Grund einmal (zwei Teile eines Sets nennen dieselbe Stufe nicht doppelt)
    local seen = {}
    for _, e in ipairs(type(extra) == "table" and extra or {}) do
        local id = type(e) == "table" and tostring(e[1]) .. "|" .. tostring(e[2])
        if id and not seen[id] then
            seen[id] = true
            unrated[#unrated + 1] = { e[1], e[2] }
        end
    end
    local function Text(list, head, prefix)
        if #list == 0 then return nil end
        table.sort(list, function(a, b) return a[1] < b[1] end)
        local parts = {}
        for i, e in ipairs(list) do
            parts[i] = L.TIP_REASON:format(e[1], L[prefix .. e[2]] or e[2])
        end
        return head:format(table.concat(parts, ", "))
    end
    return Text(unrated, L.TIP_UNRATED, "UNRATED_"), Text(zero, L.TIP_ZERO, "ZERO_")
end
