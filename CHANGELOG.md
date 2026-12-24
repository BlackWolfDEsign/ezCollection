# Changelog / Änderungsprotokoll

Written by hand before every release; it describes what each module can do, not every commit. English first, German below each entry.
Von Hand vor jeder Veröffentlichung gepflegt; beschreibt, was jedes Modul kann, nicht jeden Commit. Englisch zuerst, Deutsch darunter.

## v1.7.0

Update for WoW Forever: the leveling route of ezQuest plans a flight when it saves time and sends you to only one other zone for turn-ins, the nearest. Reports for error reports and game checks now open in a window you can copy from instead of filling the chat. Please restart the game completely after updating – this version brings a new file, `/reload` is not enough. The new parts have hardly been tested in the game yet – please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced) in the comments or as a GitHub issue.

Update für WoW Forever: Die Leveling-Route von ezQuest plant einen Flug ein, wenn er Zeit spart, und schickt dich zum Abgeben nur noch in eine andere Zone, die nächste. Berichte für Fehlermeldungen und Spielprüfungen öffnen sich jetzt in einem Fenster zum Kopieren, statt den Chat zu füllen. Nach dem Update das Spiel bitte ganz neu starten – diese Fassung bringt eine neue Datei, `/reload` genügt nicht. Das Neue ist im Spiel noch kaum getestet – Fehler bitte mit der Fehlerliste zum Kopieren (Esc » Optionen » AddOns » ezCollection » Erweitert) in den Kommentaren oder als GitHub-Issue melden.

### ezQuest

- Leveling route with flights (switch “Plan a flight when it saves time”, on by default): if a step lies in another zone on the same continent, the route works out whether flying is faster – on foot to the nearest flight point you have discovered, the flight, then on foot from the landing point. If that saves at least a minute, a stop “Fly from … to …” is placed before it (one flight per route); its tooltip names the time saved and where the flight time comes from. The stop is done as soon as you take off. ezMap measures the flight times while you fly; without ezMap, or before your first measured flight, only the step's tooltip says that flying might be faster.
- Leveling-Route mit Flügen (Schalter „Flug einplanen, wenn er Zeit spart“, ab Werk an): Liegt ein Schritt in einer anderen Zone desselben Kontinents, rechnet die Route, ob Fliegen schneller ist – zu Fuß zum nächsten Flugpunkt, den du entdeckt hast, der Flug, vom Landeplatz zu Fuß weiter. Spart das mindestens eine Minute, steht davor ein Halt „Fliegen von … nach …“ (ein Flug je Route); sein Tooltip nennt die Ersparnis und woher die Flugzeit stammt. Erledigt ist der Halt, sobald du abhebst. Die Flugzeiten misst ezMap beim Fliegen; ohne ezMap oder vor deinem ersten gemessenen Flug sagt nur der Tooltip des Schritts, dass Fliegen schneller sein könnte.
- Turn-ins in other zones: the route now keeps only the zone whose turn-in is nearest to you, instead of a tour through every zone with a finished quest. The others are listed under “Not in the route” with the reason; turn-ins with a time limit always stay.
- Abgaben in anderen Zonen: Die Route behält nur noch die Zone, deren Abgabe dir am nächsten liegt, statt einer Rundreise durch jede Zone mit einer fertigen Quest. Die übrigen stehen unter „Nicht in der Route“ mit dem Grund; Abgaben mit Zeitlimit bleiben immer.

### ezMap

- The route line on the world map bends at the landing point of a planned flight; the bend has no number of its own, so the numbers match the list of steps.
- Die Routenlinie auf der Weltkarte knickt am Landeplatz eines eingeplanten Flugs; der Knick trägt keine eigene Nummer, die Nummern passen also zur Liste der Schritte.
- The battleground diagnosis (`/ezmap bg`, button “Diagnose”) opens in the window to copy.
- Die Schlachtfeld-Diagnose (`/ezmap bg`, Knopf „Diagnose“) öffnet sich im Fenster zum Kopieren.

### ezCore

- Game checks (`/ez debug check`, with developer tools switched on) and the longer reports of the data probe (`/ez probe`) open in a window with the text selected, ready for Ctrl+C; the chat shows one line at most. `/ez debug report` brings the last report back. Another text window that is already open stays, and in combat the window does not take your keys.
- Spielprüfungen (`/ez debug pruefe`, mit eingeschalteten Entwicklerwerkzeugen) und die längeren Berichte der Daten-Probe (`/ez probe`) öffnen sich in einem Fenster mit markiertem Text, bereit für Strg+C; im Chat steht höchstens eine Zeile. `/ez debug bericht` holt den letzten Bericht zurück. Ein anderes schon offenes Textfenster bleibt stehen, und im Kampf nimmt das Fenster dir keine Tasten weg.
- `/ez errors` opens the copyable error list instead of printing it to the chat.
- `/ez fehler` öffnet die Fehlerliste zum Kopieren, statt sie in den Chat zu schreiben.

## v1.6.0

Update for WoW Forever: the new module ezLexicon is a reference book at the spellbook and at Blizzard's collections window – tameable beasts, mounts, toys, pets, rare creatures and all item appearances, with 3D model, origin, location and filters. Hunters see on a wild beast whether it is stronger or weaker than their pet. All client data is on build 1.60.1.71619. Please restart the game completely after updating – this version brings new files, `/reload` is not enough. Parts of it have not been tested in the game yet – please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced) in the comments or as a GitHub issue.

Update für WoW Forever: Das neue Modul ezLexicon ist ein Nachschlagewerk am Zauberbuch und an Blizzards Sammlungsfenster – zähmbare Tiere, Reittiere, Spielzeuge, Haustiere, seltene Gegner und alle Aussehen von Gegenständen, mit 3D-Modell, Herkunft, Fundort und Filtern. Jäger sehen an einem Wildtier, ob es stärker oder schwächer ist als ihr Begleiter. Alle Client-Daten stehen auf Build 1.60.1.71619. Nach dem Update das Spiel bitte ganz neu starten – diese Fassung bringt neue Dateien, `/reload` genügt nicht. Einiges ist im Spiel noch ungetestet – Fehler bitte mit der Fehlerliste zum Kopieren (Esc » Optionen » AddOns » ezCollection » Erweitert) in den Kommentaren oder als GitHub-Issue melden.

### ezLexicon

- New module: a reference book beside Blizzard's windows. Tameable beasts sit to the right of the spellbook (hunters); mounts, toys, pets, rare creatures and items to the right of the collections window, with their own tab. `/ez lexikon` opens the last chosen category (for the tameable beasts you open the spellbook yourself).
- Neues Modul: ein Nachschlagewerk an Blizzards Fenstern. Die zähmbaren Tiere stehen rechts am Zauberbuch (Jäger); Reittiere, Spielzeuge, Haustiere, seltene Gegner und Gegenstände rechts am Sammlungsfenster, mit eigenem Reiter. `/ez lexikon` öffnet die zuletzt gewählte Kategorie (für die zähmbaren Tiere öffnest du das Zauberbuch selbst).
- Tameable beasts: family, level, location, 3D model, values, food and traits per family (damage over time, slow, root, area damage, ranged …), each as a filter, and a comparison with your pet and your stable. Only beasts the server confirms are listed; rare ones are included by default (tick “Show rare beasts”). Many locations need the addon Questie.
- Zähmbare Tiere: Familie, Stufe, Fundort, 3D-Modell, Werte, Futter und Merkmale je Familie (Schaden über Zeit, Verlangsamen, Festhalten, Flächenschaden, Fernkampf …), je als Filter, dazu ein Vergleich mit deinem Begleiter und deinem Stall. Gezeigt werden nur Tiere, die der Server bestätigt, ab Werk auch seltene (Haken „Seltene Tiere zeigen“). Viele Fundorte brauchen das Addon Questie.
- Items: every item appearance in the client, one entry per look, tried on your own character. Filters by slot, class (yours by default), kind of origin, location and owned or missing. The button “Not yet collected” in Blizzard's appearances opens the list for the chosen slot.
- Gegenstände: jedes Aussehen, das der Client kennt, ein Eintrag je Aussehen, anprobiert an deiner Figur. Filter nach Platz, Klasse (ab Werk deine), Herkunftsart, Fundort und im Besitz oder fehlend. Der Knopf „Noch nicht gesammelt“ in Blizzards „Vorlagen“ öffnet die Liste für den gewählten Platz.
- Mounts from Blizzard's mount journal, all toys and pets from the client tables: with owned or missing, 3D model and origin (vendor, drop, quest, crafting … with its source); “On map” shows the place. A toy that summons a creature or puts something in your hand shows that model.
- Reittiere laut Blizzards Reittier-Journal, Spielzeuge und Haustiere alle laut Client-Tabellen: mit im Besitz oder fehlend, 3D-Modell und Herkunft (Händler, Beute, Quest, Handwerk … mit Quelle); „Auf Karte“ zeigt den Ort. Ein Spielzeug, das eine Kreatur ruft oder dir etwas in die Hand gibt, zeigt dieses Modell.
- Rare creatures: all of them according to the addon Questie (while it is running) with level, rarity, location and 3D model – only with “Show explorer knowledge”. Those you have seen yourself always appear, with how often and when.
- Seltene Gegner: alle laut dem Addon Questie (wenn es läuft) mit Stufe, Seltenheit, Fundort und 3D-Modell – nur mit „Entdecker-Wissen zeigen“. Selbst gesehene stehen immer da, mit wie oft und wann.
- Only what exists: entries the server does not deliver and internal ones of the developers are hidden; a line below the list says how many. Entries without a 3D model are hidden too. What you own always stays, and up to two ticks under “Filters” bring the rest back, each with its reason.
- Nur was es gibt: Einträge, die der Server nicht liefert, und interne der Entwickler sind ausgeblendet; eine Zeile unter der Liste nennt die Zahl. Ebenso ausgeblendet ist, was kein 3D-Modell hat. Was du besitzt, steht immer da, und bis zu zwei Haken unter „Filter“ holen den Rest zurück, je mit Grund.
- Filters work the same way everywhere and build on each other: every value shows how many entries remain (“Wolf (12)”). The main filters are at the top, all others under “Filters”, with “Reset filters” next to it.
- Filter bedienen sich überall gleich und bauen aufeinander auf: jeder Wert nennt, wie viele Einträge bleiben („Wolf (12)“). Oben stehen die Hauptfilter, alle übrigen unter „Filter“, daneben „Filter zurücksetzen“.
- Optional and off by default: “Query tameable beasts from the server (hunter)” slowly asks once for beasts that neither the included list nor Questie knows, and then switches itself off.
- Freiwillig und ab Werk aus: „Zähmbare Tiere beim Server abfragen (Jäger)“ fragt einmalig und langsam nach Tieren, die weder die mitgelieferte Liste noch Questie kennt, und schaltet sich danach selbst aus.

### ezMerchant

- Hunters: an arrow in the tooltip and on the nameplate of a wild beast shows whether it is stronger (green) or weaker (orange) than your current pet; yellow means only from your level on. The tooltip adds each difference, what the family is suited for (tank, damage, balanced) and what it can learn in addition, always with its source; another hunter's pet shows its family, the comparison and where such beasts live, too. “Pet for” on the page “Fine tuning” weighs it for tanking or damage. Each part has its own switch; the nameplate arrow holds back while Plater or Kui Nameplates is running.
- Jäger: Ein Pfeil im Tooltip und an der Namensplakette eines Wildtiers zeigt, ob es stärker (grün) oder schwächer (orange) ist als dein gerufener Begleiter; gelb heißt: erst ab deiner Stufe. Der Tooltip nennt dazu jeden Unterschied, die Eignung der Familie (Tank, Schaden, ausgewogen) und was sie zusätzlich lernt, immer mit Quelle; auch der Begleiter eines anderen Jägers zeigt Familie, Vergleich und wo solche Tiere leben. „Begleiter für“ auf der Seite „Feinheiten“ gewichtet nach Tank oder Schaden. Jeder Teil hat einen eigenen Schalter; an der Plakette hält sich der Pfeil zurück, solange Plater oder Kui Nameplates läuft.
- “Where to get what” in the spellbook has a section “Tameable beasts” for hunters, which also opens the lexicon.
- „Wo kommt was“ im Zauberbuch hat für Jäger einen Abschnitt „Zähmbare Tiere“, der auch das Lexikon öffnet.

### ezMap

- Hunters: tameable beasts on the world map, with family, level and source; a click sets Blizzard's map pin (switch “Tameable beasts on the map (hunter)”, on by default).
- Jäger: zähmbare Tiere auf der Weltkarte, mit Familie, Stufe und Quelle; ein Klick setzt Blizzards Markierung (Schalter „Zähmbare Tiere auf der Karte (Jäger)“, ab Werk an).
- Your own sightings of rare enemies are always on the map now, even without “Show explorer knowledge”; the switch “Your own sightings on the map” only hides them and is turned on once for everyone with this update. While an addon that draws rare enemies itself is running (RareScanner, SilverDragon …), ezMap still holds back.
- Eigene Sichtungen seltener Gegner stehen jetzt immer auf der Karte, auch ohne „Entdecker-Wissen zeigen“; der Schalter „Eigene Sichtungen auf der Karte“ blendet sie nur aus und wird mit diesem Update einmal für alle eingeschaltet. Läuft ein Addon, das seltene Gegner selbst zeichnet (RareScanner, SilverDragon …), hält sich ezMap weiter zurück.

### ezCore

- Quests that Questie lists but the Forever server does not know (571) no longer appear as an origin, a destination or a follow-up. A quest in your log always counts.
- Quests, die Questie führt, der Forever-Server aber nicht kennt (571), erscheinen nicht mehr als Herkunft, Ziel oder Folgequest. Eine Quest in deinem Log zählt immer.
- For the origin of items (“On map”, also in ezGear), locations of rare creatures from Questie and from other players' contributions are shown only with “Show explorer knowledge”.
- Bei der Herkunft von Gegenständen („Auf Karte“, auch in ezGear) stehen Fundorte seltener Gegner aus Questie und aus den Beiträgen anderer Spieler nur noch mit „Entdecker-Wissen zeigen“ da.
- All client data is on build 1.60.1.71619.
- Alle Client-Daten stehen auf Build 1.60.1.71619.

### ezCombat, ezTalent, ezMacro, ezGear, ezData

- Rotations, talent templates, computed talent trees and macros are checked against build 1.60.1.71619. The class changes of 15 December now come from the game's own tables, so cooldowns such as that of Spearing Strike are read from the game again. The suggested talents stay the same.
- Rotationen, Talent-Vorlagen, berechnete Talentbäume und Makros sind gegen Build 1.60.1.71619 geprüft. Die Klassenänderungen vom 15. Dezember kommen jetzt aus den Tabellen des Spiels, Abklingzeiten wie die von „Aufspießender Stoß“ liest ezCombat wieder aus dem Spiel. Die vorgeschlagenen Talente bleiben gleich.

## v1.5.0

Update for WoW Forever: in dungeons ezCombat now recognises earlier targets by their nameplate, shows your DoTs on other enemies' nameplates and can switch to AoE mode by enemy count; ezHeal and ezBuff keep counting your own HoTs and buffs while the game hides auras; ezBars places your rotation on Blizzard's action bars 1–5 with one click and a confirmation; ezGear shows gear goals and a hunt list at the character window; ezQuest plans a shortest loop and can share the quests of the dungeon you enter; ezMap can put Blizzard's queue eye on the minimap ring. Please restart the game completely after updating – this version brings new files, `/reload` is not enough. Much of it has not been tested in the game yet – please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced) in the comments or as a GitHub issue.
Update für WoW Forever: Im Dungeon erkennt ezCombat frühere Ziele jetzt an ihrer Namensplakette, zeigt deine DoTs an den Plaketten anderer Gegner und kann den Flächenmodus nach der Gegnerzahl schalten; ezHeal und ezBuff zählen deine eigenen HoTs und Buffs weiter, solange das Spiel die Auren sperrt; ezBars legt deine Rotation mit einem Klick und einer Bestätigung auf Blizzards Aktionsleisten 1–5; ezGear zeigt Ausrüstungsziele und eine Jagdliste am Charakterfenster; ezQuest plant einen kürzesten Rundweg und kann die Quests des betretenen Dungeons teilen; ezMap kann Blizzards Auge der Warteschlange auf den Ring der Minikarte setzen. Nach dem Update das Spiel bitte ganz neu starten – diese Fassung bringt neue Dateien, `/reload` genügt nicht. Vieles ist im Spiel noch ungetestet – Fehler bitte mit der Fehlerliste zum Kopieren (Esc » Optionen » AddOns » ezCollection » Erweitert) in den Kommentaren oder als GitHub-Issue melden.

### ezCombat

- Dungeons: the game hides who your target is there, so switching from enemy A to B and back used to make the rotation ask for every DoT on A again. ezCombat now recognises A by its nameplate and keeps its DoTs. This needs Blizzard's enemy nameplates; without them, `/ezk status` and, once per session, a chat line after combat say so, with a button “Turn on enemy nameplates”.
- Dungeons: Im Dungeon verrät das Spiel nicht, wer dein Ziel ist – nach einem Wechsel von Gegner A zu B und zurück verlangte die Rotation auf A darum alle DoTs neu. ezCombat erkennt A jetzt an seiner Namensplakette und behält seine DoTs. Dafür braucht es Blizzards Namensplaketten der Gegner; ohne sie sagen es `/ezk status` und einmal je Sitzung eine Chatzeile nach dem Kampf, mit dem Knopf „Namensplaketten der Gegner einschalten“.
- New switch “Your DoTs on other enemies' nameplates” (on by default): small icons of your running DoTs with their time left on the nameplates of other enemies you are fighting, marked “counted” when ezCombat counted the time itself. DoTs that Blizzard's own debuff list on that nameplate already shows are left out – ezCombat reads this from the game and remembers it per client build; unknown spells, crowd control and full lists are still drawn. ezCombat holds back while Kui Nameplates or Plater is running.
- Neuer Schalter „Deine DoTs an den Namensplaketten anderer Gegner“ (ab Werk an): kleine Symbole deiner laufenden DoTs mit Restzeit an den Plaketten anderer Gegner, mit denen du kämpfst, mit „gezählt“, wenn ezCombat die Zeit selbst gezählt hat. DoTs, die Blizzards eigene Debuff-Liste an dieser Plakette schon zeigt, lässt ezCombat weg – das liest es aus dem Spiel und merkt es je Client-Stand; Unbekanntes, Kontrollzauber und volle Listen werden weiter gezeichnet. Läuft Kui Nameplates oder Plater, hält sich ezCombat zurück.
- New line “DoT missing on another enemy” (switch, on by default): a line under “Next up” tells you when one of your rotation's DoTs is missing or about to run out on another enemy you are fighting. Text only – it never switches targets.
- Neue Zeile „DoT fehlt auf einem anderen Gegner“ (Schalter, ab Werk an): Eine Zeile unter „Als Nächstes“ sagt, wenn einer der DoTs deiner Rotation auf einem anderen Gegner, mit dem du kämpfst, fehlt oder bald ausläuft. Nur Text – sie wechselt nie das Ziel.
- New switch “AoE mode by enemy count” (off by default) with “From this many enemies” (2–8, default 3): the rotation's AoE mode turns on by itself once that many enemies with a nameplate are fighting you. Your own AoE switch and its key work as before.
- Neuer Schalter „Flächenmodus nach Gegnerzahl“ (ab Werk aus) mit „Ab so vielen Gegnern“ (2–8, ab Werk 3): Der Flächenmodus der Rotation schaltet sich selbst ein, sobald so viele Gegner mit Namensplakette mit dir kämpfen. Dein eigener Schalter für Flächenschaden und seine Taste wirken wie gehabt.
- New switches “Count your own DoTs” and “Count your own buffs” (both on by default): when the game hides your own DoTs or self-only buffs in combat, ezCombat counts them from your own cast with the duration from the game's tables, so a missing DoT comes before the filler again and a buff is renewed in time. Even without counting, a DoT that was not on the target at the last reading counts as missing.
- Neue Schalter „Eigene DoTs mitzählen“ und „Eigene Buffs mitzählen“ (beide ab Werk an): Gibt das Spiel im Kampf deine eigenen DoTs oder deine Buffs, die nur auf dich wirken, nicht heraus, zählt ezCombat sie ab deinem eigenen Wurf mit der Dauer laut den Tabellen des Spiels – ein fehlender DoT kommt dann wieder vor den Füller, ein Buff wird rechtzeitig erneuert. Auch ohne Mitzählen gilt ein DoT, der beim letzten Lesen nicht am Ziel lag, als fehlend.
- New switch “Suggest missed abilities again at once” (on by default): a spell that missed, was resisted, hit an immune target or failed is at the front again at once, with a hint under the icon; on an immune target at most twice in a row.
- Neuer Schalter „Verfehltes sofort wieder vorschlagen“ (ab Werk an): Ein verfehlter, widerstandener, an Immunität oder anders gescheiterter Zauber steht sofort wieder vorn, mit Hinweis unter dem Symbol; auf einem immunen Gegner höchstens zweimal in Folge.
- “Running out”: DoTs and buffs now warn by one rule with one setting, “Warn from time left” (default 3 s), so a 30-second seal no longer warns 9 seconds early. Where Blizzard's Cooldown Manager already alerts “Pandemic” or “Aura removed” for a spell, ezCombat stays silent.
- „Läuft aus“: DoTs und Buffs warnen jetzt nach einer Regel mit einer Einstellung, „Warnen ab Restzeit“ (ab Werk 3 s) – ein Siegel mit 30 Sekunden meldet sich nicht mehr 9 Sekunden zu früh. Meldet Blizzards Cooldown-Manager für einen Zauber schon „Pandemie“ oder „Aura entfernt“, schweigt ezCombat dazu.
- New switch “Give way to Blizzard's loss of control display” (on by default): while you are silenced, disarmed or locked out, only the slots whose spell the game locks step back, and the rotation suggests the next step you can still use.
- Neuer Schalter „Bei Kontrollverlust Blizzards Anzeige den Vortritt lassen“ (ab Werk an): Solange du zum Schweigen gebracht, entwaffnet oder gesperrt bist, tritt nur der Platz zurück, dessen Zauber das Spiel sperrt, und die Rotation schlägt den nächsten Schritt vor, der noch geht.
- Aggro in the group: new switches “Aggro alert as tank”, “Aggro alert as healer” and “Sound on aggro change” (all on by default). As a tank, the frame of anyone else who has aggro lights up in Blizzard's threat outline; as a healer, anyone but the tank.
- Aggro in der Gruppe: neue Schalter „Aggro-Hinweis als Tank“, „Aggro-Hinweis als Heiler“ und „Ton beim Aggro-Wechsel“ (alle ab Werk an). Als Tank leuchtet der Rahmen jedes anderen mit Aggro in Blizzards Bedrohungs-Umriss, als Heiler jeder außer dem Tank.
- Group frames: new switches “Damage taken on group frames” and “Avoidable damage on group frames” (both off by default), from Blizzard's damage meter. Poisons with charges warn “almost used up” and “used up”.
- Gruppenrahmen: neue Schalter „Erlittener Schaden an Gruppenrahmen“ und „Vermeidbarer Schaden an Gruppenrahmen“ (beide ab Werk aus), aus Blizzards Schadensanzeige. Gifte mit Aufladungen melden „fast aufgebraucht“ und „aufgebraucht“.
- Mana and potions: if a step lacks only mana, a mana-return spell (such as Life Tap or Evocation) or a free filler such as the wand goes first. New slider “Mana potion threshold” (default 15 %), separate from “Near-death threshold”; potion icons glow while ready, also in combat.
- Mana und Tränke: Fehlt einem Schritt nur das Mana, geht ein Zauber, der Mana zurückholt (etwa Aderlass oder Hervorrufung), oder ein kostenloser Füller wie der Zauberstab vor. Neuer Regler „Grenze für den Manatrank“ (ab Werk 15 %), getrennt von „Grenze für „fast tot““; die Tranksymbole leuchten, solange sie bereitstehen, auch im Kampf.
- Swing timers: Blizzard's swing timer is turned on for every class, wand shots fill Blizzard's ranged bar, and the new switch “Narrower swing timers side by side” (on by default) puts the bars next to each other, also in combat. You can turn the swing timer back off in ezCore's list of adjusted game options.
- Schlagtimer: Blizzards Schlagtimer wird für jede Klasse eingeschaltet, Zauberstab-Schüsse füllen Blizzards Distanzleiste, und der neue Schalter „Schlagtimer schmaler nebeneinander“ (ab Werk an) stellt die Leisten nebeneinander, auch im Kampf. Ausschalten lässt sich der Schlagtimer in ezCores Liste der angepassten Spiel-Optionen.
- Warlock curses: at maximum level the rotations keep Curse of the Elements up by default, and any curse of your own counts; while leveling only against elites and bosses. The other curses are under “Situational”, and the computed warlock rotations include curses too.
- Flüche des Hexenmeisters: Auf Höchststufe halten die Rotationen ab Werk den Fluch der Elemente, und jeder eigene Fluch zählt; beim Leveln nur gegen Elite und Bosse. Die übrigen Flüche stehen unter „Situativ“, und auch die berechneten Hexenmeister-Rotationen führen Flüche.
- Rotations follow the current build and the hotfixes up to 18 December – for example, Spearing Strike grants rage and comes as soon as it is ready, Volley follows right after Multi-Shot, and Protection leveling uses Shield Slam from 25 rage. Racial abilities: Eureka! (gnome) and Elune's Light (night elf) are big cooldowns, the other racials of the build are under “Situational”. Arcane computed rotations are held back for now.
- Die Rotationen folgen dem aktuellen Build und den Hotfixes bis 18. Dezember – etwa bringt Aufspießender Stoß Wut und kommt, sobald er bereit ist, Salve folgt direkt auf den Mehrfachschuss, und Schutz beim Leveln nimmt Schildschlag ab 25 Wut. Volksfähigkeiten: Heureka! (Gnom) und Elunes Licht (Nachtelf) sind große Abklingzeiten, die übrigen des Builds stehen unter „Situativ“. Berechnete Arkan-Rotationen sind vorerst zurückgehalten.
- Rotation page: in combat its editing buttons are gray with the reason in the tooltip, and the cheat sheet “In combat” is listed in the order the rotation suggests. A new help page “Rotation – how ezCombat decides”, linked from the README and “Getting started”, explains where the rotation comes from and what the game hides.
- Seite „Rotation“: Im Kampf sind ihre Knöpfe zum Bearbeiten grau, der Tooltip nennt den Grund, und der Spickzettel „Im Kampf“ steht in der Reihenfolge, in der die Rotation vorschlägt. Eine neue Hilfeseite „Rotation – so entscheidet ezCombat“, verlinkt aus der README und „Erste Schritte“, erklärt, woher die Rotation kommt und was das Spiel zurückhält.
- Fixed: the aggro outline sat offset inside classic party frames and the player frame; the mana potion showed up as early as the near-death threshold; Conflagrate was suggested with only part of Shadow and Flame learned.
- Behoben: Der Aggro-Umriss lag an klassischen Gruppenrahmen und am Spielerfenster versetzt; der Manatrank kam so früh wie die Grenze „fast tot“; Feuersbrunst kam schon mit nur einem Teil von Schatten und Flamme.

### ezBars

