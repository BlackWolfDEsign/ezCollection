local _, ns = ...
local L = ns.L

--[[
    Beim Öffnen des Briefkastens (einsammeln, dazu die Absender-Regeln):
      1. Briefe von Absendern mit der Regel „zurückschicken“ gehen zurück (Rules.lua).
      2. Auto-Express (Einstellung, aus): Gold, AH-Verkäufe, AH-Käufe und Briefe vertrauter Absender
         einsammeln – über denselben Runner wie „Alle öffnen“, also nie Nachnahme oder GM-Post und nie
         die frei gehaltenen Taschenplätze.
    Beides erst, wenn der Posteingang geladen ist, und nur einmal je Besuch. Shift beim Öffnen des
    Briefkastens überspringt beides. Ein Klick auf „Stopp“ in der Leiste hält an.
]]

local Express = {}
ns.Express = Express

local START_DELAY = 0.6        -- nach dem ersten MAIL_INBOX_UPDATE: Blizzard füllt die Liste noch

local steps                    -- noch ausstehende Schritte dieses Besuchs
local scheduled = false

local function NextStep()
    if not steps or ns.Runner.IsBusy() then return end
    if not (MailFrame and MailFrame:IsShown()) then
        steps = nil
        return
    end
    while #steps > 0 do
        local step = table.remove(steps, 1)
        if step == "return" then
            local targets = ns.Rules.ReturnTargets()
            if #targets > 0 and ns.Runner.Start("return", targets, { auto = true }) then return end
        elseif step == "collect" and ns.S.autoExpress then
            if ns.Runner.Start("auto", nil, { auto = true }) then return end
        end
    end
    steps = nil
end

-- Läuft beim Öffnen des Briefkastens, sobald der Posteingang da ist (auch zum Testen aufrufbar).
function Express.Run()
    steps = { "return", "collect" }
    NextStep()
end

function Express.Pending() return steps ~= nil end

ns.On("MAIL_SHOW", function()
    steps, scheduled = nil, false
    -- Shift beim Öffnen: diesmal nichts automatisch (wie Blizzards Shift für „ohne Express“).
    Express.skipVisit = IsShiftKeyDown() and true or false
    Express.visitStarted = false
end)

ns.On("MAIL_INBOX_UPDATE", function()
    if Express.visitStarted or Express.skipVisit or scheduled then return end
    if not (MailFrame and MailFrame:IsShown()) then return end
    scheduled = true
    C_Timer.After(START_DELAY, function()
        scheduled = false
        if Express.visitStarted or not (MailFrame and MailFrame:IsShown()) then return end
        -- Noch leer? Dann kommt der Posteingang mit dem nächsten Update.
        if ns.NumMails() == 0 then return end
        Express.visitStarted = true
        ns.Try("Express", Express.Run)
    end)
end)

ns.On("MAIL_CLOSED", function() steps = nil end)

-- Nach jedem Durchlauf den nächsten Schritt; nach einem Stopp des Spielers nichts mehr.
ns.Listen("RUN_CHANGED", function()
    if not steps or ns.Runner.IsBusy() then return end
    if ns.Runner.lastStopped then
        steps = nil
        return
    end
    C_Timer.After(0.3, NextStep)
end)

-- Hinweis am Briefkasten (ezCores Hinweis-Helfer, einmal je Account; Gesamtreview 18.11.2026, T1-3; Entscheidung 2 des Nutzers vom 18.11.2026: Hinweis auch für Abläufe ohne Klick, die nie
-- ab Werk an waren, sofern sie senden oder Blizzards Zustände umstellen; reine Anzeigen ohne Hinweis):
-- „Beim Öffnen einsammeln“ nimmt ohne Klick Gold und Gegenstände aus dem Posteingang.
function Express.RegisterOptInHint()
    local Hint = ezCore.OptInHint
    if not (Hint and Hint.RegisterSetting) then return false end
    return Hint.RegisterSetting("ezMail", ns, "autoExpress", { window = "mail" })
end
Express.RegisterOptInHint()

ns.OnStatus(function()
    return L.STATUS_EXPRESS:format(ns.S.autoExpress and L.YES or L.NO, ns.Rules.Count())
end)

