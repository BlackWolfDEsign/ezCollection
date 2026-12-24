local _, ns = ...
local Core = ezCore

--[[
    Client-Tabellen im Spiel (Welle 26, Paket kern/wago-wissen; Wunsch des Nutzers vom 16.11.2026, wörtlich im
    ROADMAP-Index: „grundsätzlich allen nützlichen infos von wago direkt nutzen z.b. in db oder validierung“).
    Leser der erzeugten Dateien unter Wissen/Client/ (ns.ClientTables, erzeugt von tools/wago_ausliefern.lua aus den
    DB2-Tabellen des Forever-Clients, wie wago.tools sie für das Produkt wowf ausgibt; Herkunft: docs/wago-tools.md,
    Abschnitt 7). Leitlinie 11: Diese Tabellen sind der Client selbst – sie gehen vor jeder Beobachtung; was der Client
    zur Laufzeit selbst sagt (z. B. maxTrivialLevel am offenen Berufefenster, C_Item.GetItemSpell), geht ihnen vor.
    Jede Angabe nennt ihre Quelle: ClientData.SourceText() → „laut Client-Tabellen (wago.tools, Build …)“.
    Alle Rückgaben sind Kopien; fehlt eine Tabelle (Datei nicht geladen), ist die Antwort nil bzw. leer.

      ClientData.Info(schlüssel)        → { build, date } oder nil (recipes, classSpells, locks, taxi, reagents,
                                          categories, consumables, enchants, spellKinds, periodic, direct,
                                          proficiencies)
      ClientData.SourceText(schlüssel)  → Quelle als Text (Build der Tabelle, sonst der erste gefundene)
      F2  ClientData.RecipeStages(rezept) → { line, learn, orange, yellow, green, gray, exact = { orange, yellow,
              gray = true }, computed = { green = true }, source = "client" } oder nil – grün ab ist die abgerundete
              Mitte zwischen gelb und grau (gerechnet, darum nicht in exact); orange nur, wenn „lernbar ab“ über 1
              liegt (1 ist auf Forever ein Platzhalter; learn nennt den Rohwert)
      F3  ClientData.ClassSpell(zauber, klasse?) → { id, class, level, base, rank, raceMask, pet, triggered, variant } oder nil
          ClientData.ClassSpells(klasse, abStufe, bisStufe, volk) → { { id, class, level, base, rank, raceMask, pet,
              triggered, variant } … } nach
              Stufe und ID (abStufe ausgeschlossen, bisStufe eingeschlossen; ohne Grenzen alle; volk = Volk-ID: nur
              Zauber dieses Volks, ohne volk alle). Lehrer-Kosten führt der Client nicht.
          Welle 26 (Paket kern/ezcore-reste-24): raceMask = Volksmaske aus SkillLineAbility (0 = alle Völker; Bit =
              ChrRaces.PlayableRaceBit des Volks, ClientData.RACE_BITS – gleich Volk-ID minus 1 nur bei den Völkern 1
              bis 11, 22 und 24 bis 32; etwa Priester-Volkszauber und die Teleporte der Magier je Fraktion);
              ClientData.RaceAllows(eintragOderMaske, volk, maskeHoch?) → true/false (19.12.2026, A1-4a: Bit 32–63
              über eintrag.raceMaskHi bzw. maskeHoch – Feld raceMasksHi, SkillLineAbility.RaceMasks_1; die
              Himmelsgeborenen 95/96); ClientData.RaceID(kennung, fraktion?) und ClientData.RaceBySide(kennung,
              fraktion) trennen Völker gleicher Kennung über die Fraktion (Feld raceSides, A1-4c);
              ClientData.RaceBit(volk) → Bit oder nil;
              ClientData.RaceAllowsSpell(zauber, volk?, klasse?) → true/false (Volksmaske des Klassenzaubers, ohne volk
              dein Volk; ohne Tabelle, Eintrag oder bekanntes Volk true – Prüfung vom 15.12.2026, P4-ezHeal-01);
              ClientData.PlayerRace() → Volk-ID des Spielers (UnitRace, sonst über die Kennung; nil, wenn unbekannt);
              ClientData.RaceToken(volk) → Kennung („Scourge“), ClientData.RaceID(kennung) → Volk-ID (Feld raceTokens,
              ChrRaces.ClientFileString; P3-ezCore-28)
          Welle 27 (Paket kern/review-454): pet = true für Lernzauber des Begleiters (Feld 5 der Tabelle; beim Jäger etwa
              Klaue, Ducken – der Tierausbilder lehrt sie dem Begleiter, nicht dem Spieler); triggered = true für
              ausgelöste Zauber (Feld 5 = 2; Blitzschlagschild 26364 neben 324 – zählen nicht als Rang, tragen die
              Nummer ihres Geschwisters; Gegenprüfung des Reviews zu PR 454)
          Welle 27 (Paket kern/ausgeloeste-zauber): triggered auch für ausgelöste Zauber mit eigenem Namen – ein anderer
              Zauber nennt sie als ausgelösten (Impact 12355, Frostbite 12494, Clearcasting 12536, Unbridled Wrath 12964)
              oder sie sind eine reine Folge ohne Kosten, Abklingzeit und Zauberzeit (Chilled 12484, Master of Elements
              29077, Pyroclasm 18093, Improved Mend Pet 24406, Lightwell Renew 7001/27873/27874); Regeln im Erzeuger
              (tools/wago_ausliefern.lua, A.Triggered). ClientData.RACE_BITS kommt aus derselben Datei (Feld raceBits)
          24.11.2026 (Werteprüfung): variant = true für Abwandlungen (Feld 5 = 3) – heißen wie ein Zauber mit Rängen, sind
              aber keiner davon (Verwandlung in Schildkröte 28271 und Schwein 28272 neben 118 …): eigene Grund-ID, Rang 0.
              Wer Einträge über Namen und Rang oder Stufe abgleicht, nimmt sie nur über die Zauber-ID
          05.12.2026 (Prüfung aller Module, P3-ezGear-10): ClientData.ClassPower(klasse) → Kraft laut
              ChrClasses.DisplayPower (0 Mana, 1 Wut, 3 Energie) oder nil; ClientData.MANA_CLASSES = { [Klasse] = true }
              mit Kraft Mana – die eine Menge für KnowledgeData.MANA_CLASSES und ezGears Value.MANA_CLASSES (Feld
              classPower derselben Datei; ohne sie gilt MANA_CLASSES_FALLBACK)
      F4  ClientData.LockSkill(schloss)  → { { lockType, skillLine, kind, skill } … } oder nil – kind: "lockpicking",
              "herb", "mining", "fishing"; ClientData.ItemLockSkill(gegenstand) → dasselbe über das Schloss des
              Gegenstands (Schließkassetten). Welches Spielobjekt welches Schloss hat, weiß nur der Server.
          Welle 27 (F4 b): ClientData.LockStages(kind) → { Stufe … } aufsteigend, alle Schloss-Stufen einer Art;
              ClientData.LocksAt(kind, stufe) → { Schloss … } mit genau dieser Stufe oder nil (Abgleich der selbst
              erhobenen Fertigkeit in Core.Gathering.Required)
      F5  ClientData.TaxiNode(id) → { id, continent, x, y, alliance, horde } oder nil; ClientData.TaxiNodes(kontinent?,
              fraktion?) → Liste nach ID; ClientData.TaxiPaths(von) → { { to, cost, length } … }; ClientData.TaxiCost(von, nach)
              → Kupfer der direkten Strecke oder nil; ClientData.TaxiLength(von, nach) → ihre Länge in Yards entlang der
              Wegpunkte oder nil; ClientData.TaxiArrivals() → { [Flugpunkt] = true } mit einer Strecke hin
      F9  ClientData.Reagents(zauber) → { { item, count } … } oder nil; ClientData.Tools(zauber) → { categories = { … },
              items = { … } } oder nil; ClientData.ReagentSpells(gegenstand) → { Zauber-ID … } aufsteigend, die ihn als
              Reagenz oder Werkzeug brauchen (Werkzeug auch über seine Totem-Kategorie, etwa die Spitzhacke, und über
              Kategorien, die sie laut TotemCategory mit erfüllen), oder nil (Rückwärts-Suche);
              ClientData.ToolLines(gegenstand) → { Fertigkeitslinie … } aufsteigend, deren Rezepte ihn als Werkzeug
              brauchen (Schmiedehammer → 164), oder nil
      F10 ClientData.Category(zauber) → Kategorie, Aufladungs-Kategorie (0 = keine) oder nil;
          ClientData.SharedCooldown(zauber) → { Zauber-ID … } derselben Kategorie (ohne den Zauber selbst; leer, wenn
              keiner) ; ClientData.CategoryInfo(kategorie) → { charges, chargeTime (ms) } oder nil
      A75 ClientData.Consumable(gegenstand) → { kind ("flask" | "elixir"), level, spell (Aura über ItemXItemEffect,
              Rückfall über den englischen Namen; 0 = keine Aura) }
          ClientData.Consumables(art?) → { [Gegenstand] = { kind, level, spell } }
          Waffenzauber: ClientData.EnchantOfSpell(zauber) → Verzauberung oder nil; ClientData.EnchantInfo(verzauberung)
              → { duration (Sekunden), charges } oder nil; ClientData.EnchantDuration(zauber) → Sekunden oder nil;
              ClientData.EnchantFit(zauber) → { itemClass, subclassMask (Bit = Enum.ItemWeaponSubclass, 0 = jede),
              invTypeMask (Bit = Enum.InventoryType, 0 = jeder) } oder nil – welche Waffe der Zauber annimmt
              (SpellEquippedItems; Paket ezcore/klinge-wucht)
      Rezepte (24.11.2026, Durchsicht „Datengrundlage vollständig?“): ClientData.Recipe(rezept) → { id, line, product (nil =
              keins, etwa Verzauberungen), count, reagents = { { item, count } … }, items = { Lehrgegenstand … }, skills = {
              [Lehrgegenstand] = Fertigkeit } } oder nil;
          ClientData.RecipeSkill(rezept, gegenstand) → Fertigkeit, Lehrgegenstand | nil – Lernstufe laut Lehrgegenstand
              (ItemSparse.RequiredSkillRank, 15.12.2026, P3-ezCraft-04): die des genannten Gegenstands, sonst die kleinste;
          ClientData.RecipesOf(gegenstand) → { Rezept … }, die ihn herstellen (nach „lernbar ab“, dann ID);
          ClientData.RecipesUsing(gegenstand) → { [Rezept] = Anzahl }, wofür er Zutat ist; ClientData.RecipeTaughtBy(
          gegenstand) → Rezept oder nil. Namen nennt der Client (Spells/Gegenstände); Lehrer kennt nur der Server.
      Gebiete (24.11.2026): ClientData.Zone(gebiet) → { area, continent, from, to, count } oder nil; ClientData.Zones() →
              { [Gebiet] = dasselbe } – Erkundungsstufen der Teilgebiete; ClientData.Entrance(mapID) → { map, continent, x,
              y } (Weltkoordinaten, Eingang draußen) oder nil; ClientData.Entrances() → { [Map-ID] = dasselbe }
      Erwartungswerte (25.11.2026, Paket ezgear/bewertung): ClientData.Expected(stufe) → { level, armor (Rüstungskonstante K:
              erlittener Nahkampfschaden × K / (K + Rüstung)), health (erwartete Gesundheit eines Spielers) } oder nil; unter
              1 gilt Stufe 1, über der höchsten die höchste
          30.11.2026 (Plan „Wirkung auf dich vollständig“, Paket 3): bis Stufe 63 (Gegner im Schlachtzug bis drei Stufen über
              der Höchststufe), dazu creatureHealth, creatureDps (Schaden je Sekunde der automatischen Angriffe),
              creatureArmor (Werte eines Gegners dieser Stufe) und hpPerSta (Gesundheit je Ausdauer laut Spieltabelle
              hppersta; der Vergleich mit UnitHPPerStamina zeigt, ob der Client einen Gesundheits-Modifikator schon einrechnet)
              – fehlt ein Feld in der Tabelle, fehlt es in der Antwort
          15.12.2026 (P3-ezCore-11): ClientData.XPToNext(stufe) → Erfahrung von dieser Stufe bis zur nächsten laut
              Spieltabelle xp (Spalte Total) oder nil (keine Tabelle, Stufe außerhalb) – UnitXPMax nennt sie nur für die
              jetzige Stufe; Leser Core.LevelAfterXP (Charakter/Characters.lua)
      Völker (30.11.2026, Paket 3): ClientData.RaceSpells(volk) → { { spell, classMask (Bit = Klassen-ID minus 1, 0 = alle),
              effects = { { key, percent, value, power } }, other = { { aura, value, misc } } } … } nach Zauber-ID – die
              passiven Volkszauber und ihre dauerhaften Wirkungen; nil ohne Tabelle, leer für ein Volk ohne. Leser mit
              Klassen- und Zauberbuch-Abgleich: ezCore.RaceEffects (Charakter/RaceEffects.lua)
      Gegenstandseffekte und Setboni (30.11.2026, Paket 5; Tabelle itemEffects):
          ClientData.ItemEffects(gegenstand) → { { kind ("equip", "use", "hit"), spell, cd (Sekunden), charges, effect = Zauber
              } … } – leer für ein Teil ohne Effekte (oder eines, das der Build nicht kennt), nil ohne Tabelle
          ClientData.ItemSpell(zauber) → { spell, effects = { { key, percent, value, power, school, skill } }, other = { { aura,
              value, misc } }, direct = { { effect, value, school } }, duration (Sekunden, -1 bis zum Abbrechen), rate = {
              chance, ppm, mask, icd } (nur Procs und Treffer-Effekte), triggers = { Zauber … }, foreign = { { aura, value,
              misc, target } } (Auren auf den Gegner oder den Begleiter) } | nil
          ClientData.ItemSet(set) → { set, items = { Gegenstand … }, bonuses = { { threshold, spell, effect = Zauber } … } } |
              nil;  ClientData.ItemSetOf(gegenstand) → Set | nil
          Leser mit Rechnung: ezCore.ItemEffects (Wissen/ItemEffects.lua), ezCore.ItemSets (Wissen/ItemSets.lua)
      Talente laut Auren (02.12.2026, Paket 6 des Plans „Eine Zielverteilung, jede Wirkungsart“; Tabelle talentAuras):
          ClientData.TalentAuras(zauber, rang) → { stats = { { key, percent, value } }, conv = { { from, to, pct } },
              kinds = { "text" | "proc" | "unrated" | "cond" } } | nil – die Werte des Rangs (ohne Rang bzw. darüber: der
              höchste; Rang 0 oder kleiner: nil); cond: ein Wert gilt nur unter einer Bedingung und steht nicht als Zahl da;
              nil ohne Tabelle oder für einen Zauber ohne Eintrag (aktive Fähigkeit, keine solche Aura). Leser: ezTalent
              (Rückfall, wenn der Text unerkannt bleibt)
      F6  ClientData.ITEM_RUNTIME_FIELDS: die Felder der Entdecker-Datenbank, die C_Item zur Laufzeit liefert (DB.Client) –
          darum werden Gegenstände nicht ausgeliefert (docs/wago-tools.md, Abschnitt 7)
      Merkmale von Gegenständen (05.12.2026, Prüfung aller Module; Tabelle itemMarks):
          ClientData.NoDisenchant(gegenstand) → true (laut Client nicht entzauberbar: ItemSparse.Flags_0, Bit 0x8000 –
              Bedeutung laut der üblichen Belegung der Item-Flags, nicht aus Blizzards Quelle) | false (Tabelle da, kein
              Merkmal) | nil (keine Tabelle); nur Waffen und Rüstung grün bis violett. Leser: ezCore.Salvage
          ClientData.LibraryBooks() → { Gegenstand … } der Bibliotheksbücher oder nil. Leser: ezCore.Collections
          ClientData.Teaches(gegenstand) → true (lehrt laut Client einen Zauber: ItemEffect mit Auslöser „Lernen“ oder
              Benutzen-Zauber mit SpellEffect 36; nur Gegenstände außerhalb der Klasse „Rezept“ – Reittiere, Runen,
              Schriftrollen …) | false | nil (keine Tabelle, etwa nur /reload nach dem Update). Leser: ezCore.Knowledge
              (was nach dem Lernen eines Zaubers neu gelesen wird; 19.12.2026)
          ClientData.TeachSpell(gegenstand) → Zauber, den ein Gegenstand aus Teaches lehrt (Auslöser „Lernen“ nennt ihn,
              sonst EffectTriggerSpell des Benutzen-Zaubers; nur eindeutige, nur Zauber des Builds) | nil. Leser:
              ezCore.Learnable (bekannt laut eigenem Zauberbuch oder Sammlung; 19.12.2026)
      Sammelzauber (05.12.2026; Tabelle gatherSpells): ClientData.GatherSpell(zauber) → { spell, kind ("skin" | "herb" |
          "mine" | "pick"), effect, misc, line } | nil; ClientData.GATHER_KIND. Leser: ezCore.Discovery (Art der Beute)
      Gestalt- und Haltungsseiten (15.12.2026, P3-ezBars-02; Tabelle stancePages): ClientData.StancePages(klasse?) → { Seite
          … } (7–10, aufsteigend; leer ohne; nil ohne Tabelle); ClientData.StanceSpells(klasse, seite) → { Zauber … } der
          Gestalten dieser Seite nach Blizzards Haltungsleiste; ClientData.FormSpell(zauber) → { spell, form, page (0 =
          keine eigene Seite), order (StanceBarOrder, nil ohne Zeile) } | nil. Leser: ezCore.ActionSlots (BONUS_PAGES),
          ezBars (Namen der Seiten). Seit der Prüfung vom 15.12.2026 (P4-ezHeal-04; Feld excluded):
          ClientData.FormExcludes(zauber, gestalt) → true/false (sperrt die Gestalt den Zauber? laut
          SpellShapeshift.ShapeshiftExclude_0) | nil ohne Feld; ClientData.ExcludingForms(zauber) → { Gestalt … } | nil.
          Leser: ezHeal (Klick-Legende, Vorschau)
      Berufs-Abklingzeiten (14.12.2026, P3-ezCore-13; Tabelle profCooldowns): ClientData.ProfCooldown(rezept) → { spell, ms
          (Abklingzeit, ab 10 Minuten), category (geteilte Kategorie, nur wenn mindestens zwei Rezepte sie tragen) } | nil;
          ClientData.ProfCooldowns() → { [Rezept] = dasselbe } | nil ohne Tabelle. Leser: Spells.PROF_COOLDOWNS
      Bedingungen der Gegenstände (14.12.2026, P3-ezCore-15; Tabelle itemRequirements): ClientData.ItemRequirement(gegenstand)
          → { item, faction (Fraktions-ID), standing (1 Hasserfüllt … 8 Ehrfürchtig = MinReputation + 1, wie Blizzards
          reaction), pvpRank (1 … 14 = RequiredPVPRank − 4, Enum.PvPRanks.Rank_1 = 5), minReputation, requiredPVPRank
          (Rohwerte), noFaction (true: Mindeststand ohne Fraktion laut Client, etwa Rationen der Kriegshymnenschlucht –
          welche Fraktion gilt, sagt nur Blizzards Tooltip) } | false (Tabelle da, keine Bedingung) | nil (keine
          Tabelle). Die Umrechnung des Stands ist eine
          Vermutung, im Spiel über „/ez debug pruefe bedingungen“ gegen Blizzards Tooltip-Zeile zu prüfen. Leser:
          ezCore.Knowledge (Requirement, RequirementMet)
      Dauerhafte Verzauberungen (15.12.2026, P3-ezGear-05; Tabelle permanentEnchants): ClientData.EnchantRecipesFor(
          classID, subClassID, invType) → { Rezept … } der Verzauberkunst, die einen Gegenstand dieser Art (Enum.InventoryType)
          annehmen – leer: laut Client nicht verzauberbar – | nil (keine Tabelle, Angabe fehlt); ClientData.PermanentEnchantFit(
          rezept) → { itemClass, subclassMask, invTypeMask } | nil; ClientData.FitsItem(fit, classID, subClassID, invType) →
          true/false (auch für EnchantFit). Leser: ezGear („Verzauberung fehlt“, Gruppen-Check)
      Bedingungen der Zauber (15.12.2026, P3-ezCore-16, Punkt 2; Tabelle spellConditions): ClientData.SpellCondition(zauber)
          → { spell, targetState (TargetAuraState), creatureMask (TargetCreatureType), notSelf } | false (keine Bedingung)
          | nil (keine Tabelle). Leser: SpellValue.Conditional
      Ausrüstungsziele (15.12.2026, ezGear; Tabelle gearIndex): ClientData.GearItem(gegenstand) → { id, invType, classID,
          subclassID, reqLevel, itemLevel, quality, bind, classMask, raceMask, set, skill, skillRank, level (nötige Stufe,
          sonst Itemlevel − GEAR_LEVEL_GAP), levelGuessed } | false | nil; ClientData.GearCandidates(plätze, von, bis) →
          { Eintrag … } nach Stufe absteigend; ClientData.GearCount(); ClientData.GearFits(eintrag, klassenID, volk) →
          true/false; ClientData.GearOthers() → { ID … } Ausrüstung ohne ItemSparse-Zeile; ClientData.SuffixItems() → { ID
          … }; ClientData.SuffixLists(gegenstand) → { { list, stats = { [Wert] = Anteil }, spellDamage (Anteil des
          reinen Zauberschadens in SPELL), spells = { Anlegen-Zauber … } } … } | false | nil;
          ClientData.SuffixBudget(itemlevel, qualität, platz) → Zahl | nil; ClientData.SuffixOfList(liste) → Kennung des
          Namenszusatzes (= itemSuffix des itemKey) | false | nil, ClientData.ListOfSuffix(gegenstand, kennung) → Liste |
          false | nil (19.12.2026, Feld suffixNames; Leser Prices: Preise je Abwandlung über Link und itemKey); ClientData.SuffixRolls(gegenstand, itemlevel,
          qualität, platz) → { { list, stats = { [Wert] = Zahl }, spells, effects (Rest der Anlegen-Zauber wie
          equipEffects) } … } | nil (geschätzt; BONUS_STAT_KEYS, BUDGET_GROUP, BUDGET_QUALITY).
          19.12.2026: ClientData.SuffixValue(budget, anteil) → Zahl, kaufmännisch gerundet (F.1-3; vorher abgerundet);
          Heilung neben reinem Zauberschaden zählt nur mit dem Überschuss als HEAL (F2.1b, ItemEffects.HealSurplus);
          Würfe mit Anlegen-Zauber (F.1-4, Feld suffixSpells). Leser: ezGear (Goals.lua)
      Aura-Dauer und Schulmaske (16.12.2026, aus P4-ezCombat-09; Tabelle auraDurations): ClientData.AuraDuration(zauber)
          → Sekunden (über 0), 0 = bis zum Abbrechen | nil (keine Dauer, keine Tabelle); ClientData.SpellSchool(zauber) →
          Schulmaske (SpellMisc.SchoolMask) | nil – je Rang der Klassen- und aktiven Talentzauber, auch ohne Schaden
          (Flüche, Male). Leser: ezCombat (Auras.Lasting, State.SpellSchool)
          20.12.2026: ClientData.SelfBuff(zauber) → true | false | nil – eigener Buff nur auf den Wirkenden (Feld
          selfBuffs). Leser: ezCombat („Eigene Buffs mitzählen“)
]]

