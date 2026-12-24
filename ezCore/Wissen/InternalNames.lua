local _, ns = ...
local Core = ezCore

--[[
    Interne Namen der Entwickler – EINE Stelle für alle Module (24.12.2026; Leitlinie 2). Entscheidung des Nutzers zu
    Einträgen wie „Monster -“, „Test“, „[PH]“: „Ja, ausblenden (Empfohlen)“ (ROADMAP-Index). Vorher nur für Kreaturen in
    Wissen/NpcInfo.lua (NpcInfo.Internal bleibt und fragt hier).

      Core.InternalName(name, kind) → true | false     kind "npc" | "item" | "taxi" (Flugpunkte, nur die gemeinsamen Muster); nur offene Texte, ein gesperrter Name gilt nie
                                                       als intern
    Die Muster nennen Wörter, keine Wortteile: „Ältestenumhang“, „Monsteromelett“, „Rexxars Testament“, „Old Sootys
    Kopf“ und „Ausgediente Hose“ (Well-Worn Pants) sind echte Gegenstände. Gegenstände: geprüft an den 21 633 Namen des Server-Laufs 1798041051-2 (deDE); welche
    Nummern es sind, steht für jede Sprache in Wissen/ServerItems.lua (tools/server_gegenstaende.lua nimmt diese Muster).
]]

local IN = {}
Core.InternalNames = IN
IN.COMMON = { "^%[", "%[%u+%]", "%f[%a]DNT%f[%A]", "^Test%f[%A]", "%f[%a]Test$", "^zz", "^ZZ", "^Platzhalter%f[%A]",
    "^Placeholder%f[%A]", "^PLACEHOLDER" }
-- Kreaturen (Server-Lauf vom 22./23.12.2026: 52 solche unter 2196 Lexikon-Zeilen; Platzhalter der Welt laut Orchestrator
-- vom 23.12.2026: „Den Doodad bitte ganz heraus“)
IN.NPC = { "%f[%a]DND%f[%A]", "%f[%a][Cc]redit%f[%A]", "%f[%a]Trigger%f[%A]", "%f[%a]Bunny%f[%A]", "%f[%a][Dd]oodad%f[%A]" }
-- Gegenstände: Ausrüstung der Monster („Monster - Shield …“, „Monsterwaffe“), Proben, Platzhalter, Abgelegtes
IN.ITEM = { "^Monster %-", "^Monsterwaffe$", "%f[%a]Test%f[%A]", "%f[%a]TEST%f[%A]", "%f[%a]PH%f[%A]", "%f[%a]UNUSED%f[%A]",
    "%f[%a]Unused%f[%A]", "%f[%a]DEPRECATED%f[%A]", "%f[%a]Deprecated%f[%A]", "^Unbenutzt", "^UNBENUTZT", "^Ungenutzt",
    "%f[%a]test%f[%A]", "^Teststab$", "^Template Item$", "%(old%d*%)" }
-- taxi: Flugpunkte der Weltkarte (24.12.2026, „zzOLD…“) – nur die gemeinsamen Muster
IN.KINDS = { npc = { IN.COMMON, IN.NPC }, item = { IN.COMMON, IN.ITEM }, taxi = { IN.COMMON } }

function Core.InternalName(name, kind)
    if type(name) ~= "string" or Core.IsSecret(name) or name == "" then return false end
    for _, list in ipairs(IN.KINDS[kind] or IN.KINDS.npc) do
        for _, pat in ipairs(list) do if name:find(pat) then return true end end
    end
    return false
end