- New section “Bar layout” with “Show”, “Apply”, “Restore” and “Save as bar profile” (also `/ezbars layout`): ezBars places ezCombat's chosen rotation on Blizzard's action bars 1–2 and your stance or form pages – combat on the page of its form, stealth openers on their page, cooldowns, AoE, situational and racial spells on bar 2. Nothing is placed before you confirm, and never in combat; spells that already sit right stay.
- Neuer Abschnitt „Leisten-Layout“ mit „Zeigen“, „Ablegen“, „Wiederherstellen“ und „Als Leisten-Profil sichern“ (auch `/ezbars layout`): ezBars legt ezCombats gewählte Rotation auf Blizzards Aktionsleisten 1–2 und deine Haltungs- bzw. Gestaltseiten – Kampf auf die Seite seiner Gestalt, Einstiege aus der Verstohlenheit auf deren Seite, Abklingzeiten, Fläche, Situatives und Volksfähigkeiten auf Leiste 2. Abgelegt wird erst nach deiner Bestätigung und nie im Kampf; was schon richtig liegt, bleibt.
- New switch “Fill bars 3–5 too” (on by default): bar 3 gets reactions (interrupts, control, defence, healing, dispels, movement), bar 4 buffs, auras, pets and totems, bar 5 ezMacro's one-click macros for consumables, professions and travel. What does not fit moves on to bars 6–8 if shown, otherwise it is listed under “No room for” with the reason.
- Neuer Schalter „Auch Leisten 3–5 belegen“ (ab Werk an): Leiste 3 bekommt Reaktionen (Unterbrechen, Kontrolle, Verteidigung, Heilen, Bannen, Bewegung), Leiste 4 Stärkungen, Auren, Begleiter und Totems, Leiste 5 ezMacros Ein-Klick-Makros für Gebrauchsgüter, Berufe und Reise. Was nicht passt, geht auf die Leisten 6–8, sofern eingeblendet, sonst steht es mit Grund unter „Ohne Platz“.
- Saved states: before every layout, bar profile or refill, ezBars saves the slots it changes (the last ten per talent group); “Restore” puts them back exactly and first names what you placed yourself since. ezCombat's rotation bars and ezMacro's bar profiles use the same saved states.
- Gesicherte Stände: Vor jedem Layout, Leisten-Profil oder Auffüllen sichert ezBars die Plätze, die sich ändern (die letzten zehn je Talentgruppe); „Wiederherstellen“ legt sie genau zurück und nennt zuerst, was du seitdem selbst abgelegt hast. ezCombats Rotationsleisten und ezMacros Leisten-Profile nutzen dieselben Stände.
- Offers, each with its own switch (all on by default): “Offer after a switch” (after changing talent group, main tree or rotation, with a choice per talent group), “Report spells placed by Blizzard”, “Detect empty bars” and “Offer to new characters”.
- Angebote, je mit eigenem Schalter (alle ab Werk an): „Beim Wechsel anbieten“ (nach einem Wechsel von Talentgruppe, Hauptbaum oder Rotation, je Talentgruppe wählbar), „Neu abgelegte Zauber melden“, „Leere Leisten erkennen“ und „Neuen Charakteren anbieten“.
- Stance and form pages per class now come from the game's own tables, and “Action slots” names the forms. Priests, rogues and druids get a different free page than before.
- Die Haltungs- und Gestaltseiten je Klasse kommen jetzt aus den Tabellen des Spiels, und „Aktionsplätze“ nennt die Gestalten. Priester, Schurken und Druiden bekommen eine andere freie Seite als zuvor.
- Turning one of Blizzard's action bars 2–8 on or off takes effect at once, without `/reload`.
- Blizzards Aktionsleisten 2–8 an- oder abschalten wirkt sofort, ohne `/reload`.
- Fixed: on bars 3–5, spells sharing one name (such as the Polymorph variants) each get their own slot again.
- Behoben: Auf den Leisten 3–5 bekommen Zauber gleichen Namens (etwa die Fassungen von Polymorph) wieder je einen eigenen Platz.

### ezHeal

- Mouseover per click binding: every line in Blizzard's Click Casting window gets a “Mouseover” box. Ticked, the same key also works in the world over a matching character – heals over friends, damage over enemies, macros over anyone – with the rank on the key. Plain left and right click cannot be used; if the key already has a keybinding of yours, ezHeal asks first. Switch ““Mouseover” box on Blizzard's click lines” (on by default); ezHeal holds back next to another click-casting addon such as Clique. Blizzard's own “Mouseover Cast” box there only affects the action bars, and its tooltip now says so.
- Mouseover je Klick-Belegung: Jede Zeile in Blizzards Fenster „Klick-Zauber“ bekommt einen Haken „Mouseover“. Mit Haken wirkt dieselbe Taste auch in der Welt über einer passenden Figur – Heilung über Freunden, Schaden über Gegnern, Makros über jeder –, und zwar mit dem Rang auf der Taste. Blanker Links- und Rechtsklick gehen nicht; liegt auf der Taste schon eine eigene Tastenbelegung, fragt ezHeal zuerst. Schalter „Haken „Mouseover“ an Blizzards Klick-Zeilen“ (ab Werk an); neben einem anderen Addon für Klick-Zauber wie Clique hält ezHeal sich zurück. Blizzards eigenes Kästchen „Mouseover-Zauber“ dort wirkt nur auf die Aktionsleisten, und sein Tooltip sagt das jetzt.
- New switch “Show what you can dispel on the frames” (on by default, one switch for ezHeal and ezCombat, also under “Shared switches” on the ezCollection page): when a member carries a debuff your dispel removes, its icon appears on Blizzard's raid frames in the colour of the debuff type. The template's dispel keys cover every type your class can dispel.
- Neuer Schalter „Was du bannen kannst, an den Rahmen zeigen“ (ab Werk an, ein Schalter für ezHeal und ezCombat, auch unter „Gemeinsame Schalter“ auf der Seite „ezCollection“): Trägt ein Mitglied eine Schwächung, die dein Bann-Zauber nimmt, erscheint dessen Symbol an Blizzards Raidrahmen, in der Farbe der Art. Die Bann-Tasten der Vorlage decken jede Art ab, die deine Klasse bannen kann.
- New switch “Counted HoTs on the frames, in combat too” (off by default): a HoT you cast by clicking a party or raid frame is counted from your cast and shown as a small icon with seconds on the frame, also in combat – unless Blizzard's HoT row already shows it. “Your HoTs on the frames” is now off by default and was switched off once with this update, because Blizzard's raid frames already show your HoTs; a chat line says so.
- Neuer Schalter „Gezählte HoTs am Rahmen, auch im Kampf“ (ab Werk aus): Ein HoT, den du per Klick auf einen Gruppen- oder Raidrahmen wirkst, wird ab deinem Wurf gezählt und als kleines Symbol mit Sekunden am Rahmen gezeigt, auch im Kampf – außer Blizzards HoT-Reihe zeigt ihn schon. „Eigene HoTs am Rahmen“ ist jetzt ab Werk aus und wurde mit diesem Update einmal ausgeschaltet, weil Blizzards Raidrahmen deine HoTs schon zeigen; eine Chatzeile sagt das.
- Healing templates: druids revive with Revive out of combat and Rebirth on its own slot in combat; shamans get Riptide on the HoT slot and Chain Heal on a slot of its own. New slots on free keys: Swiftmend and Wild Growth (druid), Divine Grace or Contingency Plan and Prayer of Mending or Penance (priest). A spell is only bound once learned, racial spells only for your own race.
- Heil-Vorlagen: Druiden beleben außerhalb des Kampfes mit Wiederbelebung und im Kampf mit Wiedergeburt auf eigenem Platz; Schamanen bekommen Springflut auf den HoT-Platz und Kettenheilung auf einen eigenen Platz. Neue Plätze auf freien Tasten: Rasche Heilung und Wildwuchs (Druide), Göttliche Anmut bzw. Notfallplan und Gebet der Besserung bzw. Sühne (Priester). Belegt wird ein Zauber erst, wenn er gelernt ist, Volkszauber nur für dein eigenes Volk.
- Macros and legend: a spell that cannot target you no longer falls back to you, and in Shadowform or Moonkin Form the click legend grays out keys the form locks. In combat, “Apply template”, “Undo” and the other locked buttons are gray with the reason in the tooltip.
- Makros und Legende: Ein Zauber, der nicht auf dich wirken kann, fällt nicht mehr auf dich zurück, und in Schatten- bzw. Mondkingestalt graut die Klick-Legende die Tasten, die die Gestalt sperrt. Im Kampf sind „Vorlage übernehmen“, „Zurück“ und die übrigen gesperrten Knöpfe grau, ihr Tooltip nennt den Grund.
- If ezHeal turned off the game's self cast, you can bring back your old value in ezCore's list of adjusted game options.
- Hat ezHeal das Selbstwirken des Spiels ausgestellt, holst du deinen alten Wert in ezCores Liste der angepassten Spiel-Optionen zurück.
- Fixed: Slow Fall was in the mage template although it only works on yourself; Wild Growth via mouseover in the world also reacted over enemies.
- Behoben: Langsamer Fall stand in der Magier-Vorlage, obwohl er nur auf dich wirkt; Wildwuchs per Mouseover in der Welt reagierte auch über Gegnern.

### ezBuff

- New switch “Keep counting your buffs” (on by default): buffs you cast with ezBuff on group members are counted from your cast. While the game hides the members' auras after combat, ezBuff still shows what runs out or is missing, marked “(counted from your cast)”.
- Neuer Schalter „Deine Buffs gezählt weiterführen“ (ab Werk an): Buffs, die du mit ezBuff auf Gruppenmitglieder wirkst, werden ab deinem Wurf gezählt. Solange das Spiel nach dem Kampf die Auren der Mitglieder sperrt, zeigt ezBuff trotzdem, was ausläuft oder fehlt, mit „(gezählt ab deinem Wurf)“.
- New switch “Report dispellable debuffs” (on by default for classes with a dispel, otherwise off): ezBuff names a curse, poison, disease or magic effect on you or a group member and who can dispel it – you, members by class and level, or a warlock's Felhunter. If you can dispel it yourself, the button casts your dispel on the target.
- Neuer Schalter „Bannbare Schwächungen melden“ (ab Werk an für Klassen mit Bann-Zauber, sonst aus): ezBuff nennt einen Fluch, ein Gift, eine Krankheit oder Magie auf dir oder einem Gruppenmitglied und wer sie bannen kann – du, Mitglieder nach Klasse und Stufe oder der Teufelsjäger eines Hexenmeisters. Kannst du selbst bannen, wirkt der Knopf deinen Bann-Zauber auf das Ziel.
- Thanking works reliably: “Return buffs” and “Thank with an emote” notice every new or renewed buff, also those received in combat (offered afterwards), and thank strangers for HoTs, shields and single buffs too. If the giver is out of sight, ezBuff sends a text emote with their name; if the game does not say who it was, a gray line asks you to point the mouse at the giver.
- Danke klappt verlässlich: „Buff zurückgeben“ und „Mit Emote danken“ bemerken jeden neuen oder erneuerten Buff, auch im Kampf erhaltene (danach angeboten), und danken Fremden auch für HoTs, Schilde und Einzel-Buffs. Ist der Spender außer Sicht, sendet ezBuff ein Text-Emote mit seinem Namen; sagt das Spiel nicht, wer es war, bittet eine graue Zeile, mit der Maus auf den Spender zu zeigen.
- Thorns has a choice “Tanks only / Everyone / Off” (default “Tanks only”), Shadow Protection its own switch (off by default), both under “Other classes' buffs”.
- Dornen haben die Wahl „Nur Tanks / Alle / Aus“ (ab Werk „Nur Tanks“), Schattenschutz einen eigenen Schalter (ab Werk aus), beide unter „Buffs der anderen Klassen“.
- Flasks and elixirs separately: a flask is only asked for in dungeons and raids; elsewhere ezBuff offers any elixir from your bags whose effect you are missing. Battle Shout only comes with enough rage.
- Fläschchen und Elixiere getrennt: Ein Fläschchen mahnt ezBuff nur in Dungeon und Schlachtzug an; sonst bietet es jedes Elixier aus der Tasche an, dessen Wirkung dir fehlt. Schlachtruf kommt nur mit genug Wut.
- In a raid, Arcane Brilliance, the prayers and Gift of the Wild count all members instead of each raid group, as the game's tables say.
- Im Schlachtzug zählen Arkane Brillanz, die Gebete und Gabe der Wildnis laut den Tabellen des Spiels alle Mitglieder statt je Raidgruppe.
- Priests: Shadowguard (troll, on by default) and Touch of Weakness (undead, off by default) are among the long self-buffs, shown only for the race that learns them.
- Priester: Schattenschild (Troll, ab Werk an) und Berührung der Schwäche (Untote, ab Werk aus) stehen bei den langen Selbst-Buffs, nur für das Volk, das sie lernt.
- Fixed: the campfire task came without Wood or without Flint and Tinder; an error at the start of combat could leave ezBuff's button attached to Blizzard's buff bar.
- Behoben: Die Aufgabe „Lagerfeuer“ kam auch ohne Holz oder ohne Feuerstein und Zunder; ein Fehler beim Kampfbeginn konnte ezBuffs Knopf an Blizzards Buff-Leiste hängen lassen.

### ezTalent

- New switch “Advice by your character” (on by default): the line “Take from your character” suggests answers to the open questions – “What for?” from your level, the role, the main tree from your points, and the class question from your pet or weapons. Suggestions show in gray, the tooltip names where each comes from, and one click sets them all; answered questions stay.
- Neuer Schalter „Empfehlung nach deinem Charakter“ (ab Werk an): Die Zeile „Aus deinem Charakter übernehmen“ schlägt Antworten für die offenen Fragen vor – „Wofür?“ aus deiner Stufe, die Rolle, den Hauptbaum nach deinen Punkten und die Klassenfrage aus deinem Begleiter oder deinen Waffen. Vorschläge stehen grau da, der Tooltip nennt je Antwort die Quelle, und ein Klick setzt alle; beantwortete Fragen bleiben.
- “Computed for you:” – above the finished builds, ezTalent computes a tree of its own from your answers (damage and survival mixed as you chose); one click loads it as a preview, and each build in the list shows how close it comes.
- „Für dich gerechnet:“ – über den fertigen Verteilungen rechnet ezTalent aus deinen Antworten einen eigenen Baum (Schaden und Überleben gemischt wie gewählt); ein Klick lädt ihn als Vorschau, und jede Verteilung der Liste zeigt, wie nah sie ihm kommt.
- Answers load at once: choosing an answer loads the top recommendation as a preview, unless you have a preview of your own. The buttons “Load” and “Load best” are gone; “Best with n points as preview »” is a line under the rating. A preview you picked or changed yourself always stays.
- Antworten laden sofort: Eine Antwort lädt die oberste Empfehlung als Vorschau, außer du hast eine eigene Vorschau. Die Knöpfe „Laden“ und „Bestes laden“ sind weg; „Bestes mit n Punkten in die Vorschau »“ ist eine Zeile unter der Bewertung. Eine selbst gewählte oder geänderte Vorschau bleibt immer.
- Questions: “Play style” is now “Main tree” and asks only for the tree. A class question (“Pet or Lone Wolf”, “Melee or ranged”, “Demon”, “Weapon”) appears only where the computed builds of that tree differ.
- Fragen: „Spielweise“ heißt jetzt „Hauptbaum“ und fragt nur den Baum. Eine Klassenfrage („Tier oder Lone Wolf“, „Nah- oder Fernkampf“, „Dämon“, „Waffe“) steht nur dort, wo sich die berechneten Verteilungen des Baums unterscheiden.
- Rated for you: while leveling, talents for spells, pets or forms you learn later count only from that level; hit chance counts only up to the cap for your purpose, and critical damage bonuses use your own crit chance. The rating shows “Adjusted for you: …” with the reason in the tooltip.
- Für dich bewertet: Beim Leveln zählen Talente für Zauber, Begleiter oder Gestalten, die du erst später lernst, erst ab dieser Stufe; Trefferchance zählt nur bis zur Grenze deines Zwecks, und Boni auf kritischen Schaden rechnen mit deiner eigenen Krit-Chance. Die Bewertung zeigt „Für dich angepasst: …“ mit Grund im Tooltip.
- Dual specialization: answers, “Use my points” and the remembered preview are kept per talent group, the heading names “(Primary)” or “(Secondary)”, and ezGear follows the active group. The “Characters” overview shows one line per talent group.
- Duale Talente: Antworten, „Auf meine Punkte rechnen“ und die gemerkte Vorschau gelten je Talentgruppe, die Überschrift nennt „(Primär)“ bzw. „(Sekundär)“, und ezGear folgt der aktiven Gruppe. Die Übersicht „Twinks“ zeigt je Talentgruppe eine Zeile.
- “Bars for this template”: besides a bar profile from ezMacro you can now pick the bar layout from the template's rotation (ezBars) and place it from below the template – ezBars asks first, backs up your bars and works only out of combat.
- „Leisten zur Vorlage“: Neben einem Leistenprofil aus ezMacro lässt sich jetzt das Leisten-Layout aus der Rotation der Vorlage wählen (ezBars) und unter der Vorlage ablegen – ezBars fragt zuerst, sichert deine Leisten und legt nur außerhalb des Kampfes ab.
- Inspecting another player: the header says “Another player's talents – view only.”, editing is locked with the reason, and “Save” stores the viewed tree as a template if the class is yours.
- Beim Betrachten eines anderen Spielers sagt der Kopf „Talente eines anderen Spielers – nur ansehen.“, Bearbeiten ist mit Grund gesperrt, und „Speichern“ legt den angesehenen Baum als Vorlage ab, wenn die Klasse deine ist.
- Computed builds are recalculated for build 1.60.1.71427 and the hotfixes up to 18 December – now 87 builds. New or back: “Feral Combat, cat – PvP”, “Subtlety – leveling”, “Retribution – survival” and the warrior's “Protection – leveling”; six builds that now equal their base build are gone. Notable: Maelstrom Weapon in every Enhancement build, Unsealed Wrath in all Retribution builds, tanks count their own damage fully while leveling, and short speed effects count only as a small extra.
- Berechnete Verteilungen sind für Build 1.60.1.71427 und die Hotfixes bis 18. Dezember neu gerechnet – jetzt 87 Verteilungen. Neu oder wieder da: „Wilder Kampf, Katze – PvP“, „Täuschung – Leveln“, „Vergeltung – Überleben“ und „Schutz – Leveln“ des Kriegers; sechs Verteilungen, die jetzt ihrer Grundverteilung gleichen, entfallen. Auffällig: Waffe des Mahlstroms in jeder Verstärkungs-Verteilung, Entfesselter Zorn in allen Vergeltungs-Verteilungen, Tanks zählen beim Leveln ihren eigenen Schaden voll, und kurze Tempo-Wirkungen zählen nur noch als kleine Hilfe.
- Templates: every template is valid in build 1.60.1.71427 and was re-evaluated where a hotfix up to 18 December touched it; “Balance – Raid” moves two points into Swift Shapeshift (31/0/20).
- Vorlagen: Jede Vorlage gilt in Build 1.60.1.71427 und ist neu bewertet, wo ein Hotfix bis 18. Dezember sie betrifft; „Gleichgewicht – Raid“ setzt zwei Punkte in Schnellwandlung (31/0/20).
- “Matching rotations (ezCombat)” updates at once when you pick another rotation in ezCombat. Messages without talent data say so in plain words.
- „Passende Rotationen (ezCombat)“ zieht sofort nach, wenn du in ezCombat eine andere Rotation wählst. Meldungen ohne Talentdaten sagen es in Alltagssprache.
- Fixed: the talent window could stop with “script ran too long”; the searches now run in small steps, and until then the rating says “calculating …”.
- Behoben: Das Talentfenster konnte mit „script ran too long“ abbrechen; die Suchen laufen jetzt in kleinen Schritten, bis dahin steht in der Bewertung „wird berechnet …“.

### ezGear

- New: gear goals. Two tabs at the character window, “Gear goals” and “Hunt list”, show the best items you can reach for each slot – for your level and a few “Levels ahead” (0 to 10) – rated with your weights and with where to get them (quest, drop, vendor, boss) according to the client tables, Questie and AtlasLoot (each source with its own setting, on by default). Filters “Now”, “Tradeable” and “With source”; “Recommended” finds the slots where an item helps most, and “Best dungeon now” names the dungeon with the most upgrades. Each row has “Remember”, “Map” and “Search” (ezAuction). Also `/ezg goals` and `/ezg hunt`.
- Neu: Ausrüstungsziele. Zwei Reiter am Charakterfenster, „Ausrüstungsziele“ und „Jagdliste“, zeigen je Platz die besten Teile, die du erreichen kannst – für deine Stufe und ein paar „Stufen voraus“ (0 bis 10) –, bewertet mit deiner Gewichtung und mit Fundort (Quest, Beute, Händler, Boss) laut Client-Tabellen, Questie und AtlasLoot (jede Quelle mit eigener Einstellung, ab Werk an). Filter „Jetzt“, „Handelbar“ und „Mit Fundort“; „Empfohlen“ findet die Plätze, an denen ein Teil am meisten bringt, und „Bester Dungeon jetzt“ nennt den Dungeon mit den meisten Verbesserungen. Jede Zeile hat „Merken“, „Karte“ und „Suchen“ (ezAuction). Auch `/ezg ziele` und `/ezg jagd`.
- Hunt list: remembered items get map pins, the chat says when one is in your bags or bank or equipped, ezPanel's bar shows “Hunt goal in this zone”, and “Track quest” adds the quest of a quest reward to Blizzard's tracker. A small green mark at a character slot shows that a wearable upgrade exists (“Slot mark on the character”). If another addon already shows a best-gear list, ezGear hides its own list and keeps the hunt list.
- Jagdliste: Gemerkte Teile bekommen Kartenpunkte, der Chat meldet, wenn eines in Tasche oder Bank liegt oder angelegt ist, ezPanels Leiste zeigt „Jagdziel in diesem Gebiet“, und „Quest verfolgen“ nimmt die Quest einer Questbelohnung in Blizzards Verfolgung auf. Eine kleine grüne Marke an einem Platz des Charakterfensters zeigt, dass es ein tragbares besseres Teil gibt („Platzmarke am Charakter“). Zeigt schon ein anderes Addon eine Liste der besten Ausrüstung, blendet ezGear seine Liste aus; die Jagdliste bleibt.
- Yellow arrow only for the near future: new setting “Yellow arrow: levels ahead” (0 to 10, default 5). Items you can wear only further ahead get no arrow and the note “No comparison – more than 5 levels ahead”. Protection from selling, junk and disenchanting still compares everything.
- Gelber Pfeil nur für die nahe Zukunft: neue Einstellung „Gelber Pfeil: Stufen voraus“ (0 bis 10, ab Werk 5). Teile, die du erst weiter voraus tragen kannst, bekommen keinen Pfeil und den Vermerk „Kein Vergleich – mehr als 5 Stufen voraus“. Der Schutz vor Verkaufen, Plunder und Entzaubern vergleicht weiter alles.
- Leveling: new setting “Rate for leveling below level 60” (on by default) – as long as “What for?” in ezTalent is open, ezGear rates for leveling below level 60. Tanks count their own damage fully while leveling (in groups and dungeons the tank weights stay).
- Leveln: neue Einstellung „Unter Stufe 60 als Leveln bewerten“ (ab Werk an) – solange „Wofür?“ in ezTalent offen ist, bewertet ezGear unter Stufe 60 fürs Leveln. Tanks zählen beim Leveln ihren eigenen Schaden voll (in Gruppen und Dungeons bleiben die Tank-Gewichte).
- Ratings: hit, crit, haste, expertise, dodge, parry and block rating are converted to percent for your level, as the game does; crit and hit rating also count for spells and healing. Defense lowers the enemies' critical hits, how often enemies miss you depends on your defense and their level, and hit caps follow Blizzard's text in the character window. Dodge no longer counts too much.
- Wertungen: Treffer-, Krit-, Tempo-, Waffenkunde-, Ausweich-, Parier- und Blockwertung werden wie im Spiel für deine Stufe in Prozent umgerechnet; Krit- und Trefferwertung zählen auch für Zauber und Heilung. Verteidigung senkt die kritischen Treffer der Gegner, wie oft Gegner dich verfehlen, hängt von deiner Verteidigung und ihrer Stufe ab, und Trefferobergrenzen folgen Blizzards Text im Charakterfenster. Ausweichen zählt nicht mehr zu viel.
- Main spells come from the rotation of your target build, otherwise from the rotation selected in ezCombat, otherwise from your learned spells; physical abilities and spells with conditions do not count. With Shift the line names the spells and where they come from. Picking another rotation in ezCombat updates the rating at once.
- Hauptzauber kommen aus der Rotation deiner Zielverteilung, sonst aus der in ezCombat gewählten Rotation, sonst aus deinen gelernten Zaubern; körperliche Fähigkeiten und Zauber mit Bedingung zählen nicht. Mit Umschalt nennt die Zeile die Zauber und ihre Herkunft. Wählst du in ezCombat eine andere Rotation, zieht die Bewertung sofort nach.
- “Enchantment missing” takes the enchantable slots from the client tables – now also neck and items held in the off-hand – and the tooltip names who can do it: you or your alts, with the number of matching recipes.
- „Verzauberung fehlt“ nimmt die verzauberbaren Plätze aus den Client-Tabellen – jetzt auch Hals und Gehaltenes in der Schildhand –, und der Tooltip nennt, wer es kann: du oder deine Twinks, mit der Zahl der passenden Rezepte.
- Trinkets and rings: an item with only a use or proc effect counts as better than an empty slot, and with two filled slots ezGear compares against both and takes the larger gain. Armor in percent from talents and race and the bonus to physical damage count too.
- Schmuck und Ringe: Ein Teil nur mit Benutzen- oder Auslöse-Effekt zählt gegen einen leeren Platz als besser, und bei zwei belegten Plätzen vergleicht ezGear mit beiden und nimmt den größeren Gewinn. Rüstung in Prozent aus Talenten und Volk und der Bonus auf körperlichen Schaden zählen mit.
- Dual wielding comes from the client tables: off-hand weapons count for hunters and warriors from level 20. Survival hunters are rated as melee without ezTalent as well. When inspecting, ezGear leaves the item level to Simple Item Level if it is running.
- Beidhändigkeit kommt aus den Client-Tabellen: Schildhandwaffen zählen bei Jägern und Kriegern ab Stufe 20. Überleben-Jäger werden auch ohne ezTalent als Nahkämpfer bewertet. Beim Betrachten überlässt ezGear das Itemlevel Simple Item Level, wenn es läuft.
- Fixed base stats: crit from agility and intellect and dodge from agility counted in the wrong unit, strength counted ten times too much block value, and the first 20 points of stamina and intellect give 1 health or mana each. Alts use the new values from their next login.
- Behoben, Grundwerte: Krit aus Beweglichkeit und Intelligenz und Ausweichen aus Beweglichkeit zählten in der falschen Einheit, Stärke zählte zehnfach zu viel Blockwert, und die ersten 20 Punkte Ausdauer und Intelligenz geben je 1 Gesundheit bzw. Mana. Twinks nehmen die neuen Werte ab ihrem nächsten Anmelden.
- Fixed: losing an enchantment (for example on boots) now counts in the comparison.
- Behoben: Der Verlust einer Verzauberung (etwa an Stiefeln) zählt jetzt im Vergleich mit.

### ezQuest

- Leveling route with a new default order, “Shortest loop”: first all objectives as the shortest round trip, then the turn-ins collected per place. A turn-in comes earlier only for a reason – the place is on the way, a quest would turn gray, a time limit or a follow-up on the way – and the step tooltip names it. Hard quests (elite, group, dungeon, orange, red) follow as a second round. The other orders remain under “Order of the route”.
- Leveling-Route mit neuer Reihenfolge ab Werk, „Kürzester Rundweg“: erst alle Ziele als kürzester Rundweg, dann die Abgaben je Ort gesammelt. Früher kommt eine Abgabe nur mit Grund – der Ort liegt am Weg, eine Quest würde grau, ein Zeitlimit oder eine Folgequest am Weg –, und der Tooltip des Schritts nennt ihn. Schwere Quests (Elite, Gruppe, Dungeon, orange, rot) folgen als zweite Runde. Die übrigen Reihenfolgen bleiben unter „Reihenfolge der Route“.
- New setting “Collect turn-ins per place” (on by default): instead of returning to town between objectives, the route gathers the turn-ins at one place into one visit.
- Neue Einstellung „Abgaben je Ort sammeln“ (ab Werk an): Statt zwischen den Zielen in die Stadt zurückzukehren, fasst die Route die Abgaben eines Orts zu einem Besuch zusammen.
- The route stays current: with “Compute the route automatically” it recalculates a few seconds after you accept or turn in a quest or finish an objective. Steps of your zone come first, and a turn-in never comes before its objectives.
- Die Route bleibt aktuell: Mit „Route automatisch berechnen“ rechnet sie wenige Sekunden nach dem Annehmen, dem Abgeben oder einem erfüllten Ziel neu. Schritte deiner Zone kommen zuerst, und eine Abgabe steht nie vor ihren Zielen.
- New setting “Plan trainers along the way” (on by default): when your class trainer has new ranks, the route adds an optional stop with ranks, cost and detour. Vendor and trainer stops can be left out in the route menu.
- Neue Einstellung „Lehrer am Weg einplanen“ (ab Werk an): Hat dein Klassenlehrer neue Ränge, plant die Route einen optionalen Halt mit Rängen, Kosten und Umweg ein. Händler- und Lehrerhalte lassen sich im Menü der Route auslassen.
- New setting “Plan dungeon quests” (off by default): objectives inside a dungeon become one stop at its entrance for all quests of that instance.
- Neue Einstellung „Dungeon-Quests einplanen“ (ab Werk aus): Ziele im Dungeon werden für alle Quests derselben Instanz ein Halt am Eingang.
- New setting “Share dungeon quests automatically when entering” (off by default): entering an instance with your group, ezQuest shares your shareable quests of that instance one by one, once per group, never in combat and not when another addon shares quests.
- Neue Einstellung „Dungeon-Quests beim Betreten automatisch teilen“ (ab Werk aus): Betrittst du mit deiner Gruppe eine Instanz, teilt ezQuest deine teilbaren Quests dieser Instanz nacheinander, einmal je Gruppe, nie im Kampf und nicht, wenn ein anderes Addon Quests teilt.
- Experience per level now comes from the game's own table, so the level after turn-in on the experience bar and the level along the route are exact.
- Die Erfahrung je Stufe kommt jetzt aus der Tabelle des Spiels, damit stimmen die Stufe nach der Abgabe auf der Erfahrungsleiste und die Stufe entlang der Route.
- The quest level “[12]” also appears in the quest window itself (details, progress, reward).
- Die Queststufe „[12]“ steht jetzt auch im Questfenster selbst (Details, Fortschritt, Belohnung).
- Turn-ins outside your zone come from the game, also without Questie. Timed quests use the remaining time from the game, and failed ones drop out.
- Abgaben außerhalb deiner Zone kommen laut Spiel, auch ohne Questie. Zeitquests nehmen die Restzeit laut Spiel, gescheiterte fallen heraus.
- The route menu has a “Navigation” checkbox – the same switch as ezMap's “Turn on navigation”.
- Das Menü der Route hat einen Haken „Zielverfolgung“ – derselbe Schalter wie ezMaps „Zielverfolgung einschalten“.
- Fixed: the leveling route kept returning to town to turn in quests one by one between objectives, and could change zones back and forth.
- Behoben: Die Leveling-Route kehrte zwischen den Zielen immer wieder in die Stadt zurück, um Quests einzeln abzugeben, und konnte zwischen Zonen hin und her wechseln.