---------------------------------------------------------------------------
-- Prüfschritt „/ez debug pruefe postabsender“ (nur mit „/ez debug entwickler an“; Gold aus NPC- und Systempost, erst
-- nach dem Spieltest ohne Klick): je Brief, was der Client über den Absender sagt, neben der Art, die ezMail ihm gibt,
-- und dem Gold. Quelle der Werte (Forever-Quelle 1.60.1.71427, Blizzard_MailFrame/MailFrame.lua):
--   canReply  12. Wert von GetInboxHeaderInfo – ohne ihn („not canReply“, also false oder nil) bleibt Blizzards Knopf
--             „Antworten“ grau (OpenMailMixin:Update); gezeigt wird der Rohwert, gezählt wie bei Blizzard
--   isGM      13. Wert – Blizzard zeigt dann das Briefpapier statt des Pakets (InboxMixin:Update)
--   melden    CanComplainInboxItem – Blizzards Knopf „Spam melden“ im offenen Brief (OpenMailMixin:Update)
-- Liest nur Kopfdaten (kein GetInboxText: das markierte den Brief als gelesen). Die Auswahl ohne Klick
-- (Runner.WantedAuto) bleibt unverändert: Gold aus Briefen ohne Antwort bleibt liegen. Ausgabe nur deutsch (Leitlinie 7,
-- Ausnahme für Diagnose).
---------------------------------------------------------------------------

-- Absender-Art, wie ezMail sie sieht: GM-Post und Auktionshaus (Betreff) zuerst, dann eigene Charaktere, ezCores
-- Kontakte und zuletzt die Regel „vertraut“ (die lässt sich auf jeden Namen setzen, auch auf einen NPC – sie sagt also
-- nichts darüber, ob ein Spieler schreibt); alles Übrige gilt der Auswahl ohne Klick als möglicher Fremder
-- (Runner.MaybeStranger).
Express.SENDER_KINDS = {
    gm = "GM-Post", auction = "Auktionshaus", own = "eigener Charakter", trusted = "vertraut (Regel)",
    friend = "Freund", bnet = "Battle.net-Freund", guild = "Gilde", other = "sonst (Spieler, NPC oder System)",
}
-- Arten, hinter denen sicher ein Spieler steht: dort darf canReply nie fehlen, sonst taugt es nicht als Erkennung.
-- „vertraut“ gehört nicht dazu (siehe oben).
local PLAYER_KINDS = { own = true, friend = true, bnet = true, guild = true }
-- So viele Briefe bekommen je eine Zeile; der Rest wird nur gezählt (Blizzard zeigt bis zu 100).
Express.CHECK_LIST_MAX = 30

function Express.SenderKind(h)
    if ezCore.Bool(h.gm, false) then return "gm" end
    if ns.MailCategory(h.subject) ~= "other" then return "auction" end
    if ns.Rules.IsOwn(h.sender) then return "own" end
    local source = type(ezCore.ContactSource) == "function" and ezCore.ContactSource(h.sender) or nil
    if source == "friend" or source == "bnet" or source == "guild" then return source end
    if ns.Rules.Get(h.sender) == "trust" then return "trusted" end
    return "other"
end

-- Zurückgeschickt (Absender ist der frühere Empfänger) oder Nachnahme: Post von einem Spieler, auch wenn canReply
-- fehlt. → zurück (bool), Nachnahme in Kupfer (0 = keine)
local function ReturnedAndCOD(h)
    return ezCore.Bool(h.returned, false), ezCore.Num(h.cod) or 0
end

-- Rohwert zum Zeigen: gesperrt zuerst (nie mit nil vergleichen, Leitlinie 6)
local function Shown(value)
    if ezCore.IsSecret(value) then return "gesperrt" end
    if value == nil then return "nil" end
    return tostring(value)
end

-- Antwort möglich? Wie Blizzards „not canReply“ (auch 1/nil statt true/false): "ja" | "nein" | "gesperrt"
local function Reply(value)
    if ezCore.IsSecret(value) then return "gesperrt" end
    return value and "ja" or "nein"
end

