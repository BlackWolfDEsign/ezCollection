# Rotation – so entscheidet ezCombat / Rotation – how ezCombat decides

[Deutsch](#deutsch) · [English](#english)

## Deutsch

ezCombat zeigt dir im Kampf die nächste Aktion deiner Rotation: groß über dem Charakter und als goldenes Leuchten am Aktionsknopf. Diese Seite erklärt, woher die Rotation kommt, wie ezCombat den nächsten Schritt auswählt und wo die Grenzen liegen. Nachschlagen kannst du alles im Spiel im Reiter **„Rotation“** am Zauberbuch.

### Woher die Rotation kommt

- **Vorlagen:** Für jede Klasse und jeden Talentbaum gibt es mindestens eine Rotation, dazu Fassungen fürs Leveln und Varianten (etwa Katze und Bär beim Druiden). Jede nennt im Tooltip ihre Quelle. Name, Symbol, Abklingzeit, Dauer und Kosten eines Zaubers kommen immer aus dem Spiel selbst.
- **„Nach Talentbaum“ (ab Werk):** ezCombat nimmt den Talentbaum, in dem du die meisten Punkte hast, und daraus die erste Rotation, die zu deinem Charakter passt – Leveln oder Höchststufe, gelernte Zauber, beim Druiden die Gestalt. Unter dem Namen der Rotation steht, woran es sich hält, zum Beispiel „Dein Talentbaum: Schutz (0 / 7 / 0)“.
- **Gleichstand:** Hast du in zwei Bäumen gleich viele Punkte, nimmt „Nach Talentbaum“ den vorderen. Der Hinweis unter dem Namen nennt dann beide Bäume; die Rotation des anderen wählst du über „Andere wählen“.
- **Noch keine Punkte oder Talente nicht lesbar:** Dann gilt die erste passende Rotation deiner Klasse, und der Hinweis sagt es.
- **Gestalt nicht lesbar:** Gibt das Spiel die Gestalt gerade nicht heraus, bleibt ezCombat bei der letzten Wahl, statt hin und her zu springen. Nach einem Neuladen der Oberfläche im Kampf gibt es noch keine letzte Wahl; dann gilt bis zum Kampfende die erste passende Rotation (beim Druiden der Bär).
- **Selbst wählen:** „Andere wählen“ legt eine Rotation für diesen Charakter fest, „Erstellen“ macht aus einer Vorlage deine eigene.
- **Berechnete Rotationen:** Einige Rotationen sind aus den Daten des Spiels errechnet. Sie heißen „vorläufig berechnet“, weil ihre Grundwerte geschätzt sind; der Tooltip nennt die Annahmen. „Nach Talentbaum“ nimmt sie nie – du wählst sie von Hand.

### Wie die Schritte eingeteilt sind

Der Reiter „Rotation“ zeigt die Schritte in festen Abschnitten:

- **Vor dem Kampf:** lange Buffs und Vorbereitung (Begleiter, Gift, Gestalt). Sie erscheinen nur außerhalb des Kampfes, auch ohne Ziel.
- **Eröffnung:** der Einstieg in den Kampf.
- **Im Kampf:** die eigentliche Reihenfolge, von oben nach unten.
- **Abklingzeiten:** Die großen folgen der Einstellung „Große Abklingzeiten vorschlagen“ (immer, nur gegen Elite und Bosse – ab Werk –, nie). Kleinere kommen, sobald sie bereit sind.
- **Mehrere Gegner:** gilt nur im Flächenmodus, den du selbst einschaltest – ezCombat sieht keine Gegnerzahl.
- **Situativ:** steht zum Nachschlagen da und wird nie vorgeschlagen.

Jeder Schritt nennt seine Bedingung in Worten, etwa „fehlt oder läuft aus“, „sobald freigeschaltet“ oder „ab genug Wut“. Manche Schritte laufen **nebenher**: Fähigkeiten ohne globale Abklingzeit, die du zusätzlich drückst. Sie verdrängen die nächste Aktion nicht.

**Volksfähigkeiten** reiht ezCombat selbst ein. Die großen Volks-Abklingzeiten (Kochendes Blut, Berserker, Elunes Licht, Heureka!) stehen ganz oben: Sie lösen keine globale Abklingzeit aus, kosten also keinen Zauber, und kommen im Kampf, sobald sie bereit sind – mit der Einstellung ab Werk nur gegen Elite und Bosse. Alle anderen Volksfähigkeiten und die volksgebundenen Priesterzauber stehen unter „Situativ“.

### Was Talente bewirken

Talente sind für die Rotation **Schalter, keine Gewichte**:

- Dein Talentbaum bestimmt, welche Rotation „Nach Talentbaum“ nimmt.
- Ein Schritt kann ein Talent voraussetzen. Er kommt dann erst, wenn es gelernt ist – oder, wo es darauf ankommt, erst mit vollem Rang. Den Rang liest ezCombat vor dem Kampf.
- Zauberzeit, globale Abklingzeit und Kosten nennt das Spiel schon mit deinen Talenten und deinem Tempo.

Nicht eingerechnet ist, um wie viel Prozent ein Talent einen Zauber stärker macht. Die Reihenfolge einer Vorlage ändert sich dadurch nicht.

### Was du siehst

- **Über dem Charakter:** in der Mitte die nächste Aktion, links, was ausläuft (DoT, Buff, etwas fehlt vor dem Kampf), rechts, was wieder bereit ist. Für jede Art stellst du ein, wo sie erscheint.
- **Am Aktionsknopf:** Die nächste Aktion leuchtet golden. Der Tooltip des Knopfs sagt, warum.
- **Nebenher:** Schritte, die nebenher laufen, leuchten nur am Aktionsknopf. Zeigst du die nächste Aktion nur über dem Charakter, ist der Schalter „Fähigkeiten nebenher leuchten lassen“ deshalb grau.
- **Noch nicht bereit:** Fehlt einer Aktion nur die Kraft, steht sie trotzdem vorn – das Symbol ist dann blau, der Knopf leuchtet nicht.
- **Reiter „Rotation“:** der Spickzettel mit „Bevor es losgeht“, „Im Kampf“ und „Wenn es eng wird“. Der Schritt, der gerade dran ist, steht als „Jetzt dran“ hervorgehoben.

### Wer entscheidet, was als Nächstes kommt

Die Grundregel: ezCombat geht die Schritte **von oben nach unten** durch und zeigt den ersten, der jetzt geht. Ein Schritt geht, wenn der Zauber gelernt ist, keine Abklingzeit läuft und seine Bedingung gilt.

Davon gibt es sechs Abweichungen:

1. **Volksfähigkeiten** stehen vor allen Schritten der Vorlage (siehe oben).
2. **Deine Anpassungen** gehen vor: Reihenfolge ändern, Schritte ausschalten, Fähigkeiten tauschen.
3. **Fehlt nur das Mana**, gehen ein Zauber, der Mana zurückholt, und ein kostenloser Füller (Zauberstab, automatischer Schuss) vor.
4. **Werte abwägen:** Zwischen teurem Füller und Zauberstab entscheidet ezCombat nach Schaden, Zeit und Mana, wenn du das einschaltest.
5. **Vorwarnung:** Wird ein höher eingestufter Schritt in wenigen Sekunden bereit, steht er schon jetzt als „gleich bereit“ da.
6. **Verfehlt, widerstanden, immun:** Geht ein Zauber daneben, steht er sofort wieder vorn.

Bietet das Spiel Blizzards eigenen Rotations-Assistenten an, geht dessen Empfehlung vor, solange der Schalter dafür an ist.

### Was das Spiel im Kampf sperrt

Im Kampf gibt das Spiel Addons viele Werte nicht heraus – etwa die genaue Wut, Auren auf dem Ziel oder manche Abklingzeit. ezCombat **rät nie**: Ein Schritt, dessen Bedingung gerade unbekannt ist, wird übersprungen, und `/ezk status` sowie der Tooltip nennen ihn.

- **Kraft ohne Zahl:** Ist die Zahl gesperrt, schließt ezCombat aus dem, was das Spiel offen zeigt – ob ein gelernter Zauber gerade nutzbar ist. Ist ein Zauber nutzbar, der eine bestimmte Menge Wut kostet, hast du mindestens so viel.
- **Eigene DoTs mitzählen (ab Werk an):** Zeigt das Spiel deinen DoT auf dem Ziel nicht, zählt ezCombat ab deinem eigenen Zauber mit der Dauer laut Spiel. Ein solcher Vorschlag trägt „gezählt“. Wechselst du das Ziel und kommst zurück, weiß ezCombat noch, was auf dem ersten Gegner liegt – im Dungeon, wo das Spiel die Kennung des Gegners sperrt, nur, solange seine Namensplakette zu sehen ist; sonst gilt er als neues Ziel.
- **Mitzählen, wenn das Spiel Werte sperrt (ab Werk aus):** Rechnet auch Restzeiten, Ladungen und gesperrte Abklingzeiten aus deinen eigenen Zaubern nach. Das geht über das hinaus, was das Spiel Addons im Kampf zeigt – deshalb schaltest du es selbst ein.
- **Vor dem Kampf gelesen:** Was im Kampf nicht lesbar ist, aber sich dort nicht ändert (Zauberzeiten, Talentränge), liest ezCombat schon außerhalb des Kampfes.

### Grenzen

- **Berechnete Rotationen** sind vorläufig und nur von Hand wählbar. Für Nahkampf, Fernkampf und Tanken gibt es noch keine.
- **Gleichstand zweier Bäume:** Es gilt der vordere; die andere Rotation wählst du selbst.
- **Nebenher nur als Leuchten:** Wer die nächste Aktion nur über dem Charakter zeigt, sieht Nebenher-Schritte nur im Reiter „Rotation“.
- **Heilen ist keine Rotation:** ezCombat schlägt nur gegen ein angreifbares Ziel vor. Heiler-Rotationen zeigen Buffs vor dem Kampf und Schaden beim Alleinspielen; die Heilzauber stehen als Liste da.
- **Was ezCombat nicht sieht:** wie viele Gegner da sind, wie lange das Ziel noch lebt und alles, was das Spiel weder als Aura noch als Kraft, Combo-Punkt oder Abklingzeit zeigt.

## English

In combat, ezCombat shows you the next action of your rotation: large above your character and as a golden glow on the action button. This page explains where the rotation comes from, how ezCombat picks the next step and where its limits are. In the game you can look everything up on the **"Rotation"** tab of the spellbook.

### Where the rotation comes from

- **Templates:** For every class and talent tree there is at least one rotation, plus versions for levelling and variants (for example cat and bear for druids). Each one names its source in the tooltip. A spell's name, icon, cooldown, duration and cost always come from the game itself.
- **"By talent tree" (default):** ezCombat takes the talent tree you have the most points in and, from it, the first rotation that fits your character – levelling or max level, known spells, for druids the form. Below the rotation's name you can read what it goes by, for example "Your talent tree: Protection (0 / 7 / 0)".
- **Tie:** If two trees have the same number of points, "By talent tree" takes the first one. The hint below the name then names both trees; pick the other tree's rotation with "Choose another".
- **No points yet, or talents can't be read:** Then the first matching rotation of your class applies, and the hint says so.
- **Form can't be read:** If the game doesn't reveal your form right now, ezCombat stays with its last choice instead of flipping back and forth. After reloading the interface in combat there is no last choice yet; until combat ends, the first matching rotation applies (bear for druids).
- **Choose yourself:** "Choose another" fixes a rotation for this character, "Create" turns a template into your own.
- **Calculated rotations:** Some rotations are calculated from the game's data. They are marked as provisional because their base values are estimated; the tooltip names the assumptions. "By talent tree" never takes them – you choose them by hand.

### How the steps are grouped

The "Rotation" tab shows the steps in fixed sections:

- **Before combat:** long buffs and preparation (pet, poison, form). They only show out of combat, even without a target.
- **Opener:** how you start the fight.
- **In combat:** the actual order, from top to bottom.
- **Cooldowns:** The major ones follow the setting "Suggest major cooldowns" (always, only against elites and bosses – the default –, never). Smaller ones come as soon as they are ready.
- **Several enemies:** only applies in AoE mode, which you switch on yourself – ezCombat does not see how many enemies there are.
- **Situational:** listed for reference and never suggested.

Every step names its condition in words, such as "missing or running out", "as soon as it unlocks" or "with enough rage". Some steps run **alongside**: abilities off the global cooldown that you press in addition. They don't replace the next action.

ezCombat adds **racial abilities** itself. The major racial cooldowns (Blood Fury, Berserking, Elune's Light, Eureka!) sit at the very top: they don't trigger the global cooldown, so they cost you no cast, and they come in combat as soon as they are ready – with the default setting only against elites and bosses. All other racial abilities and the race-bound priest spells are listed under "Situational".

### What talents do

For the rotation, talents are **switches, not weights**:

- Your talent tree decides which rotation "By talent tree" takes.
- A step can require a talent. It then only comes once the talent is learned – or, where it matters, only at full rank. ezCombat reads the rank before combat.
- Cast time, global cooldown and cost come from the game with your talents and haste already included.

What is not included is by how many percent a talent makes a spell stronger. The order of a template does not change because of it.

### What you see

- **Above your character:** the next action in the middle, what is running out on the left (DoT, buff, something missing before combat), what is ready again on the right. For each kind you choose where it shows.
- **On the action button:** The next action glows golden. The button's tooltip says why.
- **Alongside:** Steps that run alongside only glow on the action button. If you show the next action only above your character, the setting "Glow abilities that run alongside" is therefore greyed out.
- **Not ready yet:** If an action only lacks power, it still shows in front – the icon is blue then and the button does not glow.
- **"Rotation" tab:** the cheat sheet with what to do before the fight, in combat and when things get tight. The step that is due right now is highlighted.

### Who decides what comes next

The basic rule: ezCombat goes through the steps **from top to bottom** and shows the first one that works right now. A step works if the spell is learned, no cooldown is running and its condition holds.

There are six exceptions:

1. **Racial abilities** come before all steps of the template (see above).
2. **Your own changes** come first: changing the order, switching steps off, swapping abilities.
3. **If only mana is missing**, a spell that restores mana and a free filler (wand, auto shot) go ahead.
4. **Weighing values:** Between an expensive filler and the wand, ezCombat decides by damage, time and mana if you switch that on.
5. **Early warning:** If a higher-ranked step becomes ready within a few seconds, it already shows as "ready soon".
6. **Missed, resisted, immune:** If a spell fails, it is back in front right away.

If the game offers Blizzard's own rotation assistant, its recommendation comes first as long as the setting for it is on.

### What the game locks in combat

In combat the game does not reveal many values to addons – for example your exact rage, auras on the target or some cooldowns. ezCombat **never guesses**: a step whose condition is unknown right now is skipped, and `/ezk status` and the tooltip name it.

- **Power without a number:** If the number is locked, ezCombat concludes from what the game shows openly – whether a learned spell is usable right now. If a spell that costs a certain amount of rage is usable, you have at least that much.
- **Count your own DoTs (on by default):** If the game does not show your DoT on the target, ezCombat counts from your own cast with the duration the game states. Such a suggestion is marked "counted". If you switch targets and come back, ezCombat still knows what lies on the first enemy – in dungeons, where the game locks the enemy's identity, only while its nameplate is visible; otherwise it counts as a new target.
- **Count when the game locks values (off by default):** Also recalculates remaining times, charges and locked cooldowns from your own casts. That goes beyond what the game shows addons in combat – which is why you switch it on yourself.
- **Read before combat:** What can't be read in combat but doesn't change there (cast times, talent ranks) is read beforehand.

### Limits

- **Calculated rotations** are provisional and can only be chosen by hand. There are none yet for melee, ranged and tanking.
- **Tie between two trees:** The first one applies; you pick the other rotation yourself.
- **Alongside only as a glow:** If you show the next action only above your character, you see alongside steps only on the "Rotation" tab.
- **Healing is not a rotation:** ezCombat only suggests against an attackable target. Healer rotations show buffs before combat and damage when playing solo; the healing spells are there as a list.
- **What ezCombat does not see:** how many enemies there are, how long the target will live, and anything the game shows neither as an aura nor as power, combo points or a cooldown.