local ClientData = {}
Core.ClientData = ClientData

local Num, Plain = Core.Num, Core.Plain

local L = Core.NewLocale({
    CLIENTDATA_SOURCE = "laut Client-Tabellen (wago.tools, Build %s)",
    CLIENTDATA_SOURCE_COMPUTED = "gerechnet aus den Client-Tabellen (wago.tools, Build %s)",
}, {
    CLIENTDATA_SOURCE = "according to the client tables (wago.tools, build %s)",
    CLIENTDATA_SOURCE_COMPUTED = "computed from the client tables (wago.tools, build %s)",
})
ClientData.L = L

ClientData.KEYS = { "recipes", "classSpells", "locks", "taxi", "reagents", "categories", "consumables", "enchants",
    "spellKinds", "periodic", "direct", "proficiencies", "spellBooks", "petBooks", "recipeItems",
    "areas", "expected", "raceSpells", "itemEffects", "talentAuras", "itemMarks", "gatherSpells", "profCooldowns",
    "itemRequirements", "buffAuras", "permanentEnchants", "spellConditions", "gearIndex", "vendorPrices",
    "auraDurations", "petItems", "toys", "mountItems", "transmog" }
                                 -- mountItems seit 22.12.2026 (Gegenstände, die ein Reittier lehren; Leser ezLexicon)
                                 -- toys seit 22.12.2026 (alle Spielzeuge laut Toy; Leser ezLexicon)
                                 -- petItems seit 22.12.2026 (Haustiere für das Lexikon; Leser ezLexicon)
                                 -- transmog seit 23.12.2026 (Lexikon „Gegenstände“; Leser ezLexicon)
                                 -- auraDurations seit 16.12.2026 (Aura-Dauer und Schulmaske der Klassenzauber, aus
                                 -- P4-ezCombat-09)
                                 -- vendorPrices seit 15.12.2026 (Grundpreise beim Händler, P4-ezCore-06)
                                 -- gearIndex seit 15.12.2026 (ezGear-Ausrüstungsziele: Kandidaten, Zufallssuffixe, Budget)
                                 -- buffAuras seit 15.12.2026 (Satt-Zauber für ezBuff, P3-ezCore-21)
                                 -- permanentEnchants und spellConditions seit 15.12.2026 (P3-ezGear-05, P3-ezCore-16:
                                 -- dauerhafte Verzauberungen, Bedingungen der Zauber an ihr Ziel);
                                 -- profCooldowns und itemRequirements seit 14.12.2026 (P3-ezCore-13, -15: Berufs-
                                 -- Abklingzeiten, Ruf- und PvP-Rang-Bedingungen); itemMarks und gatherSpells seit 05.12.2026 (Prüfung aller Module; nicht entzauberbar,
                                 -- Bibliotheksbücher, Sammelzauber); spellKinds seit Welle 27 (Paket kern/ausgeloeste-zauber;
                                 -- Leser ezCore.SpellKinds), periodic seit 22.11.2026 (Restschaden; Leser ezCore.Periodic),
                                 -- direct seit 23.11.2026 (Werte abwägen; Leser ezCore.SpellValue), proficiencies seit
                                 -- 23.11.2026 (Waffen- und Rüstungsfertigkeiten; Leser ezCore.Proficiency), spellBooks
                                 -- seit 24.11.2026 (Lehrbücher; Leser ezCore.SpellSources), petBooks seit 24.11.2026
                                 -- (Grimoires für die Dämonen; Leser ezCore.PetSpells), recipeItems und areas seit
                                 -- 24.11.2026 (Rezepte; Zonenstufen und Dungeoneingänge)
-- Fertigkeitslinie einer Schloss-Art » Art (Linien laut SkillLine: 633 Schlossknacken, 182 Kräuterkunde, 186 Bergbau,
-- 356 Angeln)
ClientData.LOCK_KIND = { [633] = "lockpicking", [182] = "herb", [186] = "mining", [356] = "fishing" }
ClientData.CONSUMABLE_KIND = { [2] = "elixir", [3] = "flask" }
-- F6: Feld der Entdecker-Datenbank » Feld, das DB.Client aus C_Item.GetItemInfo füllt (bzw. die Schnittstelle)
ClientData.ITEM_RUNTIME_FIELDS = { level = "il", quality = "q", bind = "bd", stack = "st", sellPrice = "sp",
    minLevel = "ml", class = "cl", subclass = "sc", spell = "Spells.ItemAura" }

