local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Mouseover je Klick-Belegung (Wunsch des Nutzers vom 05.12.2026, wörtlich: „das Mousover-Zauber Option sollte an jeder
    Klickbelegung seperat hängen und aktiviert werden können dafür ohne extra Tastenwahl da diese ja pro Zauber festegelegt
    wird, mouse-over hat keine Funktion, ich verstehe das so, wenn aktiviert reicht Tastenkombi über NPC statt auf rahmen zu
    klicken“; bestätigt mit „Ja, genau so (Empfohlen)“).

    Befund – warum Blizzards Kästchen „Mouseover-Zauber“ für Klick-Zauber nichts tut (Forever-Quelle, Build 1.60.1.71309):
      * Kästchen und Auswahlfeld oben in Blizzards Fenster „Klick-Zauber“ gehören Blizzard (Blizzard_ClickBindingUI.xml,
        EnableMouseoverCastCheckbox und MouseoverCastKeyDropdown), nicht ezHeal. Sie stellen die CVar enableMouseoverCast und
        den ModifiedClick MOUSEOVERCAST – „parity with the Interface Option Panel“, dieselbe Einstellung wie unter Kampf.
      * Ausgewertet wird beides nur in SecureButton_GetModifiedUnit, und nur für Knöpfe mit dem Attribut
        checkmouseovercast (SecureTemplates.lua). Das setzt allein Blizzards Aktionsknopf (Blizzard_ActionBar/Shared/
        ActionButton.lua). Ein Klick-Zauber läuft über SecureUnitButton_OnClick → C_ClickBindings.ExecuteBinding mit der
        Einheit des angeklickten Rahmens; die Klick-Belegung kennt nur Maustasten auf Rahmen. In der Welt gibt es dafür
        keinen Weg – Blizzards Kästchen wirkt also nur auf die Aktionsleisten.

    Umbau (Leitlinien 1, 3, 5): Jede Zeile in Blizzards Fenster mit Zauber, Begleiter-Aktion oder Makro und einer Taste
    bekommt einen Haken „Mouseover“ (Kind von Blizzards Zeile, nur über hooksecurefunc an ClickBindingLineMixin.Init;
    von Blizzards Daten wird nur gelesen). Ist er an, legt ezHeal dieselbe Maustaste samt Umschalttasten als
    Übersteuerung auf einen eigenen sicheren Knopf (ezCores Core.SecureButton, Makrotext „/cast [@mouseover,…] Name“ bzw.
    das Makro selbst) – aber nur, solange eine passende Figur unter der Maus steht:
      * Ein eigener Halter (SecureHandlerStateTemplate, ohne Eltern) hört über Blizzards Zustandstreiber auf
        M.DRIVER („help“, „harm“, „any“, „none“) und setzt bzw. löst die Tasten im geschützten Umfeld (M.BIND_BODY) –
        auch im Kampf, ohne Aufruf aus Addon-Code. Ohne Figur unter der Maus gilt die Taste, wie sie ist (Blizzards
        Verhalten, eigene Belegung des Spielers).
      * Hilfszauber (Client: IsSpellHelpful, Wiederbeleben laut ezCores Zauberarten) nur über Freunden, Schadenszauber nur
        über Gegnern, Makros und Unbestimmtes über jeder Figur (Core.SpellKinds.Of).
      * Takt (Blizzards SecureStateDriver.lua): Der Zustandstreiber prüft alle 0,2 s; für das Mausziel gibt es bewusst
        kein Ereignis. Ein Druck auf Umschalt, Strg oder Alt (MODIFIER_STATE_CHANGED) lässt ihn sofort neu prüfen –
        steht die Maus schon auf der Figur, greift eine Taste mit Umschalttaste also beim Drücken der Umschalttaste.
        Bis zu 0,2 s wartet nur eine Taste ohne Umschalttaste (etwa Maustaste 4 allein) oder eine, deren Umschalttaste
        schon gehalten war, bevor die Maus auf die Figur kam. Der Makrotext prüft beim Druck noch einmal – liegt die
        Taste nach dem Verlassen der Figur noch kurz, wirkt sie ins Leere statt auf dein Ziel.
      * Gesetzt, geändert und gelöst wird nur außerhalb des Kampfes (sonst nach PLAYER_REGEN_ENABLED über
        ns.AfterCombat); im Kampf arbeitet nur der Zustandstreiber mit dem, was schon steht.
    Grenzen, sichtbar im Tooltip des Hakens:
      * Links- und Rechtsklick ohne Umschalttaste (BUTTON1/BUTTON2) steuern in der Welt Kamera, Ziel und Interaktion –
        nie übersteuert, Haken ausgegraut. Blizzards eigene Tastaturbelegung nimmt BUTTON1/BUTTON2 gar nicht an
        (BindingUtil.lua, IsKeyPressIgnoredForBinding).
      * Mit Umschalttaste fällt eine Taste ohne eigene Belegung auf die der blanken Taste zurück (Links: Kamera/Ziel,
        Rechts: Drehen/Interagieren, sonst die Belegung des Spielers). Liegt dort etwas – oder auf der Taste selbst –,
        fragt ezHeal vor dem Haken (Core.Confirm) und merkt sich, was es übersteuern darf; kommt später eine andere
        Belegung dazu, ruht die Taste und der Chat sagt es einmal je Sitzung (Hinweis statt still überschreiben).
      * „Ziel“ und „Menü“ (Interaktionen), Zeilen ohne Taste und die leere neue Zeile bekommen keinen Haken.
      * Liegt die Zeile auf Blizzards Selbstwirk-Taste (ab Werk Alt, aus dem Client), sagt der Tooltip es und die
        Beschriftung ist gelb; die Taste in der Welt bleibt (M.HitsSelfCast). Der Rat bei blankem Links-/Rechtsklick
        nennt nur Umschalttasten außer der Selbstwirk-Taste (M.BlockedText).
    Gemerkt je Charakter (Blizzards Klick-Belegung gilt je Charakter): ezHealDB.mouseover[charKey][Taste] =
    { kind, id, name, accepted } – Schlüssel ist die Taste in Blizzards Schreibweise („SHIFT-BUTTON4“). Ein Haken gilt für
    die Belegung, die auf dieser Taste liegt, solange es dieselbe Aktion ist (gleiche ID oder gleicher Name – ein neuer
    Rang desselben Zaubers behält ihn, ein anderer Zauber auf der Taste nicht). Liegt ein niedrigerer Rang ab Rang 2 auf
    der Taste (ezMacros „Rang behalten“), nennt der Makrotext ihn („Name(Rang n)“, ezCores Spells.CastName) – sonst
    wirkte die Welt den höchsten Rang, der Rahmen den belegten. Rang 1 ist die Grund-ID, die Blizzards Doku als actionID
    nennt: Dort bleibt der Name allein (die Welt wirkt den höchsten Rang), bis der Spieltest klärt, was Forever speichert.
    Blizzards Kästchen bleibt (es wirkt auf die Aktionsleisten); sein Tooltip bekommt einen Hinweis auf den Haken an der
    Zeile. Schalter „mouseoverRows“ (ab Werk an) zeigt die Haken; aus = keine Haken, keine Taste in der Welt (die Haken
    bleiben gemerkt). Neben einem anderen Addon für Klick-Zauber (Clique …) hält ezHeal sich zurück (Leitlinie 9).
]]

