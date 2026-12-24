local ADDON, ns = ...
local Core = ezCore
local L = Core.L

--[[
    Diagnose (Ideen aus der Vollprüfung 13.11.2026): zwei Werkzeuge für Fehlermeldungen, beide mit Knopf auf der
    Seite „ezCollection“ → „Erweitert“ (Leitlinie 3) und als Befehl.

    Mitschnitt – /ez debug (Core.Debug)
      Schneidet mit, welche Ereignisse und Nachrichten durch ezCore laufen und wie lange jeder Zuhörer braucht
      (debugprofilestop, Millisekunden). Gemessen wird im Verteiler von Core.lua (Core.SetProbe); ohne laufenden
      Mitschnitt kostet das nichts. Werte der Ereignisse werden nie gemerkt (sie können gesperrt sein) – nur Name,
      Besitzer, Anzahl und Zeit.
        Debug.Start(sekunden) → true | false (läuft schon)     endet von selbst nach Debug.MAX_SECONDS (300)
        Debug.Stop()          → true | false (lief nicht)
        Debug.Toggle()        → "started" | "stopped" (Knopf und Befehl: stoppt und zeigt den Bericht; Knopf
                                „Bericht zeigen“ ruft Debug.Show, ohne neu zu starten)
        Debug.Running()       → läuft?, Sekunden seit dem Start
        Debug.Stats()         → { { kind = "event" | "message" | "fire", name, owner, n, ms, max } … } teuerste zuerst
        Debug.Log()           → die letzten Debug.MAX_LOG Aufrufe { t, kind, name, owner, ms }, älteste zuerst
        Debug.Lines(), Debug.Text()   Bericht zum Kopieren      Debug.Show() → zeigt ihn (Core.TextDialog)
        Debug.AddLine(key, fn, owner) Erweiterungspunkt (Welle 23a, A65): fn() → Text oder Liste von Texten, steht
                                im Bericht gleich nach dem Kopf (und der Zeile „läuft noch“), in der Reihenfolge der
                                Anmeldung; derselbe key ersetzt, fn = nil streicht. Fehler in fn brechen den Bericht
                                nicht ab (Zeile „key: Fehler“). Statt einer Hülle um Debug.Lines.
        Debug.Developer(), Debug.SetDeveloper(an)   Entwicklerschalter (comfort.developer, ab Werk aus; Schalter
                                „Entwicklerwerkzeuge“ unter „Für Fehlerberichte“, /ez debug entwickler): nur mit ihm laufen die
                                Sonderproben der Daten-Probe.

    Selbsttest – /ez test (Core.SelfTest)
      Prüft, ob die Blizzard-Vorlagen, Atlanten und APIs, die ezCore nutzt, in diesem Client da sind
      (Core.SELFTEST). Was einen Rückfall hat, zählt als „fehlt (Rückfall vorhanden)“. Das Ergebnis steht danach
      in der Fehlerliste zum Kopieren (Core.ErrorListText).
        Core.SelfTest()       → { t, checked, ok, missing = { { kind, name, optional } … }, required }
        Core.SelfTestLines()  → Zeilen des letzten Ergebnisses (nil, solange keiner lief)
        Core.RunSelfTest()    → Ergebnis; prüft (im Kampf erst danach), meldet im Chat und zeigt die Fehlerliste
      Nichts wird verändert: Vorlagen über C_XMLUtil.GetTemplateInfo, sonst ein unsichtbarer Probe-Rahmen unter
      einem versteckten Elternrahmen.
]]

---------------------------------------------------------------------------
-- Mitschnitt
---------------------------------------------------------------------------

local Debug = {}
Core.Debug = Debug
Debug.MAX_LOG = 400
Debug.MAX_SECONDS = 300

local running, token, recorded = false, 0, false
local startedAt, stoppedAt = 0, 0
local stats, log, logCount, calls = {}, {}, 0, 0

local Clock = Core.Uptime

-- Der Mitschnitt nimmt nur Zuhörer und gesendete Nachrichten; Try, Throttle und Ticker meldet der Fühler seit dem
-- 16.12.2026 auch (für die Lastmessung, Last.lua) – die lässt er weg.
local RECORDED_KINDS = { event = true, message = true, fire = true }

local function Probe(kind, name, owner, ms)
    if not running or not RECORDED_KINDS[kind] then return end
    name, owner = tostring(name), owner ~= nil and tostring(owner) or ""
    calls = calls + 1
    local key = kind .. "\031" .. name .. "\031" .. owner
    local s = stats[key]
    if not s then
        s = { kind = kind, name = name, owner = owner, n = 0, ms = 0, max = 0 }
        stats[key] = s
    end
    s.n = s.n + 1
    if type(ms) == "number" then
        s.ms = s.ms + ms
        if ms > s.max then s.max = ms end
    end
    logCount = logCount + 1
    log[(logCount - 1) % Debug.MAX_LOG + 1] = { t = Clock() - startedAt, kind = kind, name = name, owner = owner, ms = ms }
end

function Debug.Running()
    return running, running and (Clock() - startedAt) or (stoppedAt - startedAt)
end

function Debug.Start(seconds)
    if running then return false end
    running, token, recorded = true, token + 1, true
    startedAt, stoppedAt = Clock(), 0
    stats, log, logCount, calls = {}, {}, 0, 0
    Core.SetProbe(Probe)
    local mine = token
    local limit = math.min(Core.Num(seconds) or Debug.MAX_SECONDS, Debug.MAX_SECONDS)
    if limit <= 0 then limit = Debug.MAX_SECONDS end
    C_Timer.After(limit, function()
        if running and token == mine then
            Debug.Stop()
            ns.Print(L.DEBUG_AUTOSTOP:format(math.floor(limit + 0.5)))
        end
    end)
    return true
end

function Debug.Stop()
    if not running then return false end
    running = false
    stoppedAt = Clock()
    Core.SetProbe(nil)
    return true
end