local function Table(key)
    local t = ns.ClientTables and ns.ClientTables[key]
    if type(t) == "table" and type(t.data) == "table" then return t end
    return nil
end
ClientData.Table = function(key) local t = Table(key) return t and t.data or nil end

local function Id(v)
    if Core.IsSecret(v) then return nil end
    return Num(Plain(v))
end

function ClientData.Info(key)
    local t = Table(key)
    if not t then return nil end
    return { build = t.build, date = t.date }
end

function ClientData.Build(key)
    if key then
        local t = Table(key)
        return t and t.build or nil
    end
    for _, k in ipairs(ClientData.KEYS) do
        local t = Table(k)
        if t then return t.build end
    end
    return nil
end

function ClientData.SourceText(key, computed)
    local build = ClientData.Build(key) or "?"
    return (computed and L.CLIENTDATA_SOURCE_COMPUTED or L.CLIENTDATA_SOURCE):format(build)
end

---------------------------------------------------------------------------
-- F2 Farbstufen der Rezepte
---------------------------------------------------------------------------

function ClientData.RecipeStages(recipeID)
    recipeID = Id(recipeID)
    local data = recipeID and ClientData.Table("recipes")
    local e = data and data[recipeID]
    if type(e) ~= "table" then return nil end
    local line, learn, yellow, gray = Num(e[1]), Num(e[2]), Num(e[3]), Num(e[4])
    if not (yellow and gray) then return nil end
    -- „lernbar ab“ (MinSkillLineRank) ist auf Forever bei 2 513 von 2 529 Rezepten 1 – ein Platzhalter, nicht die
    -- Lernstufe (Heiltrank 1244433: 1, gelb ab 135). Orange gilt darum nur bei einem Wert über 1, und nur, wenn er nicht über
    -- „gelb ab“ liegt (Wetzsteine 2665 und 2674: lernbar erst, wenn sie schon grau sind); learn bleibt roh.
    local orange = learn and learn > 1 and learn <= yellow and learn or nil
    local out = { line = line, learn = learn, orange = orange, yellow = yellow, gray = gray, source = "client",
        exact = { orange = orange and true or nil, yellow = true, gray = true } }
    if gray > yellow then
        out.green = math.floor((yellow + gray) / 2)
        out.computed = { green = true }
    end
    return out
end

---------------------------------------------------------------------------
-- F3 Klassenzauber
---------------------------------------------------------------------------

local function PlayerClass()
    local ok, _, token = pcall(UnitClass, "player")
    if ok and not Core.IsSecret(token) and type(token) == "string" then return token end
    return nil
end

-- Zweite Hälfte der Volksmaske eines Klassenzaubers (Feld raceMasksHi neben den Klassenzaubern; Bit 32–63, die
-- Himmelsgeborenen) → Zahl | nil (keine: die Maske schließt kein Volk aus oder die Hälfte ist 0)
local function RaceMaskHi(class, id)
    local t = ns.ClientTables and ns.ClientTables.classSpells
    local byClass = type(t) == "table" and type(t.raceMasksHi) == "table" and t.raceMasksHi[class] or nil
    return type(byClass) == "table" and Num(byClass[id]) or nil
end

local function SpellEntry(class, id, e)
    return { id = id, class = class, level = Num(e[1]) or 0, base = Num(e[2]) or id, rank = Num(e[3]) or 0,
        raceMask = Num(e[4]) or 0, raceMaskHi = RaceMaskHi(class, id), pet = Num(e[5]) == 1 or nil, teaches = Num(e[6]),
        triggered = Num(e[5]) == 2 or nil, variant = Num(e[5]) == 3 or nil }
end

