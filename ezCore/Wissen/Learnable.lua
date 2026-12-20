local _, ns = ...
local Core = ezCore

--[[
    Lernbares dauerhaft „bekannt“: Core.Learnable (19.12.2026). Blizzards Tooltip nennt „Bereits bekannt“ bei Büchern für
    den Begleiter nur für den gerufenen Dämon; ohne ihn oder nach /reload wäre ein schon gelerntes Grimoire wieder farbig
    (Spielwert vom 19.12.2026: Hexenmeister Stufe 25, Dämonenausbilder mit Zauberfolianten). ezCore merkt darum je Charakter,
    welche gelehrten Zauber gelernt sind, und das Item-Wissen (Knowledge.lua) liest es, wenn der Tooltip schweigt.

    Arten im Build 1.60.1.71427 (Client-Tabellen Item, ItemEffect, ItemXItemEffect, SpellEffect, SkillLineAbility,
    SkillLine; ein Gegenstand lehrt über ItemEffect mit Auslöser 6 „Lernen“ oder einen Benutzen-Zauber mit SpellEffect 36)
    und wovon „bekannt“ abhängt:
      * Begleiter-Bücher des Hexenmeisters (Grimoires, Klasse 9/0, Linien 188/189/204/205; Tabelle petBooks): je Dämon.
        Quellen: Zauberbuch des gerufenen Dämons (PetSpells.Remember, petSpells im Datensatz des Charakters), eine gelesene
        Zeile „Bereits bekannt“ am Grimoire (gilt dann für den Dämon des Buchs – Blizzard nennt sie nur für ihn).
      * Klassenbücher (Folianten, Kodizes, Tafeln …, Klasse 9/0; Tabelle spellBooks): je Charakter. Quellen: das eigene
        Zauberbuch (SpellSources.Learned, ein höherer Rang zählt mit), eine Zeile „Bereits bekannt“, das Lernen selbst
        (LEARNED_SPELL_IN_SKILL_LINE mit der Zauber-ID).
      * Was sonst einen Zauber lehrt (Runen und Zauber-Notizen, Beschwörungs-Schriftrollen, Reittiere, Haustiere;
        Tabelle itemMarks, Feld teach, der gelehrte Zauber im Feld teachSpell – ClientData.TeachSpell): je Charakter,
        gemerkt je Gegenstand aus der Zeile „Bereits bekannt“. Ohne Gemerktes fragt Known den gelehrten Zauber im eigenen
        Zauberbuch (SpellSources.Learned: IsPlayerSpell bzw. C_SpellBook, Reittiere über Core.MountCollected; ein höherer
        Rang zählt mit, ein niedrigerer nicht) und den Gegenstand in Blizzards Sammlungen (Reittiere, Haustiere,
        Spielzeuge – kontoweit, Core.Collections.Of) – ohne Tooltip und ohne zu merken (Quelle "tables"). 607 solche
        Gegenstände im Build 1.60.1.71427, 601 davon mit gelehrtem Zauber (sechs nennen einen Zauber, den der Build nicht
        führt).
      * Berufsrezepte: nicht gemerkt – ihr Tooltip nennt „Bereits bekannt“ unabhängig vom Begleiter, und wer einen Beruf
        verlernt, verlernt die Rezepte (ein gemerktes „bekannt“ wäre dann falsch).
      * Begleiter des Jägers: kein Gegenstand des Builds lehrt eine ihrer Fähigkeiten. SpellEffect 57 gibt es
        (73 Zeilen, Lernzauber der Dämonen), aber kein Gegenstand nutzt ihn; Gegenstände lehren Begleiter-Zauber nur
        über SpellEffect 36, und nur in den Linien 188/189/204/205 (Hexenmeister) – nie in einer Linie
        „Pet - <Familie>“. Sie lernen beim Tierausbilder und beim Zähmen. Nichts zu merken.

    Speicher: ezCoreDB.chars[charKey].learned = { spells = { [Zauber] = Quelle }, items = { [Gegenstand] = Quelle } },
    bei Grimoires dazu petSpells[Linie][Zauber] = Rang (PetSpells.lua; alte Speicher bleiben gültig). Quelle: "pet"
    (Begleiter-Zauberbuch), "tooltip" (Zeile „Bereits bekannt“), "learn" (Lern-Ereignis), "client" (eigenes Zauberbuch);
    nicht gespeichert: "tables" (lehrender Gegenstand laut Client-Tabellen, bekannt laut Zauberbuch oder Sammlung).

      Learnable.Taught(gegenstand) → { item, kind = "pet" | "class" | "teach", spell, rank, line, owner } | nil (lehrt
                                     laut Client-Tabellen nichts, Berufsrezept, keine Tabelle)
      Learnable.Known(gegenstand)  → bekannt (true | false), Quelle | nil, Eintrag von Taught | nil
      Learnable.Remember(gegenstand, quelle) → true, wenn gemerkt (Zeile „Bereits bekannt“ gelesen)
      Learnable.RememberSpell(zauber, quelle) → true, wenn ein Klassenbuch ihn lehrt und er gemerkt ist
      Learnable.Describe(gegenstand) → Text für den Prüfschritt „bekannt“ (deutsch)
      Learnable.SOURCE_TEXT[quelle] → Text der Quelle (deutsch, Prüfschritt)
]]