function Debug.Stats()
    local list = {}
    for _, s in pairs(stats) do
        list[#list + 1] = { kind = s.kind, name = s.name, owner = s.owner, n = s.n, ms = s.ms, max = s.max }
    end
    table.sort(list, function(a, b)
        if a.ms ~= b.ms then return a.ms > b.ms end
        if a.n ~= b.n then return a.n > b.n end
        if a.name ~= b.name then return a.name < b.name end
        return a.owner < b.owner
    end)
    return list
end

function Debug.Log()
    local list = {}
    local first = math.max(1, logCount - Debug.MAX_LOG + 1)
    for i = first, logCount do
        local entry = log[(i - 1) % Debug.MAX_LOG + 1]
        if entry then list[#list + 1] = entry end
    end
    return list
end

function Debug.Calls() return calls end

-- Gab es in dieser Sitzung schon einen Mitschnitt (laufend oder beendet)? Spieltest 19.11.2026 (Wortlaut des Nutzers:
-- „ezCollection 1.15.0 – Mitschnitt über 0.0 Sekunden, 0 Aufrufe / Nichts mitgeschnitten.“): Der Knopf „Bericht
-- zeigen“ bzw. „/ez debug zeigen“ zeigte vor jedem Start einen leeren Bericht über 0,0 Sekunden – als sei ein
-- Mitschnitt gelaufen und habe nichts gefunden. Ohne Mitschnitt sagen Bericht und Chat jetzt, wie man startet
-- (L.DEBUG_NONE_HEAD, L.DEBUG_NONE_HOW).
function Debug.Recorded() return recorded end

local KIND_TEXT = { event = "DEBUG_KIND_event", message = "DEBUG_KIND_message", fire = "DEBUG_KIND_fire" }

-- Zusatzzeilen der Module (Debug.AddLine): Liste { key, fn, owner } in der Reihenfolge der Anmeldung.
local extraLines = {}

function Debug.AddLine(key, fn, owner)
    if type(key) ~= "string" or key == "" then return false end
    for i, entry in ipairs(extraLines) do
        if entry.key == key then
            if type(fn) == "function" then
                entry.fn, entry.owner = fn, owner
            else
                table.remove(extraLines, i)
            end
            return true
        end
    end
    if type(fn) ~= "function" then return false end
    extraLines[#extraLines + 1] = { key = key, fn = fn, owner = owner }
    return true
end

local function AppendExtra(lines)
    for _, entry in ipairs(extraLines) do
        local ok, out = pcall(entry.fn)
        if not ok then
            lines[#lines + 1] = entry.key .. ": " .. (L.DEBUG_LINE_FAILED or "error")
        elseif type(out) == "string" then
            lines[#lines + 1] = out
        elseif type(out) == "table" then
            for _, text in ipairs(out) do
                if type(text) == "string" then lines[#lines + 1] = text end
            end
        end
    end
end

function Debug.Lines(maxStats, maxLog)
    maxStats, maxLog = maxStats or 40, maxLog or 60
    if not recorded then
        return { L.DEBUG_NONE_HEAD:format(Core.Version and Core.Version(ADDON) or "?"), L.DEBUG_NONE_HOW }
    end
    local _, seconds = Debug.Running()
    local lines = { L.DEBUG_HEAD:format(Core.Version and Core.Version(ADDON) or "?", seconds or 0, calls) }
    if running then lines[#lines + 1] = L.DEBUG_RUNNING end
    AppendExtra(lines)
    local list = Debug.Stats()
    if #list == 0 then
        lines[#lines + 1] = L.DEBUG_EMPTY
        return lines
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = L.DEBUG_STATS_HEAD
    local shown = 0
    for _, s in ipairs(list) do
        if s.kind ~= "fire" then
            shown = shown + 1
            if shown > maxStats then break end
            lines[#lines + 1] = ("%9.2f  %6d  %8.2f  %s  %s  %s"):format(s.ms, s.n, s.max, L[KIND_TEXT[s.kind]] or s.kind, s.name, s.owner)
        end
    end
    local fired = {}
    for _, s in ipairs(list) do
        if s.kind == "fire" then fired[#fired + 1] = s end
    end
    if #fired > 0 then
        table.sort(fired, function(a, b)
            if a.n ~= b.n then return a.n > b.n end
            return a.name < b.name
        end)
        local parts = {}
        for _, s in ipairs(fired) do parts[#parts + 1] = s.name .. " ×" .. s.n end
        lines[#lines + 1] = ""
        lines[#lines + 1] = L.DEBUG_FIRED:format(table.concat(parts, ", "))
    end
    local entries = Debug.Log()
    if #entries > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = L.DEBUG_LOG_HEAD:format(math.min(#entries, maxLog))
        for i = math.max(1, #entries - maxLog + 1), #entries do
            local e = entries[i]
            lines[#lines + 1] = ("%11s  %s  %s  %s%s"):format(Core.Seconds(e.t, 2), L[KIND_TEXT[e.kind]] or e.kind, e.name, e.owner,
                type(e.ms) == "number" and ("  %.2f ms"):format(e.ms) or "")
        end
    end
    return lines
end

function Debug.Text()
    return table.concat(Debug.Lines(), "\n")
end

function Debug.Show()
    if not recorded then ns.Print(L.DEBUG_NONE_HOW) end
    return Core.TextDialog({ anchor = rawget(_G, "SettingsPanel"), title = L.DEBUG_TITLE, hint = L.DEBUG_HINT, text = Debug.Text(), readOnly = true, select = true,
        maxLetters = 0, owner = ADDON })
end

-- Knopf und „/ez debug“: starten bzw. stoppen und den Bericht zeigen.
function Debug.Toggle()
    if running then
        Debug.Stop()
        ns.Print(L.DEBUG_STOPPED:format(calls))
        Debug.Show()
        return "stopped"
    end
    Debug.Start()
    ns.Print(L.DEBUG_STARTED:format(Debug.MAX_SECONDS))
    return "started"
end

---------------------------------------------------------------------------
-- Entwicklerschalter (Gesamtreview 18.11.2026, Entscheidung 1, Funde T1-5/T11-4/T2-7): Werkzeuge mit Nebenwirkung,
-- die nur Entwickler und Helfer brauchen – die Sonderproben der Daten-Probe (X2 bis X8, F7: Komplett-Scan, Wegpunkt,
-- Rezept-Filter, Betrachten, Sammelabfrage, Menge im Warenkauf, Minikarten-Zoom) – wirken nur, solange er an ist
-- (den Testschalter comfort.editModeOpen hat der Nutzer am 22.11.2026 gestrichen). Ab Werk aus; an über den Schalter
-- „Entwicklerwerkzeuge“
-- unter „Für Fehlerberichte“ (Leitlinie 3) oder „/ez debug entwickler“. Die Automatik der Daten-Probe hängt nicht daran.
--   Debug.Developer()        → true | false
--   Debug.SetDeveloper(an)   → neuer Zustand (false, solange ezCoreDB noch nicht geladen ist); setzt über das
--                              Kästchen (Core.ApplyOwnSetting), damit offene Einstellungen und die Zeilen, die an ihm
--                              hängen, sofort nachziehen
-- „Alles sichern/übernehmen“ nimmt den Schalter nicht mit (Core.OwnExportSkip; Gegenprüfung zum Gesamtreview, P6).
---------------------------------------------------------------------------

Core.OwnDefaults("comfort", { developer = false })
Core.OwnExportSkip("comfort", { developer = true })

function Debug.Developer()
    return Core.OwnSetting("comfort", "developer") == true
end

function Debug.SetDeveloper(on)
    local tbl = Core.OwnSettings("comfort")
    if type(tbl) ~= "table" then return false end
    Core.ApplyOwnSetting("comfort", "developer", on == true)
    return tbl.developer == true
end

-- Zeile unter „Für Fehlerberichte“ (Collection.lua): der Entwicklerschalter. Den Testschalter comfort.editModeOpen darunter hat
-- der Nutzer am 22.11.2026 gestrichen („Verschieben“ öffnet immer den eigenen Modus, Mover.lua).
-- → Zeile des Entwicklerschalters (nil ohne Client-Unterstützung)
function Debug.AddDeveloperRows(page)
    if type(page) ~= "table" or type(page.OwnCheckbox) ~= "function" then return nil end
    local _, devRow = page:OwnCheckbox("comfort", "developer")
    return devRow
end

-- „/ez debug entwickler [an|aus]“: ohne Zusatz umschalten; meldet den neuen Zustand
local function DeveloperCommand(more)
    local word = Core.Trim(more or ""):lower()
    local on
    if word == "an" or word == "on" then on = true
    elseif word == "aus" or word == "off" then on = false
    else on = not Debug.Developer() end
    if Core.OwnSettings("comfort") == nil then return false end
    on = Debug.SetDeveloper(on)
    ns.Print(on and L.DEBUG_DEV_ON or L.DEBUG_DEV_OFF)
    return on
end

---------------------------------------------------------------------------
-- Spielprüfungen (Spielbefund des Nutzers vom 03.12.2026, wörtlich „die run befehle sind zu lang“; Entscheidung des
-- Nutzers vom 03.12.2026: „/ez debug pruefe <name> (Empfohlen)“). Statt langer /run-Zeilen in „Im Spiel prüfen“ melden
-- Module kurze, benannte Prüfschritte an: „/ez debug pruefe <name>“ führt einen aus, „/ez debug pruefe“ nennt alle,
-- der Knopf „Spielprüfungen“ unter „Für Fehlerberichte“ öffnet ein Menü (Leitlinie 3). Entwicklerwerkzeug: nur mit dem
-- Entwicklerschalter, Ausgabe nur deutsch (Leitlinie 7, Ausnahme für Diagnose und Probe).
--   Debug.AddCheck(name, def) → true | false
--     name  kurz, klein, ohne Umlaute („anker“, „bankplaetze“); Umlaute im Befehl werden umgeschrieben
--     def   { owner = "ezBuff", title = "…", run = fn(out, zusatz),
--             combat = true    – darf im Kampf laufen (dann nur lesen); sonst nur außerhalb
--             ask = "Text"     – verändert Gespeichertes: erst Rückfrage (Core.Confirm)
--             reload = true }  – danach /reload nötig (die Ausgabe sagt es)
--     out(beschriftung, wert, erwartet) – eine Zeile „beschriftung: wert“, mit erwartet „ – passt“ bzw.
--       „ – erwartet: …“, im Bericht (Kopierfenster, siehe unten; nie im Chat, Regel 18 des Lints); gesperrte Werte heißen „gesperrt“ und werden nie verglichen (Leitlinie 6)
--   Debug.Checks() → Liste { name, owner, title, combat, ask } nach Namen
--   Debug.RunCheck(name, zusatz) → true | false, Grund ("unknown", "dev", "combat", "asked", "error"); zusatz (Text
--   hinter dem Namen im Befehl) geht als zweiter Wert an run(out, zusatz)
--   Debug.ListChecks() – die Liste im Kopierfenster
--   Debug.AddCheckButton(seite) – der Knopf unter „Für Fehlerberichte“ (nur zu sehen mit Entwicklerschalter)
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Berichte im Kopierfenster (Nutzer am 24.12.2026 über den Orchestrator, wörtlich: „es sollte auch für alle debug und
-- entwickler ausgaben einfach das fenster anstatt chat genutzt werden“): EIN Weg für mehrzeilige Diagnose-Ausgaben.
-- Im Chat steht höchstens eine Zeile, der Text liegt im Textfenster (Core.TextDialog) zum Kopieren.
--   Debug.NewReport({ name, title, hint, owner }) → bericht
--     bericht:Add(text)      eine Zeile; auch später noch (verzögerte Antworten): das offene Fenster zieht nach, ein
--                            geschlossenes oder ersetztes geht nicht von selbst auf – dann einmal ein Hinweis im Chat
--     bericht:Show()         Fenster öffnen (im Kampf ohne Tastaturfokus)
--     bericht:Finish(vorher) Fenster und die eine Chatzeile; vorher = Core.TextDialogCurrent() vor dem Lauf: Hat der
--                            Lauf selbst ein Textfenster geöffnet, bleibt es stehen, ebenso ein fremdes, das offen war
--   Debug.Report(name, zeilen, opts) → bericht: fertige Zeilen zeigen; opts.append: solange das Fenster desselben
--                            Berichts offen ist, hängen neue Zeilen an
--   Debug.Capture(name, fn, late) → bericht: was fn über Core.Print meldet, ins Fenster statt in den Chat
--   Debug.ShowReport()       der letzte Bericht noch einmal („/ez debug bericht“, oben im Menü „Spielprüfungen“)
-- Die opts eines solchen Fensters tragen report = true: Andere Werkzeuge dürfen es ersetzen (es geht nichts verloren).
---------------------------------------------------------------------------

local lastReport
local Report = {}
Report.__index = Report

local function CurrentDialog()
    return Core.TextDialogCurrent and Core.TextDialogCurrent() or nil
end

-- Farben und Link-Codes weg (das Eingabefeld kopierte sie mit)
local function ReportLine(text)
    if Core.IsSecret(text) then return "gesperrt" end
    return (Core.StripColors(tostring(text)):gsub("|H.-|h(.-)|h", "%1"))
end

function Debug.NewReport(opts)
    return setmetatable({ name = opts.name, title = opts.title or opts.name, hint = opts.hint, owner = opts.owner or ADDON,
        lines = {} }, Report)
end

function Report:Text()
    return table.concat(self.lines, "\n")
end

function Report:Open()
    return self.dialog ~= nil and CurrentDialog() == self.dialog
end

function Report:Add(text)
    self.lines[#self.lines + 1] = ReportLine(text)
    if not self.finished then return end
    if self:Open() then
        Core.TextDialogFrame():SetText(self:Text())
    elseif not self.noted or lastReport ~= self then
        -- lastReport ~= self: inzwischen war ein anderer Bericht dran – „/ez debug bericht“ zeigt wieder diesen
        self.noted, lastReport = true, self
        ns.Print(L.DEBUG_REPORT_LATE:format(self.name))
    end
end

function Report:Show()
    lastReport, self.finished, self.noted = self, true, nil
    if type(Core.TextDialog) ~= "function" then
        for _, line in ipairs(self.lines) do ns.Print(line) end
        return nil
    end
    local hint = L.DEBUG_REPORT_HINT
    if self.hint then hint = self.hint .. "\n" .. hint end
    self.dialog = { anchor = rawget(_G, "SettingsPanel"), title = self.title, hint = hint, text = self:Text(),
        readOnly = true, select = true, maxLetters = 0, owner = self.owner, noFocus = self.late == true or Core.InCombat() == true, report = true }
    return Core.TextDialog(self.dialog)
end

function Report:Finish(before)
    local now = CurrentDialog()
    local own = now ~= nil and now ~= before
    -- stehen bleibt auch ein fremdes Fenster, das schon offen war (getippter Text, „Stopp“ des Server-Abgleichs);
    -- ersetzt wird nur ein Bericht. Ohne Klick (late) geht im Kampf kein Fenster auf.
    if own or (now ~= nil and not (now.report or now.ezLast)) or (self.late and Core.InCombat()) then
        lastReport, self.finished, self.noted = self, true, true
        ns.Print((own and L.DEBUG_REPORT_OWN or L.DEBUG_REPORT_WAITS):format(self.name))
        return
    end
    self:Show()
    if self.dialog then ns.Print(L.DEBUG_REPORT_CHAT:format(self.name)) end
end

function Debug.Report(name, lines, opts)
    opts = opts or {}
    if opts.append and lastReport and lastReport.name == name and lastReport:Open() then
        lastReport:Add("")
        for _, line in ipairs(lines) do lastReport:Add(line) end
        return lastReport
    end
    local report = Debug.NewReport({ name = name, title = opts.title, hint = opts.hint, owner = opts.owner })
    for _, line in ipairs(lines) do report:Add(line) end
    report.late = opts.late == true
    report:Finish(CurrentDialog())
    return report
end

-- fn läuft, was es über Core.Print meldet, steht danach als Bericht im Fenster (hängt am offenen Bericht gleichen Namens
-- an). late: das Ergebnis kommt nicht direkt auf einen Klick – das Fenster nimmt dann keinen Tastaturfokus und geht im
-- Kampf nicht auf.
function Debug.Capture(name, fn, late)
    local lines = {}
    local sink = Core.PrintTo(function(_, msg) lines[#lines + 1] = msg end)
    local ok, err = pcall(fn)
    Core.PrintTo(sink)
    if not ok then Core.Error(ADDON, err, name) end
    if #lines == 0 then return nil end
    return Debug.Report(name, lines, { append = true, late = late })
end

function Debug.ShowReport()
    if not lastReport then ns.Print(L.DEBUG_REPORT_NONE) return nil end
    lastReport.late = nil       -- auf Befehl oder Klick: mit Fokus
    lastReport:Show()
    return lastReport
end

function Debug.LastReport() return lastReport end

local checks = {}

local function CheckName(name)
    if Core.IsSecret(name) or type(name) ~= "string" then return nil end
    -- string.lower kennt keine Umlaute (UTF-8, zwei Bytes): große und kleine einzeln umschreiben
    name = Core.Trim(name)
    for umlaut, plain in pairs({ ["Ä"] = "ae", ["ä"] = "ae", ["Ö"] = "oe", ["ö"] = "oe", ["Ü"] = "ue", ["ü"] = "ue", ["ß"] = "ss" }) do
        name = name:gsub(umlaut, plain)
    end
    name = name:lower()
    if name == "" or name:find("%s") then return nil end
    return name
end

function Debug.AddCheck(name, def)
    local key = CheckName(name)
    if not key or type(def) ~= "table" or type(def.run) ~= "function" then return false end
    checks[key] = {
        name = key, owner = tostring(def.owner or Core.name), title = tostring(def.title or key), run = def.run,
        combat = def.combat == true, ask = type(def.ask) == "string" and def.ask or nil, reload = def.reload == true,
    }
    return true
end

function Debug.Checks()
    local list = {}
    for _, def in pairs(checks) do
        list[#list + 1] = { name = def.name, owner = def.owner, title = def.title, combat = def.combat, ask = def.ask }
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

local function ShowValue(value)
    if Core.IsSecret(value) then return "gesperrt" end
    if value == nil then return "nil" end
    return tostring(value)
end

local function Out(report)
    return function(label, value, expected)
        local text = ("  %s: %s"):format(tostring(label), ShowValue(value))
        -- gesperrte Werte (gemessen wie erwartet) werden nie verglichen, auch nicht mit nil (Leitlinie 6)
        if not Core.IsSecret(value) and not Core.IsSecret(expected) and expected ~= nil then
            if tostring(value) == tostring(expected) then text = text .. " – passt"
            else text = text .. " – erwartet: " .. tostring(expected) end
        end
        report:Add(text)
        return text
    end
end

local CHECK_DEV = "Spielprüfungen sind Entwicklerwerkzeuge: erst /ez debug entwickler an."

-- args: der Rest hinter dem Namen („/ez debug pruefe npcabfrage 1131“ → "1131"), an run(out, args) weitergereicht
function Debug.RunCheck(name, args)
    local key = CheckName(name)
    local def = key and checks[key]
    if not def then
        ns.Print(("Keine Spielprüfung „%s“. /ez debug pruefe nennt alle. Nach einem Update das Spiel ganz neu starten: "
            .. "/reload lädt neue Dateien nicht."):format(tostring(name)))
        return false, "unknown"
    end
    if not Debug.Developer() then ns.Print(CHECK_DEV) return false, "dev" end
    local function Blocked()
        if not Debug.Developer() then ns.Print(CHECK_DEV) return "dev" end
        if Core.InCombat() and not def.combat then
            ns.Print(("Spielprüfung „%s“ geht nur außerhalb des Kampfes."):format(def.name))
            return "combat"
        end
        return nil
    end
    local why = Blocked()
    if why then return false, why end
    local result, reason = true, nil
    local function Go()
        -- der Schalter oder der Kampf können sich zwischen Rückfrage und „Ja“ ändern
        if Blocked() then return end
        local report = Debug.NewReport({ name = "Spielprüfung " .. def.name, owner = def.owner })
        report:Add(("Spielprüfung %s (%s): %s"):format(def.name, def.owner, def.title))
        local before = CurrentDialog()
        -- auch was Module beim Lauf über Core.Print melden, gehört in den Bericht
        local sink = Core.PrintTo(function(_, msg) report:Add("  " .. ReportLine(msg)) end)
        local ok, err = pcall(def.run, Out(report), args or "")
        Core.PrintTo(sink)
        if not ok then
            report:Add("  Fehler: " .. ReportLine(err))
            Core.Error(def.owner, err, "Spielprüfung " .. def.name)
            result, reason = false, "error"
        elseif def.reload then
            report:Add("  Jetzt /reload.")
        end
        report:Finish(before)
    end
    if def.ask then
        Core.Confirm(def.ask, Go, { alert = true })
        return false, "asked"
    end
    Go()
    return result, reason
end

function Debug.ListChecks()
    local list = Debug.Checks()
    if #list == 0 then ns.Print("Keine Spielprüfungen angemeldet.") return 0 end
    local lines = { "Spielprüfungen (/ez debug pruefe <name>):" }
    for _, def in ipairs(list) do
        local flags = {}
        if def.combat then flags[#flags + 1] = "auch im Kampf" end
        if def.ask then flags[#flags + 1] = "mit Rückfrage" end
        lines[#lines + 1] = ("  %s – %s (%s)%s"):format(def.name, def.title, def.owner,
            #flags > 0 and (" [" .. table.concat(flags, ", ") .. "]") or "")
    end
    if not Debug.Developer() then lines[#lines + 1] = CHECK_DEV end
    Debug.Report("Spielprüfungen", lines)
    return #list
end

-- Knopf „Spielprüfungen“ unter „Für Fehlerberichte“: nur mit Entwicklerschalter (opts.shown über ezCores SettingsRows). Auf
-- der gerade offenen Seite wird er beim Umschalten nur grau bzw. wieder hell; ein- und ausgereiht wird er, wenn die
-- Seite das nächste Mal aufgeht. Öffnet ein Menü mit allen Prüfungen, ohne Menü die Liste im Fenster.
function Debug.OpenChecksMenu(owner)
    local Menu = Core.Menu
    local list = Debug.Checks()
    if #list == 0 or not (Menu and Menu.Open) then return Debug.ListChecks() end
    local opened = Menu.Open(owner or UIParent, function(root)
        Menu.Title(root, L.CHECKS_LABEL)
        if lastReport then Menu.Button(root, L.DEBUG_REPORT_AGAIN, Debug.ShowReport) end
        for _, def in ipairs(list) do
            local name = def.name
            local entry = Menu.Button(root, name .. " – " .. def.title, function() Debug.RunCheck(name) end)
            if Menu.Tip then Menu.Tip(entry, def.title, "/ez debug pruefe " .. name, def.owner) end
        end
    end)
    if not opened then Debug.ListChecks() end
    return #list
end

function Debug.AddCheckButton(page)
    if type(page) ~= "table" or type(page.Button) ~= "function" then return nil end
    return page:Button(L.CHECKS_LABEL, L.CHECKS_BUTTON, function(button) Debug.OpenChecksMenu(button) end, L.CHECKS_TIP,
        { shown = Debug.Developer })
end

-- ezCores eigene Prüfschritte (vorher lange /run-Zeilen in docs/roadmap/ezCore.md). Prüfrahmen ohne globalen Namen
-- und ohne Eltern (kein eigener Rahmen unter UIParent). Halter und Knopf gibt es einmal je Sitzung (nur außerhalb des
-- Kampfes). Der Rahmen der Gegenrichtung hängt an TargetFrame und kann dadurch im Kampf selbst gesperrt sein – dann
-- wäre schon ClearAllPoints ein gesperrter Aufruf. Darum löst ihn erst Core.AfterCombat (außerhalb des Kampfes
-- sofort), danach liegt er wieder im Vorrat; bis dahin nimmt jeder Lauf einen freien, an nichts hängenden Rahmen.
local probeFrames, probeFree = {}, {}
local function ProbeFrame(key)
    local frame = probeFrames[key]
    if not frame and CreateFrame then
        frame = CreateFrame("Frame")
        probeFrames[key] = frame
    end
    if frame then frame:SetSize(10, 10) end
    return frame
end
local function FreeProbe()
    local frame = table.remove(probeFree)
    if not frame and CreateFrame then frame = CreateFrame("Frame") end
    if frame then frame:SetSize(10, 10) end
    return frame
end
local function ReleaseProbe(frame)
    frame:ClearAllPoints()
    probeFree[#probeFree + 1] = frame
end

local function Restricted(frame)
    if not (frame and frame.IsAnchoringRestricted) then return "unbekannt (keine Abfrage)" end
    local ok, value = pcall(frame.IsAnchoringRestricted, frame)
    if not ok then return "Fehler: " .. tostring(value) end
    return value
end

Debug.AddCheck("anker", {
    owner = Core.name, combat = true,
    title = "Anker-Sperre: Gegenrichtung (Teil an TargetFrame) und geschützter Knopf an einem Teil",
    run = function(out)
        local target = rawget(_G, "TargetFrame")
        local opposite = target and FreeProbe() or nil
        if opposite then
            opposite:SetPoint("BOTTOM", target, "TOP")
            out("Gegenrichtung (IsAnchoringRestricted)", Restricted(opposite))
            Core.AfterCombat(function() ReleaseProbe(opposite) end)
        else
            out("Gegenrichtung", target and "kein Rahmen" or "TargetFrame fehlt")
        end
        if Core.InCombat() then
            out("Knopf daran", "nur außerhalb des Kampfes")
            return
        end
        local holder = ProbeFrame("holder")
        local button = probeFrames.button
        if not button and CreateFrame then
            button = CreateFrame("Button", nil, nil, "SecureActionButtonTemplate")
            probeFrames.button = button
        end
        if not (holder and button) then return out("Knopf daran", "kein Rahmen") end
        holder:ClearAllPoints()
        holder:SetPoint("CENTER")
        button:ClearAllPoints()
        button:SetPoint("CENTER", holder)
        button:Show()   -- jeder Lauf misst denselben Zustand wie die alte /run-Zeile (ein sichtbarer Knopf)
        out("Knopf daran (IsAnchoringRestricted)", Restricted(holder), true)
        -- danach lösen: der eigene Prüfrahmen soll im Kampf nicht gesperrt bleiben
        button:ClearAllPoints()
        button:Hide()
    end,
})

-- Addon-Sperren (Prüfung vom 05.12.2026, P3-ezCore-50): je Art Blizzards Abfragen, die Ereignisse dieser Sitzung
-- (Folgt auf „activating“ ein zweites Ereignis mit „active“?) und ezCores Antwort. Nur lesen, darf im Kampf laufen.
local RESTRICTION_STATE_NAMES = { [0] = "inactive", [1] = "activating", [2] = "active" }
Debug.AddCheck("sperre", {
    owner = Core.name, combat = true,
    title = "Addon-Sperren: Blizzards Abfragen, Ereignisse dieser Sitzung, ezCores Zustand",
    run = function(out)
        local api = rawget(_G, "C_RestrictedActions")
        if type(api) ~= "table" then return out("C_RestrictedActions", "fehlt") end
        for index, kind in ipairs(Core.RESTRICTIONS or {}) do
            local id = index - 1                  -- Enum.AddOnRestrictionType (Combat 0 … Chat 5)
            local raw = Core.Num(Core.Call(api.GetAddOnRestrictionState, id))
            local active = Core.Call(api.IsAddOnRestrictionActive, id)
            local n, list, at = 0, {}, nil
            if Core.RestrictionLog then n, list, at = Core.RestrictionLog(kind) end
            out(kind .. ": GetAddOnRestrictionState", raw and (RESTRICTION_STATE_NAMES[raw] or raw) or "nichts")
            out(kind .. ": IsAddOnRestrictionActive", Core.IsSecret(active) and "gesperrt" or tostring(active))
            out(kind .. ": Ereignisse", n == 0 and "keine" or ("%d× (%s)%s"):format(n, table.concat(list, ", dann "),
                at and Core.Uptime and (", zuletzt vor " .. Core.Seconds(Core.Uptime() - at, 1)) or ""))
            out(kind .. ": ezCore", ("%s, aktiv %s"):format(tostring(Core.RestrictionState(kind)),
                tostring(Core.RestrictionActive(kind))))
        end
        out("Weiter", "in einer Begegnung, einem Schlachtfeld oder während der Chat-Sperre /ez debug pruefe sperre; "
            .. "steht bei „Ereignisse“ nach „activating“ ein „active“?")
    end,
})

-- Beuteregel und Tode im Nenner (Prüfung vom 05.12.2026, P3-ezCore-12): Welche Regeln bietet Forever an, welche gilt,
-- zählt ezCore Tode gerade mit, und meldet PARTY_KILL auch Tötungen der Mitspieler? Nur lesen, darf im Kampf laufen.
Debug.AddCheck("beuteregel", {
    owner = Core.name, combat = true,
    title = "Beuteregel der Gruppe, angebotene Regeln, Tode im Nenner der Beute-Chancen",
    run = function(out)
        local grouped = Core.Call(rawget(_G, "IsInGroup"))
        out("In einer Gruppe (IsInGroup)", Core.IsSecret(grouped) and "gesperrt" or tostring(grouped))
        local name, number = Core.LootMethod()
        out("Beuteregel (Core.LootMethod)", name and ("%s (%d)"):format(name, number) or "unbekannt")
        local P = rawget(_G, "C_PartyInfo")
        local offered = {}
        if type(P) == "table" and type(P.GetAvailableLootMethods) == "function" then
            local ok, list = pcall(P.GetAvailableLootMethods)
            if ok and type(list) == "table" and not Core.IsSecret(list) then
                for _, n in ipairs(list) do
                    local v = Core.Num(n)
                    offered[#offered + 1] = v and (Core.LOOT_METHODS[v] or tostring(v)) or "gesperrt"
                end
            else
                offered[1] = ok and "nichts" or "Fehler"
            end
        else
            offered[1] = "keine Abfrage (GetAvailableLootMethods)"
        end
        out("Angebotene Regeln", table.concat(offered, ", "))
        local D = Core.Discovery
        if not (D and D.CountsDeaths and D.KillStats) then return out("Core.Discovery.CountsDeaths", "fehlt") end
        local counts, why = D.CountsDeaths()
        out("Tode zählen im Nenner", ("%s (%s)"):format(counts and "ja" or "nein", tostring(why)))
        local stats = D.KillStats()
        out("PARTY_KILL dieser Sitzung", ("%d, davon eigene %d, gezählt %d"):format(stats.all, stats.own, stats.counted))
        out("Weiter", "in einer Gruppe Gegner töten, die ein Mitspieler trifft; danach /ez debug pruefe beuteregel: "
            .. "steigt „PARTY_KILL“ auch ohne eigene Tötung?")
    end,
})

-- Gebühr des Auktionshauses und neutrales Haus (Prüfung vom 05.12.2026, P3-ezCore-17): Führt Forever ein eigenes
-- neutrales Haus (Beutebucht, Gadgetzan, Ewige Warte) mit anderem Anteil? Am offenen Briefkasten die Verkaufsabrechnungen
-- (Absender = Name des Hauses, Brutto, Gebühr, Anteil), am offenen Auktionshaus die Fraktion des Auktionators. Nur lesen,
-- darf im Kampf laufen. Käufer und Brieftexte werden nie gezeigt.
local GEBUEHR_MAIL_MAX = 10
Debug.AddCheck("gebuehr", {
    owner = Core.name, combat = true,
    title = "Gebühr des Auktionshauses: gemessener Anteil, Abrechnungen mit Absender, Fraktion des Auktionators",
    run = function(out)
        local P = Core.Prices
        local cut, stand = nil, nil
        if P and P.Fee then cut, stand = P.Fee() end
        out("Gemessener Anteil (Prices.Fee)", cut and ("%s, %s"):format(Core.Percent(cut * 100, 1),
            tostring(P.StandText and P.StandText(stand) or "?")) or "noch nicht gemessen")
        local house = Core.HouseKey and Core.HouseKey() or ""
        out("Bereich der Preise (Fraktion)", house:match("%-([^%-]+)$") or "?")
        local count = Core.Num(Core.Call(rawget(_G, "GetInboxNumItems")))
        if not count or count == 0 then
            out("Briefkasten", "zu oder leer – am Briefkasten mit Verkaufsabrechnungen noch einmal")
        else
            local shown = 0
            for i = 1, math.min(count, GEBUEHR_MAIL_MAX) do
                local kind, _, _, bid, _, _, fee = Core.Call(rawget(_G, "GetInboxInvoiceInfo"), i)
                if not Core.IsSecret(kind) and kind == "seller" then
                    local _, _, sender = Core.Call(rawget(_G, "GetInboxHeaderInfo"), i)
                    local gross, cost = Core.Num(bid), Core.Num(fee)
                    sender = Core.Plain(sender)
                    shown = shown + 1
                    out(("Abrechnung %d"):format(i), ("%s: Brutto %s, Gebühr %s%s"):format(tostring(sender or "?"),
                        gross and Core.Money(gross) or "?", cost and Core.Money(cost) or "?",
                        (gross and cost and gross > 0) and (" (" .. Core.Percent(cost / gross * 100, 1) .. ")") or ""))
                end
            end
            if shown == 0 then out("Verkaufsabrechnungen", "keine im Briefkasten") end
        end
        local frame = rawget(_G, "AuctionHouseFrame")
        local open = type(frame) == "table" and frame.IsShown and frame:IsShown()
        if open then
            local npcs = Core.Npcs
            local faction = npcs and npcs.Faction and npcs.Faction()
            out("Auktionator: Fraktion", faction == false and "neutral" or tostring(faction))
            local reaction = Core.Call(rawget(_G, "UnitReaction"), "npc", "player")
            out("Auktionator: Haltung zu dir (UnitReaction)", Core.IsSecret(reaction) and "gesperrt" or tostring(reaction))
            local C = rawget(_G, "C_Map")
            out("Karte", tostring(C and Core.Num(Core.Call(C.GetBestMapForUnit, "player")) or "?"))
            -- P3-ezCore-23: als neutral erkannt, und gilt der eigene Bereich (Schalter „Neutrales Auktionshaus getrennt führen“)?
            local Keys = Core.DB and Core.DB.Keys
            if Keys and Keys.NeutralHouseOpen then
                out("Als neutrales Haus erkannt", Keys.NeutralHouseOpen() and "ja" or "nein")
                out("Eigener Bereich (Seite N, Realm-Neutral)", Keys.AuctionSide() == "N" and "ja" or "nein")
            end
        else
            out("Auktionshaus", "zu – am offenen Auktionshaus noch einmal")
        end
        out("Weiter", "in Beutebucht, Gadgetzan oder Everlook etwas verkaufen; nach der Abrechnung am Briefkasten "
            .. "/ez debug pruefe gebuehr: 15 % oder 5 %, und wie heißt das Haus?")
    end,
})

-- Gildenreparatur anteilig (Prüfung vom 05.12.2026, P3-ezCore-48): Was gibt die Gilde her, wie teilt ezCore die Kosten,
-- und liefert GetGuildBankMoney vor dem ersten Öffnen der Gildenbank 0 (Vermutung)? Nur lesen, darf im Kampf laufen.
Debug.AddCheck("gildenreparatur", {
    owner = Core.name, combat = true,
    title = "Gildenreparatur: Tageslimit, Guthaben der Gildenbank, Anteil der Gilde und dein Rest",
    run = function(out)
        local function Show(fname)
            local v = Core.Call(rawget(_G, fname))
            out(fname, Core.IsSecret(v) and "gesperrt" or tostring(v))
        end
        Show("IsInGuild")
        Show("CanGuildBankRepair")
        Show("GetGuildBankWithdrawMoney")
        Show("GetGuildBankMoney")
        local D = Core.Durability
        local funds = D and D.GuildFunds and Core.Num(D.GuildFunds())
        out("Gilde gibt her (Durability.GuildFunds)", funds and (funds == math.huge and "unbegrenzt" or Core.Money(funds)) or "?")
        local cost = D and D.RepairCost and D.RepairCost()
        if not cost then
            out("Händler", "zu, repariert nicht oder nichts zu reparieren – am Händler mit beschädigter Ausrüstung noch einmal")
        else
            local guild = math.min(funds or 0, cost)
            out("Kosten (GetRepairAllCost)", Core.Money(cost))
            out("Anteil der Gilde", Core.Money(guild))
            out("Dein Rest", Core.Money(cost - guild))
        end
        out("Weiter", "Tooltip an Blizzards Gildenknopf im Händlerfenster: stehen dort dieselben Beträge (bei Rest "
            .. "die Zeile mit dem eigenen Anteil)? Nach der Reparatur: stimmen Gold, Gildenbank-Protokoll und Meldung? "
            .. "Einmal vor dem ersten Öffnen der Gildenbank: ist GetGuildBankMoney dort 0?")
    end,
})

-- Erfahrung je Stufe (Prüfung vom 05.12.2026, P3-ezCore-11): Passt die Spieltabelle xp des Clients zu UnitXPMax der
-- jetzigen Stufe? Weicht sie ab, rechnet ezCore die folgenden Stufen im selben Verhältnis („geschätzt“). Nur lesen.
Debug.AddCheck("erfahrung", {
    owner = Core.name, combat = true,
    title = "Erfahrung je Stufe: UnitXPMax gegen die Spieltabelle xp, Hochrechnung „nach Abgabe“",
    run = function(out)
        local level = Core.PlayerLevel and Core.PlayerLevel()
        local xp = Core.Num(Core.Call(rawget(_G, "UnitXP"), "player"))
        local max = Core.Num(Core.Call(rawget(_G, "UnitXPMax"), "player"))
        out("Stufe (UnitLevel)", level)
        out("Erfahrung (UnitXP / UnitXPMax)", ("%s / %s"):format(tostring(xp), tostring(max)))
        local CD = Core.ClientData
        local table1 = level and CD and CD.XPToNext and CD.XPToNext(level)
        out("Spieltabelle xp, diese Stufe", table1 or "fehlt", max)
        if level and CD and CD.XPToNext then
            out("Spieltabelle xp, nächste Stufe", CD.XPToNext(level + 1) or "fehlt")
        end
        if level and xp and max and max > 0 then
            local lvl, frac, est = Core.LevelAfterXP(max * 2, level, xp, max)
            out("Mit zweimal UnitXPMax dazu", lvl and ("Stufe %d, %s%s"):format(lvl, Core.Percent((frac or 0) * 100, 0),
                est and " (geschätzt)" or "") or "?")
        end
        out("Weiter", "nach dem nächsten Stufenaufstieg noch einmal: passt die Tabelle wieder zu UnitXPMax?")
    end,
})

-- Zonenstufen je Karte (Prüfung vom 05.12.2026, P3-ezCore-44/-45): Findet ezCore zu jeder Zone der Client-Tabellen eine
-- Karte (Name laut Client, sonst QuestieDB bzw. Questie)? Auf Zephras Isle: Karte des Spielers, ihre Art und die Stufen.
-- Nur lesen, darf im Kampf laufen.
Debug.AddCheck("zonenkarte", {
    owner = Core.name, combat = true,
    title = "Zonenstufen: Karte des Spielers, Stufen laut Client-Tabellen, Zonen ohne gefundene Karte",
    run = function(out)
        local C = rawget(_G, "C_Map")
        local map = C and Core.Num(Core.Call(C.GetBestMapForUnit, "player"))
        local info = map and Core.Map and Core.Map.Info and Core.Map.Info(map)
        out("Karte des Spielers", map and ("%d (%s, Art %s)"):format(map, tostring(type(info) == "table"
            and Core.Plain(info.name) or "?"), tostring(type(info) == "table" and Core.Num(info.mapType) or "?")) or "?")
        local D = Core.Dungeons
        if map and D and D.ZoneLevels then
            local lo, hi, source = D.ZoneLevels(map)
            out("Zonenstufen hier (Dungeons.ZoneLevels)", lo and ("%d–%d (%s)"):format(lo, hi, tostring(source))
                or ("keine (%s)"):format(tostring(hi)))
        end
        local list = D and D.ZoneMaps and D.ZoneMaps() or {}
        local found, missing = 0, {}
        for _, z in ipairs(list) do
            if z.map then found = found + 1 else
                missing[#missing + 1] = ("%d %s%s"):format(z.area, tostring(z.name or "?"), z.later and " (später)" or "")
            end
            if z.area == 16593 then
                out("Zephras Isle (16593)", z.map and ("Karte %d"):format(z.map) or "keine Karte gefunden")
            end
        end
        out("Zonen der Client-Tabellen mit Karte", ("%d von %d"):format(found, #list))
        out("Ohne Karte", #missing == 0 and "keine" or table.concat(missing, ", "))
        out("Weiter", "auf Zephras Isle die Weltkarte öffnen: steht im Kartenmenü „Zonenstufen: 3–12 (laut Client-Tabellen)“?")
    end,
})

-- Würfelbeute im Verlauf (Prüfung vom 05.12.2026, P3-ezCore-22): kommt Blizzards LOOT_ITEM_ROLL_WON bei einem eigenen
-- Gewinn, und wie viele beim Öffnen gesperrte Plätze hat ezCore nicht als eigene Beute gemerkt? Nur lesen, darf im Kampf
-- laufen.
Debug.AddCheck("wuerfelbeute", {
    owner = Core.name, combat = true,
    title = "Würfelbeute: gewonnene Würfe (LOOT_ITEM_ROLL_WON), gesperrte Plätze, letzte Einträge im Beute-Verlauf",
    run = function(out)
        local H = Core.History
        local stats = H and H.RollStats and H.RollStats() or {}
        out("LOOT_ITEM_ROLL_WON in dieser Sitzung", stats.won or "?")
        out("Gesperrte Plätze nicht als eigene Beute gemerkt", stats.locked or "?")
        local name = Core.LootMethod and Core.LootMethod()
        out("Beuteregel (Core.LootMethod)", name or "unbekannt")
        local shown = 0
        for _, e in ipairs(H and H.List and H.List("loot", { limit = 30 }) or {}) do
            if e.roll and shown < 5 then
                shown = shown + 1
                out(("Gewonnen %d"):format(shown), ("%s × %s, Wurf %s (Art %s)"):format(tostring(e.link or e.id),
                    tostring(e.n), tostring(e.rv or "?"), tostring(e.rt or "?")))
            end
        end
        if shown == 0 then out("Gewonnene Würfe im Verlauf", "keine unter den letzten 30 Einträgen") end
        out("Weiter", "in einer Gruppe würfeln (Bedarf/Gier) und gewinnen, dann /ez debug pruefe wuerfelbeute: steigt "
            .. "„LOOT_ITEM_ROLL_WON“, steht der Gegenstand genau einmal mit der richtigen Menge im Beute-Verlauf?")
    end,
})

Debug.AddCheck("waffenlinien", {
    owner = Core.name, combat = true,
    title = "Waffenfertigkeit: Linien laut Client-Tabelle",
    run = function(out)
        local WS = Core.WeaponSkill
        if not (WS and WS.Lines) then return out("Core.WeaponSkill.Lines", "fehlt") end
        local lines = WS.Lines()
        local low, high
        for _, line in ipairs(lines) do
            if type(line) == "number" then
                low = (low == nil or line < low) and line or low
                high = (high == nil or line > high) and line or high
            end
        end
        out("Linien", #lines, 17)
        out("kleinste", low, 43)
        out("größte", high, 3014)
    end,
})

-- Gesundheit je Ausdauer (Build-Wechsel 1.60.1.71309, 05.12.2026): Laut Hotfix vom 01.12.2026 gibt jeder Punkt Ausdauer
-- über 20 jetzt 15 Gesundheit statt 10; die Spieltabelle hppersta des Builds führt weiter 10. ezGear rechnet je Punkt
-- mit UnitHPPerStamina × GetUnitMaxHealthModifier, außer der Client-Wert liegt näher an hppersta × Faktor als an
-- hppersta – dann gilt der Faktor als schon eingerechnet (Parts.HealthPerStamina). Das hält nur, solange Client und
-- Spieltabelle denselben Grundwert führen: Meldet der Client 15, fällt ein Faktor zwischen 1 und 2 still weg; meldet er
-- 10 und das Spiel rechnet mit 15, unterschätzt ezGear die Ausdauer um ein Drittel. Blizzards Quelle entscheidet es
-- nicht: Mainline/PaperDollFrameStats.lua multipliziert mit dem Faktor, Forevers Camelot/PaperDollFrameStats.lua nicht
-- (20 + (Ausdauer − 20) × UnitHPPerStamina). Welcher Fall gilt, zeigt die Messung über zwei Läufe (dazwischen nur einen
-- Gegenstand mit Ausdauer an- oder ablegen): Gesundheit je Punkt Ausdauer gegen den Client-Wert allein und mit Faktor.
-- Der Rückfall Core.Model.HEALTH_PER_STA gilt nur ohne Antwort des Clients.
local function AskClient(name, ...)
    local fn = rawget(_G, name)
    if type(fn) ~= "function" then return "fehlt" end
    local ok, a, b = pcall(fn, ...)
    if not ok then return "Fehler" end
    return a, b
end

-- offen lesbare Zahl, sonst nil (gesperrt, fehlt, Fehler; Leitlinie 6)
local function PlainNumber(v)
    if Core.IsSecret(v) or type(v) ~= "number" then return nil end
    return v
end

local staminaBefore   -- letzter lesbarer Lauf dieser Sitzung: { stamina, health }

-- Messung gegen den Client-Wert allein (per) und mit Faktor (per × m). Spielraum: die Höchstgesundheit ist ganzzahlig
-- (±1 auf den Unterschied), dazu 1 %.
local function StaminaVerdict(ratio, ds, per, m)
    local function Near(x) return math.abs(ratio - x) <= 1 / math.abs(ds) + 0.01 * math.abs(x) end
    local alone, with = Near(per), Near(per * m)
    if with and not alone then return "Client × Faktor – UnitHPPerStamina enthält den Faktor nicht" end
    if alone and not with then return "Client allein – UnitHPPerStamina enthält den Faktor schon" end
    if alone then return "beidem – Faktor zu nah an 1, nicht zu unterscheiden" end
    return "keinem – das Spiel rechnet mit einer anderen Zahl, als der Client meldet"
end

Debug.AddCheck("ausdauer", {
    owner = Core.name, combat = true,
    title = "Gesundheit je Ausdauer: Client, Spieltabelle, Hotfix vom 01.12.2026 (15 statt 10), Messung über zwei Läufe",
    run = function(out)
        local per = AskClient("UnitHPPerStamina", "player")
        out("UnitHPPerStamina", per, 15)
        local level = AskClient("UnitLevel", "player")
        if Core.IsSecret(level) or type(level) ~= "number" then level = nil end
        local CD = Core.ClientData
        local e = level and CD and CD.Expected and CD.Expected(level) or nil
        out("Spieltabelle hppersta (Stufe " .. tostring(level or "?") .. ")", e and e.hpPerSta or "keine")
        local _, stamina = AskClient("UnitStat", "player", 3)
        out("Ausdauer", stamina)
        local health = AskClient("UnitHealthMax", "player")
        out("Höchstgesundheit", health)
        local mod = AskClient("GetUnitMaxHealthModifier", "player")
        out("Faktor der Höchstgesundheit (GetUnitMaxHealthModifier)", mod)
        local p, m, s, h = PlainNumber(per), PlainNumber(mod), PlainNumber(stamina), PlainNumber(health)
        if p and m then out("UnitHPPerStamina × Faktor", Core.Round(p * m, 2)) end
        if not (s and h) then out("Messung", "Ausdauer oder Höchstgesundheit nicht lesbar") return end
        local before = staminaBefore
        staminaBefore = { stamina = s, health = h }
        if not before or before.stamina == s then
            out("Messung", "einen Gegenstand mit Ausdauer an- oder ablegen (sonst nichts ändern), dann noch einmal "
                .. "/ez debug pruefe ausdauer")
        elseif before.stamina <= 20 or s <= 20 then
            out("Messung", "nur über 20 Ausdauer (die ersten 20 Punkte geben je 1 Gesundheit)")
        else
            local ds = s - before.stamina
            local ratio = (h - before.health) / ds
            out(("Gesundheit je Ausdauer gemessen (Ausdauer %s » %s, Höchstgesundheit %s » %s)"):format(
                tostring(before.stamina), tostring(s), tostring(before.health), tostring(h)), Core.Round(ratio, 2))
            if p and m then out("Messung passt zu", StaminaVerdict(ratio, ds, p, m)) end
        end
    end,
})

-- Auren-Reihen nach einem Wechsel hinter derselben Einheit (Prüfung vom 05.12.2026, P3-ezCore-07): Core.AuraRows lädt
-- Reihen an „target“ und „focus“ bei PLAYER_TARGET_CHANGED bzw. PLAYER_FOCUS_CHANGED über Blizzards UpdateAllAuras neu,
-- Reihen an Gruppenrahmen bei GROUP_ROSTER_UPDATE (Vorsorge). Der Schritt nennt die Reihen und was seit dem Einloggen
-- neu geladen wurde – nur lesen, darf im Kampf laufen. Ob die Reihe danach die richtigen Auren zeigt, sieht man selbst.
Debug.AddCheck("aurenreihe", {
    owner = Core.name, combat = true,
    title = "Auren-Reihen: Einheit je Reihe und Neuladen nach Ziel-, Fokus- und Gruppenwechsel",
    run = function(out)
        local AR = Core.AuraRows
        if not (AR and AR.List and AR.RefreshStats) then return out("Core.AuraRows", "fehlt") end
        local list = AR.List()
        out("Reihen", #list)
        for _, row in ipairs(list) do
            out(("%s / %s"):format(tostring(row:Owner()), tostring(row:Key())),
                ("Einheit %s, %s, Rahmen %s"):format(tostring(row:Unit() or "keine"), row:Shown() and "gezeigt" or "aus",
                    row:Frame() and "da" or "fehlt"))
        end
        local st = AR.RefreshStats()
        for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "GROUP_ROSTER_UPDATE" }) do
            out(event, st.events[event] or 0)
        end
        out("neu geladen (Aufrufe)", st.calls)
        out("davon gescheitert", st.failed, 0)
        out("davon im Kampf, nachgeholt nach dem Kampf", st.later)
        if st.last then
            out("zuletzt", ("%s, %s Reihe(n), vor %s"):format(st.last.event, tostring(st.last.rows),
                st.last.at and Core.Uptime and Core.Seconds(Core.Uptime() - st.last.at, 1) or "?"))
        end
        out("Weiter", "zwei Gegner mit eigenen DoTs belegen, direkt hin und her wechseln, dann noch einmal "
            .. "/ez debug pruefe aurenreihe")
    end,
})

-- Gold an „Fremde“ (Prüfung vom 05.12.2026, P3-ezCore-08): Bekommen Addons die Ereignisse von Blizzards
-- Sicherheitsabfrage, und kommt beim Ablehnen eines? Die Versand-Warteschlange zählt sie nur mit (Queue.SecureSeen); die
-- Frist eines Goldbriefs (Queue.MONEY_TIMEOUT) hängt erst nach dieser Messung daran. Nur lesen, darf im Kampf laufen.
Debug.AddCheck("goldabfrage", {
    owner = Core.name, combat = true,
    title = "Gold an Fremde: Ereignisse von Blizzards Sicherheitsabfrage und Frist der Versand-Warteschlange",
    run = function(out)
        local Q = Core.MailQueue
        if not (Q and Q.SecureSeen) then return out("Core.MailQueue.SecureSeen", "fehlt") end
        out("Frist eines Goldbriefs (Sekunden)", Q.MONEY_TIMEOUT, 90)
        out("Frist eines Textbriefs (Sekunden)", Q.TEXT_TIMEOUT, 15)
        local seen = Q.SecureSeen()
        for _, event in ipairs(Q.SECURE_EVENTS or {}) do
            local s = seen[event] or {}
            out(event .. " angemeldet", s.registered and "ja" or "nein (Client kennt das Ereignis nicht)")
            out(event .. " gekommen", ("%d×%s"):format(s.n or 0, s.at and Core.Uptime
                and (", zuletzt vor " .. Core.Seconds(Core.Uptime() - s.at, 1)) or ""))
        end
        out("Goldbrief mit offenem Ausgang", Q.UnclearLetter and Q.UnclearLetter() and "ja" or "nein")
        out("Weiter", "Gold über ezMail an einen Charakter außerhalb von Freundesliste und Gilde schicken, Blizzards "
            .. "Abfrage einmal annehmen und einmal ablehnen, je danach /ez debug pruefe goldabfrage")
    end,
})

-- Sammeln an Leichen (Prüfung vom 05.12.2026, P3-ezCore-06): Welche Sammel- und Beutezauber laut Client kennt der
-- Charakter, welche Art hat ezCore zuletzt erkannt, und was steht beim Ziel unter Beute, Kräutern, Erz und Kürschnern?
-- Nur lesen, darf im Kampf laufen.
Debug.AddCheck("leichensammeln", {
    owner = Core.name, combat = true,
    title = "Sammeln an Leichen: Sammelzauber laut Client, zuletzt erkannte Art, Zählung beim Ziel",
    run = function(out)
        local CD, D = Core.ClientData, Core.Discovery
        local data = CD and CD.Table and CD.Table("gatherSpells")
        if type(data) ~= "table" or not CD.GatherSpell then return out("ClientData gatherSpells", "fehlt") end
        out("Tabelle (Build)", tostring(CD.Build and CD.Build("gatherSpells") or "?"))
        local ids = {}
        for id in pairs(data) do if type(id) == "number" then ids[#ids + 1] = id end end
        table.sort(ids)
        for _, id in ipairs(ids) do
            if Core.KnowsSpell(id) then
                local g = CD.GatherSpell(id)
                out(("%s (%d)"):format(tostring(Core.SpellName and Core.SpellName(id) or "?"), id),
                    g and g.kind or "keine Art")
            end
        end
        local last = D and D.LastContext and D.LastContext()
        out("zuletzt erkannt", last and ("%s über %s, vor %s"):format(last.kind, tostring(last.spell),
            Core.Uptime and last.at and Core.Seconds(Core.Uptime() - last.at, 1) or "?") or "noch nichts")
        local npc = Core.DB and Core.DB.Keys and Core.DB.Keys.Npc("target")
        if not npc then return out("Ziel", "kein Gegner im Ziel – Leiche anklicken und noch einmal prüfen") end
        out("Ziel (NPC)", npc)
        for _, kind in ipairs({ "loot", "herbCorpse", "mineCorpse", "skin" }) do
            local d = Core.Drops and Core.Drops.Of(kind, npc)
            out(kind, d and ("%d Fenster"):format(d.cnt or 0) or "nichts")
        end
        out("Weiter", "Leiche eines Gegners mit „Benötigt Kräuterkunde“ erst plündern, dann sammeln, Leiche anklicken, "
            .. "dann /ez debug pruefe leichensammeln")
    end,
})

-- Ruf- und PvP-Rang-Bedingungen (14.12.2026, Prüfung aller Module vom 05.12.2026, P3-ezCore-15): Die Client-Tabellen
-- nennen je Gegenstand Fraktion, MinReputation und RequiredPVPRank; ezCore rechnet den Stand als MinReputation + 1
-- (Vermutung) und den Rang als RequiredPVPRank − 4. Der Schritt stellt den Stand gegen Blizzards Tooltip-Zeile „Benötigt
-- %s – %s“ („passt“: die Umrechnung stimmt) und nennt beide PvP-Ränge (laufende Saison, höchster überhaupt) – welcher
-- einen Gegenstand freigibt, zeigt ein Händler mit Rang-Waren. Waren eines offenen Händlers, sonst die Taschen; nur lesen.
local REQUIREMENT_LINES = 8

local function PlainNum(v) return Core.Num(Core.Plain(v)) end

local function RequirementItems()
    local ids, seen = {}, {}
    local function Add(id)
        id = PlainNum(id)
        if id and not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    local frame = rawget(_G, "MerchantFrame")
    local open = type(frame) == "table" and Core.Plain(Core.Call(frame.IsShown, frame)) == true
    local n = open and PlainNum(Core.Call(rawget(_G, "GetMerchantNumItems"))) or 0
    if n > 0 then
        for i = 1, n do Add(Core.Call(rawget(_G, "GetMerchantItemID"), i)) end
        return ids, "Händler"
    end
    local C = rawget(_G, "C_Container")
    if type(C) == "table" then
        for bag = 0, 4 do
            for slot = 1, PlainNum(Core.Call(C.GetContainerNumSlots, bag)) or 0 do
                Add(Core.Call(C.GetContainerItemID, bag, slot))
            end
        end
    end
    return ids, "Taschen"
end

local function RequirementLine(c, req)
    local parts = {}
    if c.faction or c.noFaction then
        parts[#parts + 1] = ("Fraktion %s (%s), MinReputation %s » Stand %s „%s“"):format(tostring(c.faction or "keine"),
            tostring(req.factionName or "unbekannt"), tostring(c.minReputation), tostring(c.standing),
            tostring(req.standingName or "?"))
    end
    if c.pvpRank then
        parts[#parts + 1] = ("RequiredPVPRank %s » Rang %s „%s“"):format(tostring(c.requiredPVPRank), tostring(c.pvpRank),
            tostring(req.pvpRankName or "?"))
    end
    parts[#parts + 1] = "erfüllt: " .. tostring(req.met)
    return table.concat(parts, " · ")
end

-- Gegenprobe des Rang-Versatzes (Review der Folgepunkte vom 15.12.2026, Leitlinie 12): Ranktitel, höchster Rang und die
-- Rang-Bedingungen der Gegenstände rechnen nur mit ClientData.PVP_RANK_OFFSET (Core.PvPRank.Offset). Hier, und nur zur
-- Probe, liest ezCore Blizzards Aufzählung Enum.PvPRanks.Rank_1 − 1 dagegen – verschiebt ein Build sie, steht es hier.
-- (Die Prüfung der Module vergleicht dasselbe mit Blizzards Beschreibung des Builds.)
local function PvPOffsetLines(out)
    local P = Core.PvPRank
    local offset = P and P.Offset and P.Offset() or nil
    local first = Core.Num(Core.Peek(Core.Peek(rawget(_G, "Enum"), "PvPRanks"), "Rank_1"))
    local fromEnum = first and first - 1 or nil
    local verdict
    if not (offset and fromEnum) then verdict = "nicht prüfbar"
    elseif offset == fromEnum then verdict = "passt"
    else verdict = "ABWEICHUNG – Titel und Rang-Bedingungen sind verschoben, ClientData.PVP_RANK_OFFSET an den Build anpassen" end
    out("Rang-Versatz ClientData.PVP_RANK_OFFSET", offset)
    out("Gegenprobe Enum.PvPRanks.Rank_1 − 1", fromEnum or "nicht lesbar")
    out("Rang-Versatz", verdict)
end

Debug.AddCheck("bedingungen", {
    owner = Core.name, combat = true,
    title = "Ruf- und PvP-Rang-Bedingungen: Client-Tabellen gegen Blizzards Tooltip-Zeile, PvP-Rang der Saison und überhaupt",
    run = function(out)
        local CD, K, P = Core.ClientData, Core.Knowledge, Core.PvPRank
        if not (CD and CD.ItemRequirement and CD.Table and CD.Table("itemRequirements")) then
            return out("ClientData itemRequirements", "fehlt")
        end
        if not (K and K.Requirement) then return out("Knowledge.Requirement", "fehlt") end
        out("Tabelle (Build)", tostring(CD.Build and CD.Build("itemRequirements") or "?"))
        local season, lifetime
        if P and P.Ranks then season, lifetime = P.Ranks() end   -- eine Quelle (Core.PvPRank, 15.12.2026)
        out("PvP-Rang der laufenden Saison (Fraktion 2800 wie Blizzards PvP-Reiter)", season)
        out("höchster PvP-Rang überhaupt (GetPVPLifetimeStats)", lifetime)
        PvPOffsetLines(out)
        local ids, where = RequirementItems()
        local lines = 0
        for _, id in ipairs(ids) do
            local c = lines < REQUIREMENT_LINES and CD.ItemRequirement(id) or nil
            if c then
                lines = lines + 1
                local fromTable = K.Requirement(id, true) or {}
                out(("%s (%d)"):format(tostring(Core.ItemNameByID and Core.ItemNameByID(id) or "?"), id),
                    RequirementLine(c, fromTable))
                -- was das Item-Wissen daraus macht (jetzt nutzbar, Marke „Nutzbar“/„Später nutzbar“)
                local facts = K.Get and K.Get(id) or nil
                if facts then
                    local marks = {}
                    for _, t in ipairs(type(facts.tags) == "table" and facts.tags or {}) do
                        if t.key == "usable" or t.key == "later" or t.key == "unusable" then marks[#marks + 1] = t.label end
                    end
                    out("  Item-Wissen: jetzt nutzbar", ("%s, Marke %s"):format(tostring(facts.usableNow),
                        #marks > 0 and table.concat(marks, ", ") or "keine"))
                end
                local tip = K.RepRequirement and K.RepRequirement(id) or nil
                if tip then
                    -- Stand-Name laut Tabelle gegen Blizzards Zeile: „passt“ heißt, MinReputation + 1 stimmt
                    out(("  Tooltip „Benötigt …“ (%s, Farbe erfüllt: %s)"):format(tostring(tip.faction), tostring(tip.met)),
                        tip.standing, c.standing and fromTable.standingName or nil)
                end
            end
        end
        if lines == 0 then
            out(where, "keine Ware mit Ruf- oder PvP-Rang-Bedingung – beim Ruf-Händler das Händlerfenster öffnen, dann "
                .. "/ez debug pruefe bedingungen")
        else
            out("Quelle", ("%s (höchstens %d Zeilen)"):format(where, REQUIREMENT_LINES))
        end
    end,
})

-- Plunder-Verkauf beim Öffnen des Händlers (Folgepunkt (3) der Fix-Runde vom 05.12.2026, 15.12.2026): was ezCore auf
-- „Steht ein automatischer Verkauf an?“ antwortet (Core.Junk.AutoComing – ezMerchant und ezPanel warten danach mit
-- Reparatur und Auffüllen) und woraus. Kurz vor dem Ansprechen des Händlers laufen lassen (danach hat der Verkauf die
-- Taschen schon geleert); Umschalt zählt im Moment des Aufrufs. Nur lesen, auch im Kampf (dann sagt die Antwort „nein“).
-- Verkäufer, Grund und Optionen kommen aus derselben Regel wie die Antwort (Core.Junk.AutoSeller).
local SELLER_REASON = {
    bagNoAuto = "ezBag ohne Auskunft AutoSell (ältere Schnittstelle)",
    bagError = "ezBags Auskunft AutoSell wirft einen Fehler",
    bagOff = "ezBags Schalter „Plunder verkaufen“ aus",
    none = "weder ezBag noch ezMerchant geladen",
    blocked = "ezMerchant gesperrt (braucht ein neueres ezCore)",
    other = "ein anderes Addon verkauft Plunder (ezMerchant hält sich zurück)",
    off = "gemeinsamer Schalter „Plunder beim Händler verkaufen“ aus",
}

Debug.AddCheck("plunderverkauf", {
    owner = Core.name, combat = true,
    title = "Plunder-Verkauf beim Händler: steht ein automatischer Verkauf an (Core.Junk.AutoComing) und warum",
    run = function(out)
        local J = Core.Junk
        if not (J and J.AutoComing and J.AutoSeller) then return out("Core.Junk.AutoComing", "fehlt") end
        out("Händler offen", J.AtMerchant and J.AtMerchant() == true)
        out("Im Kampf (dann verkauft niemand)", Core.InCombat() == true)
        out("Umschalt gedrückt (hält den Verkauf an)", Core.Call(rawget(_G, "IsShiftKeyDown")) == true)
        local bag = Core.API("ezBag")
        if type(bag) == "table" and type(bag.SellJunk) == "function" then
            local ok, on = true, "keine Auskunft"
            if type(bag.AutoSell) == "function" then ok, on = pcall(bag.AutoSell) end
            out("ezBags Schalter „Plunder verkaufen“", ok and tostring(on) or "Fehler")
        else
            out("Gemeinsamer Schalter „Plunder beim Händler verkaufen“", J.AutoSell and J.AutoSell() == true)
            local merchant = Core.Module("ezMerchant")
            out("ezMerchant", type(merchant) ~= "table" and "nicht geladen" or (merchant.blocked and "gesperrt" or "läuft"))
        end
        out("Anderes Addon verkauft Plunder", Core.WhoHandlesInfo and Core.WhoHandlesInfo("sellJunk") or "keines")
        local seller, opts, why = J.AutoSeller()
        out("Wer verkauft von selbst", seller or ("niemand – " .. (SELLER_REASON[why] or tostring(why))))
        if seller then
            local ok, list = pcall(J.Collect, opts)
            out(opts and opts.onlyMarked and "Verkäufliches in den Taschen (nur Markiertes, wie ezBag neben dem anderen Addon)"
                or "Verkäufliches in den Taschen", ok and type(list) == "table" and (#list .. " Plätze") or "Fehler")
        end
        out("Antwort: Verkauf steht an", J.AutoComing())
    end,
})

-- Ranktitel der Twinks (15.12.2026): gemerktes Geschlecht und Fraktion je Charakter (Characters.SaveSex beim
-- Anmelden) und der Titel, den Core.PvPRank.TitleOf daraus bildet – wie ezPanels Baustein „PvP-Rang“ ihn zeigt. Ein
-- Twink hat Geschlecht und Titel erst nach seinem nächsten Anmelden. Nur lesen, auch im Kampf.
Debug.AddCheck("ranktitel", {
    owner = Core.name, combat = true,
    title = "PvP-Ranktitel: Geschlecht und Fraktion je Charakter, gemerkter Rang und Titel (Core.PvPRank.TitleOf)",
    run = function(out)
        local P = Core.PvPRank
        if not (P and P.TitleOf) then return out("Core.PvPRank.TitleOf", "fehlt") end
        PvPOffsetLines(out)
        local sexName = { [2] = "männlich (2)", [3] = "weiblich (3)" }
        local n = 0
        for _, e in ipairs(Core.CharacterList()) do
            local c = e.c or {}
            local saved = P.Of(e.key)
            local rank = saved and Core.Num(saved.rank)
            n = n + 1
            out(tostring(e.key) .. (e.isMe and " (du)" or ""), ("Geschlecht %s, Fraktion %s, Rang %s, Titel %s"):format(
                sexName[Core.Num(c.sex)] or "unbekannt", tostring(c.faction or "unbekannt"), tostring(rank or "nicht gemerkt"),
                tostring(rank and P.TitleOf(e.key, rank) or "–")))
        end
        if n == 0 then out("Charaktere", "keine") end
    end,
})

-- Klick-Belegung (Prüfung aller Module vom 05.12.2026): statt „/dump C_ClickBindings.GetProfileInfo()“ (nur nackte
-- actionID ohne Name und Rang) und langer /run-Schleifen über Core.ClickBindings.List() je Taste: Art, actionID, Name
-- samt Rang (Zusatztext des Clients), Grund-ID (ezCores Zauberarten, Gegenprobe C_Spell.GetBaseSpell), ob der höchste
-- gelernte Rang belegt ist, Taste und Maske, tote Maske (nur eine Hälfte einer Umschalttaste) und Blizzards
-- Selbstwirk-Taste. Blizzards Doku nennt die actionID „Base spellID for spell“ (ClickBindingsDocumentation.lua);
-- ob Forever eine Rang-ID behält oder auf die Grund-ID umstellt, zeigt erst dieser Schritt. Nur lesen, auch im Kampf.
local function ClickSpellText(id)
    local Sp = Core.Spells
    local api = rawget(_G, "C_Spell")
    local name = Sp and Sp.Name and Sp.Name(id) or "?"
    local sub = Core.PlainCall(type(api) == "table" and api.GetSpellSubtext or nil, id)
    local parts = { tostring(name) .. ((type(sub) == "string" and sub ~= "") and (" (" .. sub .. ")") or "") }
    local SK = Core.SpellKinds
    local base = SK and SK.Base and SK.Base(id)
    local clientBase = Core.PlainCall(type(api) == "table" and api.GetBaseSpell or nil, id)
    parts[#parts + 1] = ("Grund-ID %s (Client %s)"):format(tostring(base or "?"), tostring(clientBase or "?"))
    local maxID, maxRank
    if Sp and Sp.Highest then maxID, maxRank = Sp.Highest(id) end
    if maxID == nil then
        parts[#parts + 1] = "nicht im Zauberbuch"
    elseif maxID == id then
        parts[#parts + 1] = ("höchster gelernter Rang: ja (Rang %s)"):format(tostring(maxRank))
    else
        local rank = Sp.Rank and Sp.Rank(id)
        parts[#parts + 1] = ("höchster gelernter Rang: nein – belegt Rang %s, gelernt Rang %s (%s)"):format(
            tostring(rank or "?"), tostring(maxRank), tostring(maxID))
    end
    return table.concat(parts, " · ")
end

Debug.AddCheck("klickzauber", {
    owner = Core.name, combat = true,
    title = "Klick-Belegung: je Taste Art, actionID, Name mit Rang, Grund-ID, höchster Rang, tote Maske, Selbstwirk-Taste",
    run = function(out)
        local CB = Core.ClickBindings
        if not (CB and CB.Available and CB.Available()) then return out("Klick-Zauber im Client", "fehlt") end
        local selfKey = CB.SelfCastKey and CB.SelfCastKey() or nil
        out("Selbstwirk-Taste", selfKey or "keine")
        out("Selbstwirken automatisch", CB.AutoSelfCast and CB.AutoSelfCast())
        local list, complete = CB.List()
        if type(list) ~= "table" then return out("Belegung", "nicht lesbar (" .. tostring(complete) .. ")") end
        out("Einträge", #list)
        out("alle lesbar", complete == true, true)
        for i, e in ipairs(list) do
            local what
            if e.kind == "spell" then
                what = ("Zauber %s: %s"):format(tostring(e.id), ClickSpellText(e.id))
            elseif e.kind == "pet" then
                what = ("Begleiter-Aktion %s: %s"):format(tostring(e.id), tostring(Core.Spells.Name(e.id) or "?"))
            elseif e.kind == "macro" then
                what = ("Makro %s „%s“"):format(tostring(e.id), tostring(e.name or "?"))
            elseif e.kind == "interaction" then
                what = ("Interaktion %s (%s)"):format(tostring(e.id), tostring(e.action or "?"))
            else
                what = ("%s %s"):format(tostring(e.kind), tostring(e.id))
            end
            local parts = { what, ("%s, Maske %s"):format(tostring(e.button), tostring(e.modifiers)) }
            if CB.Dead and CB.Dead(e) then parts[#parts + 1] = "tot (nur eine Hälfte einer Umschalttaste, greift nie)" end
            if selfKey and e.kind ~= "interaction" and CB.HitsSelfCast(e.modifiers, selfKey) then
                parts[#parts + 1] = "auf der Selbstwirk-Taste (wirkt am Rahmen auf dich)"
            end
            out(("%d. %s"):format(i, CB.KeyText(e.button, e.modifiers)), table.concat(parts, " · "))
        end
    end,
})

-- „/ez debug [an|aus|zeigen|bericht|entwickler [an|aus]|taint|pruefe [name]]“
function Debug.Command(rest)
    local word, more = Core.Trim(rest or ""):lower():match("^(%S*)%s*(.-)$")
    if word == "entwickler" or word == "developer" or word == "dev" then
        DeveloperCommand(more)
    elseif word == "pruefe" or word == "prüfe" or word == "check" then
        local name, args = more:match("^(%S+)%s*(.-)$")
        if not name then Debug.ListChecks() else Debug.RunCheck(name, args) end
    elseif (word == "taint" or word == "blockiert" or word == "blocked") and Core.TaintScan then
        Core.TaintScan.Run()
    elseif word == "an" or word == "on" or word == "start" then
        if Debug.Start() then ns.Print(L.DEBUG_STARTED:format(Debug.MAX_SECONDS)) else ns.Print(L.DEBUG_RUNNING) end
    elseif word == "aus" or word == "off" or word == "stop" then
        if Debug.Stop() then ns.Print(L.DEBUG_STOPPED:format(calls)) else ns.Print(L.DEBUG_NOT_RUNNING) end
    elseif word == "zeigen" or word == "show" then
        Debug.Show()
    elseif word == "bericht" or word == "report" then
        Debug.ShowReport()
    else
        Debug.Toggle()
    end
end

---------------------------------------------------------------------------
-- Selbsttest
---------------------------------------------------------------------------

-- Was ezCore vom Client braucht. optional = true: ezCore hat einen Rückfall (meist pcall und eine zweite Vorlage).
-- Beim Einbau einer neuen Vorlage, eines Atlas oder einer API hier eintragen.
Core.SELFTEST = {
    templates = {
        { "Button", "UIPanelButtonTemplate" },
        { "Button", "UIPanelCloseButton" },
        { "ScrollFrame", "UIPanelScrollFrameTemplate" },
        { "Frame", "TooltipBackdropTemplate" },
        { "EditBox", "SearchBoxTemplate" },
        { "Frame", "PortraitFrameFlatTemplate", optional = true },
        { "Frame", "ButtonFrameTemplate", optional = true },
        { "ScrollFrame", "ScrollFrameTemplate", optional = true },
        { "CheckButton", "UICheckButtonTemplate", optional = true },
        { "CheckButton", "RightSideTabTemplate", optional = true },
        { "Frame", "GlowBoxTemplate", optional = true },
        { "Frame", "GlowBoxArrowTemplate", optional = true },
        { "Frame", "InsetFrameTemplate", optional = true },     -- Seitenteil mit Pfeil (Core.NewSidePanel); sonst ein leerer Rahmen
        { "Frame", "ActionButtonSpellAlertTemplate", optional = true },
        { "Frame", "BackdropTemplate", optional = true },
        { "Button", "SecureActionButtonTemplate" },
        { "Frame", "NineSliceCodeTemplate", optional = true },
        { "Frame", "PagingControlsHorizontalTemplate", optional = true },
        { "Frame", "SpellBookHeaderTemplate", optional = true },
        { "Frame", "SettingButtonControlTemplate", optional = true },   -- Knopfzeile mit Suchmarke (Kern/SettingsRows.lua)
        { "AuraContainer", "CustomAuraContainerTemplate", optional = true },
        { "Frame", "DisableUntrustedLayoutScriptsTemplate", optional = true },
        { "Cooldown", "CooldownFrameTemplate", optional = true },   -- Spirale der AuraRow-Vorlage (sonst ohne)
        { "DropdownButton", "WowStyle1DropdownTemplate", optional = true },   -- Core.Menu.Dropdown (sonst Knopf mit Menü)
    },
    atlases = {
        { "common-icon-yellowx", optional = true }, { "common-icon-yellowx-down", optional = true },
        { "chatframe-button-up", optional = true }, { "communities-icon-notification", optional = true },
        { "UI-HUD-ActionBar-IconFrame-Mouseover", optional = true }, { "UI-HUD-ActionBar-IconFrame-Flash", optional = true },
        { "spellbook-divider", optional = true }, { "spellbook-item-backplate", optional = true },
        { "spellbook-item-iconframe", optional = true }, { "spellbook-item-iconframe-inactive", optional = true },
        { "spellbook-item-iconframe-shadow", optional = true }, { "spellbook-item-spellicon-mask", optional = true },
        { "spellbook-item-needtrainer-iconframe-backplate", optional = true }, { "spellbook-item-needtrainer-shadow", optional = true },
        { "UI-HUD-ActionBar-IconFrame-Mask", optional = true }, { "UI-HUD-ActionBar-IconFrame", optional = true },   -- Core.StyleIcon
        { "questlog-icon-setting", optional = true },   -- Zahnrad Core.Menu.ICON_SETTINGS (sonst UI-OptionsButton)
        -- Buchseiten der Zauberbuch-Ansicht (SpellbookView PAGE_ART; Gesamtreview 18.11.2026, T16-NM1)
        { "spellbook-Page-Left-C60", optional = true }, { "spellbook-Page-Right-C60", optional = true },
        { "bags-greenarrow", optional = true },   -- Core.ArrowIcon (21.12.2026; sonst UI-MicroStream-Green)
    },
    -- Dateien (Gesamtreview 18.11.2026, T16-NM1; vorher prüfte /ez test keine): Pfade, die ezCore selbst setzt, geprüft
    -- über Core.KnownFile (GetFileIDFromPath). optional = true: ezCore hat einen Rückfall (andere Datei oder Vorlage).
    -- Die Dateien und Atlanten der Module melden die Module über Core.AddSelfTest an (kind = "file" bzw. "atlas").
    files = {
        { "Interface\\Buttons\\WHITE8X8" },
        { "Interface\\Buttons\\ButtonHilight-Square" },
        { "Interface\\Buttons\\UI-Common-MouseHilight" },
        { "Interface\\Buttons\\Arrow-Down-Up" }, { "Interface\\Buttons\\Arrow-Up-Up" },
        { "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up" }, { "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down" },
        { "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up" }, { "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down" },
        { "Interface\\Buttons\\UI-Quickslot2" }, { "Interface\\Buttons\\UI-Quickslot-Depress" },
        { "Interface\\Buttons\\UI-ActionButton-Border" }, { "Interface\\Buttons\\CheckButtonHilight" },
        { "Interface\\Buttons\\UI-GroupLoot-Pass-Up" },
        { "Interface\\Minimap\\Tracking\\Mailbox" },
        { "Interface\\TargetingFrame\\UI-StatusBar" },
        { "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" }, { "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" },
        { "Interface\\MoneyFrame\\UI-GoldIcon" },
        { "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up" }, { "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down" },
        { "Interface\\CharacterFrame\\TempPortraitAlphaMask" },
        { "Interface\\CastingBar\\UI-CastingBar-Border" },
        { "Interface\\Common\\Indicator-Red" }, { "Interface\\Common\\Indicator-Green" },
        { "Interface\\Icons\\INV_Misc_QuestionMark" },                                    -- Core.ICON_FALLBACK
        { "Interface\\Common\\Indicator-Yellow", optional = true },                      -- MapPins (sonst Fragezeichen)
        { "Interface\\Buttons\\UI-OptionsButton", optional = true },                     -- Zahnrad-Rückfall
        { "Interface\\SpellBook\\SpellBook-SkillLineTab", optional = true },             -- Seitenreiter ohne Vorlage
        { "Interface\\Buttons\\UI-CheckBox-Up", optional = true },                       -- Häkchen ohne Vorlage
        { "Interface\\Buttons\\UI-CheckBox-Down", optional = true },
        { "Interface\\Buttons\\UI-CheckBox-Highlight", optional = true },
        { "Interface\\Buttons\\UI-CheckBox-Check", optional = true },
        { "Interface\\Buttons\\UI-CheckBox-Check-Disabled", optional = true },
    },
    apis = {
        -- Grundlage
        { "CreateFrame" }, { "hooksecurefunc" }, { "C_Timer.After" }, { "GetTime" }, { "InCombatLockdown" },
        { "StaticPopup_Show" }, { "GameTooltip" }, { "UIParent" }, { "SlashCmdList" },
        { "issecretvalue", optional = true }, { "canaccessvalue", optional = true }, { "debugprofilestop", optional = true },
        { "issecurevariable", optional = true },   -- Taint-Suche (TaintScan.lua); ohne sie meldet der Knopf „nicht verfügbar“
        { "C_XMLUtil.GetTemplateInfo", optional = true }, { "C_Texture.GetAtlasInfo", optional = true },
        -- Einstellungen
        { "Settings.RegisterVerticalLayoutCategory" }, { "Settings.RegisterAddOnSetting" }, { "Settings.RegisterAddOnCategory" },
        { "Settings.CreateCheckbox" }, { "Settings.OpenToCategory" },
        { "Settings.RegisterVerticalLayoutSubcategory", optional = true }, { "Settings.RegisterCanvasLayoutSubcategory", optional = true },
        { "Settings.RegisterProxySetting", optional = true }, { "Settings.CreateSlider", optional = true },
        { "Settings.CreateSliderOptions", optional = true }, { "Settings.CreateControlTextContainer", optional = true },
        { "CreateSettings" .. "ButtonInitializer" }, { "CreateSettingsListSectionHeaderInitializer" },   -- (Regel 16 des Lints: Name, kein Aufruf)
        { "Settings.CreateSettingInitializer", optional = true }, { "SettingsInbound.RepairDisplay", optional = true },
        { "SettingsPanel", optional = true },
        -- Addons, CVars
        { "C_AddOns.IsAddOnLoaded" }, { "C_AddOns.GetAddOnMetadata" }, { "C_AddOns.DoesAddOnExist", optional = true },
        { "C_CVar.GetCVar", optional = true }, { "C_CVar.GetCVarDefault", optional = true },
        -- Tooltip
        { "TooltipDataProcessor.AddTooltipPostCall" }, { "Enum.TooltipDataType" }, { "C_TooltipInfo.GetUnit", optional = true },
        -- Gegenstände, Taschen
        { "C_Item.GetItemInfo" }, { "C_Item.GetItemInfoInstant" }, { "C_Item.GetItemCount", optional = true },
        { "C_Item.RequestLoadItemDataByID", optional = true }, { "C_Item.GetDetailedItemLevelInfo", optional = true },
        { "C_Container.GetContainerNumSlots" }, { "C_Container.GetContainerItemInfo" },
        { "C_Container.GetContainerNumFreeSlots", optional = true }, { "C_Bank.FetchPurchasedBankTabIDs", optional = true },
        -- Zauber, Aktionsplätze, Auren
        { "C_Spell.GetSpellName", optional = true }, { "C_Spell.GetSpellInfo", optional = true },
        { "C_Spell.GetSpellCooldown", optional = true }, { "C_SpellBook.IsSpellKnown", optional = true },
        { "C_SpellBook.IsSpellInSpellBook", optional = true }, { "C_ActionBar.GetActionText", optional = true },
        { "C_ActionBar.GetActionCooldown", optional = true }, { "GetActionInfo" },
        { "C_UnitAuras.GetAuraDataByIndex", optional = true },
        -- Karte, Kontakte, Namen
        { "C_Map.GetBestMapForUnit" }, { "C_Map.GetMapInfo" }, { "C_Map.GetPlayerMapPosition", optional = true },
        { "C_FriendList.GetNumFriends", optional = true }, { "C_BattleNet.GetFriendAccountInfo", optional = true },
        { "RegionalUniqueNamesEnabled", optional = true }, { "UnitNameUnmodified", optional = true },
        { "C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator", optional = true },
        -- Post, Auktionshaus, Berufe, Sperren, Betrachten
        { "SendMail" }, { "GetInboxHeaderInfo" }, { "SetSendMailMoney" }, { "C_Mail.IsCommandPending", optional = true },
        { "C_AuctionHouse.GetBrowseResults", optional = true }, { "C_AuctionHouse.ReplicateItems", optional = true },
        { "GetProfessions", optional = true }, { "C_TradeSkillUI.GetRecipeSchematic", optional = true },
        { "RequestRaidInfo", optional = true }, { "GetSavedInstanceInfo", optional = true },
        { "NotifyInspect", optional = true }, { "C_PaperDollInfo.GetInspectItemLevel", optional = true },
        { "C_PaperDollInfo.GetTemporaryEnchantmentInfo", optional = true },
        { "C_SpecializationInfo.GetInspectSpecialization", optional = true },
        { "C_AutoComplete.GetAutoCompleteRealms", optional = true },
        { "C_CurrencyInfo.GetCurrencyInfo", optional = true },
        -- Bearbeitungsmodus (nur zuhören)
        { "EventRegistry.RegisterCallback", optional = true }, { "EditModeManagerFrame", optional = true },
        -- Gruppen- und Raidrahmen (GroupFrames.lua: nur zuhören und lesen)
        { "CompactUnitFrame_SetUnit", optional = true }, { "PartyFrame.PartyMemberFramePool", optional = true },
        { "PartyFrame.UpdatePartyFrames", optional = true }, { "EditModeManagerFrame.UseRaidStylePartyFrames", optional = true },
        -- Klick-Zauber (ClickBindings.lua: lesen, schreiben nur außerhalb des Kampfes, Fenster öffnen)
        { "C_ClickBindings.GetProfileInfo", optional = true }, { "C_ClickBindings.SetProfileByInfo", optional = true },
        -- Umschalttasten: heutige Fassung global (InputDocumentation.lua); C_ClickBindings.GetStringFromModifiers ist nur
        -- noch Blizzards Hülle aus Blizzard_Deprecated, in ClickBindings.lua der Rückfall (P3-ezCore-10)
        { "GetStringFromModifiers", optional = true }, { "C_ClickBindings.CanSpellBeClickBound", optional = true },
        { "ToggleClickBindingFrame", optional = true },
    },
}

local holder   -- versteckter Elternrahmen für Probe-Rahmen (nur ohne C_XMLUtil.GetTemplateInfo)

-- Gibt es die Vorlage? Zuerst Blizzards Auskunft, sonst ein Probe-Rahmen (unsichtbar, bleibt versteckt liegen).
function Core.TemplateExists(frameType, name)
    if type(name) ~= "string" or name == "" then return false end
    local xml = rawget(_G, "C_XMLUtil")
    if type(xml) == "table" and type(xml.GetTemplateInfo) == "function" then
        local ok, info = pcall(xml.GetTemplateInfo, name)
        if ok then return info ~= nil end
    end
    if type(CreateFrame) ~= "function" then return false end
    if not holder then
        holder = CreateFrame("Frame")
        holder:Hide()
    end
    local ok, frame = pcall(CreateFrame, frameType or "Frame", nil, holder, name)
    if ok and type(frame) == "table" then
        if frame.Hide then pcall(frame.Hide, frame) end
        return true
    end
    return false
end

-- „C_Item.GetItemInfo“ → gibt es den Namen (Funktion oder Tabelle)?
function Core.GlobalExists(path)
    if type(path) ~= "string" or path == "" then return false end
    local value = _G
    for part in path:gmatch("[^%.]+") do
        if type(value) ~= "table" then return false end
        local ok, nextValue = pcall(function() return value == _G and rawget(_G, part) or value[part] end)
        if not ok or nextValue == nil then return false end
        value = nextValue
    end
    return true
end

---------------------------------------------------------------------------
-- Selbsttest der Module: Anmeldung und Daten-Zeilen (bis Welle 11 SelfTests.lua; EC-36)
---------------------------------------------------------------------------

local Spells = Core.Spells
--[[
    Selbsttest der Module (/ez test): Core.AddSelfTest(owner, fn, key)
      key (freiwillig) unterscheidet mehrere Anmeldungen desselben Besitzers; ohne key ersetzt eine neue die alte.

      fn() → { { kind = "spell" | "item" | …, name = Text, there = bool, optional = bool } … }
      Core.SelfTest() ruft nach den eigenen Prüfungen (Vorlagen, Atlanten, APIs) jede angemeldete Funktion geschützt
      und zählt ihre Einträge genauso: checked, ok, missing { kind, name, optional, owner }, required; extra nennt,
      wie viele der geprüften Einträge von Modulen stammen. Ein Fehler in einer Funktion bricht den Selbsttest
      nicht ab (er landet im Fehler-Log des Moduls).
      Core.SelfTestOwners() → { owner … } in der Reihenfolge der Anmeldung.

    ezCore meldet selbst an: jede Zauber-ID aus Spells.BUFFS und Spells.FAMILIES (optional – eine ID, die dieser
    Client nicht kennt, steht dann in der Fehlerliste). ezCombat meldet die Zauber-IDs seiner Rotationen an.

    Bis Welle 11 eigene Datei SelfTests.lua, die Core.SelfTest umhüllte; seit EC-36 steht alles hier und
    Core.SelfTest ruft die Anmeldungen direkt (Core.SELFTEST, SelfTestLines, RunSelfTest unverändert).

    Daten-Zeilen (DG-45, docs/datengrundlage.md 3.4): „ist die Funktion da?“ beantwortet nicht „liefert sie Daten?“.
    Ein Eintrag mit kind = "data" ist eine Beobachtung, kein Mangel – er zählt nicht zu checked/missing, sondern steht
    in result.data und erscheint als Zeile „Daten: <Name> – n Einträge / leer / fehlt / hier nicht prüfbar (Grund)“:
      { kind = "data", name = Text, state = "count" | "empty" | "missing" | "na" | "text", count = Zahl, note = Text }
        "na" = hier nicht prüfbar: die Probe hängt am Ort oder an einem offenen Fenster (Eingänge der aktuellen Karte,
        Wachen-Punkt, Händler) oder die Antwort ist gesperrt – sonst wiederholt sich der Fehlschluss „leer“.
        "text" = eine Auskunft, die keine Liste ist (ja/nein, Form einer GUID, Zustand einer Quelle).
      Core.SelfTestData(name, wert, note)   → Eintrag aus einem Wert: Tabelle und Zahl werden gezählt, nil und 0 sind
                                              „leer“, ein gesperrter Wert ist „hier nicht prüfbar (gesperrt)“ – er wird
                                              nur erkannt, nie verglichen
      Core.SelfTestCall(name, "Pfad", …)    → ruft die Client-Funktion geschützt: fehlt sie, „fehlt“; wirft sie, „hier
                                              nicht prüfbar (Fehler)“; sonst Core.SelfTestData mit der ersten Rückgabe
      Core.SelfTestNA(name, grund)          → Eintrag „hier nicht prüfbar (grund)“
      Core.SelfTestDataLine(eintrag)        → die Zeile
    ezCore meldet die Client-Quellen aus der Datengrundlage und je angebundener Quelle (Core.Sources.List) den Zustand an.
]]

local tests, owners, order = {}, {}, {}   -- tests[id] = { owner, fn }; order = ids in der Reihenfolge der Anmeldung

function Core.AddSelfTest(owner, fn, key)
    if type(fn) ~= "function" then return false end
    owner = type(owner) == "string" and owner ~= "" and owner or "?"
    local id = owner
    if type(key) == "string" and key ~= "" then id = owner .. "\031" .. key end
    if not tests[id] then
        order[#order + 1] = id
        local known = false
        for _, name in ipairs(owners) do if name == owner then known = true end end
        if not known then owners[#owners + 1] = owner end
    end
    tests[id] = { owner = owner, fn = fn }
    return true
end

function Core.SelfTestOwners()
    local list = {}
    for i, owner in ipairs(owners) do list[i] = owner end
    return list
end

---------------------------------------------------------------------------
-- Daten-Zeilen
---------------------------------------------------------------------------

local DATA_STATES = { count = true, empty = true, missing = true, na = true, text = true }

function Core.SelfTestNA(name, reason)
    return { kind = "data", name = name, state = "na", note = reason }
end

-- Zahl der Einträge einer Tabelle: Listenlänge, sonst die Zahl der Schlüssel (geschützt – fremde Tabellen können werfen).
local function CountEntries(value)
    local ok, n = pcall(function()
        local size = #value
        if size > 0 then return size end
        local keys = 0
        for _ in pairs(value) do keys = keys + 1 end
        return keys
    end)
    return ok and n or nil
end

function Core.SelfTestData(name, value, note)
    local entry = { kind = "data", name = name, note = note }
    if Core.IsSecret(value) then
        entry.state, entry.note = "na", L.SELFTEST_DATA_LOCKED
    elseif value == nil then
        entry.state = "empty"
    elseif type(value) == "number" then
        entry.state, entry.count = value > 0 and "count" or "empty", value
    elseif type(value) == "table" then
        local n = CountEntries(value)
        if n == nil then
            entry.state, entry.note = "na", L.SELFTEST_DATA_ERROR
        else
            entry.state, entry.count = n > 0 and "count" or "empty", n
        end
    elseif type(value) == "boolean" then
        entry.state, entry.note = "text", value and L.YES or L.NO
    else
        entry.state, entry.note = "text", tostring(value)
    end
    return entry
end

-- "C_Item.GetItemInfo" → Funktion oder nil
local function ResolveFunction(path)
    local value = _G
    for part in tostring(path):gmatch("[^%.]+") do
        if type(value) ~= "table" then return nil end
        value = value == _G and rawget(_G, part) or Core.Peek(value, part)
        if value == nil then return nil end
    end
    return type(value) == "function" and value or nil
end

-- → Eintrag, alle Rückgaben (für Proben, die mehr als den ersten Wert brauchen; nil bei „fehlt“ oder Fehler)
function Core.SelfTestCall(name, path, ...)
    local fn = ResolveFunction(path)
    if not fn then return { kind = "data", name = name, state = "missing" } end
    local results = { pcall(fn, ...) }
    if not results[1] then return Core.SelfTestNA(name, L.SELFTEST_DATA_ERROR) end
    return Core.SelfTestData(name, results[2]), results
end

function Core.SelfTestDataLine(entry)
    if type(entry) ~= "table" then return nil end
    local text
    if entry.state == "count" then
        text = Core.Plural(entry.count, L.SELFTEST_DATA_ONE, L.SELFTEST_DATA_MANY)
    elseif entry.state == "text" then
        text = tostring(entry.note or "?")
    else
        text = L["SELFTEST_DATA_" .. tostring(entry.state)]
    end
    if entry.state ~= "text" and type(entry.note) == "string" and entry.note ~= "" then
        text = text .. " (" .. entry.note .. ")"
    end
    return L.SELFTEST_DATA:format(tostring(entry.name), text)
end

-- Einträge der angemeldeten Funktionen in ein Ergebnis von Core.SelfTest zählen. Melden zwei Anmeldungen denselben
-- Eintrag (gleiche Art, gleicher Name – etwa ezCore und ezHeal dieselbe Zauber-ID „Segen der Rettung (1038)“), zählt
-- er nur einmal (Fehlerliste des Nutzers vom 15.11.2026: 1038, 19977 und 20911 standen doppelt). Verlangt ihn eine
-- der Anmeldungen ausdrücklich (nicht optional), gilt er als verlangt.
local function Extend(result)
    result.extra = 0
    result.data = {}
    local seen = {}   -- ["Art\031Name"] = true (vorhanden) bzw. der Eintrag in result.missing
    for _, id in ipairs(order) do
        local owner = tests[id].owner
        local ok, list = pcall(tests[id].fn)
        if not ok then
            Core.Error(owner, list, "selfTest")
        elseif type(list) == "table" then
            for _, entry in ipairs(list) do
                if type(entry) == "table" and entry.kind == "data" then
                    -- Beobachtung, kein Mangel: eigene Liste, zählt nicht mit
                    if not Core.IsSecret(entry.name) and entry.name ~= nil and DATA_STATES[entry.state] then
                        result.data[#result.data + 1] = { name = tostring(entry.name), state = entry.state,
                            count = Core.Num(entry.count), note = Core.Plain(entry.note), owner = owner }
                    end
                elseif type(entry) == "table" and not Core.IsSecret(entry.name) and entry.name ~= nil then
                    local kind, name = tostring(entry.kind or "api"), tostring(entry.name)
                    local key = kind .. "\031" .. name
                    local before = seen[key]
                    if before == nil then
                        result.checked = result.checked + 1
                        result.extra = result.extra + 1
                        if entry.there then
                            result.ok = result.ok + 1
                            seen[key] = true
                        else
                            local optional = entry.optional == true
                            local missing = { kind = kind, name = name, optional = optional, owner = owner }
                            result.missing[#result.missing + 1] = missing
                            seen[key] = missing
                            if not optional then result.required = result.required + 1 end
                        end
                    elseif type(before) == "table" and before.optional and not entry.there and entry.optional ~= true then
                        before.optional = false
                        result.required = result.required + 1
                    end
                end
            end
        end
    end
    return result
end


local lastResult

function Core.SelfTest()
    local result = { t = time and time() or 0, checked = 0, ok = 0, missing = {}, required = 0 }
    local function Note(kind, name, there, optional)
        result.checked = result.checked + 1
        if there then
            result.ok = result.ok + 1
        else
            result.missing[#result.missing + 1] = { kind = kind, name = name, optional = optional == true }
            if not optional then result.required = result.required + 1 end
        end
    end
    for _, entry in ipairs(Core.SELFTEST.templates) do
        Note("template", entry[2], Core.TemplateExists(entry[1], entry[2]), entry.optional)
    end
    for _, entry in ipairs(Core.SELFTEST.atlases) do
        Note("atlas", entry[1], Core.AtlasExists(entry[1]), entry.optional)
    end
    for _, entry in ipairs(Core.SELFTEST.files or {}) do
        Note("file", entry[1], Core.KnownFile(entry[1]), entry.optional)
    end
    for _, entry in ipairs(Core.SELFTEST.apis) do
        Note("api", entry[1], Core.GlobalExists(entry[1]), entry.optional)
    end
    Extend(result)          -- Einträge der angemeldeten Module (Core.AddSelfTest)
    lastResult = result
    return result
end

function Core.SelfTestResult() return lastResult end

function Core.SelfTestLines()
    local r = lastResult
    if not r then return nil end
    local lines = { L.SELFTEST_HEAD:format(Core.DateText(r.t, "long"), r.checked, #r.missing, r.required) }
    for _, m in ipairs(r.missing) do
        lines[#lines + 1] = (m.optional and L.SELFTEST_MISSING_OPTIONAL or L.SELFTEST_MISSING):format(L["SELFTEST_KIND_" .. m.kind] or m.kind, m.name)
    end
    if #r.missing == 0 then lines[#lines + 1] = L.SELFTEST_ALL_OK end
    -- Daten-Zeilen (DG-45, oben): Beobachtungen „liefert die Funktion Daten?“, kein Mangel
    if type(r.data) == "table" and #r.data > 0 and Core.SelfTestDataLine then
        lines[#lines + 1] = L.SELFTEST_DATA_HEAD
        for _, entry in ipairs(r.data) do lines[#lines + 1] = Core.SelfTestDataLine(entry) end
    end
    return lines
end

-- Knopf und „/ez test“: prüfen (im Kampf erst danach), im Chat melden, Fehlerliste zum Kopieren zeigen.
function Core.RunSelfTest(quiet)
    local result
    local ran = Core.AfterCombat(function()
        result = Core.SelfTest()
        if quiet then return end
        local text = #result.missing == 0 and L.SELFTEST_DONE_OK:format(result.checked)
            or L.SELFTEST_DONE:format(result.checked, #result.missing, result.required)
        if type(result.data) == "table" and #result.data > 0 then text = text .. " " .. L.SELFTEST_DATA_DONE:format(#result.data) end
        ns.Print(text)      -- eine Zeile, die Einzelheiten stehen in der Fehlerliste
        if Core.ShowErrorList then Core.ShowErrorList() end
    end, "ezCore.selfTest", ADDON)
    if not ran and not quiet then ns.Print(L.SELFTEST_COMBAT) end
    return result
end

---------------------------------------------------------------------------
-- Anmeldungen von ezCore selbst
---------------------------------------------------------------------------

-- ezCore: Kennt dieser Client die Zauber-IDs des Klassen-Wissens?
Core.AddSelfTest("ezCore", function()
    local list, seen = {}, {}
    local function Add(id)
        if seen[id] then return end
        seen[id] = true
        list[#list + 1] = { kind = "spell", name = ("%s (%d)"):format(Spells.Name(id) or "?", id), there = Spells.Exists(id),
            optional = true }
    end
    for _, key in ipairs(Spells.BUFF_ORDER) do
        local d = Spells.BUFFS[key]
        for _, id in ipairs(d and d.spells or {}) do Add(id) end
        for _, id in ipairs(d and d.group or {}) do Add(id) end
    end
    local names = {}
    for name in pairs(Spells.FAMILIES) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        for _, id in ipairs(Spells.FAMILIES[name].spells) do Add(id) end
    end
    -- Welle 8: Heilen, Bannen, Wiederbeleben, Helfer, Gestalten und die Makro-Logik je Klasse
    local ids = {}
    local function Collect(t)
        for k, v in pairs(t or {}) do
            if type(v) == "table" then Collect(v) elseif type(v) == "number" and type(k) == "number" then ids[v] = true end
        end
    end
    Collect(Spells.HEALS)
    Collect(Spells.DISPELS)
    Collect(Spells.RESURRECTS)
    Collect(Spells.HELPERS)
    Collect(Spells.SELF_HELPERS)
    for _, list in pairs(Spells.RESCUES or {}) do
        for _, entry in ipairs(list) do ids[entry.id] = true end
    end
    for id in pairs(Spells.FORM_IDS or {}) do ids[id] = true end
    for id in pairs(Spells.MacroSpells and Spells.MacroSpells() or {}) do ids[id] = true end
    local sorted = {}
    for id in pairs(ids) do sorted[#sorted + 1] = id end
    table.sort(sorted)
    for _, id in ipairs(sorted) do Add(id) end
    return list
end)

---------------------------------------------------------------------------
-- ezCore: Daten-Zeilen der Client-Quellen (DG-45; Liste aus docs/datengrundlage.md 3.3 und 3.4). Jede Probe liest
-- nur, ruft geschützt und zeigt Zahlen – nie Namen, nie eine ganze GUID. Ortsgebundenes sagt „hier nicht prüfbar“.
---------------------------------------------------------------------------

-- Ein Rezept eines Berufs, den der Charakter nicht hat und dessen Fenster nicht offen ist: drei Hauptberufe, höchstens zwei
-- hat er (2963 Leinenstoffballen, 2149 Handgefertigte Lederstiefel, 2329 Elixier der Löwenstärke; alle im Build). Bis
-- 24.11.2026 stand hier 2330 (Schwacher Heiltrank) – das gibt es auf Forever nicht (SpellName): die Antworten darauf
-- belegen nichts (docs/datengrundlage.md 3.3). → Rezept, Fertigkeitslinie
local FOREIGN = { { 2963, 197 }, { 2149, 165 }, { 2329, 171 } }
function Core.ForeignRecipe()
    local own = {}
    local P = Core.Professions
    for _, e in ipairs(P and P.Read and P.Read() or {}) do if e.line then own[e.line] = true end end
    local info = Core.Call(Core.Peek(rawget(_G, "C_TradeSkillUI"), "GetBaseProfessionInfo"))
    local open = type(info) == "table" and not Core.IsSecret(info) and Core.Num(Core.Peek(info, "professionID"))
    if open then own[open] = true end
    for _, e in ipairs(FOREIGN) do
        if not own[e[2]] then return e[1], e[2] end
    end
    return FOREIGN[1][1], FOREIGN[1][2]
end

local function Shown(name)
    local frame = rawget(_G, name)
    local isShown = Core.Peek(frame, "IsShown")
    if type(isShown) ~= "function" then return false end
    local ok, shown = pcall(isShown, frame)
    return ok and Core.Bool(shown, false)
end

local function CurrentMap()
    local api = rawget(_G, "C_Map")
    return Core.Num(Core.Call(Core.Peek(api, "GetBestMapForUnit"), "player"))
end

Core.AddSelfTest("ezCore", function()
    local list = {}
    local function Add(entry) list[#list + 1] = entry end
    local function Label(key, ...) return L["SELFTEST_D_" .. key]:format(...) end

    -- Buff-Gruppen und Zauber je Stufe
    Add(Core.SelfTestCall(Label("groupBuffs"), "C_CooldownViewer.GetGroupBuffItems"))
    local level = Core.PlayerLevel() or 1
    Add(Core.SelfTestCall(Label("levelSpells", level + 2), "C_SpellBook.GetCurrentLevelSpells", level + 2))
    -- Begleiter-Fähigkeiten (DG-46): Zahl der Zauber im Begleiter-Zauberbuch (ohne Begleiter: leer)
    Add(Core.SelfTestCall(Label("petSpells"), "C_SpellBook.HasPetSpells"))

    -- Rezepte ohne offenes Berufefenster
    local window = Shown("ProfessionsFrame") or Shown("TradeSkillFrame")
    local RECIPE = Core.ForeignRecipe()
    local output, results = Core.SelfTestCall(Label("recipeOutput"), "C_TradeSkillUI.GetRecipeOutputItemData", RECIPE)
    if results then
        local data = results[2]
        local hasItem = not Core.IsSecret(data) and (Core.Num(Core.Peek(data, "itemID")) or Core.Plain(Core.Peek(data, "hyperlink"))) ~= nil
        if not Core.IsSecret(data) then output = Core.SelfTestData(Label("recipeOutput"), hasItem and 1 or nil) end
    end
    if window then output.note = L.SELFTEST_NOTE_PROFESSION_OPEN end
    Add(output)
    local schematic, schematicResults = Core.SelfTestCall(Label("recipeSchematic"), "C_TradeSkillUI.GetRecipeSchematic", RECIPE, false)
    if schematicResults and not Core.IsSecret(schematicResults[2]) then
        schematic = Core.SelfTestData(Label("recipeSchematic"), Core.Peek(schematicResults[2], "reagentSlotSchematics"))
    end
    if window then schematic.note = L.SELFTEST_NOTE_PROFESSION_OPEN end
    Add(schematic)

    -- Dungeonführer
    Add(Core.SelfTestCall(Label("journalTiers"), "EJ_GetNumTiers"))

    -- Plunder verkaufen: nur am offenen Händler
    if Shown("MerchantFrame") then
        Add(Core.SelfTestCall(Label("junkItems"), "C_MerchantFrame.GetNumJunkItems"))
        Add(Core.SelfTestCall(Label("junkEnabled"), "C_MerchantFrame.IsSellAllJunkEnabled"))
    else
        Add(Core.SelfTestNA(Label("junkItems"), L.SELFTEST_NA_MERCHANT))
    end

    -- Karte: Wachen-Punkt, Dungeon-Eingänge, Zonenstufen – alles am Ort
    local map = CurrentMap()
    if not map then
        Add(Core.SelfTestNA(Label("guardPoi"), L.SELFTEST_NA_NOMAP))
        Add(Core.SelfTestNA(Label("entrances"), L.SELFTEST_NA_NOMAP))
        Add(Core.SelfTestNA(Label("mapLevels"), L.SELFTEST_NA_NOMAP))
    else
        local poi = Core.SelfTestCall(Label("guardPoi"), "C_GossipInfo.GetPoiForUiMapID", map)
        if poi.state == "empty" then poi = Core.SelfTestNA(Label("guardPoi"), L.SELFTEST_NA_GUARD) end
        if poi.state == "count" then poi.count = 1 end      -- die Rückgabe ist die Nummer des Punkts, keine Anzahl
        Add(poi)
        local entrances = Core.SelfTestCall(Label("entrances"), "C_EncounterJournal.GetDungeonEntrancesForMap", map)
        if entrances.state == "empty" then entrances = Core.SelfTestNA(Label("entrances"), L.SELFTEST_NA_MAP:format(map)) end
        Add(entrances)
        local levels, levelResults = Core.SelfTestCall(Label("mapLevels"), "C_Map.GetMapLevels", map)
        if levelResults then
            local low = Core.Num(levelResults[2])
            if Core.IsSecret(levelResults[2]) then
                levels = Core.SelfTestData(Label("mapLevels"), levelResults[2])
            elseif low and low > 0 then
                levels = { kind = "data", name = Label("mapLevels"), state = "text",
                    note = L.SELFTEST_LEVELS:format(low, Core.Num(levelResults[3]) or low) }
            else
                levels = Core.SelfTestNA(Label("mapLevels"), L.SELFTEST_NA_MAP:format(map))
            end
        end
        Add(levels)
    end

    -- Sammlungen: Haustiere (Spieltest: 0 Einträge), Herkunft eines Aussehens
    Add(Core.SelfTestCall(Label("pets"), "C_PetJournal.GetNumPets"))
    local sourceID
    local getLink, itemInfo = rawget(_G, "GetInventoryItemLink"), Core.Peek(rawget(_G, "C_TransmogCollection"), "GetItemInfo")
    for slot = 1, 19 do
        local link = Core.Plain(Core.Call(getLink, "player", slot))
        if type(link) == "string" and type(itemInfo) == "function" then
            local _, id = Core.Call(itemInfo, link)
            sourceID = Core.Num(id)
            if sourceID then break end
        end
    end
    if type(itemInfo) ~= "function" then
        Add({ kind = "data", name = Label("appearanceSource"), state = "missing" })
    elseif not sourceID then
        Add(Core.SelfTestNA(Label("appearanceSource"), L.SELFTEST_NA_NOITEM))
    else
        local source, sourceResults = Core.SelfTestCall(Label("appearanceSource"), "C_TransmogCollection.GetSourceInfo", sourceID)
        if sourceResults and not Core.IsSecret(sourceResults[2]) and type(sourceResults[2]) == "table" then
            local kind = Core.Num(Core.Peek(sourceResults[2], "sourceType"))
            source = { kind = "data", name = Label("appearanceSource"), state = kind and "text" or "empty",
                note = kind and L.SELFTEST_SOURCE_TYPE:format(kind) or nil }
        end
        Add(source)
        Add(Core.SelfTestCall(Label("appearanceDrops"), "C_TransmogCollection.GetAppearanceSourceDrops", sourceID))
    end

    -- Kampflog und Form der GUID (nur Art und Zahl der Teile – nie die GUID selbst)
    Add(Core.SelfTestCall(Label("combatLog"), "C_CombatLog.IsCombatLogRestricted"))
    local guid = Core.Call(rawget(_G, "UnitGUID"), "player")
    if Core.IsSecret(guid) then
        Add(Core.SelfTestData(Label("guid"), guid))
    elseif type(guid) == "string" and guid ~= "" then
        local parts = select(2, guid:gsub("%-", "")) + 1
        Add({ kind = "data", name = Label("guid"), state = "text", note = L.SELFTEST_GUID:format(guid:match("^([^%-]+)") or "?", parts) })
    else
        Add({ kind = "data", name = Label("guid"), state = "empty" })
    end
    -- Die offene Frage aus der Datengrundlage (3.3) betrifft die GUID eines Gegners: Blizzard verschleiert Teile –
    -- ist die NPC-Nummer (Feld 6) noch lesbar? Nur mit einem Ziel, das kein Spieler ist.
    if Core.UnitPresent("target") == true and Core.UnitIs("target") == false then
        local targetGuid = Core.Call(rawget(_G, "UnitGUID"), "target")
        if Core.IsSecret(targetGuid) then
            Add(Core.SelfTestData(Label("targetGuid"), targetGuid))
        elseif type(targetGuid) == "string" and targetGuid ~= "" then
            local parts = select(2, targetGuid:gsub("%-", "")) + 1
            Add({ kind = "data", name = Label("targetGuid"), state = "text", note = L.SELFTEST_GUID_NPC:format(
                targetGuid:match("^([^%-]+)") or "?", parts, Core.NpcID(targetGuid) and L.YES or L.NO) })
        else
            Add({ kind = "data", name = Label("targetGuid"), state = "empty" })
        end
    else
        Add(Core.SelfTestNA(Label("targetGuid"), L.SELFTEST_NA_TARGET))
    end

    -- Forever-Währungen ohne Beleg (PANEL-11, CharData.lua): kennt der Client die Nummer? Name aus dem Client.
    local currencies = Core.Currencies
    for _, id in ipairs(currencies and currencies.EXTRA or {}) do
        local info = currencies.Info and currencies.Info(id)
        local name = info and Core.Plain(info.name)
        if type(name) == "string" and name ~= "" then
            Add({ kind = "data", name = Label("currency", id), state = "text", note = name })
        else
            Add({ kind = "data", name = Label("currency", id), state = "missing" })
        end
    end

    -- angebundene Quellen (fremde Datenbanken, nur zur Laufzeit gefragt)
    local sources = Core.Sources
    if type(sources) == "table" and type(sources.List) == "function" then
        local ok, entries = pcall(sources.List)
        for _, entry in ipairs(ok and type(entries) == "table" and entries or {}) do
            local name = Label("source", tostring(entry.label or entry.key))
            if entry.status == "missing" then
                Add({ kind = "data", name = name, state = "missing" })
            elseif entry.status == "ok" then
                local note = L.SELFTEST_SOURCE_OK
                if (Core.Num(entry.skipped) or 0) > 0 then note = note .. ", " .. L.SOURCES_SKIPPED:format(entry.skipped) end
                Add({ kind = "data", name = name, state = "text", note = note })
            else
                Add({ kind = "data", name = name, state = "text",
                    note = entry.status == "error" and L.SOURCES_STATUS_ERROR or L.SOURCES_STATUS_SHAPE })
            end
        end
    end
    return list
end, "data")

-- DG-20: die Bücher-IDs (Collections.lua) gegen QuestieDB bzw. den Client bestätigen
if Core.Collections and Core.Collections.BookSelfTest then
    Core.AddSelfTest("ezCore", Core.Collections.BookSelfTest, "books")
end
