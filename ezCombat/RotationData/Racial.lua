local _, ns = ...
local T = ns.RotationData.T

-- Volksfähigkeiten (RACIAL) für WoW Forever. ezCombat reiht sie oben in die Rotation des Spielers ein (race = Volk,
-- class = nur diese Klasse). Deshalb trägt jede eine Art (kind), die sie nicht vor die Rotation stellt: große
-- Abklingzeiten als "cooldown" – sie folgen der Einstellung „Große Abklingzeiten vorschlagen“ (Standard: nur gegen
-- Elite und Bosse, Entscheidung des Nutzers vom 13.11.2026) –, alles, was keine Rotationsliste nennt, als
-- "situational" (steht im Zauberbuch, wird nie vorgeschlagen). Format und Felder: Kopf von RotationData.lua.
-- Quellen, abgerufen am 13.11.2026 – nur Fakten, alle Texte in eigenen Worten:
--   https://www.icy-veins.com/wow-forever/racial-tier-list
--   https://www.icy-veins.com/wow-forever/priest-class-quests (Priester)
-- Zauber-IDs geprüft gegen nether.wowhead.com/forever. Nichts stammt aus einem Addon. Name, Symbol, Abklingzeit,
-- Dauer und Wirkung liefert der Client zur Laufzeit; hier stehen nur Zauber-ID und Logik.
-- Gesamtreview 18.11.2026 (T14-1): dazu die übrigen aktiven Volksfähigkeiten der Völker, die ezMacro als Volks-Makros
-- anbietet (Mensch, Zwerg, Nachtelf, Gnom, Untote), als "situational". Volk je Zauber laut Client-Tabellen
-- (SkillLineAbility.RaceMask, Bit laut ChrRaces.PlayableRaceBit; wago.tools, wowf 1.60.1.70938) – die wago-Prüfung
-- (tools/wago_pruefung.lua, Art „volk“) gleicht jeden Eintrag ab. Verzweifeltes Gebet steht laut Volksmaske nur den
-- Zwergen offen (Furchtzauberschutz allen Völkern – darum kein Volkszauber).
-- Prüfung aller Module vom 05.12.2026, P3-ezCombat-12 (15.12.2026): Die berechneten Rotationen lassen volksgebundene
-- Zauber weg (tools/rotation_sim.lua, R.FromWago); die Kampfzauber davon stehen hier – dazu Züchtigung 1277331 (Zwerg)
-- und Göttliche Anmut 1277370 (Mensch; laut Spell.csv nicht auf dich selbst), Volksmasken 4 und 1 laut
-- SkillLineAbility.RaceMasks_0 (Build 1.60.1.71427).
-- race ist die Kennung des Volks wie UnitRace und ChrRaces.ClientFileString (ezCore.ClientData.RACE_IDS): Untote heißen
-- „Scourge“ (Prüfung aller Module vom 05.12.2026, P3-ezCore-28; vorher „Undead“ mit Übersetzung in Rotation.lua).
-- Prüfung vom 19.12.2026 (Build 1.60.1.71427): jede aktive Zeile der Volkslinien (SkillLine Kategorie 9,
-- SkillLineAbility; aktiv = SpellMisc.Attributes_0 ohne 0x40) steht hier. Dazu kamen „Heureka!“ der Gnome (Linie 753,
-- ein Zauber je Klasse laut ClassMask) und Elunes Licht der Nachtelfen (Linie 126) als große Abklingzeiten – beide
-- laut SpellCooldowns.StartRecoveryTime 0 ohne globale Abklingzeit, wie Kochendes Blut und Berserker –, die übrigen
-- aktiven Volkszauber als "situational", alle volksgebundenen Priesterzauber (ClassSpells, Volksmaske) als
-- "situational" und die Himmelsgeborenen (Linie 2980). Deren zwei Völker (Volk-ID 95 und 96) heißen beide
-- „Skyborne“; raceID = nur dieses Volk (SkillLineAbility.RaceMasks_1 Bit 0 bzw. 1, ChrRaces.PlayableRaceBit 32/33).
-- Der Text der großen Volks-Abklingzeiten sagt seitdem, was geschieht: Sie stehen oben und kommen im Kampf, sobald sie
-- bereit sind (vorher „zusammen mit den anderen großen Abklingzeiten“ – die haben oft eigene Bedingungen).