-- „false 4, true 3“: jeder Rohwert mit seiner Anzahl, nach Namen
local function RawCounts(raw)
    local list = {}
    for value, count in pairs(raw) do list[#list + 1] = value .. " " .. count end
    table.sort(list)
    return #list > 0 and table.concat(list, ", ") or "keine"
end

-- out(beschriftung, wert, erwartet) wie bei ezCore.Debug.AddCheck
function Express.SenderCheck(out)
    local n = ns.NumMails()
    out("Briefe im Posteingang", n)
    local replies, raw = { ja = 0, nein = 0, gesperrt = 0 }, {}
    local seen, listed, noSender, candidates, candidateMoney, players, auctionReply, wanted = 0, 0, 0, 0, 0, 0, 0, 0
    local returnedOrCOD, trustedNoReply = 0, 0
    local canComplain = rawget(_G, "CanComplainInboxItem")
    for index = 1, n do
        local h = ns.Header(index)
        if h then
            seen = seen + 1
            local _, _, sender, subject, _, _, _, _, _, _, _, canReply, isGM = GetInboxHeaderInfo(index)
            local reply, rawReply = Reply(canReply), Shown(canReply)
            replies[reply] = replies[reply] + 1
            raw[rawReply] = (raw[rawReply] or 0) + 1
            local noName = not ezCore.IsSecret(sender) and sender == nil
            if noName then noSender = noSender + 1 end
            local kind = Express.SenderKind(h)
            local money = ezCore.Num(h.money) or 0
            local returned, cod = ReturnedAndCOD(h)
            -- Rückläufer und Nachnahme kommen von Spielern, auch ohne Antwort: eigene Zählung statt NPC-Verdacht
            -- bzw. Fehlalarm bei bekannten Spielern
            local playerMail = (returned or cod > 0) and kind ~= "gm" and kind ~= "auction"
            if reply == "nein" and playerMail then
                returnedOrCOD = returnedOrCOD + 1
            elseif reply == "nein" and kind == "other" then
                candidates, candidateMoney = candidates + 1, candidateMoney + money
            elseif reply == "nein" and PLAYER_KINDS[kind] then
                players = players + 1
            elseif reply == "nein" and kind == "trusted" then
                trustedNoReply = trustedNoReply + 1
            elseif reply == "ja" and kind == "auction" then
                auctionReply = auctionReply + 1
            end
            if reply == "nein" and kind == "other" and money > 0 and ns.Runner.WantedAuto(h) then wanted = wanted + 1 end
            if listed < Express.CHECK_LIST_MAX then
                listed = listed + 1
                local complain = type(canComplain) == "function" and Shown((ezCore.Call(canComplain, index))) or "fehlt"
                local subjectText = Shown(subject)
                if not ezCore.IsSecret(subject) and type(subject) == "string" then
                    subjectText = ezCore.TruncateBytes(subject, 40)
                end
                local moneyText = ezCore.IsSecret(h.money) and "gesperrt" or (money > 0 and ns.PlainMoney(money) or "keins")
                local marks = (returned and " · zurück" or "") .. (cod > 0 and (" · Nachnahme " .. ns.PlainMoney(cod)) or "")
                out(("  %d. %s"):format(index, noName and "(ohne Absender)" or Shown(sender)),
                    ("canReply %s · GM %s · melden %s · %s%s · Gold %s · „%s“"):format(rawReply, Shown(isGM), complain,
                        Express.SENDER_KINDS[kind], marks, moneyText, subjectText))
            end
        end
    end
    if seen > listed then out("Weitere Briefe ohne eigene Zeile", seen - listed) end
    out("Antwort möglich laut canReply (ja / nein / gesperrt)", ("%d / %d / %d"):format(replies.ja, replies.nein,
        replies.gesperrt))
    out("Rohwerte von canReply", RawCounts(raw))
    out("Briefe ohne Absender (Blizzard zeigt „" .. (UNKNOWN or "?") .. "“)", noSender)
    out("Ohne Antwort und Art „sonst“ – mögliche NPC- oder Systempost (ohne Rückläufer und Nachnahme)",
        candidates > 0 and (candidates .. " (" .. (candidateMoney > 0 and ns.PlainMoney(candidateMoney) or "kein Gold") .. ")")
        or 0)
    out("Ohne Antwort, obwohl sicher ein Spieler (eigener Charakter, Freund, Battle.net-Freund, Gilde)", players, 0)
    out("Ohne Antwort, zurückgeschickt oder Nachnahme – also von einem Spieler (nur zur Info)", returnedOrCOD)
    out("Ohne Antwort, Absender nur mit Regel „vertraut“ bekannt (nur zur Info)", trustedNoReply)
    out("Auktionshaus-Post mit Antwort (nur zur Info)", auctionReply)
    -- Gemessen, nicht behauptet: wie viele davon die Auswahl ohne Klick mit den Einstellungen von jetzt nähme
    out("„Beim Öffnen einsammeln“ nähme Gold aus Briefen ohne Antwort mit Art „sonst“ (auch Rückläufer)", wanted, 0)
    out("Weiter", "Mit Post von einem NPC oder vom System (etwa nach einer Quest oder einem Ereignis), einem Brief eines "
        .. "Twinks und einem eines Fremden im Posteingang: /ez debug pruefe postabsender – die Zeilen je Brief melden")
end

if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("postabsender", {
        owner = "ezMail", combat = true,
        title = "Post von NPCs und vom System: canReply, Absender-Art und Gold je Brief",
        run = function(out) Express.SenderCheck(out) end,
    })
end
