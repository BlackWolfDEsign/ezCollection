-- Spielzeuge: alle laut Client-Tabelle Toy, mit 3D-Modell laut Zauber – laut wago.tools, Produkt wowf, Build 1.60.1.71619 (Client-Tabellen Toy, Item, ItemXItemEffect, ItemEffect, SpellEffect, SpellName).
-- Erzeugt am 2026-12-23 aus tools/daten/wago/ mit: luajit tools/wago.lua --ausliefern (mit Rohordner: luajit
-- tools/wago.lua <Rohordner> --aus=tools/daten/wago). Nicht von Hand ändern – die wago-Prüfung in sh tools/test.sh
-- meldet rot, wenn diese Datei nicht zu tools/daten/wago/ passt. Herkunft und Regeln: docs/wago-tools.md, Abschnitt 7.
-- Leser: ezCore.ClientData (Wissen/ClientData.lua). Felder: [Gegenstand] = Toy.ID oder { Toy.ID, Kreatur, Art } (Art 1: der Zauber beschwört die Kreatur, SpellEffect 28; Art 2: er verwandelt in sie, Aura 56; Kreatur = EffectMiscValue_0; Art 3: statt der Kreatur der tragbare Gegenstand, den er erzeugt, SpellEffect 24) – jedes Spielzeug des Builds, unabhängig von Blizzards Filtern im Spielzeugkasten; im Besitz laut PlayerHasToy
local _, ns = ...
ns.ClientTables = ns.ClientTables or {}
ns.ClientTables.toys = {build="1.60.1.71619",data={
[1973]=1,
[5263]=1792,
[13379]=378,
[17712]={255,13636,2},
[17716]=239,
[18660]=256,
[21540]=29,
[22728]={1762,272020,1},
[221315]={1759,257480,1},
[269900]=1692,
[270868]={1693,262727,1},
[270870]={1694,262713,1},
[276236]={1751,281060,3},
[276242]={1754,3925,2},
[276896]=1738,
[279471]=1750,
[279519]={1757,271339,2},
[280740]={1761,271929,1},
[284164]=1770,
[286203]=1776,
[286573]=1779,
[288185]={1785,277968,1},
},date="2026-12-23"}
