local Core = ezCore

--[[
    Waffen-Unterklassen (Gegenstandsklasse 2) → Waffenart und Hände: eine Stelle (Leitlinie 2; Abgleich nach Paket 11
    des Plans „Wirkung auf dich vollständig“, 01.12.2026). Vorher standen dieselben Fakten zweimal: in Kern/Util.lua
    (Unterart → Art) und in Wissen/EffectText.lua (Art → Unterarten, die Umkehrung).

    Quelle: Blizzards Enum.ItemWeaponSubclass (0 Axt einhändig, 1 Axt zweihändig, 2 Bogen, 3 Schusswaffe,
    4 Streitkolben einhändig, 5 Streitkolben zweihändig, 6 Stangenwaffe, 7 Schwert einhändig, 8 Schwert zweihändig,
    10 Stab, 13 Faustwaffe, 14 Verschiedenes, 15 Dolch, 16 Wurfwaffe, 18 Armbrust, 19 Zauberstab, 20 Angel), seit
    Classic unverändert. hands: 1 einhändig, 2 zweihändig (Talente „Einhand-“ bzw. „Zweihand-“), nil für Fernkampf,
    Zauberstab und Angel. Ob ein Teil zweihändig getragen wird, entscheidet weiter sein Platz (Core.EquipSlots.IsTwoHand).
    Welche Fertigkeitslinie zu einer Unterart gehört, liefern die Client-Tabellen (ezCore.Proficiency.LineFor).

    Ohne Abhängigkeiten: tools/effekt_pruefung.lua und tools/talent_sim.lua laden die Datei vor Wissen/EffectText.lua.
    Leser: Core.ItemWeaponKind (Kern/Util.lua), EffectText.WEAPON_SUBCLASSES (Wissen/EffectText.lua),
    Core.WeaponSkill.Lines (Charakter/WeaponSkill.lua, Daten-Probe A18).
]]
Core.WEAPON_SUBCLASS = {
    [0] = { kind = "axe", hands = 1 },
    [1] = { kind = "axe", hands = 2 },
    [2] = { kind = "bow" },
    [3] = { kind = "gun" },
    [4] = { kind = "mace", hands = 1 },
    [5] = { kind = "mace", hands = 2 },
    [6] = { kind = "polearm", hands = 2 },
    [7] = { kind = "sword", hands = 1 },
    [8] = { kind = "sword", hands = 2 },
    [10] = { kind = "staff", hands = 2 },
    [13] = { kind = "fist", hands = 1 },
    [15] = { kind = "dagger", hands = 1 },
    [16] = { kind = "thrown" },
    [18] = { kind = "crossbow" },
    [19] = { kind = "wand" },
    [20] = { kind = "fishing" },
}
