local _, ns = ...
local Core = ezCore

--[[
    Leisten-Art eines Zaubers (19.12.2026; Entscheidung des Nutzers vom 19.12.2026 zur Einteilung der Aktionsleisten
    1–5, wörtlich: „3 Reaktion · 4 Buffs · 5 Güter (Empfohlen)“). Abnehmer: das Leisten-Layout (ezBars) – es legt jeden
    gelernten Klassenzauber, den keine Rotation führt, nach seiner Art auf die Leisten 3 bis 5.

    Quelle (Leitlinie 11): die erzeugte Tabelle Wissen/BarKindsData.lua (laut wago.tools, erzeugt von
    tools/leisten_arten.lua aus den Client-Tabellen des Builds – Regeln, Belege und Übersteuerungen stehen dort). Je
    Klasse und Art die Grund-IDs (Rang 1) der Klassenzauber und der aktiven Talentzauber; jede Grund-ID genau einmal.
    Eine Teilmenge der Phase 4 (docs/roadmap/ezCore.md): nur die eine Art je Zauber, die das Layout braucht.

      BarKinds.ORDER                Arten in der Reihenfolge auf den Leisten: Leiste 3 „Reaktion“ interrupt, control,
                                    defense, heal, dispel, res, move, attack (übriger Angriff); Leiste 4 „Außerhalb des
                                    Kampfes“ buff, aura, pet, totem, track, conjure; Leiste 5 „Güter und Reise“ travel,
                                    other (Sonstiges; seit dem Leisten-Layout für die Leisten 3–5 hinter der Reise statt
                                    auf Leiste 4, die bei Jäger und Schamane voll ist); zuletzt none (kein Platz: passiv,
                                    nur ausgelöst, Lernzauber des Begleiters, Gestalt oder Haltung mit eigener
                                    Leistenseite, Kampfgestalt)
      BarKinds.Order()              → dieselbe Reihenfolge als Kopie
      BarKinds.Bar(art)             → 3 | 4 | 5 | nil (none und unbekannte Arten: kein Platz)
      BarKinds.Of(zauber)           → art, grundID, klasse | nil (Tabelle fehlt, Zauber unbekannt, gesperrt); jeder Rang
                                    über seine Grund-ID (Core.SpellKinds.Base)
      BarKinds.ForClass(klasse)     → { [art] = { Grund-ID … } } (Kopie; leer ohne Tabelle oder Klasse). Die Reihenfolge
                                    einer Liste ist die auf der Leiste: nach Grund-ID, Totems in fester Reihenfolge
                                    (erst alle setzen bzw. zurückrufen, dann Erde, Feuer, Wasser, Luft – so erzeugt,
                                    tools/leisten_arten.lua)
      BarKinds.KindsOfBar(leiste)   → { art … } in der Reihenfolge auf dieser Leiste (3, 4 oder 5; sonst leer)
      BarKinds.Name(art)            → Name der Art, deutsch bzw. englisch | nil
      BarKinds.SourceText()         → „laut Client-Tabellen (wago.tools, Build …)“

    Nur Kennungen aus einer mitgelieferten Tabelle – kein geheimer Wert wird gebraucht; Eingaben gehen trotzdem zuerst
    über Core.IsSecret (Leitlinie 6).
]]

local BarKinds = {}
Core.BarKinds = BarKinds

BarKinds.ORDER = { "interrupt", "control", "defense", "heal", "dispel", "res", "move", "attack",
    "buff", "aura", "pet", "totem", "track", "conjure", "travel", "other", "none" }
-- Aktionsleiste je Art (Blizzards Zählung: 3 unten rechts, 4 rechts, 5 rechts 2)
BarKinds.BARS = { interrupt = 3, control = 3, defense = 3, heal = 3, dispel = 3, res = 3, move = 3, attack = 3,
    buff = 4, aura = 4, pet = 4, totem = 4, track = 4, conjure = 4, travel = 5, other = 5 }