local M = {}
ns.Mouseover = M

M.HEADER = "ezHealMouseoverHeader"     -- Halter (globaler Name, damit /fstack und Fehlerlisten ihn nennen)
M.BUTTON = "ezHealMouseover"           -- sichere Knöpfe ezHealMouseover1 … (ezCores Core.SecureButton)
M.STATE = "ezheal"                     -- Zustand am Halter: state-ezheal
M.DRIVER = "[@mouseover,help] help; [@mouseover,harm] harm; [@mouseover,exists] any; none"
M.CONDITIONS = { help = "[@mouseover,help]", harm = "[@mouseover,harm]", any = "[@mouseover,exists]" }
M.CAST = "/cast"                       -- Blizzards Befehl, in jeder Sprache gültig (SLASH_CAST1)
M.CLICKS = { "AnyDown", "AnyUp" }      -- wie ezCores Stellvertreter: Blizzards „Aktion bei Tastendruck“ gilt
M.KINDS = { spell = true, macro = true, pet = true }
M.BLOCKED = { BUTTON1 = true, BUTTON2 = true }   -- ohne Umschalttaste nie (Kamera, Ziel, Interaktion)
-- Worauf eine Taste mit Umschalttaste ohne eigene Belegung zurückfällt, wenn die blanke Taste Links oder Rechts ist
-- (Blizzards versteckte Belegungen in Bindings_Camelot.xml; die Texte nennt ezHeal selbst)
M.BASE_ACTIONS = { BUTTON1 = "CAMERAORSELECTORMOVE", BUTTON2 = "TURNORACTION" }
M.DELAY = 8                -- Sekunden nach dem Anmelden bis zum zweiten Blick (der Client lädt sein Profil nach)
M.AFTER_SPEC = 2           -- Sekunden nach einem Wechsel der Talentgruppe
M.WINDOW_DELAY = 1.5       -- Sekunden nach dem Schließen von Blizzards Fenster bis zum zweiten Blick
M.WAIT = "mouseover"       -- Schlüssel für ns.AfterCombat
M.BOX_SIZE = 20            -- Haken an der Zeile: unten rechts, unter Blizzards Löschen-Knopf (oben rechts, 24 × 22,
M.BOX_X, M.BOX_Y = -2, -13 -- Mitte 8 über der Zeilenmitte); die Zeile ist 46 hoch (Blizzard_ClickBindingUI.xml)

-- Tasten setzen und lösen, im geschützten Umfeld des Halters (Blizzards SecureHandlerStateTemplate). Läuft auch im
-- Kampf; liest nur die Attribute des eigenen Halters, die ezHeal außerhalb des Kampfes gesetzt hat.
M.BIND_BODY = [[
self:ClearBindings()
if newstate == "help" or newstate == "harm" or newstate == "any" then
    local count = self:GetAttribute("ezheal-count") or 0
    for i = 1, count do
        local kind = self:GetAttribute("ezheal-kind" .. i)
        if kind == "any" or kind == newstate then
            local key, name = self:GetAttribute("ezheal-key" .. i), self:GetAttribute("ezheal-button" .. i)
            if key and name then self:SetBindingClick(false, key, name, "LeftButton") end
        end
    end
end
]]
-- Dasselbe nach einer Änderung der Liste (außerhalb des Kampfes): mit dem Zustand, den der Treiber zuletzt gesetzt hat
M.EXECUTE_BODY = "local newstate = self:GetAttribute(\"state-" .. M.STATE .. "\")\n" .. M.BIND_BODY

local header                -- Halter (nil, solange nichts gebunden war)
local driverOn = false      -- Zustandstreiber angemeldet?
local slotsUsed = 0         -- höchste Zahl gesetzter Plätze am Halter (zum Leeren)
local applied = {}          -- [Taste] = Plan, wie zuletzt angewandt
local appliedList = {}      -- dieselben Pläne in Reihenfolge
local appliedSig            -- Kennung der zuletzt angewandten Liste
local waiting = false       -- wartet auf das Kampfende
local told = {}             -- [Taste .. Belegung] = true: neuer Konflikt in dieser Sitzung schon gesagt
local boxes = setmetatable({}, { __mode = "k" })     -- [Blizzards Zeile] = eigener Haken
local boxEntry = setmetatable({}, { __mode = "k" })  -- [Haken] = Eintrag der Zeile (gelesen)
local rowsHooked, windowHooked = false, false

---------------------------------------------------------------------------
-- Lesen
---------------------------------------------------------------------------

local function CB()
    local cb = Core.ClickBindings
    if type(cb) ~= "table" or type(cb.Available) ~= "function" or not cb.Available() then return nil end
    return cb
end

local function Text(value)
    if Core.IsSecret(value) or type(value) ~= "string" or value == "" then return nil end
    return value