### ezMap

- New setting “Queue eye round on the ring” (off by default): Blizzard's eye for queues and the group finder sits on the minimap ring, as big as the magnifier – only while the eye is in Blizzard's default place; in Edit Mode it returns to Blizzard's place and size.
- Neue Einstellung „Auge der Warteschlange rund auf dem Ring“ (ab Werk aus): Blizzards Auge für Warteschlangen und Gruppensuche sitzt auf dem Ring der Minikarte, so groß wie die Lupe – nur, solange das Auge an Blizzards Standardplatz steht; im Bearbeitungsmodus kehrt es an Blizzards Platz und Größe zurück.
- Ring buttons: the magnifier and calendar of the compact minimap and the queue eye can be dragged along the ring out of combat; the same positions are sliders under “Fine tuning”, with a reset button.
- Ring-Symbole: Lupe und Kalender der kompakten Minikarte und das Auge lassen sich außerhalb des Kampfes am Ring entlang ziehen; dieselben Lagen stehen als Schieber unter „Feinheiten“, dazu ein Knopf zum Zurücksetzen.
- Navigation: a “Navigation” checkbox in ezMap's world map button is the same as “Turn on navigation” (off by default); turning it on points the arrow at a waypoint that is already set. If you set a waypoint (for example with `/way`) while it is off, ezMap says once per session why no arrow appears.
- Zielverfolgung: Ein Haken „Zielverfolgung“ im ezMap-Knopf der Weltkarte ist derselbe Schalter wie „Zielverfolgung einschalten“ (ab Werk aus); Einschalten setzt gleich den Pfeil zu einer schon stehenden Markierung. Setzt du eine Markierung (etwa mit `/way`), während er aus ist, sagt ezMap einmal je Sitzung, warum kein Pfeil kommt.
- The settings have a new page “Map: what to show” with the whole tree of map symbols.
- Die Einstellungen haben eine neue Seite „Karte: was zeigen“ mit dem ganzen Baum der Kartensymbole.
- Flight points on the world map: if one of your alts has not discovered a point, the tooltip says “Not discovered yet by: …”. “You know all n” counts only points a flight path leads to.
- Flugpunkte auf der Weltkarte: Kennt ein Twink einen Punkt nicht, nennt der Tooltip „Noch nicht entdeckt von: …“. „Du kennst alle n“ zählt nur Punkte, zu denen eine Strecke führt.
- The route arrow on the minimap follows the shape of the square minimap up to its corners.
- Der Pfeil der Route auf der Minikarte folgt der Form der eckigen Minikarte bis in die Ecken.
- Gathering route: if you follow it, you keep following after a filter change and after “Compute route again”. The “Gathering spots” section also lists “From contributions of other players”.
- Sammel-Route: Folgst du ihr, folgst du auch nach einem Filterwechsel und nach „Route neu berechnen“ weiter. Der Abschnitt „Sammel-Fundorte“ führt auch „Aus Beiträgen anderer Spieler“.
- Fixed: the tooltip of your own fishing spots failed to name the area and caused an error.
- Behoben: Der Tooltip eigener Angelplätze nannte das Gebiet nicht und löste einen Fehler aus.
- Fixed: if Blizzard blocked tracking for ezCore, ezMap kept turning search spells on again after every login, zone change or resurrection; now it stops and says so once.
- Behoben: Blockierte Blizzard das Aufspüren für ezCore, schaltete ezMap Such-Zauber nach jedem Einloggen, Zonenwechsel oder Wiederbeleben erneut ein; jetzt hört es auf und sagt das einmal.

### ezMacro

- Ten new race templates: Human “Will to Survive”, Night Elf “Elune's Light” with both trinkets, Gnome “Eureka!” with both trinkets for warriors, rogues, priests, mages and warlocks, Orc “Shatter Curse”, Tauren “Cultivation” and Troll “Regeneration”.
- Zehn neue Volks-Vorlagen: Mensch „Überlebenswille“, Nachtelf „Elunes Licht“ mit beiden Schmuckstücken, Gnom „Heureka!“ mit beiden Schmuckstücken für Krieger, Schurken, Priester, Magier und Hexenmeister, Orc „Fluch brechen“, Tauren „Grüner Daumen“ und Troll „Regeneration“.
- Five new class templates for WoW Forever spells: Hunter “Enchanted Flare” (at the cursor) and “Aspect Swap” (Hawk, with Shift Viper), Priest “SW: Death (MO)”, Rogue “Redirect (F)” and Shaman “Totemic Call”.
- Fünf neue Klassen-Vorlagen für Zauber von WoW Forever: Jäger „Zauberflamme“ (am Mauszeiger) und „Aspekt-Wechsel“ (Falke, mit Umschalt Viper), Priester „SW: Tod (MO)“, Schurke „Umleiten (F)“ und Schamane „Totemischer Ruf“.
- Hunter “Feign Trap” is now “Traps” and lays the trap directly, also in combat – Freezing Trap, with Shift Immolation, Ctrl Frost, Alt Explosive Trap; a macro you already added is renamed after asking. “Seal & Judge” keeps the seal up and casts Judgement on cooldown.
- „Tot-Falle“ heißt jetzt „Fallen“ und legt die Falle direkt, auch im Kampf – Eiskältefalle, mit Umschalt Feuerbrandfalle, Strg Frostfalle, Alt Sprengfalle; ein schon übernommenes Makro wird nach Rückfrage umbenannt. „Siegel & Urteil“ hält das Siegel und wirkt Richturteil nach Abklingzeit.
- Fear Ward is a priest template for every race, and Slow Fall in the mage template is cast on yourself.
- Furchtzauberschutz ist eine Priester-Vorlage für jedes Volk, und Langsamer Fall in der Magier-Vorlage wirkt auf dich.
- “Bar profiles” has a new button “Restore”: it puts back the action bars as they were before the last bar profile, ezBars layout or ezCombat rotation was placed – it asks first and works only out of combat.
- „Leisten-Profile“ hat einen neuen Knopf „Wiederherstellen“: Er legt die Aktionsleisten so zurück, wie sie vor dem letzten Leisten-Profil, ezBars-Layout oder Ablegen einer ezCombat-Rotation waren – mit Rückfrage und nur außerhalb des Kampfes.
- One-click macros for ezBars' bar 5: food, drink, healing potion, bandage, hearthstone, mount and your class's goods (for example conjured water, healthstone, poisons or weapon imbues), kept up to date. A macro of your own with the same name is never touched.
- Ein-Klick-Makros für ezBars' Leiste 5: Essen, Trinken, Heiltrank, Verband, Ruhestein, Reittier und die Güter deiner Klasse (etwa herbeigezaubertes Wasser, Gesundheitsstein, Gifte oder Waffenzauber), stets aktuell. Ein eigenes Makro gleichen Namens bleibt unberührt.
- Condition builder: under “State” also the counterparts of stealth and channeling, pet and no pet, plus a submenu “Stance/Form” with the slots of your stance bar.
- Bedingungs-Baukasten: Unter „Zustand“ auch die Gegenstücke zu Schleichen und Kanalisieren, Begleiter und kein Begleiter, dazu ein Untermenü „Haltung/Gestalt“ mit den Plätzen deiner Haltungsleiste.
- Templates and sequences: a template counts as usable only once you know its main spell, and `/castsequence` takes only learned steps, so the totem sequence grows with your totems. Sequences that grow with your level are added as character macros under “Automatic”.
- Vorlagen und Folgen: Eine Vorlage gilt erst als nutzbar, wenn du ihren Hauptzauber kennst, und `/castsequence` übernimmt nur gelernte Schritte, so wächst die Totem-Reihe mit deinen Totems. Folgen, die mit der Stufe wachsen, landen bei „Automatisch“ als Charakter-Makro.
- Emotes: “Group: Hello”, “Group: Thanks”, “Group: Bye” and “Group: OOM” use the right channel (instance group, raid or party) instead of a fixed `/p`; older copies show “Update”. New voice emotes “Incoming!”, “Flee!” and “Open Fire!”. The setting “Spit with a target: animation + text” is gone, because spitting has no animation in the client.
- Emotes: „Gruppe: Hallo“, „Gruppe: Danke“, „Gruppe: Tschüss“ und „Gruppe: Mana“ nehmen den passenden Kanal (Instanzgruppe, Raid oder Gruppe) statt fest `/p`; ältere Kopien zeigen „Aktualisieren“. Neue Ruf-Emotes mit Stimme „Achtung, Feinde!“, „Flieht!“ und „Feuer frei!“. Die Einstellung „Spucken mit Ziel: Animation + Text“ entfällt, weil Spucken im Client keine Animation hat.
- The open-and-disenchant key disenchants only out of combat and skips items of which you wear an identical copy.
- Die Taste für Öffnen und Entzaubern entzaubert nur außerhalb des Kampfes und lässt Gegenstände aus, von denen du ein gleiches Exemplar trägst.
- Fixed: “Update ranks” could overwrite the wrong one of two macros with the same name, and could make a macro longer than 255 characters – such macros now stay as they are, gray with the reason.
- Behoben: „Ränge aktualisieren“ konnte bei zwei gleichnamigen Makros das falsche überschreiben und ein Makro länger als 255 Zeichen machen – solche Makros bleiben jetzt, wie sie sind, grau mit Grund.
- Fixed: the search in the macro browser finds entries with umlauts, whether typed with capitals or as “oe”.
- Behoben: Die Suche im Makro-Browser findet Einträge mit Umlauten, auch großgeschrieben oder als „oe“.

### ezCraft

- The “Disenchant” tab adapts to the open profession: Mining “Smelt”, Tailoring “Process cloth”, Leatherworking “Process leather”, Blacksmithing “Grind stones”, otherwise “Process”. It lists the raw materials in your bags that the profession turns into its first product, with how often you can craft or why not; “Process next” takes the top ready row. New setting “Tab adapts to the profession” (on by default).
- Der Reiter „Entzaubern“ passt sich dem offenen Beruf an: Bergbau „Verhütten“, Schneiderei „Stoff verarbeiten“, Lederverarbeitung „Leder verarbeiten“, Schmiedekunst „Steine schleifen“, sonst „Verarbeiten“. Er zeigt die Rohstoffe deiner Tasche, die der Beruf zum ersten Produkt verarbeitet, mit Anzahl oder Grund; „Nächstes verarbeiten“ nimmt die oberste bereite Zeile. Neue Einstellung „Reiter passt sich dem Beruf an“ (ab Werk an).
- Below it, the section “Process further” (own setting, on by default) lists the next steps (bronze, steel, heavier leather, transmutes) and conversions into other trade goods (stone into blasting powder, fish into oil, herbs into dye) – so Engineering and First Aid get the tab too. Further processing happens only by clicking a row.
- Darunter nennt der Abschnitt „Weiterverarbeiten“ (eigene Einstellung, ab Werk an) die Folgestufen (Bronze, Stahl, schwereres Leder, Umwandlungen) und Umwandlungen in andere Handwerkswaren (Stein zu Sprengpulver, Fisch zu Öl, Kraut zu Farbe) – damit bekommen auch Ingenieurskunst und Erste Hilfe den Reiter. Weiterverarbeitet wird nur per Klick auf die Zeile.
- Material costs use vendor prices: ingredients a vendor sells for gold count at the lower of vendor and auction price, and the cost line names the source.
- Materialkosten mit Händlerpreisen: Zutaten, die ein Händler gegen Gold verkauft, zählen mit dem kleineren von Händler- und Auktionspreis, und die Kostenzeile nennt die Quelle.
- “What comes when”: recipes you have never seen are sorted by their skill level from the client tables. Recipes that need a reputation or PvP rank you lack are under “Still to come” instead of “Learnable now”, with the requirement.
- „Was kommt wann“: Rezepte, die du nie gesehen hast, stehen nach ihrer Lernstufe laut Client-Tabellen. Rezepte, die Ruf oder einen PvP-Rang verlangen, die dir fehlen, stehen unter „Kommt noch“ statt „Jetzt lernbar“, mit der Bedingung.
- Disenchanting compares more fairly: against the vendor the disenchant value counts after the auction house cut, a bound item is compared only with the vendor price, and an item with a suffix (“of the Bear”) counts with its own auction price. What the client lists as not disenchantable gets no value and no question.
- Entzaubern vergleicht gerechter: Gegen den Händler zählt der Entzauber-Wert nach Auktionsgebühr, ein gebundenes Teil wird nur mit dem Händlerpreis verglichen, und ein Teil mit Abwandlung („des Bären“) zählt mit seinem eigenen Auktionspreis. Was der Client als nicht entzauberbar führt, bekommt keinen Wert und keine Nachfrage.
- Recipes whose amount varies (some Engineering explosives) show “n–m” and count with the average.
- Rezepte mit schwankender Menge (einige Sprengstoffe der Ingenieurskunst) zeigen „n–m“ und rechnen mit dem Mittel.
- If SkillUp Forever or ForeverArtisan is running, ezCraft leaves out its own chance number in the recipe list and refers to that addon.
- Läuft SkillUp Forever oder ForeverArtisan, lässt ezCraft seine Prozentzahl in der Rezeptliste weg und verweist auf das Addon.
- “Send materials to alts” leaves items that cannot be mailed (bound, quest item, conjured, limited duration) in your bags and names them once with the reason.
- „Material an Twinks schicken“ lässt Gegenstände, die sich nicht verschicken lassen (gebunden, Questgegenstand, herbeigezaubert, begrenzte Dauer), in der Tasche und nennt sie einmal mit Grund.
- Fixed: “Disenchant” in the question after looting and the disenchant rows in the side panel often needed two clicks or did nothing. Now the first click disenchants, and if another window lies over the question, the chat says why nothing happens.
- Behoben: „Entzaubern“ in der Nachfrage nach dem Plündern und die Entzauber-Zeilen im Seitenteil brauchten oft zwei Klicks oder taten nichts. Jetzt entzaubert der erste Klick, und liegt ein anderes Fenster über der Nachfrage, sagt der Chat, warum nichts geschieht.

### ezAuction

- “Auction” line in item tooltips: the main figure is now the lowest price you last saw, with its own age; the market value is on Shift. Without a scanned lowest price, a gray line says the figure is the market value. For a variant (“… of the Bear”) ezAuction shows that variant's own price or says it has none. Bound copies no longer get the line.
- Tooltip-Zeile „Auktion“: Die Hauptzahl ist jetzt der zuletzt gesehene Tiefstpreis mit seinem eigenen Alter; der Marktwert steht mit Umschalt da. Ohne erfassten Tiefstpreis sagt eine graue Zeile, dass die Zahl der Marktwert ist. Bei einer Abwandlung („… des Bären“) nennt ezAuction deren eigenen Preis oder sagt, dass keiner erfasst ist. Gebundene Exemplare bekommen die Zeile nicht mehr.
- New setting “Tick what you already know” (on by default): in Blizzard's result list, recipes and learnable items you already know, and mounts, pets and toys you already have, get a check mark, and the row's tooltip names the reason. Nothing is hidden.
- Neue Einstellung „Schon Bekanntes abhaken“ (ab Werk an): In Blizzards Ergebnisliste tragen Rezepte und lernbare Gegenstände, die du schon kennst, sowie Reittiere, Haustiere und Spielzeuge, die du schon hast, ein Häkchen, und der Tooltip der Zeile nennt den Grund. Ausgeblendet wird nichts.
- Variants in the “Sell” tab: each variant gets its own row in the bag list with its own count, and prices, the price rule and “Last” use that exact variant.
- Abwandlungen im Reiter „Verkaufen“: Jede Abwandlung hat ihre eigene Zeile in der Taschenliste mit eigener Stückzahl, und Preise, Preisregel und „Zuletzt“ nehmen genau diese Abwandlung.
- New setting “Your alts' auctions count as your own” (on by default), following Blizzard's own rule: a cheaper alt no longer marks your auction as “undercut”, the price rule does not undercut your alt, and buying never picks your alt's auction.
- Neue Einstellung „Auktionen deiner Twinks gelten als eigene“ (ab Werk an), nach Blizzards eigener Regel: Ein billigerer Twink markiert deine Auktion nicht mehr als „unterboten“, die Preisregel unterbietet deinen Twink nicht, und beim Kaufen wählt ezAuction nie die Auktion eines Twinks.
- Posting: if the game cannot work out the deposit, a red line under “Create Auction” says what helps (for example “Choose a duration.”). The duration you chose yourself comes back after ezAuction's suggestion.
- Einstellen: Kann das Spiel die Anzahlung nicht berechnen, sagt eine rote Zeile unter „Auktion erstellen“, was hilft (etwa „Dauer wählen.“). Die Dauer, die du selbst gewählt hast, kommt nach ezAuctions Vorschlag zurück.
- The sell recommendation weighs the deposit you can lose against the expected gain and names loss, deposit, sell rate and gain.
- Die Verkaufsempfehlung stellt die Anzahlung, die du verlieren kannst, gegen den erwartbaren Gewinn und nennt Verlust, Anzahlung, Quote und Gewinn.
- At a separately kept neutral auction house, `/eza status` and the tooltip of “Remember last price, duration and quantity” name the house they mean.
- Am getrennt geführten neutralen Auktionshaus nennen `/eza status` und der Tooltip von „Letzten Preis, Dauer und Menge merken“ das Haus, das sie meinen.
- The “+ Missing books” button is gone: library books are bound on pickup and cannot be bought. A list created with it stays as an ordinary shopping list.
- Der Knopf „+ Fehlende Bücher“ entfällt: Bibliotheksbücher sind beim Aufheben gebunden und lassen sich nicht kaufen. Eine damit angelegte Liste bleibt als gewöhnliche Einkaufsliste stehen.
- Safer in combat: ezAuction switches Blizzard's result and category lists only out of combat (otherwise a chat hint names Blizzard's button). If Blizzard blocks an action of ezAuction, buying only suggests until `/reload`.
- Sicherer im Kampf: Blizzards Ergebnis- und Kategorienliste schaltet ezAuction nur außerhalb des Kampfes um (sonst nennt ein Hinweis im Chat Blizzards Knopf). Blockiert Blizzard eine Aktion von ezAuction, schlägt der Kaufbereich bis `/reload` nur noch vor.
- Fixed: an entry switched off in combat (“Bargains”, “Watched”, shopping lists) stayed visible and clickable until the next rebuild.
- Behoben: Ein im Kampf abgeschalteter Eintrag („Schnäppchen“, „Beobachtet“, Einkaufslisten) blieb bis zum nächsten Neuaufbau sichtbar und klickbar.

### ezBag

- “Junk” for random suffixes: marking an item with a random suffix (such as “… of the Bear”) as junk applies only to that version. Earlier marks keep applying to every version – pick “Automatic” first, then “Junk” to limit one.
- „Plunder“ bei Zufallssuffix: Ein Teil mit Zufallssuffix (etwa „… des Bären“) als Plunder zu markieren gilt nur für diese Fassung. Frühere Markierungen gelten weiter für jede Fassung – erst „Automatisch“ wählen, dann „Plunder“ beschränkt sie.
- “Make space” and “Bags full” never suggest reagents and tools of spells you know, tools your professions need (also a Gnomish Army Knife), items with a target amount in ezMerchant's “Restock”, or the ammunition your ranged weapon fires.
- „Platz schaffen“ und „Tasche voll“ schlagen nie mehr Reagenzien und Werkzeuge deiner gelernten Zauber vor, keine Werkzeuge, die deine Berufe brauchen (auch kein Gnomisches Armeemesser), nichts mit einer Sollmenge in ezMerchants „Vorrat auffüllen“ und keine Munition, die deine Fernkampfwaffe verschießt.
- The “Reagents” group now includes class reagents such as soul shards, arcane powder, runes and symbols.
- Die Gruppe „Reagenzien“ nimmt jetzt Klassen-Reagenzien wie Seelensplitter, Arkanes Pulver, Runen und Symbole auf.
- Bank with pages: when Blizzard's bank does not show everything at once, a “Page x/y” hint follows the free slots; a click opens the ezBag window with the whole bank.
- Bank mit Seiten: Zeigt Blizzards Bank nicht alles auf einmal, steht hinter den freien Plätzen der Hinweis „Seite x/y“; ein Klick öffnet das ezBag-Fenster mit der ganzen Bank.
- New settings “Open bag at the guild bank” and “Open reagent bag with the bag” (both on by default, as before). While ezCore's “Open bags yourself only” applies, these and “Open bag when trading” are gray with the reason; your saved values stay.
- Neue Einstellungen „Tasche an der Gildenbank öffnen“ und „Reagenzientasche mit der Tasche öffnen“ (beide ab Werk an, wie gehabt). Solange ezCores „Taschen nur selbst öffnen“ greift, sind sie und „Tasche beim Handeln öffnen“ grau mit Grund; gespeicherte Werte bleiben.
- “Select” » “Sell (n)” never sells what carries the “never sell” lock, counts exactly the stacks it sells and names in gray what stays.
- „Auswählen“ » „Verkaufen (n)“ verkauft nie, was das Schloss „nie verkaufen“ trägt, zählt genau die Stapel, die es verkauft, und nennt in Grau, was liegen bleibt.
- Group titles explain free space: the tooltip names “Start on a new row” and how many slots it leaves free. A group that fits in one row but would wrap right before such a group now moves whole into the next row.
- Gruppentitel erklären freien Platz: Der Tooltip nennt „In neuer Reihe beginnen“ und wie viele Plätze dadurch frei bleiben. Eine Gruppe, die in eine Reihe passt, aber direkt vor so einer Gruppe umbräche, rückt jetzt ganz in die nächste Reihe.
- Guild bank: “Switch tab” now makes Blizzard's tab button glow and asks you to click it, instead of clicking it for you.
- Gildenbank: „Fach wechseln“ lässt jetzt Blizzards Reiterknopf leuchten und bittet dich, ihn zu klicken, statt ihn selbst zu klicken.
- “Expansion” appears in sorting and subdividing only when your items come from at least two expansions. With the gamepad interface, ezBag keeps Blizzard's grid and says why.
- „Erweiterung“ steht beim Sortieren und Unterteilen nur, wenn deine Gegenstände aus mindestens zwei Erweiterungen stammen. Mit der Gamepad-Oberfläche lässt ezBag Blizzards Raster und sagt, warum.
- The ezBag window docks correctly next to a bag Blizzard has scaled down. In combat ezBag no longer moves locked Blizzard windows; it catches up afterwards.
- Das ezBag-Fenster dockt richtig neben einer von Blizzard verkleinerten Tasche an. Im Kampf bewegt ezBag keine gesperrten Blizzard-Fenster mehr, es holt das danach nach.
- Fixed: opening one of several merged stacks (such as clams) with a right-click made the others vanish for a few seconds.
- Behoben: Öffnete ein Rechtsklick einen von mehreren zusammengefassten Stapeln (etwa Muscheln), verschwanden die übrigen für einige Sekunden.
- Fixed: the split click no longer closes Blizzard's amount window while a key with a binding (such as “Move Forward”) is still held – your character could keep walking. Enter, Esc and the bag keys no longer block ezBag's amount field afterwards.
- Behoben: Der Teilen-Klick schließt Blizzards Anzahl-Fenster nicht mehr, solange noch eine Taste mit Belegung (etwa „Vorwärts laufen“) gedrückt ist – die Figur konnte sonst weiterlaufen. Enter, Esc und die Taschentasten halten ezBags Anzahl-Feld danach nicht mehr auf.

### ezMerchant

- New setting “Mark items for shopping lists and recipes” (on by default): wares one of your shopping lists needs carry the shopping list mark as in ezBag, and ingredients of recipes you know carry a scroll mark.
- Neue Einstellung „Waren für Einkaufslisten und Rezepte markieren“ (ab Werk an): Waren, die eine deiner Einkaufslisten braucht, tragen die Einkaufslisten-Marke wie in ezBag, und Zutaten deiner gelernten Rezepte eine Schriftrolle.
- New setting “Suggest target amounts” (on by default): “Set target amount” lists first what you need – reagents of your spells, ammunition for your ranged weapon, shopping list wares and recipe ingredients – each with reason and source. Nothing is bought until you confirm the amount.
- Neue Einstellung „Sollmengen vorschlagen“ (ab Werk an): „Sollmenge festlegen“ nennt zuerst, was du brauchst – Reagenzien deiner Zauber, Munition für deine Fernkampfwaffe, Waren deiner Einkaufslisten und Zutaten deiner Rezepte –, je mit Grund und Quelle. Gekauft wird erst, wenn du die Menge bestätigst.
- Deleting a shopping list asks whether the target amounts you took from it should go too; until you answer, “Restock” does not buy them.
- Beim Löschen einer Einkaufsliste fragt ezMerchant, ob die daraus übernommenen Sollmengen mitgehen; bis zur Antwort kauft „Vorrat auffüllen“ sie nicht.
- Pet trainer: costs show as training points (“8 TP”) with the pet level, also in “What comes when” and `/ezh status` with your free points.
- Tierausbilder: Kosten stehen als Trainingspunkte („8 TP“) mit der Stufe des Begleiters da, auch in „Was kommt wann“ und in `/ezh status` samt freien Punkten.
- At the vendor, junk is sold first, then ezMerchant repairs, then it restocks. The “Restock” button makes room for Blizzard's “Sell junk” button.
- Beim Händler wird zuerst Plunder verkauft, dann repariert, dann aufgefüllt. Der Knopf „Vorrat auffüllen“ macht Blizzards Knopf „Plunder verkaufen“ Platz.
- Reputation: the vendor tooltip no longer counts recipes and collectibles you lack the reputation for as new; it shows them in gray as “Needs more reputation: …”.
- Ruf: Der Händler-Tooltip zählt Rezepte und Sammelstücke, für die dir der Ruf fehlt, nicht mehr als neu, sondern grau als „Erst mit mehr Ruf: …“.
- “Buy several”: “bought” appears only once the game has answered for every part, and “inventory full” or “not enough money” stops it with “n of m”.
- „Mehrere kaufen“: „gekauft“ steht erst da, wenn das Spiel für jeden Teil geantwortet hat, und „Inventar voll“ oder „zu wenig Geld“ hält den Kauf mit „n von m“ an.
- The filter “Upgrades only (ezGear)” follows ezGear's arrows and hides items far above your level.
- Der Filter „Nur Verbesserungen (ezGear)“ folgt ezGears Pfeilen und blendet Teile weit über deiner Stufe aus.
- Fixed: with exactly enough money for one bundle, “Buy several” said you could buy nothing, and the high-price confirmation could be skipped right at its limit.
- Behoben: Mit genau genug Geld für ein Bündel sagte „Mehrere kaufen“, du könntest nichts kaufen, und die Rückfrage bei hohem Preis konnte genau an ihrer Grenze ausbleiben.

### ezMail

