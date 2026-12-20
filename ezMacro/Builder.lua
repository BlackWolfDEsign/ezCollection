local _, ns = ...
local L = ns.L

-- Bedingungs-Baukasten (wie Macro Toolkit): Knopf „Bedingung“ auf der Seite „Anpassen“ öffnet ein Menü.
-- Oben fertige Bausteine („Maus, sonst Ziel“ …), darunter eine eigene Bedingung zum Ankreuzen: ein Ziel,
-- beliebig viele Zustände, Haltungen bzw. Gestalten und Tasten. „Einfügen“ setzt sie an der Schreibmarke in den Makrotext.
-- Blizzards Makro-Bedingungen: [@ziel,help,nodead,mod:shift,combat …], mehrere Klammern = „sonst“.
local Builder = {}
ns.Builder = Builder

-- Fertige Bausteine: Text der Bedingung und Beschreibung (L.BUILDER_Q_<key>). „Heilen: Maus“ setzt das Mitglied unter
-- der Maus zuerst – kein Durchrutschen auf das Ziel (ns.GroupFirst, Spieltest 15.11.2026).
-- Die Ketten der ersten drei baut ezCores Makro-Logik (Spells.MacroCondition; Paket ezmacro/ssot-doppelungen – vorher
-- fester Text hier): Maus, sonst Ziel (Mitspieler bzw. Gegner) und Fokus, sonst Ziel.
local Cond = ezCore.Spells.MacroCondition
Builder.QUICK = {
    { key = "MOUSE_HELP", text = ns.GroupFirst(Cond(nil, "help", { "mouseover", "target" })) },
    { key = "MOUSE_HARM", text = Cond(nil, "harm", { "mouseover", "target" }) },
    { key = "FOCUS", text = Cond(nil, "harm", { "focus", "target" }) },
    { key = "SELF_ALT", text = "[mod:alt,@player][]" },
    { key = "CURSOR", text = "[@cursor]" },
    { key = "COMBAT", text = "[combat]" },
    { key = "NOCOMBAT", text = "[nocombat]" },
    { key = "SHIFT", text = "[mod:shift]" },
}

-- Ziele (eins oder keins), Zustände und Tasten (beliebig viele). Gegenstücke wie combat/nocombat auch für Tarnung,
-- Kanalisieren und Begleiter; Haltung und Gestalt im eigenen Untermenü (Prüfung aller Module vom 05.12.2026,
-- P3-ezMacro-08: die Vorlagen und ezCores Makro-Logik nutzen genau diese Bedingungen). [@pet,dead] entsteht aus Ziel
-- „@pet“ und Zustand „dead“.
Builder.TARGETS = { "@mouseover", "@focus", "@target", "@targettarget", "@player", "@cursor", "@pet" }
Builder.STATES = { "help", "harm", "exists", "nodead", "dead", "party", "raid", "combat", "nocombat", "stealth",
    "nostealth", "mounted", "nomounted", "swimming", "flying", "indoors", "outdoors", "group", "group:raid", "channeling",
    "nochanneling", "pet", "nopet" }
Builder.FORMS = { "form", "noform" }
Builder.KEYS = { "mod:shift", "mod:ctrl", "mod:alt", "nomod", "btn:2" }

local chosen = { target = nil, set = {} }

-- Haltung oder Gestalt mit Nummer: die Nummer ist der Platz auf Blizzards Haltungsleiste (GetShapeshiftFormInfo, gelesen
-- über ezCores Spells.FormNames) – keine feste Liste, denn sie ändert sich mit jeder gelernten Haltung. Krieger schreiben
-- „stance“, alle anderen „form“; für Blizzards Makro-Bedingungen ist beides dasselbe.
function Builder.FormWord() return ns.playerClass == "WARRIOR" and "stance" or "form" end

