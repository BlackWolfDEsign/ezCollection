local _, ns = ...

--[[
    Vorauswahl typischer Talentbäume je Klasse (Punkt 2 in docs/roadmap/ezTalent.md). Nur Daten – die Logik
    (Zuordnung zu den Knoten des Clients, Kopieren als eigene Vorlage, Anzeige) steht in Templates.lua.

    Grundlage: geprüfte Gesamtliste der Recherche vom 13.11.2026 (43 Bäume, je Klasse 3–5; Entscheidungen des Nutzers
    vom 13.11.2026: „Recherche mit Quelle“, „veraltete builds entfallen“, „wir sollten aber je klasse 3-5 talentbäume
    anbieten“, Einstufung „Streng, alle bleiben (Empfohlen)“, Hotfix-Regel „Nein, mit Vermerk (Empfohlen)“).
    Leitlinie 10 und 11: Fakten in eigener Form – nur welches Talent mit wie vielen Rängen, die Verteilung und die
    Quelle. Keine Texte, keine Tabellen, keine Rechner-Codes und keine Knoten-IDs der Seiten. Die Zuordnung zu Forevers
    Knoten macht ezTalent zur Laufzeit sprachunabhängig über die im Spiel erhobene Zauber-ID bzw. Lage im Baum
    (PresetIDs.lua; Werkzeug „Talente erheben“); nur für Talente, zu denen noch nichts erhoben ist, über die Namen, die
    der Client liefert (C_Traits → Definition → Zauber). Der englische Name hier ist der Schlüssel für PresetIDs.lua.

    Quellen (alle gelesen am 13.11.2026; Stand je Eintrag):
      IV  Icy Veins, Bereich WoW Forever      https://icy-veins.com/wow-forever/
      MOB Mobalytics, Bereich WoW Forever     https://mobalytics.gg/wow-forever/
      RB  RankedBoost, Forever-Builds         https://rankedboost.com/world-of-warcraft/forever/build/
      WT  Warcraft Tavern, Forever-Guides     https://warcrafttavern.com/forever/guides/  (Seiten ohne Datum: Stand
                                              nur über die Sitemap, zählt in der strengen Einstufung nicht)
      KL  kami-labs, WoW Forever              https://kami-labs.fr/en/wow-forever/
      CH  chromie.de, Talentrechner Forever   https://chromie.de/talente/forever/  (Community-Builds)
      ZO  Zockify, Forever                    https://zockify.com/forever/
      ME  Method, WoW Forever                 https://method.gg/wow-forever/
      WG  wow.gg, Guides                      https://wow.gg/guides/
    Hotfixes 05.11.–18.12.2026: Blizzard-Forum, Hotfix-Sammelthread https://us.forums.blizzard.com/en/wow/t/2403040
    (gelesen 13.11.2026, erneut 14.11., 22.11., 01.12., 05.12., 14.12., 15.12. und 19.12.2026 – letzter Eintrag 18.12.;
    ns.PRESET_HOTFIX_READ). Bis
    zum 20.11. hat kein Hotfix ein Talent hinzugefügt, entfernt oder in Lage, Rang oder Voraussetzung geändert. Der Hotfix
    vom 25.11.2026 baut den Gleichgewichts-Baum des Druiden um (Improved Starfire 5 » 2 Ränge, Moonfury durch Dreamstate
    ersetzt, Improved Wrath heißt Starlight Wrath, Improved Moonfire heißt Moon and Stars); die Vorlage „Gleichgewicht –
    Raid“ ist danach angepasst (Kommentar dort). Die Einträge vom 01., 03. und 04.12. ändern keine Lage, keinen Rang und
    keine Voraussetzung. Der Eintrag vom 07.12. entfernt Priester- und Jäger-Talente aus der frühen Entwicklung, die noch
    erreichbar waren – laut Client-Tabellen (Build 1.60.1.71346) die Doppel abseits von Holy Specialization und Lightning
    Reflexes sowie Improved Serpent Sting abseits; keine Vorauswahl nimmt eines davon. Die Einträge vom 08. bis 11.12.
    und vom 14.12. ändern keine Lage, keinen Rang und keine Voraussetzung. Der Eintrag vom 15.12. macht Iron Will
    (Krieger, Schutz) zu einem 3-Punkte-Talent (vorher 5); keine Vorauswahl nimmt es, die berechneten Verteilungen sind
    am 19.12. mit Höchstrang 3 neu erzeugt (tools/talent_sim.lua, M.TREE_HOTFIXES). Die Einträge vom 16. bis 18.12.
    ändern keine Lage, keinen Rang und keine Voraussetzung. Andere Hotfixes ändern die Wirkung gewählter Talente
    (ns.PRESET_HOTFIXES unten). Das Nachlesen
    bleibt Daueraufgabe (docs/roadmap/ezTalent.md).
    Dazu seit dem 22.11.2026 die Client-Tabellen (Leitlinie 12; Entscheidung des Nutzers „Ja, Client zählt
    (Empfohlen)“): Jede Vorauswahl ist gegen die Talentbäume von Build 1.60.1.71427 geprüft (Lage, Höchstrang, Schwelle,
    Vorgänger, 51 Punkte – alle 43 gültig), und jeder Vermerk, dessen neue Werte dort stehen, nennt den Build. Seit
    1.60.1.71309 führen die Tabellen den Umbau vom 25.11. (Improved Starfire 2 Ränge, Dreamstate, die neuen Namen und
    Wirkungen); die angepasste Vorlage ist darin gültig. Seit 1.60.1.71346 führen sie die Jäger-Werte vom 04.12. und die
    Klassen-Abstimmung vom 07.12.

    Nachführen am 14.11.2026 (Einstufung unverändert 19 „geprüft“, 24 „eine Quelle“; kein Baum neu):
      - kami-labs: alle sechs Seiten mit Vermerk „textdate“ erneut gelesen – weiter „Published on 14 septembre 2026“
        (Shockadin: 29 octobre 2026), kein Änderungsdatum; der 09.11. steht nur im Text. Sie zählen weiter nicht.
      - mobalytics.gg und icy-veins.com waren beim Abruf nicht lesbar (Fehler 403). Ihre Angaben stammen weiter aus der
        Recherche vom 13.11.; die Mobalytics-Seite zu „Elementar – Leveln/Solo“ ist damit weiter unbelegt.
      - Lücken (PvP, Leveln-Bäume für Hexenmeister, Heilig- und Schutz-Paladin, fünfter Jäger-Baum, zweite Quelle für
        Verstärkung): keine zwei übereinstimmenden aktuellen Quellen mit lesbaren Rängen gefunden – nichts aufgenommen
        (Einzelheiten und Kandidaten: docs/roadmap/ezTalent.md).

    Regeln:
      - „veraltete builds entfallen“: Stand vor dem Start (04.11.2026), für das Beta-Stufenlimit geschrieben, nach
        einem Talent-Hotfix nicht aktualisiert oder Stand unbelegt → nicht aufgenommen, auch nicht „mit Vorbehalt“.
      - Nur Talent-Änderungen (Lage, Rang, Voraussetzung) machen einen Baum veraltet. Reine Wirkungsänderungen
        gewählter Talente: der Baum bleibt, mit sichtbarem Vermerk (ns.PRESET_HOTFIXES).
      - Nach jedem Talent-Hotfix alle Bäume neu prüfen (docs/roadmap/ezTalent.md). Raids öffnen am 09.12.2026 –
        Raid-Bäume sind bis dahin Theorie bzw. Simulation.

    Form eines Eintrags:
      { key, name = { de, en }, tree = Hauptbaum (1–3, Client-Reihenfolge), split = "Punkte je Baum",
        grade = "checked" (zwei unabhängige Quellen mit belegtem Stand stimmen überein) | "single" (nur eine Quelle
        punktgenau, der Kern meist mehrfach belegt) | "unchecked" (ungeprüft – derzeit kein Eintrag),
        purpose = { "leveling" | "solo" | "dungeon" | "raid" | "tank" | "healer" | "hybrid" … },
        read = Lesedatum, sources = { { site, path, stand, role, note } … },
        talents = { { Baum, Rang, "englischer Name", "deutscher Name" (falls belegt), "anderer Name" (falls strittig) } … },
        model (freiwillig) = { talents = { "englischer Name" … }, instead = { { "englischer Name", Rang, Zauber-ID } … },
          hotfix = Datum } – Punkte nach ezTalents Rechenmodell statt aus den Quellen (nach einem Talent-Hotfix; der
          Tooltip nennt sie samt dem, was sie ersetzen) }
      role: "exact" punktgenau · "core" im Kern gleich · "derived" punktgleich, vermutlich abgeleitet (zählt nicht als
            Bestätigung) · "extra" nur ergänzend
      note: "sitemap" Stand nur über die Sitemap belegt · "content" Seite neu, Inhalt vor dem Start · "textdate" Datum
            nur als Verweis im Text, die Seite selbst ist älter (kami-labs, nachgeprüft 14.11.2026: Katze, Gleichgewicht,
            Meucheln, Täuschung und Vergeltung veröffentlicht 14.09.2026, Shockadin 29.10.2026; der 09.11. ist nur das
            Datum einer Simulation im Text) · "split" die Seite verteilt die Punkte deutlich anders (im Kern gleich, aber
            ein anderer Baum; Verteilung der Seite im Kommentar am Eintrag) · "purpose" Seite für einen anderen Zweck
            (Endspiel- oder Tank-Guide zu einem Leveln-Baum) · "hotfix" Stand vor einem Talent-Hotfix, die Vorlage ist
            danach angepasst (seit 01.12.2026, Gleichgewicht – Raid; die Rolle der Quelle beschreibt den Stand davor,
            „eine Quelle“ heißt dort: vor dem Hotfix punktgenau, danach nach dem Hotfix-Text angepasst)
      Strenge Regel für "checked" (Gegenprüfung 14.11.2026, Test in Tests/run.lua, in beiden Richtungen: jeder Baum,
      der sie erfüllt, ist „geprüft“, und jeder „geprüfte“ erfüllt sie): zwei Quellen von verschiedenen Websites, je mit
      eigener Adresse (kein leerer Pfad, keine Seite doppelt) und Stand ab dem Start (04.11.2026), Art exact oder core
      und ohne Vermerk. Ein Vermerk heißt: Stand nicht über die Seite selbst belegt (sitemap, content, textdate) oder die
      Seite zeigt nicht diesen Baum (split, purpose) – die Quelle bleibt sichtbar, zählt aber nicht als Bestätigung.
      Ergebnis nach Gegenprüfung 14.11.2026, Regel in beide Richtungen: 19 „geprüft“, 24 „eine Quelle“.
    Deutsche Namen nur, wo die Recherche sie belegt (Paladin und Hexenmeister fast nur englisch). Seit der Erhebung im
    Client (Build 70938, deDE, 15.11.2026) hat jedes Talent der Vorauswahl seine Kennung in PresetIDs.lua; die Namen
    sind nur noch Ersatz und Anzeige. Dabei sechs deutsche Namen auf den Namen des Clients berichtigt (vorher: Effiziente
    Stöße, Aufblitzender Stahl, Ungezügelte Hiebe, Permafrost, Räuberische Disziplin, Erblühen).
]]

ns.PRESETS = ns.PRESETS or {}
local P = ns.PRESETS

local R = "2026-11-13"   -- Lesedatum aller Quellen

ns.PRESET_SITES = {
    IV = { name = "Icy Veins", base = "https://icy-veins.com/wow-forever/" },
    MOB = { name = "Mobalytics", base = "https://mobalytics.gg/wow-forever/" },
    RB = { name = "RankedBoost", base = "https://rankedboost.com/world-of-warcraft/forever/build/" },
    WT = { name = "Warcraft Tavern", base = "https://warcrafttavern.com/forever/guides/" },
    KL = { name = "kami-labs", base = "https://kami-labs.fr/en/wow-forever/" },
    CH = { name = "chromie.de", base = "https://chromie.de/talente/forever/" },
    ZO = { name = "Zockify", base = "https://zockify.com/forever/" },
    ME = { name = "Method", base = "https://method.gg/wow-forever/" },
    WG = { name = "wow.gg", base = "https://wow.gg/guides/" },
}