- Gold from possible strangers: “Collect on opening” only takes gold without a click from the auction house, your own characters and senders marked “trusted”. “Open All” tries a possible stranger's gold once and still takes the items; if the gold does not arrive, it stays in the letter and the chat says so. History and summary count only gold that really arrived.
- Gold möglicher Fremder: „Beim Öffnen einsammeln“ nimmt Gold ohne Klick nur vom Auktionshaus, von eigenen Charakteren und von Absendern mit der Regel „vertraut“. „Alle öffnen“ versucht das Gold eines möglichen Fremden einmal und nimmt die Gegenstände trotzdem; kommt das Gold nicht an, bleibt es im Brief, und der Chat sagt das. Verlauf und Zusammenfassung zählen nur Gold, das wirklich ankam.
- Quick attach offers only what can be mailed – no conjured food and water, nothing with a limited lifetime. Unbound quest items have their own “Quest” tab.
- Schnellanhängen bietet nur an, was sich verschicken lässt – kein herbeigezaubertes Essen und Wasser, nichts mit begrenzter Lebensdauer. Ungebundene Questgegenstände haben einen eigenen Reiter „Quest“.
- Currency attached to a letter no longer counts as an item: no price in the attachment value and no bag slot needed to take it.
- Währung als Anhang zählt nicht mehr als Gegenstand: kein Preis im Wert der Anhänge und kein Taschenplatz zum Nehmen.
- A filtered “Open All” waits for more letters as long as the game says; with 100 letters shown it explains that Blizzard only loads more once there are fewer.
- Ein gefiltertes „Alle öffnen“ wartet auf nachgeladene Briefe so lange, wie das Spiel nennt; bei 100 gezeigten Briefen erklärt es, dass Blizzard erst bei weniger Briefen nachlädt.
- “Block trades at the mailbox” always switches back – however the mailbox closes, and on logout or `/reload` at the mailbox.
- „Handel am Briefkasten blockieren“ stellt immer zurück – wie auch immer der Briefkasten zugeht, und beim Ausloggen oder `/reload` am Briefkasten.
- “Warn from (days)” goes from 1 to 30 days everywhere.
- „Warnen ab (Tage)“ reicht überall von 1 bis 30 Tagen.
- Sending gold: tooltips say that Blizzard only asks before sending to recipients it considers possible strangers, and an unclear result now reads “outcome unclear – check your gold before you send again”.
- Gold verschicken: Tooltips sagen, dass Blizzard nur bei Empfängern nachfragt, die es als möglicherweise fremd einstuft, und ein unklarer Ausgang lautet jetzt „Ausgang unklar – prüfe dein Gold, bevor du noch einmal überweist“.

### ezChat

- Chat lock: during a boss fight, Mythic+, a PvP match, a dungeon or a raid, Blizzard does not pass chat to addons. The options that cannot work then – alerts, replies, highlighting and “Mute” – are gray with the reason, but only during the lock; `/ezchat status` says whether it applies.
- Chat-Sperre: In Bosskampf, Mythisch+, PvP-Match, Dungeon und Schlachtzug reicht Blizzard den Chat nicht an Addons weiter. Was dann nicht wirken kann – Alarme, Antworten, Hervorheben und „Stumm“ –, ist grau mit Grund, aber nur während der Sperre; `/ezchat status` sagt, ob sie gilt.
- Locked whispers are no longer missed: while the conversation view covers Blizzard's chat window, the “Conversations” tab shows “n locked” and glows, and the chat button shows the count. Sending during the lock points you to Blizzard's chat line (Enter, then `/w Name`).
- Gesperrtes Flüstern geht nicht mehr unter: Verdeckt die Gesprächsansicht Blizzards Chatfenster, zeigt der Reiter „Gespräche“ „n gesperrt“ und leuchtet, und der Chat-Knopf trägt die Zahl. Beim Senden in der Sperre verweist ezChat auf Blizzards Chatzeile (Enter, dann `/w Name`).
- Censored whispers: once you reveal one in Blizzard's chat, ezChat fills in its text. Censored whispers from earlier logins show a gray note instead of a dead link.
- Zensiertes Flüstern: Sobald du eine solche Nachricht in Blizzards Chat aufdeckst, trägt ezChat ihren Text ein. Zensiertes Flüstern aus früheren Anmeldungen zeigt einen grauen Vermerk statt eines toten Links.
- Clicking a player link in ezChat's history opens ezChat's own conversation; clicking your own name no longer opens a conversation with yourself.
- Ein Klick auf einen Spieler-Link im Verlauf von ezChat öffnet ezChats eigenes Gespräch; ein Klick auf den eigenen Namen legt kein Gespräch mit dir selbst mehr an.
- Conversations with their own settings (mute, alert, own retention) do not count toward the limit of 50 and are never pruned.
- Gespräche mit eigenen Einstellungen (Stumm, Alarm, eigene Aufbewahrung) zählen nicht zur Obergrenze von 50 und werden nie gelöscht.
- The situation “Instance” now names dungeon, raid and battleground in its names, tooltips and default auto-reply; your own reply texts stay untouched.
- Die Lage „Instanz“ nennt jetzt Dungeon, Schlachtzug und Schlachtfeld in Namen, Tooltips und der Vorgabe der automatischen Antwort; eigene Antworttexte bleiben unberührt.
- The input field of the conversation window takes as much text as Blizzard's chat input. Copying, fading and arrow keys follow another chat addon at once when it is turned on or off.
- Das Eingabefeld des Gesprächsfensters nimmt so viel Text wie Blizzards Chat-Eingabe. Kopieren, Verblassen und Pfeiltasten folgen einem anderen Chat-Addon sofort, wenn es an- oder ausgeht.
- Fixed: two-person communities were read during the chat lock; ezChat now waits and catches up once the lock ends.
- Behoben: Zweier-Communities wurden während der Chat-Sperre gelesen; ezChat wartet jetzt und holt nach dem Ende der Sperre nach.

### ezSocial

- “Decline invites from strangers” lets through players you whispered in the last 15 minutes, and everyone while you are listed in the Group Finder. Strangers are recognized by their character, so a stranger with a friend's first name is declined.
- „Einladungen von Fremden ablehnen“ lässt Spieler durch, die du in den letzten 15 Minuten angeschrieben hast, und alle, solange du in der Gruppensuche eingetragen bist. Fremde erkennt ezSocial am Charakter, ein Fremder mit dem Vornamen eines Freundes wird also abgelehnt.
- “Agree to all” no longer turns on “Decline duels from strangers” and “Decline invites from strangers”. If both were on, the update turns them off once and says so in chat; turn them on by hand if you want them.
- „Allem zustimmen“ schaltet „Duelle von Fremden ablehnen“ und „Einladungen von Fremden ablehnen“ nicht mehr ein. Waren beide an, schaltet das Update sie einmal aus und sagt das im Chat; wer sie möchte, schaltet sie von Hand ein.
- “Decline duels from strangers” also declines a duel to the death.
- „Duelle von Fremden ablehnen“ lehnt auch ein Duell auf Leben und Tod ab.
- “Accept summons” accepts only when Blizzard's own “Accept” would – for example, on a flight path it tries again every second. A summons from the starting area is never accepted automatically; ezSocial only gives a hint.
- „Beschwörung annehmen“ nimmt nur an, wenn Blizzards eigenes „Annehmen“ es dürfte – auf dem Flugweg etwa versucht es jede Sekunde neu. Eine Beschwörung aus dem Startgebiet nimmt ezSocial nie selbst an, es gibt nur einen Hinweis.
- Ready timer during the chat lock: if Blizzard does not pass the time left, the bar stays full and gray with “Time left locked (chat lock)” instead of missing silently.
- Bereitschafts-Timer während der Chat-Sperre: Gibt Blizzard die Restzeit nicht heraus, steht die Leiste voll und grau mit „Restzeit gesperrt (Chat-Sperre)“ da, statt still zu fehlen.
- “Invite to guild” no longer appears for players already in another guild. Declining an invite with roles also closes Blizzard's role window.
- „In Gilde einladen“ fehlt bei Spielern, die schon in einer anderen Gilde sind. Das Ablehnen einer Einladung mit Rollen schließt auch Blizzards Rollenfenster.
- With level sync, “Browse”, “From chat” and “new for your level” use your effective level.
- Bei Stufensynchronisierung rechnen „Durchsuchen“, „Aus dem Chat“ und „neu für deine Stufe“ mit deiner wirksamen Stufe.
- Fixed: opening the Group Finder during a boss fight, Mythic+ or a PvP match caused errors; locked entries now simply show Blizzard's own listing.
- Behoben: Das Öffnen der Gruppensuche während Bosskampf, Mythisch+ oder PvP-Match löste Fehler aus; gesperrte Einträge zeigen jetzt einfach Blizzards eigenen Eintrag.

### ezLoot

- Clams now show their contents in the tooltip.
- Muscheln zeigen jetzt ihren Inhalt im Tooltip.
- “Faster looting” under the master looter rule leaves every item at or above the loot threshold for Blizzard's distribution menu; gold and currency are looted at once, and if the rule cannot be read, items stay.
- „Schneller plündern“ lässt bei der Regel „Plündermeister“ jeden Gegenstand ab der Schwelle für Blizzards Verteil-Menü liegen; Geld und Währung kommen sofort, und lässt sich die Regel nicht lesen, bleiben die Gegenstände liegen.
- `/ezl status` names possible loot from other players' contributions.
- `/ezl status` nennt mögliche Beute aus Beiträgen anderer Spieler.
- Fixed: `/ezl status` repeated “Possible loot:” twice in one line.
- Behoben: `/ezl status` wiederholte „Mögliche Beute:“ zweimal in einer Zeile.

### ezPanel

- New block “PvP rank” (off by default): “Rank n – title” and the rank points on the bar; the tooltip shows the season's points, this week's limit, the highest rank of the season, when the season ends, honor and your alts' ranks. Left-click opens Blizzard's PvP tab.
- Neuer Baustein „PvP-Rang“ (ab Werk aus): „Rang n – Titel“ und die Rangpunkte auf der Leiste; der Tooltip zeigt Rangpunkte der Saison, die Grenze dieser Woche, den höchsten Rang der Saison, das Saisonende, Ehre und den Rang deiner Twinks. Linksklick öffnet Blizzards Reiter PvP.
- “Bags” block: left-click opens and closes the backpack like Blizzard's backpack button, Shift+left-click all bags. “Free” counts only the normal bags, like ezBag; the reagent bag has its own line.
- Baustein „Taschen“: Linksklick öffnet und schließt den Rucksack wie Blizzards Rucksack-Knopf, Umschalt-Linksklick alle Taschen. „Frei“ zählt nur die normalen Taschen wie ezBag; die Reagenzientasche hat eine eigene Zeile.
- “Reserve space at the top” is now also in the bar's right-click menu. Frames without Edit Mode move by the right amount, and an error from another addon no longer leaves a frame half moved.
- „Platz oben für die Leiste“ steht jetzt auch im Rechtsklick-Menü der Leiste. Fenster ohne Bearbeitungsmodus rücken um den richtigen Betrag, und ein Fehler eines anderen Addons lässt kein Fenster mehr halb verschoben stehen.
- “Friends and guild” can show “Conversations n” – unread conversations from ezChat, muted ones left out.
- „Freunde und Gilde“ kann „Gespräche n“ zeigen – ungelesene Gespräche aus ezChat ohne stumme.
- “Stats”: “Hit” and “Spell hit” include the hit rating of your gear, and resistances show the effective value, as in Blizzard's character window.
- „Werte“: „Trefferchance“ und „Zaubertrefferchance“ zählen die Trefferwertung der Ausrüstung mit, und Widerstände zeigen den wirksamen Wert, wie in Blizzards Charakterfenster.
- “Loot”: the loot method menu only offers what the game allows, with the names from Blizzard's portrait menu. During the chat lock (boss fight, Mythic+, PvP match, dungeon, raid), the tooltip explains why rolls cannot be read.
- „Beute“: Das Menü der Plündermethode bietet nur an, was das Spiel erlaubt, mit den Namen aus Blizzards Porträt-Menü. Während der Chat-Sperre (Bosskampf, Mythisch+, PvP-Match, Dungeon, Schlachtzug) erklärt der Tooltip, warum Würfe nicht lesbar sind.
- The clock takes over Blizzard's clock settings (local or server time, 24-hour format) on first start.
- Die Uhr übernimmt beim ersten Start Blizzards Uhr-Einstellungen (Orts- oder Serverzeit, 24-Stunden-Format).
- “Repair”: the junk value follows the same rules as selling, and without ezMerchant the automatic repair waits for the automatic junk sale.
- „Reparatur“: Der Plunderwert folgt denselben Regeln wie der Verkauf, und ohne ezMerchant wartet die Auto-Reparatur auf den automatischen Plunder-Verkauf.
- Displays of other addons on the bar: “Show tooltips in combat” off also applies to displays with their own tooltip, and their icons keep the addon's crop and color. Taking over from Titan Panel names the plugins ezPanel has no block for.
- Anzeigen anderer Addons auf der Leiste: „Tooltips im Kampf zeigen“ aus gilt auch für Anzeigen mit eigenem Tooltip, und ihre Symbole behalten Ausschnitt und Farbe des Addons. Die Übernahme aus Titan Panel nennt die Plugins, für die ezPanel keinen Baustein hat.
- “Clear error list” in the “Tools” block asks first, like every other clear.
- „Fehlerliste leeren“ im Baustein „Werkzeuge“ fragt zuerst nach, wie jedes andere Leeren.
- Fixed: thrown weapons counted as an ammo supply and showed “Ammo low”; the setting for them is gone. The “Auctions” block updates as soon as ezAuction's auctions change.
- Behoben: Wurfwaffen zählten als Munitionsvorrat und zeigten „Munition knapp“; die Einstellung dafür entfällt. Der Baustein „Auktionen“ zieht nach, sobald sich ezAuctions Auktionen ändern.

### ezCore