-- Haltungen und Gestalten der Leiste → { { index, name, spell } }; leer ohne Leiste oder wenn sie gesperrt ist
function Builder.Forms()
    local spells = ezCore.Spells
    local list = spells and type(spells.FormNames) == "function" and spells.FormNames() or {}
    local out = {}
    for _, form in ipairs(list) do
        if type(form) == "table" and tonumber(form.index) and type(form.name) == "string" then out[#out + 1] = form end
    end
    return out
end

-- Bedingung aus der Auswahl, z. B. „[@mouseover,help,nodead]“; ohne Auswahl „[]“. Gewählte Nummern der Haltungsleiste
-- (Schlüssel „form:<n>“) werden eine Bedingung: „form:1/3“ heißt „in Gestalt 1 oder 3“.
function Builder.Compose(target, set)
    local parts = {}
    if target then parts[#parts + 1] = target end
    for _, list in ipairs({ Builder.STATES, Builder.FORMS }) do
        for _, condition in ipairs(list) do
            if set[condition] then parts[#parts + 1] = condition end
        end
    end
    local numbers = {}
    for key, on in pairs(set) do
        local n = on and type(key) == "string" and tonumber(key:match("^form:(%d+)$"))
        if n then numbers[#numbers + 1] = n end
    end
    table.sort(numbers)
    if #numbers > 0 then parts[#parts + 1] = Builder.FormWord() .. ":" .. table.concat(numbers, "/") end
    for _, condition in ipairs(Builder.KEYS) do
        if set[condition] then parts[#parts + 1] = condition end
    end
    return "[" .. table.concat(parts, ",") .. "]"
end

function Builder.Current() return Builder.Compose(chosen.target, chosen.set) end

function Builder.Reset()
    chosen.target = nil
    wipe(chosen.set)
end

-- Eigener Textschlüssel, wo zwei Bausteine sonst denselben bekämen: Zustand „pet“ (du hast einen Begleiter) neben dem
-- Ziel „@pet“ (BUILDER_C_PET).
Builder.LABEL_KEY = { pet = "BUILDER_C_HASPET" }

-- Beschriftung eines Bausteins: Text der Bedingung und, falls übersetzt, was sie bedeutet.
local function Label(condition)
    local key = Builder.LABEL_KEY[condition] or ("BUILDER_C_" .. condition:gsub("[@:]", ""):upper())
    local meaning = L[key]   -- fehlende Texte liefern den Schlüssel selbst
    if type(meaning) == "string" and meaning ~= key then
        return condition .. "  " .. ezCore.Grey(meaning)   -- Erklärung grau wie ezCores Hinweise (Design-System 2.5)
    end
    return condition
end

-- Menü am Knopf; insert(text) fügt in den Makrotext ein.
-- Menü über ezCore.Menu (Blizzards MenuUtil); Häkchen lassen das Menü offen.
local function GetTarget() return chosen.target end
local function SetTarget(target) chosen.target = target end

local function Toggle(root, condition)
    ezCore.Menu.Toggle(root, Label(condition), function() return chosen.set[condition] == true end,
        function(on) chosen.set[condition] = on or nil end)
end

function Builder.Menu(owner, insert)
    local Menu = ezCore.Menu
    return Menu.Open(owner, function(root)
        Menu.Title(root, L.BUILDER_QUICK)
        for _, quick in ipairs(Builder.QUICK) do
            Menu.Button(root, L["BUILDER_Q_" .. quick.key] .. "  " .. ezCore.Grey(quick.text), function()
                insert(quick.text .. " ")
            end)
        end
        Menu.Divider(root)
        Menu.Title(root, L.BUILDER_OWN)
        local targets = Menu.Button(root, L.BUILDER_TARGET)
        Menu.Radio(targets, L.BUILDER_TARGET_NONE, GetTarget, SetTarget, nil)
        for _, target in ipairs(Builder.TARGETS) do
            Menu.Radio(targets, Label(target), GetTarget, SetTarget, target)
        end
        local states = Menu.Button(root, L.BUILDER_STATE)
        for _, condition in ipairs(Builder.STATES) do Toggle(states, condition) end
        -- Haltung/Gestalt: ohne Haltungsleiste nur form und noform; die Nummern kommen beim Öffnen aus der Leiste
        local forms = Menu.Button(root, L.BUILDER_FORM)
        Menu.Tip(forms, L.BUILDER_FORM, L.BUILDER_FORM_TIP)
        for _, condition in ipairs(Builder.FORMS) do Toggle(forms, condition) end
        local word = Builder.FormWord()
        for _, form in ipairs(Builder.Forms()) do
            local key = "form:" .. form.index
            Menu.Tip(Menu.Toggle(forms, word .. ":" .. form.index .. "  " .. ezCore.Grey(form.name),
                function() return chosen.set[key] == true end, function(on) chosen.set[key] = on or nil end),
                form.name, L.BUILDER_FORM_TIP)
        end
        local keys = Menu.Button(root, L.BUILDER_KEYS)
        for _, condition in ipairs(Builder.KEYS) do Toggle(keys, condition) end
        Menu.Button(root, L.BUILDER_INSERT, function()
            insert(Builder.Current() .. " ")
        end)
        Menu.Button(root, L.BUILDER_RESET, Builder.Reset)
        Menu.Divider(root)
        Menu.Button(root, L.BUILDER_SHOWTOOLTIP, function() insert("#showtooltip\n") end)
    end)
end
