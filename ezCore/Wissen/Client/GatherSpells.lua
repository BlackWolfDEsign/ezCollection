-- Sammel- und Beutezauber – laut wago.tools, Produkt wowf, Build 1.60.1.71427 (Client-Tabellen SpellEffect, SkillLineAbility).
-- Erzeugt am 2026-12-19 aus tools/daten/wago/ mit: luajit tools/wago.lua --ausliefern (mit Rohordner: luajit
-- tools/wago.lua <Rohordner> --aus=tools/daten/wago). Nicht von Hand ändern – die wago-Prüfung in sh tools/test.sh
-- meldet rot, wenn diese Datei nicht zu tools/daten/wago/ passt. Herkunft und Regeln: docs/wago-tools.md, Abschnitt 7.
-- Leser: ezCore.ClientData (Wissen/ClientData.lua). Felder: [Zauber] = { Effect (95 Kürschnern-Art, 33 Schloss öffnen, 71 Taschendiebstahl), MiscValue (bei 95: 0 Kürschnern, 1 Kräuter, 2 Erz – 1 und 2 auch an Leichen –, 3 Ingenieurskunst; bei 33: Schloss-Art 2 Kräuterkunde, 3 Bergbau), Fertigkeitslinie } – nur gelernte Zauber (SkillLineAbility); Leser ClientData.GatherSpell
local _, ns = ...
ns.ClientTables = ns.ClientTables or {}
ns.ClientTables.gatherSpells = {build="1.60.1.71427",data={
[921]={71,0,39},
[2366]={33,2,182},
[2368]={33,2,182},
[2369]={33,2,182},
[2371]={33,2,182},
[2575]={33,3,186},
[2576]={33,3,186},
[2577]={33,3,186},
[2578]={33,3,186},
[2579]={33,3,186},
[3564]={33,3,186},
[3570]={33,2,182},
[8613]={95,0,393},
[8617]={95,0,393},
[8618]={95,0,393},
[10248]={33,3,186},
[10768]={95,0,393},
[11993]={33,2,182},
[1235230]={95,2,186},
[1235236]={95,1,182},
[1235244]={95,3,202},
},date="2026-12-19"}