- New switch “Open bags yourself only (protects right-clicking items)” (on by default, under “Advanced”): ezCollection no longer opens or closes Blizzard's bags itself – not when trading, at the guild bank or for the reagent bag. This fixes “action blocked” when right-clicking an item in the bag, for example to learn a recipe. Fully effective after `/reload`.
- Neuer Schalter „Taschen nur selbst öffnen (schützt den Rechtsklick auf Gegenstände)“ (ab Werk an, unter „Erweitert“): ezCollection öffnet oder schließt Blizzards Taschen nicht mehr selbst – weder beim Handeln noch an der Gildenbank noch für die Reagenzientasche. Das behebt „Aktion blockiert“ beim Rechtsklick auf einen Gegenstand in der Tasche, etwa zum Lernen eines Rezepts. Ganz wirksam nach `/reload`.
- Tidier settings: large module pages (such as ezQuest, ezMap and ezMerchant) get a subpage “Fine tuning” with sub-options, sizes, thresholds and lists; the main page keeps everyday and opt-in switches, and “Advanced” sits at the end of “Fine tuning”. A sub-option turns gray while its main switch is off.
- Aufgeräumte Einstellungen: Große Modulseiten (etwa ezQuest, ezMap und ezMerchant) bekommen eine Unterseite „Feinheiten“ mit Unterschaltern, Größen, Schwellen und Listen; die Hauptseite behält die Alltags- und Opt-in-Schalter, und „Erweitert“ steht am Ende von „Feinheiten“. Ein Unterschalter wird grau, solange sein Hauptschalter aus ist.
- “Game options adjusted by ezCollection”: a section under “General” on the ezCollection page lists every game setting a module has changed – camera zoom, Self Cast “Automatic”, Blizzard's swing timer, trades at the mailbox, icons above objects and quest sparkle. “Restore” turns the module's switch off and brings back your old value, not Blizzard's default.
- „Von ezCollection angepasste Spiel-Optionen“: Ein Abschnitt unter „Allgemein“ auf der Seite „ezCollection“ nennt jede Spiel-Einstellung, die ein Modul umgestellt hat – Kamera-Zoom, Selbstwirken „Automatisch“, Blizzards Schlagtimer, Handel am Briefkasten, Symbole über Objekten und Funkeln an Quest-Objekten. „Zurückholen“ stellt den Schalter des Moduls aus und holt deinen alten Wert zurück, nicht Blizzards Standard.
- New subpage “For bug reports” under ezCollection, with the recording and report, the self test, “Find the cause of “action blocked”” and “Check spells”. The tools now speak plain language.
- Neue Unterseite „Für Fehlerberichte“ unter ezCollection, mit Mitschnitt und Bericht, Selbsttest, „Ursache für „Aktion blockiert“ suchen“ und „Zauber prüfen“. Die Werkzeuge sprechen jetzt Alltagssprache.
- Hint bubbles have a button “No more hints” next to “Got it”: it turns off “Show hints and offers”, and the chat names the way back.
- Hinweis-Blasen haben neben „Verstanden“ den Knopf „Keine Hinweise mehr“: Er stellt „Hinweise und Angebote zeigen“ aus, und der Chat nennt den Weg zurück.
- Edit Mode: ezCollection parts remember their position per Edit Mode layout and change with Blizzard's layout. Arrow keys nudge the selected part by 1 (Shift: 10), Blizzard's snapping lines it up, and “Reset position” is a button in Edit Mode.
- Bearbeitungsmodus: ezCollection-Teile merken ihre Lage je Layout des Bearbeitungsmodus und wechseln mit Blizzards Layout. Pfeiltasten verschieben das gewählte Teil um 1 (Umschalt: 10), Blizzards Einrasten richtet es aus, und „Position zurücksetzen“ ist ein Knopf im Bearbeitungsmodus.
- “Move Blizzard windows” now also covers the Group Finder and the calendar.
- „Blizzard-Fenster verschieben“ umfasst jetzt auch die Gruppensuche und den Kalender.
- “Already known” is reliable: it works with Forever's recipe tooltips and with books and grimoires, and once learned an item stays known for that character – also without your demon summoned and after `/reload` (grimoires per demon, hunter pet abilities, runes, notes, mounts). Vendors show such items gray with a check mark like known recipes.
- „Bereits bekannt“ ist verlässlich: Es klappt mit Forevers Rezept-Tooltips und bei Büchern und Grimoires, und einmal Gelerntes bleibt für diesen Charakter bekannt – auch ohne beschworenen Dämon und nach `/reload` (Grimoires je Dämon, Fähigkeiten der Jägerbegleiter, Runen, Notizen, Reittiere). Händler zeigen solche Gegenstände grau mit Häkchen wie bekannte Rezepte.
- Poisons and Comprehension count as professions with their rank (also in ezPanel's “Professions”); scrolls that need Comprehension are “Scroll to decipher” with the required skill.
- Gifte und Comprehension zählen als Berufe mit ihrem Rang (auch in ezPanels „Berufe“); Schriftrollen, die Comprehension verlangen, heißen „Schriftrolle zum Entziffern“ mit der nötigen Stufe.
- Vendor prices with your own reputation discount: ezCore learns the discount at each vendor you visit; elsewhere the price says “(per client, without reputation discount)”.
- Händlerpreise mit deinem Ruf-Rabatt: ezCore lernt den Rabatt bei jedem besuchten Händler; sonst steht beim Preis „(laut Client, ohne Ruf-Rabatt)“.
- Auction prices: the neutral auction houses of Booty Bay, Gadgetzan and Everlook are kept apart from your faction's (“Keep the neutral auction house separate”, on by default), and prices are stored per variant of an item (“… of the Bear”). If the price file grows large, a chat note appears, and “Clean up …” under “Advanced” removes prices nobody has captured for 14 days, after asking.
- Auktionspreise: Die neutralen Auktionshäuser von Beutebucht, Gadgetzan und Ewige Warte werden getrennt von dem deiner Fraktion geführt („Neutrales Auktionshaus getrennt führen“, ab Werk an), und Preise gelten je Abwandlung eines Gegenstands („… des Bären“). Wird die Preisdatei groß, kommt ein Hinweis im Chat, und „Aufräumen …“ unter „Erweitert“ entfernt nach einer Rückfrage Preise, die 14 Tage niemand erfasst hat.
- Guild repair: if the guild's remaining amount is not enough, the guild pays its part and you the rest, as with Blizzard's guild button.
- Gildenreparatur: Reicht der Rest der Gilde nicht, zahlt die Gilde ihren Teil und du den Rest, wie bei Blizzards Gildenknopf.
- Tooltips: long lines of all ezCollection modules wrap, so item tooltips no longer get very wide.
- Tooltips: Lange Zeilen aller Module der ezCollection brechen um, Gegenstands-Tooltips werden nicht mehr sehr breit.
- “Apply settings” from an older text never turns on anything that runs without a click or is risky, and names those switches. Buttons that cannot work in combat are gray in combat and say why.
- „Einstellungen übernehmen“ schaltet aus einem älteren Text nichts ein, was ohne Klick läuft oder riskant ist, und nennt diese Schalter. Knöpfe, die im Kampf nicht gehen, sind im Kampf grau und nennen den Grund.
- Game data for build 1.60.1.71427, with more taken straight from the game: items that cannot be disenchanted, profession cooldowns, experience per level, zone levels on every continent (Zephras Isle included), dungeon entrances and the racial spells of the Skyborne. Won rolls go into the loot history, and drop rates count kills only when solo or with personal loot.
- Spieldaten für Build 1.60.1.71427, mehr davon direkt aus dem Spiel: nicht entzauberbare Gegenstände, Berufs-Abklingzeiten, Erfahrung je Stufe, Zonenstufen auf jedem Kontinent (samt Zephras Isle), Dungeon-Eingänge und die Volkszauber der Himmelsgeborenen. Gewonnene Würfe kommen in den Beute-Verlauf, und Beuteraten zählen Tode nur allein oder mit Persönlicher Beute.
- Fixed: Blizzard's “Defaults” button changed the profile assignments, and moving parts or the settings key threw away unapplied changes in Blizzard's settings; “Increases healing by 33 and spell damage by 11” counted the spell damage twice; random suffix values are rounded instead of cut off; renown factions no longer count as the last changed reputation.
- Behoben: Blizzards Knopf „Standard“ änderte die Profil-Zuordnungen, und Verschieben oder die Taste „Einstellungen“ verwarfen offene Änderungen in Blizzards Einstellungen; „Erhöht Heilung um 33 und Zauberschaden um 11“ zählte den Zauberschaden doppelt; Werte von Zufallssuffixen werden gerundet statt abgeschnitten; Ruhm-Fraktionen gelten nicht mehr als zuletzt geänderter Ruf.

### ezData

- Internal changes only; nothing visible changes. Contributed data that no module shows yet is no longer included, and the data was checked against the new game builds.
- Nur interne Änderungen, sichtbar ändert sich nichts. Beigetragene Daten, die noch kein Modul zeigt, sind nicht mehr dabei, und die Daten sind gegen die neuen Builds des Spiels geprüft.

### ezWorld

- The addon list calls it “ezCollection (Storage: World knowledge)”, so it is clear that it only stores what ezCollection discovers.
- Die Addon-Liste nennt es „ezCollection (Speicher: Weltwissen)“, damit klar ist, dass es nur speichert, was ezCollection entdeckt.

### ezMarket

- The addon list calls it “ezCollection (Storage: Prices)”. If this price file grows large, ezCore offers a cleanup (see ezCore).
- Die Addon-Liste nennt es „ezCollection (Speicher: Preise)“. Wird diese Preisdatei groß, bietet ezCore das Aufräumen an (siehe ezCore).

## v1.4.0

Update for WoW Forever: tooltips are short again with the details on Shift, ezTalent and ezGear work from one target build and rate every kind of talent effect or say why not, ezQuest's leveling route leads into Blizzard's blue quest areas, and ezCraft's “Disenchant” button works again. Please restart the game completely after updating – this version brings new files, `/reload` is not enough. Much of it has not been tested in the game yet – please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced) in the comments or as a GitHub issue.
Update für WoW Forever: Tooltips sind wieder kurz, die Einzelheiten stehen mit Umschalt da, ezTalent und ezGear arbeiten mit einer Zielverteilung und bewerten jede Art von Talentwirkung oder nennen den Grund, ezQuests Leveling-Route führt in Blizzards blaue Questflächen, und ezCrafts Knopf „Entzaubern“ funktioniert wieder. Nach dem Update das Spiel bitte ganz neu starten – diese Fassung bringt neue Dateien, `/reload` genügt nicht. Vieles ist im Spiel noch ungetestet – Fehler bitte mit der Fehlerliste zum Kopieren (Esc » Optionen » AddOns » ezCollection » Erweitert) in den Kommentaren oder als GitHub-Issue melden.

### ezGear

- Short tooltip: without Shift, ezGear shows at most three short lines – the result, such as “+0.8% for you (Protection)”, what is still missing (for example a weapon skill to learn first) and one line with the three largest effects in whole percent, plus set bonus, enchantment and weapon skill in a few words. Hold Shift for all details; the sources now take one line per topic.
- Kurzer Tooltip: Ohne Umschalt zeigt ezGear höchstens drei kurze Zeilen – das Ergebnis wie „+0,8 % für dich (Schutz)“, was noch fehlt (etwa eine Waffenfertigkeit, die erst zu lernen ist) und eine Zeile mit den drei größten Wirkungen in ganzen Prozent, dazu kurz Setbonus, Verzauberung und Waffenfertigkeit. Mit Umschalt stehen alle Einzelheiten da; die Quellen stehen jetzt je Thema in einer Zeile.
- One target build with ezTalent: ezGear rates for the build ezTalent marks with “· used by ezGear” – your preview, otherwise the template you applied, otherwise the first recommendation, as long as its main tree matches your current one (otherwise your talents). Your answer to “What for?” sets the enemy level, and spell penetration counts for PvP. With Shift, ezGear names the build and where it comes from.
- Eine Zielverteilung mit ezTalent: ezGear bewertet für die Verteilung, die ezTalent mit „· gilt für ezGear“ markiert – deine Vorschau, sonst die übernommene Vorlage, sonst die erste Empfehlung, solange ihr Hauptbaum zu deinem jetzigen passt (sonst deine Talente). Deine Antwort auf „Wofür?“ bestimmt die Stufe der Gegner, und Zauberdurchschlag zählt bei PvP. Mit Umschalt nennt ezGear die Verteilung und woher sie kommt.
- Every kind of effect counts or is named with its reason. From talents and your race, ezGear now also rates block value in percent, expertise, off-hand damage, mana regeneration while casting, less damage and less spell damage taken, being hit less often by spells, and ignored target armor – fixed values as well as percentages. New item stats count too: ignored armor, less damage taken per hit or in percent, attack, ranged and casting speed, and mana regeneration while casting. What cannot be rated – such as being hit less often by ranged attacks, or talent parts for single spells – is listed with Shift under “Talents and racials not rated: …” with its reason; nothing is dropped silently.
- Jede Art von Wirkung zählt oder wird mit Grund genannt. Aus Talenten und deinem Volk bewertet ezGear jetzt auch Blockwert in Prozent, Waffenkunde, Schaden der Schildhandwaffe, Manaregeneration beim Zaubern, weniger erlittenen Schaden und Zauberschaden, seltener von Zaubern getroffen werden und ignorierte Rüstung des Ziels – feste Werte wie Prozente. Neue Gegenstandswerte zählen ebenso: ignorierte Rüstung, weniger erlittener Schaden je Treffer oder in Prozent, Nahkampf-, Distanz- und Zaubertempo und Manaregeneration beim Zaubern. Was sich nicht bewerten lässt – etwa seltener von Distanzangriffen getroffen werden oder Talentteile für einzelne Zauber –, steht mit Umschalt unter „Talente und Volk nicht bewertet: …“ mit Grund; nichts fällt still weg.
- Stats have the same name in every module, for example “Critical Strike Chance”, “Hit Chance” and “Spell Damage” (instead of “Spell Power”); expertise on items is “Expertise Rating”. The enemy level says “(Raid)” and “(Solo)”.
- Werte heißen in jedem Modul gleich, etwa „Kritische Trefferchance“, „Trefferchance“ und „Zauberschaden“ (statt „Zaubermacht“); Waffenkunde auf Gegenständen heißt „Waffenkundewertung“. Die Stufe der Gegner nennt „(Raid)“ statt „(Schlachtzug)“ und „(Solo)“ statt „(allein)“.
- Destruction warlocks who sacrifice their demon: without a measured pet, ezGear no longer assumes a pet share of 10%.
- Zerstörungs-Hexenmeister, die ihren Dämon opfern: Ohne gemessenen Begleiter nimmt ezGear keinen Begleiter-Anteil von 10 % mehr an.
- Fixed: resistances on items appeared as a raw game key (“ITEM_MOD_NATURE_RESISTANCE_SHORT”) under “Not rated”.
- Behoben: Widerstände auf Gegenständen standen als roher Schlüssel des Spiels („ITEM_MOD_NATURE_RESISTANCE_SHORT“) unter „Nicht bewertet“.

### ezTalent

- One target build for all modules: your preview, otherwise the remembered preview, otherwise the template you applied, otherwise the first recommendation. The build ezGear uses is marked “· used by ezGear”; loading, changing or closing the preview updates ezGear at once. A preview counts for ezGear only if its main tree matches your current one. Your own templates and researched presets without values take the values of the closest computed build.
- Eine Zielverteilung für alle Module: deine Vorschau, sonst die gemerkte Vorschau, sonst die übernommene Vorlage, sonst die erste Empfehlung. Die Verteilung, die ezGear nimmt, trägt „· gilt für ezGear“; Laden, Ändern oder Schließen der Vorschau erreicht ezGear sofort. Eine Vorschau gilt für ezGear nur, wenn ihr Hauptbaum zu deinem jetzigen passt. Eigene Vorlagen und recherchierte Vorauswahlen ohne Werte bekommen die Werte der berechneten Verteilung, der sie am nächsten kommen.
- If there is no build for the purpose you chose in “What for?”, the related one applies (dungeon and raid), and a note says so.
- Gibt es für den Zweck, den du bei „Wofür?“ gewählt hast, keine Verteilung, gilt die verwandte (Dungeon und Raid), und ein Hinweis sagt das.
- “Effects” tab: values a talent text does not name are counted from the game's own tables (listed at the end as “Per the client tables (text not recognized)”), and talents without a stat are listed with their kind (“Talents without a stat: …”). Talent texts now also give block value, expertise, ignored target armor, off-hand damage, mana regeneration while casting, damage taken, being hit less often, health regeneration and attack speed, in English and German.
- Reiter „Auswirkungen“: Werte, die ein Talenttext nicht nennt, zählen laut den Tabellen des Spiels (am Ende als „Laut Client-Tabelle (Text nicht erkannt)“), und Talente ohne Wert stehen mit ihrer Art da („Talente ohne Wert: …“). Talenttexte liefern jetzt auch Blockwert, Waffenkunde, ignorierte Rüstung des Ziels, Schaden der Schildhandwaffe, Manaregeneration beim Zaubern, erlittenen Schaden, seltener getroffen werden, Gesundheitsregeneration und Nahkampftempo, deutsch und englisch.
- Recommendation: survival also counts block value, less damage taken, being hit less often and defense, and there is a new list for damage. The reason names the three largest values; with Shift the tooltip shows all of them.
- Empfehlung: Überleben zählt auch Blockwert, weniger erlittenen Schaden, seltener getroffen werden und Verteidigung, dazu gibt es eine neue Liste für Schaden. Die Begründung nennt die drei größten Werte; mit Umschalt zeigt der Tooltip alle.
- Computed builds are recalculated: the kind of each talent number now comes from the game's own effect behind it, not only from the text. Seven variations that now equal their base build are gone – “Feral Combat, cat – PvP”, “Shadow – leveling”, “Elemental – leveling”, “Elemental – PvP”, “Enhancement – area damage”, “Fury – leveling” and “Affliction – Voidwalker, leveling” – and the base build now names their purpose as well (for example “Elemental (computed)” also for PvP). Base builds of tanks and healers are meant for their role, dungeon and raid.
- Berechnete Verteilungen sind neu gerechnet: Die Art jeder Talentzahl kommt jetzt aus der Wirkung des Spiels dahinter, nicht nur aus dem Text. Sieben Abweichungen, die jetzt ihrer Grundverteilung gleichen, entfallen – „Wilder Kampf, Katze – PvP“, „Schatten – Leveln“, „Elementar – Leveln“, „Elementar – PvP“, „Verstärkung – Flächenschaden“, „Furor – Leveln“ und „Gebrechen – Leerwandler, Leveln“ –, und die Grundverteilung nennt ihren Zweck mit (etwa „Elementar (berechnet)“ auch für PvP). Grundverteilungen von Tanks und Heilern sind für ihre Rolle, Dungeon und Raid gedacht.
- In English, roles and purposes are capitalized as in the recommendation (“Tank, Dungeon, Raid”).
- Im englischen Client werden Rollen und Zwecke großgeschrieben wie in der Empfehlung („Tank, Dungeon, Raid“).
- In a tree without a computed PvP build, the note now says “There is no PvP build for “…” yet – the rating is for “…”, not for PvP.”
- In einem Baum ohne berechnete PvP-Verteilung sagt der Hinweis jetzt „Für „…“ gibt es noch keine PvP-Verteilung – die Bewertung gilt für „…“, nicht für PvP.“
- Fixed (English client): “Improved Imp” no longer counts as +30% Fire spell damage for the warlock – it improves the Imp's Firebolt.
- Behoben (englischer Client): „Verbesserter Wichtel“ zählt nicht mehr als Feuerzauberschaden +30 % des Hexenmeisters – er verbessert den Feuerblitz des Wichtels.

### ezQuest

- The leveling route leads into Blizzard's blue quest areas: for each open objective it prefers the areas (according to Questie) that lie in the quest's blue area. If Blizzard's quest point is near none of them, it takes the best area according to Questie instead of the point, and objectives Questie does not know lead to the middle of the nearest blue area. The turn-in stays at Blizzard's quest point, and the tooltip of each step names the source.
- Die Leveling-Route führt in Blizzards blaue Questflächen: Je offenem Ziel nimmt sie bevorzugt die Gebiete (laut Questie), die in der blauen Fläche der Quest liegen. Liegt Blizzards Questpunkt bei keinem davon, nimmt sie das günstigste Gebiet laut Questie statt des Punkts, und Ziele, die Questie nicht kennt, führen zur Mitte der nächsten blauen Fläche. Die Abgabe bleibt an Blizzards Questpunkt, und der Tooltip jedes Schritts nennt die Quelle.

### ezCraft

- Fixed: the “Disenchant” button in the question after looting failed with an error and did nothing. It works again; the icons of the side panel use the same fix.
- Behoben: Der Knopf „Entzaubern“ in der Frage nach dem Plündern brach mit einem Fehler ab und tat nichts. Er funktioniert wieder; die Symbole des Seitenteils nutzen dieselbe Behebung.
- Disenchanting takes one line in item tooltips, for example “Disenchant: 1× Small Glimmering Shard · less than the vendor”; the full note is on Shift. Further ingredients (“and 3 more”) are on the shared Shift as well.
- Entzaubern steht im Gegenstands-Tooltip in einer Zeile, etwa „Entzaubern: 1× Kleiner gleißender Splitter · weniger als der Händler“; der ganze Hinweis steht mit Umschalt da. Weitere Zutaten („und 3 weitere“) hängen ebenfalls am gemeinsamen Umschalt.

### ezCombat

- The computed rotations “Shadow – leveling”, “Elemental – leveling” and “Elemental – PvP” are gone with their builds. If you had picked one, the rotation goes back to “By talent tree”.
- Die berechneten Rotationen „Schatten – Leveln“, „Elementar – Leveln“ und „Elementar – PvP“ entfallen mit ihren Verteilungen. Wer eine gewählt hatte, landet wieder bei „Nach Talentbaum“.

### ezAuction

- When posting, ezAuction fills Blizzard's fields only once Blizzard knows the deposit, and only with one of Blizzard's own durations and a number as quantity; until then it only shows its suggestion. This guards against an error in Blizzard's sell window when the deposit of a commodity is not known yet.
- Beim Einstellen füllt ezAuction Blizzards Felder erst, wenn Blizzard die Kaution kennt, und nur mit einer von Blizzards eigenen Laufzeiten und einer Zahl als Menge; bis dahin zeigt es nur seinen Vorschlag. Das beugt einem Fehler in Blizzards Verkaufsfenster vor, wenn die Kaution einer Ware noch nicht bekannt ist.
- The full stack price in the tooltip is part of the shared Shift details; the setting's name and tooltip say so.
- Der volle Stapelpreis im Tooltip gehört zu den gemeinsamen Einzelheiten mit Umschalt; Name und Tooltip der Einstellung sagen das.

### ezLoot

- Your own loot and the contents of containers in item tooltips are part of the shared Shift details, without hints of their own.
- Eigene Beute und der Inhalt von Behältern im Gegenstands-Tooltip gehören zu den gemeinsamen Einzelheiten mit Umschalt, ohne eigene Hinweise.

### ezPanel

- Internal: the resistances in the tooltip of the “Stats” block now come from ezCore; nothing changes in the game.
- Intern: Die Widerstände im Tooltip des Bausteins „Werte“ kommen jetzt aus ezCore; im Spiel ändert sich nichts.

### ezCore

- Short tooltips for all modules: without Shift each module shows only the essentials, and a gray “Shift: details” appears once when there is more. Pressing or releasing Shift redraws the open tooltip, link windows included. New setting “Always show detailed tooltips” (off by default).
- Kurze Tooltips für alle Module: Ohne Umschalt zeigt jedes Modul nur das Wichtigste, und einmal steht grau „Umschalt: Einzelheiten“ darunter, wenn es mehr gibt. Drücken oder Loslassen der Umschalt-Taste zeichnet den offenen Tooltip neu, auch im Link-Fenster. Neue Einstellung „Tooltip immer ausführlich“ (ab Werk aus).
- Item knowledge: “Good for” and “Special” appear only in the detailed view (Blizzard already shows most of “Special”), and “Alts” shows the count (“5 can wear it (from 18)”), the names with Shift.
- Item-Wissen: „Gut für“ und „Besonders“ stehen nur ausführlich da (das meiste unter „Besonders“ zeigt Blizzard schon), und „Twinks“ nennt die Anzahl („5 können es tragen (ab 18)“), die Namen mit Umschalt.
- Talent effects: many more effects are recognized in English and German talent texts; for talents whose text is not recognized, the values come from the game's own tables (new data file for build 1.60.1.71139).
- Talentwirkungen: Viel mehr Wirkungen werden in deutschen und englischen Talenttexten erkannt; für Talente, deren Text nicht erkannt wird, kommen die Werte aus den Tabellen des Spiels (neue Datendatei für Build 1.60.1.71139).
- One name for each stat and each purpose in all modules; in English, stat names are capitalized like Blizzard's (“Attack Power”).
- Ein Name je Wert und je Zweck in allen Modulen; englisch werden Wertnamen großgeschrieben wie bei Blizzard („Attack Power“).
- Secure buttons can now sit over Blizzard's dialogs without errors – this is what fixes ezCraft's “Disenchant” button.
- Geschützte Knöpfe können jetzt ohne Fehler über Blizzards Dialogen liegen – darauf beruht die Behebung von ezCrafts Knopf „Entzaubern“.

## v1.3.0

Update for WoW Forever: ezGear's rating now covers every stat, item effects and the talents you have learned, ezTalent reads talent texts completely, and all game data follow the current WoW Forever build 1.60.1.71139, including the talent hotfix of November 25. Please restart the game completely after updating – this version brings new files, `/reload` is not enough. Much of it has not been tested in the game yet – please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced) in the comments or as a GitHub issue.
Update für WoW Forever: ezGears Bewertung umfasst jetzt jeden Wert, Gegenstandswirkungen und die Talente, die du gelernt hast, ezTalent liest Talenttexte vollständig, und alle Spieldaten folgen dem aktuellen Build 1.60.1.71139 von WoW Forever samt Talent-Hotfix vom 25. November. Nach dem Update das Spiel bitte ganz neu starten – diese Fassung bringt neue Dateien, `/reload` genügt nicht. Vieles ist im Spiel noch ungetestet – Fehler bitte mit der Fehlerliste zum Kopieren (Esc » Optionen » AddOns » ezCollection » Erweitert) in den Kommentaren oder als GitHub-Issue melden.

### ezGear

- Your learned talents count (with ezTalent): percentages on stats and talents that turn one stat into another (spell power, healing, armor or attack power from a share of a stat) come from the talents you actually have; the build from ezTalent is only the fallback. With Shift, the line below the comparison names them.
- Deine gelernten Talente zählen (mit ezTalent): Prozente auf Werte und Talente, die einen Wert in einen anderen umrechnen (Zaubermacht, Heilung, Rüstung oder Angriffskraft aus einem Teil eines Werts), kommen aus den Talenten, die du wirklich hast; die Verteilung aus ezTalent ist nur noch der Rückfall. Mit Umschalt nennt die Zeile unter dem Vergleich sie.
- Every stat counts in the effect on you: resistances, expertise, spell penetration, health regeneration and spirit while leveling, spell damage per school, health and mana in percent, your race, your pet's share of the damage and critical healing on its own. The enemy level follows your play style (raid +3, dungeon +1, leveling your own level). What cannot be rated is listed in gray as “Not rated: …” with the reason; with Shift, “No effect: …” names stats that do nothing for you right now (for example hit above the cap). Alts keep their old rating until you log in with them again.
- Jeder Wert zählt in der Wirkung auf dich: Widerstände, Waffenkunde, Zauberdurchschlag, Gesundheitsregeneration und Willenskraft beim Leveln, Zauberschaden je Schule, Gesundheit und Mana in Prozent, dein Volk, der Anteil deines Begleiters am Schaden und kritische Heilung für sich. Die Stufe der Gegner folgt deiner Spielweise (Schlachtzug +3, Dungeon +1, Leveln deine eigene). Was sich nicht bewerten lässt, steht grau als „Nicht bewertet: …“ mit Grund; mit Umschalt nennt „Ohne Wirkung: …“ Werte, die dir gerade nichts bringen (etwa Treffer über der Obergrenze). Twinks behalten ihre alte Bewertung, bis du dich wieder mit ihnen anmeldest.
- Exact instead of linear: hit, spell hit, expertise, armor, block value and crit follow their curves, so hit above the cap no longer counts. With two weapons, white and yellow hits have their own caps, and the second weapon of a pair is chosen by what it adds in the off hand.
- Genau statt linear: Treffer, Zaubertreffer, Waffenkunde, Rüstung, Blockwert und Krit folgen ihren Kurven, Treffer über der Obergrenze zählt also nicht mehr. Mit zwei Waffen haben weiße und gelbe Schläge eigene Obergrenzen, und die zweite Waffe eines Paars wird danach gewählt, was sie in der Schildhand bringt.
- Item effects: set bonuses that switch on or off (“Set bonus: …”), the enchantment you would lose (“Enchantment is lost: …”), “Use:” effects and procs averaged over a fight (with the rate from the game where it has one), equip chances and weapon-type talents.
- Gegenstandswirkungen: Setboni, die an- oder ausgehen („Setbonus: …“), die Verzauberung, die verloren ginge („Verzauberung geht verloren: …“), „Benutzen:“-Effekte und Auslöser über einen Kampf gemittelt (mit der Rate des Spiels, wo es eine kennt), Anlegen-Chancen und Waffenart-Talente.
- Fixed: hit counted as zero on WoW Forever. Weapon skill and the hit cap now follow Blizzard's values for WoW Forever, and a weapon whose skill is still low counts as fully trained and gets a line with the extra misses until then.
- Behoben: Treffer zählte auf WoW Forever null. Waffenfertigkeit und Trefferobergrenze folgen jetzt Blizzards Werten für WoW Forever, und eine Waffe, deren Fertigkeit noch niedrig ist, zählt als geübt und bekommt eine Zeile mit den zusätzlichen Fehlschlägen bis dahin.

### ezTalent

- Talent texts are read part by part: parts that apply only in a form, a stance or with a weapon type count in “Now” while that holds, defense counts as a stat, and critical damage is read per kind (physical, spells, healing).
- Talenttexte werden Teil für Teil gelesen: Teile, die nur in einer Gestalt, einer Haltung oder mit einer Waffenart gelten, zählen in „Jetzt“, solange das zutrifft; Verteidigung zählt als Wert, und kritischer Schaden wird je Art gelesen (körperlich, Zauber, Heilung).
- Computed builds rate talents that turn one stat into another through the values of the play style, count critical healing on its own and are recalculated for build 1.60.1.71139.
- Berechnete Verteilungen bewerten Talente, die einen Wert in einen anderen umrechnen, über die Werte der Spielweise, zählen kritische Heilung für sich und sind für Build 1.60.1.71139 neu berechnet.
- The talent hotfix of November 25 for Balance druids is included: the preset “Balance – raid” now spends 33/0/18 (Improved Starfire 2/2, without Moonfury), the computed Balance builds follow the new tree – with new computed builds for leveling (35/0/16) and survival, while the computed Balance PvP build is gone because it now equals the base build –, and the tooltips of the presets name the hotfixes up to November 25.
- Der Talent-Hotfix vom 25. November für Gleichgewichts-Druiden ist eingearbeitet: Die Vorauswahl „Gleichgewicht – Raid“ verteilt jetzt 33/0/18 (Verbessertes Sternenfeuer 2/2, ohne Mondfuror), die berechneten Gleichgewichts-Verteilungen folgen dem neuen Baum – mit neuen berechneten Verteilungen für Leveln (35/0/16) und Überleben, während die berechnete Gleichgewichts-Verteilung für PvP entfällt, weil sie jetzt der Grundverteilung gleicht –, und die Tooltips der Vorauswahlen nennen die Hotfixes bis zum 25. November.

### ezCombat

- New computed Balance rotations for leveling and survival; the computed Balance PvP rotation is gone. If you had picked it, the rotation goes back to “By talent tree”.
- Neue berechnete Gleichgewichts-Rotationen für Leveln und Überleben; die berechnete Gleichgewichts-Rotation für PvP entfällt. Wer sie gewählt hatte, landet wieder bei „Nach Talentbaum“.

### ezMacro

- The list of spells that cannot be cast on yourself is checked against build 1.60.1.71139; the tooltip names that build.
- Die Liste der Zauber, die nicht auf dich selbst gehen, ist gegen Build 1.60.1.71139 geprüft; der Tooltip nennt diesen Build.

### ezCore

- Item knowledge for all modules: set bonuses and item effects (equip, use, procs) from the game's own tables, enchantment values from the item itself, and more of your character's values (resistances, expertise, regeneration, health and mana modifiers, racial traits). Game data follow build 1.60.1.71139.
- Gegenstandswissen für alle Module: Setboni und Gegenstandseffekte (Anlegen, Benutzen, Auslöser) aus den Tabellen des Spiels, Werte der Verzauberung aus dem Gegenstand selbst, dazu mehr Werte deines Charakters (Widerstände, Waffenkunde, Regeneration, Gesundheits- und Mana-Faktoren, Volksfähigkeiten). Die Spieldaten folgen Build 1.60.1.71139.
- The data probe (`/ez debug`) also asks for the values this rating needs (stat modifiers, resistances, expertise, pet values, item stats with and without enchantment).
- Die Daten-Probe (`/ez debug`) fragt auch die Werte ab, die diese Bewertung braucht (Werte-Faktoren, Widerstände, Waffenkunde, Werte des Begleiters, Gegenstandswerte mit und ohne Verzauberung).

## v1.2.0

Update for WoW Forever: ezGear now rates gear by its effect on you – for every class and role, from your own values. Please restart the game completely after updating – this version brings new files, `/reload` is not enough. The new rating has not been tested in the game yet – please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced) in the comments or as a GitHub issue.
Update für WoW Forever: ezGear bewertet Ausrüstung jetzt nach ihrer Wirkung auf dich – für alle Klassen und Rollen, aus deinen eigenen Werten. Nach dem Update das Spiel bitte ganz neu starten – diese Fassung bringt neue Dateien, `/reload` genügt nicht. Die neue Bewertung ist im Spiel noch ungetestet – Fehler bitte mit der Fehlerliste zum Kopieren (Esc » Optionen » AddOns » ezCollection » Erweitert) in den Kommentaren oder als GitHub-Issue melden.

### ezGear

- The percentage in the comparison is now the weighted effect on you. ezGear reads your own values (health, armor, weapon damage, crit, hit, haste, spell power, mana and more) and works out what each point of a stat does to your health, the damage you take, your own damage (melee, ranged, spells), your healing and your mana. It weighs these by your play style – from ezTalent, otherwise by class and role. The line “For you: …” below the comparison lists these parts (plus “other stats” from the table for your level), so the number is their weighted sum; hold Shift to see the weighting, what it is based on and what is estimated.
- Die Prozentzahl im Vergleich ist jetzt die gewichtete Wirkung auf dich. ezGear liest deine eigenen Werte (Gesundheit, Rüstung, Waffenschaden, Krit, Treffer, Tempo, Zaubermacht, Mana und mehr) und rechnet aus, was ein Punkt jedes Werts an deiner Gesundheit, am erlittenen Schaden, an deinem eigenen Schaden (Nahkampf, Fernkampf, Zauber), an deiner Heilung und an deinem Mana ändert. Gewichtet wird nach deiner Spielweise – aus ezTalent, sonst nach Klasse und Rolle. Die Zeile „Für dich: …“ unter dem Vergleich nennt diese Teile (dazu „übrige Werte“ aus der Tabelle deiner Stufe), die Zahl ist ihre gewichtete Summe; mit gedrückter Umschalt-Taste stehen Gewichtung, Grundlage und Schätzungen darunter.
- While leveling (ezTalent's “Leveling” builds, and without ezTalent below level 60) fight length counts: more damage means shorter fights, less damage taken per fight and more fights per mana bar. A protection paladin around level 18, for example, now values strength and armor much more than in v1.1.0.
- Beim Leveln (ezTalents Verteilungen „Leveln“, ohne ezTalent unter Stufe 60) zählt die Kampfdauer: Mehr Schaden heißt kürzere Kämpfe, weniger erlittener Schaden je Kampf und mehr Kämpfe je Manavorrat. Ein Schutz-Paladin um Stufe 18 etwa wertet Stärke und Rüstung jetzt deutlich höher als in v1.1.0.
- Armor counts with forms and talents (measured from your character), and block value, dodge, parry, defense and the hit cap count as well. Off-hand weapon damage counts half. Wands of casters, ranged weapons of melee fighters and a hunter's melee weapon keep a value from the table for your level.
- Rüstung zählt mit Gestalt und Talenten (an deinem Charakter gemessen); dazu zählen Blockwert, Ausweichen, Parieren, Verteidigung und die Trefferobergrenze. Waffenschaden in der Schildhand zählt halb. Zauberstäbe von Zauberern, Fernkampfwaffen von Nahkämpfern und die Nahkampfwaffe des Jägers behalten einen Wert aus der Tabelle deiner Stufe.
- In combat and in instances the last values read stay in effect, even after a level-up there; they are saved per character, so the line “For alts” uses them too. Pasted Pawn scales are unchanged; without readable values ezGear rates as in v1.1.0.
- Im Kampf und in Instanzen gelten die zuletzt gelesenen Werte, auch nach einem Stufenaufstieg dort; sie werden je Charakter gespeichert, auch für die Zeile „Für Twinks“. Eingefügte Pawn-Skalen bleiben, wie sie sind; ohne lesbare Werte bewertet ezGear wie in v1.1.0.

### ezTalent

- Every computed build now carries its priorities for ezGear: health, damage taken, damage by kind, healing, mana, talents on crit and on stats, and whether it is a leveling build.
- Jede berechnete Verteilung trägt jetzt ihre Prioritäten für ezGear: Gesundheit, erlittener Schaden, Schaden nach Art, Heilung, Mana, Talente auf Krit und auf Werte und ob sie zum Leveln gedacht ist.

### ezCore

- Your character's values are read in one place for all modules (ezGear, ezTalent, ezPanel), each value checked first for whether the game currently hides it. The data probe (`/ez debug`) also lists the new values.
- Die Werte deines Charakters liest ezCore an einer Stelle für alle Module (ezGear, ezTalent, ezPanel), jeden Wert zuerst darauf geprüft, ob das Spiel ihn gerade verbirgt. Die Daten-Probe (`/ez debug`) zeigt die neuen Werte mit an.

### ezPanel

- The block “Stats” reads its values through ezCore. If the game hides part of your attack power, the value shows as unknown instead of leaving that part out.
- Der Baustein „Werte“ liest seine Werte über ezCore. Verbirgt das Spiel einen Teil deiner Angriffskraft, steht der Wert als unbekannt da, statt diesen Teil wegzulassen.

## v1.1.0

Update for WoW Forever: ezCombat keeps warning about your own buffs in combat with “Count when the game locks values”, the trainer entries in Blizzard's Tracking menu say when ezMap hides trainers and show them again with one click, and ezCore sorts more trainers to their profession. Coming from v1.0.0, `/reload` is enough. The new parts have not been tested in the game yet – please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced) in the comments or as a GitHub issue.
Update für WoW Forever: ezCombat warnt mit „Mitzählen, wenn das Spiel Werte sperrt“ auch im Kampf vor auslaufenden eigenen Buffs, die Lehrer-Einträge in Blizzards Menü „Aufspüren“ sagen, wenn ezMap Lehrer ausblendet, und blenden sie mit einem Klick wieder ein, und ezCore ordnet mehr Lehrer ihrem Beruf zu. Von v1.0.0 aus genügt `/reload`. Das Neue ist im Spiel noch ungetestet – Fehler bitte mit der Fehlerliste zum Kopieren (Esc » Optionen » AddOns » ezCollection » Erweitert) in den Kommentaren oder als GitHub-Issue melden.

### ezCombat

- With “Count when the game locks values” (off by default), “Report when one of your buffs runs out” also works in combat: when the game no longer gives out your auras, ezCombat counts on from the expiry time it read last and reports “… running out (counted)” and “… has run out (counted)” – even if the buff was removed earlier. A buff you cast in combat stays unknown until the game gives out your auras again (usually after combat). Without the switch nothing changes; when the game did not give out your auras, `/ezk status` names the way to the switch.
- Mit „Mitzählen, wenn das Spiel Werte sperrt“ (ab Werk aus) wirkt „Melden, wenn ein eigener Buff ausläuft“ auch im Kampf: Gibt das Spiel deine Auren nicht mehr heraus, rechnet ezCombat mit der zuletzt gelesenen Ablaufzeit weiter und meldet „… läuft aus (gezählt)“ bzw. „… ist ausgelaufen (gezählt)“ – auch wenn der Buff inzwischen entfernt wurde. Ein im Kampf gewirkter Buff bleibt unbekannt, bis das Spiel deine Auren wieder herausgibt (meist nach dem Kampf). Ohne den Schalter ändert sich nichts; gab das Spiel deine Auren nicht heraus, nennt `/ezk status` den Weg zum Schalter.

### ezMap

- Both trainer entries in Blizzard's Tracking menu (class trainers and profession trainers) always open a submenu: with the trainers as destinations, with “None yet – …” when none are known, or – when that group is off in ezMap's map filter – with a note and the button “Show”, which switches the group back on. The hint that Questie lists all trainers only appears below a list of trainers.
- Beide Lehrer-Einträge in Blizzards Menü „Aufspüren“ („Lehrer für eine Klasse“ und „Berufsausbilder“) öffnen immer ein Untermenü: mit den Lehrern als Ziel, mit „Noch keine – …“, wenn keine bekannt sind, oder – ist die Gruppe in ezMaps Kartenfilter aus – mit einem Hinweis und dem Knopf „Einblenden“, der die Gruppe wieder einschaltet. Der Hinweis, dass Questie alle Lehrer nennt, steht nur noch unter einer Liste mit Lehrern.

### ezCore

- Trainers known from Questie whose title does not name their profession (for example armorsmiths, weaponsmiths, leathercrafters, physicians, butchers) now count as profession trainers and carry their profession's icon.
- Lehrer laut Questie, deren Titel ihren Beruf nicht nennt (etwa Rüstungsmacher, Waffenschmied, Ledermacher, Arzt, Metzger), gelten jetzt als Berufslehrer und tragen das Symbol ihres Berufs.
- Where Questie's German translation has a level line (“Stufe 50”) instead of a title, the menus show only the name.
- Wo Questies deutsche Übersetzung statt eines Titels eine Stufenzeile trägt („Stufe 50“), zeigen die Menüs nur den Namen.
- “Agree to everything” in the introduction and “Accept all” after an update no longer turn on ezMail's “Block trades at the mailbox”; both name it among what stays off. If you already have it on, it stays on.
- „Allem zustimmen“ in der Einführung und „Alle annehmen“ nach einem Update schalten ezMails „Handel am Briefkasten blockieren“ nicht mehr ein; beide nennen ihn bei dem, was aus bleibt. Hast du ihn schon an, bleibt er an.

## v1.0.0

First release version of ezCollection for WoW Forever: everything from the betas up to v1.0.0-beta6 (sections below), no longer marked as a beta. Coming from v1.0.0-beta5 or beta6, `/reload` is enough; coming from beta4 or older, restart the game completely. Many features have not been tested in the game for long yet – please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced) in the comments or as a GitHub issue.
Erste Release-Fassung der ezCollection für WoW Forever: alles aus den Betas bis v1.0.0-beta6 (Abschnitte unten), nicht mehr als Beta gekennzeichnet. Von v1.0.0-beta5 oder beta6 aus genügt `/reload`; von beta4 oder älter das Spiel bitte ganz neu starten. Vieles ist im Spiel noch nicht lange erprobt – Fehler bitte mit der Fehlerliste zum Kopieren (Esc » Optionen » AddOns » ezCollection » Erweitert) in den Kommentaren oder als GitHub-Issue melden.