end

local function MacroName(index)
    if Core.IsSecret(index) or index == nil or type(GetMacroInfo) ~= "function" then return nil end
    local ok, name = pcall(GetMacroInfo, index)
    return ok and Text(name) or nil
end

-- Gemerkte Haken dieses Charakters: { [Taste] = { kind, id, name, accepted } } (create: anlegen)
local function Store(create)
    local T = ns.Templates
    return T and T.CharStore and T.CharStore("mouseover", create) or nil
end
M.Store = Store

-- Vergisst ezCore einen Charakter, vergisst ezHeal seine Haken mit (Core.lua, CHAR_FORGOTTEN)
function M.Forget(key)
    local db = ns.db
    if type(db) == "table" and type(db.mouseover) == "table" and key then db.mouseover[key] = nil end
end

-- Maustaste → Taste in der Schreibweise der Tastaturbelegung ("BUTTON4"); Blizzards Umrechnung (BindingUtil.lua,
-- GetConvertedKeyOrButton), sonst dieselbe Regel (Links 1, Rechts 2, Mitte 3, ButtonN = N, bis 31)
local OWN_BUTTON_KEYS = { LeftButton = "BUTTON1", RightButton = "BUTTON2", MiddleButton = "BUTTON3" }
function M.ButtonKey(button)
    if Core.IsSecret(button) or type(button) ~= "string" then return nil end
    local convert = rawget(_G, "GetConvertedKeyOrButton")
    if type(convert) == "function" then
        local ok, key = pcall(convert, button)
        if ok and not Core.IsSecret(key) and type(key) == "string" and key:match("^BUTTON%d+$") then return key end
    end
    local key = OWN_BUTTON_KEYS[button]
    if key then return key end
    local number = tonumber(button:match("^Button(%d+)$"))
    if number and number >= 1 and number <= 31 then return "BUTTON" .. number end
    return nil
end

local MODIFIER_OK = { ALT = true, CTRL = true, SHIFT = true, META = true }