-- Kennung je Volk laut ChrRaces.ClientFileString (Prüfung aller Module vom 05.12.2026, P3-ezCore-28; Leitlinien 2,
-- 10 und 12): erzeugt statt der Handliste – tools/wago_ausliefern.lua (A.RaceTokens) schreibt sie neben die
-- Klassenzauber (Wissen/Client/ClassSpells.lua, Feld raceTokens; dieselben Völker wie raceBits). Die Kennung ist der
-- zweite Wert von UnitRace, für Untote „Scourge“ (eine Schreibweise; den Ersatzschlüssel „Undead“ gibt es nicht mehr).
--   ClientData.RACE_TOKENS[Volk-ID] = Kennung      ClientData.RACE_IDS[Kennung] = Volk-ID (bei mehreren IDs die kleinste,
--   etwa Pandaren 24)   ClientData.RaceToken(id) → Kennung | nil   ClientData.RaceID(kennung) → Volk-ID | nil
ClientData.RACE_TOKENS, ClientData.RACE_IDS = {}, {}
do
    local t = ns.ClientTables and ns.ClientTables.classSpells
    local ids = {}
    for race, token in pairs(type(t) == "table" and type(t.raceTokens) == "table" and t.raceTokens or {}) do
        if Num(race) and type(token) == "string" and token ~= "" then
            ClientData.RACE_TOKENS[Num(race)] = token
            ids[#ids + 1] = Num(race)
        end
    end
    table.sort(ids)
    for _, race in ipairs(ids) do
        local token = ClientData.RACE_TOKENS[race]
        if ClientData.RACE_IDS[token] == nil then ClientData.RACE_IDS[token] = race end
    end
end

function ClientData.RaceToken(race)
    race = Num(race)
    return race and ClientData.RACE_TOKENS[race] or nil
end

function ClientData.RaceID(token, faction)
    if Core.IsSecret(token) or type(token) ~= "string" then return nil end
    if faction ~= nil and not Core.IsSecret(faction) and ClientData.RaceBySide then
        return ClientData.RaceBySide(token, faction) or ClientData.RACE_IDS[token]
    end
    return ClientData.RACE_IDS[token]
end

-- Fraktion je Volk laut ChrRaces.Alliance (Feld raceSides neben den Klassenzaubern; 0 Allianz, 1 Horde) und die
-- Völker je Kennung: Die Himmelsgeborenen 95 (Allianz) und 96 (Horde) teilen sich die Kennung „Skyborne“ (19.12.2026,
-- A1-4c). ClientData.RaceID(kennung, fraktion?) nimmt bei mehreren Völkern das der Fraktion („Alliance“/„Horde“ wie
-- UnitFactionGroup), sonst wie bisher das mit der kleinsten ID.
ClientData.RACE_SIDES = {}
ClientData.SIDE_OF_FACTION = { Alliance = 0, Horde = 1 }
do
    local t = ns.ClientTables and ns.ClientTables.classSpells
    for race, side in pairs(type(t) == "table" and type(t.raceSides) == "table" and t.raceSides or {}) do
        if Num(race) and Num(side) then ClientData.RACE_SIDES[Num(race)] = Num(side) end
    end
end

function ClientData.RaceBySide(token, faction)
    local side = type(faction) == "string" and ClientData.SIDE_OF_FACTION[faction] or nil
    if side == nil then return nil end
    local best
    for race, t in pairs(ClientData.RACE_TOKENS) do
        if t == token and ClientData.RACE_SIDES[race] == side and (not best or race < best) then best = race end
    end
    return best
end

function ClientData.PlayerRace()
    local ok, _, file, id = pcall(UnitRace, "player")
    if not ok then return nil end
    if not Core.IsSecret(id) and Num(id) and Num(id) > 0 then return Num(id) end
    if not Core.IsSecret(file) and type(file) == "string" then
        -- ohne Zahl: bei geteilter Kennung entscheidet die Fraktion (A1-4c), sonst die kleinste ID
        local okF, faction = pcall(UnitFactionGroup, "player")
        faction = okF and not Core.IsSecret(faction) and faction or nil
        return ClientData.RaceBySide(file, faction) or ClientData.RACE_IDS[file]
    end
    return nil
end

-- Bit eines Volks in den Volksmasken (RaceMask) laut ChrRaces.PlayableRaceBit (wago.tools, Produkt wowf, Build
-- 1.60.1.70938; tools/daten/wago/klassen.lua, Feld bit – ezCore/Tests/review454_test.lua gleicht ab). Nur bei den
-- klassischen Völkern 1 bis 11 (und 22, 24 bis 32) ist es Volk-ID minus 1; Dunkeleisenzwerge bis Mechagnome, Dracthyr,
-- Irdene, Haranir und die Himmelsgeborenen weichen ab. Bit 32 und 33 (Himmelsgeborene 95 und 96) stehen in der zweiten
-- Hälfte der Maske (SkillLineAbility.RaceMasks_1, Feld raceMasksHi; seit dem 19.12.2026, A1-4a – vorher schloss jede
-- Maske, die Völker ausschließt, sie mit aus: die Allianz-Teleporte der Magier fehlten dem Volk 95). Völker ohne
-- spielbares Bit fehlen (Welle 27, Paket kern/review-454, Fund 6 des Reviews).
-- Welle 27 (Paket kern/ausgeloeste-zauber, Fund c des Reviews vor dem Merge von kern/review-454; Leitlinie 10): erzeugt
-- statt Handliste – tools/wago_ausliefern.lua (A.RaceBits) schreibt die Bits aus klassen.lua (races[ID].bit) neben die
-- Klassenzauber (Wissen/Client/ClassSpells.lua, Feld raceBits). Fehlt die Tabelle, ist die Liste leer: dann gelten alle
-- Zauber für jedes Volk (ClientData.RaceAllows).
ClientData.RACE_BITS = {}
do
    local t = ns.ClientTables and ns.ClientTables.classSpells
    for race, b in pairs(type(t) == "table" and type(t.raceBits) == "table" and t.raceBits or {}) do
        if Num(race) and Num(b) then ClientData.RACE_BITS[Num(race)] = Num(b) end
    end
end

function ClientData.RaceBit(race)
    race = Num(race)
    return race and ClientData.RACE_BITS[race] or nil
end

-- Kraft je Klasse laut ChrClasses.DisplayPower (Prüfung aller Module vom 05.12.2026, P3-ezGear-10; Leitlinien 2 und 10):
-- tools/wago_ausliefern.lua (A.ClassPower) schreibt sie aus klassen.lua (classes[Klasse].power) neben die Klassenzauber
-- (Wissen/Client/ClassSpells.lua, Feld classPower). Daraus die eine Menge der Klassen mit Mana (Kraft 0 =
-- Enum.PowerType.Mana) – vorher stand sie zweimal von Hand (KnowledgeData.MANA_CLASSES, ezGear Value.MANA_CLASSES); beide
-- leiten jetzt hierher. Fehlt die Tabelle, gilt der Stand des Builds 1.60.1.71309 (MANA_CLASSES_FALLBACK).
ClientData.CLASS_POWER = {}
ClientData.MANA_CLASSES = {}
ClientData.MANA_CLASSES_FALLBACK = { PALADIN = true, HUNTER = true, PRIEST = true, SHAMAN = true, MAGE = true, WARLOCK = true,
    DRUID = true }
do
    local t = ns.ClientTables and ns.ClientTables.classSpells
    for class, power in pairs(type(t) == "table" and type(t.classPower) == "table" and t.classPower or {}) do
        if type(class) == "string" and Num(power) then ClientData.CLASS_POWER[class] = Num(power) end
    end
    local enum = rawget(_G, "Enum")
    local mana = type(enum) == "table" and type(enum.PowerType) == "table" and Num(enum.PowerType.Mana) or 0
    if next(ClientData.CLASS_POWER) then
        for class, power in pairs(ClientData.CLASS_POWER) do
            if power == mana then ClientData.MANA_CLASSES[class] = true end
        end
    else
        for class in pairs(ClientData.MANA_CLASSES_FALLBACK) do ClientData.MANA_CLASSES[class] = true end
    end
end

-- Kraft einer Klasse (Kürzel wie „PALADIN“) laut Client-Tabellen | nil
function ClientData.ClassPower(class)
    return type(class) == "string" and ClientData.CLASS_POWER[class] or nil
end

-- Steht Bit n (0–31) in einer 32-Bit-Hälfte? Vorzeichenbehaftet aus der Tabelle; ohne bit-Bibliothek (Tests ohne bit)
local function HalfHasBit(mask, n)
    if mask < 0 then mask = mask + 4294967296 end
    return math.floor(mask / 2 ^ n) % 2 == 1
end

-- Gilt ein Eintrag (oder eine Volksmaske) für dieses Volk? Ohne Maske (0, -1) bzw. ohne bekanntes Volk (oder ohne
-- spielbares Bit): ja. maskeHoch (oder eintrag.raceMaskHi): die zweite Hälfte der Maske für Völker mit Bit 32–63 (die
-- Himmelsgeborenen; A1-4a). Mit zweiter Hälfte gilt jede Hälfte für sich – auch eine Maske 0 mit zweiter Hälfte (nur
-- diese Völker); „alle“ ist dann 0/0 oder -1/-1. Ohne zweite Hälfte bleibt es beim alten Verhalten: Ein Volk mit Bit
-- ab 32 fällt bei jeder Maske, die Völker ausschließt, heraus (etwa die Volksmasken der Ausrüstung, GearFits –
-- ItemSparse.AllowableRace_1 liefert der Index nicht; im Build 1.60.1.71427 trägt kein Kandidat eine Fraktionsmaske).
function ClientData.RaceAllows(entryOrMask, race, maskHi)
    local isEntry = type(entryOrMask) == "table"
    local mask = Num(isEntry and entryOrMask.raceMask or (not isEntry and entryOrMask) or nil)
    local hi = Num(isEntry and entryOrMask.raceMaskHi or maskHi)
    local bitPos = ClientData.RaceBit(race)
    if not bitPos then return true end
    if hi == nil or hi == 0 then
        if not mask or mask == 0 or mask == -1 then return true end
        if bitPos >= 32 then return false end
        return HalfHasBit(mask, bitPos)
    end
    mask = mask or 0
    if mask == -1 and hi == -1 then return true end
    if bitPos >= 32 then return HalfHasBit(hi, bitPos - 32) end
    return HalfHasBit(mask, bitPos)
end

-- Darf ein Volk diesen Klassenzauber lernen? Volksmaske laut Klassenzauber-Tabelle (ClientData.ClassSpell, RaceAllows);
-- volk ohne Angabe: dein Volk (ClientData.PlayerRace). Ohne Tabelle, ohne Eintrag oder ohne bekanntes Volk: ja (dann
-- entscheidet, ob der Zauber gelernt ist). Eine Stelle für ezHeals Vorlagen (Volkszauber der Priester, Prüfung vom
-- 15.12.2026, P4-ezHeal-01) und ezBuffs lange Selbst-Buffs (P3-ezBuff-07). → true | false
function ClientData.RaceAllowsSpell(spellID, race, class)
    local entry = ClientData.ClassSpell(spellID, class)
    if type(entry) ~= "table" then return true end
    if race == nil then race = ClientData.PlayerRace() end
    return ClientData.RaceAllows(entry, race)
end

function ClientData.ClassSpell(spellID, class)
    spellID = Id(spellID)
    local data = spellID and ClientData.Table("classSpells")
    if not data then return nil end
    if class then
        local e = type(data[class]) == "table" and data[class][spellID]
        return e and SpellEntry(class, spellID, e) or nil
    end
    for _, token in ipairs(Core.SortedKeys and Core.SortedKeys(data) or {}) do
        local e = type(data[token]) == "table" and data[token][spellID]
        if e then return SpellEntry(token, spellID, e) end
    end
    return nil
end

function ClientData.ClassSpells(class, fromLevel, toLevel, race)
    class = class or PlayerClass()
    local data = ClientData.Table("classSpells")
    local list = {}
    local spells = data and class and data[class]
    if type(spells) ~= "table" then return list end
    fromLevel, toLevel = Num(fromLevel), Num(toLevel)
    for id, e in pairs(spells) do
        local level = Num(e[1]) or 0
        if (not fromLevel or level > fromLevel) and (not toLevel or level <= toLevel)
            and (race == nil or ClientData.RaceAllows(Num(e[4]), race, RaceMaskHi(class, id))) then
            list[#list + 1] = SpellEntry(class, id, e)
        end
    end
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.id < b.id
    end)
    return list
end

---------------------------------------------------------------------------
-- F4 Schlösser
---------------------------------------------------------------------------

function ClientData.LockSkill(lockID)
    lockID = Id(lockID)
    local data = lockID and ClientData.Table("locks")
    local list = data and type(data.locks) == "table" and data.locks[lockID]
    if type(list) ~= "table" then return nil end
    local out = {}
    for _, e in ipairs(list) do
        local lockType = Num(e[1])
        local line = lockType and type(data.types) == "table" and Num(data.types[lockType])
        if line then
            out[#out + 1] = { lockType = lockType, skillLine = line, kind = ClientData.LOCK_KIND[line], skill = Num(e[2]) or 0 }
        end
    end
    return #out > 0 and out or nil
end

function ClientData.ItemLockSkill(itemID)
    itemID = Id(itemID)
    local data = itemID and ClientData.Table("locks")
    local lockID = data and type(data.items) == "table" and data.items[itemID]
    return lockID and ClientData.LockSkill(lockID) or nil
end

-- Welle 27 (Paket kern/sammel-fertigkeit, F4 b): alle Schloss-Stufen einer Art und die Schlösser je Stufe. Ein
-- Spielobjekt verlangt immer eine dieser Stufen (sein Schloss steht in der Tabelle) – damit grenzt Core.Gathering.Required
-- die eigene Beobachtung ein. Arbeitsspeicher je Art, einmal gebaut.
local stagesOf = {}
local function StagesOf(kind)
    local hit = stagesOf[kind]
    if hit then return hit end
    hit = { list = {}, locks = {} }
    local data = ClientData.Table("locks")
    local types = data and type(data.types) == "table" and data.types or {}
    for lockID, list in pairs(data and type(data.locks) == "table" and data.locks or {}) do
        for _, e in ipairs(type(list) == "table" and list or {}) do
            local line = Num(e[1]) and Num(types[Num(e[1])])
            local skill = Num(e[2])
            if line and skill and ClientData.LOCK_KIND[line] == kind then
                if not hit.locks[skill] then
                    hit.locks[skill] = {}
                    hit.list[#hit.list + 1] = skill
                end
                table.insert(hit.locks[skill], lockID)
            end
        end
    end
    table.sort(hit.list)
    for _, ids in pairs(hit.locks) do table.sort(ids) end
    if data then stagesOf[kind] = hit end
    return hit
end

-- → { Stufe … } aufsteigend (Kopie) für kind = "lockpicking" | "herb" | "mining" | "fishing"; leer ohne Tabelle
function ClientData.LockStages(kind)
    local out = {}
    for i, v in ipairs(StagesOf(kind).list) do out[i] = v end
    return out
end

-- → { Schloss … } aufsteigend (Kopie) mit genau dieser Stufe, oder nil
function ClientData.LocksAt(kind, skill)
    skill = Num(skill)
    local ids = skill and StagesOf(kind).locks[skill]
    if not ids then return nil end
    local out = {}
    for i, v in ipairs(ids) do out[i] = v end
    return out
end

---------------------------------------------------------------------------
-- F5 Flugpunkte
---------------------------------------------------------------------------

local function Node(id, n)
    return { id = id, continent = Num(n[1]), x = Num(n[2]), y = Num(n[3]), alliance = n[4] == 1, horde = n[5] == 1 }
end

function ClientData.TaxiNode(id)
    id = Id(id)
    local data = id and ClientData.Table("taxi")
    local n = data and type(data.nodes) == "table" and data.nodes[id]
    return type(n) == "table" and Node(id, n) or nil
end

-- fraktion: "Alliance" | "Horde" | nil (beide)
function ClientData.TaxiNodes(continent, faction)
    local data = ClientData.Table("taxi")
    local list = {}
    continent = Num(continent)
    for id, n in pairs(data and data.nodes or {}) do
        local node = Node(id, n)
        if (not continent or node.continent == continent)
            and (faction == nil or (faction == "Alliance" and node.alliance) or (faction == "Horde" and node.horde)) then
            list[#list + 1] = node
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

function ClientData.TaxiPaths(from)
    from = Id(from)
    local data = from and ClientData.Table("taxi")
    local list = {}
    for _, p in ipairs(data and data.paths or {}) do
        if p[1] == from then list[#list + 1] = { to = p[2], cost = Num(p[3]) or 0, length = Num(p[4]) } end
    end
    return list
end

-- Flugpunkte, zu denen eine Strecke führt (Nachtruhe 62/63 und der Seuchenwaldturm 84 haben nur Strecken hinaus)
function ClientData.TaxiArrivals()
    local data = ClientData.Table("taxi")
    local set = {}
    for _, p in ipairs(data and data.paths or {}) do
        if p[2] and p[1] ~= p[2] then set[p[2]] = true end
    end
    return set
end

function ClientData.TaxiCost(from, to)
    to = Id(to)
    for _, p in ipairs(ClientData.TaxiPaths(from)) do
        if p.to == to then return p.cost end
    end
    return nil
end

-- Einmal je Tabelle zugeordnet: die geschätzte Flugzeit fragt sie für jede gemessene Strecke (Core.Flights.Speed).
local lengthsOf, lengths
function ClientData.TaxiLength(from, to)
    from, to = Id(from), Id(to)
    local data = from and to and ClientData.Table("taxi")
    if not data then return nil end
    if lengthsOf ~= data then
        lengthsOf, lengths = data, {}
        for _, p in ipairs(data.paths or {}) do
            local length = Num(p[4])
            if length then
                lengths[p[1]] = lengths[p[1]] or {}
                lengths[p[1]][p[2]] = lengths[p[1]][p[2]] or length
            end
        end
    end
    return lengths[from] and lengths[from][to] or nil
end

---------------------------------------------------------------------------
-- F9 Reagenzien, F10 Kategorien
---------------------------------------------------------------------------

function ClientData.Reagents(spellID)
    spellID = Id(spellID)
    local data = spellID and ClientData.Table("reagents")
    local list = data and type(data.reagents) == "table" and data.reagents[spellID]
    if type(list) ~= "table" then return nil end
    local out = {}
    for i, e in ipairs(list) do out[i] = { item = Num(e[1]), count = Num(e[2]) or 1 } end
    return out
end

function ClientData.Tools(spellID)
    spellID = Id(spellID)
    local data = spellID and ClientData.Table("reagents")
    local list = data and type(data.tools) == "table" and data.tools[spellID]
    if type(list) ~= "table" then return nil end
    local out = { categories = {}, items = {} }
    for _, e in ipairs(list) do
        if e[1] == 1 then out.categories[#out.categories + 1] = Num(e[2])
        elseif e[1] == 2 then out.items[#out.items + 1] = Num(e[2]) end
    end
    return out
end

-- Gegenstände, die eine Totem-Kategorie erfüllen: ihre eigenen (ItemSparse.TotemCategoryID, Feld totemItems) und die
-- der Kategorien, die sie laut TotemCategory mit erfüllen (Feld totemFits, etwa eine höhere Runenrute für eine niedrigere;
-- leer, solange der Erzeuger die Tabelle nicht hatte) → { Gegenstand … } (ohne Doppelte)
local function CategoryItems(data, cat)
    local totems = type(data.totemItems) == "table" and data.totemItems or {}
    local fits = type(data.totemFits) == "table" and data.totemFits[cat]
    local out, seen = {}, {}
    local cats = { cat }
    for _, other in ipairs(type(fits) == "table" and fits or {}) do cats[#cats + 1] = other end
    for _, c in ipairs(cats) do
        local items = totems[c]
        for _, item in ipairs(type(items) == "table" and items or {}) do
            item = Num(item)
            if item and not seen[item] then
                seen[item] = true
                out[#out + 1] = item
            end
        end
    end
    return out
end

-- Rückwärts-Suche (14.12.2026, für ezBags „Platz schaffen“, P3-ezBag-02): Zauber, die einen Gegenstand als Reagenz
-- (SpellReagents) oder als Werkzeug brauchen – als Gegenstand (SpellTotems Art 2) oder über seine Totem-Kategorie
-- (Art 1; Gegenstände je Kategorie laut ItemSparse.TotemCategoryID im Feld totemItems, etwa die Spitzhacke 2901 für
-- Bergbau 2575, dazu seit 15.12.2026 die erfüllenden Kategorien aus totemFits – CategoryItems). Einmal je Tabelle
-- aufgebaut wie TaxiLength.
local reagentSpellsOf, reagentSpells
function ClientData.ReagentSpells(itemID)
    itemID = Id(itemID)
    local data = itemID and ClientData.Table("reagents")
    if not data then return nil end
    if reagentSpellsOf ~= data then
        reagentSpellsOf, reagentSpells = data, {}
        local seen = {}
        local function Add(item, spell)
            item, spell = Num(item), Num(spell)
            if not (item and spell) then return end
            seen[item] = seen[item] or {}
            if seen[item][spell] then return end
            seen[item][spell] = true
            reagentSpells[item] = reagentSpells[item] or {}
            table.insert(reagentSpells[item], spell)
        end
        for spell, list in pairs(type(data.reagents) == "table" and data.reagents or {}) do
            for _, e in ipairs(type(list) == "table" and list or {}) do Add(e[1], spell) end
        end
        for spell, list in pairs(type(data.tools) == "table" and data.tools or {}) do
            for _, e in ipairs(type(list) == "table" and list or {}) do
                if e[1] == 2 then Add(e[2], spell)
                elseif e[1] == 1 then
                    for _, item in ipairs(CategoryItems(data, e[2])) do Add(item, spell) end
                end
            end
        end
        for _, list in pairs(reagentSpells) do table.sort(list) end
    end
    local list = reagentSpells[itemID]
    if not list then return nil end
    local out = {}
    for i, spell in ipairs(list) do out[i] = spell end
    return out
end

-- Rückwärts-Suche der Berufe (15.12.2026, für ezBags „Platz schaffen“ und „Tasche voll“; Entscheidung des Nutzers vom
-- 14.12.2026 „Ja, schützen (Empfohlen)“): Fertigkeitslinien, deren Rezepte einen Gegenstand als Werkzeug brauchen
-- (Feld lineTools: SpellTotems der Rezepte wie Recipes.lua, als Gegenstand oder über die Totem-Kategorie samt
-- erfüllenden) → { Linie … } aufsteigend oder nil – etwa Schmiedekunst 164 für den Schmiedehammer 5956. Einmal je
-- Tabelle aufgebaut.
local toolLinesOf, toolLines
function ClientData.ToolLines(itemID)
    itemID = Id(itemID)
    local data = itemID and ClientData.Table("reagents")
    if not data then return nil end
    if toolLinesOf ~= data then
        toolLinesOf, toolLines = data, {}
        local seen = {}
        local function Add(item, line)
            item, line = Num(item), Num(line)
            if not (item and line) then return end
            seen[item] = seen[item] or {}
            if seen[item][line] then return end
            seen[item][line] = true
            toolLines[item] = toolLines[item] or {}
            table.insert(toolLines[item], line)
        end
        for line, list in pairs(type(data.lineTools) == "table" and data.lineTools or {}) do
            for _, e in ipairs(type(list) == "table" and list or {}) do
                if e[1] == 2 then Add(e[2], line)
                elseif e[1] == 1 then
                    for _, item in ipairs(CategoryItems(data, e[2])) do Add(item, line) end
                end
            end
        end
        for _, list in pairs(toolLines) do table.sort(list) end
    end
    local list = toolLines[itemID]
    if not list then return nil end
    local out = {}
    for i, line in ipairs(list) do out[i] = line end
    return out
end

function ClientData.Category(spellID)
    spellID = Id(spellID)
    local data = spellID and ClientData.Table("categories")
    local e = data and type(data.spells) == "table" and data.spells[spellID]
    if type(e) ~= "table" then return nil end
    return Num(e[1]) or 0, Num(e[2]) or 0
end

function ClientData.SharedCooldown(spellID)
    spellID = Id(spellID)
    local cat = spellID and ClientData.Category(spellID)
    local list = {}
    if not cat or cat == 0 then return list end
    for id, e in pairs(ClientData.Table("categories").spells) do
        if id ~= spellID and e[1] == cat then list[#list + 1] = id end
    end
    table.sort(list)
    return list
end

function ClientData.CategoryInfo(category)
    category = Id(category)
    local data = category and ClientData.Table("categories")
    local e = data and type(data.categories) == "table" and data.categories[category]
    if type(e) ~= "table" then return nil end
    return { charges = Num(e[1]) or 0, chargeTime = Num(e[2]) or 0 }
end

---------------------------------------------------------------------------
-- A75 Fläschchen und Elixiere, Waffenzauber
---------------------------------------------------------------------------

local function Consumable(e)
    return { kind = ClientData.CONSUMABLE_KIND[e[1]], level = Num(e[2]) or 0, spell = Num(e[3]) or 0 }
end

function ClientData.Consumable(itemID)
    itemID = Id(itemID)
    local data = itemID and ClientData.Table("consumables")
    local e = data and data[itemID]
    return type(e) == "table" and Consumable(e) or nil
end

function ClientData.Consumables(kind)
    local out = {}
    for id, e in pairs(ClientData.Table("consumables") or {}) do
        local c = Consumable(e)
        if c.kind and (kind == nil or c.kind == kind) then out[id] = c end
    end
    return out
end

-- Satt-Zauber laut Client-Tabellen (15.12.2026, P3-ezCore-21; Wissen/Client/BuffAuras.lua, Feld wellFed): jeder Zauber
-- „Well Fed“ und die Werte-Buffs, die Essen und Trinken auslösen → { Zauber … } aufsteigend (die Tabelle selbst, nur
-- lesen) | nil ohne Tabelle. Leser: Spells.BUFFS.wellFed (SpellData.lua).
function ClientData.WellFedSpells()
    local data = ClientData.Table("buffAuras")
    local list = data and data.wellFed
    if type(list) ~= "table" or #list == 0 then return nil end
    return list
end

-- Wen trifft eine Gruppenfassung? (15.12.2026, P3-ezBuff-04; Wissen/Client/BuffAuras.lua, Feld groups) → "raid" (alle im
-- Schlachtzug im Umkreis um den Wirker: Arkane Brillanz, Gebete, Gabe der Wildnis), "class" (alle im Schlachtzug derselben
-- Klasse: Große Segen) oder nil (unbekannt), Radius in Metern. Leser: ezBuff (Check.MarkGroupSpells).
ClientData.GROUP_SCOPE = { [1] = "raid", [2] = "class" }
function ClientData.BuffGroupScope(spellID)
    spellID = Id(spellID)
    local data = spellID and ClientData.Table("buffAuras")
    local e = data and type(data.groups) == "table" and data.groups[spellID]
    if type(e) ~= "table" then return nil end
    local scope = ClientData.GROUP_SCOPE[Num(e[1]) or 0]
    if not scope then return nil end
    return scope, Num(e[2])
end

-- Wirkung der Aura eines Fläschchens oder Elixiers (15.12.2026, P3-ezBuff-03; Wissen/Client/BuffAuras.lua, Feld effects)
-- → { "Aura-Art:Wert" … } (SpellEffect 6: EffectAura und EffectMiscValue_0, aufsteigend; die Tabelle selbst, nur lesen)
-- | nil (unbekannt). Zwei Elixiere mit einem gemeinsamen Paar gelten für ezBuff als „dieselbe Wirkung“ (Näherung).
function ClientData.ElixirEffects(spellID)
    spellID = Id(spellID)
    local data = spellID and ClientData.Table("buffAuras")
    local list = data and type(data.effects) == "table" and data.effects[spellID]
    if type(list) ~= "table" or #list == 0 then return nil end
    return list
end

function ClientData.EnchantOfSpell(spellID)
    spellID = Id(spellID)
    local data = spellID and ClientData.Table("enchants")
    return data and type(data.spells) == "table" and Num(data.spells[spellID]) or nil
end

function ClientData.EnchantInfo(enchantID)
    enchantID = Id(enchantID)
    local data = enchantID and ClientData.Table("enchants")
    local e = data and type(data.enchants) == "table" and data.enchants[enchantID]
    if type(e) ~= "table" then return nil end
    return { duration = Num(e[1]) or 0, charges = Num(e[2]) or 0 }
end

function ClientData.EnchantDuration(spellID)
    local info = ClientData.EnchantInfo(ClientData.EnchantOfSpell(spellID))
    return info and info.duration > 0 and info.duration or nil
end

function ClientData.EnchantFit(spellID)
    spellID = Id(spellID)
    local data = spellID and ClientData.Table("enchants")
    local f = data and type(data.fit) == "table" and data.fit[spellID]
    if type(f) ~= "table" then return nil end
    return { itemClass = Num(f[1]) or -1, subclassMask = Num(f[2]) or 0, invTypeMask = Num(f[3]) or 0 }
end

---------------------------------------------------------------------------
-- Rezepte: Produkt, Zutaten, Lehrgegenstand (24.11.2026)
---------------------------------------------------------------------------

-- „Linie:Produkt:Anzahl:GegenstandxAnzahl,…:Lehrgegenstand@Fertigkeit,…“ (tools/wago_ausliefern.lua, A.RecipeItems;
-- „@Fertigkeit“ seit 15.12.2026 und nur bei Lehrgegenständen mit Lernstufe)
local function ReadRecipe(id, text)
    if type(text) ~= "string" then return nil end
    local line, product, count, reagents, items = text:match("^(%d+):(%d+):(%d+):([^:]*):([^:]*)$")
    if not line then return nil end
    local out = { id = id, line = tonumber(line), product = tonumber(product), count = tonumber(count), reagents = {},
        items = {}, skills = {} }
    if out.product == 0 then out.product = nil end
    for item, n in reagents:gmatch("(%d+)x(%d+)") do
        out.reagents[#out.reagents + 1] = { item = tonumber(item), count = tonumber(n) }
    end
    for item, rank in items:gmatch("(%d+)@?(%d*)") do
        item = tonumber(item)
        out.items[#out.items + 1] = item
        if rank ~= "" and tonumber(rank) > 0 then out.skills[item] = tonumber(rank) end
    end
    return out
end

function ClientData.Recipe(recipeID)
    recipeID = Id(recipeID)
    local data = recipeID and ClientData.Table("recipeItems")
    return data and ReadRecipe(recipeID, data[recipeID]) or nil
end

-- Lernstufe laut Lehrgegenstand (P3-ezCraft-04): Hat ein Rezept mehrere mit verschiedenen Stufen (Build 1.60.1.71427: 23664,
-- 23665, 23706), gilt die des genannten Gegenstands (Knowledge.RecipeItem), sonst die kleinste. → Fertigkeit, Gegenstand | nil
function ClientData.RecipeSkill(recipeID, itemID)
    local r = ClientData.Recipe(recipeID)
    if not r then return nil end
    itemID = Id(itemID)
    if itemID and r.skills[itemID] then return r.skills[itemID], itemID end
    local best, of
    for _, item in ipairs(r.items) do
        local rank = r.skills[item]
        if rank and (not best or rank < best) then best, of = rank, item end
    end
    return best, of
end

-- Verzeichnis Produkt » Rezepte, Zutat » Rezepte, Lehrgegenstand » Rezept: einmal je Sitzung beim ersten Nachschlagen
local index, indexOf
local function RecipeIndex()
    local data = ClientData.Table("recipeItems")
    if not data then return nil end
    if index and indexOf == data then return index end
    local ix = { product = {}, reagent = {}, taught = {} }
    for id, text in pairs(data) do
        local r = ReadRecipe(id, text)
        if r then
            if r.product then
                ix.product[r.product] = ix.product[r.product] or {}
                table.insert(ix.product[r.product], id)
            end
            for _, e in ipairs(r.reagents) do
                ix.reagent[e.item] = ix.reagent[e.item] or {}
                ix.reagent[e.item][id] = e.count
            end
            for _, item in ipairs(r.items) do
                -- lehrt ein Gegenstand mehrere Rezepte, gilt das mit der kleinsten ID (Reihenfolge von pairs ist zufällig)
                if not ix.taught[item] or id < ix.taught[item] then ix.taught[item] = id end
            end
        end
    end
    local stages = ClientData.Table("recipes") or {}
    local function Learn(id)
        local e = stages[id]
        return type(e) == "table" and Num(e[2]) or 0
    end
    for _, list in pairs(ix.product) do
        table.sort(list, function(a, b)
            local la, lb = Learn(a), Learn(b)
            if la ~= lb then return la < lb end
            return a < b
        end)
    end
    index, indexOf = ix, data
    return ix
end

function ClientData.RecipesOf(itemID)
    itemID = Id(itemID)
    local ix = itemID and RecipeIndex()
    local out = {}
    for i, id in ipairs(ix and ix.product[itemID] or {}) do out[i] = id end
    return out
end

function ClientData.RecipesUsing(itemID)
    itemID = Id(itemID)
    local ix = itemID and RecipeIndex()
    local out = {}
    for id, count in pairs(ix and ix.reagent[itemID] or {}) do out[id] = count end
    return out
end

function ClientData.RecipeTaughtBy(itemID)
    itemID = Id(itemID)
    local ix = itemID and RecipeIndex()
    return ix and ix.taught[itemID] or nil
end

---------------------------------------------------------------------------
-- Gebiete: Zonenstufen, Dungeoneingänge (24.11.2026)
---------------------------------------------------------------------------

local function ReadZone(area, e)
    if type(e) ~= "table" then return nil end
    return { area = area, continent = Num(e[1]), from = Num(e[2]), to = Num(e[3]), count = Num(e[4]) or 0 }
end

local function ReadEntrance(map, e)
    if type(e) ~= "table" then return nil end
    return { map = map, continent = Num(e[1]), x = Num(e[2]), y = Num(e[3]) }
end

local function AreaData(field)
    local data = ClientData.Table("areas")
    return data and type(data[field]) == "table" and data[field] or nil
end

function ClientData.Zone(area)
    area = Id(area)
    local zones = area and AreaData("zones")
    return zones and ReadZone(area, zones[area]) or nil
end

function ClientData.Zones()
    local out = {}
    for area, e in pairs(AreaData("zones") or {}) do out[area] = ReadZone(area, e) end
    return out
end

function ClientData.Entrance(mapID)
    mapID = Id(mapID)
    local list = mapID and AreaData("entrances")
    return list and ReadEntrance(mapID, list[mapID]) or nil
end

function ClientData.Entrances()
    local out = {}
    for map, e in pairs(AreaData("entrances") or {}) do out[map] = ReadEntrance(map, e) end
    return out
end

---------------------------------------------------------------------------
-- Erwartungswerte je Stufe (ExpectedStat)
---------------------------------------------------------------------------

function ClientData.Expected(level)
    level = Id(level)
    local data = level and ClientData.Table("expected")
    local armor, health = data and data.armor, data and data.health
    if type(armor) ~= "table" or type(health) ~= "table" or #armor == 0 then return nil end
    level = math.max(1, math.min(math.floor(level), #armor))
    if not (Num(armor[level]) and Num(health[level])) then return nil end
    local out = { level = level, armor = armor[level], health = health[level] }
    for _, key in ipairs({ "creatureHealth", "creatureDps", "creatureArmor" }) do
        local list = data[key]
        if type(list) == "table" then out[key] = Num(list[level]) end
    end
    -- Gesundheit je Ausdauer führt die Spieltabelle nur bis zur Höchststufe: darüber gilt die höchste
    local hp = data.hpPerSta
    if type(hp) == "table" and #hp > 0 then out.hpPerSta = Num(hp[math.min(level, #hp)]) end
    return out
end

-- Erfahrung von Stufe level bis level + 1 laut Spieltabelle xp (P3-ezCore-11) → Zahl oder nil
function ClientData.XPToNext(level)
    level = Id(level)
    local data = level and ClientData.Table("expected")
    local list = data and data.xpToLevel
    if type(list) ~= "table" then return nil end
    local v = Num(list[math.floor(level)])
    return v and v > 0 and v or nil
end

function ClientData.RaceSpells(race)
    local data = ClientData.Table("raceSpells")
    if type(data) ~= "table" or type(data.races) ~= "table" or type(data.spells) ~= "table" then return nil end
    race = Id(race)
    local out = {}
    for _, spell in ipairs(race and data.races[race] or {}) do
        local e = data.spells[spell]
        if type(e) == "table" then
            local entry = { spell = spell, classMask = Num(e.classMask) or 0, effects = {}, other = {} }
            for _, x in ipairs(e.effects or {}) do
                entry.effects[#entry.effects + 1] = { key = x.key, percent = x.percent, value = x.value, power = x.power }
            end
            for _, x in ipairs(e.other or {}) do
                entry.other[#entry.other + 1] = { aura = x.aura, value = x.value, misc = x.misc }
            end
            out[#out + 1] = entry
        end
    end
    table.sort(out, function(a, b) return a.spell < b.spell end)
    return out
end

-- Gegenstandseffekte und Setboni (30.11.2026, Paket 5): ein Zauber der Tabelle itemEffects als Kopie (Aufrufer dürfen sie
-- ändern) » { spell, effects, other, direct, duration, rate, triggers } | nil
local function ItemSpellEntry(data, spell)
    local e = spell and type(data.spells) == "table" and data.spells[spell]
    if type(e) ~= "table" then return nil end
    local out = { spell = spell, effects = {}, other = {}, direct = {}, triggers = {}, duration = Num(e.duration) }
    for _, x in ipairs(e.effects or {}) do
        -- skill: Fertigkeitslinie bei weaponSkill („+N <Waffenart>“, Paket 11; ohne sie meldete ezGear den Eintrag als
        -- „Nicht bewertet“ – gefunden bei der Prüfung der Leser am 01.12.2026)
        out.effects[#out.effects + 1] = { key = x.key, percent = x.percent, value = x.value, power = x.power, school = x.school,
            skill = x.skill }
    end
    for _, x in ipairs(e.other or {}) do out.other[#out.other + 1] = { aura = x.aura, value = x.value, misc = x.misc } end
    for _, x in ipairs(e.direct or {}) do
        out.direct[#out.direct + 1] = { effect = x.effect, value = x.value, school = x.school }
    end
    if type(e.rate) == "table" then
        out.rate = { chance = Num(e.rate.chance) or 0, ppm = Num(e.rate.ppm), mask = Num(e.rate.mask) or 0,
            icd = Num(e.rate.icd) or 0 }
    end
    for _, id in ipairs(e.triggers or {}) do out.triggers[#out.triggers + 1] = id end
    -- Auren auf den Gegner oder den Begleiter (Review Paket 5): nie eigene Werte
    out.foreign = {}
    for _, x in ipairs(e.foreign or {}) do
        out.foreign[#out.foreign + 1] = { aura = x.aura, value = x.value, misc = x.misc, target = x.target }
    end
    return out
end

function ClientData.ItemSpell(spell)
    local data = ClientData.Table("itemEffects")
    return type(data) == "table" and ItemSpellEntry(data, Id(spell)) or nil
end

function ClientData.ItemEffects(item)
    local data = ClientData.Table("itemEffects")
    if type(data) ~= "table" or type(data.items) ~= "table" then return nil end
    item = Id(item)
    local out = {}
    for _, e in ipairs(item and data.items[item] or {}) do
        if type(e) == "table" and e.kind and Num(e.spell) then
            out[#out + 1] = { kind = e.kind, spell = e.spell, cd = Num(e.cd), charges = Num(e.charges),
                effect = ItemSpellEntry(data, e.spell) }
        end
    end
    return out
end

function ClientData.ItemSet(set)
    local data = ClientData.Table("itemEffects")
    if type(data) ~= "table" or type(data.sets) ~= "table" then return nil end
    set = Id(set)
    local s = set and data.sets[set]
    if type(s) ~= "table" then return nil end
    local out = { set = set, items = {}, bonuses = {} }
    for _, id in ipairs(s.items or {}) do out.items[#out.items + 1] = id end
    for _, b in ipairs(s.bonuses or {}) do
        if type(b) == "table" and Num(b.threshold) and Num(b.spell) then
            out.bonuses[#out.bonuses + 1] = { threshold = b.threshold, spell = b.spell, effect = ItemSpellEntry(data, b.spell) }
        end
    end
    return out
end

-- Set eines Teils über die Teilelisten der Sets (einmal je Tabelle umgekehrt aufgebaut)
local setIndex, setIndexOf
function ClientData.ItemSetOf(item)
    local data = ClientData.Table("itemEffects")
    if type(data) ~= "table" or type(data.sets) ~= "table" then return nil end
    if setIndexOf ~= data then
        setIndex, setIndexOf = {}, data
        for set, s in pairs(data.sets) do
            for _, id in ipairs(type(s) == "table" and s.items or {}) do setIndex[id] = set end
        end
    end
    item = Id(item)
    return item and setIndex[item] or nil
end

-- Wirkungen eines Talent-Zaubers laut Auren für einen Rang (Kopf oben, Tabelle talentAuras)
function ClientData.TalentAuras(spell, rank)
    local data = ClientData.Table("talentAuras")
    local e = type(data) == "table" and type(data.spells) == "table" and data.spells[Id(spell) or -1] or nil
    if type(e) ~= "table" then return nil end
    rank = Num(rank)
    if rank and rank < 1 then return nil end   -- nicht gelernt (Review Paket 6)
    local function At(values)
        if type(values) ~= "table" or #values == 0 then return nil end
        local r = rank and math.max(1, math.min(#values, math.floor(rank))) or #values
        return Num(values[r])
    end
    local out = { stats = {}, conv = {}, kinds = {} }
    for _, s in ipairs(type(e.stats) == "table" and e.stats or {}) do
        local v = type(s) == "table" and type(s.key) == "string" and At(s.values) or nil
        if v and v ~= 0 then out.stats[#out.stats + 1] = { key = s.key, percent = s.percent and true or nil, value = v } end
    end
    for _, c in ipairs(type(e.conv) == "table" and e.conv or {}) do
        local v = type(c) == "table" and At(c.values) or nil
        if v and v ~= 0 then out.conv[#out.conv + 1] = { from = c.from, to = c.to, pct = v } end
    end
    for _, k in ipairs(type(e.kinds) == "table" and e.kinds or {}) do
        if type(k) == "string" then out.kinds[#out.kinds + 1] = k end
    end
    return out
end

---------------------------------------------------------------------------
-- Merkmale von Gegenständen und Sammelzauber (05.12.2026, Prüfung aller Module; Tabellen itemMarks, gatherSpells)
---------------------------------------------------------------------------

-- Liste der Tabelle als Menge (einmal je Tabelle gebildet; die Tabellen ändern sich in der Sitzung nicht)
local markSets = {}
local function MarkSet(field)
    local data = ClientData.Table("itemMarks")
    local list = type(data) == "table" and data[field] or nil
    if type(list) ~= "table" then return nil end
    local cached = markSets[field]
    if cached and cached.list == list then return cached.set end
    local set = {}
    for _, id in ipairs(list) do set[id] = true end
    markSets[field] = { list = list, set = set }
    return set
end

-- Laut Client nicht entzauberbar? → true | false (Tabelle da, Gegenstand nicht darin – heißt nur: kein Merkmal bekannt)
-- | nil (keine Tabelle oder kein Gegenstand). Nur Waffen und Rüstung grün bis violett; Teile ohne ItemSparse-Zeile im
-- Build stehen nie darin.
function ClientData.NoDisenchant(item)
    item = Id(item) or (type(item) == "string" and not Core.IsSecret(item) and Core.ItemID and Core.ItemID(item)) or nil
    local set = item and MarkSet("noDisenchant")
    if not set then return nil end
    return set[item] == true
end

-- Lehrt der Gegenstand laut Client einen Zauber (19.12.2026)? → true | false (Tabelle da, Gegenstand nicht darin) | nil
-- (keine Tabelle oder kein Gegenstand). Nur Gegenstände außerhalb der Klasse „Rezept“; Bücher und Rezepte (Klasse 9)
-- stehen nie darin.
function ClientData.Teaches(item)
    item = Id(item) or (type(item) == "string" and not Core.IsSecret(item) and Core.ItemID and Core.ItemID(item)) or nil
    local set = item and MarkSet("teach")
    if not set then return nil end
    return set[item] == true
end

-- Gelehrter Zauber eines lehrenden Gegenstands laut Client (19.12.2026, Feld teachSpell der Tabelle itemMarks) → Zauber |
-- nil (keine Tabelle, kein Gegenstand aus teach, Zauber nicht im Build oder nicht eindeutig). Wie ClientData.Teaches nur
-- außerhalb der Klasse „Rezept“; Bücher und Grimoires nennen ClientData.Table("spellBooks") bzw. ("petBooks").
function ClientData.TeachSpell(item)
    item = Id(item) or (type(item) == "string" and not Core.IsSecret(item) and Core.ItemID and Core.ItemID(item)) or nil
    local data = item and ClientData.Table("itemMarks")
    local map = type(data) == "table" and type(data.teachSpell) == "table" and data.teachSpell or nil
    local spell = map and Id(map[item]) or nil
    return spell and spell > 0 and spell or nil
end

-- Bibliotheksbücher laut Client → { Gegenstand … } aufsteigend (Kopie) oder nil ohne Tabelle
function ClientData.LibraryBooks()
    local data = ClientData.Table("itemMarks")
    local list = type(data) == "table" and data.books or nil
    if type(list) ~= "table" then return nil end
    local out = {}
    for i, id in ipairs(list) do out[i] = id end
    return out
end

-- Art der Beute eines gelernten Zaubers laut Client: Effect » MiscValue » Art. Kürschnern-Art (95): 0 Kürschnern, 1 Kräuter,
-- 2 Erz (1 und 2 auch an Leichen, Forevers „Kräutersammeln“ 1235236 und „Bergbau“ 1235230); Schloss öffnen (33): Schloss-
-- Art 2 Kräuterkunde, 3 Bergbau; Taschendiebstahl (71). Ingenieurskunst (95 mit 3) hat keine Art.
ClientData.GATHER_KIND = { [95] = { [0] = "skin", [1] = "herb", [2] = "mine" }, [33] = { [2] = "herb", [3] = "mine" },
    [71] = { any = "pick" } }

-- → { spell, kind, effect, misc, line } oder nil (kein Sammelzauber laut Tabelle, Art unbekannt, keine Tabelle)
function ClientData.GatherSpell(spell)
    spell = Id(spell)
    local data = spell and ClientData.Table("gatherSpells")
    local e = type(data) == "table" and data[spell] or nil
    if type(e) ~= "table" then return nil end
    local effect, misc, line = Num(e[1]), Num(e[2]), Num(e[3])
    local kinds = effect and ClientData.GATHER_KIND[effect]
    local kind = kinds and (kinds.any or kinds[misc or -1]) or nil
    if not kind then return nil end
    return { spell = spell, kind = kind, effect = effect, misc = misc, line = line }
end

---------------------------------------------------------------------------
-- Gestalt- und Haltungsseiten (15.12.2026, Prüfung aller Module vom 05.12.2026, P3-ezBars-02; Tabelle stancePages)
---------------------------------------------------------------------------

ClientData.KEYS[#ClientData.KEYS + 1] = "stancePages"

local function StanceData(class)
    local data = ClientData.Table("stancePages")
    if type(data) ~= "table" then return nil end
    class = class or PlayerClass()
    return type(class) == "string" and type(data[class]) == "table" and data[class] or {}
end

-- → { Seite … } aufsteigend: die Seiten 7–10, auf die Blizzard die Hauptleiste der Klasse (Standard: eigene) in einer
-- Gestalt oder Haltung wechselt; leer ohne solche Seite; nil ohne Tabelle
function ClientData.StancePages(class)
    local pages = StanceData(class)
    if not pages then return nil end
    local out = {}
    for page in pairs(pages) do
        if Num(page) then out[#out + 1] = Num(page) end
    end
    table.sort(out)
    return out
end

-- → { Zauber … } der Klasse, deren Gestalt bzw. Haltung die Hauptleiste auf diese Seite wechselt (nach ihrem Platz auf
-- Blizzards Haltungsleiste); leer, wenn keine; nil ohne Tabelle
function ClientData.StanceSpells(class, page)
    local pages = StanceData(class)
    if not pages then return nil end
    local out = {}
    for _, id in ipairs(type(pages[Num(page) or 0]) == "table" and pages[Num(page)] or {}) do out[#out + 1] = id end
    return out
end

-- → { spell, form (SpellShapeshiftForm.ID), page (Seite 7–10, 0 = keine eigene), order (Platz auf Blizzards
-- Haltungsleiste laut SpellShapeshift.StanceBarOrder, 0-basiert; nil ohne Zeile) } | nil (kein Klassenzauber mit Gestalt,
-- keine Tabelle). Der Platz zählt auch nicht gelernte Haltungen – im Spiel gilt GetShapeshiftFormInfo.
function ClientData.FormSpell(spell)
    spell = Id(spell)
    local t = Table("stancePages")
    local e = spell and t and type(t.spells) == "table" and t.spells[spell] or nil
    if type(e) ~= "table" then return nil end
    return { spell = spell, form = Num(e[1]), page = Num(e[2]) or 0, order = Num(e[3]) }
end

-- Gestalten, die einen Klassenzauber sperren (Prüfung vom 15.12.2026, P4-ezHeal-04; Feld excluded derselben Tabelle):
-- laut SpellShapeshift.ShapeshiftExclude_0 (Bit = Gestalt − 1), nur Gestalten der Klassen. Build 1.60.1.71427:
-- Schattengestalt (28) sperrt die Heilzauber des Priesters, Mondkingestalt (31) die des Druiden. Je Rang eine Zeile (die
-- Tabelle führt jeden Rang selbst). Katzen- und Bärengestalt sperren nicht über diese Spalte – ob der Client dort selbst
-- aus der Gestalt geht, ist ungeprüft.
local function ExcludedMask(spell)
    local t = Table("stancePages")
    if not (t and type(t.excluded) == "table") then return nil end
    return Num(t.excluded[spell]) or 0
end

-- Sperrt die Gestalt form (SpellShapeshiftForm.ID, wie GetShapeshiftFormID) den Zauber? → true | false | nil (keine
-- Tabelle bzw. kein Feld excluded)
function ClientData.FormExcludes(spell, form)
    spell, form = Id(spell), Num(form)
    if not spell then return nil end
    local mask = ExcludedMask(spell)
    if mask == nil then return nil end
    if not form or form < 1 or form > 32 then return false end
    return math.floor(mask / 2 ^ (form - 1)) % 2 == 1   -- ohne bit-Bibliothek (Tests ohne bit)
end

-- → { Gestalt … } aufsteigend, die den Zauber sperren (leer: keine) | nil (keine Tabelle bzw. kein Feld excluded)
function ClientData.ExcludingForms(spell)
    spell = Id(spell)
    local mask = spell and ExcludedMask(spell)
    if mask == nil then return nil end
    local out = {}
    for form = 1, 32 do
        if math.floor(mask / 2 ^ (form - 1)) % 2 == 1 then out[#out + 1] = form end
    end
    return out
end

---------------------------------------------------------------------------
-- Berufs-Abklingzeiten und Bedingungen der Gegenstände (14.12.2026, Prüfung aller Module vom 05.12.2026, P3-ezCore-13 und
-- -15; Tabellen profCooldowns, itemRequirements)
---------------------------------------------------------------------------

local function ProfCooldownEntry(spell, e)
    if type(e) ~= "table" then return nil end
    local ms, category = Num(e[1]), Num(e[2]) or 0
    if not ms then return nil end
    return { spell = spell, ms = ms, category = category > 0 and category or nil }
end

-- → { spell, ms, category } oder nil (kein Rezept mit Abklingzeit laut Tabelle, keine Tabelle)
function ClientData.ProfCooldown(spell)
    spell = Id(spell)
    local data = spell and ClientData.Table("profCooldowns")
    return type(data) == "table" and ProfCooldownEntry(spell, data[spell]) or nil
end

-- → { [Rezept] = { spell, ms, category } } (Kopie) oder nil ohne Tabelle
function ClientData.ProfCooldowns()
    local data = ClientData.Table("profCooldowns")
    if type(data) ~= "table" then return nil end
    local out = {}
    for id, e in pairs(data) do out[id] = ProfCooldownEntry(id, e) end
    return out
end

-- Enum.PvPRanks.Rank_1 (PvpInfoConstantsDocumentation.lua, Forever 71309 und 71427: RankNone 0, Pariah 1 … Dishonored 4,
-- Rank_1 5 … Rank_14 18) – Rang n = Wert − PVP_RANK_OFFSET. Gegenproben: ezCores Tests gegen Blizzards Beschreibung des
-- Builds (tools/daten/blizzard/api.lua), im Spiel die Prüfschritte „bedingungen“ und „ranktitel“ gegen Enum.PvPRanks.
ClientData.PVP_RANK_OFFSET = 4

-- → { item, faction, standing, pvpRank, minReputation, requiredPVPRank, noFaction } | false (Tabelle da, keine Bedingung)
-- | nil (keine Tabelle oder kein Gegenstand). faction fehlt ohne Fraktion, pvpRank ohne Rang. noFaction = true: der Client
-- nennt einen Mindeststand (standing), aber keine Fraktion (MinFactionID 0) – welche gilt, sagt nur Blizzards Tooltip.
function ClientData.ItemRequirement(item)
    item = Id(item) or (type(item) == "string" and not Core.IsSecret(item) and Core.ItemID and Core.ItemID(item)) or nil
    local t = item and Table("itemRequirements")
    if not t then return nil end
    local e = t.data[item]
    local loose = type(t.noFaction) == "table" and Num(t.noFaction[item]) or nil
    if type(e) ~= "table" and not loose then return false end
    local faction, rep, pvp = 0, loose or 0, 0
    if type(e) == "table" then faction, rep, pvp = Num(e[1]) or 0, Num(e[2]) or 0, Num(e[3]) or 0 end
    if faction == 0 and loose then rep = loose end   -- PvP-Rang samt Mindeststand ohne Fraktion: der Stand steht in noFaction
    local out = { item = item, minReputation = rep, requiredPVPRank = pvp }
    if faction > 0 then out.faction, out.standing = faction, rep + 1
    elseif loose then out.standing, out.noFaction = loose + 1, true end
    if pvp > ClientData.PVP_RANK_OFFSET then out.pvpRank = pvp - ClientData.PVP_RANK_OFFSET end
    if not (out.faction or out.pvpRank or out.noFaction) then return false end
    return out
end

-- Grundpreis beim Händler (15.12.2026, P4-ezCore-06; Tabelle vendorPrices aus ItemSparse.BuyPrice und VendorStackCount):
-- → Kupfer für einen Kauf, Stück je Kauf; nil ohne Tabelle oder Eintrag (Waffen, Rüstung, kein Händlerpreis). Ohne
-- Ruf-Rabatt – den Preis für den eigenen Charakter rechnet Core.Prices.VendorPriceForMe.
function ClientData.VendorBase(item)
    item = Id(item) or (type(item) == "string" and not Core.IsSecret(item) and Core.ItemID and Core.ItemID(item)) or nil
    local t = item and Table("vendorPrices")
    local e = t and t.data[item]
    if type(e) ~= "table" or not Num(e[1]) or e[1] <= 0 then return nil end
    return e[1], math.max(1, Num(e[2]) or 1)
end

---------------------------------------------------------------------------
-- Dauerhafte Verzauberungen und Bedingungen der Zauber (15.12.2026, Prüfung aller Module vom 05.12.2026, P3-ezGear-05 und
-- P3-ezCore-16 Punkt 2; Tabellen permanentEnchants, spellConditions)
---------------------------------------------------------------------------

local function FitEntry(e)
    if type(e) ~= "table" then return nil end
    return { itemClass = Num(e[1]) or -1, subclassMask = Num(e[2]) or 0, invTypeMask = Num(e[3]) or 0 }
end

-- → { itemClass, subclassMask, invTypeMask } eines Rezepts der Verzauberkunst mit dauerhafter Verzauberung | nil
function ClientData.PermanentEnchantFit(recipe)
    recipe = Id(recipe)
    local data = recipe and ClientData.Table("permanentEnchants")
    return type(data) == "table" and FitEntry(data[recipe]) or nil
end

-- Nimmt ein Rezept (fit wie oben) einen Gegenstand dieser Art an? Gegenstandsklasse gleich (−1 = jede), Unterklasse und
-- Platz (Enum.InventoryType) in ihrer Maske (0 = jede bzw. jeder) → true/false
function ClientData.FitsItem(fit, classID, subClassID, invType)
    if type(fit) ~= "table" then return false end
    if fit.itemClass >= 0 and fit.itemClass ~= classID then return false end
    if fit.subclassMask ~= 0 and not Core.HasBitAt(fit.subclassMask, subClassID) then return false end
    if fit.invTypeMask ~= 0 and not Core.HasBitAt(fit.invTypeMask, invType) then return false end
    return true
end

-- Rezepte der Verzauberkunst, die einen Gegenstand dieser Art dauerhaft verzaubern (classID, subClassID wie
-- GetItemInfoInstant, invType = Enum.InventoryType wie C_Item.GetItemInventoryTypeByID) → { Rezept … } aufsteigend (leer:
-- laut Client nicht verzauberbar) | nil (keine Tabelle oder eine der drei Angaben fehlt bzw. ist gesperrt)
function ClientData.EnchantRecipesFor(classID, subClassID, invType)
    classID, subClassID, invType = Id(classID), Id(subClassID), Id(invType)
    local data = classID and subClassID and invType and ClientData.Table("permanentEnchants")
    if type(data) ~= "table" then return nil end
    local out = {}
    for id, e in pairs(data) do
        if ClientData.FitsItem(FitEntry(e), classID, subClassID, invType) then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

-- Bedingungen eines Zaubers an sein Ziel → { spell, targetState (TargetAuraState, 0 = keiner), creatureMask
-- (TargetCreatureType, Bit = Wesenart − 1, 0 = jede), notSelf (true: nicht auf dich) } | false (Tabelle da, keine
-- Bedingung) | nil (keine Tabelle). Die Bedeutung der Zustände liest SpellValue.Conditional.
function ClientData.SpellCondition(spell)
    spell = Id(spell)
    local data = spell and ClientData.Table("spellConditions")
    if type(data) ~= "table" then return nil end
    local e = data[spell]
    if type(e) ~= "table" then return false end
    return { spell = spell, targetState = Num(e[1]) or 0, creatureMask = Num(e[2]) or 0, notSelf = Num(e[3]) == 1 }
end

---------------------------------------------------------------------------
-- Ausrüstungsziele (15.12.2026, ezGear „beste Ausrüstung je Platz und Stufe“, Teil T1; Tabelle gearIndex): Kandidaten je
-- Platz und Stufe, Ausrüstung ohne ItemSparse-Zeile, Zufallssuffixe und Budget je Itemlevel. Die Zeilen sind
-- Zeichenketten; zerlegt wird erst, wenn jemand fragt (die Liste öffnet), dann einmal je Sitzung.
---------------------------------------------------------------------------

-- Ohne nötige Stufe (RequiredLevel 0; klassisch viele Dungeon-Teile) gilt Itemlevel minus diese Zahl als Stufe – eine
-- Schätzung (Recherche vom 15.12.2026, Abschnitt 2.1), die Einträge tragen levelGuessed
ClientData.GEAR_LEVEL_GAP = 5
-- Enum.BonusStatIndex (Blizzards Beschreibung des Builds, tools/daten/blizzard/api.lua) » ezCores Gegenstandswert
-- (KnowledgeData.ITEM_STAT_KEYS): die Wertarten, die die Zufallssuffixe des Builds tragen, und ihre nahen Verwandten
ClientData.BONUS_STAT_KEYS = {
    [1] = "HEALTH", [3] = "AGILITY", [4] = "STRENGTH", [5] = "INTELLECT", [6] = "SPIRIT", [7] = "STAMINA",
    [12] = "DEFENSE", [13] = "DODGE", [14] = "PARRY", [15] = "BLOCK", [18] = "SPELLHIT", [21] = "SPELLCRIT",
    [31] = "HIT", [32] = "CRIT", [36] = "HASTE", [37] = "EXPERTISE", [38] = "AP", [39] = "RAP", [41] = "HEAL",
    [42] = "SPELL", [43] = "MP5", [45] = "SPELL", [46] = "HP5", [47] = "SPELLPEN", [48] = "BLOCKVALUE", [50] = "BONUSARMOR",
    [51] = "FIRERES", [52] = "FROSTRES", [53] = "HOLYRES", [54] = "SHADOWRES", [55] = "NATURERES", [56] = "ARCANERES",
    [83] = "PHYSDMG", [84] = "HOLYSPELL", [85] = "FIRESPELL", [86] = "NATURESPELL", [87] = "FROSTSPELL",
    [88] = "SHADOWSPELL", [89] = "ARCANESPELL", [119] = "FIREPEN", [120] = "NATUREPEN", [121] = "FROSTPEN",
    [122] = "SHADOWPEN", [123] = "ARCANEPEN", [124] = "ALLRES",
}
-- Wertart „reiner Zauberschaden“ (42; 45 ist Zaubermacht): neben Heilung (41) zählt als HEAL nur der Überschuss
ClientData.BONUS_STAT_SPELL_DAMAGE = 42
-- Platz (Enum.InventoryType) » Spalte im Budget (RandPropPoints Good_n/Superior_n/Epic_n): 0 Kopf, Brust, Beine,
-- Zweihänder, Robe; 1 Schultern, Taille, Füße, Hände, Schmuck; 2 Hals, Handgelenke, Finger, Schild, Umhang, Gehaltenes;
-- 3 Einhand-, Haupt- und Schildhandwaffe; 4 Distanz, Wurfwaffe, Schusswaffe/Zauberstab, Relikt. Die übliche Deutung der
-- Tabelle, nicht aus Blizzards Quelle belegt – im Spiel zu prüfen (Prüfschritt „zufallswurf“).
ClientData.BUDGET_GROUP = {
    [1] = 0, [5] = 0, [7] = 0, [17] = 0, [20] = 0,
    [3] = 1, [6] = 1, [8] = 1, [10] = 1, [12] = 1,
    [2] = 2, [9] = 2, [11] = 2, [14] = 2, [16] = 2, [23] = 2,
    [13] = 3, [21] = 3, [22] = 3,
    [15] = 4, [25] = 4, [26] = 4, [28] = 4,
}
-- Qualität » erste Spalte im Budget (Good_0 = 1, Superior_0 = 6, Epic_0 = 11)
ClientData.BUDGET_QUALITY = { [2] = 1, [3] = 6, [4] = 11 }

local gearParsed      -- { byInv = { [InventoryType] = { Eintrag … } }, n } – einmal je Sitzung, erst auf Anfrage
local gearOthers      -- { ID … } aus others

local function GearEntry(id, text)
    if type(text) ~= "string" then return nil end
    local f, i = {}, 0
    for part in text:gmatch("[^:]+") do
        i = i + 1
        f[i] = tonumber(part) or 0
    end
    local req, ilvl = f[4] or 0, f[5] or 0
    local level, guessed = req, false
    if req <= 0 then level, guessed = math.max(1, ilvl - ClientData.GEAR_LEVEL_GAP), true end
    return { id = id, invType = f[1] or 0, classID = f[2] or 0, subclassID = f[3] or 0, reqLevel = req, itemLevel = ilvl,
        quality = f[6] or 0, bind = f[7] or 0, classMask = f[8] or 0, raceMask = f[9] or 0, set = f[10] or 0,
        skill = f[11] or 0, skillRank = f[12] or 0, level = level, levelGuessed = guessed }
end

-- → Eintrag des Kandidaten-Index (Felder wie GearEntry oben) | false (Tabelle da, kein Kandidat) | nil (keine Tabelle)
function ClientData.GearItem(item)
    item = Id(item)
    local data = item and ClientData.Table("gearIndex")
    if type(data) ~= "table" then return nil end
    return GearEntry(item, data[item]) or false
end

local function ParseGear()
    if gearParsed then return gearParsed end
    local data = ClientData.Table("gearIndex")
    if type(data) ~= "table" then return nil end
    local byInv, n = {}, 0
    for id, text in pairs(data) do
        local e = GearEntry(id, text)
        if e then
            byInv[e.invType] = byInv[e.invType] or {}
            local list = byInv[e.invType]
            list[#list + 1] = e
            n = n + 1
        end
    end
    for _, list in pairs(byInv) do
        table.sort(list, function(a, b)
            if a.level ~= b.level then return a.level > b.level end
            return a.id < b.id
        end)
    end
    gearParsed = { byInv = byInv, n = n }
    return gearParsed
end

-- Kandidaten für Plätze (Enum.InventoryType, eine Zahl oder { Zahl … }) im Stufenfenster von–bis (Stufe wie GearEntry:
-- nötige Stufe, sonst Itemlevel minus GEAR_LEVEL_GAP) → { Eintrag … } nach Stufe absteigend (Kopien) | nil (keine
-- Tabelle). Klasse, Volk und Rüstungsart filtert der Aufrufer (ClientData.GearFits, ezGear).
function ClientData.GearCandidates(invTypes, fromLevel, toLevel)
    local parsed = ParseGear()
    if not parsed then return nil end
    if type(invTypes) ~= "table" then invTypes = { invTypes } end
    fromLevel, toLevel = Num(fromLevel) or 1, Num(toLevel) or 1000
    local out = {}
    for _, inv in ipairs(invTypes) do
        inv = Id(inv)
        for _, e in ipairs(inv and parsed.byInv[inv] or {}) do
            if e.level >= fromLevel and e.level <= toLevel then
                local copy = {}
                for k, v in pairs(e) do copy[k] = v end
                out[#out + 1] = copy
            end
        end
    end
    table.sort(out, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return a.id < b.id
    end)
    return out
end

-- Zahl der Kandidaten im Index (0 ohne Tabelle) – für den Prüfschritt und den Kopf der Liste
function ClientData.GearCount()
    local parsed = ParseGear()
    return parsed and parsed.n or 0
end

-- Darf diese Klasse (Klassen-ID) bzw. dieses Volk (Volk-ID) den Kandidaten tragen? Maske 0 = alle; ohne Maske (Kandidaten
-- aus Questie oder AtlasLoot, die keine führen) ebenso. Volk unbekannt: ja.
function ClientData.GearFits(entry, classID, race)
    if type(entry) ~= "table" then return false end
    classID = Id(classID)
    local classMask, raceMask = Num(entry.classMask) or 0, Num(entry.raceMask) or 0
    if classMask ~= 0 and classID and not Core.HasBitAt(classMask, classID - 1) then return false end
    if raceMask ~= 0 and race and not ClientData.RaceAllows(raceMask, race) then return false end
    return true
end

-- Ausrüstung ohne ItemSparse-Zeile (nur Nummern; Stufe und Werte nennt der Server) → { ID … } aufsteigend | nil
function ClientData.GearOthers()
    if gearOthers then return gearOthers end
    local t = ns.ClientTables and ns.ClientTables.gearIndex
    if type(t) ~= "table" or type(t.others) ~= "string" then return nil end
    local out = {}
    for part in t.others:gmatch("[^,]+") do
        local a, b = part:match("^(%d+)%-(%d+)$")
        if a then
            for id = tonumber(a), tonumber(b) do out[#out + 1] = id end
        elseif tonumber(part) then
            out[#out + 1] = tonumber(part)
        end
    end
    gearOthers = out
    return out
end

local function GearExtra(field)
    local t = ns.ClientTables and ns.ClientTables.gearIndex
    local v = type(t) == "table" and t[field] or nil
    return type(v) == "table" and v or nil
end

-- Gegenstände mit Zufallssuffix → { ID … } aufsteigend | nil (keine Tabelle)
function ClientData.SuffixItems()
    local items = GearExtra("suffixItems")
    if not items then return nil end
    local out = {}
    for id in pairs(items) do out[#out + 1] = id end
    table.sort(out)
    return out
end

-- Die möglichen Würfe eines Gegenstands → { { list = Liste, stats = { [Wert] = Anteil in Zehntausendsteln } } … }
-- (Liste aufsteigend; Wertarten ohne Gegenstück in BONUS_STAT_KEYS fehlen) | false (kein Zufallssuffix) | nil (keine
-- Tabelle)
function ClientData.SuffixLists(item)
    item = Id(item)
    local items, trees, lists = GearExtra("suffixItems"), GearExtra("suffixTrees"), GearExtra("suffixLists")
    if not (item and items and trees and lists) then return nil end
    local listSpells = GearExtra("suffixSpells") or {}
    local tree = Num(items[item])
    local ids = tree and trees[tree]
    if type(ids) ~= "table" then return false end
    local out = {}
    for _, list in ipairs(ids) do
        local raw = lists[list]
        if type(raw) == "table" then
            local stats, damage = {}, 0
            for i = 1, #raw - 1, 2 do
                local kind = Num(raw[i]) or -1
                local key = ClientData.BONUS_STAT_KEYS[kind]
                if key then stats[key] = (stats[key] or 0) + (Num(raw[i + 1]) or 0) end
                if kind == ClientData.BONUS_STAT_SPELL_DAMAGE then damage = damage + (Num(raw[i + 1]) or 0) end
            end
            -- spellDamage: Anteil des reinen Zauberschadens (Wertart 42) in stats.SPELL – SuffixRolls zieht ihn von
            -- der Heilung ab (dieselbe Regel wie bei festen Werten und Anlegen-Zaubern)
            -- spells: Anlegen-Zauber des Wurfs (ItemBonus Type 23, F.1-4; etwa Beweglichkeit plus 1 % Ausweichen) – eine
            -- Kopie, Werte über ClientData.ItemSpell
            if next(stats) then
                local spells
                for i, spell in ipairs(type(listSpells[list]) == "table" and listSpells[list] or {}) do
                    spells = spells or {}
                    spells[i] = Num(spell)
                end
                out[#out + 1] = { list = list, stats = stats, spellDamage = damage > 0 and damage or nil, spells = spells }
            end
        end
    end
    return out
end

-- Namenszusatz und Bonusliste eines Zufallswurfs (19.12.2026, Paket wissen2, Punkt 3): Blizzards itemKey nennt den Wurf
-- als itemSuffix, der Link als Bonusliste. Die Zahl im itemKey ist die Kennung des Namenszusatzes (ItemBonus Type 5,
-- Value_0 = ItemNameDescription), die zur Liste gehört – Spielwert vom 19.12.2026: Gegenstand 6598, itemSuffix 14332,
-- Link mit Bonusliste 12753, deren Type-5-Zeile 14332 nennt. Feld suffixNames[Liste] = Kennung (GearIndex).
--   ClientData.SuffixOfList(Liste) → Kennung | false (Liste ohne Namenszusatz) | nil (keine Tabelle)
--   ClientData.ListOfSuffix(item, Kennung) → Liste des Gegenstands mit diesem Zusatz | false (keine oder mehrere: eine
--     Kennung gilt für mehrere Listen, an einem Gegenstand laut Erzeuger für höchstens eine) | nil (keine Tabelle)
function ClientData.SuffixOfList(list)
    local names = GearExtra("suffixNames")
    list = Num(list)
    if not names then return nil end
    return list and Num(names[list]) or false
end

function ClientData.ListOfSuffix(item, suffix)
    item, suffix = Id(item), Num(suffix)
    local items, trees, names = GearExtra("suffixItems"), GearExtra("suffixTrees"), GearExtra("suffixNames")
    if not (items and trees and names) then return nil end
    local tree = item and Num(items[item])
    local ids = tree and trees[tree]
    if type(ids) ~= "table" or not suffix then return false end
    local found
    for _, list in ipairs(ids) do
        if Num(names[list]) == suffix then
            if found then return false end
            found = list
        end
    end
    return found or false
end

-- Budget eines Zufallswurfs (RandPropPoints) für Itemlevel, Qualität (2–4) und Platz (Enum.InventoryType) → Zahl | nil
function ClientData.SuffixBudget(itemLevel, quality, invType)
    local budget = GearExtra("budget")
    itemLevel, quality, invType = Num(itemLevel), Num(quality), Num(invType)
    local row = budget and itemLevel and budget[itemLevel]
    local first, group = quality and ClientData.BUDGET_QUALITY[quality], invType and ClientData.BUDGET_GROUP[invType]
    if type(row) ~= "string" or not first or not group then return nil end
    local i = 0
    for part in row:gmatch("[^:]+") do
        i = i + 1
        if i == first + group then return tonumber(part) end
    end
    return nil
end

-- Budget × Anteil / 10000, kaufmännisch gerundet (19.12.2026, F.1-3; vorher abgerundet). Beleg aus den Client-Tabellen
-- des Builds 1.60.1.71427: Dieselbe Rechnung für feste Werte (ItemSparse.StatPercentEditor × Budget / 10000) landet bei
-- 3 460 von 9 033 Werten knapp unter einer ganzen Zahl (13 × 6923 = 8,9999; 3 × 6666 = 1,9998 neben 3 × 6667 = 2,0001) –
-- das passt nur zum Runden. Ein Indiz, kein Beleg aus Blizzards Quelle; im Spiel zu prüfen (Prüfschritt „zufallswurf“).
function ClientData.SuffixValue(budget, share)
    budget, share = Num(budget), Num(share)
    if not budget or not share then return 0 end
    return math.floor(budget * share / 10000 + 0.5)
end

-- Die möglichen Würfe mit Zahlen (geschätzt: Budget × Anteil / 10000, gerundet – SuffixValue) → { { list, stats =
-- { [Wert] = Zahl } } … } | nil (kein Zufallssuffix, keine Tabelle oder kein Budget für diese Angaben). Heilung neben
-- reinem Zauberschaden (F2.1b): als HEAL zählt nur der Überschuss über den Schaden (ItemEffects.HealSurplus), wie bei
-- den festen Werten eines Teils – sonst zählte „der Heilung“ den Schadensanteil doppelt.
function ClientData.SuffixRolls(item, itemLevel, quality, invType)
    local lists = ClientData.SuffixLists(item)
    local budget = type(lists) == "table" and ClientData.SuffixBudget(itemLevel, quality, invType)
    if not budget or budget <= 0 then return nil end
    local out = {}
    for _, l in ipairs(lists) do
        local stats = {}
        for key, share in pairs(l.stats) do
            local n = ClientData.SuffixValue(budget, share)
            if n > 0 then stats[key] = n end
        end
        local damage = l.spellDamage and ClientData.SuffixValue(budget, l.spellDamage) or 0
        local E = Core.ItemEffects
        if damage > 0 and stats.HEAL and E and E.HealSurplus then
            local part = E.HealSurplus(stats.HEAL, damage)
            stats.HEAL = part > 0 and part or nil
        end
        -- Anlegen-Zauber des Wurfs (F.1-4): feste Werte zählen zu stats, der Rest (Prozent, Procs …) steht in effects –
        -- dieselbe Form wie equipEffects im Item-Wissen (ItemEffects.ToItemStats), damit ezGear ihn gleich bewertet
        local effects
        if l.spells and E and E.ToItemStats then
            local rest = {}
            for _, spell in ipairs(l.spells) do
                local entry = ClientData.ItemSpell(spell)
                if entry then E.ToItemStats(entry.effects, stats, rest) end
            end
            if #rest > 0 then effects = rest end
        end
        if next(stats) or effects then
            out[#out + 1] = { list = l.list, stats = stats, spells = l.spells, effects = effects }
        end
    end
    return out
end

-- Zwischenstand vergessen (Prüfungen)
function ClientData.ForgetGear() gearParsed, gearOthers = nil, nil end

---------------------------------------------------------------------------
-- Aura-Dauer und Schulmaske der Klassenzauber (16.12.2026, aus P4-ezCombat-09; Tabelle auraDurations, erzeugt von
-- A.AuraDurations in tools/wago_ausliefern.lua): je Rang der Klassen- und aktiven Talentzauber. Leser: ezCombat
-- (Auras.Lasting – lange und dauerhafte Auren gesperrt nicht als „läuft aus“; State.SpellSchool – „verfehlt“ auch für
-- Flüche und Male mit Begleiter)
---------------------------------------------------------------------------

-- Dauer der Aura eines Zaubers laut Client → Sekunden (über 0), 0 = bis zum Abbrechen (SpellDuration -1), nil = keine
-- Dauer laut Client, keine Tabelle oder geheime ID. Talente, die die Dauer verlängern, sind nicht eingerechnet.
function ClientData.AuraDuration(spell)
    spell = Id(spell)
    local data = spell and ClientData.Table("auraDurations")
    local ms = data and Num(data[spell])
    if not ms or ms == 0 then return nil end
    if ms < 0 then return 0 end
    return ms / 1000
end

-- Schulmaske eines Zaubers laut Client (SpellMisc.SchoolMask: 1 körperlich, 2 Heilig, 4 Feuer, 8 Natur, 16 Frost,
-- 32 Schatten, 64 Arkan) → Zahl oder nil (kein Klassenzauber, keine Tabelle, geheime ID)
function ClientData.SpellSchool(spell)
    spell = Id(spell)
    local t = spell and Table("auraDurations")
    local mask = t and type(t.schools) == "table" and Num(t.schools[spell]) or nil
    if mask and mask > 0 then return mask end
    return nil
end

-- Eigener Buff nur auf den Wirkenden (20.12.2026; Feld selfBuffs, erzeugt von A.SelfBuffs in tools/wago_ausliefern.lua:
-- jede Wirkung nur auf den Zaubernden, Aura ohne Aufladungen, kein Schild, keine Gestalt) → true | false (Klassenzauber,
-- aber nicht so) | nil (keine Tabelle, geheime ID). Leser: ezCombat („Eigene Buffs mitzählen“, State.OwnAura)
local selfBuffSet
function ClientData.SelfBuff(spell)
    spell = Id(spell)
    local t = spell and Table("auraDurations")
    if not t then return nil end
    if not selfBuffSet then
        selfBuffSet = {}
        for _, id in ipairs(type(t.selfBuffs) == "table" and t.selfBuffs or {}) do selfBuffSet[id] = true end
    end
    return selfBuffSet[spell] == true
end