## v1.0.0-beta6

Sixth beta for WoW Forever: ezCraft shows the chance of a skill point as a percentage in the recipe rows by default, and after an update ezCollection offers switches whose default changed to “on”. It also contains the fix from the updated beta5 package: abilities on the action bars work again. Coming from beta5, a /reload is enough; coming from beta4 or older, restart the game completely. Many features are still untested in the game; please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced).
Sechste Beta für WoW Forever: ezCraft zeigt die Chance auf einen Fertigkeitspunkt ab Werk als Prozentzahl in den Rezeptzeilen, und nach einem Update bietet ezCollection Schalter an, deren Standard auf „an“ wechselte. Dazu enthält sie den Fix aus dem neuen Paket von beta5: Fähigkeiten auf den Aktionsleisten gehen wieder. Von beta5 aus genügt `/reload`; von beta4 oder älter das Spiel bitte ganz neu starten. Vieles ist im Spiel noch ungetestet; Fehler bitte mit der Fehlerliste zum Kopieren melden (Esc » Optionen » AddOns » ezCollection » Erweitert).

### ezCore

- After an update, the bubble “New since the update” also offers switches whose default changed from off to on – once and unticked, if you have them off: “Accept all” turns them on, “Done” leaves them off. “Agree to everything” and “Accept all” for later news leave them as they are; the button “New since the update” offers them again.
- Nach einem Update bietet die Blase „Neu seit dem Update“ auch Schalter an, deren Standard von aus auf an wechselte – einmal und ohne Häkchen, wenn du sie aus hast: „Alle annehmen“ schaltet sie ein, „Fertig“ lässt sie aus. „Allem zustimmen“ und „Alle annehmen“ bei späteren Neuerungen lassen sie, wie sie sind; der Knopf „Neu seit dem Update“ bietet sie wieder an.

### ezCraft

- The chance of a skill point as a small percentage on the right of each recipe row where it is known (“Chance as a number next to the name”) is on by default, in the color of the recipe. If you have it off, the bubble “New since the update” offers it once.
- Die Chance auf einen Fertigkeitspunkt als kleine Prozentzahl rechts in jeder Rezeptzeile, wo sie bekannt ist („Chance als Zahl neben dem Namen“), ist ab Werk an, in der Farbe des Rezepts. Hast du sie aus, bietet die Blase „Neu seit dem Update“ sie einmal an.

## v1.0.0-beta5

**Updated package (27 Nov 2026, ezCore 1.19.1):** abilities on the action bars work again. The first package of this version blocked every click on an action button with the message “AddOn 'ezCore' tried to call the protected function 'UNKNOWN()'”. If you downloaded it before, replace it with this one and restart the game completely.
**Neues Paket (27.11.2026, ezCore 1.19.1):** Fähigkeiten auf den Aktionsleisten gehen wieder. Das erste Paket dieser Fassung blockierte jeden Klick auf einen Aktionsknopf mit der Meldung „AddOn 'ezCore' hat versucht die geschützte Funktion 'UNKNOWN()' aufzurufen“. Wer es schon geladen hat, ersetzt es durch dieses und startet das Spiel ganz neu.

Fifth beta for WoW Forever: ezBuff picks a paladin's blessing by class and group role, ezGear rates gear for your level and armor type and tells what an item does for you, ezCollection's settings pages no longer cause an error in Blizzard's settings, the plain right click on party frames stays “Menu”, and right-click menus of units with a hidden name no longer break. Please restart the game completely after updating – this version brings new files, a /reload is not enough. Many features are still untested in the game; please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced).
Fünfte Beta für WoW Forever: ezBuff wählt den Segen des Paladins nach Klasse und Gruppenrolle, ezGear bewertet Ausrüstung für deine Stufe und Rüstungsart und sagt, was ein Teil für dich bewirkt, die Einstellungsseiten der ezCollection lösen in Blizzards Einstellungen keinen Fehler mehr aus, der einfache Rechtsklick auf Gruppenrahmen bleibt „Menü“, und Rechtsklick-Menüs von Einheiten mit verborgenem Namen gehen nicht mehr kaputt. Nach dem Update das Spiel bitte ganz neu starten – diese Fassung bringt neue Dateien, `/reload` genügt nicht. Vieles ist im Spiel noch ungetestet; Fehler bitte mit der Fehlerliste zum Kopieren melden (Esc » Optionen » AddOns » ezCollection » Erweitert).

### ezCore

- Using an ability from the action bars works again: the settings search marks for ezCollection's buttons no longer leave Blizzard's settings tainted, so a click on an action button is no longer blocked (“AddOn 'ezCore' tried to call the protected function 'UNKNOWN()'”).
- Fähigkeiten von den Aktionsleisten gehen wieder: Die Suchmarken für die Knöpfe der ezCollection hinterlassen Blizzards Einstellungen nicht mehr verunreinigt, ein Klick auf einen Aktionsknopf wird nicht mehr blockiert („AddOn 'ezCore' hat versucht die geschützte Funktion 'UNKNOWN()' aufzurufen“).
- ezCollection's settings pages leave Blizzard's settings list alone: no more message about the protected function IsUserOAuthed() when scrolling or searching Blizzard's settings. The settings search still finds ezCollection's buttons; a row that depends on another switch turns grey at once and is gone the next time you open the page. A found sub-option is shown without its parent row.
- Die Einstellungsseiten der ezCollection lassen Blizzards Einstellungsliste in Ruhe: keine Meldung mehr über die geschützte Funktion IsUserOAuthed() beim Rollen oder Suchen in Blizzards Einstellungen. Die Suche findet die Knöpfe der ezCollection weiter; eine Zeile, die von einem anderen Schalter abhängt, wird sofort grau und ist beim nächsten Öffnen der Seite weg. Ein gefundener Unterschalter erscheint ohne seine Oberzeile.
- Right-click menus of a unit whose name the game keeps hidden are left as they are; this removes an error in the menu of the target frame, for example after marking enemies.
- Rechtsklick-Menüs einer Einheit, deren Namen das Spiel verbirgt, bleiben, wie sie sind; das behebt einen Fehler im Menü des Zielfensters, etwa nach dem Markieren von Gegnern.

### ezAuction

- “Upgrades only” follows ezGear's new rating: for tanks and melee, an item of a lighter armor type than yours shows the grey “=” and does not count as an upgrade. The slider “Percent below lowest” stands indented below the price rule.
- „Nur Verbesserungen“ folgt ezGears neuer Bewertung: Bei Tanks und Nahkämpfern zeigt ein Teil einer leichteren Rüstungsart als deiner das graue „=“ und zählt nicht als Verbesserung. Der Regler „Prozent unter Tiefstpreis“ steht eingerückt unter der Preisregel.

### ezBag

- “Agree to everything” and “Accept all” also switch on “Combine identical items” and “Reagent bag inside the bag” – the reagent bag even if you had switched it off (only with “Group the bag automatically” on).
- „Allem zustimmen“ und „Alle annehmen“ schalten auch „Gleiche Gegenstände zusammenfassen“ und „Reagenzientasche in der Tasche“ ein – die Reagenzientasche auch dann, wenn du sie ausgeschaltet hattest (nur mit „Tasche automatisch gruppieren“).

### ezBuff

- Paladins: without your own choice ezBuff picks the blessing by class and group role – Might for warriors, rogues, tanks and paladins in the damage role, Wisdom for mages, warlocks, priests, healers and hunters (Blessing of Might only raises melee attack power). A druid in bear or cat form gets Might; otherwise your own blessing. Then only that blessing counts, even if another one is up. Your choice per class or player comes first. Switch “Blessings by class and role”, on by default; in the menu “Same as for you” is now “Automatic (ezBuff picks)”.
- Paladine: Ohne deine Wahl wählt ezBuff den Segen nach Klasse und Gruppenrolle – Macht für Krieger, Schurken, Tanks und Paladine mit Rolle Schaden, Weisheit für Magier, Hexenmeister, Priester, Heiler und Jäger (Segen der Macht erhöht nur die Nahkampf-Angriffskraft). Ein Druide in Bär- oder Katzengestalt bekommt Macht, sonst dein eigener Segen. Dann zählt nur dieser Segen, auch wenn schon ein anderer liegt. Deine Wahl je Klasse oder Spieler geht vor. Schalter „Segen nach Klasse und Rolle“, ab Werk an; im Menü heißt „Wie für dich“ jetzt „Automatisch (ezBuff wählt)“.
- The tooltip on the party frame names the reason; “Who gets which blessing?” » “Show in chat” writes one line per member into the chat. Its entries in right-click menus are left out for a unit with a hidden name.
- Der Tooltip am Gruppenrahmen nennt den Grund; „Wer bekommt welchen Segen?“ » „Im Chat zeigen“ schreibt je Mitglied eine Zeile in den Chat. Seine Einträge in Rechtsklick-Menüs fehlen bei einer Einheit mit verborgenem Namen.

### ezChat

- Its entries in right-click menus are left out for a unit with a hidden name.
- Seine Einträge in Rechtsklick-Menüs fehlen bei einer Einheit mit verborgenem Namen.

### ezGear

- Gear is rated for your level instead of level 60, armor by the game's own formula. For tanks and melee, an item of a lighter armor type than yours gets no green arrow, one of your own type no red arrow against lighter gear; the tooltip says why. The percentage counts on everything you wear (Shift: this item alone).
- Ausrüstung wird für deine Stufe bewertet statt für Stufe 60, Rüstung nach der Formel des Spiels. Für Tanks und Nahkämpfer bekommt ein Teil einer leichteren Rüstungsart als deiner keinen grünen Pfeil, eines deiner eigenen Art keinen roten gegen leichtere Ausrüstung; der Tooltip sagt, warum. Der Prozentwert rechnet auf alles, was du trägst (Umschalt: nur dieses Teil).
- New line “For you” in the tooltip: what the swap does to your health and the melee damage you take (or deal), also in bear form. Switch “Effect on you”, on by default.
- Neue Zeile „Für dich“ im Tooltip: was der Tausch bei deiner Gesundheit und dem erlittenen (oder eigenen) Nahkampfschaden ausmacht, auch in Bärengestalt. Schalter „Wirkung auf dich“, ab Werk an.

### ezHeal

- The plain right click on player, party and raid frames stays “Menu”: if Blizzard's click casting puts something else there, ezHeal puts “Menu” back, removes what was there and names it in the chat. Right click with Shift, Ctrl or Alt stays yours. Switch “Right click stays “Menu””, on by default.
- Der einfache Rechtsklick auf Spieler-, Gruppen- und Raidrahmen bleibt „Menü“: Legt Blizzards Klick-Zaubern etwas anderes darauf, legt ezHeal „Menü“ zurück, entfernt, was dort lag, und nennt es im Chat. Rechtsklick mit Umschalt, Strg oder Alt bleibt deiner. Schalter „Rechtsklick bleibt „Menü““, ab Werk an.

### ezMacro

- “Announce” is left out of the menu of a unit with a hidden name; the button “For target …” still works. After the button “Click cast”, the chat hint adds: not on the plain left or right click.
- „Ansage“ fehlt im Menü einer Einheit mit verborgenem Namen; der Knopf „Zum Ziel …“ geht weiter. Nach dem Knopf „Klick-Zauber“ sagt der Hinweis im Chat dazu: nicht mit dem einfachen Links- oder Rechtsklick.

### ezMap

- Sub-options in its settings stay indented below their switch, now without touching Blizzard's settings list.
- Unterschalter in seinen Einstellungen stehen weiter eingerückt unter ihrem Schalter, jetzt ohne Blizzards Einstellungsliste anzufassen.

### ezPanel

- Rows for alerts in its settings show only for a known source, now without touching Blizzard's settings list.
- Zeilen für Warnungen in seinen Einstellungen erscheinen nur bei bekannter Quelle, jetzt ohne Blizzards Einstellungsliste anzufassen.

### ezSocial

- Its entries in right-click menus are left out for a unit with a hidden name.
- Seine Einträge in Rechtsklick-Menüs fehlen bei einer Einheit mit verborgenem Namen.

### ezTalent

- Its gear weights leave armor to ezGear, which weighs it for your level by the game's formula, and count stamina by the health it gives; ezGear also gets the role and range of your template.
- Seine Gewichtung überlässt die Rüstung ezGear, das sie für deine Stufe nach der Formel des Spiels wiegt, und zählt Ausdauer nach der Gesundheit, die sie bringt; ezGear bekommt dazu Rolle und Reichweite deiner Vorlage.

## v1.0.0-beta4

Fourth beta for WoW Forever: a second spellbook page that tells where you learn what, rotations that go onto your action bars, rescue and dispel hints, an auction house that shows upgrades at a glance, a wider recipe list, a suggestion for full bags, talent templates linked to rotations, an anonymous contribution text made in the game, and all shipped data brought up to client build 1.60.1. Many features are still untested in the game; please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced).
Vierte Beta für WoW Forever: eine zweite Zauberbuch-Seite, die sagt, wo du was lernst, Rotationen, die sich auf deine Aktionsleisten legen, Rettungs- und Bann-Hinweise, ein Auktionshaus, das Verbesserungen auf einen Blick zeigt, eine breitere Rezeptliste, ein Vorschlag bei voller Tasche, Talentvorlagen mit passenden Rotationen, ein anonymer Beitragstext direkt aus dem Spiel und alle mitgelieferten Daten auf dem Stand des Client-Builds 1.60.1. Vieles ist im Spiel noch ungetestet; Fehler bitte mit der Fehlerliste zum Kopieren melden (Esc » Optionen » AddOns » ezCollection » Erweitert).

### ezCore

- After an update a bubble at the minimap asks about what is new, with a checkbox per point; the introduction is up to date. “Agree to all” also switches on every kind of tracking, but leaves the fight summary off.
- Nach einem Update fragt eine Blase an der Minikarte nach dem, was neu ist, mit einem Haken je Punkt; die Einführung ist auf dem heutigen Stand. „Allem zustimmen“ schaltet auch alle Arten des Aufspürens ein, lässt die Zusammenfassung nach dem Kampf aber aus.
- “Help out” makes an anonymous text in the game (numbers, places, build and day only) that you copy and send; the copyable error list leaves out your own names. Contributions of other players come with the folder ezData and are shown as “from contributions” – loot, vendors, trainers, flight times, zone levels, disenchanting.
- „Mithelfen“ macht im Spiel einen anonymen Text (nur Nummern, Orte, Build und Tag), den du kopierst und schickst; die Fehlerliste zum Kopieren lässt deine eigenen Namen weg. Beiträge anderer Spieler kommen mit dem Ordner ezData und stehen als „aus Beiträgen“ da – Beute, Händler, Lehrer, Flugzeiten, Gebietsstufen, Entzaubern.
- Recipes, zone levels, dungeon entrances, flight routes, ranks and talents come from the tables of client build 1.60.1. Without a group role your role follows your talents, and your own talent tree is in the player tooltip. Action bar profiles work without ezMacro.
- Rezepte, Zonenstufen, Dungeoneingänge, Flugstrecken, Ränge und Talente stammen aus den Tabellen des Client-Builds 1.60.1. Ohne Gruppenrolle folgt deine Rolle den Talenten, und dein Talentbaum steht im Spieler-Tooltip. Leisten-Profile gehen auch ohne ezMacro.
- “Zoom the camera out further” is set again after login and says what the game accepted. “Deselect all” sits below “Select all”. Paragraphs on the spellbook pages are no longer cut off when they fit.
- „Kamera weiter herauszoomen“ wird nach dem Anmelden noch einmal gesetzt und sagt, was das Spiel angenommen hat. „Alle abwählen“ steht unter „Alle auswählen“. Absätze auf den Zauberbuch-Seiten werden nicht mehr gekürzt, wenn sie hineinpassen.

### ezAuction

- ezGear's arrow stands in a fixed column between price and name. “Upgrades only” hides equipment that is worse for you; what is not known yet stays.
- ezGears Pfeil steht in einer festen Spalte zwischen Preis und Name. „Nur Verbesserungen“ blendet Ausrüstung aus, die schlechter für dich ist; was noch nicht feststeht, bleibt stehen.
- The auction house fee only counts once ezCore has measured it; until then profits are shown as gross.
- Die Gebühr des Auktionshauses zählt erst, wenn ezCore sie gemessen hat; bis dahin sind Gewinne brutto.

### ezBag

- The reagent bag is a section of its own at the bottom of the bag; reagents, arrows, bullets and goods of profession bags move into their bags by themselves.
- Die Reagenzientasche ist ein eigener Abschnitt unten in der Tasche; Reagenzien, Pfeile, Kugeln und Waren der Berufstaschen rücken von selbst in ihre Taschen nach.
- With full bags a button at the loot window suggests which cheap item to destroy for more valuable loot, with both prices and a question first.
- Bei voller Tasche schlägt ein Knopf am Plündernfenster vor, welches billige Teil für wertvollere Beute zerstört wird – mit beiden Preisen und einer Rückfrage.
- ezBag's amount box uses the game's own split key, left and right, and passes the amount to the open window. Junk spares what is better than what you wear.
- ezBags Anzahl-Feld nutzt die Teilen-Taste des Spiels, links wie rechts, und gibt die Anzahl an das offene Fenster weiter. Plunder verschont, was besser ist als das Angelegte.

### ezBars

- Bar 1 is off by default. Bar profiles also work without ezMacro.
- Leiste 1 ist ab Werk aus. Leisten-Profile gehen auch ohne ezMacro.

### ezBuff

- Buff food is reminded for every class, checked at all times by default. The symbol on a party frame casts nothing on someone out of range.
- An Buff-Essen wird bei jeder Klasse erinnert, geprüft wird ab Werk immer. Das Symbol am Gruppenrahmen wirkt auf niemanden außer Reichweite.

### ezChat

- The number of chat windows comes from the game; less work in the background.
- Die Zahl der Chatfenster kommt vom Spiel; weniger Arbeit im Hintergrund.

### ezCombat

- The rotation goes onto action bars 1 and 2 at the push of a button, with a preview, a question and “Back”; all buttons are on the first page. It suggests only one of what excludes each other (curses, stings, seals, aspects, armors) and weighs the filler spell against your wand by your values.
- Die Rotation legt sich auf Knopfdruck auf die Aktionsleisten 1 und 2, mit Vorschau, Rückfrage und „Zurück“; alle Knöpfe stehen auf der ersten Seite. Was sich ausschließt (Flüche, Stiche, Siegel, Aspekte, Rüstungen), schlägt sie nur einmal vor, und sie wägt den Füllzauber nach deinen Werten gegen den Zauberstab ab.
- Near death: the rescue ability in the middle symbol, a potion as a small mark, and your own frame glows; a dispel hint on the portrait when you or a party member can be cleansed by you. One slider for the limit (15 % by default).
- Fast tot: die Rettungsfähigkeit im mittigen Symbol, ein Trank als kleine Marke, dazu leuchtet dein Rahmen; ein Bann-Hinweis auf dem Porträt, wenn du dich oder einen Mitspieler bannen kannst. Ein Regler für die Grenze (ab Werk 15 %).
- Combo points are shown only once, the row of your DoTs, the damage comparison and the fight summary are off by default, expiring DoTs and HoTs are announced earlier. A healer by talents also sees damage on the party frames.
- Combo-Punkte stehen nur noch einmal da, die Reihe deiner DoTs, der Schadensvergleich und die Zusammenfassung nach dem Kampf sind ab Werk aus, auslaufende DoTs und HoTs werden früher angesagt. Wer nur laut Talenten Heiler ist, sieht am Gruppenrahmen auch Schaden.

### ezCraft

- The recipe list shows ezGear's arrow and the required level of what you make, is a little wider, and can be ordered by that level (Filter » Order); a click selects the recipe there too.
- Die Rezeptliste zeigt ezGears Pfeil und die nötige Stufe dessen, was du herstellst, ist etwas breiter und lässt sich nach dieser Stufe ordnen (Filter » Reihenfolge); auch dort wählt ein Klick das Rezept.
- “What comes when” and “What is where” for the open profession, with trainers, vendors and quests. The cost line breaks only between its parts.
- „Was kommt wann“ und „Wo kommt was“ für den offenen Beruf, mit Lehrern, Händlern und Quests. Die Kostenzeile bricht nur zwischen ihren Teilen um.

### ezData

- New folder with contributions of other players, checked by the project. It is still empty and can be switched off in the addon list.
- Neuer Ordner mit Beiträgen anderer Spieler, vom Projekt geprüft. Er ist noch leer und lässt sich in der Addon-Liste ausschalten.

### ezGear

- A yellow arrow for what is better as soon as your level or a weapon or armor skill is enough; two-handers are compared with a pair; weapon damage counts. The arrow also stands in the trade window with another player.
- Gelber Pfeil für alles, was besser ist, sobald Stufe oder Waffen- und Rüstungsfertigkeit reichen; Zweihänder werden mit einem Paar verglichen; Waffenschaden zählt. Der Pfeil steht auch im Handelsfenster mit einem anderen Spieler.
- The tooltip names the alts an item helps. The weighting “Automatic” follows your talent tree.
- Der Tooltip nennt die Twinks, denen ein Gegenstand etwas bringt. Die Gewichtung „Automatisch“ folgt deinem Talentbaum.

### ezHeal

- A heal on a party member out of range no longer hits you: by default ezHeal sets the game's self cast to “key press” (this also applies to your action bars) and checks it after login; its switch brings your old value back.
- Eine Heilung auf einen Mitspieler außer Reichweite trifft nicht mehr dich: ezHeal stellt „Selbstwirken“ des Spiels ab Werk auf „Tastendruck“ (das gilt auch für deine Aktionsleisten) und prüft es nach dem Anmelden; sein Schalter holt deinen alten Wert zurück.
- ezHeal says when “Menu” or “Target” is missing in your click casting and brings it back.
- ezHeal sagt, wenn „Menü“ oder „Ziel“ in deinem Klick-Zauber fehlt, und holt es zurück.

### ezLoot

- Possible loot of creatures and the contents of containers also come from contributions, always with their source.
- Mögliche Beute von Gegnern und der Inhalt von Behältern kommen auch aus Beiträgen, immer mit Quelle.

### ezMacro

- Click casting uses Blizzard's own window; the key menu of its own is gone. New switches “Mouseover for allies” and “Mouseover for enemies” for the class macros, both on by default.
- Klick-Zauber laufen über Blizzards eigenes Fenster; das eigene Tastenmenü ist weg. Neue Schalter „Maus über Mitspieler“ und „Maus über Gegner“ für die Klassenmakros, beide ab Werk an.

### ezMap

- Flight times are estimated from the length of the route and your measured speed until a flight is learned. The flight bar is hidden by a right-click.
- Flugzeiten werden aus der Länge der Strecke und deiner gemessenen Geschwindigkeit geschätzt, bis ein Flug gelernt ist. Die Flugleiste blendet sich per Rechtsklick aus.
- The arrow on the minimap is bigger, its tip stands on the target when in sight and moves on inside a quest area. Herbs and ores also from Questie, without double points.
- Der Pfeil auf der Minikarte ist größer, seine Spitze steht in Sicht auf dem Ziel und springt im Questgebiet weiter. Kräuter und Erze auch laut Questie, ohne doppelte Punkte.

### ezMarket, ezWorld

- Both folders have a symbol in the addon list.
- Beide Ordner haben ein Symbol in der Addon-Liste.

### ezMerchant

- “What is where” in the spellbook: class and weapon trainers, riding, armor skills, pet trainers, class quests and books, the nearest first, with a map button. “What comes when” also lists the warlock's grimoires, and ranks taught by books no longer count as waiting at the trainer.
- „Wo kommt was“ im Zauberbuch: Klassenlehrer und Waffenmeister, Reiten, Rüstungsfertigkeiten, Ausbilder der Begleiter, Klassenquests und Bücher, der nächste zuerst, mit Kartenknopf. „Was kommt wann“ nennt auch die Grimoires der Hexenmeister, und Ränge aus Büchern zählen nicht mehr als „wartet beim Lehrer“.
- “Keep what is worth more at the auction house” is off by default; the merchant filter shows yellow arrows.
- „Im Auktionshaus Wertvolles behalten“ ist ab Werk aus; der Händlerfilter zeigt gelbe Pfeile.

### ezPanel

- Bags and ammunition show only the free slots; instance limit 5 per hour as in the current build.
- Taschen und Munition zeigen nur den freien Platz; Instanzgrenze 5 je Stunde wie im aktuellen Build.

### ezQuest

- The leveling route plans targets as areas with a round trip and knows how big they are. Sharing offers a new party member the quests they lack with a button (sharing without a click is off by default) and catches up when several are accepted at once.
- Die Leveling-Route plant Ziele als Gebiet mit Rundgang und kennt deren Größe. Teilen bietet einem neuen Mitspieler die fehlenden Quests mit einem Knopf an (Teilen ohne Klick ist ab Werk aus) und reicht nach, wenn mehrere auf einmal angenommen werden.

### ezTalent

- Every template names the matching rotations and the other way round. Notes on changed talents are up to date with the build; “Best with n points” respects locked rows.
- Jede Vorlage nennt die passenden Rotationen und umgekehrt. Hinweise zu geänderten Talenten sind auf dem Stand des Builds; „Bestes mit n Punkten“ beachtet gesperrte Reihen.

## v1.0.0-beta3

Third beta for WoW Forever: a reworked auction house with shopping lists shared with ezCraft, icon tabs on the profession window, whole combined stacks from the bags with one click, contents of boxes and chests in the tooltip, more townsfolk in the minimap's tracking menu and a clearer experience bar. The introduction now tells in a few lines what each module can do. Many features are still untested in the game; please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced).
Dritte Beta für WoW Forever: ein überarbeitetes Auktionshaus mit Einkaufslisten, die es mit ezCraft teilt, Symbol-Reiter am Berufefenster, ganze zusammengefasste Stapel aus der Tasche mit einem Klick, der Inhalt von Kisten und Truhen im Tooltip, mehr Stadtbewohner im Minikarten-Menü „Aufspüren“ und eine klarere Erfahrungsleiste. Die Einführung erzählt jetzt in wenigen Zeilen, was jedes Modul kann. Vieles ist im Spiel noch ungetestet; Fehler bitte mit der Fehlerliste zum Kopieren melden (Esc » Optionen » AddOns » ezCollection » Erweitert).

### ezCore

- The introduction tells in a few lines what each module can do, next to the question whether to switch it on; the tours match these overviews. “Agree to all” leaves sending letters at the mailbox off and says what you still switch on yourself. Menus have one “All” checkbox instead of “Select all” and “Deselect all”, and checkboxes in menus update right away. Shopping lists are shared by ezAuction and ezCraft (create, rename, delete, add items with Shift+click). Side panels at Blizzard's windows share one width, frame and header. Zones are matched to their map with Questie or QuestieDB, also for Stormwind. If the full auction house scan can't start, the chat line says why.
- Die Einführung erzählt neben der Frage, ob ein Modul eingeschaltet wird, in wenigen Zeilen, was es kann; die Rundgänge passen zu diesem Überblick. „Allem zustimmen“ lässt das Senden von Briefen am Briefkasten aus und sagt, was du weiter selbst einschaltest. Menüs haben einen Haken „Alle“ statt „Alle auswählen“ und „Alle abwählen“, und Haken in Menüs zeigen ihren Stand sofort. Einkaufslisten teilen sich ezAuction und ezCraft (anlegen, umbenennen, löschen, Gegenstände mit Umschalt+Klick hinzufügen). Seitenteile an Blizzards Fenstern haben eine gemeinsame Breite, einen Rahmen und einen Kopf. Gebiete finden ihre Karte über Questie oder QuestieDB, auch Sturmwind. Startet der Komplett-Scan des Auktionshauses nicht, sagt die Chatzeile warum.

### ezAuction