local L = Core.NewLocale({
    BARKIND_interrupt = "Unterbrechen",
    BARKIND_control = "Kontrolle",
    BARKIND_defense = "Verteidigung",
    BARKIND_heal = "Heilen",
    BARKIND_dispel = "Bannen",
    BARKIND_res = "Wiederbeleben",
    BARKIND_move = "Bewegung",
    BARKIND_attack = "Angriff",
    BARKIND_buff = "Stärkungen",
    BARKIND_aura = "Auren, Aspekte, Segen",
    BARKIND_pet = "Begleiter",
    BARKIND_totem = "Totems",
    BARKIND_track = "Aufspüren und Sicht",
    BARKIND_conjure = "Herbeizaubern",
    BARKIND_other = "Sonstiges",
    BARKIND_travel = "Reise",
    BARKIND_none = "Ohne Platz",
}, {
    BARKIND_interrupt = "Interrupt",
    BARKIND_control = "Crowd control",
    BARKIND_defense = "Defense",
    BARKIND_heal = "Healing",
    BARKIND_dispel = "Dispel",
    BARKIND_res = "Resurrect",
    BARKIND_move = "Movement",
    BARKIND_attack = "Attack",
    BARKIND_buff = "Buffs",
    BARKIND_aura = "Auras, aspects, blessings",
    BARKIND_pet = "Pet",
    BARKIND_totem = "Totems",
    BARKIND_track = "Tracking and vision",
    BARKIND_conjure = "Conjuring",
    BARKIND_other = "Other",
    BARKIND_travel = "Travel",
    BARKIND_none = "No slot",
})
BarKinds.L = L

local Num, Plain = Core.Num, Core.Plain

local function Id(v)
    if Core.IsSecret(v) then return nil end
    return Num(Plain(v))
end

local function Data()
    local t = ns.BarKindsData
    if type(t) == "table" and type(t.data) == "table" then return t end
    return nil
end

-- [Grund-ID] = { art, klasse } aus der erzeugten Tabelle, einmal gebaut (sie ändert sich im Spiel nicht)
local index
local function Index()
    if index then return index end
    local t = Data()
    if not t then return nil end
    index = {}
    for _, class in ipairs(Core.SortedKeys(t.data)) do
        for kind, list in pairs(type(t.data[class]) == "table" and t.data[class] or {}) do
            for _, id in ipairs(type(list) == "table" and list or {}) do
                if not index[id] then index[id] = { kind, class } end
            end
        end
    end
    return index
end

function BarKinds.Order()
    local out = {}
    for i, kind in ipairs(BarKinds.ORDER) do out[i] = kind end
    return out
end

function BarKinds.Bar(kind)
    if Core.IsSecret(kind) or type(kind) ~= "string" then return nil end
    return BarKinds.BARS[kind]
end

-- Arten einer Leiste in ihrer Reihenfolge dort (eine Stelle für „was gehört auf Leiste n“ – das Leisten-Layout fragt hier)
function BarKinds.KindsOfBar(bar)
    local out = {}
    if Core.IsSecret(bar) then return out end
    bar = Num(Plain(bar))
    for _, kind in ipairs(BarKinds.ORDER) do
        if bar ~= nil and BarKinds.BARS[kind] == bar then out[#out + 1] = kind end
    end
    return out
end

function BarKinds.Of(spellID)
    spellID = Id(spellID)
    local idx = spellID and Index()
    if not idx then return nil end
    local base = spellID
    local row = idx[spellID]
    if not row then
        base = Core.SpellKinds and Core.SpellKinds.Base and Core.SpellKinds.Base(spellID) or spellID
        row = base and idx[base]
    end
    if not row then return nil end
    return row[1], base, row[2]
end

function BarKinds.ForClass(class)
    local out = {}
    local t = Data()
    if Core.IsSecret(class) or type(class) ~= "string" then return out end
    local kinds = t and t.data[class]
    for kind, list in pairs(type(kinds) == "table" and kinds or {}) do
        out[kind] = {}
        for i, id in ipairs(list) do out[kind][i] = id end
    end
    return out
end

function BarKinds.Name(kind)
    if Core.IsSecret(kind) or type(kind) ~= "string" or (not BarKinds.BARS[kind] and kind ~= "none") then return nil end
    return L["BARKIND_" .. kind]
end

function BarKinds.SourceText()
    local t = Data()
    local CD = Core.ClientData
    local text = CD and CD.L and CD.L.CLIENTDATA_SOURCE or "%s"
    return text:format(t and t.build or "?")
end