-- Wirkungsänderungen gewählter Talente durch Hotfixes (Baum bleibt, Vermerk sichtbar). Schlüssel: englischer Name
-- wie in den Einträgen. Quelle: Hotfix-Sammelthread (s. o.), gelesen 13.11.2026 und erneut 14.11.2026.
-- Nachgetragen am 14.11.2026 (im Thread schon am 13.11. vorhanden, in der ersten Liste übersehen): Sweeping Strikes,
-- Unsealed Wrath, Lightning Overload, Power Infusion, Arcane Concentration, Natural Instinct, Rend and Tear. Nach der
-- Gegenprüfung am selben Tag den Thread je Klasse gegen alle Talentnamen der Vorauswahl gelesen und nachgetragen:
-- Wild Growth, Bloom, Arcane Blast, Bane of Havoc.
-- Grenze (Entscheidungsfrage 9 in docs/roadmap/ezTalent.md): Einen Vermerk bekommt, was ändert, was das gewählte
-- Talent im üblichen Spiel bewirkt – Schaden, Heilung, Dauer, Abklingzeit, Aufladungen, Kosten, worauf es wirkt –,
-- auch wenn Blizzard es als Fehlerbehebung führt. Kein Vermerk, je mit Grund:
--   nur Anzeige oder Verwaltung: Boot Knife (Tooltip von Shank, 06.11.), Reckless Swings und Swiftmend (Tooltip,
--     06.11.), Lacerate, Redoubt und Maelstrom Weapon in Blizzards Abklingzeit-Anzeige (09./10.11.), Lightning Mastery
--     und Improved Ghost Wolf (Optik, 09.11.), Incinerate (war ohne Zerstörung verfügbar, 09.11.), Holy Nova (blieb
--     beim Verlernen erhalten, 10.11.)
--   Randfall, der die Wirkung im üblichen Spiel nicht ändert: Feral Charge (die Katze kam nicht sofort in den Kampf,
--     09.11.), Shadowform (brach bei Fear Ward ab, 09.11.; eine Volksfähigkeit der Gnome war darin gesperrt, 11.11.),
--     Vampiric Embrace (löste eine Verzauberung aus, 10.11.), Siphon Life (Rang 1 ließ sich unter Stille wirken, 13.11.)
--   kein Talent genannt: Hotfixes zu Grundfähigkeiten, die ein gewähltes Talent nur verbessert (Judgement 11.11. und
--     Judgement of Command 13.11. – das Urteil des Befehls zählt danach wieder als Nahkampfangriff wie vor dem 11.11.;
--     Berserker Rage und Frost Nova 13.11.)
--   Nachgelesen am 22.11.2026 (Einträge 16., 17., 19. und 20.11.; 14. und 15.11. hat der Thread keinen Eintrag), bewusst
--     ohne Vermerk: Dark Inspiration (wirkte mehrfach mit mehreren Schattenpriestern in einer Gruppe, 16.11.), Thundering
--     Strikes (verlangte für die Krit-Chance eine angelegte Waffe, 16.11.), Boot Knife (Shank nahm ohne Combo-Punkte auf
--     dem Ziel die Punkte eines anderen Ziels, 16.11.), Demonic Aegis (blieb nach dem Verlernen in Demon Armor bzw. Demon
--     Skin erhalten, 20.11.) – Randfälle. Reckless Swings (06.11. nur Tooltip) hat seit dem 16.11. einen Vermerk.
--   Nachgelesen am 01.12.2026 (Einträge 23. und 25.11.; 21., 22. und 24.11. hat der Thread keinen Eintrag): mit Vermerk
--     Dark Inspiration (23.11.: richtiger Anteil Willenskraft durch Mind Flay – jetzt eine Wirkung im üblichen Spiel, der
--     Randfall vom 16.11. steht oben), Oath of Light, Summon Hawk, Genesis und der Gleichgewichts-Baum (25.11.); bewusst
--     ohne Vermerk: Mortal Strike (ließ sich ohne Talentpunkt aus dem Zauberbuch wirken, 23.11. – Verwaltung),
--     Weaponmaster (kam nach dem Tod im Schlachtfeld nicht zurück, 25.11.), Chain Lightning mit Clearcasting und fünf
--     Stapeln Maelstrom Weapon (25.11., betrifft Clearcasting, nicht das Talent) – Randfälle. Intensity wirkt seit dem
--     23.11. auf Incinerate (steht so in den Tabellen von 71139), ist aber in keiner Vorauswahl.
--   Nachgelesen am 05.12.2026 (Einträge 01., 03. und 04.12.; 26.–30.11. und 02.12. hat der Thread keinen Eintrag): mit
--     Vermerk Arcane Blast (01.12.: Frostfire Bolt bekommt nur noch den einfachen Nutzen der Stapel), Arcane
--     Concentration (01.12.: Blizzard würfelt nur noch einmal je Welle und auf den unteren Rängen nicht mehr), Heating Up
--     (01.12.: ein zweiter Pyroblast direkt danach nutzt die Stapel nicht mehr), Fingers of Frost (01.12.: einmal je Welle
--     von Blizzard statt je Ziel), Bane of Havoc (01.12.: wirkt weiter nach Zielwechsel oder wenn das Ziel verschwindet),
--     Preparation (03.12.: setzt auch die Abklingzeiten von Shank zurück), Lone Wolf (04.12.: 15 % statt 20 %), Trueshot
--     Aura (04.12.: 90 statt 100 Fernkampf-Angriffskraft auf dem höchsten Rang), Summon Hawk (04.12.: etwa 25 % weniger
--     Schaden); bewusst ohne Vermerk: Relentless Strikes (03.12.: wirkte mit weniger Punkten wie 5/5 – die Vorauswahl
--     hat 5/5; seit dem 15.12. Vermerk nur unter 5/5, unten), Hack and Slash (01.12.: nach der Wiederbelebung im
--     Schlachtfeld), Shadow Focus (01.12.: Mana Burn trifft öfter – Mana Burn steht in keiner Rotation), Spirit of Redemption (01.12.: Seelenstein danach), Demonic Sacrifice
--     (01.12.: ging beim Einloggen mit einem Begleiter von Demonic Pact verloren), Demonic Aegis (03.12.: fiel beim
--     Instanzwechsel ab), Wrack (01.12.: Aktionsleiste), Feral Charge (01.12.: brach Prowl bei „No Path“) – Anzeige
--     bzw. Randfälle. Eye for an Eye (03.12.: traf das aktuelle Ziel statt des Angreifers) steht in keiner Vorauswahl
--     (nur in berechneten Verteilungen; seit dem 15.12. mit Vermerk, unten); Arcane Shot, Hunter's Mark und Volley
--     (04.12.) sind keine Talente.
--     Nachgetragen am 05.12.2026 nach der Prüfung aller Module (die Begründung „in keiner Vorauswahl“ bzw. „kein
--     Talent“ war falsch): mit Vermerk Sanctified Judgement (03.12.: gab mit Benediction zu viel Mana zurück – im Thread
--     „Sanctified Judgements“; alle vier Vorauswahlen mit Sanctified Judgement haben auch Benediction) und Strider Kick
--     (04.12.: teilt die Abklingzeit mit Aimed Shot und Multi-Shot; ein Talent, Überleben Zeile 5, Spalte 4 laut den
--     Client-Tabellen). Beide ohne build: In 71309 hat Strider Kick 1317257 keine Kategorie, Aimed Shot 19434 und
--     Multi-Shot 2643 teilen Kategorie 2 (SpellCategories); die Mana-Rückgabe hat keine eigene Tabellenzahl.
--     „Überleben – Weben ohne Tier“ behält Strider Kick (Leitlinie 12, neu bewertet; Begründung nach der Gegenprüfung
--     ergänzt). Die Vorlage webt Fern- und Nahkampf (0/18/33; in Treffsicherheit Careful Aim, Lone Wolf, Trueshot Aura,
--     Mortal Shots 1/5 …), und ezCombats „Überleben (Nahkampf)“ zaubert Aimed Shot aus der Ferne vor. Ihre Quellen (WT
--     10.11., RB 08.11.) sind älter als der Hotfix. Was der Tritt seit dem 04.12. kostet:
--     - im Nahkampf (0–5 m, SpellRange 2) nichts: Aimed Shot und Multi-Shot gehen dort nicht (8–35 m, SpellRange 114);
--     - beim Vorzaubern: Ein Tritt kurz vor Kampfende sperrt Aimed Shot für den nächsten Gegner – ezCombat sagt dann
--       „aufheben“ und überspringt einen gesperrten Aimed Shot in der Eröffnung; umgekehrt sperrt der vorgezauberte
--       Aimed Shot den ersten Tritt;
--     - zurück auf Abstand: Beide Schüsse bleiben bis zum Ende der gemeinsamen Abklingzeit gesperrt – nach ezCombats
--       Annahme bis zu 8 Sek. nach dem letzten Tritt (eigene Abklingzeit 8 Sek., die der Schüsse 6 Sek., SpellCooldowns;
--       die Dauer der Sperre nennt der Hotfix nicht, ezCombats Prüfschritt „geteilt“ zeigt sie im Spiel). Arcane Shot
--       (Kategorie 1173), Serpent Sting und der automatische Schuss bleiben frei. Das Tempo des Tritts (30 % für
--       3 Sek.) bringt einen schneller auf Abstand – gerade dann sind die Schüsse aber gesperrt.
--     Warum der Punkt trotzdem im Tritt liegt: Reihe 5 ist sonst voll (Resourcefulness, Expose Prey, Survivalist's
--     Discipline je 2/2), eine andere Wahl in der Reihe gibt es nicht. Der Punkt ginge an Mortal Shots Rang 2 (+6 %
--     kritischer Schaden, nur Schüsse – die Vorlage selbst nimmt davon nur einen Rang), an Deterrence (Verteidigung;
--     Survivalist's Discipline verkürzt auch dessen Abklingzeit) oder an einen Verteidigungsrang (Deflection 4/5,
--     Survivalist 1/5). Der Tritt ist darunter der einzige Schadensschlag: alle 8 Sek. 100 % Waffenschaden im Nahkampf, auf
--     den die Vorlage gebaut ist (33 Punkte Überleben, Lacerating Strikes, Predator's Edge für zwei Waffen); er kostet
--     höchstens eine verschobene Schuss-Gelegenheit je Wechsel auf Abstand. Dazu erkennt ezCombat („Nach Talentbaum“,
--     pick.known = 1317257) die Vorlage am Tritt als Nahkampf – ohne ihn wählte es „Überleben (Fernkampf)“. Einen
--     Vergleich in Zahlen gibt es nicht (keine berechnete Rotation kennt die Kopplung); die Wahl war darum eine Frage
--     mit Empfehlung „behalten“; am 14.12.2026 entschieden: behalten. Der Vermerk nennt die Kopplung.
--   Nachgelesen am 14.12.2026 (Einträge 07., 08., 09., 10. und 11.12.; 05. und 06.12. hat der Thread keinen Eintrag;
--     Fundliste docs/build-71427.md): mit Vermerk die Klassen-Abstimmung vom 07.12. – Thick Hide (Rüstung je Stufe 1/2/3),
--     Lacerate (20 % Waffenschaden je Stapel, weniger Bedrohung), Primal Bite (weniger Bedrohung), Improved Righteous Fury
--     (4/8/12 % weniger Schaden), Holy Shock (+20 % Grundheilung), Oath of Light (etwa +50 %), Holy Shield (etwa 18 %
--     weniger Schaden), Shadow Weaving (3 % je Stapel), Improved Mind Flay (laut Thread 18/25 %, laut Tabellen 18/35 %),
--     Mutilate (100 % Waffenschaden, +50 % gegen vergiftete Ziele), Aggression (10/20/30 %), Hemorrhage (145/210 %,
--     +40 % für Rupture und Garrote), Boot Knife (der nächste Finishing Move kostet 10 Energie weniger), Death Mark
--     (Obergrenze des gespeicherten Schadens +50 %), Call of Thunder (50 % weniger Mana für Lightning Bolt und Chain
--     Lightning), Lightning Mastery (Abklingzeit 2 statt 3 Minuten), Maelstrom Weapon (Zaubertreffer 1/3/5/7/9 %, Lightning
--     Bolt je Stapel 3/6/9/12/15 % stärker); dazu Summon Hawk (08.12.: die Kürzung vom 04.12. war zu stark und ist
--     berichtigt) und Ice Barrier (11.12.: Ränge 1–3 absorbieren mehr, Rang 4 unverändert – zählt beim Leveln). Damit
--     verlieren Lacerate, Lightning Mastery und Boot Knife ihren Platz unter „bewusst ohne Vermerk“ oben (ihre älteren
--     Einträge waren Anzeige bzw. Randfall). Bewusst ohne Vermerk: Entrapment (10.12.: wurde von Explosive Trap nicht
--     ausgelöst) und Natural Reaction (07.12.: Ausweichen 2/4/6/8/10 %) – in keiner Vorauswahl (Natural Reaction seit dem 15.12. mit
--     Vermerk für die berechneten, unten); Dual Wield
--     Specialization des Schurken (Schaden der Schildhand-Waffe 50/100 % statt 25/50 % laut Tabellen von 71346) – der
--     Thread nennt die Änderung nicht, die Vorauswahlen nehmen das Talent schon 2/2.
--   Nachgelesen am 15.12.2026: alle Einträge des Threads (05.11.–14.12.) gegen die berechneten Verteilungen
--     (ezTalent/Computed.lua; die Vermerke gelten für recherchierte und berechnete gleich, Templates.PresetHotfixes).
--     Bisher war der Thread nur gegen die Talentnamen der Vorauswahl gelesen; 45 Talente stehen nur in berechneten
--     Verteilungen. Mit Vermerk: Eye for an Eye (03.12.: traf das aktuelle Ziel statt des Angreifers und löste bei
--     kritischer Heilung über Zeit aus; Vergeltung – berechnet, – Leveln, – PvP), Natural Reaction (07.12.: Ausweichen
--     2/4/6/8/10 %; Bär, Katze – PvP, Katze – Überleben; „Wilder Kampf – Hybrid“ bleibt wie recherchiert ohne das
--     Talent – Antwort des Nutzers vom 14.12.2026 auf die Sammelfrage „wie gebaut“: „Alle so lassen (Empfohlen)“),
--     Relentless Strikes (03.12.: wirkte mit weniger Punkten wie 5/5 – Vermerk nur unter 5/5, below = 5:
--     Meucheln 3/5, Meucheln – PvP 2/5; die Vorauswahlen mit 5/5 bleiben ohne). Neu im Thread ist der Eintrag vom
--     14.12.: Winter's Chill – die Chance, mit Frostbolt auszulösen, richtet sich nach der Zauberzeit des gewirkten
--     Frostbolts im Verhältnis zu dessen längster. Die Anmerkung der Entwickler rechnet vor: 1 Sek. mit Improved
--     Frostbolt 40 %, 1,5 Sek. ohne 50 % – die längste zählt also samt Improved Frostbolt (2,5 bzw. 3 Sek.), und fünf
--     Stapel sollen im Mittel so lange dauern wie fünf Frostbolts des höchsten Rangs, gleich mit welchem Rang. Vermerk
--     in den drei Frost-Vorlagen, in keiner berechneten Verteilung.
--     Neu bewertet am 15.12.2026 (Leitlinie 12; ein Vermerk allein genügt nicht): Alle drei Frost-Vorlagen nehmen
--     Improved Frostbolt 5/5 (−0,1 Sek. je Rang, 11070) und Winter's Chill 5/5 (Chance 20/40/60/80/100 %, 11180; beides
--     tools/daten/wago/talente.lua, Build 71427). Frostbolt hat ab Rang 5 (8406, Stufe 26) bis Rang 11 die volle
--     Zauberzeit von 3 Sek. (zauber.lua; Rang 1–4: 1,5/1,8/2,2/2,6 Sek.), mit Improved Frostbolt 5/5 also 2,5 Sek. –
--     genau die längste, auf die sich der Hotfix bezieht: 2,5/2,5 = 100 % der Chance wie vor dem Hotfix, bei
--     „Frost – Tiefer Frost“, „Frost – Raid (Kältekegel)“ und „Frost – Leveln (mit Arkan)“ gleich. Auch beim Leveln:
--     Winter's Chill liegt in Reihe 6 und braucht 25 Punkte in Frost (need = 25), also frühestens Stufe 34 (ein Punkt je
--     Stufe ab 10) – dann wirkt jeder Magier ohne Absicht schon Rang 5 oder höher. Seltener wird es nur mit bewusst
--     niedrigerem Rang: Rang 1–4 mit Improved Frostbolt 1,0/1,3/1,7/2,1 Sek. = 40/52/68/84 % der Chance (etwa Rang 1 als
--     billige Verlangsamung). Ob Tempo mitzählt, sagt der Hotfix nicht. Ergebnis: Die drei Vorlagen gelten unverändert
--     und ergeben weiter Sinn; der Vermerk bleibt, weil sich die Wirkung für niedrigere Ränge geändert hat. Das
--     Rechenmodell bleibt ohne Eintrag in M.TREE_HOTFIXES: Es rechnet mit dem höchsten Rang, dessen Chance gleich bleibt,
--     und wählt das Talent ohnehin nicht (sim-frost: 4,06 für 5 Punkte). Der übrige Eintrag
--     vom 14.12. betrifft Schlachtzüge, Gegenstände und Quests. Bewusst ohne Vermerk, auch in den berechneten:
--     Grundfähigkeiten, die ein Talent nur verbessert (Mend Pet und Health Funnel +25 %, 08.12.; Drain Life Ränge 1–5,
--     11.12.; Arcane Shot, 10.11. und 04.12. – für Improved Mend Pet, Improved Health Funnel, Improved Drains, Improved
--     Arcane Shot), Shadow Focus mit Mana Burn (01.12.; Mana Burn zählt auch im Rechenmodell nicht, Improved Mana Burn
--     ändert sich nicht), die Randfälle oben (Thundering Strikes, Hack and Slash, Weaponmaster, Demonic Sacrifice,
--     Demonic Aegis, Spirit of Redemption, Feral Charge) und Entrapment bzw. Intensity (in keiner Verteilung). Die
--     übrigen Talente nur der berechneten Verteilungen nennt der Thread nicht.
-- Ein Vermerk mit Hotfix-Tag „Datum“ nennt den Tag der letzten Wirkungsänderung laut Thread (je Talent eine Zeile; frühere
-- Änderungen im Kommentar). build = „<Build>“ heißt: die neuen Werte stehen auch in den Client-Tabellen dieses Builds
-- (laut wago.tools, Produkt wowf; Leitlinien 11 und 12) – nur dort gesetzt, wo der Wert in den Tabellen nachgeprüft ist:
-- Wrack (Grundwert 36 » 25,2 = 30 % weniger, Wirkung 2 ohne Schadensaufschlag), Bane of Havoc (globale Abklingzeit
-- 1,5 Sek.), Mental Dexterity (33/66/100 %), Maelstrom Weapon (20 % je Stapel auf allen Rängen), Stormstrike (100 %
-- Waffenschaden, Abklingzeit 8 Sek.), Wild Growth (Koeffizient 0,066), Vampiric Embrace (10 %,
-- dazu 100 % mehr Heilung für dich selbst), Arcane Blast (Dauer 18 Sek.). build belegt die Werte, nicht jede Änderung
-- des genannten Tages: bei Maelstrom Weapon und Wild Growth stammen die Werte vom 10. bzw. 13.11., der Tag 16.11. ist
-- eine Verhaltensänderung, bei Arcane Blast und Bane of Havoc die Werte vom 06. bzw. 10.11., der Tag 01.12. ebenso. Am
-- 05.12.2026 gegen Build 1.60.1.71309 nachgesehen: Die Werte stehen unverändert in den Tabellen (der Vergleich
-- 71139 » 71309 nennt keines dieser Talente und keinen ihrer Zauber). Seit 71309 stehen auch die Werte vom 25.11. in den
-- Tabellen: Starlight Wrath (Starfire in der Familienmaske), Moon and Stars (50/100 %), Improved Starfire (2 Ränge,
-- 8/15 %), Eclipse (7/13/20 % Krit. für Wrath), Moonkin Form (+10 % Arkan- und Naturschaden), Genesis (Tranquility und
-- Hurricane in den Familienmasken), Oath of Light (Dauer 3600 Sek.). Am 14.12.2026 gegen Build 1.60.1.71427 nachgesehen
-- (dazwischen 71346): Die Werte all dieser Vermerke stehen unverändert in den Tabellen; seit 71346 dazu Lone Wolf (15 %),
-- Trueshot Aura (90 auf dem höchsten Rang), Strider Kick (Kategorie 2 wie Aimed Shot und Multi-Shot) und die Werte vom
-- 07.12. (Thick Hide, Lacerate, Improved Righteous Fury, Holy Shock, Oath of Light, Holy Shield, Shadow Weaving,
-- Mutilate, Aggression, Hemorrhage, Boot Knife, Call of Thunder, Lightning Mastery, Maelstrom Weapon). Ohne build bleiben
-- Summon Hawk (die Tabellen führen die Kürzung vom 04.12., 1293241 Grundwert 32 » 24, aber nicht die Berichtigung vom
-- 08.12.), Primal Bite und Lacerates Bedrohung (keine Tabellenzahl), Improved Mind Flay (Tabellen 18/35 %, Thread
-- 18/25 %), Death Mark (die Obergrenze hat keine Tabellenzahl) und Ice Barrier (11.12., in 71427 noch nicht). Am
-- 15.12.2026 dazu: Natural Reaction mit build (2/4/6/8/10 % seit 71346, in 71427 unverändert); Eye for an Eye,
-- Relentless Strikes und Winter's Chill ohne (Verhalten, keine Tabellenzahl; der 14.12. ist nach 71427). Ohne build
-- ist der Thread die einzige Quelle; die meisten davon ändern Verhalten ohne eigene
-- Tabellenzahl (was ein Talent auslöst, verbraucht oder trifft). Ob die Tabellen bei Two-Handed Weapon Specialization,
-- Soul Siphon, Lightning Overload und Natural Instinct Werte führen (Schulmaske, Zauberauswahl, Grundwert), ist noch
-- nicht nachgeprüft (docs/roadmap/ezTalent.md, „Offen“). Nach einem Build-Wechsel prüft
-- Tests/run.lua, dass der Build hier zu ezTalent/Computed.lua passt (docs/wago-tools.md, „Neuer Client-Stand“).
--   Nachgelesen am 19.12.2026: Einträge vom 15., 16., 17. und 18.12. (kein Eintrag vom 19.12.), gegen Vorauswahl und
--     berechnete Verteilungen. Die Tabellen von Build 71427 sind vom 14.12. – kein neuer Vermerk trägt build.
--     15.12.: Paladin – Holy Shock (Grundheilung +100 %), Oath of Light (Bonus auf Holy Shock +74 %, auf Flash of Light
--     +100 %, kostet kein Mana mehr), Infusion of Light (keine Aufladungen mehr: Holy Light 1 Sek. schneller für die
--     vollen 15 Sek.), Illumination (70 % statt 50 % Mana zurück), Light's Vigil (alle Ränge 20 % weniger Mana).
--     Priester – Soul Warding (60 % statt 15 % weniger Mana für Power Word: Shield), Penance (Grundheilung +100 %),
--     Power Infusion (wirkt immer auch auf den Priester; Power Word: Shield profitiert davon). Schamane – Riptide
--     (Abklingzeit 8 statt 12 Sek., 20 % statt 10 % Zaubermacht je Tick, erster Tick sofort, Bonus auf Chain Heal 50 %
--     statt 25 %), Purification (dazu Zauberzeit von Healing Wave und Chain Heal −0,1 bis −0,5 Sek.), Tidal Focus
--     (Heil-Manakosten −2 bis −10 % statt −1 bis −5 %), Mana Tide Totem (alle Ränge +25 % Mana). Krieger – Spearing
--     Strike (erzeugt 15 Wut, statt 15 zu kosten, Abklingzeit 15 statt 20 Sek., der erhöhte Schaden gilt auch gegen
--     Ziele mit körperlichem Absorptionsschild), Mortal Strike (150 % statt 100 % Waffenschaden), Enrage (30 % Chance auf
--     2/4/6/8/10 % nach jedem erlittenen Treffer – so führen es die Tabellen schon –, dazu 100 % Chance auf
--     5/10/15/20/25 % nach einem erlittenen kritischen Treffer; 16.12.: dieser Bonus stimmt jetzt), Iron Will (3 statt
--     5 Punkte, 5/10/15 %; 18.12.: wirkt jetzt). 17.12.: Magier – Arcane Wrath profitiert von Arcane Subtlety und der
--     Gnom-Volksfähigkeit Eureka!, Counterspell von Arcane Subtlety; Hexenmeister – der Kanal von Rain of Fire
--     profitierte von Tempo (kein Talent). Der Rest der Einträge betrifft Berufe und Reittiere.
--     Neu bewertet (Leitlinie 12): Jede betroffene Vorauswahl gilt (kein Talent verliert Lage, Rang oder Vorgänger;
--     Iron Will steht in keiner), ist aktuell und ergibt weiter Sinn – jede Änderung stärkt ein gewähltes Talent oder
--     senkt seine Kosten, keine Vorauswahl verliert dadurch ihren Zweck: „Furor – Zwei Waffen“, „Waffen – Zweihand“ und
--     „Waffen – Leveln“ nehmen Enrage 5/5 und Spearing Strike bzw. Mortal Strike (alle stärker); „Heilig – Lichtwacht“
--     nimmt Illumination, Infusion of Light, Oath of Light, Holy Shock und Light's Vigil; „Disziplin – Schild/Tank“
--     und „– Leveln“ nehmen Soul Warding, Penance und Power Infusion; „Wiederherstellung – Heiler“ nimmt Tidal Focus,
--     Purification und Riptide; „Arkan – Arkan/Feuer“ und die Frost- und Feuer-Vorlagen mit Arcane Subtlety behalten
--     es (für Arcane Wrath jetzt auch wirksam). Keine frei gewordenen Punkte: nur Iron Will verliert Ränge. Berechnet
--     ändern sich drei Krieger-Verteilungen (Computed.lua vom 19.12.): „Waffen – PvP“ und „Furor – PvP“ nehmen Iron
--     Will 3/3 statt 2 (dafür Improved Bloodrage 1 statt 2), „Furor – Überleben“ Enrage 5 statt 4 (ohne Furious
--     Precision). Bewusst ohne Vermerk: Iron Will – eine Änderung des Höchstrangs, keine Wirkungsänderung („der Baum
--     bleibt gültig“ träfe nicht zu); die berechneten Verteilungen nennen den Hotfix in der Quelle ihrer Werte.
--   Build-Wechsel 1.60.1.71427 » 1.60.1.71542 (22.12.2026; Tabellen vom 18.12.) und Thread nachgelesen am 22.12.2026
--     (neuester Eintrag 18.12., für Klassen nur Iron Will „wirkt jetzt“; kein Eintrag vom 19. bis 22.12.): Die Werte
--     vom 15.12. stehen jetzt in den Tabellen – Holy Shock (134/274), Illumination (70 % auf allen Rängen), Infusion of
--     Light, Oath of Light (keine Kosten), Light's Vigil (585 statt 730 Mana), Penance (252), Power Infusion (Wirkung 3
--     und 4 neu), Soul Warding (60 %), Riptide (Abklingzeit 8 Sek., 20 % Zaubermacht, Chain Heal 50 %), Purification
--     (Zauberzeit −0,1 bis −0,5 Sek.), Tidal Focus (2–10 %), Mana Tide Totem (110), Enrage (100 % auf 5–25 % nach
--     kritischem Treffer), Mortal Strike (150 %), Spearing Strike (erzeugt 15 Wut, 15 Sek.), Iron Will (3 Ränge, 5/10/15 %)
--     – dazu Ice Barrier vom 11.12. (Ränge 1–3 höher). Diese Vermerke tragen build = B; ihre Einträge in M.TREE_HOTFIXES
--     (tools/talent_sim.lua) sind gestrichen, model entfällt. Nur Arcane Subtlety (17.12., Arcane Wrath) führen die
--     Tabellen noch nicht: der Eintrag bleibt, jetzt für 71542. Neu bewertet (Leitlinie 12): Jede Vorauswahl gilt, ist
--     aktuell und ergibt Sinn wie am 19.12.; die neu berechneten Verteilungen wählen dieselben Talente (docs/build-71542.md).
--   Build-Wechsel 1.60.1.71542 » 1.60.1.71619 (23.12.2026; Thread nachgelesen am 23.12., neuester Eintrag weiter 18.12.):
--     Arcane Subtlety führt Arcane Wrath jetzt in den Tabellen – build = B statt model, der Eintrag im Rechenmodell ist
--     gestrichen. Arcane Wrath bleibt ohne build: dass Arcane Wrath von der Gnom-Fähigkeit Eureka! profitiert, zeigen die
--     ausgelieferten Tabellen nicht (ihre Familienmaske ist nicht ausgewertet, der Vergleich nennt Eureka! nicht) – die
--     Hälfte des Vermerks ist nicht belegt. Die übrigen Vermerke mit build sind gegen 71619 nachgesehen: unverändert; der
--     Vergleich nennt dazu Arcane Blast (Schaden 32 » 36) – der Wert des Vermerks, die Dauer von 18 Sek., gilt weiter.
--     Die neu berechneten Verteilungen wählen dieselben Talente (docs/build-71619.md).
--     Vermerke mit model = true (derzeit keine): die Wirkung ist in den berechneten Verteilungen nach dem Hotfix-Text eingerechnet
--     (M.TREE_HOTFIXES; ihre Quelle nennt den Hotfix) – der Vermerk gilt darum nur für recherchierte Vorauswahlen.
ns.PRESET_HOTFIX_READ = "2026-12-23"   -- so weit ist der Sammelthread gelesen (Tooltip der Vermerke nennt das Datum)
local B = "1.60.1.71619"                -- Build der Client-Tabellen, gegen den die Werte der Vermerke geprüft sind
ns.PRESET_HOTFIXES = {
    WARRIOR = { { "Sweeping Strikes", "2026-11-10" },                                -- verliert keine Aufladung ohne zweites Ziel
        { "Unbridled Wrath", "2026-11-16" },                                         -- löst jetzt auch durch Cleave und Heroic Strike aus
        { "Flurry", "2026-11-16" },                                                  -- Cleave und Heroic Strike verbrauchen keine Stapel mehr
        { "Reckless Swings", "2026-11-16" },                                         -- löst jetzt auch durch Cleave und Heroic Strike aus
        { "Enrage", "2026-12-16", build = B },                                       -- 15.12.: dazu 100 % Chance auf 5/10/15/20/25 % nach
                                                                                     -- einem erlittenen kritischen Treffer; 16.12.: der
                                                                                     -- Bonus stimmt jetzt
        { "Spearing Strike", "2026-12-15", build = B },                              -- erzeugt 15 Wut, statt 15 zu kosten; Abklingzeit
                                                                                     -- 15 statt 20 Sek.
        { "Mortal Strike", "2026-12-15", build = B } },                              -- 150 % statt 100 % Waffenschaden
    PALADIN = { { "Unsealed Wrath", "2026-11-11" },                                  -- im Thread „Unsealed Fury“: keine Echos mehr
                                                                                     -- durch Angriffe des Windzorntotems
        { "Two-Handed Weapon Specialization", "2026-11-19" },                        -- erhöht jetzt allen Heiligschaden mit Zweihandwaffe
        { "Oath of Light", "2026-12-15", build = B },                                -- 25.11.: Dauer jetzt 60 Minuten; 07.12.:
                                                                                     -- Wirkung etwa +50 % (beides in den Tabellen);
                                                                                     -- 15.12.: Bonus auf Holy Shock +74 %, auf Flash
                                                                                     -- of Light +100 %, kostet kein Mana mehr (seit
                                                                                     -- Build 71542 in den Tabellen – darum build)
        { "Sanctified Judgement", "2026-12-03" },                                    -- gibt mit Benediction nicht mehr zu viel
                                                                                     -- Mana zurück („Sanctified Judgements“)
        { "Holy Shock", "2026-12-15", build = B },                                   -- 07.12.: Grundheilung +20 % (in den Tabellen);
                                                                                     -- 15.12.: Grundheilung +100 % (seit 71542)
        { "Infusion of Light", "2026-12-15", build = B },                            -- keine Aufladungen mehr: Holy Light 1 Sek.
                                                                                     -- schneller für die vollen 15 Sek.
        { "Illumination", "2026-12-15", build = B },                                 -- 70 % statt 50 % Mana zurück
        { "Light's Vigil", "2026-12-15", build = B },                                -- alle Ränge 20 % weniger Mana
        { "Improved Righteous Fury", "2026-12-07", build = B },                      -- 4/8/12 % statt 3/6/9 % weniger Schaden
        { "Holy Shield", "2026-12-07", build = B },                                  -- etwa 18 % weniger Schaden
        { "Eye for an Eye", "2026-12-03" } },                                        -- trifft den Angreifer statt des aktuellen Ziels, nicht
                                                                                     -- mehr bei kritischer Heilung über Zeit (nur berechnet)
    WARLOCK = { { "Soul Siphon", "2026-11-10" },                                     -- Gebrechen: Wirkung umgebaut (06.11.: Wrack
        { "Wrack", "2026-11-10", build = B },                                        -- verstärkt sich nicht mehr selbst)
        { "Bane of Havoc", "2026-12-01", build = B } },                              -- 10.11.: löst die globale Abklingzeit aus; 01.12.:
                                                                                     -- wirkt weiter nach Zielwechsel bzw. Verschwinden
    SHAMAN = { { "Mental Dexterity", "2026-11-10", build = B },                      -- Verstärkung: Werte (live 12.11.)
        { "Maelstrom Weapon", "2026-12-07", build = B },                             -- Werte 10.11. (live 12.11.); 16.11.: wirkt nicht mehr auf zwei
                                                                                     -- Zauber; 07.12.: Zaubertreffer, Lightning Bolt je Stapel stärker
        { "Stormstrike", "2026-11-10", build = B },
        { "Lightning Overload", "2026-11-09" },                                      -- richtiger Schaden für Blitzschlag
        { "Flurry", "2026-11-17" },                                                  -- verliert keine Stapel mehr durch Angriffe des Windzorntotems
        { "Call of Thunder", "2026-12-07", build = B },                              -- dazu 50 % weniger Mana für Lightning Bolt
                                                                                     -- und Chain Lightning
        { "Lightning Mastery", "2026-12-07", build = B },                            -- Abklingzeit 2 statt 3 Minuten
        { "Riptide", "2026-12-15", build = B },                                      -- Abklingzeit 8 statt 12 Sek., 20 % statt 10 %
                                                                                     -- Zaubermacht je Tick, erster Tick sofort, Bonus
                                                                                     -- auf Chain Heal 50 % statt 25 %
        { "Purification", "2026-12-15", build = B },                                 -- dazu Zauberzeit von Healing Wave und Chain Heal
                                                                                     -- −0,1 bis −0,5 Sek.
        { "Tidal Focus", "2026-12-15", build = B },                                  -- Heil-Manakosten −2 bis −10 % statt −1 bis −5 %
        { "Mana Tide Totem", "2026-12-15", build = B } },                            -- alle Ränge +25 % Mana (nur berechnet)
    HUNTER = { { "Summon Hawk", "2026-12-08" },                                      -- Werte 10.11. (Manakosten, Falkenschaden); 25.11.:
                                                                                     -- greift auch bei passivem Begleiter das Ziel an,
                                                                                     -- Krit. der Falken berichtigt; 04.12.: etwa 25 %
                                                                                     -- weniger Schaden (seit 71346 in den Tabellen);
                                                                                     -- 08.12.: die Kürzung war zu stark (nicht in den
                                                                                     -- Tabellen)
        { "Lone Wolf", "2026-12-04", build = B },                                    -- 15 % statt 20 % mehr Schaden ohne Begleiter
        { "Trueshot Aura", "2026-12-04", build = B },                                -- 90 statt 100 Fernkampf-Angriffskraft (höchster Rang)
        { "Strider Kick", "2026-12-04", build = B } },                               -- teilt die Abklingzeit mit Aimed Shot und
                                                                                     -- Multi-Shot (Kategorie 2)
    DRUID = { { "Nature's Swiftness", "2026-11-10" },                                -- wirkt auch auf Wild Growth
        { "Natural Instinct", "2026-11-09" },                                        -- gilt jetzt für Lacerate und Pounce
        { "Rend and Tear", "2026-11-11" },                                           -- wirkt auch auf die Blutung von Pounce
        { "Bloom", "2026-11-06" },                                                   -- heilt das Ziel jetzt richtig
        { "Wild Growth", "2026-11-16", build = B },                                  -- 13.11.: Heilwert 6,6 % statt 3,3 %, nicht mehr im
                                                                                     -- Laufen; 16.11.: die Ränge gehen in die Abklingzeit
        { "Genesis", "2026-11-25", build = B },                                      -- 16.11.: auch die Blutung von Pounce; 25.11.: auch
                                                                                     -- Hurricane und Tranquility
        { "Starlight Wrath", "2026-11-25", build = B },                              -- hieß Improved Wrath, verkürzt auch Starfire
        { "Moon and Stars", "2026-11-25", build = B },                               -- hieß Improved Moonfire, Starfire verliert bei
                                                                                     -- Schaden seltener Zauberzeit
        { "Improved Starfire", "2026-11-25", build = B },                            -- nur noch 2 Ränge (8/15 %); seit dem 15.12. in
                                                                                     -- keiner Vorauswahl, nur in „Gleichgewicht
                                                                                     -- (berechnet)“
        { "Eclipse", "2026-11-25", build = B },                                      -- erhöht dazu immer die Krit. von Wrath
        { "Moonkin Form", "2026-11-25", build = B },                                 -- dazu +10 % Arkan- und Naturschaden
        { "Thick Hide", "2026-12-07", build = B },                                   -- Rüstung je Stufe 1/2/3 statt 0,67/1,33/2
        { "Lacerate", "2026-12-07", build = B },                                     -- 20 % statt 10 % Waffenschaden je Stapel;
                                                                                     -- weniger Bedrohung (nicht in den Tabellen)
        { "Primal Bite", "2026-12-07" },                                             -- weniger Bedrohung (Faktor 2,1 statt 3)
        { "Natural Reaction", "2026-12-07", build = B } },                           -- Ausweichen 2/4/6/8/10 % statt 1–5 % (nur berechnet)
    PRIEST = { { "Twilight Focus", "2026-11-11" },                                   -- wirkt in Schattengestalt
        { "Power Infusion", "2026-12-15", build = B },                               -- 09.11.: bleibt auf Verbündeten bestehen; 15.12.:
                                                                                     -- wirkt immer auch auf den Priester selbst
        { "Soul Warding", "2026-12-15", build = B },                                 -- 60 % statt 15 % weniger Mana für Power Word: Shield
        { "Penance", "2026-12-15", build = B },                                      -- Grundheilung +100 %
        { "Dark Inspiration", "2026-11-23" },                                        -- gibt durch Mind Flay jetzt den richtigen Anteil
                                                                                     -- Willenskraft
        { "Vampiric Embrace", "2026-11-16", build = B },                             -- heilt 10 % statt 20 % des Schattenschadens, dich selbst
                                                                                     -- doppelt (laut Thread allein unverändert)
        { "Shadow Weaving", "2026-12-07", build = B },                               -- 3 % statt 2 % Schattenschaden je Stapel
        { "Improved Mind Flay", "2026-12-07" } },                                    -- laut Thread 18/25 %, laut Tabellen 18/35 %
                                                                                     -- (statt 10/20 %) – darum ohne build
    MAGE = { { "Arcane Concentration", "2026-12-01" },                               -- 09.11.: Chance auf Zauber und jedes Geschoss
                                                                                     -- verteilt; 01.12.: Blizzard einmal je Welle
        { "Arcane Blast", "2026-12-01", build = B },                                 -- 06.11.: Dauer wie vorgesehen 18 Sekunden; 01.12.:
                                                                                     -- Frostfire Bolt nur noch mit einfachem Nutzen
        { "Heating Up", "2026-12-01" },                                              -- zweiter Pyroblast direkt danach ohne die Stapel
        { "Fingers of Frost", "2026-12-01" },                                        -- einmal je Welle von Blizzard statt je Ziel
        { "Ice Barrier", "2026-12-11", build = B },                                  -- Ränge 1–3 absorbieren mehr (Rang 4 gleich;
                                                                                     -- in Build 71427 noch nicht in den Tabellen)
        { "Arcane Wrath", "2026-12-17" },                                            -- profitiert jetzt von Arcane Subtlety und der
                                                                                     -- Gnom-Volksfähigkeit Eureka!
        { "Arcane Subtlety", "2026-12-17", build = B },                              -- gilt jetzt auch für Arcane Wrath und Counterspell
        { "Winter's Chill", "2026-12-14" } },                                        -- Chance mit Frostbolt nach dessen Zauberzeit
                                                                                     -- im Verhältnis zur längsten (samt Improved
                                                                                     -- Frostbolt): Höchstrang wie vorher, niedrigere
                                                                                     -- Ränge seltener (Bewertung oben)
    ROGUE = { { "Blade Flurry", "2026-11-20" },                                      -- Shank trifft jetzt ein weiteres Ziel
        { "Preparation", "2026-12-03" },                                             -- setzt auch die Abklingzeiten von Shank zurück
        { "Mutilate", "2026-12-07", build = B },                                     -- 100 % Waffenschaden, +50 % gegen vergiftete Ziele
        { "Aggression", "2026-12-07", build = B },                                   -- 10/20/30 % statt 5/10/15 %
        { "Hemorrhage", "2026-12-07", build = B },                                   -- 145/210 % Waffenschaden, +40 % für Rupture
                                                                                     -- und Garrote
        { "Boot Knife", "2026-12-07", build = B },                                   -- der nächste Finishing Move kostet 10 Energie
                                                                                     -- weniger
        { "Death Mark", "2026-12-07" },                                              -- Obergrenze des gespeicherten Schadens +50 %
        { "Relentless Strikes", "2026-12-03", below = 5 } },                         -- wirkte mit weniger Punkten wie 5/5 (Vermerk nur
                                                                                     -- unter 5/5)
}