local Learnable = {}
Core.Learnable = Learnable

local Num = Core.Num

Learnable.SOURCE_TEXT = { pet = "Begleiter-Zauberbuch", tooltip = "Zeile „Bereits bekannt“", learn = "Lern-Ereignis",
    client = "eigenes Zauberbuch", tables = "Client-Tabellen + Zauberbuch/Sammlung" }

local function Id(item)
    if Core.IsSecret(item) then return nil end
    local id = Num(item)
    if not id and type(item) == "string" and Core.ItemID then id = Core.ItemID(item) end
    return id
end

local function Data(key)
    local CD = Core.ClientData
    local t = CD and type(CD.Table) == "function" and CD.Table(key) or nil
    return type(t) == "table" and t or nil
end

function Learnable.Taught(item)
    item = Id(item)
    if not item then return nil end
    local pets = Data("petBooks")
    local e = pets and pets[item]
    if type(e) == "table" and Num(e[1]) then
        local line = Num(e[5])
        local P = Core.PetSpells
        return { item = item, kind = "pet", spell = Num(e[1]), rank = Num(e[4]) or 0, line = line,
            owner = P and P.Owner and P.Owner(line) or nil }
    end
    local books = Data("spellBooks")
    e = books and books[item]
    if type(e) == "table" and Num(e[1]) then
        return { item = item, kind = "class", spell = Num(e[1]), rank = Num(e[4]) or 0 }
    end
    local CD = Core.ClientData
    if CD and type(CD.Teaches) == "function" and CD.Teaches(item) == true then
        -- gelehrter Zauber laut Client (19.12.2026, Paket lehrzauber); ohne Feld (ältere Tabelle) nur der Gegenstand
        local spell = type(CD.TeachSpell) == "function" and Num(CD.TeachSpell(item)) or nil
        return { item = item, kind = "teach", spell = spell }
    end
    return nil
end

-- Datensatz des Charakters; create legt learned an. → Datensatz, learned | nil
local function Store(create)
    local char = Core.Char and Core.Char() or nil
    if type(char) ~= "table" then return nil end
    local t = char.learned
    if type(t) ~= "table" then
        if not create then return char, nil end
        t = {}
        char.learned = t
    end
    if create then
        t.spells = type(t.spells) == "table" and t.spells or {}
        t.items = type(t.items) == "table" and t.items or {}
    end
    return char, t
end

local function Field(t, key) return type(t) == "table" and type(t[key]) == "table" and t[key] or nil end