- New layout: “From your bags” on the left at full height, the market always on the right, “Scan prices” at the bottom next to the gold; all side panels are as wide as ezTalent's and use the same list frame. Shopping lists, “Shopping lists”, “Bargains” and “Watched” sit on the left like Blizzard's categories and are deselected the same way; searches use Blizzard's filters. A “Reset” button (red X next to “Recent searches”) clears search text, selection, categories and filters. Shift+click adds an item to the open shopping list. The market shows a month view, gaps in the price history are joined with a dashed line, and a button enlarges the chart. The full scan works again without realm data. The shopping list from ezCraft no longer subtracts what all your characters own. The revenue and “Next:” lines under “Create auction” are gone; the next item stays gold in the bag list. An error with Blizzard's result list is fixed.
- Neue Anordnung: „Aus der Tasche“ links in voller Höhe, der Markt immer rechts, „Preise erfassen“ unten neben dem Gold; alle Seitenteile sind so breit wie bei ezTalent und haben denselben Listenrahmen. Einkaufslisten, „Einkaufslisten“, „Schnäppchen“ und „Beobachtet“ stehen links wie Blizzards Kategorien und lassen sich genauso abwählen; Suchen nutzen Blizzards Filter. Ein Knopf „Zurücksetzen“ (rotes X neben „Letzte Suchen“) leert Suchtext, Auswahl, Kategorien und Filter. Umschalt+Klick legt einen Gegenstand in die offene Einkaufsliste. Der Markt zeigt eine Monatsansicht, Lücken im Preisverlauf sind gestrichelt verbunden, ein Knopf vergrößert das Diagramm. Der Komplett-Scan geht wieder ohne Realm-Daten. Die Einkaufsliste aus ezCraft zieht nicht mehr ab, was alle deine Charaktere besitzen. Erlös- und „Nächster:“-Zeile unter „Auktion erstellen“ entfallen; der nächste Gegenstand bleibt golden in der Taschenliste. Ein Fehler mit Blizzards Ergebnisliste ist behoben.

### ezBag

- A right-click on a combined slot passes on all its stacks at the mailbox, in a trade and at the bank, and sells all of them at a merchant; the slot shows its largest stack first. Shift+right-click opens ezBag's own amount box, as big as Blizzard's split window and at the clicked slot, at a merchant, mailbox, trade or bank up to the total of all stacks; the amount is put into as few stacks as possible. Without a window open the split amount (up to one stack) stays in your hand like with Blizzard; at the guild bank and the auction house Blizzard's window stays. Items dropped on the combined “Free” tile are sorted in right away.
- Ein Rechtsklick auf einen zusammengefassten Platz gibt an der Post, im Handel und an der Bank alle seine Stapel weiter und verkauft beim Händler alle; der Platz zeigt zuerst seinen größten Stapel. Umschalt+Rechtsklick öffnet ezBags eigenes Anzahl-Feld, so groß wie Blizzards Teil-Fenster und am angeklickten Platz, bei Händler, Post, Handel oder Bank bis zur Gesamtzahl aller Stapel; die Anzahl wird zu möglichst wenigen Stapeln zusammengelegt. Ohne offenes Fenster bleibt die geteilte Anzahl (bis zu einem Stapel) in der Hand wie bei Blizzard; an der Gildenbank und im Auktionshaus bleibt Blizzards Fenster. Was auf der zusammengefassten Kachel „Frei“ abgelegt wird, ordnet ezBag gleich ein.

### ezBars

- The introduction says in a few lines what ezBars can do.
- Die Einführung sagt in wenigen Zeilen, was ezBars kann.

### ezBuff

- The introduction says in a few lines what ezBuff can do.
- Die Einführung sagt in wenigen Zeilen, was ezBuff kann.

### ezChat

- In the conversation view the input line whispers the person of the open conversation, and switching back to “General” and the other tabs restores the channel. The whisper sound only plays while you are away. “Show history at login”, which put old whisper, say and yell lines into the general chat, is switched off once for everyone (your own choice counts after that), and neither “Agree to all” nor an import turns it on.
- In der Gesprächsansicht flüstert die Eingabezeile die Person des offenen Gesprächs an, beim Wechsel zurück zu „Allgemein“ und den anderen Reitern kehrt der Kanal zurück. Der Ton bei Flüstern kommt nur noch, wenn du abwesend bist. „Verlauf beim Einloggen zeigen“, das alte Flüster-, Sagen- und Schreien-Zeilen in den allgemeinen Chat stellte, wird einmal für alle ausgeschaltet (danach gilt deine Wahl); „Allem zustimmen“ und ein Import schalten ihn nicht mehr ein.

### ezCombat

- The rotation pages in the spellbook start a section such as “In combat” on a new page and keep even spacing. The cheat sheet shows the full rotation name and folds the calculation details away.
- Die Rotations-Seiten im Zauberbuch beginnen einen Abschnitt wie „Im Kampf“ auf einer neuen Seite und halten gleiche Abstände. Der Spickzettel zeigt den Namen der Rotation ganz und klappt die Berechnungs-Angaben ein.

### ezCraft

- Icon tabs on the profession window like ezAuction and ezTalent; the side panel is as wide as ezTalent's. The “Recipe” view is gone; shopping lists are the default view and can be created, renamed and deleted; Shift+click adds items or recipes. Buttons and a cost line sit in the recipe area. “Auction house” searches every reagent right away while the auction house is open, otherwise it remembers them for the next visit. New items worth disenchanting bring a question: Disenchant, No or Never.
- Symbol-Reiter am Berufefenster, im Stil von ezAuction und ezTalent; das Seitenteil ist so breit wie bei ezTalent. Die Ansicht „Rezept“ entfällt; Einkaufslisten sind die Grundansicht und lassen sich anlegen, umbenennen und löschen; Umschalt+Klick fügt Gegenstände oder Rezepte hinzu. Knöpfe und eine Kostenzeile stehen im Rezeptbereich. „Auktionshaus“ sucht bei offenem Auktionshaus sofort jede Zutat, sonst merkt es sie für den nächsten Besuch vor. Neue Gegenstände, die sich zum Entzaubern lohnen, lösen eine Frage aus: Entzaubern, Nein oder Niemals.

### ezGear

- The introduction and tour say in a few lines what ezGear can do.
- Einführung und Rundgang sagen in wenigen Zeilen, was ezGear kann.

### ezHeal

- Blizzard's click casting panel docks to the right of the spellbook and moves with it; closing the spellbook closes it too, and closing the panel keeps the spellbook open.
- Blizzards Klick-Belegung dockt rechts am Zauberbuch an und wandert mit; schließt du das Zauberbuch, geht sie mit zu, schließt du sie, bleibt das Zauberbuch offen.

### ezLoot

- The tooltip of opened bags, boxes, lockboxes and chests shows what was inside, from your own openings and, when Questie runs, what they can contain according to Questie.
- Der Tooltip geöffneter Beutel, Kisten, Schließkassetten und Truhen zeigt, was darin war – aus deinen eigenen Öffnungen und, wenn Questie läuft, was sie laut Questie enthalten können.

### ezMacro

- Menus use the one “All” checkbox; the introduction says in a few lines what ezMacro can do.
- Menüs nutzen den einen Haken „Alle“; die Einführung sagt in wenigen Zeilen, was ezMacro kann.

### ezMail

- A right-click on a combined bag slot attaches all its stacks to the letter. Menus use the one “All” checkbox; the tour shows the address book.
- Ein Rechtsklick auf einen zusammengefassten Taschenplatz hängt alle seine Stapel an den Brief. Menüs nutzen den einen Haken „Alle“; der Rundgang zeigt das Adressbuch.

### ezMap

- The minimap menu “Tracking” has one trainer entry, flight masters one by one in a submenu, vendors of your zone at Blizzard's “Repair” and an “All” checkbox in place of “Deselect all”; innkeepers, stable masters, auctioneers, bankers and battlemasters get arrows like the trainers and cover the whole continent. Trainers, weapon masters and vendors come from Questie when it runs. The ezMap button and the menu look alike. A new option puts the mail icon at the top right of the minimap, with or without the compact minimap.
- Das Minikarten-Menü „Aufspüren“ hat einen Lehrer-Eintrag, Flugmeister einzeln in einem Untermenü, Händler deiner Zone an Blizzards „Reparieren“ und einen Haken „Alle“ an der Stelle von „Alle abwählen“; Gastwirte, Stallmeister, Auktionatoren, Bankiers und Kampfmeister bekommen Pfeile wie die Lehrer und reichen über den ganzen Kontinent. Lehrer, Waffenmeister und Händler stammen aus Questie, wenn es läuft. ezMap-Knopf und Menü sehen gleich aus. Ein neuer Schalter setzt das Postsymbol oben rechts an die Minikarte, mit und ohne kompakte Minikarte.

### ezMerchant

- The spellbook page “What comes when” starts each section on a new page, keeps even spacing and shows the spell's description instead of grey details.
- Die Zauberbuch-Seite „Was kommt wann“ beginnt jeden Abschnitt auf einer neuen Seite, hält gleiche Abstände und zeigt die Beschreibung des Zaubers statt grauer Angaben.

### ezPanel

- One switch “Other characters in tooltip” instead of five; menus use the one “All” checkbox.
- Ein Schalter „Andere Charaktere im Tooltip“ statt fünf; Menüs nutzen den einen Haken „Alle“.

### ezQuest

- The experience bar shows rested experience again, right after the gold area of your finished quests; Blizzard's rested mark moves along with it, and the stripe under the blue is gone. The levelling route stays in your zone first, the next zone follows as an arrow at the edge, and no line runs across beside the map.
- Die Erfahrungsleiste zeigt die Erholung wieder, direkt nach der goldenen Fläche der fertigen Quests; Blizzards Erholungs-Marke wandert mit, der Streifen unter dem Blau ist weg. Die Leveling-Route bleibt zuerst in deiner Zone, die nächste Zone folgt als Pfeil am Rand, und keine Linie läuft mehr quer neben der Karte.

### ezSocial

- The introduction says in a few lines what ezSocial can do.
- Die Einführung sagt in wenigen Zeilen, was ezSocial kann.

### ezTalent

- The chosen template is highlighted the same way in “Advice” and “Templates”; the recommended template needs no extra background. All side panels look alike, with the header above the frame and the chosen tab in gold; the template sits at the top of the talent window. “Best with n points” shows where it comes from, and its checkbox loads at once.
- Die gewählte Vorlage ist in „Empfehlung“ und „Vorlagen“ gleich hervorgehoben; die empfohlene Vorlage braucht keinen eigenen Hintergrund. Alle Seitenteile sehen gleich aus, mit dem Kopf über dem Kasten und dem gewählten Reiter in Gold; die Vorlage steht oben im Talentfenster. „Bestes mit n Punkten“ zeigt seine Herkunft, sein Haken lädt sofort.

## v1.0.0-beta2

Second beta for WoW Forever: a compact minimap, a talent advisor with play styles, gear advice from your talents, clearer rotations and party frames. “Agree to all” in the introduction now turns on, besides the actions without a click listed there, every other feature that is off by default and allowed by Blizzard's rules – except pure looks and anything that risks Blizzard's rules or a safeguard. Many features are still untested in the game; please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced).
Zweite Beta für WoW Forever: eine kompakte Minikarte, eine Talent-Empfehlung nach Spielweise, Ausrüstungs-Empfehlung aus deinen Talenten, verständlichere Rotationen und Gruppenrahmen. „Allem zustimmen“ in der Einführung schaltet jetzt neben den dort aufgeführten Abläufen ohne Klick auch jede andere Funktion ein, die ab Werk aus ist und die Blizzards Regeln erlauben – außer reiner Optik und allem, was Blizzards Regeln oder einen Schutz riskiert. Vieles ist im Spiel noch ungetestet; Fehler bitte mit der Fehlerliste zum Kopieren melden (Esc » Optionen » AddOns » ezCollection » Erweitert).

### ezCore

- “Agree to all” (Introduction) switches on every feature that is off by default and allowed by Blizzard's rules, for example “Move Blizzard windows”; looks (marks, scaling, extra texts) stay your choice, and anything that risks Blizzard's rules or a safeguard (sends, picks, uses up or pays without a click, or lifts a safeguard) stays off. The confirmation names what stays off because of Blizzard's rules, the short overview also what stays your choice. The colour-blind marks on glowing buttons (off by default) use clear signs: > use now, + ready, ? missing or renew, ! right now. Icons fill their round or square frame. Shared quest colours by level for all modules, as in Blizzard's quest log.
- „Allem zustimmen“ (Einführung) schaltet jede Funktion ein, die ab Werk aus ist und die Blizzards Regeln erlauben, etwa „Blizzard-Fenster verschieben“; Optik (Zeichen, Skalierung, zusätzliche Texte) bleibt deine Wahl, und alles, was Blizzards Regeln oder einen Schutz riskiert (sendet, wählt, verbraucht oder zahlt ohne Klick, hebt eine Sicherung auf), bleibt aus. Die Rückfrage nennt, was wegen Blizzards Regeln aus bleibt, die Kurzfassung auch, was deine Wahl bleibt. Die Farbenblind-Zeichen an leuchtenden Knöpfen (ab Werk aus) haben klare Zeichen: > jetzt nutzen, + bereit, ? fehlt oder erneuern, ! sofort. Symbole füllen ihren runden oder eckigen Rahmen. Gemeinsame Questfarben nach Stufe für alle Module, wie in Blizzards Questlog.

### ezAuction

- “Agree to all” also switches on “Sellable on other characters”.
- „Allem zustimmen“ schaltet auch „Bei anderen Charakteren verkaufbar“ ein.

### ezBuff

- The buff button on a party frame shows a missing buff without a debuff border, and its tooltip explains symbol and sign. Stones and oils only go onto a weapon that takes them (sharpening stones on blades, weightstones on blunt weapons, oils as your class uses them). “Agree to all” also switches on “Campfire buff”.
- Der Buff-Knopf am Gruppenrahmen zeigt einen fehlenden Buff ohne Debuff-Rand, sein Tooltip erklärt Symbol und Zeichen. Steine und Öle kommen nur auf eine Waffe, die sie annimmt (Wetzsteine auf Klingen, Gewichtssteine auf Wuchtwaffen, Öle je nach Klasse). „Allem zustimmen“ schaltet auch „Lagerfeuer-Buff“ ein.

### ezChat

- “Agree to all” also switches on “Save say, yell and emotes” and “Arrow keys without Alt”.
- „Allem zustimmen“ schaltet auch „Sagen, Schreien und Emotes speichern“ und „Pfeiltasten ohne Alt“ ein.

### ezCombat

- Rotations checked against current Forever guides; steps that rest on an assumption show an orange “Assumption” line in their tooltip on the spellbook's Rotation page. Affliction: Corruption before Bane of Agony, Nightfall Shadow Bolt before Drain Life; Reckless Swings for Arms and Fury; Kidney Shot and Healing Touch in the lists. Resource steps work even when the game hides the exact number; buttons only glow when the ability is ready or almost ready. Party frames: bars sit below Blizzard's frame, half as high as the mana bar, with the numbers written out to the right (switches “Numbers on the group frames” and “Only what concerns your role”). “Agree to all” also switches on interrupts, dispels, deaths and threat on group frames and “Summary after combat”.
- Rotationen gegen aktuelle Forever-Ratgeber geprüft; Schritte, die auf einer Annahme beruhen, zeigen in ihrem Tooltip auf der Zauberbuch-Seite „Rotation“ eine orange Zeile „Annahme“. Gebrechen: Verderbnis vor Omen der Pein, Nachtfall-Schattenblitz vor Lebensentzug; Tollkühne Schwünge für Waffen und Furor; Nierenhieb und Heilende Berührung in den Listen. Schritte mit Kraft funktionieren auch, wenn das Spiel die genaue Zahl verbirgt; Knöpfe leuchten nur, wenn die Fähigkeit bereit oder fast bereit ist. Gruppenrahmen: Balken unter Blizzards Rahmen, halb so hoch wie der Manabalken, die Zahlen ausgeschrieben rechts daneben (Schalter „Zahlen an den Gruppenrahmen“ und „Nur, was deine Rolle betrifft“). „Allem zustimmen“ schaltet auch Unterbrechungen, Bannungen, Tode und Aggro an Gruppenrahmen und „Zusammenfassung nach dem Kampf“ ein.

### ezGear

- With ezTalent running, “Automatic” weights come from ezTalent's model for your play style (the questionnaire on the “Advice” tab, otherwise your talents); hold Shift on a tooltip to see the source. The tooltip of a melee weapon says whether it fits your play style (green) or what your play style uses (orange); a shield is marked when your play style wants one. Your own choice of role or Pawn scale stays untouched.
- Läuft ezTalent, kommen die Gewichte unter „Automatisch“ aus ezTalents Rechenmodell für deine Spielweise (Fragebogen im Reiter „Empfehlung“, sonst deine Talente); mit Umschalt nennt der Tooltip die Quelle. Der Tooltip einer Nahkampfwaffe sagt, ob sie zu deiner Spielweise passt (grün) oder was deine Spielweise nutzt (orange); ein Schild wird markiert, wenn deine Spielweise einen will. Eine eigene Wahl (Rolle, Pawn-Skala) bleibt unberührt.

### ezHeal

- ezHeal writes all click bindings: macros put on a key from ezMacro and rank updates go through it, so “Undo” knows them and its question names what changed last.
- ezHeal schreibt alle Klick-Belegungen: Makros, die ezMacro auf eine Taste legt, und Rang-Aktualisierungen laufen darüber, so kennt „Zurück“ sie, und seine Rückfrage nennt, was zuletzt geändert wurde.

### ezMacro

- Fishing on its own key (entry in Blizzard's key bindings); the icon puts Blizzard's “Fishing” spell on an action bar. Click-casting explained in the tooltip and per key in the menu; “Buff group” in the “One-click” tab. Poison (Rogue), weapon imbue (Shaman), stone or oil (every class) per hand, only for weapons that take them. The header of “From your abilities” opens its own page. Mouse-over resurrection for Paladin, Shaman and Druid. “Type: All” sits centred on the divider. “Agree to all” also switches on “Note automatic emotes in my chat”.
- Angeln mit eigener Taste (Eintrag in Blizzards Tastaturbelegung); das Symbol legt Blizzards Zauber „Angeln“ auf eine Aktionsleiste. Klick-Zauber im Tooltip und je Taste im Menü erklärt; „Durchbuffen“ im Reiter „Ein-Klick“. Gift (Schurke), Waffenzauber (Schamane), Stein oder Öl (jede Klasse) je Hand, nur für Waffen, die sie annehmen. Die Kopfzeile „Aus deinen Fähigkeiten“ öffnet eine eigene Seite. Wiederbeleben per Maus für Paladin, Schamane und Druide. „Art: Alle“ steht mittig auf der Trennleiste. „Allem zustimmen“ schaltet auch „Automatische Emotes in meinem Chat vermerken“ ein.

### ezMail

- “Agree to all” also switches on “Fill in last recipient”.
- „Allem zustimmen“ schaltet auch „Letzten Empfänger eintragen“ ein.

### ezMap

- New switch “Compact minimap (box below, coordinates in it)” (off by default, on with “Agree to all”): Blizzard's coordinates between location and clock, magnifier and calendar on the ring, round buttons, the addon compartment right of the calendar; with ezPanel, location and clock move onto the bar and the minimap stops just below it. “Agree to all” also switches on “Rare enemy alert”.
- Neuer Schalter „Kompakte Minikarte (Kästchen unten, Koordinaten darin)“ (ab Werk aus, an mit „Allem zustimmen“): Blizzards Koordinaten zwischen Ort und Uhr, Lupe und Kalender auf dem Ring, runde Knöpfe, das Addon-Fach rechts vom Kalender; mit ezPanel wandern Ort und Uhr auf die Leiste, und die Minikarte endet knapp darunter. „Allem zustimmen“ schaltet auch „Hinweis auf seltene Gegner“ ein.

### ezPanel

- “Reset settings” arranges the bar anew: volume, experience, gold, bags and durability on the left, friends and group messages (when switched on) in the middle, location and clock on the right. “Reserve space at the top” is off by default for new setups and comes on with “Agree to all”.
- „Einstellungen zurücksetzen“ ordnet die Leiste neu: Lautstärke, Erfahrung, Gold, Taschen und Haltbarkeit links, Freunde und Gruppen-Nachrichten (wenn eingeschaltet) in der Mitte, Ort und Uhr rechts. „Platz oben für die Leiste“ ist bei neuen Einrichtungen ab Werk aus und kommt mit „Allem zustimmen“.

### ezQuest

- The levelling route weighs each quest by its level against yours and by the time it takes, and the tooltip “Why at this point:” explains the place. The route arrow on the minimap is larger, with an “Arrow size” slider. The experience bar tooltip is wider, with amounts on the right and the colours of the bar explained. Your rested bonus stays visible on the bar: it starts after your finished quests, as quest experience does not use it up. The quest colours on the bar now match the swatches in the tooltip, and the rested marker moves on by your finished quests (can be turned off).
- Die Leveling-Route gewichtet jede Quest nach ihrer Stufe im Vergleich zu deiner und nach dem Zeitaufwand, und der Tooltip „Warum an dieser Stelle:“ erklärt den Platz. Der Pfeil der Route auf der Minikarte ist größer, mit Regler „Größe des Pfeils“. Der Tooltip der Erfahrungsleiste ist breiter, mit Mengen rechts und erklärten Farben der Leiste. Deine Erholung bleibt auf der Leiste zu sehen: sie beginnt nach den fertigen Quests, denn Quest-Erfahrung verbraucht keine Erholung. Die Questfarben auf der Leiste passen jetzt zu den Farbproben im Tooltip, und die Erholungs-Marke rückt um die fertigen Quests weiter (abschaltbar).

### ezSocial

- Levels in the friends list and the Who list use Blizzard's quest colours, based on your effective level.
- Stufen in der Freundesliste und der Wer-Liste haben Blizzards Questfarben, bezogen auf deine wirksame Stufe.

### ezTalent

- New “Advice” tab: a short questionnaire (“How do you want to play?”) recommends a build for your play style, including weapon, pet or form variants and PvP builds for every damage and healing spec (some equal the main build). “Rate” compares your own tree with the best build of the model at exactly your number of points; “Effects” shows your character stats as a table (now, preview, comparison). The computed builds come from a revised model for all classes.
- Neuer Reiter „Empfehlung“: Ein kurzer Fragebogen („Wie willst du spielen?“) empfiehlt eine Verteilung für deine Spielweise, mit Varianten nach Waffe, Begleiter oder Gestalt und PvP-Verteilungen für jede Schadens- und Heiler-Spezialisierung (manche gleichen der Grundverteilung). „Bewerten“ vergleicht deinen eigenen Baum mit der besten Verteilung des Modells bei genau deiner Punktzahl; „Auswirkungen“ zeigt deine Charakterwerte als Tabelle (jetzt, Vorschau, Vergleich). Die berechneten Verteilungen stammen aus einem überarbeiteten Modell für alle Klassen.

## v1.0.0-beta1

First public version for WoW Forever. Every module is its own addon and can be switched on and off separately; all of them need the included base `ezCore` (shown as “ezCollection (Base)”) and the two storage folders `ezWorld` and `ezMarket`. New here? Esc » Options » AddOns » ezCollection » Introduction (or `/ez intro`) explains every module in a few sentences. Settings: Esc » Options » AddOns » ezCollection. Many features have not been tested in the game yet – please report errors with the copyable error list (Esc » Options » AddOns » ezCollection » Advanced). Whatever runs without your click and costs gold, sells, sends mail or changes Blizzard's displays is off by default – including ezQuest's “Make quest objects in the world sparkle” and “Icons above quest objects, herbs and ores”, which switch Blizzard's outline mode and interaction icons (Blizzard's values come back when you switch them off); ezCollection explains such a feature once at the matching Blizzard window, with an “Enable” button (Esc » Options » AddOns » ezCollection » Advanced: “Hints about actions without a click”, “Show hints again”).
Erste öffentliche Fassung für WoW Forever. Jedes Modul ist ein eigenes Addon und lässt sich einzeln ein- und ausschalten; alle brauchen die mitgelieferte Basis `ezCore` („ezCollection (Basis)“) und die beiden Speicher-Ordner `ezWorld` und `ezMarket`. Neu dabei? Esc » Optionen » AddOns » ezCollection » Einführung (oder `/ez einführung`) erklärt jedes Modul in wenigen Sätzen. Einstellungen: Esc » Optionen » AddOns » ezCollection. Vieles ist im Spiel noch ungetestet – Fehler bitte mit der Fehlerliste zum Kopieren melden (Esc » Optionen » AddOns » ezCollection » Erweitert). Was ohne deinen Klick Gold kostet, verkauft, Briefe sendet oder Blizzards Anzeigen umstellt, ist ab Werk aus – auch ezQuests „Quest-Objekte in der Welt funkeln lassen“ und „Symbole über Quest-Objekten, Kräutern und Erzen“, die Blizzards Umriss-Modus und Interaktionssymbole umstellen (Blizzards Werte kommen beim Ausschalten zurück); ezCollection erklärt so eine Funktion einmal am passenden Blizzard-Fenster, mit Knopf „Einschalten“ (Esc » Optionen » AddOns » ezCollection » Erweitert: „Hinweise auf Abläufe ohne Klick“, „Hinweise erneut zeigen“).

### ezCore

- Introduction to the addon and every module, offered once at the first start (Esc » Options » AddOns » ezCollection » Introduction, `/ez intro`, an “Introduction” button on every module page): short on one page or module by module, with every consent and every action without a click in one list. Small item icons in front of items in tooltips and clear gaps between tooltip sections; map icons without dark square frames; the spots of the modules at Blizzard's party frames sit inside the frame instead of between two frames; times are labelled as local time or server time. One behaviour in the addon compartment for all modules (left click: window or main function, right click: settings). Developer tools of the data probe only work with the developer switch.
- Einführung in das Addon und jedes Modul, beim ersten Start einmal angeboten (Esc » Optionen » AddOns » ezCollection » Einführung, `/ez einführung`, Knopf „Einführung“ auf jeder Modulseite): kurz auf einer Seite oder Modul für Modul, alle Einverständnisse und alle Abläufe ohne Klick in einer Liste. Kleine Symbole vor Gegenständen im Tooltip und klare Abstände zwischen den Abschnitten; Kartensymbole ohne dunkle eckige Rahmen; die Plätze der Module an Blizzards Gruppenrahmen liegen im Rahmen statt zwischen zwei Rahmen; Zeiten sind als Ortszeit oder Serverzeit beschriftet. Ein Verhalten im Addon-Fach für alle Module (Linksklick: Fenster oder Hauptfunktion, Rechtsklick: Einstellungen). Entwicklerwerkzeuge der Daten-Probe wirken nur mit dem Entwicklerschalter.
- Shared base for all modules: one settings category with a page per module, character data of all your alts, item, recipe, spell and dungeon knowledge read from the game client, price knowledge, contacts, chat channels, history of loot, gold, mail and auctions, item and unit tooltips, a mail queue, moving Blizzard frames (off by default), comfort switches, auras and cooldowns even while combat data is restricted, hints about actions without a click (once per feature, with an “Enable” button) and a copyable error list. Includes the storage addons `ezWorld` (discovery database: what dropped where, vendors, trainers, gathering spots, entrances, flight times) and `ezMarket` (prices).
- Gemeinsame Basis aller Module: eine Einstellungs-Kategorie mit einer Seite je Modul, Charakterdaten aller Twinks, Item-, Rezept-, Zauber- und Dungeon-Wissen aus dem Client, Preis-Wissen, Kontakte, Chat-Kanäle, Verlauf von Beute, Gold, Post und Auktionen, Tooltips für Gegenstände und Einheiten, Post-Warteschlange, Blizzard-Fenster verschieben (ab Werk aus), Komfort-Schalter, Auren und Abklingzeiten auch bei gesperrten Kampfdaten, Hinweise auf Abläufe ohne Klick (einmal je Funktion, mit Knopf „Einschalten“) und eine Fehlerliste zum Kopieren. Dazu die Speicher-Addons `ezWorld` (Entdecker-Datenbank: Beute, Händler, Lehrer, Fundorte, Eingänge, Flugzeiten) und `ezMarket` (Preise).

### ezBag