-- Maustaste und Umschalttasten (Blizzards Maske) → Taste der Tastaturbelegung („ALT-CTRL-SHIFT-BUTTON4“, Blizzards
-- Reihenfolge über ezCores Core.Keys.NormalizeKey) | nil
function M.Chord(button, modifiers)
    local key = M.ButtonKey(button)
    local cb = CB()
    if not key or not cb or type(cb.ModifierNames) ~= "function" then return nil end
    if Core.IsSecret(modifiers) then return nil end
    local names = cb.ModifierNames(modifiers or 0)
    if type(names) ~= "table" then return nil end
    local parts = {}
    for _, name in ipairs(names) do
        if not MODIFIER_OK[name] then return nil end
        parts[#parts + 1] = name
    end
    parts[#parts + 1] = key
    local keys = Core.Keys
    if not (keys and type(keys.NormalizeKey) == "function") then return nil end
    return (keys.NormalizeKey(table.concat(parts, "-")))
end

-- Eintrag aus Blizzards Zeile (elementData.bindingInfo, nur gelesen) → { kind, type, id, name, button, modifiers } | nil.
-- Zeilen ohne Taste (unbound, neue leere Zeile) haben keine button.
local function KindOfType(typeNumber)
    local cb = Core.ClickBindings
    local enum = Core.Peek(rawget(_G, "Enum"), "ClickBindingType")
    if type(cb) ~= "table" or type(cb.KINDS) ~= "table" or type(enum) ~= "table" or typeNumber == nil then return nil end
    for kind, name in pairs(cb.KINDS) do
        if Core.Plain(Core.Peek(enum, name)) == typeNumber then return kind end
    end
    return nil
end

function M.FromElement(elementData)
    if Core.IsSecret(elementData) or type(elementData) ~= "table" then return nil end
    local info = Core.Peek(elementData, "bindingInfo")
    if Core.IsSecret(info) or type(info) ~= "table" then return nil end
    local typeNumber, id = Core.Plain(Core.Peek(info, "type")), Core.Plain(Core.Peek(info, "actionID"))
    local kind = KindOfType(typeNumber)
    if not kind then return nil end
    local entry = { kind = kind, type = typeNumber, id = id, button = Text(Core.Peek(info, "button")),
        modifiers = Core.Plain(Core.Peek(info, "modifiers")) or 0 }
    if Core.Plain(Core.Peek(elementData, "unbound")) == true then entry.button = nil end
    if kind == "macro" then entry.name = MacroName(id) end
    return entry
end

-- Name der Aktion für Haken und Makrotext: Zauber und Begleiter-Aktionen nur mit dem Namen aus dem Client (ein Ersatzname
-- aus ezCore träfe im Makrotext womöglich nicht), Makros mit ihrem Namen
function M.ActionName(entry)
    if type(entry) ~= "table" then return nil end
    if entry.kind == "macro" then return Text(entry.name) or MacroName(entry.id) end
    local spells = Core.Spells
    if not (spells and type(spells.Name) == "function") or entry.id == nil then return nil end
    local name, fromClient = spells.Name(entry.id)
    if fromClient and Text(name) then return name end
    return nil
end

-- Gleiche Aktion? Gleiche Art und gleiche ID oder gleicher Name (neuer Rang, verschobene Makronummer)
function M.Matches(mark, entry)
    if type(mark) ~= "table" or type(entry) ~= "table" or mark.kind ~= entry.kind then return false end
    if mark.id ~= nil and mark.id == entry.id then return true end
    local name = M.ActionName(entry)
    return mark.name ~= nil and name ~= nil and mark.name == name
end

-- Gemerkter Haken für diesen Eintrag | nil
function M.MarkOf(entry, chord)
    chord = chord or (entry and M.Chord(entry.button, entry.modifiers))
    local store = chord and Store(false)
    local mark = store and store[chord]
    if mark and M.Matches(mark, entry) then return mark end
    return nil
end

-- Worauf ein Druck in der Welt wirken darf: "help" (Freunde), "harm" (Gegner), "any" (jede Figur; Makros bestimmen ihr
-- Ziel selbst). Laut Client (IsSpellHelpful/IsSpellHarmful) über ezCores Zauberarten; Wiederbeleben zählt als Hilfe.
function M.TargetKind(entry)
    if type(entry) ~= "table" or entry.kind == "macro" then return "any" end
    local kinds = Core.SpellKinds
    local info = kinds and type(kinds.Of) == "function" and kinds.Of(entry.id) or nil
    if type(info) == "table" then
        if info.family == "help" or info.kind == "res" then return "help" end
        if info.family == "harm" then return "harm" end
    end
    return "any"
end

-- Name im Makrotext: Zauber über ezCores Spells.CastName – liegt auf der Taste ein niedrigerer Rang ab Rang 2 eines
-- Zaubers, dessen höheren Rang du kennst, „Name(Rang n)“, sonst der Name allein (Prüfung aller Module vom 05.12.2026).
-- /cast ohne Rang wirkt den höchsten gelernten Rang (Spieltest vom 23.11.2026); die Klick-Belegung wirkt laut ezHeals
-- Modell den belegten (Klick-Legende, Rangtausch, ezMacros „Rang behalten“) – die Taste in der Welt soll dasselbe tun wie
-- am Rahmen. Die Grund-ID (Rang 1 laut Client-Tabellen, ezCores SpellKinds.Base) bekommt nie einen Rang: Blizzards Doku
-- nennt die actionID der Klick-Belegung „Base spellID for spell“ (ClickBindingsDocumentation.lua) – speicherte Forever
-- immer die Grund-ID, wirkte die Welt sonst Rang 1, wo der Rahmen womöglich den höchsten wirkt (Nachbesserung zu
-- P3-ezHeal-07). Ohne Client-Tabelle (Grund-ID unbekannt) ebenso der Name allein. Zeigt der Spieltest
-- (/ez debug pruefe klickzauber), dass der Rahmen immer den höchsten wirkt, gleichen Legende, Rangtausch und dieser Name
-- sich an. Begleiter-Aktionen und Makros mit ihrem Namen.
local function CastText(entry, name)
    if entry.kind ~= "spell" then return name end
    local id = Core.Num(entry.id)
    local kinds = Core.SpellKinds
    local base = id and kinds and type(kinds.Base) == "function" and Core.Num(kinds.Base(id)) or nil
    if not base or base == id then return name end
    local spells = Core.Spells
    local cast = spells and type(spells.CastName) == "function" and spells.CastName(id) or nil
    if type(cast) == "string" and cast ~= "" and not cast:find("[%c;%[%]]") then return cast end
    return name
end

-- Aktion des sicheren Knopfs → { type = "macro", macrotext | macro } | nil (Name unbekannt oder unbrauchbar)
function M.Action(entry, kind)
    local name = M.ActionName(entry)
    if not name or name:find("[%c;%[%]]") then return nil end
    if entry.kind == "macro" then return { type = "macro", macro = name } end
    local condition = M.CONDITIONS[kind] or M.CONDITIONS.any
    return { type = "macro", macrotext = M.CAST .. " " .. condition .. " " .. CastText(entry, name) }
end

-- Belegung des Spielers auf dieser Taste (ohne Übersteuerungen; ezCores Core.Keys.Conflict). Hat eine Taste mit
-- Umschalttaste keine eigene, fällt sie auf die der blanken Taste zurück. → Text, Belegung, blanke Taste | nil
function M.Conflict(chord)
    local keys = Core.Keys
    if type(chord) ~= "string" or not (keys and type(keys.Conflict) == "function") then return nil end
    local text, action = keys.Conflict(chord)
    if action then return text, action, nil end
    local base = chord:match("([^%-]+)$")
    if not base or base == chord then return nil end
    local fixed = M.BASE_ACTIONS[base]
    if fixed then return L["MO_BASE_" .. base], fixed, base end
    text, action = keys.Conflict(base)
    if action then return text, action, base end
    return nil
end

-- Zustand eines Hakens mit Plan: "on", Plan | "conflict" | "unknown" | "blocked"
function M.Plan(entry, chord, mark)
    if M.BLOCKED[chord] then return "blocked" end
    local _, action = M.Conflict(chord)
    if action and mark.accepted ~= action then return "conflict" end
    local kind = M.TargetKind(entry)
    local todo = M.Action(entry, kind)
    if not todo then return "unknown" end
    return "on", { key = chord, kind = kind, action = todo, entry = entry }
end

-- Schalter an, Klick-Zauber im Client, kein anderes Addon für Klick-Zauber?
function M.Active()
    return ns.Enabled("mouseoverRows") and CB() ~= nil and not ns.ClickCaster()
end

-- Gewünschte Tasten aus der gespeicherten Belegung → Liste der Pläne (nach Taste), { [Taste] = Zustand }
function M.Desired()
    local list, states = {}, {}
    if not M.Active() then return list, states end
    local cb = CB()
    local current = cb and cb.List()
    local store = Store(false)
    if type(current) ~= "table" or type(store) ~= "table" then return list, states end
    for _, entry in ipairs(current) do
        if M.KINDS[entry.kind] and entry.button then
            local chord = M.Chord(entry.button, entry.modifiers)
            local mark = chord and store[chord]
            if mark and not states[chord] and M.Matches(mark, entry) then
                local state, plan = M.Plan(entry, chord, mark)
                states[chord] = state
                if plan then list[#list + 1] = plan end
            end
        end
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list, states
end

local function Signature(list)
    local parts = {}
    for _, plan in ipairs(list) do
        local action = plan.action
        parts[#parts + 1] = table.concat({ plan.key, plan.kind, tostring(action.macro), tostring(action.macrotext) }, "|")
    end
    return table.concat(parts, "\n")
end

---------------------------------------------------------------------------
-- Anwenden (nur außerhalb des Kampfes)
---------------------------------------------------------------------------

local function Safe(what, fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, err = pcall(fn, ...)
    if not ok then Core.Error(ADDON, err, "Mouseover " .. what) end
    return ok
end

-- Halter anlegen (ohne Eltern: kein Rahmen unter UIParent; Leitlinie 1) → Halter | nil
local function Header()
    if header then return header end
    if type(CreateFrame) ~= "function" or rawget(_G, M.HEADER) ~= nil then return nil end
    local ok, frame = pcall(CreateFrame, "Frame", M.HEADER, nil, "SecureHandlerStateTemplate")
    if not ok or type(frame) ~= "table" then
        Core.Error(ADDON, frame, "Mouseover Halter")
        return nil
    end
    frame:SetAttribute("_onstate-" .. M.STATE, M.BIND_BODY)
    header = frame
    return header
end

-- Neue Konflikte einmal je Sitzung sagen (der Haken bleibt gemerkt, die Taste ruht)
local function TellConflicts(states)
    local cb = CB()
    local store = Store(false)
    for chord, state in pairs(states) do
        if state == "conflict" then
            local text, action = M.Conflict(chord)
            local id = chord .. "\0" .. tostring(action)
            if not told[id] and store and store[chord] then
                told[id] = true
                local key = cb and M.KeyTextOf(chord) or chord
                ns.Print(L.MO_NEW_CONFLICT:format(key, tostring(text)))
            end
        end
    end
end

-- Taste der Tastaturbelegung → „Umschalt + Maustaste 4“ (ezCores Tastentexte)
function M.KeyTextOf(chord)
    if type(chord) ~= "string" then return "?" end
    local mods, number = {}, nil
    for part in chord:gmatch("[^%-]+") do
        local n = tonumber(part:match("^BUTTON(%d+)$"))
        if n then number = n else mods[#mods + 1] = part end
    end
    if not number then return chord end
    local buttons = { "LeftButton", "RightButton", "MiddleButton" }
    local button = buttons[number] or ("Button" .. number)
    return ns.Templates.KeyText(button, table.concat(mods, "-"))
end

-- Jetzt anwenden (außerhalb des Kampfes). → true | true, "same" | false, Grund ("combat", "missing", …)
function M.ApplyNow()
    if Core.InCombat() then return M.Sync() end
    waiting = false
    local list, states = M.Desired()
    TellConflicts(states)
    local sig = Signature(list)
    if sig == appliedSig then return true, "same" end
    if #list == 0 and not header then
        applied, appliedList, appliedSig = {}, {}, sig
        return true
    end
    local h = Header()
    if not h then return false, "missing" end
    -- erst alle Knöpfe (scheitert einer, bleibt am Halter alles beim Alten), dann Aktionen und Attribute
    local secure, made = Core.SecureButton, {}
    for i = 1, #list do
        local name = M.BUTTON .. i
        local button, reason = nil, "missing"
        if type(secure) == "function" then
            button, reason = secure(name, { owner = ADDON, parent = h, clicks = M.CLICKS, useOnKeyDown = "cvar" })
        end
        if not button then
            Core.Error(ADDON, tostring(reason), "Mouseover " .. name)
            return false, reason
        end
        made[i] = button
    end
    for i, plan in ipairs(list) do
        plan.button = M.BUTTON .. i
        made[i]:SetAction(plan.action)
        h:SetAttribute("ezheal-key" .. i, plan.key)
        h:SetAttribute("ezheal-button" .. i, plan.button)
        h:SetAttribute("ezheal-kind" .. i, plan.kind)
    end
    local buttons = Core.SecureButtons
    for i = #list + 1, slotsUsed do
        local button = buttons and buttons.Get and buttons.Get(M.BUTTON .. i)
        if button then button:SetAction(nil) end
        h:SetAttribute("ezheal-key" .. i, nil)
        h:SetAttribute("ezheal-button" .. i, nil)
        h:SetAttribute("ezheal-kind" .. i, nil)
    end
    slotsUsed = math.max(slotsUsed, #list)
    h:SetAttribute("ezheal-count", #list)
    local wantDriver = #list > 0
    if wantDriver and not driverOn then
        driverOn = Safe("Treiber", rawget(_G, "RegisterStateDriver"), h, M.STATE, M.DRIVER)
    elseif not wantDriver and driverOn then
        driverOn = not Safe("Treiber", rawget(_G, "UnregisterStateDriver"), h, M.STATE)
    end
    Safe("Tasten", rawget(_G, "SecureHandlerExecute"), h, M.EXECUTE_BODY)
    if #list == 0 then Safe("Tasten", rawget(_G, "ClearOverrideBindings"), h) end
    applied, appliedList = {}, list
    for _, plan in ipairs(list) do applied[plan.key] = plan end
    -- Die Kennung gilt erst, wenn der Treiber steht wie gewünscht (angemeldet bzw. bei leerer Liste abgemeldet) – sonst
    -- endete jeder spätere Abgleich mit derselben Liste bei „same“, und der Treiber käme bis /reload nicht (Review vom
    -- 05.12.2026). So versucht es der nächste Abgleich erneut; der Haken zeigt bis dahin „gestört“.
    if driverOn ~= wantDriver then
        appliedSig = nil
        return false, "driver"
    end
    appliedSig = sig
    return true
end

function M.DriverOn() return driverOn end

-- Abgleich anstoßen: sofort oder nach dem Kampf. → wie M.ApplyNow | false, "combat"
function M.Sync()
    if Core.InCombat() then
        waiting = true
        ns.AfterCombat(function()
            ns.Try("Mouseover", M.ApplyNow)
            ns.Try("Mouseover", M.RefreshRows)
        end, M.WAIT)
        return false, "combat"
    end
    return M.ApplyNow()
end

function M.Waiting() return waiting end
function M.Applied() return appliedList end

-- Zauberbuch neu gelesen (SPELLS_KNOWN_CHANGED, auch im Kampf häufig): nur mit gemerkten Haken abgleichen, und im Kampf
-- nur, wenn sich die gewünschte Liste wirklich geändert hat (sonst stünde nach jedem Kampf „wartet auf das Kampfende“).
-- → wie M.Sync | false, "none" (keine Haken) | true, "same"
function M.SpellsChanged()
    local store = Store(false)
    if type(store) ~= "table" or next(store) == nil then return false, "none" end
    if Core.InCombat() and Signature((M.Desired())) == appliedSig then return true, "same" end
    return M.Sync()
end

---------------------------------------------------------------------------
-- Haken setzen und lösen
---------------------------------------------------------------------------

function M.Changed()
    M.Sync()
    M.RefreshRows()
end

-- Haken an (mit Rückfrage, wenn die Taste schon eine Belegung hat) oder aus.
-- → true | false, "asked" (Rückfrage offen) | false, Grund ("invalid", "kind", "blocked", "off", "other", "store")
function M.SetMark(entry, on, force)
    if type(entry) ~= "table" or not entry.button then return false, "invalid" end
    if not M.KINDS[entry.kind] then return false, "kind" end
    if not ns.Enabled("mouseoverRows") then return false, "off" end
    if ns.ClickCaster() then return false, "other" end
    local chord = M.Chord(entry.button, entry.modifiers)
    if not chord then return false, "invalid" end
    if M.BLOCKED[chord] then return false, "blocked" end
    local store = Store(true)
    if not store then return false, "store" end
    if not on then
        store[chord] = nil
        M.Changed()
        return true
    end
    local mark = { kind = entry.kind, id = entry.id, name = M.ActionName(entry) }
    local text, action, base = M.Conflict(chord)
    if action and not force then
        Core.Confirm(M.AskText(entry, chord, text, base), function()
            mark.accepted = action
            store[chord] = mark
            M.Changed()
        end)
        return false, "asked"
    end
    mark.accepted = action
    store[chord] = mark
    M.Changed()
    return true
end

-- Text der Rückfrage: Taste, was dort liegt, was der Haken ändert
function M.AskText(entry, chord, text, base)
    local key = ns.Templates.KeyText(entry.button, entry.modifiers)
    local what = base and L.MO_CONFLICT_BASE:format(key, M.KeyTextOf(base), tostring(text))
        or L.MO_CONFLICT:format(key, tostring(text))
    return L.MO_ASK:format(key, what, ns.Templates.Describe(entry), tostring(text))
end

---------------------------------------------------------------------------
-- Haken an Blizzards Zeilen
---------------------------------------------------------------------------

-- Zustand der Zeile: "none" (kein Haken), "other", "blocked", "off", "conflict", "unknown", "on", "error" (angewandt,
-- aber Blizzards Zustandstreiber nicht angemeldet), "combat", "unsaved"
function M.RowState(entry)
    if not ns.Enabled("mouseoverRows") or not CB() then return "none" end
    if type(entry) ~= "table" or not M.KINDS[entry.kind] or not entry.button then return "none" end
    local chord = M.Chord(entry.button, entry.modifiers)
    if not chord then return "none" end
    if ns.ClickCaster() then return "other" end
    if M.BLOCKED[chord] then return "blocked" end
    local mark = M.MarkOf(entry, chord)
    if not mark then return "off" end
    local state = M.Plan(entry, chord, mark)
    if state ~= "on" then return state end
    local plan = applied[chord]
    if plan and plan.entry and M.Matches({ kind = plan.entry.kind, id = plan.entry.id, name = M.ActionName(plan.entry) }, entry) then
        return driverOn and "on" or "error"
    end
    if waiting or Core.InCombat() then return "combat" end
    return "unsaved"
end

local CHECKED = { on = true, combat = true, unsaved = true, unknown = true, error = true }

-- Blizzards Selbstwirk-Taste (Prüfung aller Module vom 05.12.2026): ab Werk Alt (Forever-Quelle Bindings_Camelot.xml,
-- ModifiedClick SELFCAST), einstellbar unter Kampf. Am Rahmen wirkt ein Klick damit auf dich statt auf das Mitglied –
-- die Klick-Legende färbt solche Zeilen rot, die Vorlagen sperren die Taste (ns.Templates.Conflicts). Der Haken nennt
-- sie nur (Tooltip, Beschriftung gelb) und sperrt die Taste in der Welt nicht: Ob die Selbstwirk-Taste ein ausdrückliches
-- [@mouseover] im Makrotext überstimmt, sagt Blizzards Quelle nicht (SELFCAST wertet nur SecureButton_GetModifiedUnit
-- mit checkselfcast aus) – das klärt der Spieltest. Taste und Text kommen aus dem Client (ns.Templates.SelfCastKey).
-- Liegt die Zeile auf der Selbstwirk-Taste? → Selbstwirk-Taste ("ALT" …) | nil
function M.HitsSelfCast(entry)
    local T = ns.Templates
    if type(entry) ~= "table" or entry.kind == "interaction" or not (T and type(T.HitsSelfCast) == "function") then return nil end
    return T.HitsSelfCast(entry.modifiers or 0)
end

-- Umschalttasten, die nicht auf Blizzards Selbstwirk-Taste liegen, als Text („Umschalt oder Strg“), und die
-- Selbstwirk-Taste selbst (nil: keine). Reihenfolge und Namen aus ezCore (Core.ClickBindings.KEYS, Tastentexte).
function M.FreeModifiers()
    local T = ns.Templates
    local selfKey = T.SelfCastKey()
    local cb = Core.ClickBindings
    local all = type(cb) == "table" and type(cb.KEYS) == "table" and cb.KEYS.modifiers or { "SHIFT", "CTRL", "ALT" }
    local free = {}
    for _, name in ipairs(all) do
        if not (selfKey and T.HitsSelfCast(name, selfKey)) then free[#free + 1] = T.ModifierText(name) end
    end
    if #free == 0 then return nil, selfKey end
    if #free == 1 then return free[1], selfKey end
    return table.concat(free, ", ", 1, #free - 1) .. " " .. L.MO_OR .. " " .. free[#free], selfKey
end

-- Text für blanken Links- bzw. Rechtsklick: welche Umschalttasten in Frage kommen (ohne die Selbstwirk-Taste)
function M.BlockedText()
    local free, selfKey = M.FreeModifiers()
    local text = L.MO_STATE_blocked:format(free or ns.Templates.ModifierText("SHIFT"))
    if selfKey then text = text .. " " .. L.MO_BLOCKED_SELF:format(ns.Templates.SelfCastText(selfKey)) end
    return text
end

-- Tooltip des Hakens: was er tut, worauf er wirkt, Selbstwirk-Taste, Zustand, Belegung auf der Taste
function M.TipText(entry)
    local state = M.RowState(entry)
    local T = ns.Templates
    local key = T.KeyText(entry.button, entry.modifiers)
    local lines = { L.MO_TIP:format(key, T.Describe(entry)) }
    if state == "blocked" then
        lines[#lines + 1] = M.BlockedText()
        return table.concat(lines, "\n\n")
    end
    if state == "other" then
        lines[#lines + 1] = L.MO_STATE_other:format(tostring(ns.ClickCaster()))
        return table.concat(lines, "\n\n")
    end
    lines[#lines + 1] = entry.kind == "macro" and L.MO_KIND_macro or L["MO_KIND_" .. M.TargetKind(entry)]
    local selfKey = M.HitsSelfCast(entry)
    if selfKey then
        local selfText = T.SelfCastText(selfKey)
        lines[#lines + 1] = L.MO_SELFCAST:format(selfText, selfText)
    end
    local chord = M.Chord(entry.button, entry.modifiers)
    local text, _, base = M.Conflict(chord)
    if text then
        lines[#lines + 1] = base and L.MO_CONFLICT_BASE:format(key, M.KeyTextOf(base), tostring(text))
            or L.MO_CONFLICT:format(key, tostring(text))
    end
    lines[#lines + 1] = L["MO_STATE_" .. state] or state
    return table.concat(lines, "\n\n")
end

local function OnBoxClick(box)
    local entry = boxEntry[box]
    ns.Try("Mouseover", M.SetMark, entry, box:GetChecked() and true or false)
    M.RefreshRows()
end

local function OnBoxEnter(box)
    local entry = boxEntry[box]
    if not entry then return end
    Core.ShowTip(box, L.MO_TITLE, M.TipText(entry))
end

local function NewBox(row)
    local box = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    box:SetSize(M.BOX_SIZE, M.BOX_SIZE)
    box:SetPoint("RIGHT", row, "RIGHT", M.BOX_X, M.BOX_Y)
    local label = box:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("RIGHT", box, "LEFT", -1, 0)
    label:SetText(L.MO_LABEL)
    box.ezLabel = label
    -- Die Beschriftung gehört zum Haken: Ein Klick auf Blizzards Zeile selbst legt sie auf die geklickte Maustaste
    -- (Blizzard_ClickBindingUI.lua, LineInitializer) – darum fängt der Haken auch Klicks auf seinen Text ab
    local width = tonumber(label:GetStringWidth()) or 0
    box:SetHitRectInsets(-(math.ceil(width) + 2), 0, 0, 0)
    box:SetScript("OnClick", OnBoxClick)
    -- ausgegraut (blanker Links-/Rechtsklick, fremdes Addon) erklärt der Tooltip, warum
    box:SetMotionScriptsWhileDisabled(true)
    box:SetScript("OnEnter", OnBoxEnter)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return box
end

-- Haken an Blizzards Zeile zeigen bzw. verbergen (nach Blizzards Init, nur gelesen) → Haken | nil
function M.Decorate(row, elementData)
    if type(row) ~= "table" then return nil end
    local entry = M.FromElement(elementData)
    local state = entry and M.RowState(entry) or "none"
    local box = boxes[row]
    if state == "none" then
        if box then
            boxEntry[box] = nil
            box:Hide()
        end
        return nil
    end
    if not box then
        box = NewBox(row)
        boxes[row] = box
    end
    boxEntry[box] = entry
    box:SetChecked(CHECKED[state] == true)
    box:SetEnabled(state ~= "blocked" and state ~= "other")
    local role = "highlight"
    if state == "blocked" or state == "other" then role = "disabled"
    elseif state == "conflict" or state == "unknown" or state == "error" or M.HitsSelfCast(entry) then role = "warn" end
    Core.Style.SetTextColor(box.ezLabel, role)
    box:Show()
    return box
end

-- Elementdaten einer Zeile (Blizzards ScrollBox-Zeile, nur gelesen)
local function ElementOf(row)
    if type(row) ~= "table" or type(row.GetElementData) ~= "function" then return nil end
    local ok, data = pcall(row.GetElementData, row)
    return ok and data or nil
end

-- Alle sichtbaren Zeilen von Blizzards Fenster neu zeichnen
function M.RefreshRows()
    local frame = rawget(_G, "ClickBindingFrame")
    local box = Core.Peek(frame, "ScrollBox")
    if type(box) ~= "table" or type(box.ForEachFrame) ~= "function" then return false end
    -- Blizzards ScrollBox ohne Ansicht (Liste noch nie gezeigt) wirft in ForEachFrame
    local ok = pcall(box.ForEachFrame, box, function(row) ns.Try("Mouseover", M.Decorate, row, ElementOf(row)) end)
    return ok
end

-- Hinweis im Tooltip von Blizzards Kästchen „Mouseover-Zauber“ und Auswahlfeld „Mouseover-Taste“ (nur angehängt)
function M.AddBlizzardHint()
    if not M.Active() or type(GameTooltip) ~= "table" then return false end
    Core.TipLine(GameTooltip, L.MO_BLIZZ_HINT, "hint", true)
    GameTooltip:Show()
    return true
end

-- An Blizzards Zeilen und Fenster einhängen (nur hooksecurefunc/HookScript). → true, wenn die Zeilen eingehängt sind
function M.Hook()
    if not rowsHooked then
        local mixin = rawget(_G, "ClickBindingLineMixin")
        if type(mixin) == "table" and type(mixin.Init) == "function" and hooksecurefunc then
            hooksecurefunc(mixin, "Init", function(row, elementData) ns.Try("Mouseover", M.Decorate, row, elementData) end)
            rowsHooked = true
        end
    end
    local frame = rawget(_G, "ClickBindingFrame")
    if not windowHooked and type(frame) == "table" and type(frame.HookScript) == "function" then
        windowHooked = true
        frame:HookScript("OnShow", function() ns.Try("Mouseover", M.RefreshRows) end)
        -- „Speichern“ schließt das Fenster: gleich und kurz danach abgleichen (das Gespeicherte ist womöglich erst dann
        -- zu lesen; MenuClick.lua macht es ebenso)
        frame:HookScript("OnHide", function()
            ns.Try("Mouseover", M.Sync)
            C_Timer.After(M.WINDOW_DELAY, function() ns.Try("Mouseover", M.Sync) end)
        end)
        for _, key in ipairs({ "EnableMouseoverCastCheckbox", "MouseoverCastKeyDropdown" }) do
            local control = Core.Peek(frame, key)
            if type(control) == "table" and type(control.HookScript) == "function" then
                control:HookScript("OnEnter", function() ns.Try("Mouseover", M.AddBlizzardHint) end)
            end
        end
    end
    return rowsHooked
end

---------------------------------------------------------------------------
-- Status und Spielprüfung
---------------------------------------------------------------------------

-- Zeile für /ezheal status
function M.StatusLine()
    if not ns.Enabled("mouseoverRows") then return L.STATUS_MO:format(L.OFF) end
    local other = ns.ClickCaster()
    if other then return L.STATUS_MO_OTHER:format(other) end
    local parts = {}
    for _, plan in ipairs(appliedList) do
        parts[#parts + 1] = ns.Templates.KeyText(plan.entry.button, plan.entry.modifiers) .. ": " .. ns.Templates.Describe(plan.entry)
    end
    local _, states = M.Desired()
    local resting = 0
    for _, state in pairs(states) do
        if state ~= "on" then resting = resting + 1 end
    end
    local text = #parts > 0 and table.concat(parts, ", ") or L.MO_NONE
    if resting > 0 then text = text .. " " .. L.STATUS_MO_RESTING:format(resting) end
    if waiting then text = text .. " " .. L.STATUS_MO_COMBAT end
    return L.STATUS_MO:format(text)
end

-- Prüfschritt /ez debug pruefe mouseover: Schalter, Halter, Treiber, je Haken Zustand und Übersteuerung (nur deutsch)
function M.Check(out)
    out("Schalter mouseoverRows", ns.Enabled("mouseoverRows"))
    out("Anderes Addon für Klick-Zauber", ns.ClickCaster() or "keins")
    out("Blizzards Mouseover-Zauber (nur Aktionsleisten)", Core.Plain(Core.CVar and Core.CVar("enableMouseoverCast")))
    out("Halter " .. M.HEADER, header ~= nil)
    out("Zustandstreiber angemeldet", driverOn)
    local parse = rawget(_G, "SecureCmdOptionParse")
    if type(parse) == "function" then
        local ok, state = pcall(parse, M.DRIVER)
        out("Unter der Maus gerade", ok and state or "Fehler")
    end
    if header then out("state-" .. M.STATE, header:GetAttribute("state-" .. M.STATE)) end
    local store = Store(false) or {}
    local marks = 0
    for _ in pairs(store) do marks = marks + 1 end
    out("Haken gemerkt (Charakter)", marks)
    local list, states = M.Desired()
    for chord, state in pairs(states) do out("Haken " .. chord, state) end
    out("Tasten in der Welt", #list)
    local binding = rawget(_G, "GetBindingAction")
    for _, plan in ipairs(appliedList) do
        out(plan.key .. " (" .. plan.kind .. ")", plan.action.macrotext or plan.action.macro)
        if type(binding) == "function" then
            local ok, action = pcall(binding, plan.key, true)
            out(plan.key .. " jetzt", ok and action or "Fehler")
        end
    end
    out("Wartet auf Kampfende", waiting)
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("mouseover", {
        owner = ADDON, combat = true,
        title = "ezHeal: Haken „Mouseover“ je Klick-Belegung – Halter, Zustandstreiber, Übersteuerungen in der Welt",
        run = function(out) M.Check(out) end,
    })
end

ns.AddStatusLine(function() return M.StatusLine() end)

---------------------------------------------------------------------------
-- Anlässe
---------------------------------------------------------------------------

ns.OnReady(function()
    ns.WhenAddOnLoaded("Blizzard_ClickBindingUI", function() ns.Try("Mouseover", M.Hook) end)
    ns.Try("Mouseover", M.Sync)
    C_Timer.After(M.DELAY, function() ns.Try("Mouseover", M.Sync) end)
    local cb = Core.ClickBindings
    -- nach jedem Schreiben über ezCore (Vorlage, Profil, „Zurück“, Ränge)
    if type(cb) == "table" and type(cb.OnChange) == "function" then
        cb.OnChange(function(ok)
            if ok then C_Timer.After(0, function() ns.Try("Mouseover", M.Sync) end) end
        end)
    end
    -- Neuer Rang gelernt (ezCores Nachricht nach dem Neulesen des Zauberbuchs): Ein Haken auf einem jetzt niedrigeren Rang
    -- bekommt „Name(Rang n)“ in den Makrotext (CastText)
    if type(Core.Listen) == "function" then
        Core.Listen("SPELLS_KNOWN_CHANGED", function() ns.Try("Mouseover", M.SpellsChanged) end, ADDON)
    end
    -- je Talentgruppe eine eigene Belegung
    local function Later() C_Timer.After(M.AFTER_SPEC, function() ns.Try("Mouseover", M.Changed) end) end
    ns.OnUnit("PLAYER_SPECIALIZATION_CHANGED", "player", Later)
    ns.On("ACTIVE_TALENT_GROUP_CHANGED", Later)
    -- Tastaturbelegung geändert (Blizzards Einstellungen zu): Konflikte neu ansehen
    local panel = rawget(_G, "SettingsPanel")
    if type(panel) == "table" and type(panel.HookScript) == "function" then
        panel:HookScript("OnHide", function() ns.Try("Mouseover", M.Changed) end)
    end
end)

ns.OnSettingChanged(function(key)
    if key == "mouseoverRows" then M.Changed() end
end)