-- Grimoires derselben Linie mit demselben Zaubernamen (Ränge einer Fähigkeit) → { { spell, rank } … }; ohne Namen nur
-- der eine Zauber
local function SameAbility(t)
    local out = { { spell = t.spell, rank = t.rank } }
    local name = Core.SpellName and Core.SpellName(t.spell) or nil
    if not name then return out end
    for _, e in pairs(Data("petBooks") or {}) do
        local spell = type(e) == "table" and Num(e[1]) or nil
        if spell and spell ~= t.spell and Num(e[5]) == t.line and Core.SpellName(spell) == name then
            out[#out + 1] = { spell = spell, rank = Num(e[4]) or 0 }
        end
    end
    return out
end

function Learnable.Remember(item, source)
    local t = Learnable.Taught(item)
    if not t then return false end
    local char, store = Store(true)
    if not store then return false end
    source = source or "tooltip"
    if t.kind == "pet" then
        if not t.line then return false end
        char.petSpells = type(char.petSpells) == "table" and char.petSpells or {}
        local line = type(char.petSpells[t.line]) == "table" and char.petSpells[t.line] or {}
        char.petSpells[t.line] = line
        -- dieser Rang und die niedrigeren derselben Fähigkeit (wie PetSpells.Remember)
        for _, e in ipairs(SameAbility(t)) do
            if e.rank <= t.rank and line[e.spell] == nil then
                line[e.spell] = e.rank
                if store.spells[e.spell] == nil then store.spells[e.spell] = source end
            end
        end
        if store.spells[t.spell] == nil then store.spells[t.spell] = source end
        return true
    elseif t.kind == "class" then
        if store.spells[t.spell] == nil then store.spells[t.spell] = source end
        return true
    end
    if store.items[t.item] == nil then store.items[t.item] = source end
    return true
end

-- Zauber → Klassenbuch, das ihn lehrt (einmal je Tabelle gebaut)
local bySpell, bySpellData
function Learnable.RememberSpell(spell, source)
    spell = not Core.IsSecret(spell) and Num(spell) or nil
    local books = spell and Data("spellBooks")
    if not books then return false end
    if bySpellData ~= books then
        bySpell, bySpellData = {}, books
        for item, e in pairs(books) do
            local s = type(e) == "table" and Num(e[1]) or nil
            if s then bySpell[s] = item end
        end
    end
    if not bySpell[spell] then return false end
    local _, store = Store(true)
    if not store then return false end
    if store.spells[spell] == nil then store.spells[spell] = source or "learn" end
    return true
end

function Learnable.Known(item)
    local t = Learnable.Taught(item)
    if not t then return false, nil, nil end
    local char, store = Store(false)
    if type(char) ~= "table" then return false, nil, t end
    local spells, items = Field(store, "spells"), Field(store, "items")
    if t.kind == "pet" then
        local line = Field(char.petSpells, t.line)
        if not line then return false, nil, t end
        for _, e in ipairs(SameAbility(t)) do
            if e.rank >= t.rank and line[e.spell] ~= nil then
                return true, spells and spells[e.spell] or "pet", t
            end
        end
        return false, nil, t
    elseif t.kind == "class" then
        if spells and spells[t.spell] then return true, spells[t.spell], t end
        local SS = Core.SpellSources
        if SS and type(SS.Learned) == "function" and SS.Learned(t.spell, t.rank) == true then
            Learnable.RememberSpell(t.spell, "client")
            return true, "client", t
        end
        return false, nil, t
    end
    if items and items[t.item] then return true, items[t.item], t end
    -- ohne Gemerktes: der gelehrte Zauber im eigenen Zauberbuch (ein höherer Rang zählt, ein niedrigerer nicht), der
    -- Gegenstand in Blizzards Sammlungen (Reittiere, Haustiere, Spielzeuge; ein Aussehen zählt nicht – das lehrt nichts)
    local SS = Core.SpellSources
    if t.spell and SS and type(SS.Learned) == "function" and SS.Learned(t.spell) == true then return true, "tables", t end
    local C = Core.Collections
    local c = C and type(C.Of) == "function" and C.Of({ itemID = t.item }) or nil
    if type(c) == "table" and c.kind ~= "appearance" and c.known == true then return true, "tables", t end
    return false, nil, t
end

local KIND_TEXT = { pet = "Begleiter-Buch", class = "Klassenbuch", teach = "lehrt (ohne Zauber in den Tabellen)",
    teachSpell = "lehrender Gegenstand" }
function Learnable.Describe(item)
    local t = Learnable.Taught(item)
    if not t then return "lehrt laut Client-Tabellen keinen Zauber (oder Berufsrezept – nicht gemerkt)" end
    local known, source = Learnable.Known(item)
    local what
    if t.spell then
        what = ("lehrt %s %s (%s%s%s)"):format(tostring(t.spell), tostring(Core.SpellName and Core.SpellName(t.spell) or "?"),
            t.kind == "teach" and KIND_TEXT.teachSpell or KIND_TEXT[t.kind], t.owner and (", " .. t.owner) or "",
            (t.rank or 0) > 0 and (", Rang " .. t.rank) or "")
    else
        what = KIND_TEXT[t.kind]
    end
    return ("%s, gemerkt %s%s"):format(what, known and "ja" or "nein",
        known and (" (" .. tostring(Learnable.SOURCE_TEXT[source] or source) .. ")") or "")
end

-- Zauberbuch des Dämons neu gemerkt (PetSpells.Remember, nur wenn etwas dazukam): das Item-Wissen über Lernbares neu
-- ansehen – nach dem Kampf (Core.AfterCombat), nur das Lernbare (Knowledge.RefreshLearnable)
function Learnable.Refresh()
    local K = Core.Knowledge
    if not (K and type(K.RefreshLearnable) == "function") then return end
    if type(Core.AfterCombat) == "function" then
        Core.AfterCombat(K.RefreshLearnable, "ezCore.Learnable")
    else
        K.RefreshLearnable()
    end
end
-- Ein Zauber des Charakters gelernt: ein Klassenbuch dazu gilt ab jetzt als bekannt
ns.On("LEARNED_SPELL_IN_SKILL_LINE", function(_, spell)
    Core.Try("ezCore", "Learnable.RememberSpell", Learnable.RememberSpell, spell, "learn")
end)
