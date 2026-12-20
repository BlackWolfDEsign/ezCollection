local ADDON, ns = ...
local Core = ezCore
local L = Core.L

--[[
    Sammelstelle der von der ezCollection umgestellten Spiel-Optionen (Paket „ezCore Bedienung“ vom 19.12.2026, Prüfung
    G6.4 bis G6.6; Antwort des Nutzers vom 19.12.2026: „Ja, alter Wert je Eintrag (Empfohlen)“).

    Einige Schalter der ezCollection stellen ohne Klick eine Einstellung des Spiels um (alle ab Werk aus). Jedes Modul
    merkt sich den alten Wert selbst und stellt ihn über seinen Schalter zurück – eine Übersicht gab es nicht. Hier
    steht EIN Verzeichnis (SSOT): je Eintrag die Einstellung(en) des Spiels, das Modul, ein lesbarer Name deutsch und
    englisch, die Abfrage „ist umgestellt?“ und der Rückweg „zurückholen“. Zurückgeholt wird immer über den Schalter
    des Moduls – der alte Wert des Spielers, nie Blizzards Standard; „alles auf Blizzards Standard“ gibt es nicht.
    Einstellungen, die nur ein Klick auf ein Kästchen der ezCollection setzt (Komfort-Schalter, Lautstärke), stehen
    nicht hier: Das Kästchen zeigt den Wert des Spiels selbst.

      Core.GameOptions.Add(id, def)   → true | false. id eindeutig, "<Modul>.<Thema>". Ein zweiter Aufruf ergänzt den
                                        Eintrag (so liefert ein Modul Abfrage und Rückweg zu einem Eintrag des
                                        Verzeichnisses unten). def:
            owner    = Modulname ("ezHeal"; "ezCore" erscheint als „ezCollection“)
            text     = Schlüssel in ezCores Texten (GAMEOPT_<thema>) oder label = fertiger Name
            cvars    = { [Name der Einstellung des Spiels] = Wert, den die ezCollection setzt }
            switch   = Schlüssel des Schalters im Modul (OPT_<switch> in dessen Texten nennt der Tooltip)
            changed  = fn() → true, solange das Modul umgestellt hat und es etwas zurückzuholen gibt
            restore  = fn() → false, wenn es nicht ging; stellt über den Schalter des Moduls zurück
            note     = Zusatz im Tooltip (Text) oder noteText = Schlüssel in ezCores Texten
        Ohne changed/restore gilt die Kurzform über switch und cvars: umgestellt, solange der Schalter des geladenen
        Moduls an ist und das Spiel auf den Werten der ezCollection steht; zurückholen stellt den Schalter aus
        (mns.SetSetting – der Rückweg des Moduls läuft). Ohne beides ist ein Eintrag nie umgestellt.
      Core.GameOptions.Remove(id), Entry(id) → def, List() → Liste in der Reihenfolge der Anmeldung (def.id)
      Core.GameOptions.Label(id) → „<Name> (<Modul>)“, Tip(id) → Text des Tooltips
      Core.GameOptions.IsChanged(id) → true | false (Fehler und gesperrte Werte: false; Fehler in der Liste des Moduls)
      Core.GameOptions.Changed() → Liste der umgestellten, AnyChanged() → true | false
      Core.GameOptions.Restore(id) → true | false, "unknown" | "combat" | "same" | "failed" | "kept" – nie im Kampf.
                                        Erfolg heißt: Das Spiel steht nicht mehr auf dem Wert der ezCollection. Bei der
                                        Kurzform wird das an den Einstellungen des Spiels nachgemessen (der Schalter
                                        allein genügt nicht): Stehen sie danach noch alle auf den Werten der
                                        ezCollection – ein fremdes Addon hält sie, der Spieler hatte sie schon vorher
                                        so, oder das Spiel lehnte ab –, ist der Schalter aus, aber nichts zurückgeholt
                                        → false, "kept". Module mit eigenem restore geben false zurück, wenn ihr
                                        gemerkter Wert nicht zurückging.
      Core.GameOptions.Click(id) → wie Restore, mit Meldung im Chat (der Knopf „Zurückholen“)
      Core.GameOptions.AddSection(page) → Zahl der Zeilen: Überschrift und je Eintrag ein Knopf „Zurückholen“, alles
                                        nur zu sehen, solange etwas umgestellt ist (ezCores Zeilen mit Bedingung,
                                        Kern/SettingsRows.lua – Leitlinie 5, Ausnahme 6), im Kampf grau mit Grund.
                                        Die Seite „ezCollection“ ruft das unter „Allgemein“ (Collection.lua); Einträge,
                                        die erst danach dazukommen, bekommen keine Zeile – neue Stellen gehören ins
                                        Verzeichnis unten.
]]
local GO = {}
Core.GameOptions = GO