ns.RotationData.Add("RACIAL", {
    { race = "Orc", id = 20572, kind = "cooldown", burst = true, when = "ready", need = { combat = true },
      text = T("Im Kampf, sobald bereit – löst keine globale Abklingzeit aus.",
          "In combat as soon as it is ready – does not trigger the global cooldown.") },    -- Kochendes Blut / Blood Fury
    { race = "Troll", id = 20554, kind = "cooldown", burst = true, when = "ready", need = { combat = true },
      text = T("Im Kampf, sobald bereit – löst keine globale Abklingzeit aus.",
          "In combat as soon as it is ready – does not trigger the global cooldown.") },    -- Berserker / Berserking
    { race = "NightElf", id = 1259799, kind = "cooldown", burst = true, when = "ready", need = { combat = true },
      text = T("Im Kampf, sobald bereit – löst keine globale Abklingzeit aus.",
          "In combat as soon as it is ready – does not trigger the global cooldown.") },    -- Elunes Licht / Elune's Light
    { race = "Gnome", class = "WARRIOR", id = 1259813, kind = "cooldown", burst = true, when = "ready", need = { combat = true },
      text = T("Im Kampf, sobald bereit – löst keine globale Abklingzeit aus.",
          "In combat as soon as it is ready – does not trigger the global cooldown.") },    -- Heureka! / Eureka!
    { race = "Gnome", class = "ROGUE", id = 1259812, kind = "cooldown", burst = true, when = "ready", need = { combat = true },
      text = T("Im Kampf, sobald bereit – löst keine globale Abklingzeit aus.",
          "In combat as soon as it is ready – does not trigger the global cooldown.") },    -- Heureka! / Eureka!
    { race = "Gnome", class = "PRIEST", id = 1259823, kind = "cooldown", burst = true, when = "ready", need = { combat = true },
      text = T("Im Kampf, sobald bereit – löst keine globale Abklingzeit aus.",
          "In combat as soon as it is ready – does not trigger the global cooldown.") },    -- Heureka! / Eureka!
    { race = "Gnome", class = "MAGE", id = 1259817, kind = "cooldown", burst = true, when = "ready", need = { combat = true },
      text = T("Im Kampf, sobald bereit – löst keine globale Abklingzeit aus.",
          "In combat as soon as it is ready – does not trigger the global cooldown.") },    -- Heureka! / Eureka!
    { race = "Gnome", class = "WARLOCK", id = 1259821, kind = "cooldown", burst = true, when = "ready", need = { combat = true },
      text = T("Im Kampf, sobald bereit – löst keine globale Abklingzeit aus.",
          "In combat as soon as it is ready – does not trigger the global cooldown.") },    -- Heureka! / Eureka!
    { race = "Tauren", id = 20549, kind = "situational", when = "manual",
      text = T("Bei Bedarf: betäubt die Gegner in der Nähe – zum Entkommen oder Unterbrechen.",
          "As needed: stuns nearby enemies – to escape or to interrupt.") },    -- Kriegsdonner / War Stomp
    { race = "NightElf", class = "PRIEST", id = 10797, kind = "situational", when = "manual",
      text = T("Nach Lage: kanalisierter Fernschaden; keine Rotationsliste nennt ihn.",
          "As needed: channeled ranged damage; no rotation list includes it.") },    -- Sternensplitter / Starshards
    { race = "Dwarf", class = "PRIEST", id = 1277331, kind = "situational", when = "manual",
      text = T("Nach Lage: Heiligschaden, der einen humanoiden Gegner kurz festhält.",
          "As needed: holy damage that briefly roots a humanoid enemy.") },    -- Züchtigung / Chastise
    { race = "Human", class = "PRIEST", id = 1277370, kind = "situational", when = "manual",
      text = T("Nach Lage: heilt sofort einen schwer verletzten Verbündeten – nicht dich selbst.",
          "As needed: instantly heals a badly wounded ally – not yourself.") },    -- Göttliche Anmut / Divine Grace
    { race = "Scourge", class = "PRIEST", id = 2652, kind = "situational", when = "manual",
      text = T("Nach Lage: vor Kämpfen gegen Nahkämpfer; der nächste Treffer verbraucht ihn.",
          "As needed: before fights against melee; the next hit consumes it.") },    -- Berührung der Schwäche / Touch of Weakness
    { race = "Human", id = 20600, kind = "situational", when = "manual",
      text = T("Bei Bedarf: entdeckt eine Weile lang schleichende Gegner leichter.",
          "As needed: spots stealthed enemies more easily for a while.") },    -- Wahrnehmung / Perception
    { race = "Dwarf", id = 20594, kind = "situational", when = "manual",
      text = T("Bei Bedarf: entfernt Gift, Krankheit und Blutung und erhöht die Rüstung.",
          "As needed: removes poison, disease and bleeds and raises your armor.") },    -- Steingestalt / Stoneform
    { race = "Dwarf", id = 2481, kind = "situational", when = "manual",
      text = T("Nach Lage: zeigt Schätze auf der Minikarte.", "As needed: shows treasure on the minimap.") },    -- Schatzsuche / Find Treasure
    { race = "Dwarf", class = "PRIEST", id = 13908, kind = "situational", when = "manual",
      text = T("Für den Notfall: heilt dich sofort.", "For emergencies: heals you instantly.") },    -- Verzweifeltes Gebet / Desperate Prayer
    { race = "NightElf", id = 20580, kind = "situational", when = "manual",
      text = T("Bei Bedarf: verbirgt dich, solange du dich nicht bewegst.",
          "As needed: hides you as long as you don't move.") },    -- Schattenmimik / Shadowmeld
    { race = "Gnome", id = 20589, kind = "situational", when = "manual",
      text = T("Bei Bedarf: befreit dich von Verlangsamung und Bewegungsunfähigkeit.",
          "As needed: frees you from snares and roots.") },    -- Entfesseln / Escape Artist
    { race = "Scourge", id = 7744, kind = "situational", when = "manual",
      text = T("Bei Bedarf: befreit dich von Furcht, Bezauberung und Schlaf.",
          "As needed: breaks fear, charm and sleep.") },    -- Wille der Verlassenen / Will of the Forsaken
    { race = "Scourge", id = 20577, kind = "situational", when = "manual",
      text = T("Nach dem Kampf: an einer Leiche Leben zurückholen.",
          "After combat: regain health from a corpse.") },    -- Kannibalismus / Cannibalize
    { race = "Human", id = 1259718, kind = "situational", when = "manual",
      text = T("Bei Bedarf: befreit dich sofort von Betäubungen.",
          "As needed: instantly frees you from stuns.") },    -- Überlebenswille / Will to Survive
    { race = "Orc", id = 1299026, kind = "situational", when = "manual",
      text = T("Bei Bedarf: entfernt Flüche und Banne und senkt eine Weile erlittenen Magieschaden.",
          "As needed: removes curses and banes and lowers magic damage taken for a while.") },    -- Fluch brechen / Shatter Curse
    { race = "Troll", id = 1260270, kind = "situational", when = "manual",
      text = T("Nach Lage: stellt Gesundheit her; Bewegung, Aktionen und Schaden brechen es ab.",
          "As needed: restores health; moving, acting or taking damage cancels it.") },    -- Rasche Regeneration / Rapid Regeneration
    { race = "Tauren", id = 20552, kind = "situational", when = "manual",
      text = T("Beim Sammeln: verdoppelt ein Kraut in der Nähe, das du dann ernten kannst.",
          "While gathering: duplicates a nearby herb that you can then harvest.") },    -- Grüner Daumen / Cultivation
    { race = "Human", class = "PRIEST", id = 13896, kind = "situational", when = "manual",
      text = T("Nach Lage: gegen Zauberer – wer dich mit einem Zauber trifft, verliert Mana.",
          "As needed: against casters – whoever hits you with a spell loses mana.") },    -- Rückkopplung / Feedback
    { race = "NightElf", class = "PRIEST", id = 2651, kind = "situational", when = "manual",
      text = T("Nach Lage: eine Weile treffen dich Nah- und Fernkampfangriffe seltener.",
          "As needed: melee and ranged attacks hit you less often for a while.") },    -- Elunes Anmut / Elune's Grace
    { race = "Scourge", class = "PRIEST", id = 1277324, kind = "situational", when = "manual",
      text = T("Nach Lage: wandelt nach und nach eigene Gesundheit in Mana um.",
          "As needed: gradually turns some of your own health into mana.") },    -- Dunkles Opfer / Dark Sacrifice
    { race = "Gnome", class = "PRIEST", id = 1277455, kind = "situational", when = "manual",
      text = T("Bei Bedarf: verwirrt Gegner in der Nähe; Schaden bricht die Wirkung.",
          "As needed: confuses enemies around you; damage breaks the effect.") },    -- Verwirrender Lichtblitz / Confounding Flash
    { race = "Gnome", class = "PRIEST", id = 1277462, kind = "situational", when = "manual",
      text = T("Nach Lage: Schutz auf einem Verbündeten, der bei wenig Gesundheit auslöst.",
          "As needed: a ward on an ally that triggers when their health drops low.") },    -- Notfallplan / Contingency Plan
    { race = "Troll", class = "PRIEST", id = 9035, kind = "situational", when = "manual",
      text = T("Nach Lage: schwächt die Nahkampfangriffe des Gegners und die Heilung, die er erhält.",
          "As needed: weakens the enemy's melee attacks and the healing it receives.") },    -- Verhexung der Schwäche / Hex of Weakness
    { race = "Troll", class = "PRIEST", id = 18137, kind = "situational", when = "manual",
      text = T("Nach Lage: wer dich trifft, erleidet Schattenschaden – hält lange, hat Aufladungen.",
          "As needed: whoever hits you takes shadow damage – lasts long, has charges.") },    -- Schattenschild / Shadowguard
    { race = "Skyborne", id = 1259416, kind = "situational", when = "manual",
      text = T("Bei Bedarf: du gleitest eine Weile abwärts und steuerst dabei die Richtung.",
          "As needed: glide downward for a while and steer your direction.") },    -- Luftwandeln / Walk on Air
    { race = "Skyborne", raceID = 95, id = 1259705, kind = "situational", when = "manual",
      text = T("Nach Lage: erhöht eine Weile deine Regeneration von Gesundheit und Mana.",
          "As needed: raises your health and mana regeneration for a while.") },    -- Leylinie lesen / Read Leyline
    { race = "Skyborne", raceID = 96, id = 1259686, kind = "situational", when = "manual",
      text = T("Nach Lage: erhöht eine Weile dein Lauf- und Reittempo.",
          "As needed: raises your run and mounted speed for a while.") },    -- Himmelssicht / Skysight
})
