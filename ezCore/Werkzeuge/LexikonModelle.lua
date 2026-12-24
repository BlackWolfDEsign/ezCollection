local Core = ezCore

--[[
    Prüfschritt „lexmodell“ (24.12.2026): Warum hat ein Eintrag des Lexikons kein 3D-Modell? Rückfrage des Nutzers, wörtlich:
    „sichtbar lassen, aber es muss doch einen grund des fehlenden models geben?“ (ROADMAP-Index).

      /ez debug pruefe lexmodell                 die zuletzt angeklickten Einträge (Core.Lexicon.modelLog), im Kopierfenster
      /ez debug pruefe lexmodell alle            alle Kreaturen aus Spielzeugen, seltenen Gegnern, Haustieren und (Jäger)
                                                 zähmbaren Tieren, mit Kopierfenster; das Lexikon bleibt dabei offen
      /ez debug pruefe lexmodell stopp           bricht den Durchgang ab, mit dem Bericht bis dahin (ebenso Kampf und das
                                                 Schließen des Lexikons)
      /ez debug pruefe lexmodell spielzeuge | seltene | haustiere | tiere     nur diese

    Der Durchgang nutzt denselben Ladeweg wie das Lexikon (Core.Lexicon.LoadModel) in LM.SLOTS kleinen Modellrahmen am
    Lexikon, denn der Client lädt Modelle nur in sichtbaren Rahmen (Spieltest vom 22.12.2026: am unsichtbaren keine
    Modelldatei). Nur lesen: nichts gespeichert, nichts ausgeblendet. Ursachen siehe LoadModel (log.cause). Ob ein geladenes
    Modell auch im Bild steht (Kamera), kann kein Aufruf sagen – das sieht nur der Spieler. Ausgabe nur deutsch
    (Leitlinie 7, Ausnahme für Diagnose).
]]

local Debug, Lex = Core.Debug, Core.Lexicon
if not (Debug and Debug.AddCheck and Lex and Lex.LoadModel) then return end

local LM = {}
Core.LexikonModelle = LM
LM.SLOTS = 4                            -- vier Abfragen je Sekunde ohne Drosselung (Spieltest vom 22.12.2026)
LM.LONGEST = Lex.CREATURE_TRIES + Lex.MODEL_TRIES + 2       -- Sekunden je Kreatur, wenn erst spät oder nichts kommt
LM.WAIT = 60                            -- Sekunden, bis die Listen fertig sein müssen (Seltene Gegner laut Questie)
LM.CATS = { { key = "toys", arg = "spielzeuge", title = "Spielzeuge" }, { key = "rares", arg = "seltene", title = "Seltene Gegner" },
    { key = "pets", arg = "haustiere", title = "Haustiere" }, { key = "tame", arg = "tiere", title = "Zähmbare Tiere" } }
LM.CAUSES = { { "silent", "Server antwortet nicht" }, { "nodisplay", "Server antwortet, Client bekommt keine Anzeige-Nummer" },
    { "noload", "Anzeige-Nummer da, Modell lädt nicht" }, { "unknown", "nicht zu sagen (gesperrter Wert)" } }

local function Server(r)
    return r.direct and "Antwort sofort" or r.after and ("Antwort nach " .. Core.Seconds(r.after))
        or r.direct == false and "keine Antwort" or "nicht gefragt"
end
local function CauseTitle(cause)
    for _, c in ipairs(LM.CAUSES) do if c[1] == cause then return c[2] end end
    return "Grund unbekannt"
end