local entries, order = {}, {}

function GO.Add(id, def)
    if type(id) ~= "string" or id == "" or type(def) ~= "table" then return false end
    local entry = entries[id]
    if not entry then
        entry = { id = id }
        entries[id] = entry
        order[#order + 1] = entry
    end
    for key, value in pairs(def) do
        if key ~= "id" then entry[key] = value end
    end
    return true
end

function GO.Remove(id)
    local entry = entries[id]
    if not entry then return false end
    entries[id] = nil
    for i = #order, 1, -1 do
        if order[i] == entry then table.remove(order, i) end
    end
    return true
end

function GO.Entry(id) return entries[id] end

function GO.List()
    local list = {}
    for i, entry in ipairs(order) do list[i] = entry end
    return list
end

local function OwnerName(entry)
    local owner = entry.owner
    if type(owner) ~= "string" or owner == "" then return nil end
    if owner == Core.name then return Core.TITLE end
    return owner
end

local function ModuleNS(entry)
    local mod = type(entry.owner) == "string" and Core.Module and Core.Module(entry.owner)
    local mns = type(mod) == "table" and mod.ns
    return type(mns) == "table" and mns or nil
end

function GO.Label(id)
    local entry = entries[id]
    if not entry then return nil end
    local name = type(entry.text) == "string" and L[entry.text] or entry.label
    if type(name) ~= "string" or name == "" then name = id end
    local owner = OwnerName(entry)
    return owner and (name .. " (" .. owner .. ")") or name
end

-- Name des Schalters, über den zurückgeholt wird (aus den Texten des Moduls; ezCores eigene über switchText)
local function SwitchName(entry)
    if type(entry.switchText) == "string" then return L[entry.switchText] end
    if type(entry.switch) ~= "string" then return nil end
    local mns = ModuleNS(entry)
    local texts = mns and mns.L
    local name = type(texts) == "table" and texts["OPT_" .. entry.switch]
    return type(name) == "string" and name ~= "" and name or nil
end

function GO.Tip(id)
    local entry = entries[id]
    if not entry then return nil end
    local parts = { L.GAMEOPT_TIP }
    local switch = SwitchName(entry)
    if switch then parts[#parts + 1] = L.GAMEOPT_TIP_SWITCH:format(switch, OwnerName(entry) or Core.TITLE) end
    local note = type(entry.noteText) == "string" and L[entry.noteText] or entry.note
    if type(note) == "string" and note ~= "" then parts[#parts + 1] = note end
    return table.concat(parts, "\n\n")
end

-- Steht das Spiel auf den Werten der ezCollection? Eine Einstellung, die der Client nicht kennt (nil – etwa
-- raidGraphicsOutlineMode, die ezQuest als freiwillig führt), zählt nicht mit; mindestens eine muss es geben. Gesperrt
-- (Leitlinie 6): nein, ohne Vergleich.
local function OnOurValues(entry)
    if type(entry.cvars) ~= "table" then return false end
    local known = 0
    for name, want in pairs(entry.cvars) do
        local now = Core.CVar(name)
        if Core.IsSecret(now) then return false end
        if now ~= nil then
            if tostring(now) ~= tostring(want) then return false end
            known = known + 1
        end
    end
    return known > 0
end

-- Kurzform: Schalter des Moduls an und das Spiel steht auf den Werten der ezCollection (gesperrt oder unbekannt: nein)
local function SwitchChanged(entry)
    local mns = ModuleNS(entry)
    if not (mns and type(mns.S) == "table" and mns.S[entry.switch] == true) then return false end
    return OnOurValues(entry)
end

function GO.IsChanged(id)
    local entry = entries[id]
    if not entry then return false end
    local ok, result
    if type(entry.changed) == "function" then
        ok, result = pcall(entry.changed)
    elseif type(entry.switch) == "string" then
        ok, result = pcall(SwitchChanged, entry)
    else
        return false
    end
    if not ok then
        Core.Error(entry.owner or ADDON, result, "GameOptions " .. id)
        return false
    end
    if Core.IsSecret(result) then return false end
    return result == true
end

function GO.Changed()
    local list = {}
    for _, entry in ipairs(order) do
        if GO.IsChanged(entry.id) then list[#list + 1] = entry end
    end
    return list
end

function GO.AnyChanged()
    for _, entry in ipairs(order) do
        if GO.IsChanged(entry.id) then return true end
    end
    return false
end

local function SwitchRestore(entry)
    local mns = ModuleNS(entry)
    if not (mns and type(mns.SetSetting) == "function") then return false end
    mns.SetSetting(entry.switch, false)
    return true
end

-- Nur außerhalb des Kampfes (Leitlinie 5): die Rückwege setzen Einstellungen des Spiels.
function GO.Restore(id)
    local entry = entries[id]
    if not entry then return false, "unknown" end
    if Core.InCombat() then return false, "combat" end
    if not GO.IsChanged(id) then return false, "same" end
    local ok, result
    if type(entry.restore) == "function" then
        ok, result = pcall(entry.restore)
    else
        ok, result = pcall(SwitchRestore, entry)
    end
    if not ok then
        Core.Error(entry.owner or ADDON, result, "GameOptions " .. id)
        return false, "failed"
    end
    local done = not (not Core.IsSecret(result) and result == false) and not GO.IsChanged(id)
    -- Kurzform: „Schalter aus“ allein heißt nicht „zurückgeholt“ – an den Einstellungen des Spiels nachmessen
    local kept = done and type(entry.changed) ~= "function" and OnOurValues(entry)
    if Core.SettingsRows and Core.SettingsRows.Refresh then pcall(Core.SettingsRows.Refresh, true) end
    if not done then return false, "failed" end
    if kept then return false, "kept" end
    return true
end

local function PlainName(entry)
    local name = type(entry.text) == "string" and L[entry.text] or entry.label
    return type(name) == "string" and name ~= "" and name or entry.id
end

function GO.Click(id)
    local entry = entries[id]
    if not entry then return false, "unknown" end
    local ok, why = GO.Restore(id)
    if ok then
        Core.Print(Core.name, L.GAMEOPT_DONE:format(PlainName(entry)))
    elseif why == "combat" then
        Core.CombatNotice(nil, L.CVAR_WHAT)
    elseif why == "failed" then
        Core.Print(Core.name, L.GAMEOPT_FAILED:format(PlainName(entry)))
    elseif why == "kept" then
        Core.Print(Core.name, L.GAMEOPT_KEPT:format(PlainName(entry)))
    end
    return ok, why
end

function GO.AddSection(page)
    if type(page) ~= "table" or type(page.Header) ~= "function" or type(page.Button) ~= "function" then return 0 end
    -- Der Block steht oben auf der Seite, über den Schaltern, die ihn erscheinen lassen: in die offene Seite erst beim
    -- nächsten Öffnen einreihen (Rows.Late), sonst rutschte die Liste beim Klick unter dem Mauszeiger weg.
    local Rows = Core.SettingsRows
    local function Late(row) if row and Rows and Rows.Late then Rows.Late(row) end end
    Late(page:Header(L.GAMEOPT_HEADER, L.GAMEOPT_HEADER_TIP, { shown = GO.AnyChanged }))
    local n = 0
    for _, entry in ipairs(GO.List()) do
        local id = entry.id
        local row = page:Button(GO.Label(id), L.GAMEOPT_BUTTON, function() GO.Click(id) end,
            function() return GO.Tip(id) end,
            { protected = true, combatWhat = L.CVAR_WHAT, shown = function() return GO.IsChanged(id) end })
        Late(row)
        if row then n = n + 1 end
    end
    return n
end

---------------------------------------------------------------------------
-- Verzeichnis: jede Stelle, an der ein Schalter der ezCollection ohne Klick eine Einstellung des Spiels umstellt
-- (Prüfung G6.4 vom 19.12.2026). Abfrage und Rückweg meldet das Modul selbst an (GO.Add mit derselben Kennung); bis
-- dahin gilt die Kurzform über switch und cvars.
---------------------------------------------------------------------------
-- ezHeal: „Selbstwirken ab Werk aus“ stellt „Automatisch“ aus (ezHeal/Core.lua meldet Abfrage und Rückweg an)
GO.Add("ezHeal.autoSelfCast", { owner = "ezHeal", text = "GAMEOPT_autoSelfCast", switch = "noAutoSelfCast",
    cvars = { autoSelfCast = "0" } })
-- ezCombat: schaltet Blizzards Schlagtimer einmal ein (Einmal-Weg, Merker swingTimer0512); Abfrage und Rückweg meldet
-- ezCombat/Swing.lua an
GO.Add("ezCombat.showSwingTimer", { owner = "ezCombat", text = "GAMEOPT_showSwingTimer", cvars = { showSwingTimer = "1" } })
-- ezMail: „Handel am Briefkasten blockieren“, nur solange der Briefkasten offen ist
GO.Add("ezMail.blockTrades", { owner = "ezMail", text = "GAMEOPT_blockTrades", switch = "blockTrades",
    cvars = { blockTrades = "1" }, noteText = "GAMEOPT_NOTE_blockTrades" })
-- ezQuest: Blizzards Symbole über Quest-Objekten, Kräutern und Erzen
GO.Add("ezQuest.worldIcons", { owner = "ezQuest", text = "GAMEOPT_worldIcons", switch = "worldIcons",
    cvars = { SoftTargetIconGameObject = "1", SoftTargetIconInteract = "1" } })
-- ezQuest: Funkeln statt Umriss (wirkt nach einem Neustart des Spiels)
GO.Add("ezQuest.worldSparkle", { owner = "ezQuest", text = "GAMEOPT_worldSparkle", switch = "worldSparkle",
    cvars = { outlineModeShowLootEffectWhenDisabled = "1", graphicsOutlineMode = "0", raidGraphicsOutlineMode = "0" },
    noteText = "GAMEOPT_NOTE_worldSparkle" })

-- ezCore selbst: „Kamera weiter herauszoomen“ (Bausteine/Comfort.lua). Umgestellt, solange der Schalter an ist und der
-- alte Wert des Spielers gemerkt ist; übernimmt ein fremdes Addon die Kamera, hat ezCore nichts gesetzt.
do
    local Comfort = Core.Comfort
    local function Own() return Core.OwnSettings and Core.OwnSettings("comfort") or nil end
    GO.Add("ezCore.cameraZoom", {
        owner = Core.name, text = "GAMEOPT_cameraZoom", switch = "cameraZoom", switchText = "OPT_cameraZoom",
        cvars = { [Comfort and Comfort.CAMERA_CVAR or "cameraDistanceMaxZoomFactor"] = Comfort and Comfort.CAMERA_MAX or 2.6 },
        changed = function()
            local c = Own()
            if not (c and c.cameraZoom == true and c.cameraZoomOld ~= nil) then return false end
            return not (Core.WhoHandlesInfo and Core.WhoHandlesInfo("cameraZoom"))
        end,
        restore = function()
            local c = Own()
            if not c then return false end
            Core.ApplyOwnSetting("comfort", "cameraZoom", false)
            -- ohne Kästchen (Seite noch nicht gebaut) lief der Rückweg des Schalters nicht mit
            if c.cameraZoomOld ~= nil and Comfort and Comfort.OnCameraToggle then Comfort.OnCameraToggle() end
            return c.cameraZoom ~= true
        end,
    })
end