- Shows where your other characters' items lie – bags, bank, guild bank – right at the slot and in the tooltip (switch “Show item location”). “Make room” only carries out the kind you chose and never sells in combat; button “Reset settings”.
- Zeigt, wo die Gegenstände deiner anderen Charaktere liegen – Tasche, Bank, Gildenbank – direkt am Platz und im Tooltip (Schalter „Fundort zeigen“). „Platz schaffen“ führt nur die gewählte Art aus und verkauft nie im Kampf; Knopf „Einstellungen zurücksetzen“.
- Blizzard's own bags and bank in framed, adjustable groups; alts, guild bank, collections and library books; withdrawing from bank and guild bank; bags open with the trade window; “make room” suggestions; marks for items worth more at the auction house. Selling junk at vendors is off by default (hint with an “Enable” button at the vendor) and never happens in combat.
- Blizzards Tasche und Bank in eingerahmten, anpassbaren Gruppen; Twinks, Gildenbank, Sammlungen und Bibliotheksbücher; Entnahme aus Bank und Gildenbank; Tasche öffnet mit dem Handelsfenster; Vorschläge „Platz schaffen“; Marke für Gegenstände, die im Auktionshaus mehr wert sind. Plunder beim Händler verkaufen ist ab Werk aus (Hinweis mit Knopf „Einschalten“ am Händler) und geschieht nie im Kampf.

### ezMail

- Mail to your alts works like mail to contacts; greyed-out menu entries say why.
- Post an deine Twinks geht wie an Kontakte; ausgegraute Menüeinträge sagen, warum.
- Comfort for Blizzard's mail window: address book, selecting several letters, filtered “open all”, more than 12 stacks per send, expiry warning, sender rules, sending gold, searching the inbox, history and statistics, value of attachments with source and age.
- Komfort für Blizzards Postfenster: Adressbuch, mehrere Briefe auswählen, gefiltertes „Alle öffnen“, mehr als 12 Stapel, Ablaufwarnung, Absender-Regeln, Gold überweisen, Posteingang durchsuchen, Verlauf und Statistik, Wert der Anhänge mit Quelle und Alter.

### ezChat

- Pointing at a link in the conversation window shows its tooltip without a click. Sending whispers typed in the normal chat later and automatic replies are off by default (hint with an “Enable” button at the chat frame); forgetting an alt also clears its chat data.
- Zeigt die Maus im Gesprächsfenster auf einen Link, erscheint sein Tooltip ohne Klick. Später nachsenden, was du im normalen Chat geflüstert hast, und automatische Antworten sind ab Werk aus (Hinweis mit Knopf „Einschalten“ am Chatfenster); ein vergessener Twink verliert auch seine Chat-Daten.
- Lasting chat history, conversations in the chat frame with visible Send and Dock/Undock buttons, messages to offline players (also by mail), clickable links, highlighting, alerts, search, spam filter, behaviour per situation, Blizzard's player menu in the conversation header; can dock to the friends list. Sending waiting messages as letters by itself at the mailbox is off by default (it costs postage; hint with an “Enable” button at the mailbox); retrying a whisper stops after 12 tries or 24 hours.
- Dauerhafter Chatverlauf, Gespräche im Chatfenster mit sichtbaren Knöpfen „Senden“ und „Andocken“/„Lösen“, Nachrichten an Offline-Spieler (auch per Brief), anklickbare Links, Hervorheben, Alarme, Suche, Spam-Filter, Verhalten je Lage, Blizzards Spieler-Menü im Gesprächskopf; dockt an die Freundesliste an. Wartende Nachrichten von selbst als Brief am Briefkasten senden ist ab Werk aus (kostet Porto; Hinweis mit Knopf „Einschalten“ am Briefkasten); erneutes Flüstern hört nach 12 Versuchen oder 24 Stunden auf.
- Chat history at login is off by default (switch on the ezChat page) and comes without header and footer lines.
- Der Verlauf beim Einloggen ist ab Werk aus (Schalter auf der Seite von ezChat) und kommt ohne Kopf- und Endzeile.

### ezPanel

- Colours of the bar follow Blizzard's colour roles; the consent box of the introduction also switches automatic repair off; repair, selling grey items and switches on the bar never act in combat.
- Die Farben der Leiste folgen Blizzards Farbrollen; das Häkchen der Einführung schaltet auch das automatische Reparieren aus; Reparieren, Graues verkaufen und Schalter auf der Leiste wirken nie im Kampf.
- Information bar in Blizzard's style with blocks (lockouts of all alts, minimap buttons, gold and loot history, error counter, auctions, gathering and more); makes room at the top of the screen (can be switched off, never in combat); other modules can add blocks and warnings. Automatic repair is off by default (hint with an “Enable” button at the vendor).
- Info-Leiste im Blizzard-Stil mit Bausteinen (Sperren aller Twinks, Minikarten-Knöpfe, Gold- und Beute-Verlauf, Fehlerzähler, Auktionen, Sammeln und mehr); schafft oben Platz (abschaltbar, nie im Kampf); andere Module hängen Bausteine und Meldungen an. Automatisch reparieren ist ab Werk aus (Hinweis mit Knopf „Einschalten“ am Händler).

### ezMacro

- Short command `/ezmc` (besides `/ezmacro`); bar profiles from shared text are checked before they are used; automatic thanking and spitting explain themselves once at Blizzard's macro window (hint with an “Enable” button).
- Kurzbefehl `/ezmc` (neben `/ezmacro`); Leisten-Profile aus geteiltem Text werden vor dem Übernehmen geprüft; automatisches Danken und Spucken erklären sich einmal an Blizzards Makroverwaltung (Hinweis mit Knopf „Einschalten“).
- Ready-made macros for every class and race (templates checked against the client tables, plus macros from your own spells), macros grouped by kind, updating spell ranks with glow, one-click macros (food, drink, bandage, potion, mount, hearthstone), fishing with one key, announcements, emote macros and emote bars, bar profiles, long macros, saving and sharing macros. Automatic emotes (off by default) recognise foreign healers only by Blizzard's heal prediction and your killer only by the death recap – never by the combat log.
- Fertige Makros für jede Klasse und jedes Volk (Vorlagen gegen die Client-Tabellen abgeglichen, dazu Makros aus deinen eigenen Fähigkeiten), Makros nach Art gruppiert, Ränge aktualisieren mit Leuchten, Ein-Klick-Makros (Essen, Trinken, Verband, Heiltrank, Reittier, Ruhestein), Angeln mit einer Taste, Ansagen, Emote-Makros und Emote-Leisten, Leisten-Profile, lange Makros, Makros sichern und teilen. Automatische Emotes (ab Werk aus) erkennen fremde Heiler nur über Blizzards Heilvorhersage und deinen Mörder nur über den Todesrückblick – nie über das Kampflog.

### ezCombat

- Less text: the next ability above your character shows only its icon (choice “Text below the icon”: off, name only, everything); damage, healing and aggro at Blizzard's party frames sit inside the frame. Rotations shared as text are checked before use.
- Weniger Text: die nächste Fähigkeit über dem Charakter zeigt nur ihr Symbol (Auswahl „Text unter dem Symbol“: aus, nur Name, alles); Schaden, Heilung und Aggro an Blizzards Gruppenrahmen liegen im Rahmen. Als Text geteilte Rotationen werden vor dem Übernehmen geprüft.
- Combat help in Blizzard's style: the next action of the rotation glows on your action button (per class and talent tree), expiring DoTs and HoTs, reactive abilities, swing timer extras, energy tick, five-second rule, totem and weapon enchant timers (poisons, oils, stones), cooldown numbers; damage, healing and more (top 3, interrupts, dispels, deaths, aggro) at Blizzard's party and raid frames; summary after combat; rotation page in the spellbook as a cheat sheet. In combat the suggestion uses only values the game shows openly; “Count when the game locks values” is off by default (hint with an “Enable” button at the spellbook).
- Kampfhilfen im Blizzard-Stil: die nächste Aktion der Rotation leuchtet am Aktionsknopf (je Klasse und Talentbaum), auslaufende DoTs und HoTs, reaktive Fähigkeiten, Schlagtimer-Extras, Energie-Tick, 5-Sekunden-Regel, Totem- und Waffen-Timer (Gifte, Öle, Steine), Zahlen auf Abklingzeiten; Schaden, Heilung und mehr (erste drei Plätze, Unterbrechungen, Bannungen, Tode, Aggro) an Blizzards Gruppen- und Raidrahmen; Zusammenfassung nach dem Kampf; Seite „Rotation“ im Zauberbuch als Spickzettel. Im Kampf nutzt die Empfehlung nur Werte, die das Spiel offen zeigt; „Mitzählen, wenn das Spiel Werte sperrt“ ist ab Werk aus (Hinweis mit Knopf „Einschalten“ am Zauberbuch).
- Rotation pages in the spellbook: click a step to swap the ability, drag it to change the order, right-click to turn it off (not in combat); “Create” next to “Choose another” starts a rotation of your own; template tooltips are wide with spacing.
- Rotationsseiten im Zauberbuch: Klick auf einen Schritt tauscht die Fähigkeit, Ziehen ändert die Reihenfolge, Rechtsklick schaltet ihn aus (nicht im Kampf); „Erstellen“ neben „Andere wählen“ beginnt eine eigene Rotation; die Tooltips der Vorlagen sind breit und mit Abständen.

### ezGear

- Gear check of the group at Blizzard's raid window (button “Check group”, only on your click, never in combat): average item level, missing enchantments and empty slots per member.
- Ausrüstungs-Check der Gruppe an Blizzards Schlachtzugsfenster (Knopf „Gruppe prüfen“, nur auf deinen Klick, nie im Kampf): Ø-Itemlevel, fehlende Verzauberungen und leere Plätze je Mitglied.
- Recognises better gear: arrow on bag slots and quest rewards, item level at the character frame and when inspecting, stat weights, profiles per character, class or specialisation, equipment sets, durability, “gear to chat”.
- Bessere Ausrüstung erkennen: Pfeil auf Taschenplätzen und Questbelohnungen, Itemlevel am Charakterfenster und beim Betrachten, Gewichtung, Profile je Charakter, Klasse oder Spezialisierung, Ausrüstungssets, Haltbarkeit, „Ausrüstung in den Chat“.

### ezMerchant

- Automatic repair, junk selling and restocking never act in combat; item icons and gaps in the tooltip like everywhere else.
- Automatisch reparieren, Plunder verkaufen und Vorrat auffüllen wirken nie im Kampf; Symbole und Abstände im Tooltip wie überall.
- Vendors and trainers: “learn all”, “what comes when” as a spellbook page, wider vendor frame, automatic repair and junk selling, restocking, trainers on the map, pet trainer help, warning when an item is worth more at the auction house. Automatic repair, junk selling and restocking are off by default, each with a hint and an “Enable” button at the vendor.
- Händler und Lehrer: „Alles lernen“, „Was kommt wann“ als Seite im Zauberbuch, breiteres Händlerfenster, automatisch reparieren und Plunder verkaufen, Vorrat auffüllen, Lehrer auf der Karte, Hilfe beim Tierausbilder, Warnung „im Auktionshaus mehr wert“. Automatisch reparieren, Plunder verkaufen und Vorrat auffüllen sind ab Werk aus, je mit Hinweis und Knopf „Einschalten“ am Händler.

### ezSocial

- A hint at Blizzard's friends list for actions without a click (accept summons and resurrections, decline duels and invitations from strangers); one look for tooltips and buttons.
- Hinweis an Blizzards Freundesliste für Abläufe ohne Klick (Beschwörung und Wiederbelebung annehmen, Duelle und Einladungen von Fremden ablehnen); ein Aussehen für Tooltips und Knöpfe.
- Group finder help with classes, roles and levels; group messages from chat sorted by dungeon; “invite to guild” in the player menu.
- Gruppensuche mit Klassen, Rollen und Stufen; Gruppen-Nachrichten aus dem Chat nach Dungeon; „In Gilde einladen“ im Spieler-Menü.

### ezQuest

- Experience of your quests as a preview on Blizzard's experience bar (finished quests bright, all quests pale, tooltip with the level after turning in). Share accepted quests with your group automatically (off by default, hint with an “Enable” button) or with one click (“Share now”). The levelling route calculates by itself, recalculates when you enter another zone, groups goals of one quest into one step and no longer zigzags. Section “Sparkle and highlight” for quest items in bags and loot window; the tooltip says that only lootable objects sparkle.
- Erfahrung deiner Quests als Vorschau auf Blizzards Erfahrungsleiste (fertige Quests hell, alle Quests blass, Tooltip mit der Stufe nach der Abgabe). Angenommene Quests automatisch mit der Gruppe teilen (ab Werk aus, Hinweis mit Knopf „Einschalten“) oder mit einem Klick („Jetzt teilen“). Die Leveling-Route rechnet von selbst, rechnet beim Wechsel in eine andere Zone neu, fasst Ziele einer Quest zu einem Schritt zusammen und läuft nicht mehr im Zickzack. Abschnitt „Funkeln und Hervorheben“ für Quest-Gegenstände in Tasche und Beutefenster; der Tooltip sagt, dass nur plünderbare Objekte funkeln.
- Adds to Questie and Blizzard's quest windows: level in front of every quest in NPC dialogues, quest items (also ordinary goods a quest needs), automatic accept and turn-in with the checkbox “Automatic” (off by default; never quests that cost gold, quests from players, grey or repeatable quests unless you allow them), new Forever quests tinted, dungeon quests with level range and entrance, quest ID in the quest log tooltip.
- Levelling route through your own quest log (gear menu at the quest log, ezMap's map button, `/ezq route`): the next steps in an order that brings much experience early and avoids walking twice, your level projected along the way (a quest that would turn grey moves forward), vendor and repair stops and herbs and ore along the way if you like, a line on the world map. It navigates with Blizzard's map pin; the arrow comes with ezMap's switch “Turn on navigation” or a click on the pin. Places come from the game client, otherwise from Questie (read only while a route exists, nothing is stored).
- Off by default, each with a hint and an “Enable” button at Blizzard's quest tracker: “Sort tracker by level”, “Restore navigation after sorting” (without it, sorting waits while navigation follows one of the quests), “Make quest objects in the world sparkle” and “Icons above quest objects, herbs and ores” (they change Blizzard's graphics and accessibility settings; if you had them on, the update switches them off once and gives Blizzard's values back – the sparkle goes away after the next game restart). Also off by default in the levelling route: “Next quest of the route in Blizzard's tracker” and “Take the arrow along when moving on”.
- Ergänzt Questie und Blizzards Questfenster: Stufe vor jeder Quest in den NPC-Dialogen, Quest-Gegenstände (auch normale Waren, die eine Quest braucht), automatisch annehmen und abgeben mit dem Häkchen „Automatisch“ (ab Werk aus; nie Quests mit Gold-Kosten, von Spielern, graue oder wiederholbare Quests, außer du erlaubst es), neue Forever-Quests getönt, Dungeon-Quests mit Stufenbereich und Eingang, Quest-ID im Tooltip des Questlogs.
- Leveling-Route durch dein eigenes Questlog (Zahnrad-Menü am Questlog, ezMaps Kartenknopf, `/ezq route`): die nächsten Schritte in einer Reihenfolge, die viel Erfahrung früh bringt und doppelte Wege vermeidet, deine Stufe entlang des Wegs hochgerechnet (eine Quest, die grau würde, rückt nach vorn), auf Wunsch Halte bei Händler und Reparatur sowie Kräuter und Erze am Weg, eine Linie auf der Weltkarte. Geführt wird mit Blizzards Kartenmarkierung; den Pfeil gibt es mit ezMaps Schalter „Zielverfolgung einschalten“ oder einem Klick auf die Markierung. Orte kommen aus dem Client, sonst laut Questie (nur gelesen, solange eine Route besteht, nichts gespeichert).
- Ab Werk aus, je mit Hinweis und Knopf „Einschalten“ an Blizzards Questverfolgung: „Verfolgung nach Stufe sortieren“, „Zielverfolgung nach dem Sortieren zurücksetzen“ (ohne diesen Schalter wartet das Sortieren, solange die Zielverfolgung einer der Quests folgt), „Quest-Objekte in der Welt funkeln lassen“ und „Symbole über Quest-Objekten, Kräutern und Erzen“ (sie stellen Blizzards Grafik- bzw. Barrierefreiheits-Einstellungen um; waren sie bei dir an, stellt das Update sie einmal aus und gibt Blizzards Werte zurück – das Funkeln verschwindet nach dem nächsten Neustart des Spiels). Ebenfalls ab Werk aus in der Leveling-Route: „Nächste Quest der Route in Blizzards Verfolgung“ und „Pfeil beim Weiterrücken mitnehmen“.
- The levelling route is one continuous line from where you stand, is recomputed when you open the world map after moving, avoids crossing paths and can show a small arrow on the minimap towards the next step (“Levelling route arrow on the minimap”).
- Die Leveling-Route ist eine durchgehende Linie ab deinem Standort, wird beim Öffnen der Weltkarte nach einem Ortswechsel neu berechnet, vermeidet überkreuzte Strecken und kann auf der Minikarte einen kleinen Pfeil zum nächsten Schritt zeigen („Pfeil zur Leveling-Route auf der Minikarte“).

### ezMap

- One button at Blizzard's world map with sensible sections (Blizzard's map filter stays free unless you want ezMap there). Route lines start at your position, follow you and dissolve behind you, with arrows in walking direction and numbers at the steps – for the levelling route and the gathering route. Your gathering marker disappears on the minimap while you stand close to it; “Select all” in the tracking menu says which search spells you have to click yourself.
- Ein Knopf an Blizzards Weltkarte, sinnvoll aufgeteilt (Blizzards Kartenfilter bleibt frei, außer du willst ezMap dort). Routenlinien beginnen an deinem Ort, folgen dir und lösen sich hinter dir auf, mit Pfeilen in Laufrichtung und Nummern an den Schritten – für Leveling- und Sammel-Route. Deine Sammel-Markierung verschwindet auf der Minikarte, solange du nah davor stehst; „Alle auswählen“ im Menü „Aufspüren“ sagt, welche Such-Zauber du selbst anklicken musst.
- Map help on Blizzard's own world map and minimap, no arrow of its own: `/way` sets Blizzard's map pin (`/ezway` if TomTom owns `/way`), and the pin goes away a few seconds after you reach it (switch “Remove pin on arrival”).
- Map menu at a button next to Blizzard's pin button and in Blizzard's map filter, with matching icons and the topics “Services in town”, “Gathering”, “Discover”, “Journey” and “Own waypoints and map helpers”: trainers you visited, dungeon entrances, flight masters and the flight points you or your alts still lack, library books, recipes, enemies and objects according to Questie (off by default); every tooltip names its source.
- Flight times learned on your own flights with a flight bar, coordinates on the world map, battleground timers, a square minimap and zooming out by itself (both off by default).
- Destinations of ezMap at the bottom of Blizzard's minimap tracking menu; remembers your selection and can switch together with Blizzard's own entries.
- Your own gathering spots on the world map and minimap from your own harvests: value per harvest, skill needed, routes through the zone (chests only if you want discovery knowledge).
- Off by default, each with a hint and an “Enable” button at the world map: “Turn on navigation” (only with this switch does ezMap turn on Blizzard's arrow, also after your click; otherwise a click on the pin brings the arrow) and “Turn on search spells by itself” (otherwise ezMap offers the remembered search spell for a click in the tracking menu; if Blizzard blocks switching it on, the box turns itself off).
- For other modules: map pin with owner, a path line on the world map (used by ezQuest's levelling route) and `WaypointTracking()`.
- Kartenhilfen auf Blizzards eigener Welt- und Minikarte, ohne eigenen Pfeil: `/way` setzt Blizzards Kartenmarkierung (`/ezway`, wenn TomTom `/way` hat), und die Markierung verschwindet wenige Sekunden nach der Ankunft (Schalter „Markierung bei Ankunft entfernen“).
- Kartenmenü an einem Knopf neben Blizzards Pin-Knopf und in Blizzards Kartenfilter, mit passenden Symbolen und den Themen „Dienste in der Stadt“, „Sammeln“, „Entdecken“, „Reise“ und „Eigene Wegpunkte und Kartenhilfen“: besuchte Lehrer, Dungeoneingänge, Flugmeister und die Flugpunkte, die dir oder deinen Twinks fehlen, Bibliotheksbücher, Rezepte, Gegner und Objekte laut Questie (ab Werk aus); jeder Tooltip nennt seine Quelle.
- Flugzeiten aus den eigenen Flügen mit Flugleiste, Koordinaten auf der Weltkarte, Schlachtfeld-Timer, eckige Minikarte und von selbst herauszoomen (beides ab Werk aus).
- Ziele von ezMap unten in Blizzards Menü „Aufspüren“ an der Minikarte; merkt deine Auswahl und kann mit Blizzards eigenen Einträgen gemeinsam schalten.
- Deine eigenen Sammel-Fundorte auf Welt- und Minikarte aus deinen Ernten: Wert je Ernte, nötige Fertigkeit, Routen durch die Zone (Kisten nur, wenn du Entdecker-Wissen willst).
- Ab Werk aus, je mit Hinweis und Knopf „Einschalten“ an der Weltkarte: „Zielverfolgung einschalten“ (nur mit diesem Schalter schaltet ezMap Blizzards Pfeil ein, auch nach deinem Klick; sonst bringt ein Klick auf die Markierung den Pfeil) und „Such-Zauber selbst einschalten“ (sonst bietet ezMap den gemerkten Such-Zauber im Menü „Aufspüren“ zum Anklicken an; blockiert Blizzard das Einschalten, geht der Haken von selbst aus).
- Für andere Module: Markierung mit Besitzer, eine Weglinie auf der Weltkarte (nutzt ezQuests Leveling-Route) und `WaypointTracking()`.
- Gathering colour filters such as “Red – not yet gatherable” also apply to the gathering route; “Agree to all” in the introduction hides red nodes.
- Die Farbfilter der Sammel-Fundorte wie „Rot – noch nicht abbaubar“ gelten auch für die Sammel-Route; „Allem zustimmen“ in der Einführung blendet rote Fundorte aus.

### ezCraft

- Item icons and clear gaps in the item tooltip; forgetting an alt also clears its craft data.
- Symbole und klare Abstände im Gegenstands-Tooltip; ein vergessener Twink verliert auch seine Berufsdaten.
- Section, button column and side tabs right in Blizzard's profession window (no window of its own): materials in bags, bank, mail, guild bank and on your alts, who can craft a recipe, shopping list for all alts with “Search AH”, missing recipes, profession cooldowns of all alts, material costs, value and profit from your own auction prices, skill-up colors from the game client; disenchant value and a “Disenchant” tab; “Spots” menu in the profession book (gathering spots from your own harvests) and “Color (ezCraft)” in Blizzard's filter menu, both with icons.
- Abschnitt, Knopfspalte und Seitenreiter direkt in Blizzards Berufefenster (kein eigenes Fenster): Material in Tasche, Bank, Post, Gildenbank und bei den Twinks, wer ein Rezept herstellen kann, Einkaufsliste für alle Twinks mit „Im AH suchen“, fehlende Rezepte, Berufs-Abklingzeiten aller Twinks, Materialkosten, Wert und Gewinn aus den eigenen Auktionspreisen, Skill-Farben aus dem Client; Entzauber-Wert und Reiter „Entzaubern“; Menü „Fundorte“ im Berufsbuch (Sammel-Fundorte aus den eigenen Ernten) und „Farbe (ezCraft)“ in Blizzards Filtermenü, beide mit Symbolen.

### ezBuff

- The missing-buff icon sits on Blizzard's party frame instead of hanging between the frames. Long self-buffs are reminded too (Trueshot Aura, Righteous Fury, Soul Link), each can be deselected.
- Das Symbol des fehlenden Buffs sitzt am Gruppenrahmen statt zwischen den Rahmen. Lange Selbst-Buffs werden ebenfalls angemahnt (Aura des Volltreffers, Zorn der Gerechtigkeit, Seelenverbindung), jeder ist abwählbar.
- Reports missing buff food, flasks and class buffs outside combat with a button at Blizzard's buff bar; group section at Blizzard's party frames (buff the whole group, blessings per class or player); hint when a reagent or tool is missing. Returning a buff thanks the giver at most once per buff.
- Meldet außerhalb des Kampfes fehlendes Buff-Essen, Fläschchen und Klassen-Buffs mit einem Knopf an Blizzards Buff-Leiste; Abschnitt „Gruppe“ an Blizzards Gruppenrahmen (durchbuffen, Segen je Klasse oder Spieler); Hinweis, wenn ein Reagenz oder Werkzeug fehlt. Beim Zurückgeben eines Buffs wird höchstens einmal je Buff gedankt.

### ezLoot

- Small item icons in front of every loot line in the tooltips (“Loot with you”, gathering), with quality colour; automatic looting cannot be switched in combat.
- Kleine Symbole vor jeder Beute-Zeile in den Tooltips („Beute bei dir“, Sammeln), mit Qualitätsfarbe; automatisch plündern lässt sich nicht im Kampf umschalten.
- Faster looting, loot and roll frames with item level and “better”, loot history docked to Blizzard's roll results, possible loot of an enemy in the tooltip from your own counts and connected addon databases (each with its source).
- Schneller plündern, Plündern- und Würfelfenster mit Itemlevel und „besser“, Beute-Verlauf an Blizzards Würfelergebnissen, mögliche Beute eines Gegners im Tooltip aus der eigenen Zählung und angebundenen Addon-Datenbanken (jeweils mit Quelle).

### ezBars

- Buttons outside the grid or on a switched-off bar no longer fire through their key binding.
- Knöpfe außerhalb des Rasters oder auf einer abgeschalteten Leiste lösen über ihre Taste nicht mehr aus.
- Extra action bars in Blizzard's style with freely chosen columns and rows, profiles, one move mode, bars with buttons of other modules.
- Zusatzleisten im Blizzard-Stil mit frei wählbaren Spalten und Reihen, Profile, ein Verschiebe-Modus, Leisten mit Knöpfen anderer Module.

### ezAuction

- “Today” in the histories is labelled as local time, price history uses server time; forgetting an alt also clears its auction data.
- „Heute“ in den Verläufen ist als Ortszeit beschriftet, der Preisverlauf rechnet in Serverzeit; ein vergessener Twink verliert auch seine Auktionsdaten.
- Blizzard's auction house with price memory, a “Market” side panel, shopping lists with filters and price limits, sell list with recommendation, “undercut” notices, bargains and watch list, search history and auction history; works without any other auction addon.
- Blizzards Auktionshaus mit Preisgedächtnis, Seitenteil „Markt“, Einkaufslisten mit Filtern und Höchstpreis, Verkaufsliste mit Empfehlung, Meldung „unterboten“, Schnäppchen und Beobachtungsliste, Suchverlauf und Auktionsverlauf; braucht kein anderes Auktions-Addon.

### ezTalent

- Nothing is set while Blizzard's “Apply” is still running; “No” in the question keeps your queued changes.
- Nichts wird gesetzt, solange Blizzards „Übernehmen“ noch läuft; „Nein“ in der Rückfrage behält die vorgemerkten Änderungen.
- Talent and legacy templates right at Blizzard's talent and legacy windows (no window of their own): save, apply as a preview (only Blizzard's own “Apply” makes it real), reset and apply, rename, share and paste; a preselection of typical Forever builds per class with sources and rating; the matching ezCombat rotation; an equipment set from ezGear and an action bar profile from ezMacro per template, picked in a menu with icons, sections by class and the source in every tooltip; effects of the chosen talents and points, an overview of your alts; measuring for the talent simulation (`/ezt values`).
- Talent- und Vermächtnis-Vorlagen direkt an Blizzards Talent- und Vermächtnis-Fenster (kein eigenes Fenster): speichern, als Vorschau anwenden (gültig erst mit Blizzards eigenem „Übernehmen“), zurücksetzen und anwenden, umbenennen, teilen und einfügen; Vorauswahl typischer Forever-Bäume je Klasse mit Quellen und Einstufung; die passende Rotation aus ezCombat; je Vorlage ein Ausrüstungsset aus ezGear und ein Leistenprofil aus ezMacro, gewählt in einem Menü mit Symbolen, Abschnitten nach Klasse und der Quelle in jedem Tooltip; Auswirkungen der gewählten Talente und Vorteile, Übersicht der Twinks; Messung für die Talent-Simulation (`/ezt werte`).

### ezHeal

- Own HoTs sit inside Blizzard's classic party frame; loading a click profile lists its bindings first, and Blizzard's open click casting window shows the new state right away.
- Eigene HoTs liegen im klassischen Gruppenrahmen; ein Klick-Profil nennt vor dem Laden seine Belegung, und Blizzards offenes Fenster „Klick-Zauber“ zeigt den neuen Stand sofort.
- Healing, dispelling, resurrecting and buffing by clicking Blizzard's party and raid frames: templates per class for Blizzard's click casting with preview, backup and undo, own HoTs at the frames, healing macros for every class.
- Heilen, Bannen, Wiederbeleben und Buffen per Klick auf Blizzards Gruppen- und Raidrahmen: Vorlagen je Klasse für Blizzards Klick-Zaubern mit Vorschau, Sicherung und „Zurück“, eigene HoTs am Rahmen, Heil-Makros für jede Klasse.