local function S(site, path, stand, role, note)
    return { site = site, path = path, stand = stand, role = role, note = note }
end

-- Liste aus zwei Teilen (gemeinsame Abschnitte mehrerer Bäume nur einmal aufschreiben)
local function With(list, extra)
    local out = {}
    for _, t in ipairs(list) do out[#out + 1] = t end
    for _, t in ipairs(extra) do out[#out + 1] = t end
    return out
end

---------------------------------------------------------------------------
-- Krieger (Bäume: 1 Waffen, 2 Furor, 3 Schutz)
---------------------------------------------------------------------------

P.WARRIOR = {
    { key = "fury-dual", name = { de = "Furor – Zwei Waffen", en = "Fury – dual wield" }, tree = 2, split = "18/33/0",
      grade = "checked", purpose = { "dungeon", "raid" }, read = R,
      sources = { S("IV", "fury-warrior-melee-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("MOB", "classes/fury-warrior-guide", "2026-11-06", "core"),
          S("KL", "build-guerrier-fureur-wow-forever/", "2026-11-06", "core"),
          S("WG", "wow-forever-fury-warrior", "2026-11-04", "derived"),
          S("RB", "warrior/", "2026-11-08", "derived") },
      talents = {
          { 1, 3, "Improved Heroic Strike", "Verb. heldenhafter Stoß" }, { 1, 3, "Improved Rend", "Verb. Verwunden" },
          { 1, 3, "Improved Tactical Mastery", "Verb. Taktiker" }, { 1, 2, "Improved Overpower", "Verb. Überwältigen" },
          { 1, 1, "Anger Management", "Aggressionskontrolle" }, { 1, 3, "Deep Wounds", "Tiefe Wunden" },
          { 1, 1, "Spearing Strike", "Aufspießender Stoß" }, { 1, 2, "Impale", "Durchbohren" },
          { 2, 5, "Cruelty", "Grausamkeit" }, { 2, 5, "Unbridled Wrath", "Entfesselter Zorn" },
          { 2, 3, "Furious Precision", "Zornige Präzision" }, { 2, 5, "Enrage", "Wutanfall" },
          { 2, 5, "Dual Wield Specialization", "Beidhändigkeits-Spez." }, { 2, 1, "Reckless Swings", "Tollkühne Schwünge" },
          { 2, 2, "Improved Berserker Rage", "Verb. Berserkerwut" }, { 2, 1, "Death Wish", "Todeswunsch" },
          { 2, 2, "Improved Whirlwind", "Verb. Wirbelwind" }, { 2, 3, "Flurry", "Schlaghagel" },
          { 2, 1, "Bloodthirst", "Blutdurst" },
      } },
    { key = "arms-2h", name = { de = "Waffen – Zweihand", en = "Arms – two-handed" }, tree = 1, split = "32/17/2",
      grade = "checked", purpose = { "dungeon", "raid" }, read = R,
      sources = { S("IV", "arms-warrior-melee-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("MOB", "classes/arms-warrior-guide", "2026-11-12", "core"),
          S("RB", "warrior/", "2026-11-08", "derived") },
      talents = {
          { 1, 3, "Improved Heroic Strike", "Verb. heldenhafter Stoß" }, { 1, 3, "Improved Rend", "Verb. Verwunden" },
          { 1, 3, "Improved Tactical Mastery", "Verb. Taktiker" }, { 1, 2, "Improved Overpower", "Verb. Überwältigen" },
          { 1, 1, "Anger Management", "Aggressionskontrolle" }, { 1, 3, "Deep Wounds", "Tiefe Wunden" },
          { 1, 1, "Spearing Strike", "Aufspießender Stoß" },
          { 1, 3, "Two-Handed Weapon Specialization", "Zweihandwaffen-Spez." }, { 1, 2, "Impale", "Durchbohren" },
          { 1, 2, "Bloodthrill", "Rausch des Blutes" }, { 1, 1, "Sweeping Strikes", "Weitreichende Stöße" },
          { 1, 5, "Weaponmaster", "Waffenmeister" }, { 1, 2, "Improved Slam", "Verb. Zerschmettern" },
          { 1, 1, "Mortal Strike", "Tödlicher Stoß" },
          { 2, 5, "Cruelty", "Grausamkeit" }, { 2, 5, "Unbridled Wrath", "Entfesselter Zorn" }, { 2, 5, "Enrage", "Wutanfall" },
          { 2, 1, "Reckless Swings", "Tollkühne Schwünge" }, { 2, 1, "Improved Execute", "Verb. Hinrichten" },
          { 3, 2, "Improved Bloodrage", "Verb. Blutrausch" },
      } },
    { key = "prot-tank", name = { de = "Schutz – Tank", en = "Protection – tank" }, tree = 3, split = "5/15/31",
      grade = "single", purpose = { "tank" }, read = R,
      -- RankedBoost verteilt 13/0/38 (Seite aktualisiert 08.11., nachgeprüft 14.11.2026) – Kern gleich, Verteilung nicht
      sources = { S("IV", "protection-warrior-tank-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("RB", "warrior/#build=auth-warrior-protection-tank", "2026-11-08", "core", "split") },
      talents = {
          { 1, 5, "Deflection", "Abwehr" },
          { 2, 5, "Cruelty", "Grausamkeit" }, { 2, 5, "Lingering Rage", "Schwelende Wut" }, { 2, 5, "Enrage", "Wutanfall" },
          { 3, 5, "Shield Specialization", "Schild-Spez." }, { 3, 5, "Anticipation", "Vorahnung" },
          { 3, 3, "Improved Revenge", "Verb. Rache" }, { 3, 1, "Last Stand", "Letztes Gefecht" },
          { 3, 2, "Master of Defense", "Meister der Verteidigung" }, { 3, 3, "Defiance", "Trotz" },
          { 3, 1, "Vanguard", "Frontkämpfer" }, { 3, 2, "Improved Shield Wall", "Verb. Schildwall" },
          { 3, 1, "Concussion Blow", "Erschütternder Schlag" }, { 3, 2, "Focused Rage", "Fokussierte Wut" },
          { 3, 5, "Bastion", "Bastion" }, { 3, 1, "Shield Slam", "Schildschlag" },
      } },
    { key = "arms-leveling", name = { de = "Waffen – Leveln", en = "Arms – leveling" }, tree = 1, split = "32/19/0",
      grade = "single", purpose = { "leveling" }, read = R,
      sources = { S("MOB", "classes/warrior-leveling-guide", "2026-11-13", "exact") },
      talents = {
          { 1, 5, "Deflection", "Abwehr" }, { 1, 3, "Improved Rend", "Verb. Verwunden" },
          { 1, 2, "Improved Charge", "Verb. Sturmangriff" }, { 1, 2, "Improved Overpower", "Verb. Überwältigen" },
          { 1, 3, "Deep Wounds", "Tiefe Wunden" }, { 1, 1, "Spearing Strike", "Aufspießender Stoß" },
          { 1, 3, "Two-Handed Weapon Specialization", "Zweihandwaffen-Spez." }, { 1, 2, "Impale", "Durchbohren" },
          { 1, 2, "Bloodthrill", "Rausch des Blutes" }, { 1, 1, "Sweeping Strikes", "Weitreichende Stöße" },
          { 1, 5, "Weaponmaster", "Waffenmeister" }, { 1, 2, "Improved Slam", "Verb. Zerschmettern" },
          { 1, 1, "Mortal Strike", "Tödlicher Stoß" },
          { 2, 5, "Cruelty", "Grausamkeit" }, { 2, 2, "Lingering Rage", "Schwelende Wut" },
          { 2, 5, "Unbridled Wrath", "Entfesselter Zorn" }, { 2, 1, "Piercing Howl", "Durchdringendes Heulen" },
          { 2, 5, "Enrage", "Wutanfall" }, { 2, 1, "Reckless Swings", "Tollkühne Schwünge" },
      } },
    { key = "prot-leveling", name = { de = "Schutz – Leveln", en = "Protection – leveling" }, tree = 3, split = "5/15/31",
      grade = "single", purpose = { "leveling", "tank" }, read = R,
      sources = { S("MOB", "classes/warrior-leveling-guide", "2026-11-13", "exact") },
      talents = {
          { 1, 2, "Deflection", "Abwehr" }, { 1, 3, "Improved Rend", "Verb. Verwunden" },
          { 2, 5, "Cruelty", "Grausamkeit" }, { 2, 5, "Lingering Rage", "Schwelende Wut" }, { 2, 5, "Enrage", "Wutanfall" },
          { 3, 2, "Improved Bloodrage", "Verb. Blutrausch" }, { 3, 5, "Shield Specialization", "Schild-Spez." },
          { 3, 3, "Improved Revenge", "Verb. Rache" }, { 3, 3, "Improved Thunder Clap", "Verb. Donnerknall" },
          { 3, 1, "Last Stand", "Letztes Gefecht" }, { 3, 2, "Master of Defense", "Meister der Verteidigung" },
          { 3, 3, "Defiance", "Trotz" }, { 3, 1, "Vanguard", "Frontkämpfer" },
          { 3, 1, "Improved Shield Wall", "Verb. Schildwall" }, { 3, 1, "Concussion Blow", "Erschütternder Schlag" },
          { 3, 3, "Focused Rage", "Fokussierte Wut" }, { 3, 5, "Bastion", "Bastion" }, { 3, 1, "Shield Slam", "Schildschlag" },
      } },
}

---------------------------------------------------------------------------
-- Paladin (Bäume: 1 Heilig, 2 Schutz, 3 Vergeltung) – deutsche Namen nicht belegt
---------------------------------------------------------------------------

P.PALADIN = {
    { key = "holy-vigil", name = { de = "Heilig – Lichtwacht", en = "Holy – Light's Vigil" }, tree = 1, split = "31/8/12",
      grade = "single", purpose = { "healer" }, read = R,
      -- RankedBoost verteilt 31/20/0 (Schutz statt Vergeltung; Seite aktualisiert 08.11., nachgeprüft 14.11.2026)
      sources = { S("IV", "holy-paladin-healer-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("WG", "wow-forever-holy-paladin", "2026-11-04", "derived"),
          S("RB", "paladin/", "2026-11-08", "core", "split") },
      talents = {
          { 1, 5, "Spiritual Focus" }, { 1, 3, "Healing Light" }, { 1, 2, "Reverence" }, { 1, 2, "Purifying Power" },
          { 1, 1, "Divine Favor" }, { 1, 5, "Illumination" }, { 1, 1, "Holy Conduit" }, { 1, 2, "Infusion of Light" },
          { 1, 1, "Oath of Light" }, { 1, 1, "Holy Shock" }, { 1, 2, "Boundless Light" }, { 1, 5, "Holy Power" },
          { 1, 1, "Light's Vigil" },
          { 2, 5, "Divine Intellect" }, { 2, 1, "Guardian's Favor" }, { 2, 2, "Sacred Duty" },
          { 3, 5, "Benediction" }, { 3, 2, "Improved Judgement" }, { 3, 3, "Conviction" }, { 3, 2, "Pursuit of Justice" },
      } },
    { key = "prot-deep", name = { de = "Schutz – Tiefer Schutz", en = "Protection – deep protection" }, tree = 2,
      split = "0/35/16", grade = "checked", purpose = { "tank" }, read = R,
      sources = { S("IV", "protection-paladin-tank-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("WG", "wow-forever-protection-paladin", "2026-11-04", "exact"),
          S("CH", "paladin", "2026-11-10", "core") },
      talents = {
          { 2, 5, "Redoubt" }, { 2, 3, "Precision" }, { 2, 2, "Sacred Duty" }, { 2, 1, "Templar's Bulwark" },
          { 2, 2, "Shield Specialization" }, { 2, 3, "Toughness" }, { 2, 1, "Swift Judgement" },
          { 2, 3, "Improved Righteous Fury" }, { 2, 5, "Anticipation" }, { 2, 1, "Holy Shield" }, { 2, 5, "Reckoning" },
          { 2, 3, "Iron Creed" }, { 2, 1, "Shieldsworn" },
          { 3, 5, "Benediction" }, { 3, 2, "Improved Judgement" }, { 3, 3, "Conviction" },
          { 3, 3, "Sanctified Judgement" }, { 3, 2, "Pursuit of Justice" }, { 3, 1, "Sacred Arbiter" },
      } },
    { key = "ret-unsealed", name = { de = "Vergeltung – Entfesselter Zorn", en = "Retribution – Unsealed Wrath" }, tree = 3,
      split = "12/8/31", grade = "checked", purpose = { "dungeon", "raid" }, read = R,
      sources = { S("WG", "wow-forever-retribution-paladin", "2026-11-04", "exact"),
          S("KL", "build-paladin-vindicte-wow-forever/", "2026-11-09", "derived", "textdate"),
          S("RB", "paladin/", "2026-11-08", "core"),
          S("IV", "retribution-paladin-melee-dps-pve-spec-builds-talents", "2026-11-04", "core") },
      talents = {
          { 1, 5, "Divine Strength" }, { 1, 5, "Improved Seals" }, { 1, 2, "Holy Conduit" },
          { 2, 5, "Divine Intellect" }, { 2, 3, "Precision" },
          { 3, 5, "Benediction" }, { 3, 2, "Improved Judgement" }, { 3, 3, "Conviction" },
          { 3, 3, "Sanctified Judgement" }, { 3, 3, "Vindication" }, { 3, 1, "Seal of Command" }, { 3, 1, "Sacred Arbiter" },
          { 3, 3, "Two-Handed Weapon Specialization" }, { 3, 1, "Repentance" }, { 3, 3, "Vengeance" },
          { 3, 5, "Champion of the Light" }, { 3, 1, "Unsealed Wrath", nil, "Unsealed Fury" },
      } },
    { key = "ret-leveling", name = { de = "Vergeltung – Leveln", en = "Retribution – leveling" }, tree = 3, split = "12/8/31",
      grade = "checked", purpose = { "leveling" }, read = R,
      sources = { S("KL", "build-paladin-vindicte-leveling-wow-forever/", "2026-11-12", "exact"),
          S("CH", "paladin", "2026-11-04", "core") },
      talents = {
          { 1, 5, "Divine Strength" }, { 1, 2, "Reverence" }, { 1, 5, "Improved Seals" },
          { 2, 5, "Divine Intellect" }, { 2, 3, "Precision" },
          { 3, 5, "Deflection" }, { 3, 1, "Benediction" }, { 3, 2, "Improved Judgement" }, { 3, 3, "Conviction" },
          { 3, 3, "Sanctified Judgement" }, { 3, 1, "Seal of Command" }, { 3, 2, "Pursuit of Justice" },
          { 3, 1, "Sacred Arbiter" }, { 3, 3, "Two-Handed Weapon Specialization" }, { 3, 1, "Repentance" },
          { 3, 3, "Vengeance" }, { 3, 5, "Champion of the Light" }, { 3, 1, "Unsealed Wrath", nil, "Unsealed Fury" },
      } },
    { key = "shockadin", name = { de = "Vergeltung – Shockadin", en = "Retribution – Shockadin" }, tree = 3,
      split = "21/0/30", grade = "single", purpose = { "dungeon", "hybrid" }, read = R,
      sources = { S("IV", "retribution-paladin-melee-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("KL", "build-paladin-shockadin-wow-forever/", "2026-11-09", "core", "textdate") },
      talents = {
          { 1, 5, "Divine Strength" }, { 1, 2, "Reverence" }, { 1, 5, "Improved Seals" }, { 1, 2, "Purifying Power" },
          { 1, 1, "Divine Favor" }, { 1, 2, "Holy Conduit" }, { 1, 2, "Divine Precision" }, { 1, 1, "Oath of Light" },
          { 1, 1, "Holy Shock" },
          { 3, 5, "Benediction" }, { 3, 2, "Improved Judgement" }, { 3, 3, "Conviction" },
          { 3, 3, "Sanctified Judgement" }, { 3, 1, "Unyielding Faith" }, { 3, 1, "Seal of Command" },
          { 3, 2, "Pursuit of Justice" }, { 3, 1, "Sacred Arbiter" }, { 3, 3, "Two-Handed Weapon Specialization" },
          { 3, 1, "Repentance" }, { 3, 3, "Vengeance" }, { 3, 5, "Champion of the Light" },
      } },
}

---------------------------------------------------------------------------
-- Jäger (Bäume: 1 Tierherrschaft, 2 Treffsicherheit, 3 Überleben)
---------------------------------------------------------------------------

P.HUNTER = {
    { key = "bm-group", name = { de = "Tierherrschaft – Raid/Dungeon", en = "Beast Mastery – raid/dungeon" }, tree = 1,
      split = "31/20/0", grade = "checked", purpose = { "raid", "dungeon" }, read = R,
      sources = { S("IV", "beast-mastery-hunter-ranged-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("MOB", "classes/beast-mastery-hunter-guide", "2026-11-05", "core"),
          S("CH", "jaeger", "2026-11-10", "core"),
          S("RB", "hunter/", "2026-11-08", "core") },
      talents = {
          { 1, 5, "Deadly Aspects", "Tödliche Aspekte" }, { 1, 1, "Endurance Training", "Belastbarkeit-Ausbildung" },
          { 1, 2, "Focused Fire", "Konzentriertes Feuer" }, { 1, 2, "Improved Revive Pet", "Verb. Tier wiederbeleben" },
          { 1, 1, "Bestial Swiftness", "Erhöhte Tiergeschwindigkeit" }, { 1, 5, "Unleashed Fury", "Entfesselter Zorn" },
          { 1, 5, "Ferocity", "Wildheit" }, { 1, 1, "Summon Hawk", "Falke beschwören" },
          { 1, 1, "Intimidation", "Einschüchterung" }, { 1, 2, "Bestial Discipline", "Wildtierdisziplin" },
          { 1, 5, "Frenzy", "Raserei" }, { 1, 1, "Bestial Wrath", "Zorn des Wildtiers" },
          { 2, 5, "Lethal Attacks", "Tödliche Angriffe" }, { 2, 3, "Improved Stings", "Verb. Stiche und Bisse" },
          { 2, 5, "Careful Aim", "Sorgfältiges Zielen" }, { 2, 2, "Rapid Killing", "Schneller Tod" },
          { 2, 5, "Mortal Shots", "Todbringende Schüsse" },
      } },
    { key = "bm-leveling", name = { de = "Tierherrschaft – Leveln", en = "Beast Mastery – leveling" }, tree = 1,
      split = "31/20/0", grade = "checked", purpose = { "leveling", "solo" }, read = R,
      sources = { S("MOB", "classes/hunter-leveling-guide", "2026-11-13", "exact"),
          S("ME", "wow-forever-hunter-leveling-guide-and-talents", "2026-11-10", "core") },
      talents = {
          { 1, 5, "Deadly Aspects", "Tödliche Aspekte" }, { 1, 1, "Endurance Training", "Belastbarkeit-Ausbildung" },
          { 1, 2, "Focused Fire", "Konzentriertes Feuer" }, { 1, 2, "Improved Revive Pet", "Verb. Tier wiederbeleben" },
          { 1, 2, "Pathfinding", "Orientierung" }, { 1, 1, "Bestial Swiftness", "Erhöhte Tiergeschwindigkeit" },
          { 1, 4, "Unleashed Fury", "Entfesselter Zorn" }, { 1, 5, "Ferocity", "Wildheit" },
          { 1, 1, "Summon Hawk", "Falke beschwören" }, { 1, 1, "Intimidation", "Einschüchterung" },
          { 1, 2, "Bestial Discipline", "Wildtierdisziplin" }, { 1, 4, "Frenzy", "Raserei" },
          { 1, 1, "Bestial Wrath", "Zorn des Wildtiers" },
          { 2, 3, "Hawk Eye", "Falkenauge" }, { 2, 5, "Lethal Attacks", "Tödliche Angriffe" },
          { 2, 5, "Careful Aim", "Sorgfältiges Zielen" }, { 2, 2, "Rapid Killing", "Schneller Tod" },
          { 2, 1, "Trueshot Aura", "Aura des Volltreffers" }, { 2, 4, "Mortal Shots", "Todbringende Schüsse" },
      } },
    { key = "mm-lonewolf", name = { de = "Treffsicherheit – Einsamer Wolf", en = "Marksmanship – Lone Wolf" }, tree = 2,
      split = "5/41/5", grade = "checked", purpose = { "raid", "dungeon" }, read = R,
      sources = { S("IV", "marksmanship-hunter-ranged-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("RB", "hunter/#build=auth-hunter-marksmanship-dps", "2026-11-08", "core") },
      talents = {
          { 1, 5, "Deadly Aspects", "Tödliche Aspekte" },
          { 2, 3, "Hawk Eye", "Falkenauge" }, { 2, 5, "Lethal Attacks", "Tödliche Angriffe" },
          { 2, 3, "Improved Stings", "Verb. Stiche und Bisse" }, { 2, 5, "Efficiency", "Effizienz" },
          { 2, 5, "Careful Aim", "Sorgfältiges Zielen" }, { 2, 2, "Rapid Killing", "Schneller Tod" },
          { 2, 1, "Lone Wolf", "Einsamer Wolf" }, { 2, 1, "Trueshot Aura", "Aura des Volltreffers" },
          { 2, 5, "Mortal Shots", "Todbringende Schüsse" }, { 2, 2, "Rapid Recuperation", "Rasche Erholung" },
          { 2, 3, "Barrage", "Sperrfeuer" }, { 2, 5, "Ranged Weapon Specialization", "Distanzwaffen-Spez." },
          { 2, 1, "Sniper Shot", "Heckenschützenschuss" },
          { 3, 5, "Improved Tracking", "Verb. Fährtenlesen" },
      } },
    { key = "sv-weave", name = { de = "Überleben – Weben ohne Tier", en = "Survival – weaving, no pet" }, tree = 3,
      split = "0/18/33", grade = "single", purpose = { "raid", "dungeon" }, read = R,
      sources = { S("WT", "survival-hunter/", "2026-11-10", "exact", "sitemap"),
          S("RB", "hunter/#build=auth-hunter-survival-dps", "2026-11-08", "core") },
      talents = {
          { 2, 5, "Lethal Attacks", "Tödliche Angriffe" }, { 2, 3, "Improved Stings", "Verb. Stiche und Bisse" },
          { 2, 5, "Careful Aim", "Sorgfältiges Zielen" }, { 2, 2, "Rapid Killing", "Schneller Tod" },
          { 2, 1, "Lone Wolf", "Einsamer Wolf" }, { 2, 1, "Trueshot Aura", "Aura des Volltreffers" },
          { 2, 1, "Mortal Shots", "Todbringende Schüsse" },
          { 3, 5, "Improved Tracking", "Verb. Fährtenlesen" }, { 3, 3, "Deflection", "Abwehr" },
          { 3, 2, "Savage Strikes", "Wilde Schläge" }, { 3, 2, "Clever Traps", "Falleneffizienz" },
          { 3, 3, "Surefooted", "Sicherer Stand" }, { 3, 5, "Predator's Edge", "Vorteil des Raubtiers" },
          { 3, 2, "Resourcefulness", "Einfallsreichtum" }, { 3, 2, "Expose Prey", "Beute aufspüren" },
          { 3, 2, "Survivalist's Discipline", "Disziplin des Überlebenskünstlers" },
          { 3, 1, "Strider Kick", "Streichertritt" }, { 3, 5, "Lightning Reflexes", "Blitzartige Reflexe" },
          { 3, 1, "Lacerating Strikes", "Aufschlitzende Schläge" },
      } },
}

---------------------------------------------------------------------------
-- Schurke (Bäume: 1 Meucheln, 2 Kampf, 3 Täuschung)
---------------------------------------------------------------------------

P.ROGUE = {
    { key = "combat-leveling", name = { de = "Kampf – Leveln", en = "Combat – leveling" }, tree = 2, split = "16/35/0",
      grade = "single", purpose = { "leveling", "solo" }, read = R,
      sources = { S("IV", "combat-rogue-leveling", "2026-11-04", "exact"),
          S("WT", "rogue-leveling/", "2026-11-10", "core", "sitemap") },
      talents = {
          { 1, 2, "Remorseless Attacks", "Gnadenlose Angriffe" }, { 1, 5, "Malice", "Tücke" },
          { 1, 3, "Ruthlessness", "Skrupellosigkeit" }, { 1, 2, "Improved Slice and Dice", "Verb. Zerhäckseln" },
          { 1, 1, "Blood Splatter", "Blutspritzer" }, { 1, 2, "Lethality", "Tödlichkeit" },
          { 1, 1, "Cold Blood", "Kaltblütigkeit" },
          { 2, 3, "Coup de Grace", "Gnadenstoß" }, { 2, 2, "Efficient Strikes", "Effiziente Schläge" },
          { 2, 3, "Deflection", "Abwehr" }, { 2, 3, "Precision", "Präzision" }, { 2, 1, "Endurance", "Durchhaltevermögen" },
          { 2, 1, "Riposte", "Riposte" }, { 2, 2, "Composure", "Gelassenheit" },
          { 2, 1, "Flawless Execution", "Perfekte Ausführung" }, { 2, 2, "Weapon Expertise", "Waffenexperte" },
          { 2, 3, "Aggression", "Aggression" }, { 2, 2, "Dual Wield Specialization", "Beidhändigkeits-Spez." },
          { 2, 1, "Blade Flurry", "Klingenwirbel" }, { 2, 5, "Hack and Slash", "Niedermetzeln" },
          { 2, 5, "Flash of Steel", "Blitzender Stahl" }, { 2, 1, "Adrenaline Rush", "Adrenalinrausch" },
      } },
    { key = "combat-end", name = { de = "Kampf – Endspiel", en = "Combat – endgame" }, tree = 2, split = "16/35/0",
      grade = "single", purpose = { "dungeon", "raid" }, read = R,
      sources = { S("IV", "combat-rogue-melee-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("WT", "combat-rogue/", "2026-11-10", "core", "sitemap") },
      talents = {
          { 1, 5, "Malice", "Tücke" }, { 1, 3, "Ruthlessness", "Skrupellosigkeit" },
          { 1, 2, "Improved Expose Armor", "Verb. Rüstung schwächen" }, { 1, 3, "Improved Slice and Dice", "Verb. Zerhäckseln" },
          { 1, 1, "Blood Splatter", "Blutspritzer" }, { 1, 1, "Lethality", "Tödlichkeit" },
          { 1, 1, "Cold Blood", "Kaltblütigkeit" },
          { 2, 3, "Coup de Grace", "Gnadenstoß" }, { 2, 2, "Efficient Strikes", "Effiziente Schläge" },
          { 2, 1, "Lightning Reflexes", "Blitzartige Reflexe" }, { 2, 3, "Precision", "Präzision" },
          { 2, 2, "Improved Sprint", "Verb. Sprinten" }, { 2, 2, "Endurance", "Durchhaltevermögen" },
          { 2, 2, "Composure", "Gelassenheit" }, { 2, 1, "Flawless Execution", "Perfekte Ausführung" },
          { 2, 2, "Weapon Expertise", "Waffenexperte" }, { 2, 3, "Aggression", "Aggression" },
          { 2, 2, "Dual Wield Specialization", "Beidhändigkeits-Spez." }, { 2, 1, "Blade Flurry", "Klingenwirbel" },
          { 2, 5, "Hack and Slash", "Niedermetzeln" }, { 2, 5, "Flash of Steel", "Blitzender Stahl" },
          { 2, 1, "Adrenaline Rush", "Adrenalinrausch" },
      } },
    { key = "assa-mutilate", name = { de = "Meucheln – Verstümmeln", en = "Assassination – Mutilate" }, tree = 1,
      split = "33/18/0", grade = "single", purpose = { "dungeon", "raid" }, read = R,
      sources = { S("IV", "assassination-rogue-melee-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("KL", "build-voleur-assassinat-wow-forever/", "2026-11-09", "core", "textdate") },
      talents = {
          { 1, 5, "Malice", "Tücke" }, { 1, 3, "Ruthlessness", "Skrupellosigkeit" },
          { 1, 2, "Improved Expose Armor", "Verb. Rüstung schwächen" }, { 1, 3, "Improved Slice and Dice", "Verb. Zerhäckseln" },
          { 1, 1, "Blood Splatter", "Blutspritzer" }, { 1, 2, "Lethality", "Tödlichkeit" },
          { 1, 5, "Vile Poisons", "Üble Gifte" }, { 1, 1, "Cold Blood", "Kaltblütigkeit" },
          { 1, 1, "Improved Poisons", "Verb. Gifte" }, { 1, 5, "Relentless Strikes", "Unerbittliche Stöße" },
          { 1, 1, "Venom", "Toxin" }, { 1, 3, "Seal Fate", "Schicksal besiegeln" }, { 1, 1, "Mutilate", "Verstümmeln" },
          { 2, 3, "Coup de Grace", "Gnadenstoß" }, { 2, 2, "Lightning Reflexes", "Blitzartige Reflexe" },
          { 2, 3, "Puncturing Wounds", "Durchbohrende Wunden" }, { 2, 3, "Precision", "Präzision" },
          { 2, 2, "Endurance", "Durchhaltevermögen" }, { 2, 2, "Composure", "Gelassenheit" },
          { 2, 1, "Flawless Execution", "Perfekte Ausführung" }, { 2, 2, "Weapon Expertise", "Waffenexperte" },
      } },
    { key = "sub-bleed", name = { de = "Täuschung – Blutung", en = "Subtlety – bleed" }, tree = 3, split = "15/5/31",
      grade = "single", purpose = { "dungeon" }, read = R,
      sources = { S("IV", "subtlety-rogue-melee-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("KL", "build-voleur-finesse-wow-forever/", "2026-11-09", "core", "textdate") },
      talents = {
          { 1, 2, "Remorseless Attacks", "Gnadenlose Angriffe" }, { 1, 5, "Malice", "Tücke" },
          { 1, 3, "Ruthlessness", "Skrupellosigkeit" }, { 1, 2, "Improved Slice and Dice", "Verb. Zerhäckseln" },
          { 1, 1, "Blood Splatter", "Blutspritzer" }, { 1, 2, "Lethality", "Tödlichkeit" },
          { 2, 3, "Coup de Grace", "Gnadenstoß" }, { 2, 2, "Efficient Strikes", "Effiziente Schläge" },
          { 3, 3, "Setup", "Reinlegen" }, { 3, 5, "Opportunity", "Günstige Gelegenheit" },
          { 3, 2, "Dirty Deeds", "Gemeinheiten" }, { 3, 2, "Camouflage", "Camouflage" },
          { 3, 3, "Improved Ambush", "Verb. Hinterhalt" }, { 3, 3, "Initiative", "Initiative" },
          { 3, 1, "Premeditation", "Konzentration" }, { 3, 3, "Serrated Blades", "Gezahnte Klingen" },
          { 3, 1, "Ghostly Strike", "Geisterhafter Stoß" }, { 3, 1, "Preparation", "Vorbereitung" },
          { 3, 1, "Hemorrhage", "Blutsturz" }, { 3, 5, "Boot Knife", "Stiefelmesser" }, { 3, 1, "Death Mark", "Todesmal" },
      } },
}

---------------------------------------------------------------------------
-- Priester (Bäume: 1 Disziplin, 2 Heilig, 3 Schatten)
---------------------------------------------------------------------------

P.PRIEST = {
    { key = "holy-group", name = { de = "Heilig – Gruppenheiler", en = "Holy – group healer" }, tree = 2, split = "17/34/0",
      grade = "checked", purpose = { "healer" }, read = R,
      sources = { S("IV", "holy-priest-healer-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("MOB", "classes/holy-priest-guide", "2026-11-13", "core"),
          S("CH", "priester", "2026-11-10", "core"),
          S("RB", "priest/", "2026-11-08", "derived") },
      talents = {
          { 1, 5, "Twin Disciplines", "Zwillingsdisziplinen" }, { 1, 3, "Silent Resolve", "Schweigsame Entschlossenheit" },
          { 1, 5, "Mental Strength", "Mentale Stärke" }, { 1, 1, "Inner Focus", "Innerer Fokus" },
          { 1, 3, "Meditation", "Meditation" },
          { 2, 3, "Improved Renew", "Verb. Erneuerung" }, { 2, 5, "Holy Specialization", "Heiligspezialisierung" },
          { 2, 5, "Divine Fury", "Göttlicher Furor" }, { 2, 1, "Holy Nova", "Heilige Nova" },
          { 2, 3, "Inspiration", "Inspiration" }, { 2, 3, "Improved Healing", "Verb. Heilung" },
          { 2, 2, "Searing Light", "Sengendes Licht" }, { 2, 2, "Litany of Light", "Litanei des Lichts" },
          { 2, 1, "Spirit of Redemption", "Geist der Erlösung" }, { 2, 5, "Spiritual Guidance", "Geistige Führung" },
          { 2, 3, "Spiritual Healing", "Spirituelle Heilung" }, { 2, 1, "Prayer of Mending", "Gebet der Besserung" },
      } },
    { key = "disc-shield", name = { de = "Disziplin – Schild/Tank", en = "Discipline – shields/tank" }, tree = 1,
      split = "31/20/0", grade = "checked", purpose = { "healer" }, read = R,
      sources = { S("IV", "discipline-priest-healer-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("MOB", "classes/discipline-priest-guide-progress", "2026-11-11", "exact"),
          S("RB", "priest/", "2026-11-08", "derived") },
      talents = {
          { 1, 5, "Twin Disciplines", "Zwillingsdisziplinen" }, { 1, 5, "Mental Strength", "Mentale Stärke" },
          { 1, 3, "Mental Agility", "Mentale Beweglichkeit" }, { 1, 1, "Inner Focus", "Innerer Fokus" },
          { 1, 3, "Improved Power Word: Shield", "Verb. Machtwort: Schild" }, { 1, 3, "Meditation", "Meditation" },
          { 1, 1, "Soul Warding", "Seelenwehr" }, { 1, 1, "Penance", "Sühne" },
          { 1, 5, "Renewed Hope", "Erneuerte Hoffnung" }, { 1, 3, "Divine Aegis", "Göttliche Aegis" },
          { 1, 1, "Power Infusion", "Seele der Macht" },
          { 2, 3, "Twilight Focus", "Zwielichtfokus" }, { 2, 5, "Holy Specialization", "Heiligspezialisierung" },
          { 2, 5, "Divine Fury", "Göttlicher Furor" }, { 2, 1, "Holy Nova", "Heilige Nova" },
          { 2, 3, "Inspiration", "Inspiration" }, { 2, 1, "Holy Reach", "Heilige Reichweite" },
          { 2, 2, "Searing Light", "Sengendes Licht" },
      } },
    { key = "shadow-end", name = { de = "Schatten – Endspiel", en = "Shadow – endgame" }, tree = 3, split = "15/3/33",
      grade = "checked", purpose = { "dungeon", "raid" }, read = R,
      sources = { S("IV", "shadow-priest-ranged-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("MOB", "classes/shadow-priest-guide-progress", "2026-11-11", "core"),
          S("CH", "priester", "2026-11-13", "core"),
          S("RB", "priest/", "2026-11-08", "derived") },
      talents = {
          { 1, 5, "Twin Disciplines", "Zwillingsdisziplinen" }, { 1, 3, "Silent Resolve", "Schweigsame Entschlossenheit" },
          { 1, 4, "Mental Strength", "Mentale Stärke" }, { 1, 3, "Meditation", "Meditation" },
          { 2, 3, "Twilight Focus", "Zwielichtfokus" },
          { 3, 5, "Shadow Focus", "Schattenfokus" }, { 3, 4, "Improved Mind Blast", "Verb. Gedankenschlag" },
          { 3, 2, "Improved Shadow Word: Pain", "Verb. Schattenwort: Schmerz" }, { 3, 1, "Shadow Reach", "Schattenreichweite" },
          { 3, 1, "Mind Flay", "Gedankenschinden" }, { 3, 2, "Improved Mind Flay", "Verb. Gedankenschinden" },
          { 3, 5, "Dark Inspiration", "Dunkle Inspiration" }, { 3, 1, "Vampiric Embrace", "Vampirumarmung" },
          { 3, 3, "Shadow Weaving", "Schattenwirken" }, { 3, 1, "Silence", "Stille" },
          { 3, 2, "Devouring Contagion", "Verschlingende Ansteckung" }, { 3, 5, "Darkness", "Dunkelheit" },
          { 3, 1, "Shadowform", "Schattengestalt" },
      } },
    { key = "shadow-leveling", name = { de = "Schatten – Leveln", en = "Shadow – leveling" }, tree = 3, split = "13/3/35",
      grade = "single", purpose = { "leveling" }, read = R,
      sources = { S("IV", "shadow-priest-leveling", "2026-11-04", "exact"),
          S("MOB", "classes/shadow-priest-guide-progress", "2026-11-11", "core", "purpose") },   -- Endspiel-Guide
      talents = {
          { 1, 2, "Wand Specialization", "Zauberstab-Spez." }, { 1, 3, "Twin Disciplines", "Zwillingsdisziplinen" },
          { 1, 5, "Mental Strength", "Mentale Stärke" }, { 1, 3, "Meditation", "Meditation" },
          { 2, 3, "Twilight Focus", "Zwielichtfokus" },
          { 3, 2, "Shadow Focus", "Schattenfokus" }, { 3, 5, "Spirit Tap", "Willensentzug" },
          { 3, 4, "Improved Mind Blast", "Verb. Gedankenschlag" },
          { 3, 2, "Improved Shadow Word: Pain", "Verb. Schattenwort: Schmerz" }, { 3, 1, "Shadow Reach", "Schattenreichweite" },
          { 3, 1, "Mind Flay", "Gedankenschinden" }, { 3, 2, "Improved Mind Flay", "Verb. Gedankenschinden" },
          { 3, 5, "Dark Inspiration", "Dunkle Inspiration" }, { 3, 1, "Vampiric Embrace", "Vampirumarmung" },
          { 3, 3, "Shadow Weaving", "Schattenwirken" }, { 3, 1, "Silence", "Stille" },
          { 3, 2, "Devouring Contagion", "Verschlingende Ansteckung" }, { 3, 5, "Darkness", "Dunkelheit" },
          { 3, 1, "Shadowform", "Schattengestalt" },
      } },
    { key = "disc-leveling", name = { de = "Disziplin – Leveln", en = "Discipline – leveling" }, tree = 1, split = "33/13/5",
      grade = "single", purpose = { "leveling", "healer" }, read = R,
      sources = { S("IV", "discipline-priest-leveling", "2026-11-10", "exact"),
          S("MOB", "classes/discipline-priest-guide-progress", "2026-11-11", "core", "purpose") },   -- Endspiel, 31/20/0
      talents = {
          { 1, 5, "Power in Light", "Macht im Licht" }, { 1, 2, "Wand Specialization", "Zauberstab-Spez." },
          { 1, 5, "Mental Strength", "Mentale Stärke" }, { 1, 3, "Mental Agility", "Mentale Beweglichkeit" },
          { 1, 1, "Inner Focus", "Innerer Fokus" }, { 1, 3, "Improved Power Word: Shield", "Verb. Machtwort: Schild" },
          { 1, 3, "Meditation", "Meditation" }, { 1, 1, "Soul Warding", "Seelenwehr" }, { 1, 1, "Penance", "Sühne" },
          { 1, 5, "Renewed Hope", "Erneuerte Hoffnung" }, { 1, 3, "Divine Aegis", "Göttliche Aegis" },
          { 1, 1, "Power Infusion", "Seele der Macht" },
          { 2, 3, "Twilight Focus", "Zwielichtfokus" }, { 2, 5, "Holy Specialization", "Heiligspezialisierung" },
          { 2, 5, "Divine Fury", "Göttlicher Furor" },
          { 3, 5, "Spirit Tap", "Willensentzug" },
      } },
}

---------------------------------------------------------------------------
-- Schamane (Bäume: 1 Elementar, 2 Verstärkung, 3 Wiederherstellung)
---------------------------------------------------------------------------

local SHAMAN_RESTO_DIP = {   -- 11 Punkte Wiederherstellung, in drei Bäumen gleich
    { 3, 5, "Tidal Focus", "Gezeitenfokus" }, { 3, 3, "Mindfulness", "Achtsamkeit" },
    { 3, 2, "Totemic Focus", "Totemfokus" }, { 3, 1, "Water Shield", "Wasserschild" },
}

P.SHAMAN = {
    { key = "ele-aoe", name = { de = "Elementar – Gruppe/AoE", en = "Elemental – group/AoE" }, tree = 1, split = "32/8/11",
      grade = "checked", purpose = { "dungeon", "raid" }, read = R,
      sources = { S("IV", "elemental-shaman-ranged-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("CH", "schamane", "2026-11-12", "core"),
          S("RB", "shaman/", "2026-11-08", "core") },
      talents = With({
          { 1, 5, "Convection", "Konvektion" }, { 1, 5, "Concussion", "Erschütterung" },
          { 1, 3, "Elemental Alacrity", "Elementare Geschwindigkeit" }, { 1, 3, "Call of Flame", "Ruf der Flamme" },
          { 1, 1, "Elemental Focus", "Elementarfokus" }, { 1, 2, "Trial by Fire", "Feuerprobe" },
          { 1, 3, "Eye of the Storm", "Auge des Sturms" }, { 1, 1, "Call of Thunder", "Ruf des Donners" },
          { 1, 3, "Lightning Overload", "Blitzschlag-Überladung" }, { 1, 5, "Elemental Fury", "Elementarfuror" },
          { 1, 1, "Lightning Mastery", "Blitzbeherrschung" },
          { 2, 5, "Thundering Strikes", "Donnernde Stöße" }, { 2, 3, "Ancestral Knowledge", "Wissen der Ahnen" },
      }, SHAMAN_RESTO_DIP) },
    { key = "ele-leveling", name = { de = "Elementar – Leveln/Solo", en = "Elemental – leveling/solo" }, tree = 1,
      split = "31/9/11", grade = "single", purpose = { "leveling", "solo" }, read = R,
      -- Mobalytics bestätigt den Kern (Build „Solo Single Target“, Stand 06.11.), die genaue Seite ist aber nicht notiert –
      -- ohne Seite keine Quelle (Gegenprüfung 14.11.2026): herabgestuft auf „eine Quelle“, bis die Seite belegt ist.
      -- Nachführen 14.11.2026: Kandidat laut Websuche „classes/elemental-shaman-leveling-guide“, aber nicht abrufbar
      -- (Fehler 403) – ungelesen, also weiter keine Quelle
      sources = { S("ZO", "shaman/leveling/", "2026-11-12", "exact") },
      talents = With({
          { 1, 5, "Convection", "Konvektion" }, { 1, 5, "Concussion", "Erschütterung" },
          { 1, 3, "Elemental Alacrity", "Elementare Geschwindigkeit" }, { 1, 3, "Call of Flame", "Ruf der Flamme" },
          { 1, 1, "Elemental Focus", "Elementarfokus" }, { 1, 3, "Eye of the Storm", "Auge des Sturms" },
          { 1, 1, "Earthbound", "Erdgebunden" }, { 1, 1, "Call of Thunder", "Ruf des Donners" },
          { 1, 3, "Lightning Overload", "Blitzschlag-Überladung" }, { 1, 5, "Elemental Fury", "Elementarfuror" },
          { 1, 1, "Lightning Mastery", "Blitzbeherrschung" },
          { 2, 5, "Thundering Strikes", "Donnernde Stöße" }, { 2, 4, "Ancestral Knowledge", "Wissen der Ahnen" },
      }, SHAMAN_RESTO_DIP) },
    { key = "enh-leveling", name = { de = "Verstärkung – Leveln/Solo", en = "Enhancement – leveling/solo" }, tree = 2,
      split = "8/32/11", grade = "single", purpose = { "leveling", "solo" }, read = R,
      sources = { S("ZO", "shaman/leveling/", "2026-11-12", "exact") },
      talents = With({
          { 1, 5, "Concussion", "Erschütterung" }, { 1, 3, "Elemental Devastation", "Elementarverwüstung" },
          { 2, 5, "Thundering Strikes", "Donnernde Stöße" }, { 2, 3, "Ancestral Knowledge", "Wissen der Ahnen" },
          { 2, 3, "Mental Dexterity", "Geistige Gewandtheit" }, { 2, 3, "Elemental Weapons", "Elementarwaffen" },
          { 2, 1, "Shamanistic Focus", "Schamanistischer Fokus" }, { 2, 3, "Flurry", "Schlaghagel" },
          { 2, 1, "Stormstrike", "Sturmschlag" }, { 2, 2, "Improved Ghost Wolf", "Verb. Geisterwolf" },
          { 2, 1, "Spirit Weapons", "Waffen der Geister" }, { 2, 2, "Mental Quickness", "Geistige Schnelligkeit" },
          { 2, 2, "Improved Stormstrike", "Verb. Sturmschlag" }, { 2, 5, "Maelstrom Weapon", "Waffe des Mahlstroms" },
          { 2, 1, "Rage of the Farseer", "Zorn des Scharfsehers" },
      }, SHAMAN_RESTO_DIP) },
    { key = "enh-end", name = { de = "Verstärkung – Endspiel", en = "Enhancement – endgame" }, tree = 2, split = "17/34/0",
      grade = "single", purpose = { "dungeon" }, read = R,
      sources = { S("ME", "class-guides/enhancement-shaman/talents", "2026-11-12", "exact") },
      talents = {
          { 1, 5, "Concussion", "Erschütterung" }, { 1, 3, "Elemental Devastation", "Elementarverwüstung" },
          { 1, 3, "Reverberation", "Nachklingen" }, { 1, 3, "Call of Flame", "Ruf der Flamme" },
          { 1, 1, "Elemental Focus", "Elementarfokus" }, { 1, 2, "Trial by Fire", "Feuerprobe" },
          { 2, 5, "Thundering Strikes", "Donnernde Stöße" }, { 2, 5, "Ancestral Knowledge", "Wissen der Ahnen" },
          { 2, 3, "Mental Dexterity", "Geistige Gewandtheit" }, { 2, 3, "Elemental Weapons", "Elementarwaffen" },
          { 2, 1, "Shamanistic Focus", "Schamanistischer Fokus" }, { 2, 5, "Flurry", "Schlaghagel" },
          { 2, 1, "Stormstrike", "Sturmschlag" }, { 2, 1, "Spirit Weapons", "Waffen der Geister" },
          { 2, 2, "Mental Quickness", "Geistige Schnelligkeit" }, { 2, 2, "Improved Stormstrike", "Verb. Sturmschlag" },
          { 2, 5, "Maelstrom Weapon", "Waffe des Mahlstroms" }, { 2, 1, "Rage of the Farseer", "Zorn des Scharfsehers" },
      } },
    { key = "resto-healer", name = { de = "Wiederherstellung – Heiler", en = "Restoration – healer" }, tree = 3,
      split = "0/10/41", grade = "single", purpose = { "healer" }, read = R,
      sources = { S("IV", "restoration-shaman-healer-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("RB", "shaman/#build=auth-shaman-restoration-healing", "2026-11-08", "derived") },
      talents = {
          { 2, 5, "Thundering Strikes", "Donnernde Stöße" }, { 2, 5, "Ancestral Knowledge", "Wissen der Ahnen" },
          { 3, 5, "Improved Healing Wave", "Verb. Welle der Heilung" }, { 3, 5, "Tidal Focus", "Gezeitenfokus" },
          { 3, 3, "Mindfulness", "Achtsamkeit" }, { 3, 3, "Ancestral Healing", "Heilung der Ahnen" },
          { 3, 3, "Healing Focus", "Heilfokus" }, { 3, 1, "Water Shield", "Wasserschild" },
          { 3, 5, "Tidal Mastery", "Gezeitenbeherrschung" }, { 3, 5, "Restorative Totems", "Regenerationstotems" },
          { 3, 1, "Mana Tide Totem", "Totem der Manaflut" }, { 3, 3, "Healing Way", "Pfad der Heilung" },
          { 3, 1, "Nature's Swiftness", "Schnelligkeit der Natur" }, { 3, 5, "Purification", "Läuterung" },
          { 3, 1, "Riptide", "Springflut" },
      } },
}

---------------------------------------------------------------------------
-- Magier (Bäume: 1 Arkan, 2 Feuer, 3 Frost) – zwei Talente heißen deutsch „Verbrennung“ (Incineration, Combustion);
-- die Zuordnung trennt sie über den Höchstrang.
---------------------------------------------------------------------------

P.MAGE = {
    { key = "frost-leveling", name = { de = "Frost – Leveln (mit Arkan)", en = "Frost – leveling (with Arcane)" }, tree = 3,
      split = "18/0/33", grade = "single", purpose = { "leveling" }, read = R,
      sources = { S("ME", "wow-forever-mage-leveling-guide-and-talents", "2026-11-10", "exact") },
      talents = {
          { 1, 5, "Improved Channeling", "Verb. Kanalisierung" }, { 1, 5, "Arcane Concentration", "Arkane Konzentration" },
          { 1, 2, "Missile Barrage", "Geschosssalve" }, { 1, 2, "Arcane Subtlety", "Arkanes Feingefühl" },
          { 1, 1, "Arcane Blast", "Arkanschlag" }, { 1, 3, "Arcane Meditation", "Arkane Meditation" },
          { 3, 5, "Improved Frostbolt", "Verb. Frostblitz" }, { 3, 3, "Precision", "Präzision" },
          { 3, 3, "Frostbite", "Erfrierung" }, { 3, 1, "Ice Lance", "Eislanze" }, { 3, 5, "Ice Shards", "Eissplitter" },
          { 3, 1, "Ice Block", "Eisblock" }, { 3, 3, "Shatter", "Zertrümmern" }, { 3, 2, "Fingers of Frost", "Eisige Finger" },
          { 3, 3, "Improved Cone of Cold", "Verb. Kältekegel" }, { 3, 1, "Cold Snap", "Kälteeinbruch" },
          { 3, 5, "Winter's Chill", "Winterkälte" }, { 3, 1, "Ice Barrier", "Eisbarriere" },
      } },
    { key = "frost-deep", name = { de = "Frost – Tiefer Frost", en = "Frost – deep frost" }, tree = 3, split = "7/0/44",
      grade = "single", purpose = { "leveling", "solo", "dungeon" }, read = R,
      sources = { S("IV", "frost-mage-ranged-dps-pve-spec-builds-talents", "2026-11-10", "exact"),
          S("IV", "frost-mage-leveling", "2026-11-10", "core") },
      talents = {
          { 1, 2, "Wand Specialization", "Zauberstab-Spez." }, { 1, 3, "Arcane Resilience", "Arkane Widerstandsfähigkeit" },
          { 1, 2, "Arcane Subtlety", "Arkanes Feingefühl" },
          { 3, 1, "Frost Warding", "Schutz des Frostes" }, { 3, 5, "Improved Frostbolt", "Verb. Frostblitz" },
          { 3, 3, "Precision", "Präzision" }, { 3, 5, "Ice Shards", "Eissplitter" },
          { 3, 2, "Improved Frost Nova", "Verb. Frostnova" }, { 3, 3, "Permafrost", "Dauerfrost" },
          { 3, 3, "Frost Channeling", "Frost-Kanalisierung" }, { 3, 3, "Improved Blizzard", "Verb. Blizzard" },
          { 3, 1, "Ice Lance", "Eislanze" }, { 3, 2, "Arctic Reach", "Arktische Reichweite" },
          { 3, 1, "Ice Block", "Eisblock" }, { 3, 3, "Shatter", "Zertrümmern" },
          { 3, 3, "Improved Cone of Cold", "Verb. Kältekegel" }, { 3, 1, "Cold Snap", "Kälteeinbruch" },
          { 3, 2, "Fingers of Frost", "Eisige Finger" }, { 3, 5, "Winter's Chill", "Winterkälte" },
          { 3, 1, "Ice Barrier", "Eisbarriere" },
      } },
    { key = "frost-raid", name = { de = "Frost – Raid (Kältekegel)", en = "Frost – raid (Cone of Cold)" }, tree = 3,
      split = "18/0/33", grade = "checked", purpose = { "raid" }, read = R,
      -- RankedBoost „Frost Mage DPS“ verteilt 19/0/32 mit Verb. Kältekegel 3/3 und Winterkälte 5/5 (Seite aktualisiert
      -- 08.11., nachgeprüft 14.11.2026): im Kern gleich, eigene Seite – erfüllt die strenge Regel, hochgestuft
      sources = { S("IV", "frost-mage-ranged-dps-pve-spec-builds-talents", "2026-11-10", "exact"),
          S("RB", "mage/", "2026-11-08", "core") },
      talents = {
          { 1, 2, "Wand Specialization", "Zauberstab-Spez." }, { 1, 3, "Arcane Resilience", "Arkane Widerstandsfähigkeit" },
          { 1, 2, "Arcane Subtlety", "Arkanes Feingefühl" }, { 1, 2, "Magic Absorption", "Magische Vereinnahmung" },
          { 1, 5, "Arcane Concentration", "Arkane Konzentration" }, { 1, 1, "Arcane Geometry", "Arkane Geometrie" },
          { 1, 3, "Arcane Meditation", "Arkane Meditation" },
          { 3, 5, "Improved Frostbolt", "Verb. Frostblitz" }, { 3, 3, "Precision", "Präzision" },
          { 3, 5, "Ice Shards", "Eissplitter" }, { 3, 1, "Improved Blizzard", "Verb. Blizzard" },
          { 3, 1, "Ice Lance", "Eislanze" }, { 3, 2, "Arctic Reach", "Arktische Reichweite" },
          { 3, 1, "Ice Block", "Eisblock" }, { 3, 3, "Shatter", "Zertrümmern" },
          { 3, 3, "Improved Cone of Cold", "Verb. Kältekegel" }, { 3, 1, "Cold Snap", "Kälteeinbruch" },
          { 3, 2, "Fingers of Frost", "Eisige Finger" }, { 3, 5, "Winter's Chill", "Winterkälte" },
          { 3, 1, "Ice Barrier", "Eisbarriere" },
      } },
    { key = "arcane-fire", name = { de = "Arkan – Arkan/Feuer", en = "Arcane – arcane/fire" }, tree = 1, split = "32/16/3",
      grade = "single", purpose = { "raid", "dungeon" }, read = R,
      sources = { S("IV", "arcane-mage-ranged-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("RB", "mage/", "2026-11-08", "derived") },
      talents = {
          { 1, 5, "Improved Channeling", "Verb. Kanalisierung" }, { 1, 2, "Arcane Subtlety", "Arkanes Feingefühl" },
          { 1, 5, "Arcane Concentration", "Arkane Konzentration" }, { 1, 2, "Missile Barrage", "Geschosssalve" },
          { 1, 3, "Arcane Impact", "Arkaner Einschlag" }, { 1, 1, "Arcane Blast", "Arkanschlag" },
          { 1, 3, "Arcane Meditation", "Arkane Meditation" }, { 1, 1, "Arcane Wrath", "Arkaner Zorn" },
          { 1, 1, "Presence of Mind", "Geistesgegenwart" }, { 1, 5, "Arcane Mind", "Arkaner Geist" },
          { 1, 3, "Arcane Instability", "Arkane Instabilität" }, { 1, 1, "Arcane Power", "Arkane Macht" },
          { 2, 5, "Incineration", "Verbrennung" }, { 2, 2, "Accelerant", "Beschleuniger" }, { 2, 5, "Ignite", "Entzünden" },
          { 2, 1, "Pyroblast", "Pyroschlag" }, { 2, 2, "Improved Fire Blast", "Verb. Feuerschlag" },
          { 2, 1, "Heating Up", "Aufwärmen" },
          { 3, 3, "Precision", "Präzision" },
      } },
    { key = "fire-arcane", name = { de = "Feuer – Feuer/Arkan", en = "Fire – fire/arcane" }, tree = 2, split = "16/32/3",
      grade = "single", purpose = { "raid", "dungeon" }, read = R,
      sources = { S("IV", "fire-mage-ranged-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("RB", "mage/", "2026-11-08", "derived") },
      talents = {
          { 1, 5, "Improved Channeling", "Verb. Kanalisierung" }, { 1, 2, "Arcane Subtlety", "Arkanes Feingefühl" },
          { 1, 5, "Arcane Concentration", "Arkane Konzentration" }, { 1, 2, "Missile Barrage", "Geschosssalve" },
          { 1, 1, "Arcane Blast", "Arkanschlag" }, { 1, 1, "Arcane Meditation", "Arkane Meditation" },
          { 2, 5, "Incineration", "Verbrennung" }, { 2, 5, "Accelerant", "Beschleuniger" }, { 2, 5, "Ignite", "Entzünden" },
          { 2, 1, "Pyroblast", "Pyroschlag" }, { 2, 2, "Improved Fire Blast", "Verb. Feuerschlag" },
          { 2, 3, "Improved Scorch", "Verb. Versengen" }, { 2, 1, "Heating Up", "Aufwärmen" },
          { 2, 3, "Master of Elements", "Meister der Elemente" }, { 2, 3, "Critical Mass", "Kritische Masse" },
          { 2, 3, "Fire Power", "Feuermacht" }, { 2, 1, "Combustion", "Verbrennung" },
          { 3, 3, "Precision", "Präzision" },
      } },
}

---------------------------------------------------------------------------
-- Hexenmeister (Bäume: 1 Gebrechen, 2 Dämonologie, 3 Zerstörung) – deutsche Namen nur zwei belegt
---------------------------------------------------------------------------

local DESTRUCTION_CORE = {   -- 33 Punkte Zerstörung, in zwei Bäumen gleich
    { 3, 5, "Bane" }, { 3, 3, "Cataclysm" }, { 3, 5, "Aftermath" }, { 3, 5, "Ruin" }, { 3, 1, "Shadowburn" },
    { 3, 3, "Agonizing Flames" }, { 3, 1, "Conflagrate" }, { 3, 1, "Bane of Havoc" }, { 3, 3, "Fire and Brimstone" },
    { 3, 5, "Shadow and Flame" }, { 3, 1, "Incinerate" },
}

P.WARLOCK = {
    { key = "aff-wrack", name = { de = "Gebrechen – Wrack", en = "Affliction – Wrack" }, tree = 1, split = "35/11/5",
      grade = "checked", purpose = { "raid", "dungeon" }, read = R,
      sources = { S("WT", "affliction-warlock/", "2026-11-11", "exact"),
          S("MOB", "classes/affliction-warlock-guide", "2026-11-12", "exact"),
          S("MOB", "classes/affliction-warlock-guide-progress", "2026-11-13", "core") },
      talents = {
          { 1, 2, "Improved Life Tap" }, { 1, 5, "Suppression" }, { 1, 5, "Improved Corruption" },
          { 1, 2, "Improved Bane of Agony" }, { 1, 1, "Amplify Curse" }, { 1, 3, "Pandemic" }, { 1, 5, "Malevolence" },
          { 1, 2, "Nightfall" }, { 1, 1, "Siphon Life" }, { 1, 3, "Soul Siphon" }, { 1, 5, "Shadow Mastery" },
          { 1, 1, "Wrack" },
          { 2, 5, "Demonic Embrace" }, { 2, 2, "Demonic Aegis" }, { 2, 3, "Fel Vitality" },
          { 2, 1, "Demonic Sacrifice", "Dämonische Opferung" },
          { 3, 5, "Improved Shadow Bolt" },
      } },
    { key = "aff-ruin", name = { de = "Gebrechen – Schattenmeisterschaft/Ruin", en = "Affliction – Shadow Mastery/Ruin" },
      tree = 1, split = "30/0/21", grade = "checked", purpose = { "raid", "dungeon" }, read = R,
      -- Warcraft Tavern führt „SM Ruin“ 30/0/21 mit Seitendatum („Last updated“ 11.11., nachgeprüft 14.11.2026),
      -- Mobalytics (Raid-Guide, datiert) im Kern gleich – erfüllt die strenge Regel, hochgestuft
      sources = { S("WT", "affliction-warlock/", "2026-11-11", "exact"),
          S("MOB", "classes/affliction-warlock-guide-progress", "2026-11-13", "core") },
      talents = {
          { 1, 2, "Improved Life Tap" }, { 1, 5, "Suppression" }, { 1, 5, "Improved Corruption" },
          { 1, 1, "Improved Bane of Agony" }, { 1, 1, "Amplify Curse" }, { 1, 3, "Pandemic" }, { 1, 5, "Malevolence" },
          { 1, 2, "Nightfall" }, { 1, 1, "Siphon Life" }, { 1, 5, "Shadow Mastery" },
          { 3, 5, "Improved Shadow Bolt" }, { 3, 5, "Bane" }, { 3, 3, "Cataclysm" }, { 3, 5, "Ruin" },
          { 3, 3, "Agonizing Flames" },
      } },
    { key = "demo-pact", name = { de = "Dämonologie – Schatten, Sukkubus, Pakt", en = "Demonology – shadow, succubus, pact" },
      tree = 2, split = "2/31/18", grade = "checked", purpose = { "raid", "dungeon" }, read = R,
      sources = { S("MOB", "classes/demonology-warlock-guide-progress", "2026-11-06", "exact"),
          S("CH", "hexenmeister", "2026-11-09", "exact"),
          S("RB", "warlock/", "2026-11-08", "derived") },
      talents = {
          { 1, 1, "Suppression" }, { 1, 1, "Improved Corruption" },
          { 2, 5, "Unholy Power" }, { 2, 3, "Fel Vitality" }, { 2, 2, "Demonic Energies" }, { 2, 3, "Improved Sayaad" },
          { 2, 1, "Demonic Sacrifice", "Dämonische Opferung" }, { 2, 2, "Master Summoner" }, { 2, 2, "Decimation" },
          { 2, 3, "Demonic Brand" }, { 2, 1, "Soul Link" }, { 2, 3, "Demonic Knowledge" },
          { 2, 5, "Master Demonologist" }, { 2, 1, "Demonic Pact", "Dämonischer Pakt" },
          { 3, 5, "Improved Shadow Bolt" }, { 3, 5, "Bane" }, { 3, 5, "Ruin" }, { 3, 3, "Agonizing Flames" },
      } },
    { key = "destro-sacrifice", name = { de = "Zerstörung – Feuer mit Opferung", en = "Destruction – fire with sacrifice" },
      tree = 3, split = "7/11/33", grade = "checked", purpose = { "raid", "dungeon" }, read = R,
      sources = { S("IV", "destruction-warlock-ranged-dps-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("MOB", "classes/destruction-warlock-guide-progress", "2026-11-06", "core"),
          S("RB", "warlock/", "2026-11-08", "derived") },
      talents = With({
          { 1, 5, "Suppression" }, { 1, 2, "Improved Corruption" },
          { 2, 5, "Demonic Embrace" }, { 2, 2, "Demonic Aegis" }, { 2, 3, "Fel Vitality" },
          { 2, 1, "Demonic Sacrifice", "Dämonische Opferung" },
      }, DESTRUCTION_CORE) },
    { key = "destro-sayaad", name = { de = "Zerstörung – Sukkubus/Sayaad", en = "Destruction – succubus/sayaad" }, tree = 3,
      split = "14/4/33", grade = "single", purpose = { "raid", "dungeon" }, read = R,
      sources = { S("CH", "hexenmeister", "2026-11-04", "exact"),
          S("MOB", "classes/destruction-warlock-guide", "2026-11-12", "extra", "content") },
      talents = With({
          { 1, 2, "Improved Life Tap" }, { 1, 5, "Suppression" }, { 1, 3, "Improved Corruption" },
          { 1, 1, "Amplify Curse" }, { 1, 3, "Pandemic" },
          { 2, 4, "Unholy Power" },
      }, DESTRUCTION_CORE) },
}

---------------------------------------------------------------------------
-- Druide (Bäume: 1 Gleichgewicht, 2 Wilder Kampf, 3 Wiederherstellung; drei Bäume angenommen – Spielprüfung)
---------------------------------------------------------------------------

local DRUID_RESTO_DIP = {   -- 10 Punkte Wiederherstellung, in drei Wilder-Kampf-Bäumen gleich
    { 3, 5, "Heart of the Wild", "Herz der Wildnis" }, { 3, 5, "Naturalist", "Naturalist" },
}

P.DRUID = {
    { key = "feral-leveling", name = { de = "Wilder Kampf – Leveln", en = "Feral – leveling" }, tree = 2, split = "9/32/10",
      grade = "single", purpose = { "leveling", "solo" }, read = R,
      sources = { S("IV", "feral-druid-leveling", "2026-11-04", "exact"),
          S("MOB", "classes/feral-druid-tank-guide", "2026-11-13", "core", "purpose") },   -- Tank-Guide, 8/33/10
      talents = With({
          { 1, 5, "Genesis", "Genesis" }, { 1, 2, "Nature's Reach", "Reichweite der Natur" },
          { 1, 2, "Nature's Majesty", "Erhabenheit der Natur" },
          { 2, 5, "Ferocity", "Wildheit" }, { 2, 3, "Feral Instinct", "Instinkt der Wildnis" },
          { 2, 2, "Feral Swiftness", "Schnelligkeit der Wildnis" }, { 2, 1, "Feral Charge", "Wilde Attacke" },
          { 2, 2, "Savage Fury", "Ungezähmte Wut" }, { 2, 2, "Sharpened Claws", "Geschärfte Klauen" },
          { 2, 1, "Lacerate", "Aufschlitzen" }, { 2, 2, "Blood Frenzy", "Blutraserei" },
          { 2, 1, "Predatory Discipline", "Disziplin des Raubtiers" }, { 2, 3, "Predatory Strikes", "Raubtierschläge" },
          { 2, 1, "Leader of the Pack", "Rudelführer" }, { 2, 2, "Natural Instinct", "Instinkt der Natur" },
          { 2, 5, "Rend and Tear", "Beißen und Reißen" }, { 2, 1, "Primal Bite", "Urtümlicher Biss" },
          { 2, 1, "Shifting Power", "Machtverschiebung" },
      }, DRUID_RESTO_DIP) },
    { key = "feral-hybrid", name = { de = "Wilder Kampf – Hybrid Bär/Katze", en = "Feral – hybrid bear/cat" }, tree = 2,
      split = "8/33/10", grade = "checked", purpose = { "tank", "dungeon" }, read = R,
      sources = { S("IV", "feral-druid-melee-dps-and-tank-pve-spec-builds-talents", "2026-11-04", "exact"),
          S("MOB", "classes/feral-druid-tank-guide", "2026-11-13", "exact") },
      talents = With({
          { 1, 5, "Genesis", "Genesis" }, { 1, 1, "Nature's Majesty", "Erhabenheit der Natur" },
          { 1, 2, "Nature's Reach", "Reichweite der Natur" },
          { 2, 5, "Ferocity", "Wildheit" }, { 2, 2, "Feral Swiftness", "Schnelligkeit der Wildnis" },
          { 2, 3, "Feral Instinct", "Instinkt der Wildnis" }, { 2, 3, "Thick Hide", "Dickes Fell" },
          { 2, 2, "Savage Fury", "Ungezähmte Wut" }, { 2, 1, "Feral Charge", "Wilde Attacke" },
          { 2, 2, "Sharpened Claws", "Geschärfte Klauen" }, { 2, 3, "Predatory Strikes", "Raubtierschläge" },
          { 2, 1, "Lacerate", "Aufschlitzen" }, { 2, 1, "Predatory Discipline", "Disziplin des Raubtiers" },
          { 2, 1, "Leader of the Pack", "Rudelführer" }, { 2, 2, "Natural Instinct", "Instinkt der Natur" },
          { 2, 5, "Rend and Tear", "Beißen und Reißen" }, { 2, 1, "Primal Bite", "Urtümlicher Biss" },
          { 2, 1, "Shifting Power", "Machtverschiebung" },
      }, DRUID_RESTO_DIP) },
    { key = "feral-cat", name = { de = "Wilder Kampf – Katze", en = "Feral – cat" }, tree = 2, split = "9/32/10",
      grade = "single", purpose = { "raid", "dungeon" }, read = R,
      sources = { S("MOB", "classes/feral-druid-guide", "2026-11-11", "exact"),
          S("KL", "build-druide-farouche-wow-forever/", "2026-11-09", "core", "textdate") },
      talents = With({
          { 1, 5, "Genesis", "Genesis" }, { 1, 2, "Nature's Majesty", "Erhabenheit der Natur" },
          { 1, 2, "Nature's Reach", "Reichweite der Natur" },
          { 2, 5, "Ferocity", "Wildheit" }, { 2, 3, "Furor", "Ingrimm" },
          { 2, 2, "Feral Swiftness", "Schnelligkeit der Wildnis" }, { 2, 3, "Shredding Attacks", "Schreddernde Angriffe" },
          { 2, 2, "Savage Fury", "Ungezähmte Wut" }, { 2, 1, "Feral Charge", "Wilde Attacke" },
          { 2, 2, "Sharpened Claws", "Geschärfte Klauen" }, { 2, 3, "Predatory Strikes", "Raubtierschläge" },
          { 2, 1, "Predatory Discipline", "Disziplin des Raubtiers" }, { 2, 2, "Blood Frenzy", "Blutraserei" },
          { 2, 1, "Leader of the Pack", "Rudelführer" }, { 2, 2, "Natural Instinct", "Instinkt der Natur" },
          { 2, 4, "Rend and Tear", "Beißen und Reißen" }, { 2, 1, "Shifting Power", "Machtverschiebung" },
      }, DRUID_RESTO_DIP) },
    -- Angepasst am 01.12.2026 nach dem Talent-Hotfix vom 25.11.2026 (Hotfix-Sammelthread, Abschnitt Druide,
    -- Gleichgewicht): Improved Starfire hat nur noch 2 Ränge (vorher 5; ab 3 Punkten setzt Blizzard die Talente zurück),
    -- Moonfury ist entfallen (ersetzt durch Dreamstate, das Anregen auf andere verstärkt). Entscheidung des Nutzers vom
    -- 01.12.2026: „Jetzt nach Hotfix-Text umbauen“ (ROADMAP-Index). Die 8 frei gewordenen Punkte nach dem Rechenmodell
    -- (Computed.lua, sim-balance, Build 71139): Reflection 3/3 (Wert 7,5) und Heart of the Wild 5/5 (4,0) im Baum
    -- Wiederherstellung – dieselben, die die berechnete Verteilung nimmt; in Gleichgewicht wären Improved Entangling
    -- Roots 3/3 (1,13), Overgrowth und Dreamstate (ohne Wert im Modell) schwächer. Vorher 41/0/10 mit Improved Starfire
    -- 5/5 und Moonfury 5/5. Die Client-Tabellen von 1.60.1.71139 führten den Umbau noch nicht (Build vor dem Hotfix),
    -- die von 1.60.1.71309 führen ihn (05.12.2026): Starlight Wrath und Moon and Stars heißen seither auch in der Vorlage
    -- so (alter Name im fünften Feld), die Vorlage ist dort gültig. Die Quellen zeigen den Stand davor (Vermerk „hotfix“).
    -- Umverteilt am 15.12.2026 (P3-ezTalent-06; Entscheidung des Nutzers vom 14.12.2026: „Ja, umverteilen
    -- (Empfohlen)“): Improved Starfire bringt nur eine Betäubungschance (Client-Text 16850; 16922 trägt nur Aura 12
    -- Betäubung, keinen Schaden), die im Schlachtzug nicht auf Bosse wirkt – das berichtigte Rechenmodell zählt sie als
    -- Hilfswirkung (2/2 = 0,1). Die 2 Punkte nach dem Modell (Computed.lua, sim-balance, Build 71427): Natural
    -- Shapeshifter 2/3 im Baum Wiederherstellung (0,91, weniger Mana für Gestaltwandel samt Mondkingestalt); in
    -- Gleichgewicht wäre Improved Entangling Roots 2/3 (0,75) schwächer, Living Spirit (Reihe 5) mit 20 Punkten nicht
    -- erreichbar. Moonkin Form bleibt mit genau 30 Punkten in den Reihen darüber erreichbar. Vorher 33/0/18.
    -- Sichtbar seit dem Review vom 15.12.2026 (Leitlinie 11): model nennt die 10 Punkte nach dem Rechenmodell und was
    -- sie in den Quellen ersetzen – Improved Starfire 5/5 und Moonfury 5/5 (16896, seit 71309 in keinem Talentbaum;
    -- Name über SpellName) –, der Tooltip zeigt es unter der Einstufung (UI.ModelLine).
    { key = "balance-raid", name = { de = "Gleichgewicht – Raid", en = "Balance – raid" }, tree = 1, split = "31/0/20",
      grade = "single", purpose = { "raid", "dungeon" }, read = R,
      sources = { S("IV", "balance-druid-ranged-dps-pve-spec-builds-talents", "2026-11-04", "exact", "hotfix"),
          S("KL", "build-druide-equilibre-wow-forever/", "2026-11-09", "core", "textdate"),
          S("RB", "druid/", "2026-11-08", "derived", "hotfix") },
      model = { talents = { "Reflection", "Heart of the Wild", "Natural Shapeshifter" }, hotfix = "2026-11-25",
          instead = { { "Improved Starfire", 5, 16850 }, { "Moonfury", 5, 16896 } } },
      talents = {
          { 1, 5, "Starlight Wrath", "Zorn des Sternenlichts", "Improved Wrath" }, { 1, 5, "Genesis", "Genesis" },
          { 1, 3, "Moonglow", "Mondschein" },
          { 1, 2, "Moon and Stars", "Mond und Sterne", "Improved Moonfire" }, { 1, 2, "Nature's Majesty", "Erhabenheit der Natur" },
          { 1, 2, "Nature's Reach", "Reichweite der Natur" }, { 1, 1, "Nature's Splendor", "Pracht der Natur" },
          { 1, 1, "Insect Swarm", "Insektenschwarm" }, { 1, 5, "Vengeance", "Rache" },
          { 1, 1, "Nature's Grace", "Anmut der Natur" },
          { 1, 3, "Eclipse", "Finsternis" },
          { 1, 1, "Moonkin Form", "Mondkingestalt", "Moonkingestalt" },
          { 3, 5, "Nature's Focus", "Naturfokus" }, { 3, 5, "Naturalist", "Naturalist" },
          { 3, 5, "Heart of the Wild", "Herz der Wildnis" }, { 3, 3, "Reflection", "Reflexion" },
          { 3, 2, "Natural Shapeshifter", "Schnellwandlung" },
      } },
    { key = "resto-healer", name = { de = "Wiederherstellung – Heiler", en = "Restoration – healer" }, tree = 3,
      split = "11/0/40", grade = "checked", purpose = { "healer" }, read = R,
      sources = { S("MOB", "classes/restoration-druid-guide", "2026-11-04", "exact"),
          S("RB", "druid/", "2026-11-08", "core") },
      talents = {
          { 1, 5, "Genesis", "Genesis" }, { 1, 1, "Moonglow", "Mondschein" },
          { 1, 2, "Moon and Stars", "Mond und Sterne", "Improved Moonfire" },
          { 1, 2, "Nature's Majesty", "Erhabenheit der Natur" }, { 1, 1, "Nature's Splendor", "Pracht der Natur" },
          { 3, 5, "Nature's Focus", "Naturfokus" }, { 3, 5, "Heart of the Wild", "Herz der Wildnis" },
          { 3, 5, "Naturalist", "Naturalist" }, { 3, 3, "Reflection", "Reflexion" },
          { 3, 5, "Gift of Nature", "Geschenk der Natur" }, { 3, 1, "Bloom", "Blüte" },
          { 3, 3, "Improved Rejuvenation", "Verb. Verjüngung" }, { 3, 1, "Swiftmend", "Rasche Heilung" },
          { 3, 1, "Nature's Swiftness", "Schnelligkeit der Natur" }, { 3, 3, "Living Spirit", "Geist des Lebens" },
          { 3, 2, "Improved Tranquility", "Verb. Gelassenheit" }, { 3, 5, "Improved Regrowth", "Verb. Nachwachsen" },
          { 3, 1, "Wild Growth", "Wildwuchs" },
      } },
}
