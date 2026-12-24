-- Berufs-Abklingzeiten der Rezepte – laut wago.tools, Produkt wowf, Build 1.60.1.71619 (Client-Tabellen SpellCooldowns, SpellCategories, SkillLine, SkillLineAbility, SpellName, SpellEffect, SpellReagents).
-- Erzeugt am 2026-12-23 aus tools/daten/wago/ mit: luajit tools/wago.lua --ausliefern (mit Rohordner: luajit
-- tools/wago.lua <Rohordner> --aus=tools/daten/wago). Nicht von Hand ändern – die wago-Prüfung in sh tools/test.sh
-- meldet rot, wenn diese Datei nicht zu tools/daten/wago/ passt. Herkunft und Regeln: docs/wago-tools.md, Abschnitt 7.
-- Leser: ezCore.ClientData (Wissen/ClientData.lua). Felder: [Rezept-Zauber] = { Abklingzeit in ms (die größere von RecoveryTime und CategoryRecoveryTime, ab 10 Minuten), geteilte Kategorie (SpellCategories.Category, nur wenn mindestens zwei Rezepte mit Abklingzeit sie tragen; 0 = eigene Abklingzeit) } – Rezepte wie Recipes.lua; Leser Spells.PROF_COOLDOWNS und ClientData.ProfCooldown
local _, ns = ...
ns.ClientTables = ns.ClientTables or {}
ns.ClientTables.profCooldowns = {build="1.60.1.71619",data={
[11479]={3600000,0},
[11480]={3600000,0},
[17187]={169200000,310},
[17559]={82800000,310},
[17560]={82800000,310},
[17561]={82800000,310},
[17562]={82800000,310},
[17563]={82800000,310},
[17564]={82800000,310},
[17565]={82800000,310},
[17566]={82800000,310},
[18560]={342000000,0},
[22430]={7200000,310},
[25146]={600000,310},
[1302508]={3600000,0},
[1317279]={169200000,310},
},date="2026-12-23"}
