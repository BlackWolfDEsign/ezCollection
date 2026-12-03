local Core = ezCore

--[[
    Zauberschulen an einer Stelle: Core.Schools (Paket S2 der SSOT/DRY-Prüfung vom 02.12.2026, Fund F4 in
    docs/roadmap/uebergreifend.md). Vorher stand dieselbe Tatsache – Bit, Nummer und Schlüssel je Schule, dazu „Heilig hat
    keinen Widerstand“ – in dreizehn Formen von Hand: ItemEffects.SCHOOL_SPELL und seine Umkehrung ezGear
    Parts.SCHOOL_SPELL, Parts.SCHOOL_PEN, Parts.RESIST, PlayerStats.SCHOOLS und RESISTS, KnowledgeData.ITEM_STAT_KEYS
    (RESISTANCE<n>_NAME), EffectText.RES_ALL und die Masken von EffectText.SCHOOLS, Core.EffectKeys (Widerstände),
    tools/wago.lua W.RESIST_KEYS, tools/talent_sim.lua MAGIC_BITS und die Widerstände in M.AURA_KEYS, tools/rotation_sim.lua
    M.SCHOOLS (Bits). Sie werden jetzt hieraus gebaut und behalten ihre Namen (Leitlinie 8). Vorbild: Core.WEAPON_SUBCLASS
    (Kern/WeaponKinds.lua). Ohne Abhängigkeiten beim Laden: die Werkzeuge laden die Datei über tools/kern.lua.
    Wörter und Namen der Schulen sind Sprache und bleiben bei ihren Lesern (EffectText.SCHOOLS, rotation_sim M.SCHOOLS).

    Quelle (Blizzards Forever-Quelle, Gethe/wow-ui-source Zweig forever): Enum.Damageclass
    (Blizzard_APIDocumentationGenerated/DamageConstantsDocumentation.lua: Physical 0, Holy 1, Fire 2, Nature 3, Frost 4,
    Shadow 5, Arcane 6; FirstResist 2, LastResist 6; MaskPhysical 1, MaskHoly 2, MaskFire 4 … MaskArcane 64) und
    Blizzards Charakterfenster (Camelot/PaperDollFrame.lua: GetSpellBonusDamage(i) für i = 2 … MAX_SPELL_SCHOOLS = 7;
    UnitResistance(unit, damageClass)). Zwei Nummern je Schule, denn die Zählungen sind um eins versetzt – mit nur einer
    läse ein Leser die falsche Schule:

    Felder je Eintrag:
      key          Schlüssel der Schule ("holy" …; wie talent_sim MAGIC_BITS und die Schulen der Spielweisen in M.SPECS)
      bit          Schulmaske (SchoolMask, EffectMiscValue der Auren 13, 22 …): Enum.Damageclass Mask<Schule>
      resistIndex  Nummer für UnitResistance und RESISTANCE<n>_NAME: Enum.Damageclass (1 Heilig, 2 Feuer … 6 Arkan;
                   0 ist Rüstung)
      spellIndex   Nummer für GetSpellBonusDamage und GetSpellCritChance (2 Heilig, 3 Feuer … 7 Arkan; 1 körperlich)
      resists      Widerstand wirkt für Spieler: Enum.Damageclass FirstResist bis LastResist (Feuer bis Arkan); false bei
                   Heilig – den Heilig-Widerstand kennen nur Auren (W.RESIST_KEYS)
      resKey       Wirkungs-Schlüssel des Widerstands (Core.EffectKeys)
      resItem      Gegenstandswert des Widerstands (ezCore.Knowledge, KnowledgeData.STAT_ORDER)
      spellItem    Gegenstandswert des Zauberschadens nur dieser Schule
      penItem      Gegenstandswert des Durchschlags dieser Schule; Heilig ohne (keinen Heilig-Durchschlag kennt der Client)

      Schools.LIST               die sechs Zauberschulen in der Reihenfolge der Bits (Heilig zuerst)
      Schools.PHYSICAL           körperlich { key, bit = 1, resistIndex = 0 (Rüstung), spellIndex = 1 } – keine Zauberschule,
                                 nicht in LIST
      Schools.Get(key)           → Eintrag (auch "physical") | nil
      Schools.ByBit(bit)         → Eintrag einer einzelnen Schule (auch 1 körperlich) | nil
      Schools.Map(von, nach, nur) → neue Tabelle Feld „von“ → Feld „nach“ über LIST (Einträge mit beiden Feldern; mit
                                 „nur“ nur Einträge, bei denen dieses Feld wahr ist), etwa Map("bit", "spellItem") =
                                 ItemEffects.SCHOOL_SPELL, Map("resistIndex", "resItem", "resists") = Parts.RESIST
      Schools.List(feld, nur)    → neue Liste der Werte von „feld“ in der Reihenfolge von LIST (mit „nur“ wie bei Map),
                                 etwa List("spellIndex") = PlayerStats.SCHOOLS, List("resKey", "resists") = EffectText.RES_ALL
    Prüfungen: ezCore/Tests/schulen_test.lua (Nummern gegen Blizzards Zählungen, die gebauten Tabellen),
    tools/Tests/schulen_test.lua (Werkzeuge).
]]

local Schools = {}
Core.Schools = Schools

Schools.LIST = {
    { key = "holy", bit = 2, resistIndex = 1, spellIndex = 2, resists = false,
        resKey = "holyRes", resItem = "HOLYRES", spellItem = "HOLYSPELL" },
    { key = "fire", bit = 4, resistIndex = 2, spellIndex = 3, resists = true,
        resKey = "fireRes", resItem = "FIRERES", spellItem = "FIRESPELL", penItem = "FIREPEN" },
    { key = "nature", bit = 8, resistIndex = 3, spellIndex = 4, resists = true,
        resKey = "natureRes", resItem = "NATURERES", spellItem = "NATURESPELL", penItem = "NATUREPEN" },
    { key = "frost", bit = 16, resistIndex = 4, spellIndex = 5, resists = true,
        resKey = "frostRes", resItem = "FROSTRES", spellItem = "FROSTSPELL", penItem = "FROSTPEN" },
    { key = "shadow", bit = 32, resistIndex = 5, spellIndex = 6, resists = true,
        resKey = "shadowRes", resItem = "SHADOWRES", spellItem = "SHADOWSPELL", penItem = "SHADOWPEN" },
    { key = "arcane", bit = 64, resistIndex = 6, spellIndex = 7, resists = true,
        resKey = "arcaneRes", resItem = "ARCANERES", spellItem = "ARCANESPELL", penItem = "ARCANEPEN" },
}

Schools.PHYSICAL = { key = "physical", bit = 1, resistIndex = 0, spellIndex = 1 }

local BY_KEY, BY_BIT = { physical = Schools.PHYSICAL }, { [1] = Schools.PHYSICAL }
for _, s in ipairs(Schools.LIST) do
    BY_KEY[s.key], BY_BIT[s.bit] = s, s
end

function Schools.Get(key)
    return type(key) == "string" and BY_KEY[key] or nil
end

function Schools.ByBit(bit)
    return type(bit) == "number" and BY_BIT[bit] or nil
end

function Schools.Map(from, to, only)
    local out = {}
    for _, s in ipairs(Schools.LIST) do
        local a, b = s[from], s[to]
        if a ~= nil and b ~= nil and (only == nil or s[only]) then out[a] = b end
    end
    return out
end

function Schools.List(field, only)
    local out = {}
    for _, s in ipairs(Schools.LIST) do
        if s[field] ~= nil and (only == nil or s[only]) then out[#out + 1] = s[field] end
    end
    return out
end
