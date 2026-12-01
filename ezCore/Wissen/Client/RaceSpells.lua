-- Völker-Passiva und ihre Wirkungen – laut wago.tools, Produkt wowf, Build 1.60.1.71139 (Client-Tabellen ChrRaces, SkillRaceClassInfo, SkillLine, SkillLineAbility, SpellMisc, SpellEffect).
-- Erzeugt am 2026-12-01 aus tools/daten/wago/ mit: luajit tools/wago.lua --ausliefern (mit Rohordner: luajit
-- tools/wago.lua <Rohordner> --aus=tools/daten/wago). Nicht von Hand ändern – die wago-Prüfung in sh tools/test.sh
-- meldet rot, wenn diese Datei nicht zu tools/daten/wago/ passt. Herkunft und Regeln: docs/wago-tools.md, Abschnitt 7.
-- Leser: ezCore.ClientData (Wissen/ClientData.lua). Felder: races[Volk-ID] = { Zauber … }; spells[Zauber] = { classMask (Bit = Klassen-ID minus 1, 0 = alle), effects = { { key, percent, value, power } } (dauerhafte Wirkungen; Schlüssel wie ezCore.EffectText bzw. power, healthRegen, combatRegen, haste, spellHaste, speed), other = { { aura, value, misc } } (nicht als Wert lesbar) } – Leser ezCore.RaceEffects
local _, ns = ...
ns.ClientTables = ns.ClientTables or {}
ns.ClientTables.raceSpells = {build="1.60.1.71139",data={races={
[1]={20597,20598},
[2]={20573,20575,20576,21563},
[3]={1259719,1259721},
[4]={20582,20585,21009},
[5]={5227,1260189,1260201},
[6]={20550,1259918},
[7]={20591,20593,1259802,1259803},
[8]={20555,20557},
[95]={1259707,1259710},
[96]={1259707,1259710},
},spells={
[5227]={classMask=0,effects={},other={{aura=155,misc=0,value=300}}},
[20550]={classMask=0,effects={{key="health",percent=true,value=5}},other={}},
[20555]={classMask=0,effects={{key="healthRegen",percent=true,value=20},{key="combatRegen",percent=true,value=20}},other={}},
[20557]={classMask=0,effects={},other={{aura=168,misc=1,value=5}}},
[20573]={classMask=0,effects={},other={{aura=232,misc=12,value=-20}}},
[20575]={classMask=256,effects={},other={{aura=107,misc=8,value=5},{aura=108,misc=0,value=0}}},
[20576]={classMask=4,effects={},other={{aura=107,misc=8,value=5}}},
[20582]={classMask=0,effects={{key="dodge",percent=true,value=1},{key="speed",percent=true,value=2}},other={}},
[20585]={classMask=0,effects={},other={}},
[20591]={classMask=400,effects={{key="mana",percent=true,power=0,value=5}},other={}},
[20593]={classMask=0,effects={},other={{aura=4,misc=0,value=20}}},
[20597]={classMask=0,effects={{key="crit",percent=true,value=1},{key="spellCrit",percent=true,value=1}},other={}},
[20598]={classMask=0,effects={{key="spirit",percent=true,value=10}},other={}},
[21009]={classMask=0,effects={},other={{aura=154,misc=0,value=5}}},
[21563]={classMask=1243,effects={},other={}},
[1259707]={classMask=0,effects={},other={{aura=168,misc=8,value=5}}},
[1259710]={classMask=0,effects={{key="haste",percent=true,value=2},{key="spellHaste",percent=true,value=2}},other={}},
[1259719]={classMask=0,effects={{key="hit",percent=true,value=1},{key="spellHit",percent=true,value=1}},other={}},
[1259721]={classMask=0,effects={},other={{aura=168,misc=1,value=5}}},
[1259802]={classMask=1,effects={{key="power",percent=true,power=1,value=5}},other={}},
[1259803]={classMask=8,effects={{key="power",percent=true,power=3,value=5}},other={}},
[1259918]={classMask=0,effects={},other={{aura=226,misc=0,value=2},{aura=4,misc=0,value=5},{aura=4,misc=0,value=60}}},
[1260189]={classMask=11,effects={},other={{aura=4,misc=0,value=5}}},
[1260201]={classMask=400,effects={},other={{aura=4,misc=0,value=5}}},
}},date="2026-12-01"}