-- zuletzt angeklickte Einträge
function LM.Clicked(out)
    local list = Lex.modelLog or {}
    if #list == 0 then return out("Modelle", "noch keine – erst im Lexikon Einträge anklicken, je etwa 10 Sekunden warten") end
    local good, symbol = 0, 0
    for _, r in ipairs(list) do
        if r.shown then good = good + 1 end
        if r.symbol then symbol = symbol + 1 end
    end
    out("Modelle", ("%d angesehen, %d gezeigt, %d nur Symbol (die Kategorie nennt kein Modell)"):format(#list, good, symbol))
    for _, r in ipairs(list) do
        if not r.symbol then
            local state = r.shown and "gezeigt" or r.shown == false and ("KEIN MODELL: " .. CauseTitle(r.cause)) or "läuft noch oder abgebrochen"
            out(("%s %s %s"):format(tostring(r.cat), tostring(r.id), tostring(r.name or "")),
                ("%s; Kreatur %s, %s, Anzeige %s, Modelldatei %s, geladen %s, gewartet %s%s%s"):format(state, tostring(r.creature or "–"),
                    r.creature and Server(r) or "keine Kreatur", tostring(r.display or "keine"), tostring(r.file or "keine"),
                    r.loaded and "ja" or "nein", Core.Seconds(r.tries or 0),
                    r.again and (", noch einmal gesetzt nach " .. Core.Seconds(r.again)) or "",
                    r.byDisplay and (" über Anzeige %s"):format(tostring(r.byDisplay)) or ""))
        end
    end
end

local function Wanted(arg)
    local out = {}
    for _, cat in ipairs(LM.CATS) do
        local c = Lex.Spec(cat.key)
        if c and (arg == "alle" or arg == cat.arg) then out[#out + 1] = { cat = cat, c = c, on = not c.allowed or c.allowed() and true or false } end
    end
    return out
end

-- Kreaturen der Kategorien, jede einmal → { { cat, npc, e } … }, { [Kategorie] = was nicht geprüft wird } (24.12.2026,
-- Rückfrage: warum nur 11 Seltene und 8 Spielzeuge?)
function LM.Collect(arg)
    local list, seen, skipped = {}, {}, {}
    for _, w in ipairs(Wanted(arg)) do
        local key, c = w.cat.key, w.c
        local s = { off = not w.on, total = 0, refused = 0, internal = 0, twice = 0, other = 0, none = {},
            confirms = c.confirmed ~= nil }      -- „refused“ heißt dort: noch nicht als Wildtier bestätigt
        skipped[key] = s
        for _, e in ipairs(w.on and Lex.Entries(key) or {}) do
            s.total = s.total + 1
            local hidden = Lex.Hidden(key, e)
            local want = not hidden and c.model(e, true) or nil
            local npc = want and want.creature
            if hidden then s[hidden] = (s[hidden] or 0) + 1
            elseif not npc then
                if want and not want.icon then s.other = s.other + 1 else s.none[#s.none + 1] = tostring(e.name or e.id) end
            elseif seen[npc] then s.twice = s.twice + 1
            else
                seen[npc] = true
                list[#list + 1] = { cat = key, npc = npc, e = e }
            end
        end
        -- Stand laut Kategorie, sonst ihr Satz, warum noch nichts da ist („Entdecker-Wissen zeigen“ aus)
        for _, field in ipairs({ "status", "soon" }) do
            local ok, text = true, c[field]
            if type(text) == "function" then ok, text = pcall(text) end
            if not s.status and ok and type(text) == "string" and not Core.IsSecret(text) and text ~= "" then s.status = text end
        end
    end
    return list, skipped
end

-- was nicht geprüft wurde, eine Zeile je Grund
local function SkippedLines(lines, s)
    if s.off then lines[#lines + 1] = "- Kategorie aus oder nicht für diese Klasse" return end
    if s.unfinished then lines[#lines + 1] = "- Liste war noch nicht fertig, es fehlen Einträge" end
    if s.status then lines[#lines + 1] = "- Stand der Liste: " .. s.status end
    for _, x in ipairs({ { s.refused, s.confirms and "noch nicht vom Server als Wildtier bestätigt" or "kennt der Server nicht (Gegenstand)" }, { s.internal, "interner Name" },
        { s.twice, "Kreatur schon bei einem anderen Eintrag geprüft" }, { s.other, "Modell ohne Kreatur (Gegenstand oder Anzeige)" } }) do
        if x[1] > 0 then lines[#lines + 1] = ("- nicht geprüft, %s: %d"):format(x[2], x[1]) end
    end
    if #s.none > 0 then lines[#lines + 1] = ("- ohne Modell laut Kategorie: %d (%s)"):format(#s.none, table.concat(s.none, ", ")) end
end

-- Bericht: je Kategorie die Zahlen je Ursache, darunter die Einträge ohne Modell
function LM.Report(run)
    local info = rawget(_G, "GetBuildInfo")
    local okBuild, _, build = pcall(info or function() end)
    local lines = { ("EZMODELL2;Build %s;%s;%d von %d geprüft"):format(tostring(okBuild and Core.Plain(build) or "?"),
        tostring(Core.Call(rawget(_G, "GetLocale")) or "?"), run.done, #run.list) }
    for _, cat in ipairs(LM.CATS) do
        local n, good, late, byDisplay, count = 0, 0, 0, {}, {}
        local s = run.skipped and run.skipped[cat.key]
        for _, x in ipairs(run.list) do
            if x.cat == cat.key and x.log then
                n = n + 1
                if x.log.shown then
                    good = good + 1
                    if x.log.after then late = late + 1 end
                    if x.log.byDisplay then byDisplay[#byDisplay + 1] = ("%d über %s"):format(x.npc, tostring(x.log.byDisplay)) end
                else
                    count[x.log.cause or "unknown"] = (count[x.log.cause or "unknown"] or 0) + 1
                end
            end
        end
        if n > 0 or s then
            lines[#lines + 1] = ""
            lines[#lines + 1] = ("%s: %s%d geprüft, %d mit Modell (%d erst nach der Antwort, %d über die Anzeige-Nummer)"):format(cat.title,
                s and (s.total .. " Einträge, ") or "", n, good, late, #byDisplay)
            if s then SkippedLines(lines, s) end
            if #byDisplay > 0 then lines[#lines + 1] = "- über die Anzeige-Nummer: " .. table.concat(byDisplay, ", ") end
            for _, c in ipairs(LM.CAUSES) do
                if count[c[1]] then
                    lines[#lines + 1] = ("- %s: %d"):format(c[2], count[c[1]])
                    for _, x in ipairs(run.list) do
                        if x.cat == cat.key and x.log and not x.log.shown and (x.log.cause or "unknown") == c[1] then
                            lines[#lines + 1] = ("%d;%s;Anzeige %s;%s;%s"):format(x.npc, Server(x.log), tostring(x.log.display or "keine"),
                                (x.e.seen or x.e.tamed) and "selbst gesehen" or "nicht gesehen", tostring(x.e.name or "?"))
                        end
                    end
                end
            end
        end
    end
    return table.concat(lines, "\n")
end

local slots, current = {}, nil
local function Slot(i)
    if slots[i] == nil then
        local ok, m = pcall(CreateFrame, "PlayerModel", nil, Lex.ui.body)
        slots[i] = ok and m or false
        if slots[i] then
            m:SetSize(20, 20)
            m:SetPoint("BOTTOMLEFT", Lex.ui.body, "BOTTOMLEFT", 6 + (i - 1) * 22, 6)
            if m.HookScript then pcall(m.HookScript, m, "OnModelLoaded", Lex.ModelLoaded) end
        end
    end
    return slots[i] or nil
end

function LM.Stop(run, why)
    if current ~= run then return end
    current = nil
    for _, m in pairs(slots) do if m then m.ezRun = (m.ezRun or 0) + 1 m:Hide() end end
    local text = LM.Report(run)
    -- nie im Kampf: das Eingabefeld finge die Tasten ab
    if Core.TextDialog then
        Core.AfterCombat(function() Core.TextDialog({ title = "Lexikon: Einträge ohne 3D-Modell", owner = Core.name, readOnly = true, select = true, text = text,
            hint = (why and (why .. " ") or "") .. "Alles markieren, mit Strg+C kopieren und in den Chat mit Claude einfügen." }) end, "lexmodell")
    end
    return text
end

-- → true | false, Grund
function LM.Start(out, arg)
    if current then out("Durchgang", "läuft schon – /ez debug pruefe lexmodell stopp bricht ab") return false, "running" end
    local body = Lex.ui.body
    if not (body and body.IsVisible and body:IsVisible()) then
        out("Durchgang", "erst das Lexikon öffnen (Sammlungen » Lexikon) und offen lassen, dann noch einmal")
        return false, "closed"
    end
    local run = { list = {}, at = 0, done = 0 }
    current = run
    local function Closed() LM.Stop(run, "Abgebrochen, weil das Lexikon zu ging.") end
    local nextStep
    local function Next(i)
        if current ~= run then return end
        -- im Kampf gesperrte Werte verfälschten den Bericht
        if Core.InCombat() then return LM.Stop(run, "Abgebrochen, weil ein Kampf begann.") end
        local m = Slot(i)                          -- erst der Rahmen, dann die nächste Kreatur
        local x = m and run.list[run.at + 1]
        if not x then
            if run.done >= #run.list then LM.Stop(run) end
            return
        end
        run.at = run.at + 1
        local log = {}
        Lex.LoadModel(m, { want = { creature = x.npc }, log = log, closed = Closed, done = function()
            if current ~= run then return end
            x.log, run.done = log, run.done + 1
            if run.done % nextStep == 0 and run.done < #run.list then out("Durchgang", ("%d von %d"):format(run.done, #run.list)) end
            Next(i)
        end })
    end
    local function Begin(unfinished)
        run.list, run.skipped = LM.Collect(arg)
        for key in pairs(unfinished) do if run.skipped and run.skipped[key] then run.skipped[key].unfinished = true end end
        if #run.list == 0 then return LM.Stop(run, "Keine Kreaturen in dieser Auswahl.") end
        if not Slot(1) then current = nil return out("Durchgang", "kein Modellrahmen (PlayerModel fehlt)") end
        nextStep = math.max(1, math.floor(#run.list / 4))
        out("Durchgang", ("%d Kreaturen, %d zugleich – etwa %s bis %s. Lexikon offen lassen, danach öffnet sich ein Kopierfenster."):format(#run.list,
            LM.SLOTS, Core.Duration(math.ceil(#run.list / LM.SLOTS)), Core.Duration(math.ceil(#run.list / LM.SLOTS) * LM.LONGEST)))
        for i = 1, LM.SLOTS do Next(i) end
    end
    -- erst die Listen: „Seltene Gegner“ laut Questie entsteht in Scheiben und nur, wenn sie jemand abruft (Bericht vom
    -- 24.12.2026: nur 11 geprüft)
    local timer = rawget(_G, "C_Timer")
    -- ein Fehler beim Sammeln darf den Prüfschritt nicht bis /reload sperren
    local function Guard(fn, n)
        if Core.Try(Core.name, "lexmodell", fn, n) or current ~= run then return end
        current = nil
        out("Durchgang", "abgebrochen, Fehler siehe /ez fehler")
    end
    local function Wait(n)
        if current ~= run then return end
        if Core.InCombat() then return LM.Stop(run, "Abgebrochen, weil ein Kampf begann.") end
        if not body:IsVisible() then return Closed() end
        local open, busy = {}, false
        for _, w in ipairs(Wanted(arg)) do
            if w.on and w.c.loading then
                if n == 0 then Lex.Changed(w.cat.key) end      -- gemerkte Liste von vor Questies Bereitschaft
                Lex.Entries(w.cat.key)
                if w.c.loading() == true then open[w.cat.key], busy = true, true end
            end
        end
        if busy and n < LM.WAIT and timer and timer.After then
            if n == 0 then out("Durchgang", "wartet, bis die Liste der Seltenen Gegner fertig ist") end
            return timer.After(1, function() Guard(Wait, n + 1) end)
        end
        Begin(open)
    end
    Guard(Wait, 0)
    return true
end

Debug.AddCheck("lexmodell", {
    title = "Lexikon: warum Einträge kein 3D-Modell haben (angeklickte; Zusatz alle, spielzeuge, seltene, haustiere, tiere)",
    run = function(out, args)
        args = Core.Trim(type(args) == "string" and args or "")
        if args == "" then return LM.Clicked(out) end
        if args == "stopp" then
            if not current then return out("Durchgang", "es läuft keiner") end
            return LM.Stop(current, "Abgebrochen.")
        end
        local valid = args == "alle"
        for _, cat in ipairs(LM.CATS) do if cat.arg == args then valid = true end end
        if not valid then return out("Aufruf", "/ez debug pruefe lexmodell [alle | spielzeuge | seltene | haustiere | tiere | stopp]") end
        LM.Start(out, args)
    end,
})
